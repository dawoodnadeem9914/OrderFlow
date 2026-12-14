
-- OrderFlow account roles
begin;

create table if not exists public.user_roles (
    user_id uuid primary key references auth.users(id) on delete cascade,
    role text not null default 'customer'
        check (role in ('owner', 'customer')),
    created_at timestamptz not null default now()
);

alter table public.user_roles enable row level security;

-- Prevent users from changing their own roles.
revoke all on public.user_roles from anon, authenticated;
grant select on public.user_roles to authenticated;

drop policy if exists "users read own role"
on public.user_roles;

create policy "users read own role"
on public.user_roles
for select
to authenticated
using (user_id = auth.uid());

-- Preserve existing business owners.
insert into public.user_roles (user_id, role)
select owner_id, 'owner'
from (
    select user_id as owner_id from public.customers
    union
    select user_id from public.products
    union
    select user_id from public.orders
    union
    select user_id from public.stock_movements
) owners
on conflict (user_id)
do update set role = 'owner';

-- New accounts receive customer role automatically.
create or replace function public.handle_new_user_role()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
    insert into public.user_roles (user_id, role)
    values (new.id, 'customer')
    on conflict (user_id) do nothing;

    return new;
end;
$$;

revoke all on function public.handle_new_user_role()
from public, anon, authenticated;

drop trigger if exists on_auth_user_created_role
on auth.users;

create trigger on_auth_user_created_role
after insert on auth.users
for each row execute function public.handle_new_user_role();

commit;