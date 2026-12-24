-- Tes akun perangkat (ADR-0006): perangkat hanya melihat/menulis data Cabangnya sendiri.
-- Semua aksi dijalankan sebagai role authenticated supaya RLS dan grant ikut diuji.
\set ON_ERROR_STOP on
\set QUIET on

-- ---------------------------------------------------------------------------
-- Seed (superuser)
-- ---------------------------------------------------------------------------
insert into public.tenants (id, name) values
  ('eeeeeeee-0000-0000-0000-000000000001', 'Kopi Perangkat'),
  ('ffffffff-0000-0000-0000-000000000001', 'Tenant Lain Perangkat');
insert into public.subscriptions (tenant_id, status, max_outlets, max_users, max_devices) values
  ('eeeeeeee-0000-0000-0000-000000000001', 'active', 2, 6, 4),
  ('ffffffff-0000-0000-0000-000000000001', 'active', 1, 1, 2);
insert into public.outlets (id, tenant_id, name, tax_bps, service_charge_bps, rounding_unit) values
  ('eeeeeeee-0000-0000-0001-000000000001', 'eeeeeeee-0000-0000-0000-000000000001', 'Dago', 1000, 0, 0),
  ('eeeeeeee-0000-0000-0001-000000000002', 'eeeeeeee-0000-0000-0000-000000000001', 'Buahbatu', 1000, 0, 0),
  ('ffffffff-0000-0000-0001-000000000001', 'ffffffff-0000-0000-0000-000000000001', 'Lain', 1000, 0, 0);
insert into auth.users (id, email) values
  ('55555555-0000-0000-0000-000000000001', 'owner.dev@example.com'),
  ('55555555-0000-0000-0000-000000000002', 'manager.dago.dev@example.com'),
  ('55555555-0000-0000-0000-000000000003', 'kasir.dago.dev@example.com'),
  ('55555555-0000-0000-0000-000000000004', 'kasir.buahbatu.dev@example.com'),
  ('55555555-0000-0000-0000-000000000005', 'orang.luar@example.com'),
  ('66666666-0000-0000-0000-000000000001', 'device-dago@devices.invalid'),
  ('66666666-0000-0000-0000-000000000002', 'device-buahbatu@devices.invalid'),
  ('66666666-0000-0000-0000-000000000003', 'device-dicabut@devices.invalid'),
  ('66666666-0000-0000-0000-000000000004', 'device-lain@devices.invalid');
insert into public.profiles (user_id, full_name) values
  ('55555555-0000-0000-0000-000000000003', 'Kasir Dago'),
  ('55555555-0000-0000-0000-000000000004', 'Kasir Buahbatu'),
  ('55555555-0000-0000-0000-000000000005', 'Orang Luar');
insert into public.memberships (tenant_id, user_id, outlet_id, role, pin_hash) values
  ('eeeeeeee-0000-0000-0000-000000000001', '55555555-0000-0000-0000-000000000001', null, 'owner', null),
  ('eeeeeeee-0000-0000-0000-000000000001', '55555555-0000-0000-0000-000000000002', 'eeeeeeee-0000-0000-0001-000000000001', 'manager', 'hash-manager-dago'),
  ('eeeeeeee-0000-0000-0000-000000000001', '55555555-0000-0000-0000-000000000003', 'eeeeeeee-0000-0000-0001-000000000001', 'cashier', 'hash-kasir-dago'),
  ('eeeeeeee-0000-0000-0000-000000000001', '55555555-0000-0000-0000-000000000004', 'eeeeeeee-0000-0000-0001-000000000002', 'cashier', 'hash-kasir-buahbatu'),
  ('ffffffff-0000-0000-0000-000000000001', '55555555-0000-0000-0000-000000000005', 'ffffffff-0000-0000-0001-000000000001', 'cashier', 'hash-luar');
insert into public.devices (id, tenant_id, outlet_id, name, code, auth_user_id, is_active) values
  ('eeeeeeee-0000-0000-0005-000000000001', 'eeeeeeee-0000-0000-0000-000000000001', 'eeeeeeee-0000-0000-0001-000000000001', 'Tablet Dago', 'D1', '66666666-0000-0000-0000-000000000001', true),
  ('eeeeeeee-0000-0000-0005-000000000002', 'eeeeeeee-0000-0000-0000-000000000001', 'eeeeeeee-0000-0000-0001-000000000002', 'Tablet Buahbatu', 'B1', '66666666-0000-0000-0000-000000000002', true),
  ('eeeeeeee-0000-0000-0005-000000000003', 'eeeeeeee-0000-0000-0000-000000000001', 'eeeeeeee-0000-0000-0001-000000000001', 'Tablet Dicabut', 'D2', '66666666-0000-0000-0000-000000000003', false),
  ('ffffffff-0000-0000-0005-000000000001', 'ffffffff-0000-0000-0000-000000000001', 'ffffffff-0000-0000-0001-000000000001', 'Tablet Lain', 'L1', '66666666-0000-0000-0000-000000000004', true);
insert into public.products (id, tenant_id, name, base_price) values
  ('eeeeeeee-0000-0000-0003-000000000001', 'eeeeeeee-0000-0000-0000-000000000001', 'Nasi Goreng', 25000),
  ('ffffffff-0000-0000-0003-000000000001', 'ffffffff-0000-0000-0000-000000000001', 'Produk Tenant Lain', 1000);
insert into public.outlet_prices (tenant_id, outlet_id, product_id, price) values
  ('eeeeeeee-0000-0000-0000-000000000001', 'eeeeeeee-0000-0000-0001-000000000001', 'eeeeeeee-0000-0000-0003-000000000001', 27000),
  ('eeeeeeee-0000-0000-0000-000000000001', 'eeeeeeee-0000-0000-0001-000000000002', 'eeeeeeee-0000-0000-0003-000000000001', 30000);

create or replace function pg_temp.expect_fail(label text, stmt text, expected text) returns void
language plpgsql as $$
begin
  begin
    execute stmt;
  exception when others then
    if sqlerrm = expected or sqlstate = expected then
      raise notice 'ok  - %', label;
      return;
    end if;
    raise exception 'GAGAL: % — error lain: % (%)', label, sqlerrm, sqlstate;
  end;
  raise exception 'GAGAL: % — tidak ada error', label;
end $$;
create or replace function pg_temp.ok(msg text) returns void language plpgsql as $$
begin raise notice 'ok  - %', msg; end $$;
create or replace function pg_temp.expect_count(label text, stmt text, expected int) returns void
language plpgsql as $$
declare n int;
begin
  execute 'select count(*) from (' || stmt || ') q' into n;
  if n <> expected then raise exception 'GAGAL: % — diharapkan %, dapat %', label, expected, n; end if;
  raise notice 'ok  - %', label;
end $$;

-- ===========================================================================
-- Perangkat Dago (aktif)
-- ===========================================================================
select set_config('request.jwt.claim.sub', '66666666-0000-0000-0000-000000000001', false);
set role authenticated;

select pg_temp.expect_count('perangkat membaca menu tenant sendiri',
  $q$select 1 from public.products$q$, 1);
select pg_temp.expect_count('perangkat hanya menerima harga Cabangnya (bukan Cabang lain)',
  $q$select 1 from public.outlet_prices$q$, 1);
select pg_temp.expect_count('harga yang diterima adalah harga Dago',
  $q$select 1 from public.outlet_prices where price = 27000$q$, 1);
select pg_temp.expect_count('perangkat hanya melihat Cabangnya',
  $q$select 1 from public.outlets$q$, 1);
select pg_temp.expect_count('perangkat hanya melihat barisnya sendiri di devices',
  $q$select 1 from public.devices$q$, 1);
select pg_temp.expect_count('perangkat menerima staf Cabang (manager + kasir Dago), tanpa owner dan Cabang lain',
  $q$select 1 from public.memberships$q$, 2);
select pg_temp.expect_count('perangkat menerima pin_hash kasir Dago',
  $q$select 1 from public.memberships where pin_hash = 'hash-kasir-dago'$q$, 1);
select pg_temp.expect_count('perangkat tidak menerima pin_hash Cabang lain',
  $q$select 1 from public.memberships where pin_hash in ('hash-kasir-buahbatu', 'hash-luar')$q$, 0);
select pg_temp.expect_count('perangkat menerima nama staf Cabangnya saja',
  $q$select 1 from public.profiles$q$, 1);
select pg_temp.expect_count('perangkat tidak melihat tenant lain',
  $q$select 1 from public.tenants$q$, 0);

-- Tulis: shift Cabang sendiri boleh --------------------------------------------
insert into public.shifts (id, tenant_id, outlet_id, device_id, cashier_id, opening_cash) values
  ('eeeeeeee-0000-0000-0006-000000000001', 'eeeeeeee-0000-0000-0000-000000000001',
   'eeeeeeee-0000-0000-0001-000000000001', 'eeeeeeee-0000-0000-0005-000000000001',
   '55555555-0000-0000-0000-000000000003', 100000);
select pg_temp.ok('perangkat membuka shift di Cabangnya (cashier_id = kasir PIN)');

select pg_temp.expect_count('created_by shift = akun perangkat',
  $q$select 1 from public.shifts where created_by = '66666666-0000-0000-0000-000000000001'$q$, 1);

-- Alur kirim order lunas dari tablet, persis kolom & urutan yang dikirim aplikasi
-- (apps/pos: order_rows.dart, crud_uploader.dart). ON CONFLICT DO NOTHING = upsert ignoreDuplicates.
insert into public.orders (id, tenant_id, outlet_id, shift_id, device_id, receipt_no, order_type, status,
    tax_bps, prices_include_tax, service_charge_bps, tax_on_service, rounding_unit, subtotal, order_discount,
    discounted_subtotal, service_charge, tax_base, tax, total_before_rounding, rounding, grand_total) values
  ('eeeeeeee-0000-0000-0007-000000000001', 'eeeeeeee-0000-0000-0000-000000000001', 'eeeeeeee-0000-0000-0001-000000000001',
   'eeeeeeee-0000-0000-0006-000000000001', 'eeeeeeee-0000-0000-0005-000000000001', 'EEEEEE-20261222-0001', 'takeaway', 'open',
   1000, false, 0, true, 0, 27000, 0, 27000, 0, 27000, 2700, 29700, 0, 29700)
  on conflict (id) do nothing;
insert into public.order_lines (id, tenant_id, outlet_id, order_id, product_id, name, unit_price, qty, gross,
    line_discount, order_discount_share) values
  ('eeeeeeee-0000-0000-0008-000000000001', 'eeeeeeee-0000-0000-0000-000000000001', 'eeeeeeee-0000-0000-0001-000000000001',
   'eeeeeeee-0000-0000-0007-000000000001', 'eeeeeeee-0000-0000-0003-000000000001', 'Nasi Goreng', 27000, 1, 27000, 0, 0)
  on conflict (id) do nothing;
insert into public.payments (id, tenant_id, outlet_id, order_id, shift_id, method, status, amount, tendered, change_due) values
  ('eeeeeeee-0000-0000-0009-000000000001', 'eeeeeeee-0000-0000-0000-000000000001', 'eeeeeeee-0000-0000-0001-000000000001',
   'eeeeeeee-0000-0000-0007-000000000001', 'eeeeeeee-0000-0000-0006-000000000001', 'cash', 'succeeded', 29700, 50000, 20300)
  on conflict (id) do nothing;
update public.orders set status = 'paid', paid_at = now() where id = 'eeeeeeee-0000-0000-0007-000000000001';
select pg_temp.expect_count('perangkat mengirim order tunai sampai lunas',
  $q$select 1 from public.orders where status = 'paid' and created_by = '66666666-0000-0000-0000-000000000001'$q$, 1);
select pg_temp.expect_fail('pembayaran susulan ke order lunas ditolak (tidak bisa dobel)',
  $q$insert into public.payments (tenant_id, outlet_id, order_id, shift_id, method, status, amount, tendered, change_due) values
     ('eeeeeeee-0000-0000-0000-000000000001','eeeeeeee-0000-0000-0001-000000000001','eeeeeeee-0000-0000-0007-000000000001',
      'eeeeeeee-0000-0000-0006-000000000001','cash','succeeded',29700,29700,0)$q$, 'order_not_open');

-- QRIS statis (menunggu dicek) dan order tunai yang di-void ------------------------
insert into public.orders (id, tenant_id, outlet_id, shift_id, device_id, receipt_no, order_type, status,
    tax_bps, prices_include_tax, service_charge_bps, tax_on_service, rounding_unit, subtotal, order_discount,
    discounted_subtotal, service_charge, tax_base, tax, total_before_rounding, rounding, grand_total) values
  ('eeeeeeee-0000-0000-0007-000000000002', 'eeeeeeee-0000-0000-0000-000000000001', 'eeeeeeee-0000-0000-0001-000000000001',
   'eeeeeeee-0000-0000-0006-000000000001', 'eeeeeeee-0000-0000-0005-000000000001', 'EEEEEE-20261222-0002', 'takeaway', 'open',
   1000, false, 0, true, 0, 27000, 0, 27000, 0, 27000, 2700, 29700, 0, 29700);
insert into public.payments (id, tenant_id, outlet_id, order_id, shift_id, method, status, amount, tendered, change_due) values
  ('eeeeeeee-0000-0000-0009-000000000002', 'eeeeeeee-0000-0000-0000-000000000001', 'eeeeeeee-0000-0000-0001-000000000001',
   'eeeeeeee-0000-0000-0007-000000000002', 'eeeeeeee-0000-0000-0006-000000000001', 'qris_static', 'needs_verification', 29700, null, null);
update public.orders set status = 'paid', paid_at = now() where id = 'eeeeeeee-0000-0000-0007-000000000002';
insert into public.orders (id, tenant_id, outlet_id, shift_id, device_id, receipt_no, order_type, status,
    tax_bps, prices_include_tax, service_charge_bps, tax_on_service, rounding_unit, subtotal, order_discount,
    discounted_subtotal, service_charge, tax_base, tax, total_before_rounding, rounding, grand_total) values
  ('eeeeeeee-0000-0000-0007-000000000003', 'eeeeeeee-0000-0000-0000-000000000001', 'eeeeeeee-0000-0000-0001-000000000001',
   'eeeeeeee-0000-0000-0006-000000000001', 'eeeeeeee-0000-0000-0005-000000000001', 'EEEEEE-20261222-0003', 'takeaway', 'open',
   1000, false, 0, true, 0, 27000, 0, 27000, 0, 27000, 2700, 29700, 0, 29700);
insert into public.payments (id, tenant_id, outlet_id, order_id, shift_id, method, status, amount, tendered, change_due) values
  ('eeeeeeee-0000-0000-0009-000000000003', 'eeeeeeee-0000-0000-0000-000000000001', 'eeeeeeee-0000-0000-0001-000000000001',
   'eeeeeeee-0000-0000-0007-000000000003', 'eeeeeeee-0000-0000-0006-000000000001', 'cash', 'succeeded', 29700, 29700, 0);
update public.orders set status = 'paid', paid_at = now() where id = 'eeeeeeee-0000-0000-0007-000000000003';
select pg_temp.expect_fail('void dengan persetujuan kasir ditolak',
  $q$insert into public.order_voids (id, tenant_id, outlet_id, order_id, reason, approved_by) values
     ('eeeeeeee-0000-0000-000a-000000000003', 'eeeeeeee-0000-0000-0000-000000000001', 'eeeeeeee-0000-0000-0001-000000000001',
      'eeeeeeee-0000-0000-0007-000000000003', 'salah input', '55555555-0000-0000-0000-000000000003')$q$, 'void_requires_manager');
insert into public.order_voids (id, tenant_id, outlet_id, order_id, reason, approved_by) values
     ('eeeeeeee-0000-0000-000a-000000000003', 'eeeeeeee-0000-0000-0000-000000000001', 'eeeeeeee-0000-0000-0001-000000000001',
      'eeeeeeee-0000-0000-0007-000000000003', 'salah input', '55555555-0000-0000-0000-000000000002')
  on conflict (id) do nothing;
insert into public.order_voids (id, tenant_id, outlet_id, order_id, reason, approved_by) values
     ('eeeeeeee-0000-0000-000a-000000000003', 'eeeeeeee-0000-0000-0000-000000000001', 'eeeeeeee-0000-0000-0001-000000000001',
      'eeeeeeee-0000-0000-0007-000000000003', 'salah input', '55555555-0000-0000-0000-000000000002')
  on conflict (id) do nothing;
select pg_temp.expect_count('void disetujui manager tersimpan sekali walau dikirim dua kali',
  $q$select 1 from public.order_voids$q$, 1);

update public.shifts set status = 'closed', expected_cash = 129700, counted_cash = 129000, cash_difference = -700,
    close_note = 'receh kurang', closed_at = now() where id = 'eeeeeeee-0000-0000-0006-000000000001';
select pg_temp.expect_count('perangkat menutup shift dengan selisih kas',
  $q$select 1 from public.shifts where status = 'closed' and cash_difference = -700$q$, 1);

select pg_temp.expect_fail('perangkat tidak bisa menulis shift di Cabang lain',
  $q$insert into public.shifts (tenant_id, outlet_id, device_id, cashier_id, opening_cash) values
     ('eeeeeeee-0000-0000-0000-000000000001','eeeeeeee-0000-0000-0001-000000000002',
      'eeeeeeee-0000-0000-0005-000000000002','55555555-0000-0000-0000-000000000004', 0)$q$, '42501');

-- Menu dan harga tidak boleh diubah perangkat ----------------------------------
select pg_temp.expect_fail('perangkat tidak bisa menambah produk',
  $q$insert into public.products (tenant_id, name, base_price) values ('eeeeeeee-0000-0000-0000-000000000001', 'Curang', 1)$q$, '42501');
update public.outlet_prices set price = 1;
select pg_temp.expect_count('perangkat tidak bisa mengubah harga Cabang (update tidak mengenai baris)',
  $q$select 1 from public.outlet_prices where price = 1$q$, 0);
delete from public.products;
select pg_temp.expect_count('perangkat tidak bisa menghapus produk',
  $q$select 1 from public.products$q$, 1);

-- Kolom penghubung akun tidak bisa ditulis klien -------------------------------
select pg_temp.expect_fail('perangkat tidak bisa mengubah auth_user_id',
  $q$update public.devices set auth_user_id = '55555555-0000-0000-0000-000000000005'$q$, '42501');
update public.devices set is_active = true where id = 'eeeeeeee-0000-0000-0005-000000000003';
select pg_temp.expect_count('perangkat tidak bisa mengaktifkan kembali perangkat yang dicabut',
  $q$select 1 from public.devices where is_active$q$, 1);

reset role;

-- ===========================================================================
-- Perangkat yang dicabut (is_active = false) tidak dapat apa-apa
-- ===========================================================================
select set_config('request.jwt.claim.sub', '66666666-0000-0000-0000-000000000003', false);
set role authenticated;
select pg_temp.expect_count('perangkat dicabut tidak menerima menu',
  $q$select 1 from public.products$q$, 0);
select pg_temp.expect_count('perangkat dicabut tidak menerima harga',
  $q$select 1 from public.outlet_prices$q$, 0);
select pg_temp.expect_count('perangkat dicabut tidak menerima pin_hash',
  $q$select 1 from public.memberships$q$, 0);
select pg_temp.expect_fail('perangkat dicabut tidak bisa menulis shift',
  $q$insert into public.shifts (tenant_id, outlet_id, device_id, cashier_id, opening_cash) values
     ('eeeeeeee-0000-0000-0000-000000000001','eeeeeeee-0000-0000-0001-000000000001',
      'eeeeeeee-0000-0000-0005-000000000003','55555555-0000-0000-0000-000000000003', 0)$q$, 'device_not_in_outlet');
reset role;

-- ===========================================================================
-- Perangkat tenant lain tidak menembus batas tenant
-- ===========================================================================
select set_config('request.jwt.claim.sub', '66666666-0000-0000-0000-000000000004', false);
set role authenticated;
select pg_temp.expect_count('perangkat tenant lain hanya melihat produknya sendiri',
  $q$select 1 from public.products where name = 'Produk Tenant Lain'$q$, 1);
select pg_temp.expect_count('perangkat tenant lain tidak melihat produk Kopi Perangkat',
  $q$select 1 from public.products where name = 'Nasi Goreng'$q$, 0);
select pg_temp.expect_count('ringkasan shift tidak bocor ke tenant lain',
  $q$select 1 from public.shift_overview('eeeeeeee-0000-0000-0001-000000000001')$q$, 0);
select pg_temp.expect_count('laporan harian tidak bocor ke tenant lain',
  $q$select 1 where (public.daily_sales('eeeeeeee-0000-0000-0001-000000000001', (now() at time zone 'Asia/Jakarta')::date)
      ->> 'order_count')::int > 0$q$, 0);
select pg_temp.expect_count('perangkat tenant lain tidak melihat shift Dago',
  $q$select 1 from public.shifts$q$, 0);
reset role;

-- ===========================================================================
-- Owner/manager tidak bisa memberi akun perangkat ke user sembarang
-- ===========================================================================
select set_config('request.jwt.claim.sub', '55555555-0000-0000-0000-000000000002', false);
set role authenticated;
select pg_temp.expect_fail('manager tidak bisa mengisi auth_user_id saat mendaftarkan perangkat',
  $q$insert into public.devices (tenant_id, outlet_id, name, auth_user_id) values
     ('eeeeeeee-0000-0000-0000-000000000001','eeeeeeee-0000-0000-0001-000000000001','Curang','55555555-0000-0000-0000-000000000005')$q$, '42501');
select pg_temp.expect_fail('manager tidak bisa mengubah auth_user_id perangkat',
  $q$update public.devices set auth_user_id = '55555555-0000-0000-0000-000000000005' where id = 'eeeeeeee-0000-0000-0005-000000000001'$q$, '42501');
select pg_temp.expect_count('ringkasan shift: tunai tanpa void, QRIS menunggu dicek, jumlah order dan void',
  $q$select 1 from public.shift_overview('eeeeeeee-0000-0000-0001-000000000001')
      where status = 'closed' and cashier_name = 'Kasir Dago' and cash_sales = 29700 and qris_sales = 29700
        and qris_pending_count = 1 and order_count = 2 and void_count = 1 and expected_cash = 129700$q$, 1);
select public.verify_static_qris('eeeeeeee-0000-0000-0009-000000000002');
select pg_temp.expect_count('manager menandai dana QRIS sudah masuk',
  $q$select 1 from public.shift_overview('eeeeeeee-0000-0000-0001-000000000001') where qris_pending_count = 0 and qris_sales = 29700$q$, 1);
select pg_temp.expect_count('laporan harian: tanpa order void, tunai dan QRIS terpisah, produk dijumlahkan',
  $q$select 1 from public.daily_sales('eeeeeeee-0000-0000-0001-000000000001', (now() at time zone 'Asia/Jakarta')::date) r
      where r @> '{"order_count": 2, "subtotal": 54000, "tax": 5400, "grand_total": 59400, "cash": 29700, "qris": 29700,
                   "qris_pending": 0, "void_count": 1, "void_total": 29700}'
        and r -> 'products' = '[{"name": "Nasi Goreng", "qty": 1, "amount": 27000}]'$q$, 1);
select pg_temp.expect_count('laporan harian: hari lain kosong',
  $q$select 1 from public.daily_sales('eeeeeeee-0000-0000-0001-000000000001', (now() at time zone 'Asia/Jakarta')::date - 1) r
      where r @> '{"order_count": 0, "grand_total": 0, "void_count": 0, "products": []}'$q$, 1);
update public.devices set is_active = false where id = 'eeeeeeee-0000-0000-0005-000000000001';
select pg_temp.ok('manager tetap bisa mencabut perangkat (is_active = false)');
reset role;

-- Setelah dicabut manager, perangkat Dago langsung kehilangan akses.
select set_config('request.jwt.claim.sub', '66666666-0000-0000-0000-000000000001', false);
set role authenticated;
select pg_temp.expect_count('perangkat yang baru dicabut langsung tidak menerima data',
  $q$select 1 from public.products$q$, 0);
reset role;

do $$ begin raise notice 'SEMUA TES AKUN PERANGKAT LULUS'; end $$;
