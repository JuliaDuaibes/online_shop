begin;

create table public.store_admins (
  user_id uuid primary key references auth.users(id) on delete cascade
);
create table public.categories (
  id uuid primary key default gen_random_uuid(),
  name text not null unique check (char_length(btrim(name)) between 1 and 100)
);
create table public.products (
  id uuid primary key default gen_random_uuid(),
  category_id uuid references public.categories(id),
  name text not null check (char_length(btrim(name)) between 1 and 150),
  description text not null check (char_length(btrim(description)) between 1 and 5000),
  price_minor integer not null check (price_minor between 1 and 100000000),
  stock bigint not null check (stock >= 0),
  photos text[] not null default '{}' check (cardinality(photos) <= 8),
  published boolean not null default false
);
create index products_published_photos_idx on public.products using gin (photos) where published;
create table public.orders (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null unique,
  request_payload jsonb not null,
  created_at timestamptz not null default now(),
  customer_name text not null,
  phone text not null,
  city text not null,
  address text not null,
  total_minor bigint not null check (total_minor > 0),
  status text not null default 'new' check (status in ('new', 'confirmed', 'delivered', 'cancelled'))
);
create table public.order_items (
  order_id uuid references public.orders(id),
  product_id uuid references public.products(id),
  product_name text not null,
  unit_price_minor integer not null check (unit_price_minor > 0),
  quantity integer not null check (quantity between 1 and 99),
  primary key (order_id, product_id)
);

alter table public.store_admins enable row level security;
alter table public.categories enable row level security;
alter table public.products enable row level security;
alter table public.orders enable row level security;
alter table public.order_items enable row level security;
revoke all on public.store_admins, public.categories, public.products, public.orders, public.order_items from public, anon, authenticated;
grant select on public.categories, public.products to anon, authenticated;
grant insert, update on public.categories, public.products to authenticated;
grant select on public.orders, public.order_items to authenticated;

create function public.is_store_admin() returns boolean
language sql stable security definer set search_path = ''
as $$ select exists (select 1 from public.store_admins where user_id = auth.uid()) $$;
revoke all on function public.is_store_admin() from public, anon, authenticated;
grant execute on function public.is_store_admin() to anon, authenticated;

create policy published_products on public.products for select to anon, authenticated using (published);
create policy admin_products_read on public.products for select to authenticated using ((select public.is_store_admin()));
create policy visible_categories on public.categories for select to anon, authenticated using (
  exists (select 1 from public.products where category_id = categories.id and published)
);
create policy admin_categories_read on public.categories for select to authenticated using ((select public.is_store_admin()));
create policy admin_products_insert on public.products for insert to authenticated with check ((select public.is_store_admin()));
create policy admin_products_update on public.products for update to authenticated using ((select public.is_store_admin())) with check ((select public.is_store_admin()));
create policy admin_categories_insert on public.categories for insert to authenticated with check ((select public.is_store_admin()));
create policy admin_categories_update on public.categories for update to authenticated using ((select public.is_store_admin())) with check ((select public.is_store_admin()));
create policy admin_orders_read on public.orders for select to authenticated using ((select public.is_store_admin()));
create policy admin_items_read on public.order_items for select to authenticated using ((select public.is_store_admin()));

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('product-photos', 'product-photos', false, 5242880, array['image/jpeg', 'image/png', 'image/webp']);

create policy published_photos on storage.objects for select to anon, authenticated using (
  bucket_id = 'product-photos' and exists (
    select 1 from public.products where published and photos @> array[objects.name]
  )
);
create policy admin_photos_read on storage.objects for select to authenticated
  using (bucket_id = 'product-photos' and (select public.is_store_admin()));
create policy admin_photos_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'product-photos' and (select public.is_store_admin()));

create function public.place_order(
  p_request_id uuid, p_name text, p_phone text, p_city text, p_address text, p_items jsonb
) returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  payload jsonb;
  existing public.orders%rowtype;
  requested record;
  product public.products%rowtype;
  order_id uuid := gen_random_uuid();
  total bigint := 0;
  item_rows jsonb := '[]'::jsonb;
begin
  if p_request_id is null
    or coalesce(char_length(btrim(p_name)), 0) not between 1 and 150
    or coalesce(btrim(p_phone), '') !~ '^[+0-9 ()-]{7,25}$'
    or char_length(regexp_replace(p_phone, '[^0-9]', '', 'g')) not between 7 and 15
    or coalesce(char_length(btrim(p_city)), 0) not between 1 and 100
    or coalesce(char_length(btrim(p_address)), 0) not between 1 and 500
    or jsonb_typeof(p_items) is distinct from 'array' then
    raise exception 'invalid_order';
  end if;
  if jsonb_array_length(p_items) not between 1 and 100 then
    raise exception 'invalid_order';
  end if;

  payload := jsonb_build_array(btrim(p_name), btrim(p_phone), btrim(p_city), btrim(p_address), p_items);
  perform pg_advisory_xact_lock(hashtextextended(p_request_id::text, 0));
  select * into existing from public.orders where request_id = p_request_id;
  if found then
    if existing.request_payload <> payload then raise exception 'invalid_order'; end if;
    return existing.id;
  end if;

  if (select count(distinct item.product_id)
      from jsonb_to_recordset(p_items) as item(product_id uuid)) <> jsonb_array_length(p_items) then
    raise exception 'invalid_order';
  end if;

  for requested in
    select * from jsonb_to_recordset(p_items) as item(product_id uuid, quantity integer, price_minor integer)
    order by item.product_id
  loop
    if requested.quantity is null or requested.quantity not between 1 and 99 then
      raise exception 'invalid_order';
    end if;
    select * into product from public.products where id = requested.product_id for update;
    if not found or not product.published or product.stock < requested.quantity then
      raise exception 'stock_changed';
    end if;
    if product.price_minor is distinct from requested.price_minor then
      raise exception 'price_changed';
    end if;
    total := total + product.price_minor::bigint * requested.quantity;
    update public.products set stock = stock - requested.quantity where id = product.id;
    item_rows := item_rows || jsonb_build_array(jsonb_build_object(
      'product_id', product.id, 'product_name', product.name,
      'unit_price_minor', product.price_minor, 'quantity', requested.quantity
    ));
  end loop;

  insert into public.orders (id, request_id, request_payload, customer_name, phone, city, address, total_minor)
  values (order_id, p_request_id, payload, btrim(p_name), btrim(p_phone), btrim(p_city), btrim(p_address), total);
  insert into public.order_items (order_id, product_id, product_name, unit_price_minor, quantity)
  select order_id, item.product_id, item.product_name, item.unit_price_minor, item.quantity
  from jsonb_to_recordset(item_rows) as item(product_id uuid, product_name text, unit_price_minor integer, quantity integer);
  return order_id;
end;
$$;
revoke all on function public.place_order(uuid, text, text, text, text, jsonb) from public, anon, authenticated;
grant execute on function public.place_order(uuid, text, text, text, text, jsonb) to anon, authenticated;

create function public.set_order_status(p_id uuid, p_status text) returns void
language plpgsql security definer set search_path = ''
as $$
declare
  previous text;
  item record;
begin
  if not public.is_store_admin() then raise exception 'admin_required'; end if;
  select status into previous from public.orders where id = p_id for update;
  if not found then raise exception 'invalid_order'; end if;
  if previous = p_status then return; end if;
  if p_status is null or not (
    (previous = 'new' and p_status in ('confirmed', 'cancelled'))
    or (previous = 'confirmed' and p_status in ('delivered', 'cancelled'))
  ) then raise exception 'invalid_status'; end if;

  if p_status = 'cancelled' then
    for item in select product_id, quantity from public.order_items where order_id = p_id order by product_id
    loop
      update public.products set stock = stock + item.quantity where id = item.product_id;
    end loop;
  end if;
  update public.orders set status = p_status where id = p_id;
end;
$$;
revoke all on function public.set_order_status(uuid, text) from public, anon, authenticated;
grant execute on function public.set_order_status(uuid, text) to authenticated;

commit;
