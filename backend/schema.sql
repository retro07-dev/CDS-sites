-- Crumb Story PostgreSQL / Supabase Schema
-- Reference: docs/Crumb Story – Database Integration Guide.md

CREATE TABLE IF NOT EXISTS users (
  id UUID PRIMARY KEY,
  role TEXT NOT NULL CHECK (role IN ('customer', 'admin')) DEFAULT 'customer',
  name TEXT NOT NULL,
  email TEXT UNIQUE,
  phone TEXT UNIQUE,
  provider TEXT NOT NULL CHECK (provider IN ('local', 'google')) DEFAULT 'local',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS menu_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  category TEXT NOT NULL CHECK (category IN ('Cakes', 'Cookies', 'Brownies', 'Chocolates')),
  name TEXT NOT NULL,
  price NUMERIC(10, 2) NOT NULL CHECK (price > 0),
  is_per_kg BOOLEAN NOT NULL DEFAULT FALSE,
  note TEXT DEFAULT '',
  image_url TEXT DEFAULT '',
  in_stock BOOLEAN NOT NULL DEFAULT TRUE,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS orders (
  order_id TEXT PRIMARY KEY,
  user_id UUID REFERENCES users(id),
  customer_name TEXT NOT NULL,
  customer_phone TEXT NOT NULL,
  date_needed DATE NOT NULL,
  fulfillment_mode TEXT NOT NULL CHECK (fulfillment_mode IN ('Pickup', 'Delivery')),
  delivery_address TEXT DEFAULT '',
  total_amount NUMERIC(10, 2) NOT NULL CHECK (total_amount >= 0),
  advance_amount NUMERIC(10, 2) NOT NULL CHECK (advance_amount >= 0),
  status TEXT NOT NULL CHECK (status IN ('Pending', 'Confirmed', 'Completed', 'Cancelled')) DEFAULT 'Pending',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS order_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id TEXT NOT NULL REFERENCES orders(order_id) ON DELETE CASCADE,
  menu_item_id UUID REFERENCES menu_items(id),
  item_type TEXT NOT NULL,
  flavour TEXT NOT NULL,
  weight_kg NUMERIC,
  pack_size TEXT CHECK (pack_size IS NULL OR pack_size IN ('250 g', '500 g')),
  diet TEXT CHECK (diet IS NULL OR diet IN ('Egg', 'Eggless')),
  cake_message TEXT DEFAULT '',
  special_notes TEXT DEFAULT '',
  quantity INTEGER NOT NULL CHECK (quantity BETWEEN 1 AND 20),
  unit_price NUMERIC(10, 2) NOT NULL CHECK (unit_price >= 0)
);

CREATE TABLE IF NOT EXISTS payments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id TEXT NOT NULL REFERENCES orders(order_id) ON DELETE CASCADE,
  gateway_ref TEXT NOT NULL,
  method TEXT NOT NULL CHECK (method IN ('UPI', 'Card', 'Net banking')),
  amount_paid NUMERIC(10, 2) NOT NULL CHECK (amount_paid >= 0),
  status TEXT NOT NULL CHECK (status IN ('Paid', 'Failed', 'Refunded')),
  paid_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS site_settings (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL
);

-- Atomic order + order_items creation (single database transaction; rolls back both on any failure)
CREATE OR REPLACE FUNCTION create_order_with_items(p_order JSONB, p_items JSONB)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_order_id TEXT := p_order->>'order_id';
  v_status TEXT := COALESCE(NULLIF(p_order->>'status', ''), 'Confirmed');
  v_created_at TIMESTAMPTZ := COALESCE((p_order->>'created_at')::TIMESTAMPTZ, NOW());
BEGIN
  IF v_order_id IS NULL OR btrim(v_order_id) = '' THEN
    RAISE EXCEPTION 'order_id is required';
  END IF;
  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' OR jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'at least one order item is required';
  END IF;

  INSERT INTO orders (
    order_id,
    customer_name,
    customer_phone,
    date_needed,
    fulfillment_mode,
    delivery_address,
    total_amount,
    advance_amount,
    status,
    created_at
  ) VALUES (
    v_order_id,
    p_order->>'customer_name',
    p_order->>'customer_phone',
    (p_order->>'date_needed')::DATE,
    p_order->>'fulfillment_mode',
    COALESCE(p_order->>'delivery_address', ''),
    (p_order->>'total_amount')::NUMERIC(10, 2),
    (p_order->>'advance_amount')::NUMERIC(10, 2),
    v_status,
    v_created_at
  );

  INSERT INTO order_items (
    order_id,
    item_type,
    flavour,
    weight_kg,
    pack_size,
    diet,
    cake_message,
    special_notes,
    quantity,
    unit_price
  )
  SELECT
    v_order_id,
    item->>'item_type',
    item->>'flavour',
    CASE WHEN item->>'weight_kg' IS NULL OR item->>'weight_kg' = '' THEN NULL ELSE (item->>'weight_kg')::NUMERIC END,
    NULLIF(item->>'pack_size', ''),
    NULLIF(item->>'diet', ''),
    COALESCE(item->>'cake_message', ''),
    COALESCE(item->>'special_notes', ''),
    (item->>'quantity')::INTEGER,
    (item->>'unit_price')::NUMERIC(10, 2)
  FROM jsonb_array_elements(p_items) AS item;

  RETURN jsonb_build_object(
    'order_id', v_order_id,
    'status', v_status,
    'created_at', v_created_at
  );
END;
$$;
