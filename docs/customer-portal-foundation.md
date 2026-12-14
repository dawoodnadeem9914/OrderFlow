# Customer Portal Foundation — Implementation Plan

## Agreed scope

Add a customer-facing area to the existing OrderFlow application while preserving the current business-owner workspace.

This first version is for the existing single-business setup (not a public multi-seller marketplace).

## Roles

- **Business owner:** keeps the existing dashboard, products, stock history, orders, invoices, reports and customer-management screens.
- **Customer:** can create an account, browse the business catalogue, maintain a cart, submit an order, view only their own orders, follow order status and access their own invoices.

## Existing database facts from the repository

- `customers.user_id` identifies the business owner who owns the customer record.
- `products.user_id` identifies the business owner who owns the product.
- `orders.user_id` identifies the business owner who owns the order.
- `orders.customer_id` points to the business-side customer record.
- `order_items` are reached through `orders`.
- Existing order creation uses the `create_order` RPC and stock triggers.

These meanings must not be changed. A customer login must never become the owner of the seller's product or order rows.

## Data model direction

1. Add a protected user-profile/role record for each Auth user. New public sign-ups receive the `customer` role by default. The client must never be allowed to assign itself the `business_owner` role.
2. Link a customer Auth account to its business-side `customers` record with a dedicated Auth-user reference. Keep `customers.user_id` as the seller/owner ID.
3. Keep `orders.user_id` as the seller/owner ID and add a separate customer Auth-user reference to identify who placed the order.
4. Keep order items and stock movements linked to the existing order. Customer access must be granted only through the matching customer Auth-user reference and order relationship.
5. Customer catalogue reads must be limited to the configured business owner. Do not expose all sellers' products.

## Security requirements

- Enable RLS on every new table.
- Customer users can read/update only their own customer profile fields.
- Customer users can read only their own orders, order items and invoices.
- Customer users cannot change order owner, customer identity, total, payment status, fulfilment status, stock, or invoice ownership directly.
- Customer order placement must use a database function that validates the selected seller, customer link, product ownership, positive quantities and available stock, then creates the order and items in one transaction.
- Business-owner policies and existing screens must continue to work.
- Never place a Supabase service-role key in Flutter.

## Safe implementation sequence

1. Confirm the deployed database schema and current function definitions against the migration already applied in Supabase. The repository's `supabase/schema.sql` is an older baseline and does not include all later cancellation/stock-history changes, so it must not be run over the live database.
2. Write an additive migration with explicit precondition checks and narrowly scoped RLS policies.
3. Add role-aware routing and customer sign-up/login without changing the existing owner workspace.
4. Add customer catalogue, cart, checkout, order history/status and invoice access.
5. Test both roles, cross-account access denial, stock concurrency, cancellation/restoration and existing owner workflows.
6. Only apply the reviewed migration to Supabase after a fresh backup and verification.

## Important deployment note

Do not run this planning document or the old baseline schema as SQL. The actual migration must be reviewed against the live database first. No production database changes are made by this plan.
