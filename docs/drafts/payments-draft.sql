-- DRAFT, NOT APPLIED. Written 16 Dec 2026 for Nylon Pay payments; to be reworked for customer accounts
-- (payments linked to the signed-in customer instead of the tracking-link token). See docs/PROGRESS.md "Pending".

-- Mobile money payments through Nylon Pay (same design as the MiniMakers site).
-- Only the server functions (nylonpay-start, nylonpay-webhook) write here; admins can read.

create table public.payments (
  id             uuid primary key default gen_random_uuid(),
  reference      text not null unique,           -- ours, sent to Nylon Pay
  order_id       text references public.orders(id) on update cascade on delete set null,
  transaction_id text,                           -- Nylon Pay's
  amount         int,
  currency       text default 'UGX',
  phone          text,
  status         text not null default 'pending'
                 check (status in ('pending','processing','successful','failed','cancelled')),
  mode           text,                           -- test / live
  failure_reason text,
  last_event     jsonb,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now()
);
create index payments_order_idx on public.payments (order_id, created_at desc);
create index payments_tx_idx on public.payments (transaction_id);
alter table public.payments enable row level security;
create policy "admins read payments" on public.payments for select to authenticated using (private.is_admin());

create table public.webhook_deliveries (
  delivery_id text primary key,
  provider    text,
  event       text,
  received_at timestamptz not null default now()
);
alter table public.webhook_deliveries enable row level security;   -- no policies: server only

alter table public.orders add column paid_at timestamptz;

-- Tracking page: also return the latest payment attempt (status only, nothing private)
drop function public.track_order(text, uuid);
create function public.track_order(p_id text, p_token uuid)
returns table (id text, status text, status_updated_at timestamptz, created_at timestamptz,
               material text, colour text, qty int, delivery text, estimate int, final_price int,
               paid_at timestamptz, pay_status text, pay_reason text, pay_mode text)
language sql stable security definer set search_path = public as $$
  select o.id, o.status, o.status_updated_at, o.created_at, o.material, o.colour, o.qty,
         o.delivery, o.estimate, o.final_price, o.paid_at,
         p.status, p.failure_reason, p.mode
  from public.orders o
  left join lateral (select status, failure_reason, mode from public.payments
                     where order_id = o.id order by created_at desc limit 1) p on true
  where o.id = p_id and o.token = p_token;
$$;
revoke execute on function public.track_order from public;
grant execute on function public.track_order to anon, authenticated;
