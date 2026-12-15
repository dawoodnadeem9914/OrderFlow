-- ============================================================
-- 006_customer_order_history.sql
-- OrderFlow: customers see ALL of their own orders
--
-- Before: a customer could only read orders they placed in the
--         Customer Portal (customer_user_id = their account).
-- After:  a customer can also read orders the owner created for
--         their linked customer record (e.g. WhatsApp orders),
--         so their order history and invoices are complete.
--
-- Read-only access. Customers still cannot create, edit, cancel
-- or delete orders directly, and cannot see other customers.
-- ============================================================

begin;

drop policy if exists "customers read own orders" on public.orders;

create policy "customers read own orders"
  on public.orders
  for select
  to authenticated
  using (
    customer_user_id = auth.uid()
    or customer_id in (
      select c.id
      from public.customers c
      where c.portal_user_id = auth.uid()
    )
  );

drop policy if exists "customers read own order items" on public.order_items;

create policy "customers read own order items"
  on public.order_items
  for select
  to authenticated
  using (
    exists (
      select 1
      from public.orders o
      where o.id = order_items.order_id
        and (
          o.customer_user_id = auth.uid()
          or o.customer_id in (
            select c.id
            from public.customers c
            where c.portal_user_id = auth.uid()
          )
        )
    )
  );

commit;

-- ============================================================
-- END OF MIGRATION 006
-- ============================================================