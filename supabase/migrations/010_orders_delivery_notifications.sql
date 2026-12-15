-- ============================================================
-- 010_orders_delivery_notifications.sql
-- OrderFlow: "Ready" status, pickup or delivery, delivery fee,
--            in-app notifications
--
-- 1. New order status 'ready' (between processing and shipped).
-- 2. Each business chooses: pickup on/off, delivery on/off,
--    delivery fee, pickup address.
-- 3. Orders store: fulfillment ('pickup' or 'delivery'),
--    delivery_fee and delivery_address. The order total includes
--    the delivery fee. The fee always comes from the database.
-- 4. edit_order keeps the delivery fee in the total.
-- 5. Notifications (in-app, live updates):
--    - owner: when a customer places an order
--    - customer: when the shop creates an order for them, and
--      whenever their order status or payment status changes
--    Notifications are created only by the database. Users can
--    only read and mark-as-read their own notifications.
--
-- No existing data is deleted. Safe to run more than once.
-- ============================================================

begin;

-- ------------------------------------------------------------
-- 1. 'ready' order status
-- ------------------------------------------------------------

alter table public.orders
  drop constraint if exists orders_status_allowed_check;

alter table public.orders
  add constraint orders_status_allowed_check
  check (status in (
    'pending', 'processing', 'ready', 'shipped', 'completed', 'cancelled'
  ));

-- ------------------------------------------------------------
-- 2. Business pickup / delivery settings
-- ------------------------------------------------------------

alter table public.businesses
  add column if not exists pickup_enabled boolean not null default true;
alter table public.businesses
  add column if not exists delivery_enabled boolean not null default false;
alter table public.businesses
  add column if not exists delivery_fee numeric(10,2) not null default 0;
alter table public.businesses
  add column if not exists pickup_address text;

alter table public.businesses
  drop constraint if exists businesses_delivery_settings_check;
alter table public.businesses
  add constraint businesses_delivery_settings_check
  check (
    delivery_fee >= 0
    and delivery_fee <= 1000
    and (pickup_enabled or delivery_enabled)
    and (pickup_address is null or length(pickup_address) <= 300)
  );

-- ------------------------------------------------------------
-- 3. Order delivery details
-- ------------------------------------------------------------

alter table public.orders add column if not exists fulfillment text;
alter table public.orders
  add column if not exists delivery_fee numeric(10,2) not null default 0;
alter table public.orders add column if not exists delivery_address text;

alter table public.orders
  drop constraint if exists orders_fulfillment_check;
alter table public.orders
  add constraint orders_fulfillment_check
  check (
    (fulfillment is null or fulfillment in ('pickup', 'delivery'))
    and delivery_fee >= 0
    and (delivery_address is null or length(delivery_address) <= 300)
  );

-- ------------------------------------------------------------
-- 4. OWNER: business details now include delivery settings
-- ------------------------------------------------------------

drop function if exists public.my_business();

create function public.my_business()
returns table (
  name text,
  join_code text,
  portal_enabled boolean,
  logo_path text,
  pickup_enabled boolean,
  delivery_enabled boolean,
  delivery_fee numeric,
  pickup_address text
)
language plpgsql
security definer
set search_path = public
as $$
begin
  if not exists (
    select 1 from public.user_roles
    where user_id = auth.uid() and role = 'owner'
  ) then
    raise exception 'Only business owners have a business.';
  end if;

  insert into public.businesses (owner_user_id, name, join_code)
  values (auth.uid(), 'My Business', public.generate_join_code())
  on conflict (owner_user_id) do nothing;

  return query
    select b.name, b.join_code, b.portal_enabled, b.logo_path,
           b.pickup_enabled, b.delivery_enabled, b.delivery_fee,
           b.pickup_address
    from public.businesses b
    where b.owner_user_id = auth.uid();
end;
$$;

revoke all on function public.my_business() from public, anon;
grant execute on function public.my_business() to authenticated;

create or replace function public.update_my_business_delivery(
  p_pickup_enabled boolean,
  p_delivery_enabled boolean,
  p_delivery_fee numeric,
  p_pickup_address text
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not exists (
    select 1 from public.user_roles
    where user_id = auth.uid() and role = 'owner'
  ) then
    raise exception 'Only business owners can change delivery settings.';
  end if;

  if not coalesce(p_pickup_enabled, false)
     and not coalesce(p_delivery_enabled, false) then
    raise exception 'Turn on pickup, delivery or both.';
  end if;

  if p_delivery_fee is null or p_delivery_fee < 0 or p_delivery_fee > 1000 then
    raise exception 'Delivery fee must be between RM 0 and RM 1000.';
  end if;

  if length(coalesce(p_pickup_address, '')) > 300 then
    raise exception 'Pickup address is too long.';
  end if;

  update public.businesses
  set pickup_enabled = p_pickup_enabled,
      delivery_enabled = p_delivery_enabled,
      delivery_fee = round(p_delivery_fee, 2),
      pickup_address = nullif(trim(coalesce(p_pickup_address, '')), '')
  where owner_user_id = auth.uid();

  if not found then
    raise exception 'Business not found.';
  end if;
end;
$$;

revoke all on function public.update_my_business_delivery(boolean, boolean, numeric, text)
  from public, anon;
grant execute on function public.update_my_business_delivery(boolean, boolean, numeric, text)
  to authenticated;

-- ------------------------------------------------------------
-- 5. CUSTOMER: profile now includes the shop's delivery options
-- ------------------------------------------------------------

drop function if exists public.my_customer_profile();

create function public.my_customer_profile()
returns table (
  customer_id uuid,
  name text,
  phone text,
  address text,
  business_name text,
  avatar_path text,
  business_logo_path text,
  pickup_enabled boolean,
  delivery_enabled boolean,
  delivery_fee numeric,
  pickup_address text
)
language sql
stable
security definer
set search_path = pg_catalog, public
as $$
  select c.id, c.name, c.phone, c.address, b.name,
         c.avatar_path, b.logo_path,
         b.pickup_enabled, b.delivery_enabled, b.delivery_fee,
         b.pickup_address
  from public.customers c
  join public.businesses b
    on b.owner_user_id = c.user_id
   and b.portal_enabled = true
  where c.portal_user_id = auth.uid();
$$;

revoke all on function public.my_customer_profile() from public, anon;
grant execute on function public.my_customer_profile() to authenticated;

-- ------------------------------------------------------------
-- 6. Customer checkout with pickup / delivery
--    (old 3-parameter version is replaced; the new parameters have
--    defaults, so older app versions still work: they get pickup)
-- ------------------------------------------------------------

drop function if exists public.customer_checkout(text, text, jsonb);

create or replace function public.customer_checkout(
  p_payment_method text,
  p_notes text,
  p_items jsonb,
  p_fulfillment text default 'pickup',
  p_delivery_address text default null
)
returns uuid
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_customer_user_id uuid := auth.uid();
  v_seller_user_id uuid;
  v_customer_id uuid;
  v_customer_address text;
  v_business public.businesses%rowtype;
  v_fulfillment text;
  v_delivery_address text;
  v_delivery_fee numeric(10,2) := 0;
  v_order_id uuid;
  v_item jsonb;
  v_product public.products%rowtype;
  v_product_id uuid;
  v_quantity integer;
  v_total numeric(10,2) := 0;
begin
  if v_customer_user_id is null then
    raise exception 'You must be logged in';
  end if;

  if not exists (
    select 1
    from public.user_roles
    where user_id = v_customer_user_id
      and role = 'customer'
  ) then
    raise exception 'Only customer accounts can use customer checkout';
  end if;

  if nullif(trim(coalesce(p_payment_method, '')), '') is null then
    raise exception 'Please select a payment method';
  end if;

  if p_items is null
     or jsonb_typeof(p_items) <> 'array'
     or jsonb_array_length(p_items) = 0 then
    raise exception 'Your cart is empty';
  end if;

  select c.id, c.user_id, c.address
    into v_customer_id, v_seller_user_id, v_customer_address
  from public.customers c
  join public.businesses b
    on b.owner_user_id = c.user_id
  where c.portal_user_id = v_customer_user_id
    and b.portal_enabled = true
  for share of c;

  if v_customer_id is null then
    raise exception 'Your account is not linked to a shop';
  end if;

  select * into v_business
  from public.businesses
  where owner_user_id = v_seller_user_id;

  -- Pickup or delivery (fee always from the database)
  v_fulfillment := lower(coalesce(nullif(trim(p_fulfillment), ''), 'pickup'));

  if v_fulfillment not in ('pickup', 'delivery') then
    raise exception 'Please choose pickup or delivery.';
  end if;

  if v_fulfillment = 'pickup' and not v_business.pickup_enabled then
    raise exception 'This shop does not offer pickup.';
  end if;

  if v_fulfillment = 'delivery' then
    if not v_business.delivery_enabled then
      raise exception 'This shop does not offer delivery.';
    end if;

    v_delivery_address := coalesce(
      nullif(trim(coalesce(p_delivery_address, '')), ''),
      nullif(trim(coalesce(v_customer_address, '')), '')
    );

    if v_delivery_address is null then
      raise exception 'Please enter a delivery address.';
    end if;

    if length(v_delivery_address) > 300 then
      raise exception 'Delivery address is too long.';
    end if;

    v_delivery_fee := v_business.delivery_fee;
  end if;

  -- Validate every cart item; prices come from the database.
  for v_item in
    select value from jsonb_array_elements(p_items)
  loop
    if jsonb_typeof(v_item) <> 'object'
       or not (v_item ? 'product_id')
       or not (v_item ? 'quantity') then
      raise exception 'Invalid cart item';
    end if;

    v_product_id := (v_item->>'product_id')::uuid;
    v_quantity := (v_item->>'quantity')::integer;

    if v_quantity is null or v_quantity <= 0 then
      raise exception 'Quantity must be greater than zero';
    end if;

    select p.*
      into v_product
    from public.products p
    where p.id = v_product_id
      and p.user_id = v_seller_user_id
    for update;

    if not found then
      raise exception 'A product in your cart is no longer available';
    end if;

    if v_product.stock < v_quantity then
      raise exception 'Not enough stock for %', v_product.name;
    end if;

    v_total := v_total + (v_product.price * v_quantity);
  end loop;

  insert into public.orders (
    user_id, customer_id, customer_user_id, status, payment_status,
    payment_method, notes, fulfillment, delivery_fee, delivery_address,
    total
  )
  values (
    v_seller_user_id, v_customer_id, v_customer_user_id, 'pending', 'unpaid',
    trim(p_payment_method),
    nullif(trim(coalesce(p_notes, '')), ''),
    v_fulfillment, v_delivery_fee, v_delivery_address,
    v_total + v_delivery_fee
  )
  returning id into v_order_id;

  for v_item in
    select value from jsonb_array_elements(p_items)
  loop
    v_product_id := (v_item->>'product_id')::uuid;
    v_quantity := (v_item->>'quantity')::integer;

    select p.*
      into v_product
    from public.products p
    where p.id = v_product_id
      and p.user_id = v_seller_user_id;

    if not found then
      raise exception 'Product is no longer available';
    end if;

    -- The stock trigger deducts stock exactly once per item.
    insert into public.order_items (
      order_id, product_id, product_name, unit_price, quantity
    )
    values (
      v_order_id, v_product.id, v_product.name, v_product.price, v_quantity
    );
  end loop;

  return v_order_id;
end;
$$;

revoke all on function public.customer_checkout(text, text, jsonb, text, text)
  from public, anon;
grant execute on function public.customer_checkout(text, text, jsonb, text, text)
  to authenticated;

-- ------------------------------------------------------------
-- 7. edit_order: same as before, but the total keeps the
--    order's delivery fee
-- ------------------------------------------------------------

create or replace function public.edit_order(
  p_order_id uuid,
  p_customer_id uuid,
  p_payment_method text,
  p_payment_status text,
  p_notes text,
  p_items jsonb
)
returns uuid
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_order public.orders%rowtype;
  v_item jsonb;
  v_prod public.products%rowtype;
  v_qty integer;
  v_total numeric(10,2) := 0;
begin
  if auth.uid() is null then
    raise exception 'You must be logged in';
  end if;

  if p_items is null
     or jsonb_typeof(p_items) <> 'array'
     or jsonb_array_length(p_items) = 0 then
    raise exception 'An order needs at least one item';
  end if;

  select *
    into v_order
  from public.orders
  where id = p_order_id
    and user_id = auth.uid()
  for update;

  if not found then
    raise exception 'Order not found or access denied';
  end if;

  if v_order.status = 'cancelled' then
    raise exception 'A cancelled order cannot be edited';
  end if;

  if not exists (
    select 1 from public.customers
    where id = p_customer_id and user_id = auth.uid()
  ) then
    raise exception 'Customer not found';
  end if;

  -- The DELETE trigger restores stock for the old order items.
  delete from public.order_items
  where order_id = p_order_id;

  update public.orders
    set customer_id = p_customer_id,
        payment_method = p_payment_method,
        payment_status = p_payment_status,
        notes = p_notes
  where id = p_order_id;

  for v_item in
    select value from jsonb_array_elements(p_items)
  loop
    if jsonb_typeof(v_item) <> 'object'
       or not (v_item ? 'product_id')
       or not (v_item ? 'quantity') then
      raise exception 'Invalid order item';
    end if;

    v_qty := (v_item->>'quantity')::integer;
    if v_qty <= 0 then
      raise exception 'Quantity must be greater than zero';
    end if;

    select p.*
      into v_prod
    from public.products p
    where p.id = (v_item->>'product_id')::uuid
      and p.user_id = auth.uid()
    for update;

    if not found then
      raise exception 'Product not found';
    end if;

    if v_prod.stock < v_qty then
      raise exception 'Not enough stock for %', v_prod.name;
    end if;

    insert into public.order_items (
      order_id, product_id, product_name, unit_price, quantity
    )
    values (
      p_order_id, v_prod.id, v_prod.name, v_prod.price, v_qty
    );

    -- The AFTER INSERT trigger deducts stock and records the movement.
    v_total := v_total + (v_prod.price * v_qty);
  end loop;

  update public.orders
    set total = v_total + coalesce(v_order.delivery_fee, 0)
  where id = p_order_id;

  return p_order_id;
end;
$$;

revoke all on function public.edit_order(uuid, uuid, text, text, text, jsonb)
  from public, anon;
grant execute on function public.edit_order(uuid, uuid, text, text, text, jsonb)
  to authenticated;

-- ------------------------------------------------------------
-- 8. Notifications table
-- ------------------------------------------------------------

create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  title text not null,
  body text not null,
  order_id uuid references public.orders(id) on delete cascade,
  created_at timestamptz not null default now(),
  read_at timestamptz
);

create index if not exists idx_notifications_user
  on public.notifications(user_id, created_at desc);

alter table public.notifications enable row level security;

revoke all on public.notifications from public, anon, authenticated;
grant select on public.notifications to authenticated;

drop policy if exists "users read own notifications" on public.notifications;
create policy "users read own notifications"
  on public.notifications
  for select
  to authenticated
  using (user_id = auth.uid());

-- Mark some (p_ids) or all (null) of MY notifications as read.
create or replace function public.mark_notifications_read(
  p_ids uuid[] default null
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.notifications
  set read_at = now()
  where user_id = auth.uid()
    and read_at is null
    and (p_ids is null or id = any(p_ids));
end;
$$;

revoke all on function public.mark_notifications_read(uuid[]) from public, anon;
grant execute on function public.mark_notifications_read(uuid[]) to authenticated;

-- ------------------------------------------------------------
-- 9. Database creates notifications automatically
-- ------------------------------------------------------------

create or replace function public.notify_order_changes()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_invoice text := 'INV-' || upper(left(new.id::text, 8));
  v_customer_name text;
  v_customer_user uuid;
  v_message text;
begin
  select c.name, c.portal_user_id
    into v_customer_name, v_customer_user
  from public.customers c
  where c.id = new.customer_id;

  if tg_op = 'INSERT' then

    if new.customer_user_id is not null then
      -- Customer ordered in the portal -> tell the owner
      insert into public.notifications (user_id, title, body, order_id)
      values (
        new.user_id,
        'New order ' || v_invoice,
        coalesce(v_customer_name, 'A customer') || ' placed an order of RM '
          || to_char(new.total, 'FM999999990.00')
          || case new.fulfillment
               when 'delivery' then ' for delivery.'
               when 'pickup' then ' for pickup.'
               else '.'
             end,
        new.id
      );
    elsif v_customer_user is not null then
      -- Owner created an order for a linked customer -> tell them
      insert into public.notifications (user_id, title, body, order_id)
      values (
        v_customer_user,
        'New order ' || v_invoice,
        'The shop created a new order for you.',
        new.id
      );
    end if;

    return new;
  end if;

  -- UPDATE: tell the linked customer about status / payment changes
  if v_customer_user is null then
    return new;
  end if;

  if new.status is distinct from old.status then
    v_message := case new.status
      when 'pending' then 'is pending.'
      when 'processing' then 'is being prepared.'
      when 'ready' then
        case when new.fulfillment = 'delivery'
             then 'is ready for delivery.'
             else 'is ready for pickup.'
        end
      when 'shipped' then 'is on the way.'
      when 'completed' then 'is completed. Thank you!'
      when 'cancelled' then 'was cancelled by the shop.'
      else 'was updated.'
    end;

    insert into public.notifications (user_id, title, body, order_id)
    values (
      v_customer_user,
      'Order ' || v_invoice || ' ' || initcap(new.status),
      'Your order ' || v_invoice || ' ' || v_message,
      new.id
    );
  end if;

  if new.payment_status is distinct from old.payment_status then
    insert into public.notifications (user_id, title, body, order_id)
    values (
      v_customer_user,
      'Payment ' || initcap(new.payment_status),
      'Payment for order ' || v_invoice || ' is now marked as '
        || new.payment_status || '.',
      new.id
    );
  end if;

  return new;
end;
$$;

revoke all on function public.notify_order_changes()
  from public, anon, authenticated;

drop trigger if exists trg_notify_order_insert on public.orders;
create trigger trg_notify_order_insert
  after insert on public.orders
  for each row execute function public.notify_order_changes();

drop trigger if exists trg_notify_order_update on public.orders;
create trigger trg_notify_order_update
  after update of status, payment_status on public.orders
  for each row execute function public.notify_order_changes();

-- ------------------------------------------------------------
-- 10. Live updates: send new notifications to the app instantly
--     (Supabase Realtime; still protected by the policy above)
-- ------------------------------------------------------------

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (
       select 1 from pg_publication_tables
       where pubname = 'supabase_realtime'
         and schemaname = 'public'
         and tablename = 'notifications'
     ) then
    execute 'alter publication supabase_realtime add table public.notifications';
  end if;
end;
$$;

commit;

-- ============================================================
-- END OF MIGRATION 010
-- ============================================================