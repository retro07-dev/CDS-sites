# Crumb Story — Database Integration Guide

Reference document for upgrading [frontend/index.html](../frontend/index.html) from a local browser prototype to a live, multi-device production website.

## 1. Current Sample vs. Production Database

| Feature | Current Sample (Static Frontend) | With a Production Database |
| --- | --- | --- |
| Admin login & dashboard | Separate fail-closed [frontend/admin.html](../frontend/admin.html) (no hardcoded credentials; locked until Supabase Auth is configured) | Server-verified Supabase Auth JWT + `users.role = 'admin'` checked via RLS |
| Public storefront | [frontend/index.html](../frontend/index.html) has no login page; customers browse and place demo orders directly | Same login-free storefront submitting orders through a server-validated API |
| Menu & out-of-stock updates | Visible only on the same browser (`cs_menu_v1`) | Live sync across all visitors and devices immediately |
| Received orders | Saved per browser (`cs_orders_v1`) | Centralized order book shared between customers and the owner |
| Business summary | Calculated from local sample data | Accurate day, month, and year reporting across all real orders |
| Payments | Demo confirmation (`PAY-xxxxxx`) | Verified 50% advance payments via Razorpay / UPI gateway |
| WhatsApp notifications | Prepared webhook (`SITE_CONFIG.whatsappApiEndpoint`) | Automatic server-side WhatsApp alerts to owner and customer |

## 2. Recommended Stack

- **Database & Auth:** **Supabase** (PostgreSQL + built-in Email/Phone/Google Auth + Storage + Row Level Security) or **Firebase** (Firestore + Auth + Storage).
- **Payments:** **Razorpay** (supports UPI, Cards, and Net Banking in India with webhooks for server-verified 50% advance confirmation).
- **Notifications:** **WhatsApp Business Cloud API** (or Interakt / Gupshup / Twilio) triggered from a serverless function when an order is created or updated.
- **Image Hosting:** Supabase Storage / Firebase Storage / Cloudinary for product images uploaded from the Owner dashboard.

## 3. Complete Database Schema

### `users` (Customer & Owner accounts)
| Field | Type | Notes |
| --- | --- | --- |
| `id` | `UUID` (PK) | Matches auth provider user ID |
| `role` | `TEXT` | `'customer'` or `'admin'` |
| `name` | `TEXT` | Captured on first login and remembered |
| `email` | `TEXT` | Unique when present |
| `phone` | `TEXT` | Unique when present |
| `provider` | `TEXT` | `'local'` or `'google'` |
| `created_at` | `TIMESTAMPTZ` | Account creation timestamp |

> Authentication passwords are managed solely by the auth provider (salted & hashed) and are never stored in plain text.

### `menu_items` (Products & Live Stock)
| Field | Type | Notes |
| --- | --- | --- |
| `id` | `UUID` (PK) | Unique product ID |
| `category` | `TEXT` | `'Cakes'`, `'Cookies'`, `'Brownies'`, `'Chocolates'` |
| `name` | `TEXT` | Product name |
| `price` | `NUMERIC(10, 2)` | Exact price in INR ₹ (supports fractional rupees) |
| `is_per_kg` | `BOOLEAN` | `true` for per-kg cakes, `false` for packs/boxes |
| `note` | `TEXT` | Optional (e.g., `250 g`, `Box of 6`, `Artisanal bar`) |
| `image_url` | `TEXT` | Cloud storage URL for wheel & spotlight images |
| `in_stock` | `BOOLEAN` | Controls availability on storefront & order form |
| `updated_at` | `TIMESTAMPTZ` | Last edit timestamp |

### `orders` (Customer Orders)
| Field | Type | Notes |
| --- | --- | --- |
| `order_id` | `TEXT` (PK) | Human-readable ID (e.g., `CS-1042`) |
| `user_id` | `UUID` (FK → `users.id`) | Owner of the order |
| `customer_name` | `TEXT` | Snapshot at order time |
| `customer_phone` | `TEXT` | Normalized phone for delivery/notifications |
| `date_needed` | `DATE` | Validated server-side (≥ 48 hours ahead) |
| `fulfillment_mode` | `TEXT` | `'Pickup'` or `'Delivery'` |
| `delivery_address` | `TEXT` | Required when `fulfillment_mode = 'Delivery'` |
| `total_amount` | `NUMERIC(10, 2)` | Server-calculated total in INR ₹ (2 decimal places) |
| `advance_amount` | `NUMERIC(10, 2)` | Exact 50% advance in INR ₹ (2 decimal places) |
| `status` | `TEXT` | `'Pending'`, `'Confirmed'`, `'Completed'`, `'Cancelled'` |
| `created_at` | `TIMESTAMPTZ` | Order placement timestamp |

### `order_items` (Line Items per Order)
| Field | Type | Notes |
| --- | --- | --- |
| `id` | `UUID` (PK) | Unique line item ID |
| `order_id` | `TEXT` (FK → `orders.order_id`) | Parent order |
| `menu_item_id` | `UUID` (FK → `menu_items.id`) | Reference to product |
| `item_type` | `TEXT` | Category snapshot |
| `flavour` | `TEXT` | Product name snapshot |
| `weight_kg` | `NUMERIC` | `0.5`, `1`, `1.5`, or `2` (for cakes) |
| `diet` | `TEXT` | `'Egg'` or `'Eggless'` |
| `cake_message` | `TEXT` | Optional, max 40 chars |
| `special_notes` | `TEXT` | Optional, max 140 chars |
| `quantity` | `INTEGER` | 1–20 |
| `unit_price` | `NUMERIC(10, 2)` | Exact unit price snapshot in INR ₹ |

### `payments` (Verified Advance Payments)
| Field | Type | Notes |
| --- | --- | --- |
| `id` | `UUID` (PK) | Unique payment record |
| `order_id` | `TEXT` (FK → `orders.order_id`) | Linked order |
| `gateway_ref` | `TEXT` | Verified transaction ID from Razorpay/UPI |
| `method` | `TEXT` | `'UPI'`, `'Card'`, `'Net banking'` |
| `amount_paid` | `NUMERIC(10, 2)` | Exact 50% advance paid in INR ₹ (Razorpay checkout passes paise `amount * 100`) |
| `status` | `TEXT` | `'Paid'`, `'Failed'`, `'Refunded'` |
| `paid_at` | `TIMESTAMPTZ` | Payment confirmation timestamp |

> Never store raw card numbers, expiry dates, or CVVs. All sensitive card data must stay inside the payment gateway.

### `site_settings` (Optional Store Configuration)
| Field | Type | Notes |
| --- | --- | --- |
| `key` | `TEXT` (PK) | e.g., `pickup_area`, `pickup_hours`, `whatsapp_number`, `instagram_handle` |
| `value` | `TEXT` | Configurable by owner |

## 4. What We Do When Connecting It (Step-by-Step)

1. **Create database & tables**
   - **Supabase (PostgreSQL):** Create a Supabase project and run [backend/schema.sql](../backend/schema.sql) in the SQL Editor (all monetary columns use `NUMERIC(10, 2)` for exact fractional INR `₹` values).
   - **Firebase (Firestore alternative):** Create a Firebase project and use top-level collections `users`, `menu_items`, `orders` (embedding `items` array directly inside each order document, storing monetary values cleanly as numeric INR amounts or integer paise consistently), `payments`, and `site_settings`. Enforce access via Firestore Security Rules (`request.auth.uid == resource.data.user_id` for customer reads, `request.auth.token.admin == true` for owner writes) and add a composite index on `orders` (`user_id` + `created_at`) and `created_at` for dashboard filtering.
2. **Replace `localStorage` helpers** — Swap `loadJson` / `saveJson` calls for `menu_items`, `orders`, and `users` with authenticated API queries.
3. **Enable administrator authentication** — Configure `ADMIN_AUTH_CONFIG.supabaseUrl` and `ADMIN_AUTH_CONFIG.supabaseAnonKey` in [frontend/admin.html](../frontend/admin.html) with Supabase Auth; assign `role = 'admin'` only to authorized administrator rows in `public.users` on the server (never rely on client-side checks alone).
4. **Apply access control (RLS)** —
   - Public visitors: read-only access to `menu_items`.
   - Customers: create orders and read only their own rows in `orders`, `order_items`, and `payments`.
   - Admin: full read/write on `menu_items`, `orders`, and `site_settings`, plus read access to all `payments`.
5. **Upload product images to cloud storage** — Replace local `images/...` paths with storage URLs so Priya can upload new photos directly from **Menu and stock**.
6. **Connect payment verification** — Replace demo payment fields with Razorpay Checkout; confirm `orders.status = 'Confirmed'` only after the server verifies the payment webhook signature.
7. **Connect WhatsApp notifications** — Deploy a serverless function at `SITE_CONFIG.whatsappApiEndpoint` to send order confirmation messages to both Priya and the customer after database insertion.
8. **Enable live Business Summary** — Query aggregated totals (`SUM`, `COUNT`, grouped by category/item) directly from `orders` and `order_items` for the selected day, month, or year.

## 5. Production Security Checklist

- [ ] No hardcoded admin credentials (`ADMIN_DEMO`) in frontend code.
- [ ] All prices, 48-hour lead-time checks, and 50% advance amounts recalculated on the server.
- [ ] Payment status updated only via verified gateway webhooks.
- [ ] Row Level Security enabled on every table.
- [ ] No raw card numbers, expiry dates, or CVVs stored anywhere.
- [ ] Automated daily database backups enabled.
