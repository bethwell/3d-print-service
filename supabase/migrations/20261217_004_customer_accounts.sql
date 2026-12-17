-- Customer accounts: anyone can get an estimate, but placing an order needs a signed-in customer.
-- Sign-up is email + password (Supabase Auth). Applied 17 Dec 2026.

-- ---------- Customer profiles ----------
create table public.customers (
  id         uuid primary key references auth.users(id) on delete cascade,
  name       text not null default '' check (char_length(name) <= 120),
  phone      text not null default '' check (char_length(phone) <= 40),
  email      text not null default '',
  created_at timestamptz not null default now()
);
alter table public.customers enable row level security;
create policy "customer reads own profile"   on public.customers for select to authenticated using (id = auth.uid() or private.is_admin());
create policy "customer updates own profile" on public.customers for update to authenticated using (id = auth.uid()) with check (id = auth.uid());
-- email can't be changed through the profile (it follows the login)
revoke update on public.customers from authenticated;
grant update (name, phone) on public.customers to authenticated;

-- Profile row is made automatically at sign-up from the details typed in the form
create or replace function private.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.customers (id, name, phone, email)
  values (new.id,
          left(coalesce(new.raw_user_meta_data->>'name', ''), 120),
          left(coalesce(new.raw_user_meta_data->>'phone', ''), 40),
          coalesce(new.email, ''))
  on conflict (id) do nothing;
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function private.handle_new_user();

-- Keep the profile email in step if a customer changes their login email
create or replace function private.handle_user_email_change()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  update public.customers set email = coalesce(new.email, '') where id = new.id;
  return new;
end $$;
create trigger on_auth_user_email_changed after update of email on auth.users
  for each row execute function private.handle_user_email_change();

-- Profiles for anyone who signed up before this (the owner's account)
insert into public.customers (id, email) select id, coalesce(email,'') from auth.users on conflict do nothing;

-- ---------- Orders belong to a customer ----------
alter table public.orders add column customer_id uuid references public.customers(id) on delete set null;
create index orders_customer_idx on public.orders (customer_id, created_at desc);

-- place_order now needs a signed-in customer. The file must be in the customer's own upload folder,
-- or be the file of one of their earlier orders that hasn't been deleted yet (Order again).
create or replace function public.place_order(
  p_name text, p_phone text, p_email text,
  p_file_path text, p_file_name text, p_file_bytes bigint,
  p_material text, p_colour text, p_infill int, p_qty int, p_delivery text,
  p_size_mm text, p_grams_est numeric, p_hours_est numeric, p_estimate int,
  p_notes text
) returns table (order_id text, order_token uuid)
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'Please sign in to place an order'; end if;
  if p_file_path is not null then
    if not (p_file_path like 'incoming/' || uid::text || '/%'
            or exists (select 1 from public.orders o where o.customer_id = uid and o.file_path = p_file_path and o.file_deleted_at is null)) then
      raise exception 'That file does not belong to your account';
    end if;
    if not exists (select 1 from storage.objects where bucket_id = 'stl-uploads' and name = p_file_path) then
      raise exception 'Uploaded file not found';
    end if;
  end if;
  return query
  insert into public.orders (customer_id, name, phone, email, file_path, file_name, file_bytes,
      material, colour, infill, qty, delivery, size_mm, grams_est, hours_est, estimate, notes)
  values (uid, trim(p_name), nullif(trim(p_phone),''),
      coalesce(nullif(trim(p_email),''), (select email from auth.users where id = uid)),
      p_file_path, p_file_name, p_file_bytes,
      p_material, p_colour, p_infill, p_qty, p_delivery, p_size_mm, p_grams_est, p_hours_est, p_estimate,
      nullif(trim(p_notes),''))
  returning id, token;
end $$;
revoke execute on function public.place_order from public, anon;
grant execute on function public.place_order to authenticated;

-- My orders: a signed-in customer's own orders, without the owner's private notes
create or replace function public.my_orders()
returns table (id text, token uuid, created_at timestamptz, status text, status_updated_at timestamptz,
               material text, colour text, infill int, qty int, delivery text, size_mm text,
               estimate int, final_price int, notes text, file_name text, file_path text,
               file_available boolean, reorder_until timestamptz)
language sql stable security definer set search_path = public as $$
  select o.id, o.token, o.created_at, o.status, o.status_updated_at, o.material, o.colour, o.infill, o.qty,
         o.delivery, o.size_mm, o.estimate, o.final_price, o.notes, o.file_name, o.file_path,
         (o.file_path is not null and o.file_deleted_at is null),
         case when o.status = 'delivered' then o.status_updated_at + interval '30 days' end
  from public.orders o
  where o.customer_id = auth.uid()
  order by o.created_at desc;
$$;
revoke execute on function public.my_orders from public, anon;
grant execute on function public.my_orders to authenticated;

-- ---------- Uploads: signed-in customers only, into their own folder ----------
drop policy "customers upload stl" on storage.objects;
create policy "customers upload stl" on storage.objects for insert to authenticated
  with check (bucket_id = 'stl-uploads'
              and name like 'incoming/' || auth.uid()::text || '/%'
              and lower(name) ~ '\.(stl|obj)$');
-- Customers can download files of their own orders (needed for Order again).
-- Helper runs with owner rights because customers can't read the orders table directly.
create or replace function private.owns_file(p_path text)
returns boolean language sql stable security definer set search_path = public as $$
  select p_path like 'incoming/' || auth.uid()::text || '/%'
      or exists (select 1 from public.orders o
                 where o.customer_id = auth.uid() and o.file_path = p_path and o.file_deleted_at is null);
$$;
revoke execute on function private.owns_file(text) from public, anon;
grant execute on function private.owns_file(text) to authenticated;
create policy "customers read own stl" on storage.objects for select to authenticated
  using (bucket_id = 'stl-uploads' and private.owns_file(storage.objects.name));
