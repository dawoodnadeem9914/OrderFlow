-- OrderFlow schema. Paste into Supabase Dashboard > SQL Editor > Run.
create extension if not exists pgcrypto;

create table if not exists public.customers (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  name text not null,
  phone text,
  address text,
  channel text not null default 'WhatsApp',
  created_at timestamptz not null default now()
);

create table if not exists public.products (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  name text not null,
  price numeric(10,2) not null check (price >= 0),
  stock int not null default 0 check (stock >= 0),
  created_at timestamptz not null default now()
);

create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  customer_id uuid not null references public.customers(id) on delete restrict,
  status text not null default 'pending'
    check (status in ('pending','processing','shipped','completed')),
  payment_status text not null default 'unpaid'
    check (payment_status in ('unpaid','partial','paid')),
  payment_method text not null default 'cash',
  total numeric(10,2) not null default 0,
  notes text,
  created_at timestamptz not null default now()
);

create table if not exists public.order_items (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  product_id uuid references public.products(id) on delete set null,
  product_name text not null,
  unit_price numeric(10,2) not null,
  quantity int not null check (quantity > 0)
);

create index if not exists idx_orders_user on public.orders(user_id, created_at desc);
create index if not exists idx_items_order on public.order_items(order_id);

-- Row Level Security: every seller only sees their own data
alter table public.customers enable row level security;
alter table public.products enable row level security;
alter table public.orders enable row level security;
alter table public.order_items enable row level security;

create policy "own customers" on public.customers for all
  using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own products" on public.products for all
  using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own orders" on public.orders for all
  using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own order items" on public.order_items for all
  using (exists (select 1 from public.orders o where o.id = order_id and o.user_id = auth.uid()))
  with check (exists (select 1 from public.orders o where o.id = order_id and o.user_id = auth.uid()));

-- Keep stock in sync: deduct when an item is added, restore when removed
create or replace function public.adjust_stock() returns trigger
language plpgsql as $$
begin
  if tg_op = 'INSERT' then
    update public.products set stock = stock - new.quantity where id = new.product_id;
  elsif tg_op = 'DELETE' then
    update public.products set stock = stock + old.quantity where id = old.product_id;
  end if;
  return null;
end $$;

drop trigger if exists trg_adjust_stock on public.order_items;
create trigger trg_adjust_stock after insert or delete on public.order_items
  for each row execute function public.adjust_stock();

-- Create an order + its items in one transaction, validating stock
create or replace function public.create_order(
  p_customer_id uuid,
  p_payment_method text,
  p_payment_status text,
  p_notes text,
  p_items jsonb
) returns uuid
language plpgsql as $$
declare
  v_order uuid;
  v_item jsonb;
  v_prod public.products;
  v_qty int;
  v_total numeric(10,2) := 0;
begin
  if p_items is null or jsonb_array_length(p_items) = 0 then
    raise exception 'An order needs at least one item';
  end if;
  perform 1 from public.customers where id = p_customer_id;
  if not found then raise exception 'Customer not found'; end if;

  insert into public.orders (customer_id, payment_method, payment_status, notes)
  values (p_customer_id, p_payment_method, p_payment_status, p_notes)
  returning id into v_order;

  for v_item in select * from jsonb_array_elements(p_items) loop
    v_qty := (v_item->>'quantity')::int;
    select * into v_prod from public.products
      where id = (v_item->>'product_id')::uuid for update;
    if not found then raise exception 'Product not found'; end if;
    if v_prod.stock < v_qty then
      raise exception 'Not enough stock for %', v_prod.name;
    end if;
    insert into public.order_items (order_id, product_id, product_name, unit_price, quantity)
    values (v_order, v_prod.id, v_prod.name, v_prod.price, v_qty);
    v_total := v_total + v_prod.price * v_qty;
  end loop;

  update public.orders set total = v_total where id = v_order;
  return v_order;
end $$;
