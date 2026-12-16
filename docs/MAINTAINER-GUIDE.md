---
title: "3D Print Service Website — Maintainer Guide"
subtitle: "How the order site is built and how to change it safely"
date: "Last updated: 16 December 2026"
---

# 1. Read this first

This guide is for anyone looking after the 3D print service order site, even if they have never seen it before.
**Every change to the site must update the matching section of this guide and add a line to the Change log (section 9) in the same commit.**

| What | Where |
|---|---|
| Code (single source of truth) | GitHub `bethwell/3d-print-service`, branch `main` |
| Database, file storage, admin logins | Supabase project **3D Print Service** (ref `enriaczxbxqggnwepwuj`, org "Mini makers Uganda", region London) |
| Progress and decisions | `docs/PROGRESS.md` (copy in Drive › `other projects\3D Print Service`) |
| Live site | GitHub Pages: https://bethwell.github.io/3d-print-service (admin: `/admin.html`) until a domain is added. Every push to `main` goes live in about 1–2 minutes |

# 2. How it works (big picture)

The site is **static** (HTML, CSS and JavaScript only). Everything that has to be stored lives in **Supabase**:

1. A customer uploads an STL/OBJ on the order page. The file goes into the private storage bucket `stl-uploads`, in the `incoming/` folder.
2. The page then calls the database function `place_order`, which creates the order and returns its **order ID** (e.g. `PP-1001`) and a secret **token**.
3. The customer's tracking link is `track.html?o=ORDER_ID&t=TOKEN`. The function `track_order` only answers when both match, so nobody can look up other people's orders.
4. The owner signs in to `admin.html`, sees the orders, downloads files, sets the final price and status, and messages the customer on WhatsApp in one click.

Customers never have accounts and can't read the orders table directly.

| Page | File | Status |
|---|---|---|
| Order & quote page (live) | `index.html` | Still the old sample (placeholder prices, not connected). Will be replaced by `test.html` when approved |
| Order & quote page (test) | `test.html` | Connected: reads Settings, uploads the file, places real orders |
| Tracking page | `track.html` | Working |
| Admin dashboard | `admin.html` | Working |
| Shared settings | `config.js` | Business name, MoMo details, shop WhatsApp, site address, Supabase keys — used by every page |

# 3. Database (Supabase)

All database changes are saved as SQL files in `supabase/migrations/`, in the order they were applied. Never change the database without adding a migration file here.

## 3.1 Tables

**`orders`** — one row per order.

| Column | Meaning |
|---|---|
| `id` | Order number, `PP-1001` upwards (sequence `order_number_seq`) |
| `token` | Secret used in the tracking link. Never show it anywhere except that link |
| `status` | `received` → `quoted` → `paid` → `printing` → `ready` → `delivered`, or `cancelled` |
| `status_updated_at` | Set automatically whenever the status changes |
| `name`, `phone`, `email` | Customer. Phone or email is required |
| `file_path`, `file_name`, `file_bytes` | Uploaded model in the `stl-uploads` bucket |
| `file_deleted_at` | When the file was cleaned up (clean-up not built yet) |
| `material`, `colour`, `infill`, `qty`, `delivery` | What the customer chose |
| `size_mm`, `grams_est`, `hours_est`, `estimate` | What the order page worked out. `estimate` is in UGX |
| `final_price` | UGX, set by the owner when quoting |
| `notes` | From the customer. `admin_notes`: private, owner only |

**`admins`** — the Supabase user IDs allowed into `admin.html`.

**Price settings** (edited in admin.html › Settings; the order page will read them):

| Table | What it holds |
|---|---|
| `pricing` | One row: `base_fee` (per order), `min_order`, `machine_per_hour` (0 = don't charge), `grams_per_hour` (print-time estimate), `max_x_mm`/`max_y_mm`/`max_z_mm` (largest printable size, used for warnings). Starts at the K1 Max's 300 × 300 × 300 |
| `materials` | `id` (e.g. PLA), `description`, `density` (g/cm³), `price_per_gram` (UGX), `active` (on sale), `sort` |
| `colours` | One row per colour per material: `name`, `hex`, `active` (in stock), `sort` |
| `delivery_areas` | `name`, `fee` (UGX), `note`, `active`, `sort`. Keep "Pickup" at 0 |

Everyone can read the settings rows that are switched on (the order page needs them); only admins see hidden rows or change anything. The starting values are the placeholders from the sample page.

## 3.2 Functions

| Function | Who can call it | What it does |
|---|---|---|
| `place_order(...)` | Anyone | Creates an order, checks the uploaded file exists, returns ID + token |
| `track_order(id, token)` | Anyone | Returns that order's status and price, only with the right token |
| `private.is_admin()` | Used inside security rules only | True if the signed-in user is in `admins` |

Supabase's security advisor warns that `place_order` and `track_order` can be called without signing in. **That is intended.**

## 3.3 Security rules (RLS)

- `orders`: only admins can read, update or delete. Nobody inserts directly (only through `place_order`).
- `admins`: only admins can read it.
- `pricing`, `materials`, `colours`, `delivery_areas`: anyone can read rows that are switched on; only admins can read hidden rows, add, change or delete.
- Storage bucket `stl-uploads` (private, 50 MB per file): anyone can upload a new `.stl` / `.obj` into `incoming/`; only admins can download or delete.

# 4. Admin dashboard — `admin.html`

## 4.1 Adding an admin

1. Supabase dashboard › project **3D Print Service** › Authentication › Users › **Add user › Create new user**. Enter the email and a password, tick **Auto confirm user**.
2. Add them to the admins list (SQL editor):
   `insert into public.admins (user_id) select id from auth.users where email = 'their@email.com';`
3. Recommended: Authentication › Sign In / Providers › turn **off** "Allow new users to sign up". Strangers who sign up still can't see orders, but there is no reason to allow it.

To remove an admin: `delete from public.admins where user_id = (select id from auth.users where email = 'their@email.com');`

## 4.2 Using it

- Tabs filter by status (**Active** = everything not delivered or cancelled). Search matches ID, name, phone or email.
- **Final price**, **Status** and **Private notes** are saved with **Save**. An order can't be marked *Quoted* without a final price.
- **WhatsApp customer** opens WhatsApp with a message that matches the status shown in the box (so set the status first). Phone numbers starting with `0` are turned into `256…`.
- **Copy tracking link** copies the customer's private tracking link.
- **Download** gives a 2-minute download link to the customer's file.
- The list refreshes itself every minute (not while you are typing in an order).

## 4.3 Settings tab (prices, materials, colours, delivery)

Switch between **Orders** and **Settings** at the top of the admin page.

- **General prices:** base fee per order, minimum order, machine time per hour, print speed (grams per hour) and the largest printable size. Press **Save prices**.
- **Materials & colours:** edit description, density and **Price per gram (UGX)**, then **Save** on that material. Untick **On sale** to hide a material from customers. Click a colour to mark it out of stock (shown crossed out) and again to bring it back. **×** deletes a colour; **Delete** removes a material and its colours. Add new ones with **+ Add material** and the **New colour** box.
- **Delivery options:** one row per area with its fee. Untick **On** to hide one for a while.

Changes only affect new quotes. Existing orders keep the estimate and final price they already have.

## 4.4 Wording of WhatsApp messages

The messages are in `waMessage()` in `admin.html`. Business name, payment details and site address come from `config.js` (section 5.3).

# 5. Order page (`test.html`, later `index.html`) and tracking page

## 5.1 Order page

1. On opening, it loads `pricing`, the materials, colours and delivery areas that are switched on. If that fails it shows "we couldn't load our prices" instead of wrong prices.
2. The customer picks a file (STL/OBJ, up to 50 MB). It is measured in the browser: size, volume, triangle count. View buttons: 3D, Front, Side, Top.
3. **Checks:** if the longest side is under 8 mm it asks "was it drawn in inches?" and can scale ×25.4. If the model can't fit the largest printable size from Settings (turned any way) it tells the customer it will be split into parts, printed separately and joined into one piece after printing, and still lets them order. Both are added to the order's notes.
4. **Estimate:** plastic used = volume × density × (30% + 70% × infill) × quantity. Price = grams × price per gram + hours × machine rate + base fee, topped up to the minimum order, plus delivery. Hours = grams ÷ print speed.
5. **Request final quote:** uploads the file to `stl-uploads/incoming/…`, then calls `place_order`. The customer sees the order number, their tracking link (Copy / Open) and the MoMo instructions. The link is also remembered in that browser so `track.html` can offer "Open my last order".

## 5.2 Tracking page (`track.html?o=ORDER&t=TOKEN`)

Shows the steps Received → Quoted → Paid → Printing → Ready → Done (or Cancelled), the estimate or final price, and — when Quoted — the final price, plus how to pay if `PAY_INFO` is set (otherwise it says payment details are sent with the quote). A wrong or partial link shows "Order not found".

## 5.3 `config.js`

`BRAND` (now "Maker Kraft"), `PAY_INFO` (how to pay, e.g. a MoMo number and registered name; **empty for now** — while it's empty no page shows payment details and the WhatsApp quote message says "reply to confirm and we'll send you how to pay"), `WHATSAPP` (shop number, digits only with 256: `256755051101`; empty hides the WhatsApp buttons), `SITE_URL`, `KEEP_FILES_DAYS`, and the Supabase address and publishable key. Change them here once and every page uses them.

# 6. Secrets

Only the Supabase **publishable** key may appear in the site's code. Never put the service-role / secret key or any email-service API key in the repository; those go in Supabase › Edge Functions › Secrets.

# 7. Free plan limits to keep in mind

Supabase free plan: 1 GB file storage **shared with the MiniMakers project** (same organisation), 50 MB per upload, and projects pause after 7 days with no activity. Planned: delete STL files ~30 days after delivery, and a daily keep-alive.

# 8. Undoing a mistake

Code: GitHub › Commits › open the commit › **Revert**. Database: write a new migration that reverses the change; don't edit old migration files.

# 9. Change log

| Date | Change |
|---|---|
| 16 Dec 2026 | Repo and Supabase project created. Customer page sample added as `index.html`. |
| 16 Dec 2026 | Database: `orders`, `admins`, `place_order`, `track_order`, `private.is_admin`, `stl-uploads` bucket and security rules. Admin dashboard `admin.html`. This guide started. |
| 16 Dec 2026 | GitHub Pages switched on (Settings › Pages › Deploy from branch `main`, folder `/ (root)`). |
| 16 Dec 2026 | Price settings: tables `pricing`, `materials`, `colours`, `delivery_areas` with security rules, filled with the sample page's placeholder prices. New **Settings** tab in `admin.html` to edit them. |
| 16 Dec 2026 | Settings: material price box relabelled "Price per gram (UGX)". |
| 16 Dec 2026 | Connected order page `test.html` (reads Settings, inches and too-big checks, view buttons, uploads and places real orders, shows tracking link). Tracking page `track.html`. Shared `config.js`, now also used by `admin.html`. Tested end to end with order PP-1001 (a test order). |
| 16 Dec 2026 | Business name Maker Kraft and shop WhatsApp 256755051101 in `config.js`. Payment details removed from all pages until a payment processor is chosen (`PAY_INFO` empty). Too-big models now say they'll be split, printed in parts and joined after printing. |
