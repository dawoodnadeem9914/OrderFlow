-- =====================================================================
-- 014_merge_customers.sql
-- Owner tool: merge two customer records that are the same person.
--
-- Why: an owner may add "Dawood" by hand (WhatsApp/Walk-in/Other).
-- Later Dawood orders from the marketplace with his app account, and
-- the server makes a new "Customer Portal" record for him. The app does
-- NOT link them automatically by phone number, because then anyone could
-- type someone else's phone number and see that person's orders.
-- Instead the owner (who knows the customer) decides to merge them.
--
-- What a merge does (all in one step):
--   * every order and invitation of the removed record moves to the kept one
--   * empty phone / address on the kept record are filled from the other
--   * if only the removed record has an app account, the link moves over
--   * the removed record is deleted
-- Safe to run once after 013.
-- =====================================================================

create or replace function public.merge_customers(
  p_keep_id uuid,
  p_remove_id uuid
)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_owner uuid := auth.uid();
  v_keep public.customers%rowtype;
  v_remove public.customers%rowtype;
begin
  if not public.is_owner() then
    raise exception 'Only business owners can merge customers.';
  end if;

  if p_keep_id is null or p_remove_id is null or p_keep_id = p_remove_id then
    raise exception 'Please choose two different customers.';
  end if;

  -- Both must belong to this owner (lock them while merging)
  select * into v_keep
  from public.customers
  where id = p_keep_id and user_id = v_owner
  for update;

  select * into v_remove
  from public.customers
  where id = p_remove_id and user_id = v_owner
  for update;

  if v_keep.id is null or v_remove.id is null then
    raise exception 'Customer not found.';
  end if;

  if v_keep.portal_user_id is not null
     and v_remove.portal_user_id is not null
     and v_keep.portal_user_id <> v_remove.portal_user_id then
    raise exception 'Both customers have their own app accounts, so they '
      'are different people and cannot be merged.';
  end if;

  -- Move orders and invitations
  update public.orders
  set customer_id = v_keep.id
  where customer_id = v_remove.id
    and user_id = v_owner;

  update public.customer_portal_invitations
  set customer_id = v_keep.id
  where customer_id = v_remove.id
    and owner_user_id = v_owner;

  -- Delete the duplicate first (frees the one-account-per-shop index)
  delete from public.customers where id = v_remove.id;

  -- Fill gaps on the kept record and move the app account link
  update public.customers
  set phone = coalesce(nullif(trim(coalesce(phone, '')), ''), v_remove.phone),
      address = coalesce(nullif(trim(coalesce(address, '')), ''), v_remove.address),
      portal_user_id = coalesce(portal_user_id, v_remove.portal_user_id),
      avatar_path = coalesce(avatar_path, v_remove.avatar_path)
  where id = v_keep.id;
end;
$$;

revoke all on function public.merge_customers(uuid, uuid) from public, anon;
grant execute on function public.merge_customers(uuid, uuid) to authenticated;