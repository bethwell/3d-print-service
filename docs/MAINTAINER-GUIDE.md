---
title: "3D Print Service Website — Maintainer Guide"
subtitle: "How the order site is built and how to change it safely"
date: "Last updated: 17 December 2026"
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

1. Anyone can upload an STL/OBJ on the order page and get an instant estimate — **no account needed**.
2. To **place the order** the customer signs in or creates a free account (email + password).
   - **Existing customer (signs in):** the file goes into the private storage bucket `stl-uploads`, in their own folder `incoming/<user id>/`, and the order is created at once (step 3).
   - **New customer (creates an account):** the order is **held** straight away — the file goes into `pending/<new user id>/` and `hold_order` saves it with status **`awaiting_email`**. When they click the confirmation link in the email (on any phone or browser), the database moves it to **Received** and they land on My orders (`account.html?confirmed=1`).
3. The page then calls the database function `place_order`, which creates the order **linked to their account** and returns its **order ID** (e.g. `PP-1003`) and a secret **token**.
4. The customer follows their orders on **My orders** (`account.html`) and can **Order again**. The tracking link `track.html?o=ORDER_ID&t=TOKEN` also works without signing in (handy to send on WhatsApp); `track_order` only answers when ID and token match.
5. The owner signs in to `admin.html`, sees the orders (with the customer's account), downloads files, sets the final price and status, and messages the customer on WhatsApp in one click.

Customers can never read the orders table directly or open the admin page; they only see their own orders through `my_orders`, without the owner's private notes.

| Page | File | Status |
|---|---|---|
| Order & quote page (live) | `index.html` | Still the old sample (placeholder prices, not connected). Will be replaced by `test.html` when approved |
| Order & quote page (test) | `test.html` | Connected: reads Settings, sign-in / create account, uploads the file, places real orders, Order again |
| My orders / account | `account.html` | Customer's orders, Order again, their details, change password, sign out (section 5.4) |
| Sign-in box | `customer-auth.js` | Shared sign-in / create account / forgot password box used by `test.html` and `account.html` (section 5.5) |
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
| `status` | `awaiting_email` (held until a new customer confirms their email) → `received` → `quoted` → `paid` → `printing` → `ready` → `delivered`, or `cancelled` |
| `status_updated_at` | Set automatically whenever the status changes |
| `customer_id` | The customer account that placed it (`customers.id`). Empty for orders placed before accounts (PP-1001, PP-1002) |
| `name`, `phone`, `email` | Contact details at the time of ordering. Email is the account email |
| `file_path`, `file_name`, `file_bytes` | Uploaded model in the `stl-uploads` bucket (`incoming/<user id>/…`, or `pending/<user id>/…` for orders held at sign-up) |
| `file_deleted_at` | When the file was cleaned up (clean-up not built yet) |
| `material`, `colour`, `infill`, `qty`, `delivery` | What the customer chose |
| `size_mm`, `grams_est`, `hours_est`, `estimate` | What the order page worked out. `estimate` is in UGX |
| `final_price` | UGX, set by the owner when quoting |
| `notes` | From the customer. `admin_notes`: private, owner only |

**`admins`** — the Supabase user IDs allowed into `admin.html`.

**`builds`** — the Builds tracker (section 4.5): `title`, `location`, `status` (Idea / Building / Testing / Ready to go live / Live), `started`, `notes`, `checks` (a list of `{ "t": "step", "d": true/false }`), `sort`, `updated_at`. Admins only.

**`customers`** — one row per login (made automatically at sign-up by the trigger `on_auth_user_created` → `private.handle_new_user`): `id` (= the login's user id), `name`, `phone`, `email` (kept in step with the login email by `on_auth_user_email_changed`), `created_at`. Customers can read and change their own `name` and `phone` only; admins can read all. The owner's admin login also has a row here.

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
| `place_order(...)` | Signed-in customers only | Creates an order linked to the signed-in account. The file must be in the customer's own folder, or be the stored file of one of their earlier orders (Order again). Returns ID + token |
| `hold_order(user_id, email, …)` | Anyone, but only for a brand-new account | Saves a new customer's order as `awaiting_email`. Refused unless that account exists, its email matches, it is **not confirmed yet**, it was created **less than an hour ago**, it has fewer than 3 held orders, and the file is in its `pending/<user id>/` folder |
| `private.release_held_orders()` (trigger `on_auth_user_confirmed` on `auth.users`) | Runs automatically | When a customer confirms their email, their `awaiting_email` orders become `received` (with the confirmation time as the order time) |
| `private.can_hold(user id)` | Used inside storage rules only | True for a brand-new unconfirmed account (under 1 hour old) with fewer than 3 held files |
| `my_orders()` | Signed-in customers | That customer's own orders (no private notes), with `file_available` and `reorder_until` (30 days after delivery) |
| `private.owns_file(path)` | Used inside storage rules only | True if the file is in the customer's folder or belongs to one of their orders |
| `track_order(id, token)` | Anyone | Returns that order's status and price, only with the right token |
| `private.is_admin()` | Used inside security rules only | True if the signed-in user is in `admins` |

Supabase's security advisor warns that `track_order` can be called without signing in. **That is intended** (tracking links work without an account).

## 3.3 Security rules (RLS)

- `orders`: only admins can read, update or delete. Nobody inserts directly (only through `place_order`).
- `admins`: only admins can read it.
- `pricing`, `materials`, `colours`, `delivery_areas`: anyone can read rows that are switched on; only admins can read hidden rows, add, change or delete.
- `customers`: each customer reads and edits (name, phone) only their own row; admins read all.
- Storage bucket `stl-uploads` (private, 50 MB per file): signed-in customers can upload a new `.stl` / `.obj` only into `incoming/<their user id>/`, and download only their own files (for Order again). Admins can download or delete any file. Visitors who aren't signed in can upload **only** into `pending/<id>/` of an account created in the last hour that hasn't confirmed its email yet (at most 3 files) — that's the held order at sign-up. Nobody else can upload without signing in.

# 4. Admin dashboard — `admin.html`

## 4.1 Adding an admin

1. Supabase dashboard › project **3D Print Service** › Authentication › Users › **Add user › Create new user**. Enter the email and a password, tick **Auto confirm user**.
2. Add them to the admins list (SQL editor):
   `insert into public.admins (user_id) select id from auth.users where email = 'their@email.com';`
3. **Keep "Allow new users to sign up" turned ON** (Authentication › Sign In / Providers) — customers need it to create accounts. Signing up never gives anyone admin access; only the `admins` list does.

To remove an admin: `delete from public.admins where user_id = (select id from auth.users where email = 'their@email.com');`

## 4.2 Using it

- Tabs filter by status (**Active** = everything not delivered or cancelled). Search matches ID, name, phone or email.
- **Final price**, **Status** and **Private notes** are saved with **Save**. An order can't be marked *Quoted* without a final price.
- **WhatsApp customer** opens WhatsApp with a message that matches the status shown in the box (so set the status first). Phone numbers starting with `0` are turned into `256…`.
- **Copy tracking link** copies the customer's private tracking link.
- **Account** shows the email of the customer account that placed the order ("None" for orders from before accounts).
- **Awaiting email** tab: orders held at sign-up whose customer hasn't clicked the confirmation link yet. They move to Received (and into Active) by themselves once confirmed. Not yet cleaned up automatically if never confirmed (see the progress notes).
- **Download** gives a 2-minute download link to the customer's file.
- The list refreshes itself every minute (not while you are typing in an order).

## 4.3 Settings tab (prices, materials, colours, delivery)

Switch between **Orders** and **Settings** at the top of the admin page.

- **General prices:** base fee per order, minimum order, machine time per hour, print speed (grams per hour) and the largest printable size. Press **Save prices**.
- **Materials & colours:** edit description, density and **Price per gram (UGX)**, then **Save** on that material. Untick **On sale** to hide a material from customers. Click a colour to mark it out of stock (shown crossed out) and again to bring it back. **×** deletes a colour; **Delete** removes a material and its colours. Add new ones with **+ Add material** and the **New colour** box.
- **Delivery options:** one row per area with its fee. Untick **On** to hide one for a while.

Changes only affect new quotes. Existing orders keep the estimate and final price they already have.

## 4.5 🧪 Builds tab (pending builds tracker)

The admin page's third tab lists every feature that isn't live yet — the same idea as the MiniMakers Builds tracker, but **saved in the database (table `builds`)**, so it's the same on your phone and PC and nothing needs copying into the code.

- Each build has a title (start it with an emoji), where it lives, a **status** — `Idea` → `Building` → `Testing` → `Ready to go live` → `Live` — a start date, notes and a **checklist of steps** with a progress bar.
- **Tick a step** and it saves immediately. **Add a step** in the box under the list (Enter or Add). **×** removes a step.
- **Change the status** with the drop-down on the card; moving a build out of Idea fills in today as its start date if it has none.
- **✏️ Edit notes & details** opens notes, title, where and start date, with **Save details** and **Delete build**.
- **+ New build** adds one. Tabs filter by status (**Not live yet** is everything except Live).
- Order on screen: Building, Testing, Ready to go live, Idea, then Live.
- Only admins can see or change builds (security rules on `builds`).
- `docs/PROGRESS.md` still records decisions and history; the Builds tab is the day-to-day checklist. When a build goes live, tick its steps, set it to Live, and add a line to the change log (section 9).

## 4.4 Wording of WhatsApp messages

The messages are in `waMessage()` in `admin.html`. Business name, payment details and site address come from `config.js` (section 5.3).

# 5. Order page (`test.html`, later `index.html`) and tracking page

## 5.1 Order page

1. On opening, it loads `pricing`, the materials, colours and delivery areas that are switched on. If that fails it shows "we couldn't load our prices" instead of wrong prices.
2. The customer picks a file (STL/OBJ, up to 50 MB). It is measured in the browser: size, volume, triangle count. View buttons: 3D, Front, Side, Top.
3. **Checks:** if the longest side is under 8 mm it asks "was it drawn in inches?" and can scale ×25.4. If the model can't fit the largest printable size from Settings (turned any way) it tells the customer it will be split into parts, printed separately and joined into one piece after printing, and still lets them order. Both are added to the order's notes.
4. **Estimate:** plastic used = volume × density × (30% + 70% × infill) × quantity. Price = grams × price per gram + hours × machine rate + base fee, topped up to the minimum order, plus delivery. Hours = grams ÷ print speed.
5. **Place the order.** Signed out, the button says **Sign in & place order** and opens the sign-in box on the **Create account** tab (name, WhatsApp/phone, email, password twice, "Show passwords"). Signed in, section 3 shows "Ordering as …" with name and phone filled in from their account, and the button says **Request final quote**.
6. **New customers — order held until the email is confirmed:** right after **Create account**, the page uploads the model to `pending/<new user id>/` and calls `hold_order`. The box then says "Your order PP-… is saved. We've emailed a link…", and the page behind it shows **Order saved — PP-…** with "Confirm your email and it goes straight to us". The confirmation link opens `account.html?confirmed=1` on whatever phone or browser it is clicked on, which shows "Your email is confirmed" and the order as Received. In the admin page held orders show as **Awaiting email** (their own tab, not in Active) until confirmed.
   - Backup: the model and settings are also kept in the browser (IndexedDB, key `mk-draft`, 3 days) in case holding fails; `test.html` restores them when opened again in that browser. If holding fails, the box says so and asks the customer to place the order again after confirming.
   - Signed-in customers opening the order page see a banner with their orders in progress (e.g. "PP-1006 — final quote coming soon") and a link to My orders.
7. **Sending:** uploads the file to `stl-uploads/incoming/<user id>/…` (skipped for Order again with the stored file), then calls `place_order`. Any change to name/phone is saved back to their account. The customer sees the order number, **Go to My orders** and **Copy tracking link** (the link itself isn't shown on screen).
   - If the signed-in account is the shop's **admin** account, section 3 shows a warning ("You're signed in with the shop's admin account…") with a sign-out link. The admin page and the order page share one sign-in per browser, so signing in on `admin.html` also signs you in on `test.html`. **To test as a customer, sign out first** (or use another browser / a private window).
8. **Order again** (`test.html?reorder=PP-1003`, from My orders): loads that order's settings and — if the file still exists — its model, priced at today's prices; it's added to the notes as "[Order again of PP-1003]" and comes in as Received for checking. If the file was deleted (30 days after delivery) it copies the settings and asks the customer to upload the file again. A material, colour or delivery option that's no longer available is pointed out.

## 5.2 Tracking page (`track.html?o=ORDER&t=TOKEN`)

Shows the steps Received → Quoted → Paid → Printing → Ready → Done (or Cancelled), the estimate or final price, and — when Quoted — the final price, plus how to pay if `PAY_INFO` is set (otherwise it says payment details are sent with the quote). A wrong or partial link shows "Order not found".

## 5.4 My orders (`account.html`)

Signed out: Sign in / Create account buttons. Signed in: "Hi <name>", **+ New order**, and two tabs:
- **Orders:** each order with status, model, settings, final price (or estimate), a status message, the payment note when Quoted, and **Track** / **↻ Order again**. Shows until when the same model can be reordered, or that it was deleted.
- **My details:** name and WhatsApp/phone (saved to their account), email (their sign-in, read-only), **Change password**, **Sign out**.

## 5.5 Sign-in box (`customer-auth.js`)

One shared box with four screens in use: **Sign in**, **Create account**, **Forgot password** (emails a reset link that opens `account.html`, which then asks for a new password) and **New password**. Passwords: at least 8 characters, typed twice when creating. Friendly messages for wrong password, unconfirmed email, existing account and too many tries. It exposes `window.MK` (`MK.sb` is the one Supabase connection each page uses). `MK.onSignupPending` (set by the order page) is called after a successful sign-up without a session, to hold the order; `MK.returnTo` is where the confirmation link should land.
   - **Kept for future use (owner's decision, 17 Dec 2026):** the file also contains a **"type the 6-digit code from the email" screen** (`code` mode in `setMode`, the `mkCode` box, "Send a new code" / "Wrong email?" links, and `verifyOtp({ type: 'signup' })`). Nothing opens it at the moment — **don't delete it**. To switch it on later: (1) add the code to Supabase › Authentication › Emails › Templates › **Confirm signup** with `{{ .Token }}` (keep the link too, so customers can use either); (2) in the sign-up branch of `customer-auth.js`, after the order is held, call `setMode('code')` instead of showing the "we've emailed a link" message. Customers could then confirm by typing the code on the same page, without leaving it.

**Supabase settings this needs (owner, in the Supabase dashboard of "3D Print Service"):**
- Authentication › **URL Configuration** (done 17 Dec 2026): Site URL `https://bethwell.github.io/3d-print-service` and Redirect URLs `https://bethwell.github.io/3d-print-service/**` (change both when the domain is set up). Without this, confirmation and reset links open the wrong address.
- Authentication › **Emails › SMTP Settings** — **done 17 Dec 2026**: custom SMTP through **Brevo**, same Brevo account, login and SMTP key as MiniMakers (host `smtp-relay.brevo.com`, port `587`). **Sender email `no-reply@minimakers.me`, sender name `Maker Kraft`.** The sender must be on a domain verified in Brevo — `no-reply@makerkraft.me` was refused by Brevo ("sender not valid") because makerkraft.me isn't verified. To use a Maker Kraft address later: verify that domain in Brevo (Settings › Senders, Domains & Dedicated IPs › Domains, add its DNS records), then change the sender email here. Brevo's free plan (300 emails/day) is shared by both sites; replacing or deleting the shared SMTP key in Brevo stops **both** sites' emails until both are updated. Check sent emails in Brevo › Transactional › Logs.
- Authentication › **Rate Limits**: emails sent per hour = **30** (was 2), set 17 Dec 2026.
- **How to test the email settings:** Authentication › Users › your user › **Send password recovery**, then check the inbox (and Brevo's logs). Supabase doesn't check the SMTP password when you save it.
- Authentication › Sign In / Providers: **Allow new users to sign up = ON**, **Confirm email = ON**.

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
| 17 Dec 2026 | **Customer accounts** (test page): estimate without an account; sign in / create account (email + password) to place an order; model kept while confirming email; My orders page `account.html` with Order again; shared sign-in box `customer-auth.js`. Database: `customers` table + sign-up trigger, `orders.customer_id`, `my_orders()`, `place_order` now needs a signed-in customer, uploads only into each customer's own folder. Admin order cards show the account. Migration `20261217_004_customer_accounts.sql`. |
| 17 Dec 2026 | Supabase email settings: Site URL / Redirect URLs set; Brevo custom SMTP (shared with MiniMakers) with sender `no-reply@minimakers.me` named "Maker Kraft"; email rate limit 30/hour. Tested with a password-recovery email to the owner. |
| 17 Dec 2026 | Order page: warning when signed in with the admin account; confirmation no longer shows the tracking link (Copy tracking link button instead). Test orders PP-1003–PP-1005 were placed by the owner while signed in as admin. |
| 17 Dec 2026 | **Held orders at sign-up**: a new customer's order is saved online right after Create account (status `awaiting_email`, file in `pending/<user id>/`) and released to the shop when they confirm their email on any device; confirmation link now lands on My orders (`account.html?confirmed=1`). Order page shows a banner of the customer's orders in progress. Admin: Awaiting email status/tab, readable status names. Tracking page handles held orders. Migrations `20261217_005_held_orders.sql`, `20261217_006_allow_pending_files.sql`. |
| 17 Dec 2026 | Decision: the unused email-code screen in `customer-auth.js` is kept for future use (how to switch it on: section 5.5). |
| 17 Dec 2026 | **🧪 Builds tab** in the admin page: pending builds tracker saved in the database (table `builds`, admins only), filled with 17 builds from the progress notes. Migration `20261217_007_builds_tracker.sql`. |
