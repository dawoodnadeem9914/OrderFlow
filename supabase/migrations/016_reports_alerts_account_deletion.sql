-- =====================================================================
-- 016_reports_alerts_account_deletion.sql
-- Phase 3 + launch prep:
--   1. sales_report(): all report numbers for one owner and one period,
--      calculated in the database (fast and always the same as Orders).
--   2. Low-stock alerts: each product has its own "warn me at" level.
--      When stock drops to that level the owner gets ONE notification;
--      it resets when the product is restocked above the level.
--   3. delete_my_account(): required by Google Play for apps with
--      accounts. Customers and owners can delete their own account.
-- Safe to run once after 015.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Reports
--    p_from / p_to: the period (p_to is exclusive).
--    p_tz_offset_minutes: the phone's time zone (e.g. 480 for Malaysia),
--    so "per day" uses the owner's local days.
--    Cancelled orders are never counted in sales.
-- ---------------------------------------------------------------------
create or replace function public.sales_report(
  p_from timestamptz,
  p_to timestamptz,
  p_tz_offset_minutes integer default 480
)
returns jsonb
language plpgsql
stable
security definer
set search_path = pg_catalog, public
as $$
declare
  v_owner uuid := auth.uid();
  v_offset interval;
  v_result jsonb;
begin
  if not public.is_owner() then
    raise exception 'Only business owners can see reports.';
  end if;

  if p_from is null or p_to is null or p_to <= p_from then
    raise exception 'Please choose a valid date range.';
  end if;

  if p_to - p_from > interval '30 years' then
    raise exception 'Please choose a shorter period.';
  end if;

  v_offset := make_interval(mins => greatest(-840, least(840, coalesce(p_tz_offset_minutes, 480))));

  with o as (
    select o.*,
           (o.status <> 'cancelled') as counted
    from public.orders o
    where o.user_id = v_owner
      and o.created_at >= p_from
      and o.created_at < p_to
  ),
  s as (select * from o where counted)
  select jsonb_build_object(
    'summary', (
      select jsonb_build_object(
        'orders', count(*),
        'sales', coalesce(sum(total), 0),
        'average', coalesce(round(avg(total), 2), 0),
        'delivery_fees', coalesce(sum(delivery_fee), 0),
        'paid', coalesce(sum(total) filter (where payment_status = 'paid'), 0),
        'unpaid', coalesce(sum(total) filter (where payment_status <> 'paid'), 0),
        'items', coalesce((
          select sum(oi.quantity) from public.order_items oi
          where oi.order_id in (select id from s)
        ), 0),
        'cancelled_orders', (select count(*) from o where not counted),
        'cancelled_value', (select coalesce(sum(total), 0) from o where not counted)
      )
      from s
    ),
    'by_day', coalesce((
      select jsonb_agg(d order by d->>'day')
      from (
        select jsonb_build_object(
          'day', to_char(date_trunc('day', created_at + v_offset), 'YYYY-MM-DD'),
          'orders', count(*),
          'sales', sum(total)
        ) d
        from s
        group by date_trunc('day', created_at + v_offset)
      ) x
    ), '[]'::jsonb),
    'top_products', coalesce((
      select jsonb_agg(p order by (p->>'revenue')::numeric desc)
      from (
        select jsonb_build_object(
          'name', oi.product_name,
          'quantity', sum(oi.quantity),
          'revenue', sum(oi.quantity * oi.unit_price)
        ) p
        from public.order_items oi
        join s on s.id = oi.order_id
        group by oi.product_name
        order by sum(oi.quantity * oi.unit_price) desc
        limit 10
      ) x
    ), '[]'::jsonb),
    'top_customers', coalesce((
      select jsonb_agg(c order by (c->>'sales')::numeric desc)
      from (
        select jsonb_build_object(
          'name', coalesce(cu.name, 'Unknown'),
          'orders', count(*),
          'sales', sum(s.total)
        ) c
        from s
        left join public.customers cu on cu.id = s.customer_id
        group by cu.id, cu.name
        order by sum(s.total) desc
        limit 10
      ) x
    ), '[]'::jsonb),
    'by_payment_method', coalesce((
      select jsonb_agg(jsonb_build_object(
        'label', payment_method, 'orders', n, 'sales', v) order by v desc)
      from (select initcap(trim(payment_method)) payment_method,
                   count(*) n, sum(total) v
            from s group by 1) x
    ), '[]'::jsonb),
    'by_payment_status', coalesce((
      select jsonb_agg(jsonb_build_object(
        'label', payment_status, 'orders', n, 'sales', v) order by v desc)
      from (select initcap(trim(payment_status)) payment_status,
                   count(*) n, sum(total) v
            from s group by 1) x
    ), '[]'::jsonb),
    'by_fulfillment', coalesce((
      select jsonb_agg(jsonb_build_object(
        'label', f, 'orders', n, 'sales', v) order by v desc)
      from (select case coalesce(fulfillment, '')
                     when 'delivery' then 'Delivery'
                     when 'pickup' then 'Pickup'
                     else 'Not set' end f,
                   count(*) n, sum(total) v
            from s group by 1) x
    ), '[]'::jsonb),
    'by_source', coalesce((
      select jsonb_agg(jsonb_build_object(
        'label', src, 'orders', n, 'sales', v) order by v desc)
      from (select case when customer_user_id is not null
                        then 'Customer app' else 'Added by you' end src,
                   count(*) n, sum(total) v
            from s group by 1) x
    ), '[]'::jsonb)
  )
  into v_result;

  return v_result;
end;
$$;

revoke all on function public.sales_report(timestamptz, timestamptz, integer) from public, anon;
grant execute on function public.sales_report(timestamptz, timestamptz, integer) to authenticated;

-- ---------------------------------------------------------------------
-- 2. Low-stock alerts
-- ---------------------------------------------------------------------
alter table public.products
  add column if not exists low_stock_level integer not null default 5,
  add column if not exists low_stock_alerted boolean not null default false;

do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'products_low_stock_level_check'
  ) then
    alter table public.products
      add constraint products_low_stock_level_check
      check (low_stock_level between 0 and 1000000);
  end if;
end;
$$;

create or replace function public.check_low_stock()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
begin
  if new.stock <= new.low_stock_level then
    -- Tell the owner once, when it first drops to the level
    if not coalesce(old.low_stock_alerted, false) then
      insert into public.notifications (user_id, title, body)
      values (
        new.user_id,
        case when new.stock <= 0
             then 'Out of stock: ' || new.name
             else 'Low stock: ' || new.name end,
        case when new.stock <= 0
             then new.name || ' is sold out. Customers cannot order it until you restock.'
             else 'Only ' || new.stock || ' left (you asked to be warned at '
                  || new.low_stock_level || '). Restock soon.' end
      );
    end if;
    new.low_stock_alerted := true;
  else
    new.low_stock_alerted := false; -- restocked: ready to warn again
  end if;

  return new;
end;
$$;

drop trigger if exists trg_check_low_stock on public.products;
create trigger trg_check_low_stock
  before update of stock, low_stock_level on public.products
  for each row execute function public.check_low_stock();

-- Products that are already low now: mark them, so no flood of alerts
update public.products
set low_stock_alerted = (stock <= low_stock_level)
where low_stock_alerted is distinct from (stock <= low_stock_level);

-- ---------------------------------------------------------------------
-- 3. Delete my account (Google Play requirement)
--    Customer: the account, cart, alerts and saved details are deleted.
--      Shops keep their own order records (as normal customers without
--      an app account), as shops must keep sales records.
--    Owner: the business and ALL its data are deleted (products,
--      customers, orders, invoices, stock history, invitations).
--    Pictures are removed by the app before calling this.
-- ---------------------------------------------------------------------
create or replace function public.delete_my_account()
returns void
language plpgsql
security definer
set search_path = pg_catalog, public, auth
as $$
declare
  v_user uuid := auth.uid();
begin
  if v_user is null then
    raise exception 'Please sign in first.';
  end if;

  if public.is_owner() then
    delete from public.notifications where user_id = v_user;
    delete from public.customer_portal_invitations where owner_user_id = v_user;
    -- Orders first (their items go with them), then the rest
    delete from public.orders where user_id = v_user;
    delete from public.stock_movements where user_id = v_user;
    delete from public.customer_cart_items
      where product_id in (select id from public.products where user_id = v_user);
    delete from public.products where user_id = v_user;
    delete from public.customers where user_id = v_user;
    delete from public.businesses where owner_user_id = v_user;
  else
    -- Customer: shops keep their records, without the app link
    update public.customers set portal_user_id = null, avatar_path = null
    where portal_user_id = v_user;
    update public.orders set customer_user_id = null
    where customer_user_id = v_user;
  end if;

  -- Removes login, role, saved details, cart and alerts (cascade)
  delete from auth.users where id = v_user;
end;
$$;

revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;