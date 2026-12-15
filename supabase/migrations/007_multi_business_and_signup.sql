-- ============================================================
-- 007_multi_business_and_signup.sql
-- OrderFlow: many businesses, owner/customer sign-up,
--            shop join codes, new-customer invitations,
--            customer profile editing
--
-- 1. New table "businesses": one row per business owner, with a
--    business name and a short JOIN CODE (e.g. K7MP2Q).
-- 2. The old single-business table customer_portal_settings is
--    replaced by "businesses" and removed. Every existing owner
--    account gets its own business, with the portal switched on.
-- 3. Sign-up: the app sends account_type 'owner' or 'customer'.
--    Owner  -> role 'owner' + their own business is created.
--    Customer -> role 'customer' (same as before).
--    Roles are still set ONLY by the database, never by the app.
-- 4. Customers can join a business with its join code and their
--    name, phone and address (join_business). They can order at once.
-- 5. Owners can invite a NEW customer who is not in their list yet.
--    The customer record is created when the invitation is accepted.
-- 6. Owners can list and revoke their invitations, rename their
--    business and get a new join code.
-- 7. Customers can update their own name, phone and address.
--
-- Every owner only ever sees and changes their own business.
-- No orders, products, customers or stock records are deleted.
-- Safe to run more than once.
-- ============================================================

begin;

-- ------------------------------------------------------------
-- 1. Businesses table
-- ------------------------------------------------------------

create table if not exists public.businesses (
  owner_user_id uuid primary key
    references auth.users(id) on delete cascade,
  name text not null
    check (length(trim(name)) between 1 and 80),
  join_code text not null unique,
  portal_enabled boolean not null default true,
  created_at timestamptz not null default now()
);

alter table public.businesses enable row level security;

revoke all on public.businesses from public, anon, authenticated;
grant select on public.businesses to authenticated;

drop policy if exists "owners read own business" on public.businesses;
create policy "owners read own business"
  on public.businesses
  for select
  to authenticated
  using (owner_user_id = auth.uid());

-- ------------------------------------------------------------
-- 2. Join code generator (6 characters, no 0/O/1/I/L)
-- ------------------------------------------------------------

create or replace function public.generate_join_code()
returns text
language plpgsql
volatile
set search_path = pg_catalog, public
as $$
declare
  v_alphabet constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  v_bytes bytea;
  v_code text;
  i integer;
begin
  loop
    v_bytes := uuid_send(gen_random_uuid());
    v_code := '';

    for i in 0..5 loop
      v_code := v_code
        || substr(v_alphabet, (get_byte(v_bytes, i) % 31) + 1, 1);
    end loop;

    exit when not exists (
      select 1 from public.businesses where join_code = v_code
    );
  end loop;

  return v_code;
end;
$$;

revoke all on function public.generate_join_code()
  from public, anon, authenticated;

-- ------------------------------------------------------------
-- 3. Give every existing owner a business
-- ------------------------------------------------------------

insert into public.businesses (owner_user_id, name, join_code)
select ur.user_id, 'My Business', public.generate_join_code()
from public.user_roles ur
where ur.role = 'owner'
  and not exists (
    select 1 from public.businesses b where b.owner_user_id = ur.user_id
  );

-- ------------------------------------------------------------
-- 4. Sign-up trigger: owner or customer
-- ------------------------------------------------------------

create or replace function public.handle_new_user_role()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_type text := coalesce(new.raw_user_meta_data ->> 'account_type', 'customer');
  v_business text := nullif(trim(coalesce(new.raw_user_meta_data ->> 'business_name', '')), '');
begin
  if v_type = 'owner' then
    insert into public.user_roles (user_id, role)
    values (new.id, 'owner')
    on conflict (user_id) do nothing;

    insert into public.businesses (owner_user_id, name, join_code)
    values (
      new.id,
      left(coalesce(v_business, 'My Business'), 80),
      public.generate_join_code()
    )
    on conflict (owner_user_id) do nothing;
  else
    insert into public.user_roles (user_id, role)
    values (new.id, 'customer')
    on conflict (user_id) do nothing;
  end if;

  return new;
end;
$$;

revoke all on function public.handle_new_user_role()
  from public, anon, authenticated;

-- ------------------------------------------------------------
-- 5. Customers see products of the business they joined
-- ------------------------------------------------------------

create or replace function public.customer_can_view_seller(
  p_seller_user_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = pg_catalog, public
as $$
  select exists (
    select 1
    from public.customers c
    join public.businesses b
      on b.owner_user_id = c.user_id
    where c.user_id = p_seller_user_id
      and c.portal_user_id = auth.uid()
      and b.portal_enabled = true
  );
$$;

revoke all on function public.customer_can_view_seller(uuid)
  from public, anon;
grant execute on function public.customer_can_view_seller(uuid)
  to authenticated;

-- ------------------------------------------------------------
-- 6. Stock trigger: same as 005, customer check uses businesses
-- ------------------------------------------------------------

create or replace function public.adjust_stock()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_product public.products%rowtype;
  v_order_user_id uuid;
  v_order_customer_user_id uuid;
  v_order_customer_id uuid;
  v_order_status text;
  v_stock_after integer;
  v_reference_order_id uuid;
begin
  if auth.uid() is null then
    raise exception 'You must be logged in';
  end if;

  if tg_op = 'INSERT' then

    if new.product_id is null then
      raise exception 'Order item must be linked to a product';
    end if;

    select o.user_id, o.customer_user_id, o.customer_id, o.status
      into v_order_user_id, v_order_customer_user_id,
           v_order_customer_id, v_order_status
    from public.orders o
    where o.id = new.order_id;

    if v_order_user_id is null then
      raise exception 'Order not found';
    end if;

    -- Normal owner order
    if v_order_user_id = auth.uid() then
      null;

    -- Customer portal order (created by customer_checkout)
    elsif v_order_customer_user_id = auth.uid()
      and exists (
        select 1
        from public.customers c
        join public.businesses b
          on b.owner_user_id = c.user_id
        where c.id = v_order_customer_id
          and c.user_id = v_order_user_id
          and c.portal_user_id = auth.uid()
          and b.portal_enabled = true
      )
      and exists (
        select 1
        from public.user_roles ur
        where ur.user_id = auth.uid()
          and ur.role = 'customer'
      )
    then
      null;

    else
      raise exception 'Order not found or access denied';
    end if;

    if v_order_status = 'cancelled' then
      raise exception 'Cannot add items to a cancelled order';
    end if;

    select p.*
      into v_product
    from public.products p
    where p.id = new.product_id
      and p.user_id = v_order_user_id
    for update;

    if not found then
      raise exception 'Product not found for this seller';
    end if;

    if new.quantity is null or new.quantity <= 0 then
      raise exception 'Quantity must be greater than zero';
    end if;

    if v_product.stock < new.quantity then
      raise exception 'Not enough stock for %', v_product.name;
    end if;

    update public.products
      set stock = stock - new.quantity
    where id = v_product.id
    returning stock into v_stock_after;

    insert into public.stock_movements (
      user_id, product_id, product_name, movement_type, quantity,
      stock_before, stock_after, reason, reference_order_id, created_by
    )
    values (
      v_order_user_id, v_product.id, v_product.name, 'order_deduction',
      new.quantity, v_product.stock, v_stock_after,
      'Stock deducted for order', new.order_id, auth.uid()
    );

    return null;

  elsif tg_op = 'DELETE' then

    if old.product_id is null then
      return null;
    end if;

    select o.id, o.status
      into v_reference_order_id, v_order_status
    from public.orders o
    where o.id = old.order_id;

    if v_order_status = 'cancelled' then
      return null;
    end if;

    select p.*
      into v_product
    from public.products p
    where p.id = old.product_id
    for update;

    if not found then
      return null;
    end if;

    if v_product.user_id is distinct from auth.uid() then
      raise exception 'You are not allowed to restore stock for this product';
    end if;

    update public.products
      set stock = stock + old.quantity
    where id = v_product.id
    returning stock into v_stock_after;

    insert into public.stock_movements (
      user_id, product_id, product_name, movement_type, quantity,
      stock_before, stock_after, reason, reference_order_id, created_by
    )
    values (
      v_product.user_id, v_product.id, old.product_name,
      'order_restoration', old.quantity, v_product.stock, v_stock_after,
      'Stock restored from order change or deletion',
      v_reference_order_id, auth.uid()
    );

    return null;
  end if;

  return null;
end;
$$;

revoke all on function public.adjust_stock()
  from public, anon, authenticated;

-- ------------------------------------------------------------
-- 7. Customer checkout: seller comes from the customer's own
--    linked record (no more single-business setting)
-- ------------------------------------------------------------

create or replace function public.customer_checkout(
  p_payment_method text,
  p_notes text,
  p_items jsonb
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

  select c.id, c.user_id
    into v_customer_id, v_seller_user_id
  from public.customers c
  join public.businesses b
    on b.owner_user_id = c.user_id
  where c.portal_user_id = v_customer_user_id
    and b.portal_enabled = true
  for share of c;

  if v_customer_id is null then
    raise exception 'Your account is not linked to a shop';
  end if;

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
    payment_method, notes, total
  )
  values (
    v_seller_user_id, v_customer_id, v_customer_user_id, 'pending', 'unpaid',
    trim(p_payment_method),
    nullif(trim(coalesce(p_notes, '')), ''),
    v_total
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

revoke all on function public.customer_checkout(text, text, jsonb)
  from public, anon;
grant execute on function public.customer_checkout(text, text, jsonb)
  to authenticated;

-- ------------------------------------------------------------
-- 8. Shared helper: check a customer's details
-- ------------------------------------------------------------

create or replace function public.check_customer_details(
  p_name text,
  p_phone text,
  p_address text
)
returns void
language plpgsql
immutable
set search_path = pg_catalog, public
as $$
begin
  if nullif(trim(coalesce(p_name, '')), '') is null then
    raise exception 'Please enter your full name.';
  end if;

  if nullif(trim(coalesce(p_phone, '')), '') is null then
    raise exception 'Please enter your phone number.';
  end if;

  if nullif(trim(coalesce(p_address, '')), '') is null then
    raise exception 'Please enter your delivery address.';
  end if;

  if length(trim(p_name)) > 100
     or length(trim(p_phone)) > 30
     or length(trim(p_address)) > 300 then
    raise exception 'Name, phone or address is too long.';
  end if;
end;
$$;

revoke all on function public.check_customer_details(text, text, text)
  from public, anon, authenticated;

-- ------------------------------------------------------------
-- 9. CUSTOMER: join a business with its join code
-- ------------------------------------------------------------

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
  if v_user_id is null then
    raise exception 'Please sign in first.';
  end if;

  if not exists (
    select 1 from public.user_roles
    where user_id = v_user_id and role = 'customer'
  ) then
    raise exception 'This account is not a customer account.';
  end if;

  if exists (
    select 1 from public.customers where portal_user_id = v_user_id
  ) then
    raise exception 'Your account is already linked to a shop.';
  end if;

  select *
    into v_business
  from public.businesses
  where join_code = upper(trim(coalesce(p_join_code, '')))
    and portal_enabled = true;

  if not found then
    raise exception 'Shop code not found. Please check it and try again.';
  end if;

  perform public.check_customer_details(p_name, p_phone, p_address);

  insert into public.customers (
    user_id, name, phone, address, channel, portal_user_id
  )
  values (
    v_business.owner_user_id,
    trim(p_name),
    trim(p_phone),
    trim(p_address),
    'Customer Portal',
    v_user_id
  );

  return v_business.name;
end;
$$;

revoke all on function public.join_business(text, text, text, text)
  from public, anon;
grant execute on function public.join_business(text, text, text, text)
  to authenticated;

-- ------------------------------------------------------------
-- 10. Invitations: allow invitations for brand-new customers
-- ------------------------------------------------------------

alter table public.customer_portal_invitations
  alter column customer_id drop not null;

alter table public.customer_portal_invitations
  add column if not exists invitee_name text;

-- OWNER: invite an EXISTING customer (same as before, minus the
-- single-business setting)
create or replace function public.create_customer_portal_invitation(
  p_customer_id uuid
)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_owner_id uuid := auth.uid();
  v_token uuid;
begin
  if v_owner_id is null then
    raise exception 'You must be logged in.';
  end if;

  if not exists (
    select 1 from public.user_roles
    where user_id = v_owner_id and role = 'owner'
  ) then
    raise exception 'Only business owners can create invitations.';
  end if;

  if not exists (
    select 1 from public.customers
    where id = p_customer_id and user_id = v_owner_id
  ) then
    raise exception 'Customer not found.';
  end if;

  if exists (
    select 1 from public.customers
    where id = p_customer_id and portal_user_id is not null
  ) then
    raise exception 'This customer already has a linked account.';
  end if;

  insert into public.businesses (owner_user_id, name, join_code)
  values (v_owner_id, 'My Business', public.generate_join_code())
  on conflict (owner_user_id) do nothing;

  update public.customer_portal_invitations
  set revoked_at = now()
  where customer_id = p_customer_id
    and owner_user_id = v_owner_id
    and used_at is null
    and revoked_at is null;

  insert into public.customer_portal_invitations (customer_id, owner_user_id)
  values (p_customer_id, v_owner_id)
  returning token into v_token;

  return v_token::text;
end;
$$;

revoke all on function public.create_customer_portal_invitation(uuid)
  from public, anon;
grant execute on function public.create_customer_portal_invitation(uuid)
  to authenticated;

-- OWNER: invite a NEW customer (not in the customer list yet)
create or replace function public.create_new_customer_invitation(
  p_invitee_name text
)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_owner_id uuid := auth.uid();
  v_token uuid;
begin
  if v_owner_id is null then
    raise exception 'You must be logged in.';
  end if;

  if not exists (
    select 1 from public.user_roles
    where user_id = v_owner_id and role = 'owner'
  ) then
    raise exception 'Only business owners can create invitations.';
  end if;

  insert into public.businesses (owner_user_id, name, join_code)
  values (v_owner_id, 'My Business', public.generate_join_code())
  on conflict (owner_user_id) do nothing;

  insert into public.customer_portal_invitations (
    customer_id, owner_user_id, invitee_name
  )
  values (
    null,
    v_owner_id,
    coalesce(
      left(nullif(trim(coalesce(p_invitee_name, '')), ''), 100),
      'New customer'
    )
  )
  returning token into v_token;

  return v_token::text;
end;
$$;

revoke all on function public.create_new_customer_invitation(text)
  from public, anon;
grant execute on function public.create_new_customer_invitation(text)
  to authenticated;

-- CUSTOMER: accept an invitation.
-- Existing-customer invitation -> link to that record.
-- New-customer invitation      -> create a record from the details.
drop function if exists public.accept_customer_portal_invitation(text);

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

  if not exists (
    select 1 from public.user_roles
    where user_id = v_user_id and role = 'customer'
  ) then
    raise exception 'This account is not a customer account.';
  end if;

  if exists (
    select 1 from public.customers where portal_user_id = v_user_id
  ) then
    raise exception 'Your account is already linked to a shop.';
  end if;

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

  if v_invitation.customer_id is not null then
    -- Invitation for an existing customer record
    update public.customers
    set portal_user_id = v_user_id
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

    insert into public.customers (
      user_id, name, phone, address, channel, portal_user_id
    )
    values (
      v_invitation.owner_user_id,
      trim(p_name),
      trim(p_phone),
      trim(p_address),
      'Customer Portal',
      v_user_id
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

-- OWNER: list own invitations
create or replace function public.list_customer_portal_invitations()
returns table (
  id uuid,
  customer_id uuid,
  display_name text,
  is_new_customer boolean,
  token text,
  status text,
  expires_at timestamptz,
  created_at timestamptz,
  used_at timestamptz
)
language sql
stable
security definer
set search_path = pg_catalog, public
as $$
  select
    i.id,
    i.customer_id,
    coalesce(c.name, i.invitee_name, 'Customer'),
    (i.invitee_name is not null),
    i.token::text,
    case
      when i.used_at is not null then 'used'
      when i.revoked_at is not null then 'revoked'
      when i.expires_at <= now() then 'expired'
      else 'pending'
    end,
    i.expires_at,
    i.created_at,
    i.used_at
  from public.customer_portal_invitations i
  left join public.customers c on c.id = i.customer_id
  where i.owner_user_id = auth.uid()
    and exists (
      select 1 from public.user_roles
      where user_id = auth.uid() and role = 'owner'
    )
  order by i.created_at desc;
$$;

revoke all on function public.list_customer_portal_invitations()
  from public, anon;
grant execute on function public.list_customer_portal_invitations()
  to authenticated;

-- OWNER: revoke one of their own pending invitations
create or replace function public.revoke_customer_portal_invitation(
  p_invitation_id uuid
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.customer_portal_invitations
  set revoked_at = now()
  where id = p_invitation_id
    and owner_user_id = auth.uid()
    and used_at is null
    and revoked_at is null;

  if not found then
    raise exception 'Invitation not found or already used/revoked.';
  end if;
end;
$$;

revoke all on function public.revoke_customer_portal_invitation(uuid)
  from public, anon;
grant execute on function public.revoke_customer_portal_invitation(uuid)
  to authenticated;

-- ------------------------------------------------------------
-- 11. OWNER: their business (name + join code)
-- ------------------------------------------------------------

create or replace function public.my_business()
returns table (
  name text,
  join_code text,
  portal_enabled boolean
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
    select b.name, b.join_code, b.portal_enabled
    from public.businesses b
    where b.owner_user_id = auth.uid();
end;
$$;

revoke all on function public.my_business() from public, anon;
grant execute on function public.my_business() to authenticated;

drop function if exists public.update_my_business(text, boolean);

create or replace function public.update_my_business(
  p_name text
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if nullif(trim(coalesce(p_name, '')), '') is null then
    raise exception 'Please enter a business name.';
  end if;

  update public.businesses
  set name = left(trim(p_name), 80)
  where owner_user_id = auth.uid()
    and exists (
      select 1 from public.user_roles
      where user_id = auth.uid() and role = 'owner'
    );

  if not found then
    raise exception 'Business not found.';
  end if;
end;
$$;

revoke all on function public.update_my_business(text)
  from public, anon;
grant execute on function public.update_my_business(text)
  to authenticated;

-- A new code stops the old one from working (e.g. if it leaked).
create or replace function public.regenerate_join_code()
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_code text := public.generate_join_code();
begin
  update public.businesses
  set join_code = v_code
  where owner_user_id = auth.uid()
    and exists (
      select 1 from public.user_roles
      where user_id = auth.uid() and role = 'owner'
    );

  if not found then
    raise exception 'Business not found.';
  end if;

  return v_code;
end;
$$;

revoke all on function public.regenerate_join_code() from public, anon;
grant execute on function public.regenerate_join_code() to authenticated;

-- ------------------------------------------------------------
-- 12. CUSTOMER: own profile (read + update)
-- ------------------------------------------------------------

drop function if exists public.my_customer_profile();

create function public.my_customer_profile()
returns table (
  customer_id uuid,
  name text,
  phone text,
  address text,
  business_name text
)
language sql
stable
security definer
set search_path = pg_catalog, public
as $$
  select c.id, c.name, c.phone, c.address, b.name
  from public.customers c
  join public.businesses b
    on b.owner_user_id = c.user_id
   and b.portal_enabled = true
  where c.portal_user_id = auth.uid();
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
  if auth.uid() is null then
    raise exception 'Please sign in first.';
  end if;

  perform public.check_customer_details(p_name, p_phone, p_address);

  update public.customers
  set name = trim(p_name),
      phone = trim(p_phone),
      address = trim(p_address)
  where portal_user_id = auth.uid();

  if not found then
    raise exception 'Your account is not linked to a shop yet.';
  end if;
end;
$$;

revoke all on function public.update_my_customer_profile(text, text, text)
  from public, anon;
grant execute on function public.update_my_customer_profile(text, text, text)
  to authenticated;

-- ------------------------------------------------------------
-- 13. Remove the old single-business setting (now unused)
-- ------------------------------------------------------------

drop table if exists public.customer_portal_settings;

commit;

-- ============================================================
-- END OF MIGRATION 007
-- ============================================================