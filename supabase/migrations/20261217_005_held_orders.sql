-- Held orders: a brand-new customer's order is saved online straight after sign-up, before they
-- confirm their email, and released to the shop when they click the confirmation link (on any device).
-- Applied 17 Dec 2026.

-- New status for held orders
alter table public.orders drop constraint orders_status_check;
alter table public.orders add constraint orders_status_check
  check (status in ('awaiting_email','received','quoted','paid','printing','ready','delivered','cancelled'));

-- Can this (just-created, not yet confirmed) account hold an order? Max 3 files, first hour only.
create or replace function private.can_hold(p_user text)
returns boolean language sql stable security definer set search_path = public as $$
  select p_user ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
     and exists (select 1 from auth.users u
                 where u.id = p_user::uuid and u.email_confirmed_at is null
                   and u.created_at > now() - interval '1 hour')
     and (select count(*) from storage.objects o
          where o.bucket_id = 'stl-uploads' and o.name like 'pending/' || p_user || '/%') < 3;
$$;
revoke execute on function private.can_hold(text) from public;
grant execute on function private.can_hold(text) to anon, authenticated;

-- Upload rule: the held model goes into pending/<new user id>/
create policy "held order upload" on storage.objects for insert to anon, authenticated
  with check (bucket_id = 'stl-uploads'
              and storage.objects.name ~ '^pending/[0-9a-f-]{36}/[^/]+\.(stl|obj|STL|OBJ)$'
              and private.can_hold(split_part(storage.objects.name, '/', 2)));

-- Hold the order (same details as place_order, plus the new account's id and email)
create or replace function public.hold_order(
  p_user_id uuid, p_email text,
  p_name text, p_phone text,
  p_file_path text, p_file_name text, p_file_bytes bigint,
  p_material text, p_colour text, p_infill int, p_qty int, p_delivery text,
  p_size_mm text, p_grams_est numeric, p_hours_est numeric, p_estimate int,
  p_notes text
) returns table (order_id text)
language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from auth.users u
                 where u.id = p_user_id and lower(u.email) = lower(trim(p_email))
                   and u.email_confirmed_at is null and u.created_at > now() - interval '1 hour') then
    raise exception 'This account can''t hold an order';
  end if;
  if (select count(*) from public.orders where customer_id = p_user_id and status = 'awaiting_email') >= 3 then
    raise exception 'Too many orders waiting for email confirmation';
  end if;
  if p_file_path is null or p_file_path not like 'pending/' || p_user_id::text || '/%'
     or not exists (select 1 from storage.objects where bucket_id = 'stl-uploads' and name = p_file_path) then
    raise exception 'Uploaded file not found';
  end if;
  return query
  insert into public.orders (customer_id, status, name, phone, email, file_path, file_name, file_bytes,
      material, colour, infill, qty, delivery, size_mm, grams_est, hours_est, estimate, notes)
  values (p_user_id, 'awaiting_email', trim(p_name), nullif(trim(p_phone),''), lower(trim(p_email)),
      p_file_path, p_file_name, p_file_bytes,
      p_material, p_colour, p_infill, p_qty, p_delivery, p_size_mm, p_grams_est, p_hours_est, p_estimate,
      nullif(trim(p_notes),''))
  returning id;
end $$;
revoke execute on function public.hold_order from public;
grant execute on function public.hold_order to anon, authenticated;

-- When the customer confirms their email, their held orders go to the shop as Received
create or replace function private.release_held_orders()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if old.email_confirmed_at is null and new.email_confirmed_at is not null then
    update public.orders set status = 'received', created_at = now()
    where customer_id = new.id and status = 'awaiting_email';
  end if;
  return new;
end $$;
create trigger on_auth_user_confirmed after update of email_confirmed_at on auth.users
  for each row execute function private.release_held_orders();

-- Customers can also read their held files (Order again) — owns_file covers pending/<uid>/ too
create or replace function private.owns_file(p_path text)
returns boolean language sql stable security definer set search_path = public as $$
  select p_path like 'incoming/' || auth.uid()::text || '/%'
      or p_path like 'pending/' || auth.uid()::text || '/%'
      or exists (select 1 from public.orders o
                 where o.customer_id = auth.uid() and o.file_path = p_path and o.file_deleted_at is null);
$$;
