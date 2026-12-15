-- =====================================================================
-- 011_marketplace.sql
-- Shopee-style marketplace:
--   * Customers can browse products from every listed shop and order
--     from any of them. Their first order from a shop makes them that
--     shop's customer automatically.
--   * One customer account can now belong to many shops
--     (one customer record per shop).
--   * Owners can hide their shop from the marketplace
--     (Shop settings -> "Show my shop in the marketplace").
--   * A customer's own details (name, phone, address, picture) are kept
--     in customer_accounts and copied to each shop's customer record.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Marketplace switch on businesses (shown by default)
-- ---------------------------------------------------------------------
alter table public.businesses
  add column if not exists marketplace_listed boolean not null default true;

-- ---------------------------------------------------------------------
-- 2. One customer account -> many shops (one record per shop)
-- ---------------------------------------------------------------------
drop index if exists public.idx_customers_portal_user_id;

create unique index if not exists idx_customers_shop_portal_user
  on public.customers (user_id, portal_user_id)
  where portal_user_id is not null;

create index if not exists idx_customers_portal_user
  on public.customers (portal_user_id)
  where portal_user_id is not null;

-- ---------------------------------------------------------------------
-- 3. The customer's own details (not tied to one shop)
-- ---------------------------------------------------------------------
create table if not exists public.customer_accounts (
  user_id uuid primary key references auth.users(id) on delete cascade,
  name text not null default '',
  phone text not null default '',
  address text not null default '',
  avatar_path text,
  updated_at timestamptz not null default now(),
  constraint customer_accounts_avatar_own_folder check (
    avatar_path is null
    or avatar_path like user_id::text || '/avatar/%'
  )
);

alter table public.customer_accounts enable row level security;

drop policy if exists "customers read own account" on public.customer_accounts;
create policy "customers read own account"
  on public.customer_accounts
  for select
  to authenticated
  using (user_id = auth.uid());
-- No insert/update/delete policies: changes go through the RPCs below.

-- Fill it for existing customers (from a linked record, else sign-up data)
insert into public.customer_accounts (user_id, name, phone, address, avatar_path)
select distinct on (c.portal_user_id)
       c.portal_user_id,
       coalesce(c.name, ''),
       coalesce(c.phone, ''),
       coalesce(c.address, ''),
       c.avatar_path
from public.customers c
where c.portal_user_id is not null
order by c.portal_user_id, c.created_at
on conflict (user_id) do nothing;

insert into public.customer_accounts (user_id, name, phone, address)
select u.id,
       left(coalesce(u.raw_user_meta_data ->> 'full_name', ''), 100),
       left(coalesce(u.raw_user_meta_data ->> 'phone', ''), 30),
       left(coalesce(u.raw_user_meta_data ->> 'address', ''), 300)
from auth.users u
join public.user_roles r on r.user_id = u.id and r.role = 'customer'
on conflict (user_id) do nothing;

-- Makes sure the signed-in customer has an account row; returns it.
create or replace function public.ensure_customer_account()
returns public.customer_accounts
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_user uuid := auth.uid();
  v_row public.customer_accounts%rowtype;
begin
  if v_user is null then
    raise exception 'Please sign in first.';
  end if;

  if not exists (
    select 1 from public.user_roles
    where user_id = v_user and role = 'customer'
  ) then
    raise exception 'This account is not a customer account.';
  end if;

  insert into public.customer_accounts (user_id, name, phone, address)
  select u.id,
         left(coalesce(u.raw_user_meta_data ->> 'full_name', ''), 100),
         left(coalesce(u.raw_user_meta_data ->> 'phone', ''), 30),
         left(coalesce(u.raw_user_meta_data ->> 'address', ''), 300)
  from auth.users u
  where u.id = v_user
  on conflict (user_id) do nothing;

  select * into v_row
  from public.customer_accounts
  where user_id = v_user;

  return v_row;
end;
$$;

revoke all on function public.ensure_customer_account() from public, anon;

-- ---------------------------------------------------------------------
-- 4. Who can see a shop's products
--    Customers see listed shops and shops they belong to.
--    Owners never see other shops' products.
-- ---------------------------------------------------------------------
create or replace function public.customer_can_view_seller(p_seller_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = pg_catalog, public
as $$
  select exists (
    select 1
    from public.user_roles r
    where r.user_id = auth.uid()
      and r.role = 'customer'
  )
  and exists (
    select 1
    from public.businesses b
    where b.owner_user_id = p_seller_user_id
      and b.portal_enabled = true
      and (
        b.marketplace_listed = true
        or exists (
          select 1 from public.customers c
          where c.user_id = p_seller_user_id
            and c.portal_user_id = auth.uid()
        )
      )
  );
$$;

-- ---------------------------------------------------------------------
-- 5. Marketplace shops list (for the customer home page)
-- ---------------------------------------------------------------------
create or replace function public.marketplace_shops()
returns table (
  owner_user_id uuid,
  name text,
  logo_path text,
  pickup_enabled boolean,
  delivery_enabled boolean,
  delivery_fee numeric,
  pickup_address text,
  product_count bigint,
  is_member boolean
)
language plpgsql
stable
security definer
set search_path = pg_catalog, public
as $$
begin
  if not exists (
    select 1 from public.user_roles
    where user_id = auth.uid() and role = 'customer'
  ) then
    raise exception 'Only customer accounts can browse the marketplace.';
  end if;

  return query
    select b.owner_user_id, b.name, b.logo_path,
           b.pickup_enabled, b.delivery_enabled, b.delivery_fee,
           b.pickup_address,
           (select count(*) from public.products p
             where p.user_id = b.owner_user_id),
           exists (
             select 1 from public.customers c
             where c.user_id = b.owner_user_id
               and c.portal_user_id = auth.uid()
           )
    from public.businesses b
    where b.portal_enabled = true
      and (
        b.marketplace_listed = true
        or exists (
          select 1 from public.customers c
          where c.user_id = b.owner_user_id
            and c.portal_user_id = auth.uid()
        )
      )
      and exists (
        select 1 from public.products p
        where p.user_id = b.owner_user_id
      )
    order by b.name;
end;
$$;

revoke all on function public.marketplace_shops() from public, anon;
grant execute on function public.marketplace_shops() to authenticated;

-- ---------------------------------------------------------------------
-- 6. Customer profile (same columns as before, now from the account)
--    Business fields come from the first shop joined (may be null).
-- ---------------------------------------------------------------------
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
  pickup_address text,
  shop_count bigint
)
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_account public.customer_accounts%rowtype;
begin
  v_account := public.ensure_customer_account();

  return query
    select first_shop.id,
           v_account.name, v_account.phone, v_account.address,
           first_shop.business_name,
           v_account.avatar_path,
           first_shop.logo_path,
           first_shop.pickup_enabled, first_shop.delivery_enabled,
           first_shop.delivery_fee, first_shop.pickup_address,
           (select count(*) from public.customers c2
             where c2.portal_user_id = v_account.user_id)
    from (select 1) one
    left join lateral (
      select c.id, b.name as business_name, b.logo_path,
             b.pickup_enabled, b.delivery_enabled, b.delivery_fee,
             b.pickup_address
      from public.customers c
      join public.businesses b
        on b.owner_user_id = c.user_id
       and b.portal_enabled = true
      where c.portal_user_id = v_account.user_id
      order by c.created_at
      limit 1
    ) first_shop on true;
end;
$$;

revoke all on function public.my_customer_profile() from public, anon;
grant execute on function public.my_customer_profile() to authenticated;

create or replace function public.update_my_customer_profile(
  p_name text,
  p_phone text,
  p_address text
)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
begin
  perform public.ensure_customer_account();
  perform public.check_customer_details(p_name, p_phone, p_address);

  update public.customer_accounts
  set name = trim(p_name),
      phone = trim(p_phone),
      address = trim(p_address),
      updated_at = now()
  where user_id = auth.uid();

  -- Keep every shop's copy up to date
  update public.customers
  set name = trim(p_name),
      phone = trim(p_phone),
      address = trim(p_address)
  where portal_user_id = auth.uid();
end;
$$;

create or replace function public.update_my_customer_avatar(p_avatar_path text)
returns text
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_old text;
begin
  perform public.ensure_customer_account();

  if p_avatar_path is not null
     and p_avatar_path not like auth.uid()::text || '/avatar/%' then
    raise exception 'Invalid picture file.';
  end if;

  select avatar_path into v_old
  from public.customer_accounts
  where user_id = auth.uid()
  for update;

  update public.customer_accounts
  set avatar_path = p_avatar_path,
      updated_at = now()
  where user_id = auth.uid();

  update public.customers
  set avatar_path = p_avatar_path
  where portal_user_id = auth.uid();

  return v_old;
end;
$$;

-- ---------------------------------------------------------------------
-- 7. Join with a shop code (now allowed for more than one shop)
-- ---------------------------------------------------------------------
create or replace function public.join_business(
  p_join_code text,
  p_name text,
  p_phone text,
  p_address text
)
returns text
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_user_id uuid := auth.uid();
  v_business public.businesses%rowtype;
begin
  perform public.ensure_customer_account();

  select *
    into v_business
  from public.businesses
  where join_code = upper(trim(coalesce(p_join_code, '')))
    and portal_enabled = true;

  if not found then
    raise exception 'Shop code not found. Please check it and try again.';
  end if;

  if exists (
    select 1 from public.customers
    where user_id = v_business.owner_user_id
      and portal_user_id = v_user_id
  ) then
    return v_business.name; -- already a member: nothing to do
  end if;

  perform public.check_customer_details(p_name, p_phone, p_address);

  -- Save the details on the account too (first time they are entered)
  update public.customer_accounts
  set name = case when name = '' then trim(p_name) else name end,
      phone = case when phone = '' then trim(p_phone) else phone end,
      address = case when address = '' then trim(p_address) else address end
  where user_id = v_user_id;

  insert into public.customers (
    user_id, name, phone, address, channel, portal_user_id, avatar_path
  )
  select v_business.owner_user_id,
         trim(p_name), trim(p_phone), trim(p_address),
         'Customer Portal', v_user_id, a.avatar_path
  from public.customer_accounts a
  where a.user_id = v_user_id;

  return v_business.name;
end;
$$;

-- ---------------------------------------------------------------------
-- 8. Invitation accept: block only if already in THAT shop
-- ---------------------------------------------------------------------
create or replace function public.accept_customer_portal_invitation(
  p_token text,
  p_name text default null,
  p_phone text default null,
  p_address text default null
)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid := auth.uid();
  v_token uuid;
  v_invitation public.customer_portal_invitations%rowtype;
  v_account public.customer_accounts%rowtype;
  v_customer_id uuid;
  v_customer_name text;
begin
  if v_user_id is null then
    raise exception 'Please sign in before accepting an invitation.';
  end if;

  if p_token is null or length(trim(p_token)) = 0 then
    raise exception 'Invitation code is required.';
  end if;

  begin
    v_token := trim(p_token)::uuid;
  exception when invalid_text_representation then
    raise exception 'Invalid invitation code.';
  end;

  v_account := public.ensure_customer_account();

  select *
    into v_invitation
  from public.customer_portal_invitations
  where token = v_token
  for update;

  if not found then
    raise exception 'Invitation code is invalid.';
  end if;

  if v_invitation.used_at is not null then
    raise exception 'This invitation has already been used.';
  end if;

  if v_invitation.revoked_at is not null then
    raise exception 'This invitation has been revoked.';
  end if;

  if v_invitation.expires_at <= now() then
    raise exception 'This invitation has expired.';
  end if;

  if not exists (
    select 1 from public.businesses
    where owner_user_id = v_invitation.owner_user_id
      and portal_enabled = true
  ) then
    raise exception 'This shop is not accepting customers right now.';
  end if;

  if exists (
    select 1 from public.customers
    where user_id = v_invitation.owner_user_id
      and portal_user_id = v_user_id
  ) then
    raise exception 'You are already a customer of this shop.';
  end if;

  if v_invitation.customer_id is not null then
    -- Invitation for an existing customer record
    update public.customers
    set portal_user_id = v_user_id,
        avatar_path = coalesce(v_account.avatar_path, avatar_path)
    where id = v_invitation.customer_id
      and user_id = v_invitation.owner_user_id
      and portal_user_id is null
    returning id, name into v_customer_id, v_customer_name;

    if not found then
      raise exception 'This customer is already linked or is unavailable.';
    end if;
  else
    -- Invitation for a brand-new customer
    perform public.check_customer_details(p_name, p_phone, p_address);

    update public.customer_accounts
    set name = case when name = '' then trim(p_name) else name end,
        phone = case when phone = '' then trim(p_phone) else phone end,
        address = case when address = '' then trim(p_address) else address end
    where user_id = v_user_id;

    insert into public.customers (
      user_id, name, phone, address, channel, portal_user_id, avatar_path
    )
    values (
      v_invitation.owner_user_id,
      trim(p_name),
      trim(p_phone),
      trim(p_address),
      'Customer Portal',
      v_user_id,
      v_account.avatar_path
    )
    returning id, name into v_customer_id, v_customer_name;
  end if;

  update public.customer_portal_invitations
  set used_at = now(),
      customer_id = v_customer_id
  where id = v_invitation.id;

  return v_customer_name;
end;
$$;

revoke all on function public.accept_customer_portal_invitation(text, text, text, text)
  from public, anon;
grant execute on function public.accept_customer_portal_invitation(text, text, text, text)
  to authenticated;

-- ---------------------------------------------------------------------
-- 9. Checkout from any shop
--    p_seller_user_id = the shop. First order auto-joins the shop.
-- ---------------------------------------------------------------------
drop function if exists public.customer_checkout(text, text, jsonb, text, text);

create function public.customer_checkout(
  p_payment_method text,
  p_notes text,
  p_items jsonb,
  p_fulfillment text default 'pickup',
  p_delivery_address text default null,
  p_seller_user_id uuid default null
)
returns uuid
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_customer_user_id uuid := auth.uid();
  v_account public.customer_accounts%rowtype;
  v_seller_user_id uuid := p_seller_user_id;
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
  v_account := public.ensure_customer_account();

  if nullif(trim(coalesce(p_payment_method, '')), '') is null then
    raise exception 'Please select a payment method';
  end if;

  if p_items is null
     or jsonb_typeof(p_items) <> 'array'
     or jsonb_array_length(p_items) = 0 then
    raise exception 'Your cart is empty';
  end if;

  -- Older app versions send no shop: use the only shop they belong to
  if v_seller_user_id is null then
    select c.user_id into v_seller_user_id
    from public.customers c
    where c.portal_user_id = v_customer_user_id
    order by c.created_at
    limit 1;
  end if;

  if v_seller_user_id is null then
    raise exception 'Please choose a shop first.';
  end if;

  select * into v_business
  from public.businesses
  where owner_user_id = v_seller_user_id
    and portal_enabled = true;

  if not found then
    raise exception 'This shop is not taking online orders.';
  end if;

  -- Already this shop's customer?
  select c.id, c.address
    into v_customer_id, v_customer_address
  from public.customers c
  where c.user_id = v_seller_user_id
    and c.portal_user_id = v_customer_user_id
  for share;

  if v_customer_id is null then
    -- New shop: only listed shops can be joined by ordering
    if not v_business.marketplace_listed then
      raise exception 'This shop needs a shop code to join.';
    end if;

    perform public.check_customer_details(
      v_account.name, v_account.phone, v_account.address
    );

    insert into public.customers (
      user_id, name, phone, address, channel, portal_user_id, avatar_path
    )
    values (
      v_seller_user_id, v_account.name, v_account.phone, v_account.address,
      'Customer Portal', v_customer_user_id, v_account.avatar_path
    )
    on conflict (user_id, portal_user_id)
      where portal_user_id is not null
      do nothing;

    select c.id, c.address
      into v_customer_id, v_customer_address
    from public.customers c
    where c.user_id = v_seller_user_id
      and c.portal_user_id = v_customer_user_id;
  end if;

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

revoke all on function public.customer_checkout(text, text, jsonb, text, text, uuid)
  from public, anon;
grant execute on function public.customer_checkout(text, text, jsonb, text, text, uuid)
  to authenticated;

-- ---------------------------------------------------------------------
-- 10. Owner: read and change the marketplace switch
-- ---------------------------------------------------------------------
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
  pickup_address text,
  marketplace_listed boolean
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
           b.pickup_address, b.marketplace_listed
    from public.businesses b
    where b.owner_user_id = auth.uid();
end;
$$;

revoke all on function public.my_business() from public, anon;
grant execute on function public.my_business() to authenticated;

create or replace function public.update_my_business_marketplace(p_listed boolean)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
begin
  if not exists (
    select 1 from public.user_roles
    where user_id = auth.uid() and role = 'owner'
  ) then
    raise exception 'Only business owners can change this.';
  end if;

  update public.businesses
  set marketplace_listed = coalesce(p_listed, true)
  where owner_user_id = auth.uid();
end;
$$;

revoke all on function public.update_my_business_marketplace(boolean) from public, anon;
grant execute on function public.update_my_business_marketplace(boolean) to authenticated;

revoke all on function public.join_business(text, text, text, text) from public, anon;
grant execute on function public.join_business(text, text, text, text) to authenticated;
revoke all on function public.update_my_customer_profile(text, text, text) from public, anon;
grant execute on function public.update_my_customer_profile(text, text, text) to authenticated;
revoke all on function public.update_my_customer_avatar(text) from public, anon;
grant execute on function public.update_my_customer_avatar(text) to authenticated;