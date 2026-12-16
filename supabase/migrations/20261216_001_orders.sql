-- 3D Print Service: orders, admins, tracking, STL storage
-- Applied to project enriaczxbxqggnwepwuj on 16 Dec 2026.

-- ---------- Admins ----------
create table public.admins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  added_at timestamptz not null default now()
);
alter table public.admins enable row level security;

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.admins where user_id = auth.uid());
$$;
revoke execute on function public.is_admin() from public, anon;
grant execute on function public.is_admin() to authenticated;

create policy "admins can see admin list" on public.admins
  for select to authenticated using (public.is_admin());

-- ---------- Orders ----------
create sequence public.order_number_seq start 1001;

create table public.orders (
  id            text primary key default ('PP-' || nextval('public.order_number_seq')),
  token         uuid not null default gen_random_uuid(),
  created_at    timestamptz not null default now(),
  status        text not null default 'received'
                check (status in ('received','quoted','paid','printing','ready','delivered','cancelled')),
  status_updated_at timestamptz not null default now(),
  -- customer
  name          text not null check (char_length(name) between 1 and 120),
  phone         text check (char_length(phone) <= 40),
  email         text check (char_length(email) <= 200),
  -- model + settings
  file_path     text check (file_path like 'incoming/%'),
  file_name     text check (char_length(file_name) <= 200),
  file_bytes    bigint,
  file_deleted_at timestamptz,
  material      text not null check (char_length(material) <= 30),
  colour        text not null check (char_length(colour) <= 30),
  infill        int  not null check (infill between 0 and 100),
  qty           int  not null check (qty between 1 and 99),
  delivery      text not null check (char_length(delivery) <= 60),
  size_mm       text check (char_length(size_mm) <= 60),
  grams_est     numeric,
  hours_est     numeric,
  estimate      int,             -- UGX, shown to customer at order time
  final_price   int,             -- UGX, set by owner when quoting
  notes         text check (char_length(notes) <= 1000),   -- from customer
  admin_notes   text,                                       -- owner only
  constraint contact_required check (coalesce(phone,'') <> '' or coalesce(email,'') <> '')
);
create index orders_status_idx on public.orders (status, created_at desc);
alter table public.orders enable row level security;

-- Only admins read/change orders directly. Customers never touch the table:
-- they create orders with place_order() and read status with track_order().
create policy "admins read orders"   on public.orders for select to authenticated using (public.is_admin());
create policy "admins update orders" on public.orders for update to authenticated using (public.is_admin()) with check (public.is_admin());
create policy "admins delete orders" on public.orders for delete to authenticated using (public.is_admin());

create or replace function public.touch_status()
returns trigger language plpgsql set search_path = public as $$
begin
  if new.status is distinct from old.status then new.status_updated_at := now(); end if;
  return new;
end $$;
create trigger orders_touch_status before update on public.orders
  for each row execute function public.touch_status();

-- ---------- Customer: place an order ----------
create or replace function public.place_order(
  p_name text, p_phone text, p_email text,
  p_file_path text, p_file_name text, p_file_bytes bigint,
  p_material text, p_colour text, p_infill int, p_qty int, p_delivery text,
  p_size_mm text, p_grams_est numeric, p_hours_est numeric, p_estimate int,
  p_notes text
) returns table (order_id text, order_token uuid)
language plpgsql security definer set search_path = public as $$
begin
  if p_file_path is not null and not exists (
       select 1 from storage.objects where bucket_id = 'stl-uploads' and name = p_file_path) then
    raise exception 'Uploaded file not found';
  end if;
  return query
  insert into public.orders (name, phone, email, file_path, file_name, file_bytes,
      material, colour, infill, qty, delivery, size_mm, grams_est, hours_est, estimate, notes)
  values (trim(p_name), nullif(trim(p_phone),''), nullif(trim(p_email),''), p_file_path, p_file_name, p_file_bytes,
      p_material, p_colour, p_infill, p_qty, p_delivery, p_size_mm, p_grams_est, p_hours_est, p_estimate,
      nullif(trim(p_notes),''))
  returning id, token;
end $$;
revoke execute on function public.place_order from public;
grant execute on function public.place_order to anon, authenticated;

-- ---------- Customer: track an order (needs the secret token) ----------
create or replace function public.track_order(p_id text, p_token uuid)
returns table (id text, status text, status_updated_at timestamptz, created_at timestamptz,
               material text, colour text, qty int, delivery text, estimate int, final_price int)
language sql stable security definer set search_path = public as $$
  select o.id, o.status, o.status_updated_at, o.created_at, o.material, o.colour, o.qty,
         o.delivery, o.estimate, o.final_price
  from public.orders o where o.id = p_id and o.token = p_token;
$$;
revoke execute on function public.track_order from public;
grant execute on function public.track_order to anon, authenticated;

-- ---------- STL storage ----------
insert into storage.buckets (id, name, public, file_size_limit)
values ('stl-uploads', 'stl-uploads', false, 52428800)
on conflict (id) do nothing;

-- Anyone can upload a new file into incoming/ (no overwrite, no reading back).
create policy "customers upload stl" on storage.objects for insert to anon, authenticated
  with check (bucket_id = 'stl-uploads' and name like 'incoming/%'
              and lower(name) ~ '\.(stl|obj)$');
-- Admins can download and delete files.
create policy "admins read stl"   on storage.objects for select to authenticated
  using (bucket_id = 'stl-uploads' and public.is_admin());
create policy "admins delete stl" on storage.objects for delete to authenticated
  using (bucket_id = 'stl-uploads' and public.is_admin());
