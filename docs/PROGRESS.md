# 3D Print Service — Order Platform Progress

Goal: automate the order flow with a lean, near-zero-cost platform.
Last updated: 16 Dec 2026 (afternoon)

> **Day-to-day tracking now lives in the admin page › 🧪 Builds tab** (17 Dec 2026): each build's status and checklist. This file keeps the decisions, history and detailed plans behind them.

## Decisions made
- Payment: manual — we confirm the price, then the customer pays. Payment method on hold while the owner chooses a payment processor (16 Dec)
- Pricing: instant estimate on the site, owner approves before printing
- Customers: no accounts — checkout with phone/email, tracking link per order
- Notifications: new-order alert to owner, automatic customer status updates, admin dashboard
- Stack (changed 16 Dec 2026 to match the MiniMakers website): static site on GitHub Pages (own repo, custom domain via CNAME) + Supabase (orders table, STL storage, admin sign-in, edge functions) + Brevo (emails). Replaces the earlier Google Sheet / Drive / Apps Script plan
- Supabase project: "3D Print Service" (ref enriaczxbxqggnwepwuj), org "Mini makers Uganda", region eu-west-2. Free plan: 1 GB file storage shared with the MiniMakers project, 50 MB max per upload, projects pause after 7 days idle
- STL files: stored in Supabase Storage and deleted automatically ~30 days after delivery
- Tracking: each order gets a random secret token; tracking link /track?o=ID&t=TOKEN; a database function returns only that order's status

## Status
| # | Item | Status | Notes |
|---|------|--------|-------|
| 1 | Plan & architecture | Done | See decisions above |
| 2 | Customer page sample (`index.html`, was `customer-page-sample.html`) | Done | Upload, 3D preview, estimate, details, confirmation screen. Placeholder prices/brand |
| 3 | Real pricing numbers | Waiting on owner | See "Needed from owner" |
| 4 | Branding (name, logo, colours) | Waiting on owner | |
| 5 | GitHub repo + Supabase project | Done | Created 16 Dec 2026. Repo: bethwell/3d-print-service |
| 6 | Database: orders table, status values, tracking function, security rules | Done | 16 Dec. See supabase/migrations and the maintainer guide. Columns: ID, token, date, name, phone, email, file path, material, colour, infill, qty, delivery, estimate, final price, status, notes | Columns: ID, token, date, name, phone, email, file path, material, colour, infill, qty, delivery, estimate, final price, status, notes |
| 7 | STL upload to Supabase Storage (50 MB cap) + 30-day clean-up | Half done | Upload working from test.html; clean-up still to do |
| 8 | Admin page (admin.html): owner sign-in, order list, status dropdown, final price, WhatsApp button per order | Done | 16 Dec. Owner's admin account set up |
| 9 | Edge function: new-order email to owner + status emails to customer (Brevo) | To do | Quoted email includes MoMo payment details |
| 10 | Customer tracking page (track.html) | Done | 16 Dec |
| 8b | Price settings in admin (materials, colours in stock, delivery areas, base fee, min order, machine rate, max print size) | Done | 16 Dec. Idea from Pixel Print. Filled with placeholder prices — owner to enter real ones |
| 11 | Connect customer page to Supabase (test.html first): read price settings, upload, place order | Done on test.html | 16 Dec. Copy to index.html when owner approves |
| 11c | Several models in one order (cart) | To do | Idea from Pixel Print. Needs an order_items table |
| 11d | Delivery priced by area at checkout | Done | Areas and fees come from Settings |
| 11e | Model checks on upload: bigger than build volume, drawn in inches (tiny), triangle count; front/top/side view buttons | Done | On test.html |
| 11f | Tell customers when their file is deleted | Done | Confirmation + tracking page (30 days after delivery) |
| 11b | Daily keep-alive GitHub Action | To do | Stops the free project pausing in quiet weeks |
| 12 | GitHub Pages + domain | Half done | Pages on 16 Dec: https://bethwell.github.io/3d-print-service. Domain still to do |
| 12b | Test end-to-end with a real order | To do | |
| 13 | Tune estimate formula against slicer results | To do | Compare 5–10 real jobs |
| 14 | Launch | To do | |

## Pending (agreed, not started) — 16 Dec 2026

### A. Customer accounts — BUILT on test.html (17 Dec 2026)
- Done: estimate without an account; sign in / create account (email + password) when placing an order; model kept while the customer confirms their email; My orders page (`account.html`) with Track and Order again; My details; forgot / change password; admin shows the account on each order. See the maintainer guide, sections 2, 3, 5.1, 5.4, 5.5.
- Order again reuses the stored model until it is deleted 30 days after delivery, then asks for the file again.
- **Owner steps still needed before real customers can sign up:**
  - [x] Supabase › Authentication › URL Configuration: Site URL and Redirect URLs set (17 Dec)
  - [x] Brevo SMTP connected (17 Dec) — shared with MiniMakers, sender no-reply@minimakers.me named "Maker Kraft", 30 emails/hour. Recovery email to owner delivered.
  - [ ] Later: own domain (e.g. makerkraft.me) verified in Brevo, then switch the sender email
  - [ ] Keep "Allow new users to sign up" and "Confirm email" ON
  - [ ] Test: create a customer account on test.html with a second email address, confirm it, place an order, check My orders and Order again
- Optional: Supabase › Authentication › Password security › turn on leaked-password protection (blocks passwords known from data breaches; may need a paid Supabase plan).
- **Held orders at sign-up (17 Dec, option 2 chosen by owner):** a new customer's order is saved online right after Create account and goes to the shop when they click the confirmation link on any device; they land on My orders. Built and tested (database rules + pages); owner to retest with a second email address.
  - [ ] To do: clean up held orders (and their files in `pending/`) that are never confirmed, e.g. after 3 days — with the 30-day file clean-up job.
  - [x] Unused "6-digit email code" screen in customer-auth.js: **kept for future use** (owner, 17 Dec). How to switch it on is in the maintainer guide, section 5.5.
- Later: branded Maker Kraft confirmation / reset email templates.

### B. Online payment with Nylon Pay (after A)
- Same design as MiniMakers (`nylonpay-start` + `nylonpay-webhook` Edge Functions, `payments` + `webhook_deliveries` tables, `NYLONPAY_MODE` secret, sandbox first).
- Pay button on quoted orders (My orders, and the tracking page once signed in). The amount is always read from the order's **final price** in the database, never from the customer's screen; the server checks the order belongs to the signed-in customer (`orders.customer_id` = their login). Successful payment → order moves to **Paid** automatically (and `paid_at` set). Use getStatus as a fallback when no webhook arrives.
- Draft database change (not applied): `docs/drafts/payments-draft.sql` — rework it for accounts before applying.
- **Keep Maker Kraft's payments separate from MiniMakers in the same Nylon Pay account:** create a separate sandbox API key "Maker Kraft" (Nylon Pay › API Settings, REST API) and attach Maker Kraft's webhook URL to that key (`https://enriaczxbxqggnwepwuj.supabase.co/functions/v1/nylonpay-webhook`). Check how the MiniMakers webhook is set up: if it is a standalone endpoint for "All wallet accounts" it would also receive Maker Kraft's payments — move it onto the MiniMakers API key, or scope each to its own wallet account.
- Owner steps (Claude never handles keys): paste `NYLONPAY_API_KEY`, `NYLONPAY_API_SECRET`, `NYLONPAY_WEBHOOK_SECRET`, `NYLONPAY_MODE` = `test` into Supabase › Edge Functions › Secrets for project "3D Print Service".
- Until then: `PAY_INFO` stays empty in config.js and no payment details are shown.
- **Flow confirmed by owner (17 Dec, after testing a quote end to end):** owner sets the final price in admin → the customer sees it on My orders / tracking (working now) → customer taps **Pay UGX …** next to the final price → mobile money prompt on their phone → once Nylon Pay **verifies** the payment (webhook, or getStatus check), the order becomes **Paid — order confirmed** automatically. In the admin page it then shows as Paid/confirmed with the amount, phone, mode (test/live) and Nylon Pay transaction ID, ready to print — the owner doesn't have to mark it by hand. Failed or cancelled payments leave the order Quoted and tell the customer to try again.

### C1. Profile icon with a drop-down menu (owner asked 17 Dec — later)
- Same as the MiniMakers account icon (`acct-pill` + `acMenuRender` in stem-robot-academy `learn/test.html`): a round avatar in the header of every customer page (order page, My orders, tracking), with the customer's first name on wider screens.
- Tap it to open a drop-down:
  - Signed out: **Sign in** / **Create account**.
  - Signed in: their name and email, **📦 My orders**, **⚙️ My details**, **🔑 Change password**, **🚪 Sign out**; for the shop's admin account also **🛠️ Admin dashboard**.
- Closes on a tap outside or Esc, opens towards the side of the screen that has room. Replaces the "My orders / Sign in" header link and the sign-out link in section 3 of the order page.

### C0. Customers tab in the admin page (owner asked 17 Dec — later)
- List customer accounts (name, phone, email, joined, confirmed or not, number of orders) with their orders, and **Delete account** for test or spam sign-ups (never the admin account). Deleting removes the login and profile; their orders stay, without an account.
- Until then: delete a test account in Supabase › Authentication › Users, or ask Claude. (17 Dec: test account minimakersug@gmail.com deleted on request.)

### C. Admin page updates (with A and B)
- Show the customer account and payment status (amount, mode, transaction) on each order.
- WhatsApp quote message: point to the Pay button instead of "we'll send you how to pay".

### D. Web address (decide before launch)
- The site lives at bethwell.github.io/3d-print-service, which shows the GitHub name and repo in every address. Owner chose to leave it while testing (17 Dec); repo stays public.
- Options when ready: own domain on GitHub Pages (e.g. makerkraft.me, also lets emails come from @makerkraft once verified in Brevo); or Cloudflare Pages (makerkraft.pages.dev, repo can be private); or both. When it changes: update `SITE_URL` in config.js, Supabase Site URL + Redirect URLs, and the Brevo sender if the domain is verified.

### E. Final test against a checklist (end of development)
- Before launch, test every feature against a checklist **built from the maintainer guide** (each section and each change-log line becomes checklist rows) plus the decisions in this file.
- Each row: feature, where (page/role: visitor, customer, admin), steps, expected result, Pass/Fail, notes. Two kinds: database/security checks Claude runs directly on Supabase, and click-through checks the owner does on a phone and a PC (signed out, as a customer, as admin).
- Keep the maintainer guide accurate as features are built, since the checklist is generated from it.

## Needed from owner
- [x] Admin login created and added to the admins list (16 Dec 2026)
- [x] ~~Turn off public sign-ups~~ — no longer wanted: sign-ups must stay ON for customer accounts (17 Dec)
- [ ] Real prices, colours in stock and delivery areas/fees — enter them yourself in admin.html > Settings once signed in
- [x] Business name: Maker Kraft · shop WhatsApp: +256 755 051101 (in config.js, 16 Dec)
- [ ] Payment: owner is choosing a payment processor. Until then no payment details are shown (PAY_INFO empty in config.js)
- [ ] Order-alert email address
- [ ] Domain name (if any)

## Ideas noted from Pixel Print (pixelacademyafrica.com, 16 Dec 2026)
- They charge the estimate immediately with no review; our manual price check is a selling point — say so on the page
- Avoid: sign-up before seeing a price; a base fee per model (charges many-part orders repeatedly); VAT unless registered

## Later / nice to have
- Downloadable receipt once an order is Paid
- Limit how many orders one visitor can place per hour (spam protection)
- Online mobile-money payment — now planned with Nylon Pay (see B)
- Automatic WhatsApp/SMS notifications
- Exact quotes via server-side slicing
- Discount codes, bulk pricing
