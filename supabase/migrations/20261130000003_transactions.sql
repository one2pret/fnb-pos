-- 20261130000003_transactions.sql (#12)
-- Skema transaksi kasir: Meja, Shift & kas, Order, Baris Order, Modifier, Pembayaran, Void.
--
-- Prinsip:
--  * Angka total DIHITUNG di perangkat oleh packages/core (ADR-0003) dan disimpan apa adanya.
--    Database hanya menjaga konsistensi (komponen = total), bukan menghitung ulang.
--  * Order lunas/batal tidak bisa diubah. Pembatalan setelah lunas = baris order_voids (aturan 5).
--  * Semua aturan ditegakkan di server karena data dari tablet offline masuk belakangan.
--  * PowerSync mengunggah operasi sesuai urutan di perangkat: order dibuat 'open', lalu baris,
--    pembayaran, baru UPDATE ke 'paid'. Karena itu INSERT order selalu berstatus 'open'.

-- ---------------------------------------------------------------------------
-- Perangkat: kode pendek untuk nomor struk (mis. D1 → D1-20261130-0001)
-- ---------------------------------------------------------------------------
alter table public.devices
  add column code text check (code ~ '^[A-Z0-9]{1,4}$'),
  add constraint devices_tenant_id_id_key unique (tenant_id, id),
  add constraint devices_outlet_code_key unique (outlet_id, code);

-- ---------------------------------------------------------------------------
-- Fungsi bantu: apakah user tertentu punya peran di cabang (dipakai validasi persetujuan PIN)
-- ---------------------------------------------------------------------------
create or replace function app.user_has_outlet_role(p_user uuid, p_tenant uuid, p_outlet uuid,
                                                     p_roles public.member_role[]) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.memberships m
    where m.user_id = p_user and m.tenant_id = p_tenant and m.is_active
      and (m.outlet_id is null or m.outlet_id = p_outlet)
      and m.role = any (p_roles)
  );
$$;

-- ---------------------------------------------------------------------------
-- Meja
-- ---------------------------------------------------------------------------
create table public.table_areas (
  id          uuid primary key default gen_random_uuid(),
  tenant_id   uuid not null,
  outlet_id   uuid not null,
  name        text not null check (length(trim(name)) > 0),
  sort_order  int not null default 0,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  deleted_at  timestamptz,
  unique (tenant_id, id),
  foreign key (tenant_id, outlet_id) references public.outlets(tenant_id, id)
);

create table public.dining_tables (
  id          uuid primary key default gen_random_uuid(),
  tenant_id   uuid not null,
  outlet_id   uuid not null,
  area_id     uuid,
  name        text not null check (length(trim(name)) > 0),
  seats       int not null default 4 check (seats > 0),
  sort_order  int not null default 0,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  deleted_at  timestamptz,
  unique (tenant_id, id),
  foreign key (tenant_id, outlet_id) references public.outlets(tenant_id, id),
  foreign key (tenant_id, area_id) references public.table_areas(tenant_id, id)
);

-- ---------------------------------------------------------------------------
-- Shift & kas
-- ---------------------------------------------------------------------------
create table public.shifts (
  id               uuid primary key default gen_random_uuid(),
  tenant_id        uuid not null,
  outlet_id        uuid not null,
  device_id        uuid not null,
  cashier_id       uuid not null references auth.users(id),
  status           text not null default 'open' check (status in ('open', 'closed')),
  opening_cash     bigint not null check (opening_cash >= 0),
  opened_at        timestamptz not null default now(),
  expected_cash    bigint,
  counted_cash     bigint check (counted_cash >= 0),
  cash_difference  bigint,
  close_note       text,
  closed_at        timestamptz,
  created_by       uuid not null default auth.uid() references auth.users(id),
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  unique (tenant_id, id),
  foreign key (tenant_id, outlet_id) references public.outlets(tenant_id, id),
  foreign key (tenant_id, device_id) references public.devices(tenant_id, id),
  constraint shift_close_fields check (
    (status = 'open' and closed_at is null and counted_cash is null and expected_cash is null and cash_difference is null)
    or (status = 'closed' and closed_at is not null and counted_cash is not null and expected_cash is not null
        and cash_difference = counted_cash - expected_cash))
);
create unique index shifts_one_open_per_device on public.shifts(device_id) where status = 'open';

create table public.cash_movements (
  id          uuid primary key default gen_random_uuid(),
  tenant_id   uuid not null,
  outlet_id   uuid not null,
  shift_id    uuid not null,
  kind        text not null check (kind in ('in', 'out', 'deposit')),
  amount      bigint not null check (amount > 0),
  note        text not null default '',
  created_by  uuid not null default auth.uid() references auth.users(id),
  created_at  timestamptz not null default now(),
  foreign key (tenant_id, outlet_id) references public.outlets(tenant_id, id),
  foreign key (tenant_id, shift_id) references public.shifts(tenant_id, id)
);

-- ---------------------------------------------------------------------------
-- Order
-- ---------------------------------------------------------------------------
create table public.orders (
  id                     uuid primary key default gen_random_uuid(),
  tenant_id              uuid not null,
  outlet_id              uuid not null,
  shift_id               uuid not null,
  device_id              uuid not null,
  receipt_no             text not null,
  order_type             text not null check (order_type in ('dine_in', 'takeaway')),
  dining_table_id        uuid,
  status                 text not null default 'open' check (status in ('open', 'paid', 'cancelled')),
  note                   text,
  -- Salinan pengaturan hitung Cabang saat order dibuat (pengaturan bisa berubah belakangan).
  tax_bps                int not null check (tax_bps between 0 and 10000),
  prices_include_tax     boolean not null,
  service_charge_bps     int not null check (service_charge_bps between 0 and 10000),
  tax_on_service         boolean not null,
  rounding_unit          int not null check (rounding_unit >= 0),
  order_discount_type    text check (order_discount_type in ('percent', 'amount')),
  order_discount_value   bigint check (order_discount_value >= 0),
  -- Hasil OrderCalculator (packages/core).
  subtotal               bigint not null default 0 check (subtotal >= 0),
  order_discount         bigint not null default 0 check (order_discount >= 0),
  discounted_subtotal    bigint not null default 0,
  service_charge         bigint not null default 0 check (service_charge >= 0),
  tax_base               bigint not null default 0 check (tax_base >= 0),
  tax                    bigint not null default 0 check (tax >= 0),
  total_before_rounding  bigint not null default 0,
  rounding               bigint not null default 0,
  grand_total            bigint not null default 0 check (grand_total >= 0),
  created_by             uuid not null default auth.uid() references auth.users(id),
  created_at             timestamptz not null default now(),
  updated_at             timestamptz not null default now(),
  paid_at                timestamptz,
  cancelled_at           timestamptz,
  cancel_reason          text,
  unique (tenant_id, id),
  unique (outlet_id, receipt_no),
  foreign key (tenant_id, outlet_id) references public.outlets(tenant_id, id),
  foreign key (tenant_id, shift_id) references public.shifts(tenant_id, id),
  foreign key (tenant_id, device_id) references public.devices(tenant_id, id),
  foreign key (tenant_id, dining_table_id) references public.dining_tables(tenant_id, id),
  constraint order_totals_consistent check (
    discounted_subtotal = subtotal - order_discount
    and total_before_rounding = discounted_subtotal + service_charge + (case when prices_include_tax then 0 else tax end)
    and grand_total = total_before_rounding + rounding),
  constraint order_status_fields check (
    (status = 'open' and paid_at is null and cancelled_at is null)
    or (status = 'paid' and paid_at is not null and cancelled_at is null)
    or (status = 'cancelled' and cancelled_at is not null and length(trim(coalesce(cancel_reason, ''))) > 0))
);
create index orders_shift_idx on public.orders(shift_id);

create table public.order_lines (
  id                    uuid primary key default gen_random_uuid(),
  tenant_id             uuid not null,
  outlet_id             uuid not null,
  order_id              uuid not null,
  product_id            uuid not null,
  variant_id            uuid,
  name                  text not null,           -- salinan nama saat dijual
  unit_price            bigint not null check (unit_price >= 0),
  qty                   int not null check (qty > 0),
  line_discount_type    text check (line_discount_type in ('percent', 'amount')),
  line_discount_value   bigint check (line_discount_value >= 0),
  gross                 bigint not null check (gross >= 0),
  line_discount         bigint not null default 0 check (line_discount >= 0),
  order_discount_share  bigint not null default 0 check (order_discount_share >= 0),
  note                  text,
  sent_to_kitchen_at    timestamptz,
  voided_at             timestamptz,
  void_reason           text,
  void_approved_by      uuid references auth.users(id),
  created_at            timestamptz not null default now(),
  updated_at            timestamptz not null default now(),
  unique (tenant_id, id),
  foreign key (tenant_id, outlet_id) references public.outlets(tenant_id, id),
  foreign key (tenant_id, order_id) references public.orders(tenant_id, id),
  foreign key (tenant_id, product_id) references public.products(tenant_id, id),
  foreign key (tenant_id, variant_id) references public.product_variants(tenant_id, id),
  check (gross - line_discount - order_discount_share >= 0)
);
create index order_lines_order_idx on public.order_lines(order_id);

create table public.order_line_modifiers (
  id             uuid primary key default gen_random_uuid(),
  tenant_id      uuid not null,
  outlet_id      uuid not null,
  order_line_id  uuid not null,
  modifier_id    uuid,
  name           text not null,
  price          bigint not null check (price >= 0),
  created_at     timestamptz not null default now(),
  foreign key (tenant_id, outlet_id) references public.outlets(tenant_id, id),
  foreign key (tenant_id, order_line_id) references public.order_lines(tenant_id, id) on delete cascade
);

-- ---------------------------------------------------------------------------
-- Pembayaran & void
-- ---------------------------------------------------------------------------
create table public.payments (
  id            uuid primary key default gen_random_uuid(),
  tenant_id     uuid not null,
  outlet_id     uuid not null,
  order_id      uuid not null,
  shift_id      uuid not null,
  method        text not null check (method in ('cash', 'qris_dynamic', 'qris_static')),
  status        text not null check (status in ('pending', 'succeeded', 'needs_verification', 'failed')),
  amount        bigint not null check (amount > 0),
  tendered      bigint,
  change_due    bigint,
  provider      text,
  provider_ref  text,
  verified_by   uuid references auth.users(id),
  verified_at   timestamptz,
  created_by    uuid not null default auth.uid() references auth.users(id),
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  foreign key (tenant_id, outlet_id) references public.outlets(tenant_id, id),
  foreign key (tenant_id, order_id) references public.orders(tenant_id, id),
  foreign key (tenant_id, shift_id) references public.shifts(tenant_id, id),
  constraint payment_method_status check (
    (method = 'cash' and status = 'succeeded' and tendered >= amount and change_due = tendered - amount)
    or (method = 'qris_static' and status in ('needs_verification', 'succeeded') and tendered is null)
    or (method = 'qris_dynamic' and status in ('pending', 'succeeded', 'failed') and tendered is null))
);
create index payments_order_idx on public.payments(order_id);

create table public.order_voids (
  id           uuid primary key default gen_random_uuid(),
  tenant_id    uuid not null,
  outlet_id    uuid not null,
  order_id     uuid not null unique,
  reason       text not null check (length(trim(reason)) > 0),
  approved_by  uuid not null references auth.users(id),
  created_by   uuid not null default auth.uid() references auth.users(id),
  created_at   timestamptz not null default now(),
  foreign key (tenant_id, outlet_id) references public.outlets(tenant_id, id),
  foreign key (tenant_id, order_id) references public.orders(tenant_id, id)
);

-- updated_at otomatis
do $$
declare t text;
begin
  foreach t in array array['table_areas','dining_tables','shifts','orders','order_lines','payments']
  loop
    execute format('create trigger touch_updated_at before update on public.%I
                    for each row execute function app.touch_updated_at()', t);
  end loop;
end $$;

-- ---------------------------------------------------------------------------
-- Aturan (trigger). Pesan error stabil supaya aplikasi bisa memetakannya ke Bahasa Indonesia.
-- ---------------------------------------------------------------------------
create or replace function app.guard_shift() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    if new.status <> 'open' then
      raise exception 'shift_must_start_open' using errcode = 'P0001';
    end if;
    if not exists (select 1 from public.devices d
                   where d.id = new.device_id and d.outlet_id = new.outlet_id and d.is_active) then
      raise exception 'device_not_in_outlet' using errcode = 'P0001';
    end if;
    if not app.user_has_outlet_role(new.cashier_id, new.tenant_id, new.outlet_id,
                                    array['owner','manager','cashier']::public.member_role[]) then
      raise exception 'cashier_not_in_outlet' using errcode = 'P0001';
    end if;
    return new;
  end if;

  -- UPDATE
  if old.status = 'closed' then
    raise exception 'shift_immutable' using errcode = 'P0001';
  end if;
  if (new.tenant_id, new.outlet_id, new.device_id, new.cashier_id, new.opening_cash)
     is distinct from (old.tenant_id, old.outlet_id, old.device_id, old.cashier_id, old.opening_cash) then
    raise exception 'shift_identity_immutable' using errcode = 'P0001';
  end if;
  if new.status = 'closed' and exists (select 1 from public.orders o
                                       where o.shift_id = new.id and o.status = 'open') then
    raise exception 'shift_has_open_orders' using errcode = 'P0001';
  end if;
  return new;
end $$;

create trigger guard_shift before insert or update on public.shifts
  for each row execute function app.guard_shift();

create or replace function app.guard_cash_movement() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.shifts s
                 where s.id = new.shift_id and s.outlet_id = new.outlet_id and s.status = 'open') then
    raise exception 'shift_not_open' using errcode = 'P0001';
  end if;
  return new;
end $$;

create trigger guard_cash_movement before insert on public.cash_movements
  for each row execute function app.guard_cash_movement();

create or replace function app.guard_order() returns trigger
language plpgsql security definer set search_path = '' as $$
declare paid bigint;
begin
  if tg_op = 'INSERT' then
    if new.status <> 'open' then
      raise exception 'order_must_start_open' using errcode = 'P0001';
    end if;
    if not exists (select 1 from public.shifts s
                   where s.id = new.shift_id and s.outlet_id = new.outlet_id
                     and s.device_id = new.device_id and s.status = 'open') then
      raise exception 'shift_not_open' using errcode = 'P0001';
    end if;
    return new;
  end if;

  -- UPDATE
  if old.status <> 'open' then
    raise exception 'order_immutable' using errcode = 'P0001';
  end if;
  if (new.tenant_id, new.outlet_id, new.shift_id, new.device_id, new.receipt_no)
     is distinct from (old.tenant_id, old.outlet_id, old.shift_id, old.device_id, old.receipt_no) then
    raise exception 'order_identity_immutable' using errcode = 'P0001';
  end if;
  if new.status = 'paid' then
    select coalesce(sum(p.amount), 0) into paid from public.payments p
     where p.order_id = new.id and p.status in ('succeeded', 'needs_verification');
    if paid <> new.grand_total then
      raise exception 'payments_do_not_match_total' using errcode = 'P0001';
    end if;
  end if;
  return new;
end $$;

create trigger guard_order before insert or update on public.orders
  for each row execute function app.guard_order();

create or replace function app.order_is_open(p_order uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.orders o where o.id = p_order and o.status = 'open');
$$;

create or replace function app.guard_order_line() returns trigger
language plpgsql security definer set search_path = '' as $$
declare r public.order_lines := coalesce(new, old);
begin
  if not app.order_is_open(r.order_id) then
    raise exception 'order_not_open' using errcode = 'P0001';
  end if;
  if tg_op = 'DELETE' then
    if old.sent_to_kitchen_at is not null then
      raise exception 'line_sent_to_kitchen' using errcode = 'P0001';
    end if;
    return old;
  end if;
  if tg_op = 'UPDATE' and new.order_id <> old.order_id then
    raise exception 'order_identity_immutable' using errcode = 'P0001';
  end if;
  -- Void baris yang sudah sampai dapur wajib disetujui manager (PIN di perangkat).
  if new.voided_at is not null and new.sent_to_kitchen_at is not null
     and (tg_op = 'INSERT' or old.voided_at is null) then
    if new.void_approved_by is null
       or not app.user_has_outlet_role(new.void_approved_by, new.tenant_id, new.outlet_id,
                                       array['owner','manager']::public.member_role[]) then
      raise exception 'void_requires_manager' using errcode = 'P0001';
    end if;
  end if;
  return new;
end $$;

create trigger guard_order_line before insert or update or delete on public.order_lines
  for each row execute function app.guard_order_line();

create or replace function app.guard_order_line_modifier() returns trigger
language plpgsql security definer set search_path = '' as $$
declare r public.order_line_modifiers := coalesce(new, old);
begin
  -- Hapus berantai dari baris induk sudah diperiksa trigger baris; di sini hanya ubahan langsung.
  if pg_trigger_depth() > 1 then
    return r;
  end if;
  if not exists (select 1 from public.order_lines l
                 where l.id = r.order_line_id and app.order_is_open(l.order_id)) then
    raise exception 'order_not_open' using errcode = 'P0001';
  end if;
  return r;
end $$;

create trigger guard_order_line_modifier before insert or update or delete on public.order_line_modifiers
  for each row execute function app.guard_order_line_modifier();

create or replace function app.guard_payment() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if not app.order_is_open(new.order_id) then
    raise exception 'order_not_open' using errcode = 'P0001';
  end if;
  return new;
end $$;

create trigger guard_payment before insert on public.payments
  for each row execute function app.guard_payment();

create or replace function app.guard_order_void() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.orders o
                 where o.id = new.order_id and o.outlet_id = new.outlet_id and o.status = 'paid') then
    raise exception 'only_paid_orders_can_be_voided' using errcode = 'P0001';
  end if;
  if not app.user_has_outlet_role(new.approved_by, new.tenant_id, new.outlet_id,
                                  array['owner','manager']::public.member_role[]) then
    raise exception 'void_requires_manager' using errcode = 'P0001';
  end if;
  return new;
end $$;

create trigger guard_order_void before insert on public.order_voids
  for each row execute function app.guard_order_void();

-- Manager memverifikasi QRIS statis (dicocokkan dengan mutasi rekening).
create or replace function public.verify_static_qris(p_payment uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare p public.payments;
begin
  select * into p from public.payments where id = p_payment for update;
  if not found or p.method <> 'qris_static' or p.status <> 'needs_verification' then
    raise exception 'payment_not_verifiable' using errcode = 'P0001';
  end if;
  if not app.has_outlet_role(p.tenant_id, p.outlet_id, array['owner','manager']::public.member_role[]) then
    raise exception 'requires_manager' using errcode = 'P0001';
  end if;
  update public.payments
     set status = 'succeeded', verified_by = auth.uid(), verified_at = now()
   where id = p_payment;
end $$;

-- ---------------------------------------------------------------------------
-- RLS
-- ---------------------------------------------------------------------------
alter table public.table_areas          enable row level security;
alter table public.dining_tables        enable row level security;
alter table public.shifts               enable row level security;
alter table public.cash_movements       enable row level security;
alter table public.orders               enable row level security;
alter table public.order_lines          enable row level security;
alter table public.order_line_modifiers enable row level security;
alter table public.payments             enable row level security;
alter table public.order_voids          enable row level security;

-- Semua anggota cabang (termasuk dapur) boleh membaca.
do $$
declare t text;
begin
  foreach t in array array['table_areas','dining_tables','shifts','cash_movements','orders',
                           'order_lines','order_line_modifiers','payments','order_voids']
  loop
    execute format('create policy %1$s_select on public.%1$I for select to authenticated
                    using (app.has_outlet_access(tenant_id, outlet_id))', t);
  end loop;
end $$;

-- Transaksi ditulis oleh owner/manager/kasir cabang itu (bukan dapur).
do $$
declare t text;
begin
  foreach t in array array['shifts','cash_movements','orders','order_lines','order_line_modifiers','order_voids']
  loop
    execute format('create policy %1$s_insert on public.%1$I for insert to authenticated
                    with check (app.has_outlet_role(tenant_id, outlet_id,
                                array[''owner'',''manager'',''cashier'']::public.member_role[]))', t);
  end loop;
  foreach t in array array['shifts','orders','order_lines','order_line_modifiers']
  loop
    execute format('create policy %1$s_update on public.%1$I for update to authenticated
                    using (app.has_outlet_role(tenant_id, outlet_id,
                           array[''owner'',''manager'',''cashier'']::public.member_role[]))
                    with check (app.has_outlet_role(tenant_id, outlet_id,
                           array[''owner'',''manager'',''cashier'']::public.member_role[]))', t);
  end loop;
  foreach t in array array['order_lines','order_line_modifiers']
  loop
    execute format('create policy %1$s_delete on public.%1$I for delete to authenticated
                    using (app.has_outlet_role(tenant_id, outlet_id,
                           array[''owner'',''manager'',''cashier'']::public.member_role[]))', t);
  end loop;
end $$;

-- Pembayaran dari perangkat: tunai lunas, QRIS statis menunggu verifikasi, QRIS dinamis menunggu webhook.
-- Kasir tidak pernah bisa menandai QRIS lunas sendiri.
create policy payments_insert on public.payments for insert to authenticated
  with check (
    app.has_outlet_role(tenant_id, outlet_id, array['owner','manager','cashier']::public.member_role[])
    and ((method = 'cash' and status = 'succeeded')
         or (method = 'qris_static' and status = 'needs_verification')
         or (method = 'qris_dynamic' and status = 'pending'))
    and verified_by is null);

-- Denah meja diatur owner/manager.
do $$
declare t text;
begin
  foreach t in array array['table_areas','dining_tables']
  loop
    execute format('create policy %1$s_write on public.%1$I for all to authenticated
                    using (app.has_outlet_role(tenant_id, outlet_id, array[''owner'',''manager'']::public.member_role[]))
                    with check (app.has_outlet_role(tenant_id, outlet_id, array[''owner'',''manager'']::public.member_role[]))', t);
  end loop;
end $$;

-- ---------------------------------------------------------------------------
-- Grant: tidak ada DELETE untuk order, shift, pembayaran, kas, void. Pembayaran tidak bisa di-UPDATE klien.
-- ---------------------------------------------------------------------------
grant select, insert, update, delete on public.table_areas, public.dining_tables to authenticated;
grant select, insert, update on public.shifts, public.orders to authenticated;
grant select, insert, update, delete on public.order_lines, public.order_line_modifiers to authenticated;
grant select, insert on public.payments, public.cash_movements, public.order_voids to authenticated;
grant execute on function app.user_has_outlet_role(uuid, uuid, uuid, public.member_role[]) to authenticated;
grant execute on function app.order_is_open(uuid) to authenticated;
revoke execute on function public.verify_static_qris(uuid) from public, anon;
grant execute on function public.verify_static_qris(uuid) to authenticated;
