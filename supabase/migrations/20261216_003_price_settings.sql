-- Price settings the owner edits in admin.html (Settings tab).
-- Everyone can read what's switched on; only admins can change anything.

-- General prices (one row only)
create table public.pricing (
  id              int primary key default 1 check (id = 1),
  base_fee        int not null default 5000,     -- UGX, once per order
  min_order       int not null default 15000,    -- UGX, minimum before delivery
  machine_per_hour int not null default 2500,    -- UGX per estimated print hour (0 = don't charge)
  grams_per_hour  numeric not null default 12,   -- used to estimate print time
  max_x_mm        int not null default 300,      -- largest printer's build volume (K1 Max)
  max_y_mm        int not null default 300,
  max_z_mm        int not null default 300,
  updated_at      timestamptz not null default now()
);
insert into public.pricing (id) values (1);

create table public.materials (
  id            text primary key check (char_length(id) between 1 and 30),   -- e.g. PLA
  description   text not null default '' check (char_length(description) <= 60),
  density       numeric not null check (density > 0),                        -- g/cm³
  price_per_gram int not null check (price_per_gram >= 0),                   -- UGX
  active        boolean not null default true,
  sort          int not null default 0
);

create table public.colours (
  id          bigint generated always as identity primary key,
  material_id text not null references public.materials(id) on update cascade on delete cascade,
  name        text not null check (char_length(name) between 1 and 30),
  hex         text not null default '#cccccc' check (hex ~ '^#[0-9a-fA-F]{6}$'),
  active      boolean not null default true,      -- untick when out of stock
  sort        int not null default 0,
  unique (material_id, name)
);

create table public.delivery_areas (
  id      bigint generated always as identity primary key,
  name    text not null unique check (char_length(name) between 1 and 60),
  fee     int not null default 0 check (fee >= 0),  -- UGX
  note    text not null default '' check (char_length(note) <= 80),
  active  boolean not null default true,
  sort    int not null default 0
);

alter table public.pricing        enable row level security;
alter table public.materials      enable row level security;
alter table public.colours        enable row level security;
alter table public.delivery_areas enable row level security;

-- Public read (order page needs these)
create policy "anyone reads pricing"       on public.pricing        for select to anon, authenticated using (true);
create policy "anyone reads materials"     on public.materials      for select to anon, authenticated using (active or private.is_admin());
create policy "anyone reads colours"       on public.colours        for select to anon, authenticated using (active or private.is_admin());
create policy "anyone reads delivery"      on public.delivery_areas for select to anon, authenticated using (active or private.is_admin());

-- Admin writes
create policy "admins change pricing"   on public.pricing        for update to authenticated using (private.is_admin()) with check (private.is_admin());
create policy "admins add materials"    on public.materials      for insert to authenticated with check (private.is_admin());
create policy "admins change materials" on public.materials      for update to authenticated using (private.is_admin()) with check (private.is_admin());
create policy "admins delete materials" on public.materials      for delete to authenticated using (private.is_admin());
create policy "admins add colours"      on public.colours        for insert to authenticated with check (private.is_admin());
create policy "admins change colours"   on public.colours        for update to authenticated using (private.is_admin()) with check (private.is_admin());
create policy "admins delete colours"   on public.colours        for delete to authenticated using (private.is_admin());
create policy "admins add delivery"     on public.delivery_areas for insert to authenticated with check (private.is_admin());
create policy "admins change delivery"  on public.delivery_areas for update to authenticated using (private.is_admin()) with check (private.is_admin());
create policy "admins delete delivery"  on public.delivery_areas for delete to authenticated using (private.is_admin());

-- The anon role can call is_admin() inside the read policies above (it just returns false)
grant usage on schema private to anon;
grant execute on function private.is_admin() to anon;

create or replace function private.touch_updated_at()
returns trigger language plpgsql set search_path = public as $$
begin new.updated_at := now(); return new; end $$;
create trigger pricing_touch before update on public.pricing for each row execute function private.touch_updated_at();

-- Starting values = the placeholders from the sample page (owner will replace them)
insert into public.materials (id, description, density, price_per_gram, sort) values
  ('PLA',  'Everyday, rigid',       1.24, 200, 1),
  ('PETG', 'Tough, heat-resistant', 1.27, 260, 2),
  ('ABS',  'Durable, high-temp',    1.04, 280, 3),
  ('TPU',  'Flexible, rubbery',     1.21, 450, 4);

insert into public.colours (material_id, name, hex, sort)
select m.id, c.name, c.hex, c.sort
from public.materials m
cross join (values ('White','#f4f4f2',1),('Black','#26262b',2),('Grey','#9a9ca3',3),
                   ('Red','#d6372e',4),('Blue','#2f6fe0',5),('Orange','#ff7a1a',6)) as c(name,hex,sort);

insert into public.delivery_areas (name, fee, note, sort) values
  ('Pickup',            0,     'Free · from our workshop', 1),
  ('Kampala (boda)',    10000, 'Same or next day',         2);
