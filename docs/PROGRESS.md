# 3D Print Service — Order Platform Progress

Goal: automate the order flow with a lean, near-zero-cost platform.
Last updated: 16 Dec 2026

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

## Needed from owner
- [x] Admin login created and added to the admins list (16 Dec 2026)
- [ ] Turn off public sign-ups (Supabase > Authentication > Sign In / Providers)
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
- Online mobile-money payment (Flutterwave or Pesapal)
- Automatic WhatsApp/SMS notifications
- Exact quotes via server-side slicing
- Discount codes, bulk pricing
