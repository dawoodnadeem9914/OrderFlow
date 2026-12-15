-- ============================================================
-- 009_delete_invitations.sql
-- OrderFlow: owners can delete their own invitations
--
-- Deleting an invitation only removes it from the invitation list.
-- A customer who already used it stays linked to the shop, and their
-- orders are not touched. A pending invitation that is deleted can no
-- longer be used.
-- Safe to run more than once.
-- ============================================================

begin;

create or replace function public.delete_customer_portal_invitation(
  p_invitation_id uuid
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not exists (
    select 1 from public.user_roles
    where user_id = auth.uid() and role = 'owner'
  ) then
    raise exception 'Only business owners can delete invitations.';
  end if;

  delete from public.customer_portal_invitations
  where id = p_invitation_id
    and owner_user_id = auth.uid();

  if not found then
    raise exception 'Invitation not found.';
  end if;
end;
$$;

revoke all on function public.delete_customer_portal_invitation(uuid)
  from public, anon;
grant execute on function public.delete_customer_portal_invitation(uuid)
  to authenticated;

commit;

-- ============================================================
-- END OF MIGRATION 009
-- ============================================================