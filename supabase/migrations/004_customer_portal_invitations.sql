create table if not exists public.customer_portal_invitations (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.customers(id) on delete cascade,
  owner_user_id uuid not null references auth.users(id) on delete cascade,
  token uuid not null unique default gen_random_uuid(),
  expires_at timestamptz not null default (now() + interval '7 days'),
  used_at timestamptz,
  revoked_at timestamptz,
  created_at timestamptz not null default now()
);

create index if not exists idx_portal_invitations_customer
  on public.customer_portal_invitations(customer_id);

create index if not exists idx_portal_invitations_owner
  on public.customer_portal_invitations(owner_user_id);

alter table public.customer_portal_invitations enable row level security;

-- No direct client access to invitation records.
-- Access is only through the secure RPC functions.

-- ---------------------------------------------------------
-- OWNER: Create an invitation for one of their customers
-- ---------------------------------------------------------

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

  -- Enable the portal for this owner.
  insert into public.customer_portal_settings (
    id,
    seller_user_id,
    enabled
  )
  values (true, v_owner_id, true)
  on conflict (id)
  do update set
    seller_user_id = excluded.seller_user_id,
    enabled = true;

  -- Revoke previous unused invitations for this customer.
  update public.customer_portal_invitations
  set revoked_at = now()
  where customer_id = p_customer_id
    and owner_user_id = v_owner_id
    and used_at is null
    and revoked_at is null;

  insert into public.customer_portal_invitations (
    customer_id,
    owner_user_id
  )
  values (
    p_customer_id,
    v_owner_id
  )
  returning token into v_token;

  return v_token::text;
end;
$$;

-- ---------------------------------------------------------
-- CUSTOMER: Redeem an invitation using their own account
-- ---------------------------------------------------------

create or replace function public.accept_customer_portal_invitation(
  p_token text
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
    select 1
    from public.user_roles
    where user_id = v_user_id
      and role = 'customer'
  ) then
    raise exception 'This account is not a customer account.';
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
    select 1
    from public.customer_portal_settings
    where id = true
      and seller_user_id = v_invitation.owner_user_id
      and enabled = true
  ) then
    raise exception 'The customer portal is currently unavailable.';
  end if;

  update public.customers
  set portal_user_id = v_user_id
  where id = v_invitation.customer_id
    and user_id = v_invitation.owner_user_id
    and portal_user_id is null
  returning name into v_customer_name;

  if not found then
    raise exception 'This customer is already linked or is unavailable.';
  end if;

  update public.customer_portal_invitations
  set used_at = now()
  where id = v_invitation.id;

  return v_customer_name;
end;
$$;

-- ---------------------------------------------------------
-- Permissions
-- ---------------------------------------------------------

revoke all on public.customer_portal_invitations
from public, anon, authenticated;

revoke all on function public.create_customer_portal_invitation(uuid)
from public;

revoke all on function public.accept_customer_portal_invitation(text)
from public;

grant execute on function public.create_customer_portal_invitation(uuid)
to authenticated;

grant execute on function public.accept_customer_portal_invitation(text)
to authenticated;