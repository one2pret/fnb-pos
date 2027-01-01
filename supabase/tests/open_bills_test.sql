-- Tes bill terbuka di server (migrasi 20261231000001_open_bills.sql).
-- Bill disimpan per Cabang: semua tablet aktif Cabang itu bisa membaca dan melanjutkannya, Cabang/tenant lain tidak.
-- Bill yang sudah dibayar/dibatalkan tidak bisa diubah, dan tidak ada yang bisa menghapus bill.
-- Kolom dan urutan tulis mengikuti aplikasi (apps/pos: powersync_sales.dart, crud_uploader.dart).
\set ON_ERROR_STOP on
\set QUIET on

-- ---------------------------------------------------------------------------
-- Seed (superuser)
-- ---------------------------------------------------------------------------
insert into public.tenants (id, name) values
  ('abababab-0000-0000-0000-000000000001', 'Warung Bill'),
  ('cdcdcdcd-0000-0000-0000-000000000001', 'Tenant Lain Bill');
insert into public.subscriptions (tenant_id, status, max_outlets, max_users, max_devices) values
  ('abababab-0000-0000-0000-000000000001', 'active', 2, 6, 5),
  ('cdcdcdcd-0000-0000-0000-000000000001', 'active', 1, 2, 2);
insert into public.outlets (id, tenant_id, name, tax_bps, service_charge_bps, rounding_unit) values
  ('abababab-0000-0000-0001-000000000001', 'abababab-0000-0000-0000-000000000001', 'Pusat', 1000, 0, 0),
  ('abababab-0000-0000-0001-000000000002', 'abababab-0000-0000-0000-000000000001', 'Cabang Dua', 1000, 0, 0),
  ('cdcdcdcd-0000-0000-0001-000000000001', 'cdcdcdcd-0000-0000-0000-000000000001', 'Lain', 1000, 0, 0);
insert into auth.users (id, email) values
  ('abababab-0000-0000-0002-000000000001', 'kasir.pusat.bill@example.com'),
  ('abababab-0000-0000-0002-000000000002', 'owner.bill@example.com'),
  ('abababab-0000-0000-0002-000000000003', 'kasir.dua.bill@example.com'),
  ('abababab-0000-0000-0002-000000000004', 'dapur.pusat.bill@example.com'),
  ('abababab-0000-0000-0003-000000000001', 'tablet1-pusat@devices.invalid'),
  ('abababab-0000-0000-0003-000000000002', 'tablet2-pusat@devices.invalid'),
  ('abababab-0000-0000-0003-000000000003', 'tablet-dua@devices.invalid'),
  ('cdcdcdcd-0000-0000-0003-000000000001', 'tablet-lain@devices.invalid');
insert into public.memberships (tenant_id, user_id, outlet_id, role) values
  ('abababab-0000-0000-0000-000000000001', 'abababab-0000-0000-0002-000000000001', 'abababab-0000-0000-0001-000000000001', 'cashier'),
  ('abababab-0000-0000-0000-000000000001', 'abababab-0000-0000-0002-000000000002', null, 'owner'),
  ('abababab-0000-0000-0000-000000000001', 'abababab-0000-0000-0002-000000000003', 'abababab-0000-0000-0001-000000000002', 'cashier'),
  ('abababab-0000-0000-0000-000000000001', 'abababab-0000-0000-0002-000000000004', 'abababab-0000-0000-0001-000000000001', 'kitchen');
insert into public.devices (id, tenant_id, outlet_id, name, code, auth_user_id, is_active) values
  ('abababab-0000-0000-0005-000000000001', 'abababab-0000-0000-0000-000000000001', 'abababab-0000-0000-0001-000000000001', 'Tablet 1 Pusat', 'P1', 'abababab-0000-0000-0003-000000000001', true),
  ('abababab-0000-0000-0005-000000000002', 'abababab-0000-0000-0000-000000000001', 'abababab-0000-0000-0001-000000000001', 'Tablet 2 Pusat', 'P2', 'abababab-0000-0000-0003-000000000002', true),
  ('abababab-0000-0000-0005-000000000003', 'abababab-0000-0000-0000-000000000001', 'abababab-0000-0000-0001-000000000002', 'Tablet Cabang Dua', 'C1', 'abababab-0000-0000-0003-000000000003', true),
  ('cdcdcdcd-0000-0000-0005-000000000001', 'cdcdcdcd-0000-0000-0000-000000000001', 'cdcdcdcd-0000-0000-0001-000000000001', 'Tablet Lain', 'L1', 'cdcdcdcd-0000-0000-0003-000000000001', true);
insert into public.dining_tables (id, tenant_id, outlet_id, name) values
  ('abababab-0000-0000-0004-000000000001', 'abababab-0000-0000-0000-000000000001', 'abababab-0000-0000-0001-000000000001', 'Meja 1'),
  ('abababab-0000-0000-0004-000000000002', 'abababab-0000-0000-0000-000000000001', 'abababab-0000-0000-0001-000000000001', 'Meja 2'),
  ('abababab-0000-0000-0004-000000000009', 'abababab-0000-0000-0000-000000000001', 'abababab-0000-0000-0001-000000000002', 'Meja Cabang Dua');
-- Shift terbuka Tablet Cabang Dua, untuk menguji bahwa tablet Pusat tidak bisa menulis bill ke Cabang itu.
insert into public.shifts (id, tenant_id, outlet_id, device_id, cashier_id, opening_cash, created_by) values
  ('abababab-0000-0000-0006-000000000009', 'abababab-0000-0000-0000-000000000001', 'abababab-0000-0000-0001-000000000002',
   'abababab-0000-0000-0005-000000000003', 'abababab-0000-0000-0002-000000000003', 0, 'abababab-0000-0000-0003-000000000003');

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
-- Tablet 1 Pusat: buka shift, simpan bill, ubah bill
-- ===========================================================================
select set_config('request.jwt.claim.sub', 'abababab-0000-0000-0003-000000000001', false);
set role authenticated;

insert into public.shifts (id, tenant_id, outlet_id, device_id, cashier_id, opening_cash) values
  ('abababab-0000-0000-0006-000000000001', 'abababab-0000-0000-0000-000000000001', 'abababab-0000-0000-0001-000000000001',
   'abababab-0000-0000-0005-000000000001', 'abababab-0000-0000-0002-000000000001', 0);

-- Kiriman pertama dan kiriman ulang (upsert ignoreDuplicates) dari antrean PowerSync.
insert into public.open_bills (id, tenant_id, outlet_id, device_id, shift_id, dining_table_id, label, order_type, status,
    content, grand_total, created_at, updated_at) values
  ('abababab-0000-0000-0007-000000000001', 'abababab-0000-0000-0000-000000000001', 'abababab-0000-0000-0001-000000000001',
   'abababab-0000-0000-0005-000000000001', 'abababab-0000-0000-0006-000000000001', 'abababab-0000-0000-0004-000000000001',
   'Meja 1', 'dine_in', 'open', '{"v": 1, "lines": [{"product_id": "x", "qty": 1}]}', 27500, now(), now())
  on conflict (id) do nothing;
insert into public.open_bills (id, tenant_id, outlet_id, device_id, shift_id, dining_table_id, label, order_type, status,
    content, grand_total, created_at, updated_at) values
  ('abababab-0000-0000-0007-000000000001', 'abababab-0000-0000-0000-000000000001', 'abababab-0000-0000-0001-000000000001',
   'abababab-0000-0000-0005-000000000001', 'abababab-0000-0000-0006-000000000001', 'abababab-0000-0000-0004-000000000001',
   'Meja 1', 'dine_in', 'open', '{"v": 1, "lines": [{"product_id": "x", "qty": 1}]}', 27500, now(), now())
  on conflict (id) do nothing;
select pg_temp.expect_count('tablet menyimpan bill ke server sekali walau dikirim dua kali',
  $q$select 1 from public.open_bills where created_by = 'abababab-0000-0000-0003-000000000001'$q$, 1);

update public.open_bills set content = '{"v": 1, "lines": [{"product_id": "x", "qty": 2}]}', grand_total = 55000
 where id = 'abababab-0000-0000-0007-000000000001';
select pg_temp.expect_count('tablet menambah pesanan ke bill',
  $q$select 1 from public.open_bills where grand_total = 55000 and content -> 'lines' -> 0 ->> 'qty' = '2'$q$, 1);

-- Bill bernama tanpa meja, untuk dibatalkan nanti.
insert into public.open_bills (id, tenant_id, outlet_id, device_id, shift_id, label, order_type, content, grand_total) values
  ('abababab-0000-0000-0007-000000000002', 'abababab-0000-0000-0000-000000000001', 'abababab-0000-0000-0001-000000000001',
   'abababab-0000-0000-0005-000000000001', 'abababab-0000-0000-0006-000000000001', 'Pak Budi', 'takeaway', '{"v": 1, "lines": []}', 8800);
select pg_temp.ok('bill bernama tanpa meja');

select pg_temp.expect_fail('bill tidak bisa dibuat langsung lunas',
  $q$insert into public.open_bills (id, tenant_id, outlet_id, device_id, shift_id, label, order_type, status, content, closed_at) values
     ('abababab-0000-0000-0007-000000000003', 'abababab-0000-0000-0000-000000000001', 'abababab-0000-0000-0001-000000000001',
      'abababab-0000-0000-0005-000000000001', 'abababab-0000-0000-0006-000000000001', 'Curang', 'dine_in', 'cancelled', '{}', now())$q$,
  'open_bill_must_start_open');
select pg_temp.expect_fail('meja Cabang lain ditolak',
  $q$insert into public.open_bills (id, tenant_id, outlet_id, device_id, shift_id, dining_table_id, label, order_type, content) values
     ('abababab-0000-0000-0007-000000000004', 'abababab-0000-0000-0000-000000000001', 'abababab-0000-0000-0001-000000000001',
      'abababab-0000-0000-0005-000000000001', 'abababab-0000-0000-0006-000000000001', 'abababab-0000-0000-0004-000000000009',
      'Meja Cabang Dua', 'dine_in', '{}')$q$, 'table_not_in_outlet');
select pg_temp.expect_fail('bill memakai shift perangkat lain ditolak',
  $q$insert into public.open_bills (id, tenant_id, outlet_id, device_id, shift_id, label, order_type, content) values
     ('abababab-0000-0000-0007-000000000005', 'abababab-0000-0000-0000-000000000001', 'abababab-0000-0000-0001-000000000001',
      'abababab-0000-0000-0005-000000000002', 'abababab-0000-0000-0006-000000000001', 'Salah', 'dine_in', '{}')$q$,
  'shift_not_in_outlet');
select pg_temp.expect_fail('bill di Cabang lain ditolak RLS',
  $q$insert into public.open_bills (id, tenant_id, outlet_id, device_id, shift_id, label, order_type, content) values
     ('abababab-0000-0000-0007-000000000006', 'abababab-0000-0000-0000-000000000001', 'abababab-0000-0000-0001-000000000002',
      'abababab-0000-0000-0005-000000000003', 'abababab-0000-0000-0006-000000000009', 'Salah', 'dine_in', '{}')$q$, '42501');

select pg_temp.expect_fail('lunas tanpa Order lunas ditolak',
  $q$update public.open_bills set status = 'paid', closed_at = now(), paid_order_id = 'abababab-0000-0000-0008-000000000099'
     where id = 'abababab-0000-0000-0007-000000000001'$q$, 'open_bill_paid_order_missing');

select pg_temp.expect_fail('tablet tidak bisa menghapus bill (tidak ada grant DELETE)',
  $q$delete from public.open_bills$q$, '42501');
reset role;

-- ===========================================================================
-- Tablet 2 di Cabang yang sama melihat bill dan membayarnya (mis. Tablet 1 rusak)
-- ===========================================================================
select set_config('request.jwt.claim.sub', 'abababab-0000-0000-0003-000000000002', false);
set role authenticated;
select pg_temp.expect_count('tablet lain di Cabang yang sama melihat bill terbuka',
  $q$select 1 from public.open_bills where status = 'open'$q$, 2);

insert into public.shifts (id, tenant_id, outlet_id, device_id, cashier_id, opening_cash) values
  ('abababab-0000-0000-0006-000000000002', 'abababab-0000-0000-0000-000000000001', 'abababab-0000-0000-0001-000000000001',
   'abababab-0000-0000-0005-000000000002', 'abababab-0000-0000-0002-000000000001', 0);
select pg_temp.expect_fail('tablet lain tidak bisa memindahkan bill ke shiftnya',
  $q$update public.open_bills set shift_id = 'abababab-0000-0000-0006-000000000002'
     where id = 'abababab-0000-0000-0007-000000000001'$q$, 'open_bill_identity_immutable');

-- Urutan kirim aplikasi saat bayar: Order (open) -> baris -> pembayaran -> Order lunas -> bill lunas.
insert into public.orders (id, tenant_id, outlet_id, shift_id, device_id, receipt_no, order_type, dining_table_id, status,
    tax_bps, prices_include_tax, service_charge_bps, tax_on_service, rounding_unit, subtotal, order_discount,
    discounted_subtotal, service_charge, tax_base, tax, total_before_rounding, rounding, grand_total) values
  ('abababab-0000-0000-0008-000000000001', 'abababab-0000-0000-0000-000000000001', 'abababab-0000-0000-0001-000000000001',
   'abababab-0000-0000-0006-000000000002', 'abababab-0000-0000-0005-000000000002', 'ABABAB-20261231-0001', 'dine_in',
   'abababab-0000-0000-0004-000000000001', 'open', 1000, false, 0, true, 0, 50000, 0, 50000, 0, 50000, 5000, 55000, 0, 55000);
insert into public.payments (id, tenant_id, outlet_id, order_id, shift_id, method, status, amount, tendered, change_due) values
  ('abababab-0000-0000-0009-000000000001', 'abababab-0000-0000-0000-000000000001', 'abababab-0000-0000-0001-000000000001',
   'abababab-0000-0000-0008-000000000001', 'abababab-0000-0000-0006-000000000002', 'cash', 'succeeded', 55000, 60000, 5000);
update public.orders set status = 'paid', paid_at = now() where id = 'abababab-0000-0000-0008-000000000001';
update public.open_bills set status = 'paid', closed_at = now(), paid_order_id = 'abababab-0000-0000-0008-000000000001'
 where id = 'abababab-0000-0000-0007-000000000001';
select pg_temp.expect_count('tablet lain membayar bill: bill lunas dan menunjuk Order-nya',
  $q$select 1 from public.open_bills where status = 'paid' and paid_order_id = 'abababab-0000-0000-0008-000000000001'$q$, 1);

select pg_temp.expect_fail('bill lunas tidak bisa dibuka lagi',
  $q$update public.open_bills set status = 'open', closed_at = null, paid_order_id = null
     where id = 'abababab-0000-0000-0007-000000000001'$q$, 'open_bill_closed');
select pg_temp.expect_fail('bill lunas tidak bisa diubah isinya',
  $q$update public.open_bills set grand_total = 1 where id = 'abababab-0000-0000-0007-000000000001'$q$, 'open_bill_closed');

update public.open_bills set status = 'cancelled', closed_at = now() where id = 'abababab-0000-0000-0007-000000000002';
select pg_temp.expect_fail('bill batal tidak bisa ditagih belakangan',
  $q$update public.open_bills set status = 'paid', paid_order_id = 'abababab-0000-0000-0008-000000000001'
     where id = 'abababab-0000-0000-0007-000000000002'$q$, 'open_bill_closed');
reset role;

-- ===========================================================================
-- Isolasi: Cabang lain dan tenant lain tidak melihat apa-apa
-- ===========================================================================
select set_config('request.jwt.claim.sub', 'abababab-0000-0000-0003-000000000003', false);
set role authenticated;
select pg_temp.expect_count('tablet Cabang lain (tenant sama) tidak melihat bill Pusat',
  $q$select 1 from public.open_bills$q$, 0);
update public.open_bills set label = 'Bobol';
select pg_temp.expect_count('tablet Cabang lain tidak bisa mengubah bill Pusat', $q$select 1 where false$q$, 0);
reset role;

select set_config('request.jwt.claim.sub', 'cdcdcdcd-0000-0000-0003-000000000001', false);
set role authenticated;
select pg_temp.expect_count('tablet tenant lain tidak melihat bill',
  $q$select 1 from public.open_bills$q$, 0);
reset role;
select pg_temp.expect_count('bill tidak berubah oleh Cabang/tenant lain',
  $q$select 1 from public.open_bills where label = 'Bobol'$q$, 0);

select set_config('request.jwt.claim.sub', 'abababab-0000-0000-0002-000000000003', false);
set role authenticated;
select pg_temp.expect_count('kasir Cabang lain tidak melihat bill Pusat',
  $q$select 1 from public.open_bills$q$, 0);
reset role;

-- ===========================================================================
-- Owner melihat semua bill tenantnya, termasuk yang dibatalkan (jejak audit)
-- ===========================================================================
select set_config('request.jwt.claim.sub', 'abababab-0000-0000-0002-000000000002', false);
set role authenticated;
select pg_temp.expect_count('owner melihat bill lunas dan bill batal',
  $q$select 1 from public.open_bills where status in ('paid', 'cancelled')$q$, 2);
reset role;

select set_config('request.jwt.claim.sub', 'abababab-0000-0000-0002-000000000004', false);
set role authenticated;
select pg_temp.expect_count('staf dapur Cabang boleh membaca bill',
  $q$select 1 from public.open_bills$q$, 2);
select pg_temp.expect_fail('staf dapur tidak bisa membuat bill',
  $q$insert into public.open_bills (id, tenant_id, outlet_id, device_id, shift_id, label, order_type, content) values
     ('abababab-0000-0000-0007-000000000008', 'abababab-0000-0000-0000-000000000001', 'abababab-0000-0000-0001-000000000001',
      'abababab-0000-0000-0005-000000000001', 'abababab-0000-0000-0006-000000000001', 'Dapur', 'dine_in', '{}')$q$, '42501');
reset role;

do $$ begin raise notice 'SEMUA TES BILL TERBUKA LULUS'; end $$;
