
-- OrderFlow Customer Portal Foundation
-- Migration 001: Additive changes only

begin;

-- 1. Link customer records to Supabase Auth accounts.
alter table public.customers
add column if not exists portal_user_id uuid
references auth.users(id) on delete set null;

create unique index if not exists idx_customers_portal_user_id
on public.customers(portal_user_id)
where portal_user_id is not null;

-- 2. Identify the customer account that placed each order.
alter table public.orders
add column if not exists customer_user_id uuid
references auth.users(id) on delete set null;

create index if not exists idx_orders_customer_user_id
on public.orders(customer_user_id);

-- 3. Single-business customer portal configuration.
create table if not exists public.customer_portal_settings (
    id boolean primary key default true check (id = true),
    seller_user_id uuid not null unique
        references auth.users(id) on delete cascade,
    enabled boolean not null default false,
    created_at timestamptz not null default now()
);

alter table public.customer_portal_settings
enable row level security;

drop policy if exists "owner manages customer portal settings"
on public.customer_portal_settings;

create policy "owner manages customer portal settings"
on public.customer_portal_settings
for all to authenticated
using (seller_user_id = auth.uid())
with check (seller_user_id = auth.uid());

-- 4. Secure helper: check whether a customer belongs to this seller.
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
        from public.customer_portal_settings s
        join public.customers c
          on c.user_id = s.seller_user_id
        where s.seller_user_id = p_seller_user_id
          and s.enabled = true
          and c.portal_user_id = auth.uid()
    );
$$;

revoke all on function public.customer_can_view_seller(uuid)
from public, anon, authenticated;

grant execute on function public.customer_can_view_seller(uuid)
to authenticated;

-- 5. Customers can read only their linked customer profile.
drop policy if exists "customers read linked profile"
on public.customers;

create policy "customers read linked profile"
on public.customers
for select to authenticated
using (portal_user_id = auth.uid());

-- 6. Customers can browse products from their configured business.
drop policy if exists "customers read portal products"
on public.products;

create policy "customers read portal products"
on public.products
for select to authenticated
using (public.customer_can_view_seller(user_id));

-- 7. Customers can read only their own orders.
drop policy if exists "customers read own orders"
on public.orders;

create policy "customers read own orders"
on public.orders
for select to authenticated
using (customer_user_id = auth.uid());

-- 8. Customers can read items belonging to their own orders.
drop policy if exists "customers read own order items"
on public.order_items;

create policy "customers read own order items"
on public.order_items
for select to authenticated
using (
    exists (
        select 1
        from public.orders o
        where o.id = order_items.order_id
          and o.customer_user_id = auth.uid()
    )
);

commit;