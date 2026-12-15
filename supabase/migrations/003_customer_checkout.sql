create or replace function public.adjust_stock()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_product public.products%rowtype;
  v_order_user_id uuid;
  v_order_customer_user_id uuid;
  v_order_status text;
  v_stock_after integer;
  v_reference_order_id uuid;
  v_is_portal_customer boolean := false;
begin
  if auth.uid() is null then
    raise exception 'You must be logged in';
  end if;

  if tg_op = 'INSERT' then

    if new.product_id is null then
      raise exception 'Order item must be linked to a product';
    end if;

    select o.user_id, o.customer_user_id, o.status
      into v_order_user_id, v_order_customer_user_id, v_order_status
    from public.orders o
    where o.id = new.order_id;

    if v_order_user_id is null then
      raise exception 'Order not found';
    end if;

    -- Normal owner order
    if v_order_user_id = auth.uid() then
      v_is_portal_customer := false;

    -- Customer portal order
    elsif v_order_customer_user_id = auth.uid()
      and exists (
        select 1
        from public.customer_portal_settings s
        join public.customers c
          on c.user_id = s.seller_user_id
        where s.id = true
          and s.enabled = true
          and s.seller_user_id = v_order_user_id
          and c.id = (
            select o.customer_id
            from public.orders o
            where o.id = new.order_id
          )
          and c.portal_user_id = auth.uid()
      )
      and exists (
        select 1
        from public.user_roles ur
        where ur.user_id = auth.uid()
          and ur.role = 'customer'
      )
    then
      v_is_portal_customer := true;

    else
      raise exception 'Order not found or access denied';
    end if;

    if v_order_status = 'cancelled' then
      raise exception 'Cannot add items to a cancelled order';
    end if;

    select p.*
      into v_product
    from public.products p
    where p.id = new.product_id
      and p.user_id = v_order_user_id
    for update;

    if not found then
      raise exception 'Product not found for this seller';
    end if;

    if new.quantity is null or new.quantity <= 0 then
      raise exception 'Quantity must be greater than zero';
    end if;

    if v_product.stock < new.quantity then
      raise exception 'Not enough stock for %', v_product.name;
    end if;

    update public.products
      set stock = stock - new.quantity
    where id = v_product.id
    returning stock into v_stock_after;

    insert into public.stock_movements (
      user_id,
      product_id,
      product_name,
      movement_type,
      quantity,
      stock_before,
      stock_after,
      reason,
      reference_order_id,
      created_by
    )
    values (
      v_order_user_id,
      v_product.id,
      v_product.name,
      'order_deduction',
      new.quantity,
      v_product.stock,
      v_stock_after,
      'Stock deducted for order',
      new.order_id,
      auth.uid()
    );

    return null;

  elsif tg_op = 'DELETE' then

    if old.product_id is null then
      return null;
    end if;

    select o.id, o.user_id, o.status
      into v_reference_order_id, v_order_user_id, v_order_status
    from public.orders o
    where o.id = old.order_id;

    if v_order_status = 'cancelled' then
      return null;
    end if;

    -- Deleting order items remains owner-only.
    if v_order_user_id is distinct from auth.uid() then
      raise exception 'You are not allowed to restore stock for this order';
    end if;

    select p.*
      into v_product
    from public.products p
    where p.id = old.product_id
    for update;

    if not found then
      return null;
    end if;

    update public.products
      set stock = stock + old.quantity
    where id = v_product.id
    returning stock into v_stock_after;

    insert into public.stock_movements (
      user_id,
      product_id,
      product_name,
      movement_type,
      quantity,
      stock_before,
      stock_after,
      reason,
      reference_order_id,
      created_by
    )
    values (
      v_product.user_id,
      v_product.id,
      old.product_name,
      'order_restoration',
      old.quantity,
      v_product.stock,
      v_stock_after,
      'Stock restored from order change or deletion',
      v_reference_order_id,
      auth.uid()
    );

    return null;
  end if;

  return null;
end;
$$;


-- ------------------------------------------------------------
-- 2. Secure customer checkout function
--    Prices and totals always come from the database.
-- ------------------------------------------------------------

create or replace function public.customer_checkout(
  p_payment_method text,
  p_notes text,
  p_items jsonb
)
returns uuid
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_customer_user_id uuid;
  v_seller_user_id uuid;
  v_customer_id uuid;
  v_order_id uuid;
  v_item jsonb;
  v_product public.products%rowtype;
  v_product_id uuid;
  v_quantity integer;
  v_total numeric(10,2) := 0;
begin
  v_customer_user_id := auth.uid();

  if v_customer_user_id is null then
    raise exception 'You must be logged in';
  end if;

  if not exists (
    select 1
    from public.user_roles
    where user_id = v_customer_user_id
      and role = 'customer'
  ) then
    raise exception 'Only customer accounts can use customer checkout';
  end if;

  if nullif(trim(coalesce(p_payment_method, '')), '') is null then
    raise exception 'Please select a payment method';
  end if;

  if p_items is null
     or jsonb_typeof(p_items) <> 'array'
     or jsonb_array_length(p_items) = 0 then
    raise exception 'Your cart is empty';
  end if;

  -- Find the enabled seller.
  select seller_user_id
    into v_seller_user_id
  from public.customer_portal_settings
  where id = true
    and enabled = true
  for share;

  if v_seller_user_id is null then
    raise exception 'The customer portal is not available';
  end if;

  -- Find the customer record securely.
  select id
    into v_customer_id
  from public.customers
  where user_id = v_seller_user_id
    and portal_user_id = v_customer_user_id
  for share;

  if v_customer_id is null then
    raise exception 'Your account is not linked to a customer record';
  end if;

  -- Validate every cart item and calculate the total from DB prices.
  for v_item in
    select value from jsonb_array_elements(p_items)
  loop
    if jsonb_typeof(v_item) <> 'object'
       or not (v_item ? 'product_id')
       or not (v_item ? 'quantity') then
      raise exception 'Invalid cart item';
    end if;

    v_product_id := (v_item->>'product_id')::uuid;
    v_quantity := (v_item->>'quantity')::integer;

    if v_quantity is null or v_quantity <= 0 then
      raise exception 'Quantity must be greater than zero';
    end if;

    select p.*
      into v_product
    from public.products p
    where p.id = v_product_id
      and p.user_id = v_seller_user_id
    for update;

    if not found then
      raise exception 'A product in your cart is no longer available';
    end if;

    if v_product.stock < v_quantity then
      raise exception 'Not enough stock for %', v_product.name;
    end if;

    v_total := v_total + (v_product.price * v_quantity);
  end loop;

  -- Create order. Status and payment status are controlled here.
  insert into public.orders (
    user_id,
    customer_id,
    customer_user_id,
    status,
    payment_status,
    payment_method,
    notes,
    total
  )
  values (
    v_seller_user_id,
    v_customer_id,
    v_customer_user_id,
    'pending',
    'unpaid',
    trim(p_payment_method),
    nullif(trim(coalesce(p_notes, '')), ''),
    v_total
  )
  returning id into v_order_id;

  -- Insert items using real product details.
  -- The stock trigger deducts stock exactly once per item.
  for v_item in
    select value from jsonb_array_elements(p_items)
  loop
    v_product_id := (v_item->>'product_id')::uuid;
    v_quantity := (v_item->>'quantity')::integer;

    select p.*
      into v_product
    from public.products p
    where p.id = v_product_id
      and p.user_id = v_seller_user_id;

    if not found then
      raise exception 'Product is no longer available';
    end if;

    insert into public.order_items (
      order_id,
      product_id,
      product_name,
      unit_price,
      quantity
    )
    values (
      v_order_id,
      v_product.id,
      v_product.name,
      v_product.price,
      v_quantity
    );
  end loop;

  return v_order_id;
end;
$$;


-- ------------------------------------------------------------
-- 3. Function permissions
-- ------------------------------------------------------------

revoke all on function public.customer_checkout(text, text, jsonb)
  from public, anon;

grant execute on function public.customer_checkout(text, text, jsonb)
  to authenticated;

-- Trigger function is only called by PostgreSQL triggers.
revoke all on function public.adjust_stock()
  from public, anon, authenticated;

-- ============================================================
-- END OF MIGRATION
-- ============================================================