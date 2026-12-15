-- =====================================================================
-- 015_no_duplicate_customers.sql
-- Stops duplicate customers automatically, like other apps do.
--
-- 1. Sign-up: one email and one phone number per customer account.
--    The sign-up page checks this live while typing (signup_check).
-- 2. Owner's customer list: an owner cannot add (or rename to) a
--    customer with the same phone number or the same name as one they
--    already have. The app warns live; the database enforces it.
-- 3. When a marketplace order adds a customer who looks like someone
--    already in the list, the owner gets a notification to merge.
-- Safe to run once after 014.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Phone numbers in one format: "+60 16-804 2794" = "0168042794"
-- ---------------------------------------------------------------------
create or replace function public.phone_key(p_phone text)
returns text
language sql
immutable
set search_path = pg_catalog
as $$
  select case
    when length(d) < 7 then ''
    when d like '60%' then '0' || substr(d, 3)
    else d
  end
  from (select regexp_replace(coalesce(p_phone, ''), '[^0-9]', '', 'g') as d) x;
$$;

-- ---------------------------------------------------------------------
-- 1. Live sign-up check (used before the account exists, so anon may
--    call it). Only answers yes/no; never returns anyone's details.
-- ---------------------------------------------------------------------
create or replace function public.signup_check(p_email text, p_phone text)
returns table (email_taken boolean, phone_taken boolean)
language sql
stable
security definer
set search_path = pg_catalog, public
as $$
  select
    exists (
      select 1 from auth.users u
      where lower(u.email) = lower(trim(coalesce(p_email, '')))
        and trim(coalesce(p_email, '')) <> ''
    ),
    public.phone_key(p_phone) <> '' and (
      exists (
        select 1 from public.customer_accounts a
        where public.phone_key(a.phone) = public.phone_key(p_phone)
      )
      or exists (
        select 1 from auth.users u
        where u.raw_user_meta_data ->> 'account_type' = 'customer'
          and public.phone_key(u.raw_user_meta_data ->> 'phone')
              = public.phone_key(p_phone)
      )
    );
$$;

revoke all on function public.signup_check(text, text) from public;
grant execute on function public.signup_check(text, text) to anon, authenticated;

-- ---------------------------------------------------------------------
-- One phone number per customer account (enforced on every change)
-- ---------------------------------------------------------------------
create or replace function public.check_account_phone_unique()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
begin
  if public.phone_key(new.phone) <> ''
     and (tg_op = 'INSERT' or new.phone is distinct from old.phone)
     and exists (
       select 1 from public.customer_accounts a
       where a.user_id <> new.user_id
         and public.phone_key(a.phone) = public.phone_key(new.phone)
     ) then
    raise exception 'This phone number is already used by another account.';
  end if;
  return new;
end;
$$;

drop trigger if exists trg_account_phone_unique on public.customer_accounts;
create trigger trg_account_phone_unique
  before insert or update of phone on public.customer_accounts
  for each row execute function public.check_account_phone_unique();

-- First sign-in: if the sign-up phone is already taken, the account is
-- still created (without a phone) and the customer adds another one.
create or replace function public.ensure_customer_account()
returns public.customer_accounts
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_user uuid := auth.uid();
  v_row public.customer_accounts%rowtype;
  v_name text;
  v_phone text;
  v_address text;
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

  select * into v_row
  from public.customer_accounts
  where user_id = v_user;

  if found then
    return v_row;
  end if;

  select left(coalesce(u.raw_user_meta_data ->> 'full_name', ''), 100),
         left(coalesce(u.raw_user_meta_data ->> 'phone', ''), 30),
         left(coalesce(u.raw_user_meta_data ->> 'address', ''), 300)
    into v_name, v_phone, v_address
  from auth.users u
  where u.id = v_user;

  begin
    insert into public.customer_accounts (user_id, name, phone, address)
    values (v_user, coalesce(v_name, ''), coalesce(v_phone, ''), coalesce(v_address, ''))
    on conflict (user_id) do nothing;
  exception when others then
    -- Phone already used by someone else: create without the phone
    insert into public.customer_accounts (user_id, name, phone, address)
    values (v_user, coalesce(v_name, ''), '', coalesce(v_address, ''))
    on conflict (user_id) do nothing;
  end;

  select * into v_row
  from public.customer_accounts
  where user_id = v_user;

  return v_row;
end;
$$;

revoke all on function public.ensure_customer_account() from public, anon;

-- ---------------------------------------------------------------------
-- 2. Owner's own list: no second customer with the same phone or name
--    (only for customers the owner adds/edits; app accounts that join
--    by ordering are never blocked, the owner is told instead - see 3.)
-- ---------------------------------------------------------------------
create or replace function public.check_customer_not_duplicate()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_other text;
begin
  if new.portal_user_id is not null then
    -- App accounts (marketplace orders, invitations, the customer's own
    -- profile changes) are never blocked; the owner is told instead.
    return new;
  end if;

  if public.phone_key(new.phone) <> ''
     and (tg_op = 'INSERT' or new.phone is distinct from old.phone) then
    select c.name into v_other
    from public.customers c
    where c.user_id = new.user_id
      and c.id <> new.id
      and public.phone_key(c.phone) = public.phone_key(new.phone)
    limit 1;

    if v_other is not null then
      raise exception 'A customer with this phone number already exists: %.', v_other;
    end if;
  end if;

  if trim(coalesce(new.name, '')) <> ''
     and (tg_op = 'INSERT' or lower(trim(new.name)) is distinct from lower(trim(old.name))) then
    if exists (
      select 1 from public.customers c
      where c.user_id = new.user_id
        and c.id <> new.id
        and lower(trim(c.name)) = lower(trim(new.name))
    ) then
      raise exception 'A customer named "%" already exists. Open that customer or use a different name (e.g. add a surname).', trim(new.name);
    end if;
  end if;

  return new;
end;
$$;

drop trigger if exists trg_customer_not_duplicate on public.customers;
create trigger trg_customer_not_duplicate
  before insert or update of name, phone on public.customers
  for each row execute function public.check_customer_not_duplicate();

-- ---------------------------------------------------------------------
-- 3. A marketplace customer looks like someone already in the list:
--    tell the owner so they can merge (not linked automatically, so
--    nobody can see another person's orders just by typing their phone).
-- ---------------------------------------------------------------------
create or replace function public.notify_possible_duplicate_customer()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
begin
  if new.portal_user_id is null then
    return new;
  end if;

  if exists (
    select 1 from public.customers c
    where c.user_id = new.user_id
      and c.id <> new.id
      and (
        (public.phone_key(new.phone) <> ''
          and public.phone_key(c.phone) = public.phone_key(new.phone))
        or lower(trim(c.name)) = lower(trim(new.name))
      )
  ) then
    insert into public.notifications (user_id, title, body)
    values (
      new.user_id,
      'Possible duplicate customer',
      new.name || ' joined from the app and may already be in your '
        || 'customer list. Open Customers and tap Review to merge them.'
    );
  end if;

  return new;
end;
$$;

drop trigger if exists trg_notify_possible_duplicate on public.customers;
create trigger trg_notify_possible_duplicate
  after insert on public.customers
  for each row execute function public.notify_possible_duplicate_customer();