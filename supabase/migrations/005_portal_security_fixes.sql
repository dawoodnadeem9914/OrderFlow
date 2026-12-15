begin;

-- ------------------------------------------------------------
-- 1. Helper: is the signed-in user an owner?
-- ------------------------------------------------------------

create or replace function public.is_owner()
returns boolean
language sql
stable
security definer
set search_path = pg_catalog, public
as $$
  select exists (
    select 1
    from public.user_roles
    where user_id = auth.uid()
      and role = 'owner'
  );
$$;

revoke all on function public.is_owner() from public, anon;
grant execute on function public.is_owner() to authenticated;

-- ------------------------------------------------------------
-- 2. Owner-only write policies
--    Customer read policies from migration 001 are not touched.
-- ------------------------------------------------------------

-- Customers
drop policy if exists "own customers" on public.customers;
create policy "own customers"
  on public.customers
  for all
  to authenticated
  using (user_id = auth.uid() and public.is_owner())
  with check (user_id = auth.uid() and public.is_owner());

-- Products
drop policy if exists "own products" on public.products;
create policy "own products"
  on public.products
  for all
  to authenticated
  using (user_id = auth.uid() and public.is_owner())
  with check (user_id = auth.uid() and public.is_owner());

-- Orders
-- "own orders" (FOR ALL) is the old policy from the first schema.
-- If it still exists it would let owners edit/delete cancelled
-- orders, so it is removed here.
drop policy if exists "own orders" on public.orders;
drop policy if exists "read own orders" on public.orders;
drop policy if exists "insert own orders" on public.orders;
drop policy if exists "update own orders" on public.orders;
drop policy if exists "delete non-cancelled own orders" on public.orders;

create policy "read own orders"
  on public.orders
  for select
  to authenticated
  using (user_id = auth.uid() and public.is_owner());

-- customer_user_id must be empty on direct inserts.
-- Only customer_checkout() (server-side) sets it.
create policy "insert own orders"
  on public.orders
  for insert
  to authenticated
  with check (
    user_id = auth.uid()
    and public.is_owner()
    and customer_user_id is null
  );

create policy "update own orders"
  on public.orders
  for update
  to authenticated
  using (
    user_id = auth.uid()
    and public.is_owner()
    and status <> 'cancelled'
  )
  with check (
    user_id = auth.uid()
    and public.is_owner()
    and status <> 'cancelled'
  );

create policy "delete non-cancelled own orders"
  on public.orders
  for delete
  to authenticated
  using (
    user_id = auth.uid()
    and public.is_owner()
    and status <> 'cancelled'
  );

-- Order items
drop policy if exists "own order items" on public.order_items;
create policy "own order items"
  on public.order_items
  for all
  to authenticated
  using (
    public.is_owner()
    and exists (
      select 1
      from public.orders o
      where o.id = order_id
        and o.user_id = auth.uid()
    )
  )
  with check (
    public.is_owner()
    and exists (
      select 1
      from public.orders o
      where o.id = order_id
        and o.user_id = auth.uid()
    )
  );

-- Portal settings
drop policy if exists "owner manages customer portal settings"
  on public.customer_portal_settings;
create policy "owner manages customer portal settings"
  on public.customer_portal_settings
  for all
  to authenticated
  using (seller_user_id = auth.uid() and public.is_owner())
  with check (seller_user_id = auth.uid() and public.is_owner());

-- ------------------------------------------------------------
-- 3. Stock trigger: same as migration 003, except the DELETE
--    branch checks ownership through the product (like the
--    pre-portal version did), so deleting a whole order works.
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
        from public.customer_portal_settings s
        join public.customers c
          on c.user_id = s.seller_user_id
        where s.id = true
          and s.enabled = true
          and s.seller_user_id = v_order_user_id
          and c.id = v_order_customer_id
          and c.portal_user_id = auth.uid()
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

    -- During an edit the order still exists.
    -- During a whole-order delete it is already gone, so these
    -- stay null and the movement is saved without an order link.
    select o.id, o.status
      into v_reference_order_id, v_order_status
    from public.orders o
    where o.id = old.order_id;

    -- cancel_order() already restored this stock.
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

    -- Only the owner of the product may restore its stock.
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
-- 4. Invitations: same as migration 004, except a second owner
--    can no longer take over the portal.
-- ------------------------------------------------------------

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
  v_current_seller uuid;
  v_token uuid;
begin
  if v_owner_id is null then
    raise exception 'You must be logged in.';
  end if;

  if not exists (
    select 1
    from public.user_roles
    where user_id = v_owner_id
      and role = 'owner'
  ) then
    raise exception 'Only business owners can create invitations.';
  end if;

  if not exists (
    select 1
    from public.customers
    where id = p_customer_id
      and user_id = v_owner_id
  ) then
    raise exception 'Customer not found.';
  end if;

  if exists (
    select 1
    from public.customers
    where id = p_customer_id
      and portal_user_id is not null
  ) then
    raise exception 'This customer already has a linked account.';
  end if;

  -- The portal serves one business. If another owner account
  -- already runs it, stop instead of disconnecting its customers.
  select seller_user_id
    into v_current_seller
  from public.customer_portal_settings
  where id = true
  for update;

  if v_current_seller is not null
     and v_current_seller <> v_owner_id then
    raise exception 'The customer portal is already connected to another owner account.';
  end if;

  insert into public.customer_portal_settings (id, seller_user_id, enabled)
  values (true, v_owner_id, true)
  on conflict (id)
  do update set enabled = true;

  -- Revoke previous unused invitations for this customer.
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

-- accept_customer_portal_invitation(text) is unchanged, but its
-- anon permission is tightened to match the other functions.
revoke all on function public.accept_customer_portal_invitation(text)
  from public, anon;
grant execute on function public.accept_customer_portal_invitation(text)
  to authenticated;

-- ------------------------------------------------------------
-- 5. Small helper for the app: is this customer account linked?
--    Lets the Customer Portal show "Enter invitation code" first.
-- ------------------------------------------------------------

create or replace function public.my_customer_profile()
returns table (
  customer_id uuid,
  name text,
  phone text,
  address text
)
language sql
stable
security definer
set search_path = pg_catalog, public
as $$
  select c.id, c.name, c.phone, c.address
  from public.customers c
  join public.customer_portal_settings s
    on s.seller_user_id = c.user_id
   and s.id = true
   and s.enabled = true
  where c.portal_user_id = auth.uid();
$$;

revoke all on function public.my_customer_profile() from public, anon;
grant execute on function public.my_customer_profile() to authenticated;

commit;

-- ============================================================
-- END OF MIGRATION 005
-- ============================================================
