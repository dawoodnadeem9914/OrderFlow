-- ============================================================
-- 008_shop_images_and_catalog.sql
-- OrderFlow: product images, descriptions and categories,
--            shop logos, customer profile pictures
--
-- 1. Products get: description, category, image_path.
-- 2. Businesses get: logo_path. Customers get: avatar_path.
-- 3. One Supabase Storage bucket "orderflow-images":
--      - maximum 2 MB per file (checked by Supabase itself)
--      - only JPG, PNG and WebP images
--      - public read (catalogue pictures), private write
-- 4. Upload rules: every user can only upload, replace or delete
--    files inside THEIR OWN folder:
--      <user id>/products/...  (business owners only)
--      <user id>/logo/...      (business owners only)
--      <user id>/avatar/...    (anyone signed in)
-- 5. The database only stores file paths, and a path must point
--    into the owner's own folder.
--
-- No existing data is deleted. Safe to run more than once.
-- ============================================================

begin;

-- ------------------------------------------------------------
-- 1. New columns
-- ------------------------------------------------------------

alter table public.products add column if not exists description text;
alter table public.products add column if not exists category text;
alter table public.products add column if not exists image_path text;

alter table public.businesses add column if not exists logo_path text;

alter table public.customers add column if not exists avatar_path text;

-- ------------------------------------------------------------
-- 2. Checks: sensible lengths, and images only from own folder
-- ------------------------------------------------------------

alter table public.products
  drop constraint if exists products_description_length;
alter table public.products
  add constraint products_description_length
  check (description is null or length(description) <= 1000);

alter table public.products
  drop constraint if exists products_category_length;
alter table public.products
  add constraint products_category_length
  check (category is null or length(trim(category)) between 1 and 50);

alter table public.products
  drop constraint if exists products_image_own_folder;
alter table public.products
  add constraint products_image_own_folder
  check (image_path is null or image_path like user_id::text || '/products/%');

alter table public.businesses
  drop constraint if exists businesses_logo_own_folder;
alter table public.businesses
  add constraint businesses_logo_own_folder
  check (logo_path is null or logo_path like owner_user_id::text || '/logo/%');

alter table public.customers
  drop constraint if exists customers_avatar_own_folder;
alter table public.customers
  add constraint customers_avatar_own_folder
  check (
    avatar_path is null
    or (
      portal_user_id is not null
      and avatar_path like portal_user_id::text || '/avatar/%'
    )
  );

-- ------------------------------------------------------------
-- 3. Storage bucket (2 MB, JPG/PNG/WebP only)
-- ------------------------------------------------------------

insert into storage.buckets (
  id, name, public, file_size_limit, allowed_mime_types
)
values (
  'orderflow-images',
  'orderflow-images',
  true,
  2097152,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update
set public = true,
    file_size_limit = 2097152,
    allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp'];

-- ------------------------------------------------------------
-- 4. Storage upload rules
--    (storage.foldername('a/b/c.jpg') = {a,b})
-- ------------------------------------------------------------

drop policy if exists "orderflow images: read own files" on storage.objects;
create policy "orderflow images: read own files"
  on storage.objects
  for select
  to authenticated
  using (
    bucket_id = 'orderflow-images'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

drop policy if exists "orderflow images: upload to own folder" on storage.objects;
create policy "orderflow images: upload to own folder"
  on storage.objects
  for insert
  to authenticated
  with check (
    bucket_id = 'orderflow-images'
    and (storage.foldername(name))[1] = auth.uid()::text
    and lower(storage.extension(name)) in ('jpg', 'jpeg', 'png', 'webp')
    and (
      (storage.foldername(name))[2] = 'avatar'
      or (
        (storage.foldername(name))[2] in ('products', 'logo')
        and public.is_owner()
      )
    )
  );

drop policy if exists "orderflow images: replace own files" on storage.objects;
create policy "orderflow images: replace own files"
  on storage.objects
  for update
  to authenticated
  using (
    bucket_id = 'orderflow-images'
    and (storage.foldername(name))[1] = auth.uid()::text
  )
  with check (
    bucket_id = 'orderflow-images'
    and (storage.foldername(name))[1] = auth.uid()::text
    and lower(storage.extension(name)) in ('jpg', 'jpeg', 'png', 'webp')
  );

drop policy if exists "orderflow images: delete own files" on storage.objects;
create policy "orderflow images: delete own files"
  on storage.objects
  for delete
  to authenticated
  using (
    bucket_id = 'orderflow-images'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

-- ------------------------------------------------------------
-- 5. OWNER: business details now include the logo
-- ------------------------------------------------------------

drop function if exists public.my_business();

create function public.my_business()
returns table (
  name text,
  join_code text,
  portal_enabled boolean,
  logo_path text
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
    select b.name, b.join_code, b.portal_enabled, b.logo_path
    from public.businesses b
    where b.owner_user_id = auth.uid();
end;
$$;

revoke all on function public.my_business() from public, anon;
grant execute on function public.my_business() to authenticated;

-- Sets (or clears, with null) the shop logo.
-- Returns the OLD path so the app can delete the old file.
create or replace function public.update_my_business_logo(
  p_logo_path text
)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_old text;
begin
  if not exists (
    select 1 from public.user_roles
    where user_id = auth.uid() and role = 'owner'
  ) then
    raise exception 'Only business owners can change the shop logo.';
  end if;

  if p_logo_path is not null
     and p_logo_path not like auth.uid()::text || '/logo/%' then
    raise exception 'Invalid logo file.';
  end if;

  select logo_path into v_old
  from public.businesses
  where owner_user_id = auth.uid()
  for update;

  update public.businesses
  set logo_path = p_logo_path
  where owner_user_id = auth.uid();

  if not found then
    raise exception 'Business not found.';
  end if;

  return v_old;
end;
$$;

revoke all on function public.update_my_business_logo(text) from public, anon;
grant execute on function public.update_my_business_logo(text) to authenticated;

-- ------------------------------------------------------------
-- 6. CUSTOMER: profile now includes avatar and shop logo
-- ------------------------------------------------------------

drop function if exists public.my_customer_profile();

create function public.my_customer_profile()
returns table (
  customer_id uuid,
  name text,
  phone text,
  address text,
  business_name text,
  avatar_path text,
  business_logo_path text
)
language sql
stable
security definer
set search_path = pg_catalog, public
as $$
  select c.id, c.name, c.phone, c.address, b.name,
         c.avatar_path, b.logo_path
  from public.customers c
  join public.businesses b
    on b.owner_user_id = c.user_id
   and b.portal_enabled = true
  where c.portal_user_id = auth.uid();
$$;

revoke all on function public.my_customer_profile() from public, anon;
grant execute on function public.my_customer_profile() to authenticated;

-- Sets (or clears, with null) the customer's profile picture.
-- Returns the OLD path so the app can delete the old file.
create or replace function public.update_my_customer_avatar(
  p_avatar_path text
)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_old text;
begin
  if auth.uid() is null then
    raise exception 'Please sign in first.';
  end if;

  if p_avatar_path is not null
     and p_avatar_path not like auth.uid()::text || '/avatar/%' then
    raise exception 'Invalid picture file.';
  end if;

  select avatar_path into v_old
  from public.customers
  where portal_user_id = auth.uid()
  for update;

  update public.customers
  set avatar_path = p_avatar_path
  where portal_user_id = auth.uid();

  if not found then
    raise exception 'Your account is not linked to a shop yet.';
  end if;

  return v_old;
end;
$$;

revoke all on function public.update_my_customer_avatar(text) from public, anon;
grant execute on function public.update_my_customer_avatar(text) to authenticated;

commit;

-- ============================================================
-- END OF MIGRATION 008
-- ============================================================