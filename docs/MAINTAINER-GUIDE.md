---
title: "3D Print Service Website — Maintainer Guide"
subtitle: "How the order site is built and how to change it safely"
date: "Last updated: 16 December 2026"
---

# 1. Read this first

This guide is for anyone looking after the 3D print service order site, even if they have never seen it before.
**Every change to the site must update the matching section of this guide and add a line to the Change log (section 8) in the same commit.**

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
| Order & quote page | `index.html` | Live but sample only (placeholder prices, not connected yet) |
| Admin dashboard | `admin.html` | Live and working |
| Tracking page | `track.html` | To do |
| Test page for new features | `test.html` | To do |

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

## 4.3 Settings at the top of the script

`SUPABASE_URL`, `SUPABASE_KEY` (the *publishable* key, safe to be public), `SITE_URL` (used in tracking links — change it when the domain is set up), `BRAND` and `MOMO` (placeholders until the real business name and MoMo details are known). The WhatsApp message wording is in `waMessage()`.

# 5. Secrets

Only the Supabase **publishable** key may appear in the site's code. Never put the service-role / secret key or any email-service API key in the repository; those go in Supabase › Edge Functions › Secrets.

# 6. Free plan limits to keep in mind

Supabase free plan: 1 GB file storage **shared with the MiniMakers project** (same organisation), 50 MB per upload, and projects pause after 7 days with no activity. Planned: delete STL files ~30 days after delivery, and a daily keep-alive.

# 7. Undoing a mistake

Code: GitHub › Commits › open the commit › **Revert**. Database: write a new migration that reverses the change; don't edit old migration files.

# 8. Change log

| Date | Change |
|---|---|
| 16 Dec 2026 | Repo and Supabase project created. Customer page sample added as `index.html`. |
| 16 Dec 2026 | Database: `orders`, `admins`, `place_order`, `track_order`, `private.is_admin`, `stl-uploads` bucket and security rules. Admin dashboard `admin.html`. This guide started. |
| 16 Dec 2026 | GitHub Pages switched on (Settings › Pages › Deploy from branch `main`, folder `/ (root)`). |
