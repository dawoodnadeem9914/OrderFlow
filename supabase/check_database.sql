-- ============================================================
-- OrderFlow: database check (READ-ONLY, changes nothing)
-- Run this in the Supabase SQL Editor AFTER migration 016.
-- Every row should say OK. Any row saying EXTRA or MISSING
-- is something to report back.
-- ============================================================

with expected_policies(tbl, pol) as (
  values
    ('customers', 'own customers'),
    ('customers', 'customers read linked profile'),
    ('products', 'own products'),
    ('products', 'customers read portal products'),
    ('orders', 'read own orders'),
    ('orders', 'insert own orders'),
    ('orders', 'update own orders'),
    ('orders', 'delete non-cancelled own orders'),
    ('orders', 'customers read own orders'),
    ('order_items', 'own order items'),
    ('order_items', 'customers read own order items'),
    ('stock_movements', 'own stock movements'),
    ('user_roles', 'users read own role'),
    ('notifications', 'users read own notifications'),
    ('businesses', 'owners read own business'),
    ('customer_accounts', 'customers read own account'),
    ('customer_cart_items', 'customers read own cart'),
    ('customer_cart_items', 'customers add to own cart'),
    ('customer_cart_items', 'customers change own cart'),
    ('customer_cart_items', 'customers remove from own cart')
),
actual_policies as (
  select tablename as tbl, policyname as pol
  from pg_policies
  where schemaname = 'public'
),
expected_functions(fn) as (
  values
    ('adjust_product_stock(p_product_id uuid, p_quantity integer, p_direction text, p_reason text)'),
    ('adjust_stock()'),
    ('cancel_order(p_order_id uuid)'),
    ('create_order(p_customer_id uuid, p_payment_method text, p_payment_status text, p_notes text, p_items jsonb)'),
    ('edit_order(p_order_id uuid, p_customer_id uuid, p_payment_method text, p_payment_status text, p_notes text, p_items jsonb)'),
    ('customer_checkout(p_payment_method text, p_notes text, p_items jsonb, p_fulfillment text, p_delivery_address text, p_seller_user_id uuid)'),
    ('customer_can_view_seller(p_seller_user_id uuid)'),
    ('handle_new_user_role()'),
    ('create_customer_portal_invitation(p_customer_id uuid)'),
    ('accept_customer_portal_invitation(p_token text, p_name text, p_phone text, p_address text)'),
    ('is_owner()'),
    ('my_customer_profile()'),
    ('generate_join_code()'),
    ('check_customer_details(p_name text, p_phone text, p_address text)'),
    ('join_business(p_join_code text, p_name text, p_phone text, p_address text)'),
    ('create_new_customer_invitation(p_invitee_name text)'),
    ('list_customer_portal_invitations()'),
    ('revoke_customer_portal_invitation(p_invitation_id uuid)'),
    ('my_business()'),
    ('update_my_business(p_name text)'),
    ('regenerate_join_code()'),
    ('update_my_customer_profile(p_name text, p_phone text, p_address text)'),
    ('update_my_business_logo(p_logo_path text)'),
    ('update_my_customer_avatar(p_avatar_path text)'),
    ('delete_customer_portal_invitation(p_invitation_id uuid)'),
    ('update_my_business_delivery(p_pickup_enabled boolean, p_delivery_enabled boolean, p_delivery_fee numeric, p_pickup_address text)'),
    ('mark_notifications_read(p_ids uuid[])'),
    ('notify_order_changes()'),
    ('rls_auto_enable()'),
    ('ensure_customer_account()'),
    ('marketplace_shops()'),
    ('update_my_business_marketplace(p_listed boolean)'),
    ('is_customer()'),
    ('customer_checkout_all(p_payment_method text, p_notes text, p_delivery_address text, p_orders jsonb)'),
    ('merge_customers(p_keep_id uuid, p_remove_id uuid)'),
    ('phone_key(p_phone text)'),
    ('signup_check(p_email text, p_phone text)'),
    ('check_account_phone_unique()'),
    ('check_customer_not_duplicate()'),
    ('notify_possible_duplicate_customer()'),
    ('sales_report(p_from timestamp with time zone, p_to timestamp with time zone, p_tz_offset_minutes integer)'),
    ('check_low_stock()'),
    ('delete_my_account()')
),
actual_functions as (
  select p.proname || '(' || pg_get_function_identity_arguments(p.oid) || ')' as fn
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public'
    -- skip functions that belong to extensions such as pgcrypto
    and not exists (
      select 1 from pg_depend d
      where d.objid = p.oid and d.deptype = 'e'
    )
),
expected_tables(tbl) as (
  values ('customers'), ('products'), ('orders'), ('order_items'),
         ('stock_movements'), ('user_roles'),
         ('businesses'), ('customer_portal_invitations'),
         ('notifications'), ('customer_accounts'), ('customer_cart_items')
),
actual_tables as (
  select tablename as tbl from pg_tables where schemaname = 'public'
)

select 'policy' as kind, coalesce(e.tbl, a.tbl) || ' : ' || coalesce(e.pol, a.pol) as name,
       case when a.pol is null then 'MISSING'
            when e.pol is null then 'EXTRA'
            else 'OK' end as result
from expected_policies e
full join actual_policies a on a.tbl = e.tbl and a.pol = e.pol

union all

select 'function', coalesce(e.fn, a.fn),
       case when a.fn is null then 'MISSING'
            when e.fn is null then 'EXTRA'
            else 'OK' end
from expected_functions e
full join actual_functions a on a.fn = e.fn

union all

select 'table', coalesce(e.tbl, a.tbl),
       case when a.tbl is null then 'MISSING'
            when e.tbl is null then 'EXTRA'
            else 'OK' end
from expected_tables e
full join actual_tables a on a.tbl = e.tbl

union all

select 'constraint', conname,
       case when conname = 'orders_status_check' then 'EXTRA (old, has no cancelled)'
            else 'OK' end
from pg_constraint
where conrelid = 'public.orders'::regclass
  and contype = 'c'
  and conname like 'orders_status%'

union all

select 'trigger', tgname || ' on ' || tgrelid::regclass::text, 'OK'
from pg_trigger
where not tgisinternal
  and tgname in ('trg_adjust_stock', 'on_auth_user_created_role',
                 'trg_notify_order_insert', 'trg_notify_order_update',
                 'trg_account_phone_unique', 'trg_customer_not_duplicate',
                 'trg_notify_possible_duplicate', 'trg_check_low_stock')

order by 3 desc, 1, 2;