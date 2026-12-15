-- =====================================================================
-- 013_checkout_all_shops.sql
-- One "Place order" button for a cart with products from many shops.
-- The server makes ONE ORDER PER SHOP, so every shop only receives its
-- own order. It is all-or-nothing: if any shop's order fails (e.g. not
-- enough stock), no order is created at all.
-- Every order still goes through customer_checkout, so prices, stock,
-- pickup/delivery rules and delivery fees are all checked as before.
-- Safe to run once after 012.
-- =====================================================================

create or replace function public.customer_checkout_all(
  p_payment_method text,
  p_notes text,
  p_delivery_address text,
  p_orders jsonb
)
returns uuid[]
language plpgsql
security invoker
set search_path = pg_catalog, public
as $$
declare
  v_order jsonb;
  v_seller uuid;
  v_sellers uuid[] := '{}';
  v_ids uuid[] := '{}';
begin
  if p_orders is null
     or jsonb_typeof(p_orders) <> 'array'
     or jsonb_array_length(p_orders) = 0 then
    raise exception 'Your cart is empty';
  end if;

  if jsonb_array_length(p_orders) > 20 then
    raise exception 'Too many shops in one checkout.';
  end if;

  for v_order in select value from jsonb_array_elements(p_orders)
  loop
    if jsonb_typeof(v_order) <> 'object' or not (v_order ? 'seller_user_id') then
      raise exception 'Invalid cart.';
    end if;

    v_seller := (v_order ->> 'seller_user_id')::uuid;

    if v_seller = any (v_sellers) then
      raise exception 'Invalid cart: a shop appears twice.';
    end if;
    v_sellers := v_sellers || v_seller;

    -- Same checks as a single-shop checkout (prices from the database)
    v_ids := v_ids || public.customer_checkout(
      p_payment_method,
      p_notes,
      v_order -> 'items',
      coalesce(v_order ->> 'fulfillment', 'pickup'),
      p_delivery_address,
      v_seller
    );
  end loop;

  return v_ids;
end;
$$;

revoke all on function public.customer_checkout_all(text, text, text, jsonb) from public, anon;
grant execute on function public.customer_checkout_all(text, text, text, jsonb) to authenticated;