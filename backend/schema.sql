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
