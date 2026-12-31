-- Bill terbuka disimpan di server (lanjutan PR #62 "meja dan simpan bill").
--
-- Sebelumnya bill yang belum dibayar hanya ada di SQLite tablet yang membuatnya, jadi hilang bila data
-- aplikasi terhapus atau tablet rusak. Syarat pilot: 0 transaksi hilang. Di sini bill menjadi baris server
-- per Cabang yang disinkron PowerSync ke SEMUA tablet Cabang itu (stream outlet_data):
--   - tablet yang datanya terhapus lalu didaftarkan ulang melihat bill-nya lagi;
--   - tablet lain di Cabang yang sama ikut melihat dan bisa melanjutkan atau membayar bill.
--
-- Bill BUKAN transaksi uang. Uang tetap hanya tercatat di orders/payments, dibuat saat bill dibayar
-- (dengan Shift dan Perangkat yang membayar). Bill = draf pesanan: isi keranjang (content, JSON) yang
-- boleh diubah selama status 'open'. Setelah 'paid' atau 'cancelled' baris tidak bisa diubah lagi
-- dan tidak pernah dihapus (jejak audit bill yang dibatalkan).

create table public.open_bills (
  id               uuid primary key,                -- dibuat di perangkat (offline-first)
  tenant_id        uuid not null,
  outlet_id        uuid not null,
  -- Perangkat dan Shift tempat bill dibuka. Tutup Shift di perangkat itu ditolak selama bill masih terbuka.
  device_id        uuid not null,
  shift_id         uuid not null,
  dining_table_id  uuid,                            -- null = bill bernama tanpa meja
  -- Nama meja atau nama bebas. Tanpa batas panjang di server: baris dari tablet tidak boleh tertahan karena nama.
  label            text not null,
  order_type       text not null check (order_type in ('dine_in', 'takeaway')),
  status           text not null default 'open' check (status in ('open', 'paid', 'cancelled')),
  -- Isi keranjang: baris (salinan harga saat dipesan), varian, modifier, diskon yang disetujui.
  content          jsonb not null,
  -- Salinan Grand Total untuk daftar bill. Angka uang yang sah dihitung ulang saat bayar (OrderCalculator).
  grand_total      bigint not null default 0 check (grand_total >= 0),
  paid_order_id    uuid,
  closed_at        timestamptz,
  created_by       uuid not null default auth.uid() references auth.users(id),
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  unique (tenant_id, id),
  foreign key (tenant_id, outlet_id) references public.outlets(tenant_id, id),
  foreign key (tenant_id, device_id) references public.devices(tenant_id, id),
  foreign key (tenant_id, shift_id) references public.shifts(tenant_id, id),
  foreign key (tenant_id, dining_table_id) references public.dining_tables(tenant_id, id),
  foreign key (tenant_id, paid_order_id) references public.orders(tenant_id, id),
  constraint open_bill_status_fields check (
    (status = 'open' and closed_at is null and paid_order_id is null)
    or (status = 'paid' and closed_at is not null and paid_order_id is not null)
    or (status = 'cancelled' and closed_at is not null and paid_order_id is null))
);

create index open_bills_outlet_open on public.open_bills(outlet_id) where status = 'open';

create trigger touch_updated_at before update on public.open_bills
  for each row execute function app.touch_updated_at();

-- Aturan bill. Pesan error stabil (sama seperti guard lain).
create or replace function app.guard_open_bill() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    if new.status <> 'open' then
      raise exception 'open_bill_must_start_open' using errcode = 'P0001';
    end if;
    if not exists (select 1 from public.shifts s
                   where s.id = new.shift_id and s.outlet_id = new.outlet_id and s.device_id = new.device_id) then
      raise exception 'shift_not_in_outlet' using errcode = 'P0001';
    end if;
  else
    -- Bill yang sudah dibayar/dibatalkan tidak bisa dibuka atau diubah lagi.
    if old.status <> 'open' then
      raise exception 'open_bill_closed' using errcode = 'P0001';
    end if;
    if (new.tenant_id, new.outlet_id, new.device_id, new.shift_id, new.created_by, new.created_at)
       is distinct from (old.tenant_id, old.outlet_id, old.device_id, old.shift_id, old.created_by, old.created_at) then
      raise exception 'open_bill_identity_immutable' using errcode = 'P0001';
    end if;
    if new.status = 'paid' and not exists (select 1 from public.orders o
                                           where o.id = new.paid_order_id and o.outlet_id = new.outlet_id
                                             and o.status = 'paid') then
      raise exception 'open_bill_paid_order_missing' using errcode = 'P0001';
    end if;
  end if;
  if new.dining_table_id is not null and not exists (
       select 1 from public.dining_tables t where t.id = new.dining_table_id and t.outlet_id = new.outlet_id) then
    raise exception 'table_not_in_outlet' using errcode = 'P0001';
  end if;
  return new;
end $$;

create trigger guard_open_bill before insert or update on public.open_bills
  for each row execute function app.guard_open_bill();

-- ---------------------------------------------------------------------------
-- RLS: semua anggota Cabang boleh membaca (owner/manager bisa melihat bill terbuka dan yang dibatalkan).
-- Tulis: kasir/manager/owner Cabang itu, dan akun perangkat Cabang itu. Tidak ada DELETE.
-- ---------------------------------------------------------------------------
alter table public.open_bills enable row level security;

create policy open_bills_select on public.open_bills for select to authenticated
  using (app.has_outlet_access(tenant_id, outlet_id));
create policy open_bills_insert on public.open_bills for insert to authenticated
  with check (app.has_outlet_role(tenant_id, outlet_id, array['owner','manager','cashier']::public.member_role[]));
create policy open_bills_update on public.open_bills for update to authenticated
  using (app.has_outlet_role(tenant_id, outlet_id, array['owner','manager','cashier']::public.member_role[]))
  with check (app.has_outlet_role(tenant_id, outlet_id, array['owner','manager','cashier']::public.member_role[]));

create policy open_bills_device_select on public.open_bills for select to authenticated
  using (app.device_in_outlet(tenant_id, outlet_id));
create policy open_bills_device_insert on public.open_bills for insert to authenticated
  with check (app.device_in_outlet(tenant_id, outlet_id));
create policy open_bills_device_update on public.open_bills for update to authenticated
  using (app.device_in_outlet(tenant_id, outlet_id))
  with check (app.device_in_outlet(tenant_id, outlet_id));

grant select, insert, update on public.open_bills to authenticated;
