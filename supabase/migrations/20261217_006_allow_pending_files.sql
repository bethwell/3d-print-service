-- Held orders keep their model in pending/<user id>/, so orders.file_path must allow that folder too.
alter table public.orders drop constraint orders_file_path_check;
alter table public.orders add constraint orders_file_path_check
  check (file_path like 'incoming/%' or file_path like 'pending/%');
