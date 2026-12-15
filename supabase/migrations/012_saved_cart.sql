-- =====================================================================
-- 012_saved_cart.sql
-- Saves each customer's cart in the database, so it is still there
-- after signing out and in again, and on any phone, tablet or computer.
--
-- The cart only remembers WHICH products and HOW MANY.
-- Prices, stock and shop rules are still checked by customer_checkout.
-- Safe to run once after 011.
-- =====================================================================

create table if not exists public.customer_cart_items (
  user_id uuid not null default auth.uid()
    references auth.users(id) on delete cascade,
  product_id uuid not null
    references public.products(id) on delete cascade,
  quantity integer not null check (quantity between 1 and 999),
  updated_at timestamptz not null default now(),
  primary key (user_id, product_id)
);

alter table public.customer_cart_items enable row level security;

-- Is the signed-in user a customer?
create or replace function public.is_customer()
returns boolean
language sql
stable
security definer
set search_path = pg_catalog, public
as $$
  select exists (
    select 1 from public.user_roles
    where user_id = auth.uid() and role = 'customer'
  );
$$;

revoke all on function public.is_customer() from public, anon;
grant execute on function public.is_customer() to authenticated;

drop policy if exists "customers read own cart" on public.customer_cart_items;
create policy "customers read own cart"
  on public.customer_cart_items
  for select
  to authenticated
  using (user_id = auth.uid());

-- Add / change: only my own rows, only products I am allowed to see
drop policy if exists "customers add to own cart" on public.customer_cart_items;
create policy "customers add to own cart"
  on public.customer_cart_items
  for insert
  to authenticated
  with check (
    user_id = auth.uid()
    and public.is_customer()
    and exists (
      select 1 from public.products p
      where p.id = product_id
        and public.customer_can_view_seller(p.user_id)
    )
  );

drop policy if exists "customers change own cart" on public.customer_cart_items;
create policy "customers change own cart"
  on public.customer_cart_items
  for update
  to authenticated
  using (user_id = auth.uid())
  with check (
    user_id = auth.uid()
    and exists (
      select 1 from public.products p
      where p.id = product_id
        and public.customer_can_view_seller(p.user_id)
    )
  );

drop policy if exists "customers remove from own cart" on public.customer_cart_items;
create policy "customers remove from own cart"
  on public.customer_cart_items
  for delete
  to authenticated
  using (user_id = auth.uid());

grant select, insert, update, delete on public.customer_cart_items to authenticated;