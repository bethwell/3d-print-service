-- Builds tracker for the admin page (🧪 Builds tab): every feature that isn't live yet, with status,
-- a checklist of steps, notes. Admins only. Applied 17 Dec 2026, filled from docs/PROGRESS.md.

create table public.builds (
  id         bigint generated always as identity primary key,
  title      text not null check (char_length(title) between 1 and 120),
  location   text not null default '' check (char_length(location) <= 120),   -- which page / where
  status     text not null default 'Idea'
             check (status in ('Idea','Building','Testing','Ready to go live','Live')),
  started    date,
  notes      text not null default '',
  checks     jsonb not null default '[]'::jsonb,                               -- [{ "t": "step", "d": true/false }]
  sort       int not null default 0,
  updated_at timestamptz not null default now()
);
alter table public.builds enable row level security;
create policy "admins read builds"   on public.builds for select to authenticated using (private.is_admin());
create policy "admins add builds"    on public.builds for insert to authenticated with check (private.is_admin());
create policy "admins change builds" on public.builds for update to authenticated using (private.is_admin()) with check (private.is_admin());
create policy "admins delete builds" on public.builds for delete to authenticated using (private.is_admin());
create trigger builds_touch before update on public.builds for each row execute function private.touch_updated_at();

insert into public.builds (title, location, status, started, sort, notes, checks) values
('🧾 Orders database & admin dashboard', 'admin.html', 'Live', '2026-12-16', 10,
 'Orders table, private tracking token, security rules, STL storage. Admin: order list, final price, status, WhatsApp button, file download.',
 '[{"t":"Orders table + security rules","d":true},{"t":"Private STL storage","d":true},{"t":"Admin sign-in and order list","d":true},{"t":"Final price, status, notes, WhatsApp button","d":true},{"t":"Owner admin login set up","d":true}]'),
('⚙️ Price settings', 'admin.html › Settings', 'Live', '2026-12-16', 20,
 'Owner edits prices, materials, colours in stock and delivery areas without code.',
 '[{"t":"Pricing, materials, colours, delivery tables","d":true},{"t":"Settings tab in admin","d":true},{"t":"Owner enters real prices, colours and delivery fees","d":false}]'),
('📍 Order tracking page', 'track.html', 'Live', '2026-12-16', 30,
 'Customer sees Received → Quoted → Paid → Printing → Ready → Done with the final price.',
 '[{"t":"Tracking page with steps","d":true},{"t":"Final price shown when Quoted","d":true},{"t":"Held orders (awaiting email) handled","d":true}]'),
('🛒 Connected order page', 'test.html', 'Testing', '2026-12-16', 40,
 'Reads Settings, inches and too-big checks, view buttons, upload, real orders. Big models: split, printed in parts and joined.',
 '[{"t":"Prices from Settings","d":true},{"t":"Upload + place order","d":true},{"t":"Inches / too-big checks, view buttons","d":true},{"t":"Maker Kraft name + WhatsApp button","d":true},{"t":"Owner test on phone and PC","d":false}]'),
('👤 Customer accounts', 'test.html, account.html', 'Testing', '2026-12-17', 50,
 'Estimate without an account; email + password to order. New customer''s order is held until they confirm their email (any device). My orders page with Order again. Email-code screen kept for future use.',
 '[{"t":"Database: customers, my_orders, per-customer uploads","d":true},{"t":"Sign-in / create account box","d":true},{"t":"My orders page + Order again","d":true},{"t":"Supabase Site URL + Redirect URLs","d":true},{"t":"Brevo SMTP connected","d":true},{"t":"Held order at sign-up, released on email confirmation","d":true},{"t":"Owner retest: new account on a private window","d":false},{"t":"Owner test: Order again and Forgot password","d":false}]'),
('💳 Nylon Pay payments', 'test.html, account.html, track.html, admin.html', 'Idea', null, 60,
 'Pay button next to the final price. Amount always from the final price in the database. Verified payment → order Paid / confirmed automatically; admin sees amount, phone, mode and transaction ID. Separate Maker Kraft API key with its own webhook.',
 '[{"t":"Payments database (rework draft for accounts)","d":false},{"t":"nylonpay-start + nylonpay-webhook functions","d":false},{"t":"Pay button on My orders and tracking","d":false},{"t":"Payment status on admin orders","d":false},{"t":"Owner: Maker Kraft sandbox API key + webhook URL in Nylon Pay","d":false},{"t":"Owner: secrets in Supabase","d":false},{"t":"Sandbox test: success, failure, cancel","d":false},{"t":"Switch to live keys","d":false}]'),
('🔔 Email alerts', 'Supabase function + Brevo', 'Idea', null, 70,
 'New-order email to the owner; status emails to the customer.',
 '[{"t":"Owner: order-alert email address","d":false},{"t":"New-order email to owner","d":false},{"t":"Status change emails to customer","d":false}]'),
('🙂 Profile icon menu', 'all customer pages', 'Idea', null, 80,
 'Like MiniMakers: round icon in the header with a drop-down — Sign in / Create account; or name, email, My orders, My details, Change password, Sign out (+ Admin dashboard for the admin).',
 '[]'),
('👥 Customers tab in admin', 'admin.html', 'Idea', null, 90,
 'List customer accounts with their orders; Delete account for test or spam sign-ups (never the admin).',
 '[]'),
('🧹 File clean-up', 'Supabase', 'Idea', null, 100,
 'Delete model files 30 days after delivery; remove held orders (and files in pending/) never confirmed after 3 days. Storage is 1 GB shared with MiniMakers.',
 '[{"t":"30-day clean-up after delivery","d":false},{"t":"Unconfirmed held orders after 3 days","d":false}]'),
('⏰ Keep-alive', 'GitHub Action', 'Idea', null, 110,
 'Daily ping so the free Supabase project doesn''t pause in quiet weeks.',
 '[]'),
('🧺 Several models in one order', 'test.html', 'Idea', null, 120,
 'Cart: add several files to one order (idea from Pixel Print). Needs an order_items table.',
 '[]'),
('📐 Tune the estimate', 'test.html', 'Idea', null, 130,
 'Compare the estimate with slicer results for 5–10 real jobs and adjust the formula.',
 '[]'),
('🌐 Web address', 'GitHub Pages / Cloudflare', 'Idea', null, 140,
 'Decide before launch: own domain (e.g. makerkraft.me) and/or Cloudflare Pages. Then update SITE_URL, Supabase URLs and the Brevo sender.',
 '[]'),
('✅ Final checklist test', 'all pages', 'Idea', null, 150,
 'Checklist built from the maintainer guide; database checks by Claude, click-through checks by the owner on phone and PC.',
 '[]'),
('🚀 Launch', 'index.html', 'Idea', null, 160,
 'Copy test.html to the main page once everything is ready.',
 '[{"t":"Real prices, colours and delivery in Settings","d":false},{"t":"Logo / branding","d":false},{"t":"Payments live","d":false},{"t":"Web address decided","d":false},{"t":"Final checklist passed","d":false},{"t":"Copy test.html to index.html","d":false}]'),
('🧪 Builds tracker', 'admin.html › Builds', 'Testing', '2026-12-17', 170,
 'This tracker. Saved in the database, so it is the same on every device.',
 '[{"t":"builds table + admin-only rules","d":true},{"t":"Builds tab in admin","d":true},{"t":"Owner checks it on phone and PC","d":false}]');
