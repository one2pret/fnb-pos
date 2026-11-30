-- Tes skema transaksi (#12): Shift, kas, Order, Baris Order, Pembayaran, Void.
-- Semua aksi dijalankan sebagai user nyata (role authenticated), bukan superuser,
-- supaya RLS, grant, dan trigger ikut diuji.
\set ON_ERROR_STOP on
\set QUIET on

-- ---------------------------------------------------------------------------
-- Seed (superuser)
-- ---------------------------------------------------------------------------
insert into public.tenants (id, name) values
  ('cccccccc-0000-0000-0000-000000000001', 'Kopi Senja Trx'),
  ('dddddddd-0000-0000-0000-000000000001', 'Tenant Lain Trx');
insert into public.subscriptions (tenant_id, status, max_outlets, max_users, max_devices) values
  ('cccccccc-0000-0000-0000-000000000001', 'active', 2, 6, 3),
  ('dddddddd-0000-0000-0000-000000000001', 'active', 1, 1, 1);
insert into public.outlets (id, tenant_id, name, tax_bps, service_charge_bps, rounding_unit) values
  ('cccccccc-0000-0000-0001-000000000001', 'cccccccc-0000-0000-0000-000000000001', 'Dago', 1000, 500, 100),
  ('cccccccc-0000-0000-0001-000000000002', 'cccccccc-0000-0000-0000-000000000001', 'Buahbatu', 1000, 0, 0),
  ('dddddddd-0000-0000-0001-000000000001', 'dddddddd-0000-0000-0000-000000000001', 'Lain', 1000, 0, 0);
insert into auth.users (id, email) values
  ('44444444-0000-0000-0000-000000000001', 'owner.trx@example.com'),
  ('44444444-0000-0000-0000-000000000002', 'manager.dago@example.com'),
  ('44444444-0000-0000-0000-000000000003', 'kasir.dago@example.com'),
  ('44444444-0000-0000-0000-000000000004', 'dapur.dago@example.com'),
  ('44444444-0000-0000-0000-000000000005', 'kasir.buahbatu@example.com');
insert into public.memberships (tenant_id, user_id, outlet_id, role) values
  ('cccccccc-0000-0000-0000-000000000001', '44444444-0000-0000-0000-000000000001', null, 'owner'),
  ('cccccccc-0000-0000-0000-000000000001', '44444444-0000-0000-0000-000000000002', 'cccccccc-0000-0000-0001-000000000001', 'manager'),
  ('cccccccc-0000-0000-0000-000000000001', '44444444-0000-0000-0000-000000000003', 'cccccccc-0000-0000-0001-000000000001', 'cashier'),
  ('cccccccc-0000-0000-0000-000000000001', '44444444-0000-0000-0000-000000000004', 'cccccccc-0000-0000-0001-000000000001', 'kitchen'),
  ('cccccccc-0000-0000-0000-000000000001', '44444444-0000-0000-0000-000000000005', 'cccccccc-0000-0000-0001-000000000002', 'cashier');
insert into public.devices (id, tenant_id, outlet_id, name, code) values
  ('cccccccc-0000-0000-0005-000000000001', 'cccccccc-0000-0000-0000-000000000001', 'cccccccc-0000-0000-0001-000000000001', 'Tablet Kasir 1', 'D1'),
  ('cccccccc-0000-0000-0005-000000000002', 'cccccccc-0000-0000-0000-000000000001', 'cccccccc-0000-0000-0001-000000000001', 'Tablet Kasir 2', 'D2'),
  ('cccccccc-0000-0000-0005-000000000003', 'cccccccc-0000-0000-0000-000000000001', 'cccccccc-0000-0000-0001-000000000002', 'Tablet Buahbatu', 'B1');
insert into public.products (id, tenant_id, name, base_price) values
  ('cccccccc-0000-0000-0003-000000000001', 'cccccccc-0000-0000-0000-000000000001', 'Nasi Goreng', 25000),
  ('cccccccc-0000-0000-0003-000000000002', 'cccccccc-0000-0000-0000-000000000001', 'Es Teh Manis', 8000),
  ('dddddddd-0000-0000-0003-000000000001', 'dddddddd-0000-0000-0000-000000000001', 'Produk Tenant Lain', 1000);
insert into public.modifier_groups (id, tenant_id, name) values
  ('cccccccc-0000-0000-0008-000000000001', 'cccccccc-0000-0000-0000-000000000001', 'Tambahan');
insert into public.modifiers (id, tenant_id, modifier_group_id, name, price) values
  ('cccccccc-0000-0000-0009-000000000001', 'cccccccc-0000-0000-0000-000000000001', 'cccccccc-0000-0000-0008-000000000001', 'Extra Telur', 4000);

-- Helper: jalankan statement, lulus hanya bila gagal dengan pesan atau SQLSTATE yang diharapkan.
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

-- ===========================================================================
-- Kasir Dago
-- ===========================================================================
select set_config('request.jwt.claim.sub', '44444444-0000-0000-0000-000000000003', false);
set role authenticated;

-- Shift --------------------------------------------------------------------
insert into public.shifts (id, tenant_id, outlet_id, device_id, cashier_id, opening_cash) values
  ('cccccccc-0000-0000-0006-000000000001', 'cccccccc-0000-0000-0000-000000000001',
   'cccccccc-0000-0000-0001-000000000001', 'cccccccc-0000-0000-0005-000000000001',
   '44444444-0000-0000-0000-000000000003', 200000);
select pg_temp.ok('kasir membuka shift dengan modal awal');

select pg_temp.expect_fail('satu perangkat hanya boleh punya satu shift terbuka',
  $q$insert into public.shifts (tenant_id, outlet_id, device_id, cashier_id, opening_cash) values
     ('cccccccc-0000-0000-0000-000000000001','cccccccc-0000-0000-0001-000000000001',
      'cccccccc-0000-0000-0005-000000000001','44444444-0000-0000-0000-000000000003', 0)$q$, '23505');

select pg_temp.expect_fail('perangkat cabang lain tidak bisa membuka shift di cabang ini',
  $q$insert into public.shifts (tenant_id, outlet_id, device_id, cashier_id, opening_cash) values
     ('cccccccc-0000-0000-0000-000000000001','cccccccc-0000-0000-0001-000000000001',
      'cccccccc-0000-0000-0005-000000000003','44444444-0000-0000-0000-000000000003', 0)$q$, 'device_not_in_outlet');

select pg_temp.expect_fail('kasir shift harus anggota cabang itu',
  $q$insert into public.shifts (tenant_id, outlet_id, device_id, cashier_id, opening_cash) values
     ('cccccccc-0000-0000-0000-000000000001','cccccccc-0000-0000-0001-000000000001',
      'cccccccc-0000-0000-0005-000000000002','44444444-0000-0000-0000-000000000005', 0)$q$, 'cashier_not_in_outlet');

-- Order 1: Nasi Goreng ×2 + Es Teh ×1, service 5%, PB1 10%, pembulatan 100 (test vector) ---
insert into public.orders (id, tenant_id, outlet_id, shift_id, device_id, receipt_no, order_type,
  tax_bps, prices_include_tax, service_charge_bps, tax_on_service, rounding_unit,
  subtotal, order_discount, discounted_subtotal, service_charge, tax_base, tax, total_before_rounding, rounding, grand_total)
values ('cccccccc-0000-0000-0007-000000000001', 'cccccccc-0000-0000-0000-000000000001',
  'cccccccc-0000-0000-0001-000000000001', 'cccccccc-0000-0000-0006-000000000001',
  'cccccccc-0000-0000-0005-000000000001', 'D1-20261130-0001', 'dine_in',
  1000, false, 500, true, 100,
  58000, 0, 58000, 2900, 60900, 6090, 66990, 10, 67000);
insert into public.order_lines (id, tenant_id, outlet_id, order_id, product_id, name, unit_price, qty, gross) values
  ('cccccccc-0000-0000-000a-000000000001', 'cccccccc-0000-0000-0000-000000000001', 'cccccccc-0000-0000-0001-000000000001',
   'cccccccc-0000-0000-0007-000000000001', 'cccccccc-0000-0000-0003-000000000001', 'Nasi Goreng', 25000, 2, 50000),
  ('cccccccc-0000-0000-000a-000000000002', 'cccccccc-0000-0000-0000-000000000001', 'cccccccc-0000-0000-0001-000000000001',
   'cccccccc-0000-0000-0007-000000000001', 'cccccccc-0000-0000-0003-000000000002', 'Es Teh Manis', 8000, 1, 8000);
select pg_temp.ok('kasir membuat order dan baris order');

select pg_temp.expect_fail('komponen total yang tidak konsisten ditolak',
  $q$insert into public.orders (tenant_id, outlet_id, shift_id, device_id, receipt_no, order_type,
     tax_bps, prices_include_tax, service_charge_bps, tax_on_service, rounding_unit,
     subtotal, order_discount, discounted_subtotal, service_charge, tax_base, tax, total_before_rounding, rounding, grand_total)
     values ('cccccccc-0000-0000-0000-000000000001','cccccccc-0000-0000-0001-000000000001',
     'cccccccc-0000-0000-0006-000000000001','cccccccc-0000-0000-0005-000000000001','D1-20261130-0099','takeaway',
     1000,false,0,true,0, 10000,0,10000,0,10000,1000,11000,0,12000)$q$, '23514');

select pg_temp.expect_fail('nomor struk tidak boleh dobel di satu cabang',
  $q$insert into public.orders (tenant_id, outlet_id, shift_id, device_id, receipt_no, order_type,
     tax_bps, prices_include_tax, service_charge_bps, tax_on_service, rounding_unit)
     values ('cccccccc-0000-0000-0000-000000000001','cccccccc-0000-0000-0001-000000000001',
     'cccccccc-0000-0000-0006-000000000001','cccccccc-0000-0000-0005-000000000001','D1-20261130-0001','takeaway',
     1000,false,0,true,0)$q$, '23505');

select pg_temp.expect_fail('baris order tidak bisa memakai produk tenant lain',
  $q$insert into public.order_lines (tenant_id, outlet_id, order_id, product_id, name, unit_price, qty, gross) values
     ('cccccccc-0000-0000-0000-000000000001','cccccccc-0000-0000-0001-000000000001',
      'cccccccc-0000-0000-0007-000000000001','dddddddd-0000-0000-0003-000000000001','Selundupan',1000,1,1000)$q$, '23503');

select pg_temp.expect_fail('order tidak bisa lunas tanpa pembayaran yang cukup',
  $q$update public.orders set status = 'paid', paid_at = now() where id = 'cccccccc-0000-0000-0007-000000000001'$q$,
  'payments_do_not_match_total');

select pg_temp.expect_fail('kasir tidak bisa mencatat QRIS dinamis langsung lunas',
  $q$insert into public.payments (tenant_id, outlet_id, order_id, shift_id, method, status, amount) values
     ('cccccccc-0000-0000-0000-000000000001','cccccccc-0000-0000-0001-000000000001',
      'cccccccc-0000-0000-0007-000000000001','cccccccc-0000-0000-0006-000000000001','qris_dynamic','succeeded',67000)$q$,
  '42501');

insert into public.payments (tenant_id, outlet_id, order_id, shift_id, method, status, amount, tendered, change_due) values
  ('cccccccc-0000-0000-0000-000000000001', 'cccccccc-0000-0000-0001-000000000001',
   'cccccccc-0000-0000-0007-000000000001', 'cccccccc-0000-0000-0006-000000000001', 'cash', 'succeeded', 67000, 100000, 33000);
update public.orders set status = 'paid', paid_at = now() where id = 'cccccccc-0000-0000-0007-000000000001';
select pg_temp.ok('pembayaran tunai pas dengan total, order lunas');

select pg_temp.expect_fail('order lunas tidak bisa diubah',
  $q$update public.orders set note = 'ubah' where id = 'cccccccc-0000-0000-0007-000000000001'$q$, 'order_immutable');
select pg_temp.expect_fail('baris tidak bisa ditambah ke order lunas',
  $q$insert into public.order_lines (tenant_id, outlet_id, order_id, product_id, name, unit_price, qty, gross) values
     ('cccccccc-0000-0000-0000-000000000001','cccccccc-0000-0000-0001-000000000001',
      'cccccccc-0000-0000-0007-000000000001','cccccccc-0000-0000-0003-000000000002','Es Teh Manis',8000,1,8000)$q$,
  'order_not_open');
select pg_temp.expect_fail('pembayaran tidak bisa ditambah ke order lunas',
  $q$insert into public.payments (tenant_id, outlet_id, order_id, shift_id, method, status, amount, tendered, change_due) values
     ('cccccccc-0000-0000-0000-000000000001','cccccccc-0000-0000-0001-000000000001',
      'cccccccc-0000-0000-0007-000000000001','cccccccc-0000-0000-0006-000000000001','cash','succeeded',1000,1000,0)$q$,
  'order_not_open');
select pg_temp.expect_fail('order tidak bisa dihapus',
  $q$delete from public.orders where id = 'cccccccc-0000-0000-0007-000000000001'$q$, '42501');
select pg_temp.expect_fail('pembayaran tidak bisa diubah kasir',
  $q$update public.payments set amount = 1 where order_id = 'cccccccc-0000-0000-0007-000000000001'$q$, '42501');

-- Void order lunas ------------------------------------------------------------
select pg_temp.expect_fail('void order lunas butuh persetujuan manager',
  $q$insert into public.order_voids (tenant_id, outlet_id, order_id, reason, approved_by) values
     ('cccccccc-0000-0000-0000-000000000001','cccccccc-0000-0000-0001-000000000001',
      'cccccccc-0000-0000-0007-000000000001','Salah input','44444444-0000-0000-0000-000000000003')$q$,
  'void_requires_manager');
insert into public.order_voids (tenant_id, outlet_id, order_id, reason, approved_by) values
  ('cccccccc-0000-0000-0000-000000000001', 'cccccccc-0000-0000-0001-000000000001',
   'cccccccc-0000-0000-0007-000000000001', 'Tamu komplain, uang dikembalikan', '44444444-0000-0000-0000-000000000002');
do $$ begin
  assert (select status from public.orders where id = 'cccccccc-0000-0000-0007-000000000001') = 'paid',
         'order asal harus tetap tercatat lunas';
  perform pg_temp.ok('void dengan persetujuan manager tercatat sebagai baris baru, order asal tidak berubah');
end $$;

-- Order 2: baris yang sudah dikirim ke dapur ------------------------------------
insert into public.orders (id, tenant_id, outlet_id, shift_id, device_id, receipt_no, order_type,
  tax_bps, prices_include_tax, service_charge_bps, tax_on_service, rounding_unit)
values ('cccccccc-0000-0000-0007-000000000002', 'cccccccc-0000-0000-0000-000000000001',
  'cccccccc-0000-0000-0001-000000000001', 'cccccccc-0000-0000-0006-000000000001',
  'cccccccc-0000-0000-0005-000000000001', 'D1-20261130-0002', 'takeaway', 1000, false, 0, true, 0);
insert into public.order_lines (id, tenant_id, outlet_id, order_id, product_id, name, unit_price, qty, gross, sent_to_kitchen_at) values
  ('cccccccc-0000-0000-000a-000000000003', 'cccccccc-0000-0000-0000-000000000001', 'cccccccc-0000-0000-0001-000000000001',
   'cccccccc-0000-0000-0007-000000000002', 'cccccccc-0000-0000-0003-000000000001', 'Nasi Goreng', 25000, 1, 25000, now()),
  ('cccccccc-0000-0000-000a-000000000004', 'cccccccc-0000-0000-0000-000000000001', 'cccccccc-0000-0000-0001-000000000001',
   'cccccccc-0000-0000-0007-000000000002', 'cccccccc-0000-0000-0003-000000000002', 'Es Teh Manis', 8000, 1, 8000, null);
insert into public.order_line_modifiers (tenant_id, outlet_id, order_line_id, modifier_id, name, price) values
  ('cccccccc-0000-0000-0000-000000000001', 'cccccccc-0000-0000-0001-000000000001',
   'cccccccc-0000-0000-000a-000000000003', 'cccccccc-0000-0000-0009-000000000001', 'Extra Telur', 4000);

delete from public.order_lines where id = 'cccccccc-0000-0000-000a-000000000004';
select pg_temp.ok('baris yang belum dikirim ke dapur boleh dihapus');
select pg_temp.expect_fail('baris yang sudah dikirim ke dapur tidak bisa dihapus',
  $q$delete from public.order_lines where id = 'cccccccc-0000-0000-000a-000000000003'$q$, 'line_sent_to_kitchen');
select pg_temp.expect_fail('void baris yang sudah di dapur butuh manager',
  $q$update public.order_lines set voided_at = now(), void_reason = 'batal'
     where id = 'cccccccc-0000-0000-000a-000000000003'$q$, 'void_requires_manager');
update public.order_lines set voided_at = now(), void_reason = 'Tamu batal', void_approved_by = '44444444-0000-0000-0000-000000000002'
 where id = 'cccccccc-0000-0000-000a-000000000003';
select pg_temp.ok('void baris dengan persetujuan manager');
update public.orders set status = 'cancelled', cancelled_at = now(), cancel_reason = 'Tamu pergi'
 where id = 'cccccccc-0000-0000-0007-000000000002';
select pg_temp.ok('order yang belum dibayar bisa dibatalkan dengan alasan');

-- Order 3: QRIS statis saat offline ------------------------------------------------
insert into public.orders (id, tenant_id, outlet_id, shift_id, device_id, receipt_no, order_type,
  tax_bps, prices_include_tax, service_charge_bps, tax_on_service, rounding_unit,
  subtotal, discounted_subtotal, tax_base, tax, total_before_rounding, grand_total)
values ('cccccccc-0000-0000-0007-000000000003', 'cccccccc-0000-0000-0000-000000000001',
  'cccccccc-0000-0000-0001-000000000001', 'cccccccc-0000-0000-0006-000000000001',
  'cccccccc-0000-0000-0005-000000000001', 'D1-20261130-0003', 'takeaway', 1000, false, 0, true, 0,
  8000, 8000, 8000, 800, 8800, 8800);
insert into public.payments (id, tenant_id, outlet_id, order_id, shift_id, method, status, amount) values
  ('cccccccc-0000-0000-000b-000000000003', 'cccccccc-0000-0000-0000-000000000001', 'cccccccc-0000-0000-0001-000000000001',
   'cccccccc-0000-0000-0007-000000000003', 'cccccccc-0000-0000-0006-000000000001', 'qris_static', 'needs_verification', 8800);
update public.orders set status = 'paid', paid_at = now() where id = 'cccccccc-0000-0000-0007-000000000003';
select pg_temp.ok('QRIS statis (perlu verifikasi) bisa melunasi order saat offline');
select pg_temp.expect_fail('kasir tidak bisa memverifikasi QRIS statis',
  $q$select public.verify_static_qris('cccccccc-0000-0000-000b-000000000003')$q$, 'requires_manager');

-- Shift: kas keluar dan tutup ------------------------------------------------------
insert into public.cash_movements (tenant_id, outlet_id, shift_id, kind, amount, note) values
  ('cccccccc-0000-0000-0000-000000000001', 'cccccccc-0000-0000-0001-000000000001',
   'cccccccc-0000-0000-0006-000000000001', 'out', 50000, 'Beli es batu');
insert into public.orders (id, tenant_id, outlet_id, shift_id, device_id, receipt_no, order_type,
  tax_bps, prices_include_tax, service_charge_bps, tax_on_service, rounding_unit)
values ('cccccccc-0000-0000-0007-000000000004', 'cccccccc-0000-0000-0000-000000000001',
  'cccccccc-0000-0000-0001-000000000001', 'cccccccc-0000-0000-0006-000000000001',
  'cccccccc-0000-0000-0005-000000000001', 'D1-20261130-0004', 'takeaway', 1000, false, 0, true, 0);
select pg_temp.expect_fail('shift tidak bisa ditutup bila masih ada order terbuka',
  $q$update public.shifts set status = 'closed', closed_at = now(), expected_cash = 217000, counted_cash = 214000, cash_difference = -3000
     where id = 'cccccccc-0000-0000-0006-000000000001'$q$, 'shift_has_open_orders');
update public.orders set status = 'cancelled', cancelled_at = now(), cancel_reason = 'Uji'
 where id = 'cccccccc-0000-0000-0007-000000000004';
select pg_temp.expect_fail('selisih kas harus = kas dihitung − kas seharusnya',
  $q$update public.shifts set status = 'closed', closed_at = now(), expected_cash = 217000, counted_cash = 214000, cash_difference = 0
     where id = 'cccccccc-0000-0000-0006-000000000001'$q$, '23514');
update public.shifts set status = 'closed', closed_at = now(), expected_cash = 217000, counted_cash = 214000,
  cash_difference = -3000, close_note = 'Kembalian kurang'
 where id = 'cccccccc-0000-0000-0006-000000000001';
select pg_temp.ok('shift ditutup dengan selisih kas tercatat');
select pg_temp.expect_fail('shift tertutup tidak bisa diubah',
  $q$update public.shifts set close_note = 'ubah' where id = 'cccccccc-0000-0000-0006-000000000001'$q$, 'shift_immutable');
select pg_temp.expect_fail('order tidak bisa dibuat di shift tertutup',
  $q$insert into public.orders (tenant_id, outlet_id, shift_id, device_id, receipt_no, order_type,
     tax_bps, prices_include_tax, service_charge_bps, tax_on_service, rounding_unit)
     values ('cccccccc-0000-0000-0000-000000000001','cccccccc-0000-0000-0001-000000000001',
     'cccccccc-0000-0000-0006-000000000001','cccccccc-0000-0000-0005-000000000001','D1-20261130-0005','takeaway',
     1000,false,0,true,0)$q$, 'shift_not_open');
reset role;

-- ===========================================================================
-- Manager Dago: verifikasi QRIS statis
-- ===========================================================================
select set_config('request.jwt.claim.sub', '44444444-0000-0000-0000-000000000002', false);
set role authenticated;
select public.verify_static_qris('cccccccc-0000-0000-000b-000000000003');
do $$ begin
  assert (select status from public.payments where id = 'cccccccc-0000-0000-000b-000000000003') = 'succeeded',
         'QRIS statis harus jadi succeeded';
  assert (select verified_by from public.payments where id = 'cccccccc-0000-0000-000b-000000000003')
         = '44444444-0000-0000-0000-000000000002', 'verifikator harus tercatat';
  perform pg_temp.ok('manager memverifikasi QRIS statis');
end $$;
-- Shift terbuka di tablet kedua, dipakai tes dapur di bawah (agar yang diuji benar-benar RLS).
insert into public.shifts (id, tenant_id, outlet_id, device_id, cashier_id, opening_cash) values
  ('cccccccc-0000-0000-0006-000000000002', 'cccccccc-0000-0000-0000-000000000001',
   'cccccccc-0000-0000-0001-000000000001', 'cccccccc-0000-0000-0005-000000000002',
   '44444444-0000-0000-0000-000000000002', 100000);
reset role;

-- ===========================================================================
-- Dapur Dago: bisa lihat, tidak bisa membuat order
-- ===========================================================================
select set_config('request.jwt.claim.sub', '44444444-0000-0000-0000-000000000004', false);
set role authenticated;
do $$ begin
  assert (select count(*) from public.orders) = 4, 'dapur harus melihat order cabangnya';
  perform pg_temp.ok('dapur melihat order cabangnya');
end $$;
select pg_temp.expect_fail('dapur tidak bisa membuat order',
  $q$insert into public.orders (tenant_id, outlet_id, shift_id, device_id, receipt_no, order_type,
     tax_bps, prices_include_tax, service_charge_bps, tax_on_service, rounding_unit)
     values ('cccccccc-0000-0000-0000-000000000001','cccccccc-0000-0000-0001-000000000001',
     'cccccccc-0000-0000-0006-000000000002','cccccccc-0000-0000-0005-000000000002','D2-20261130-0001','takeaway',
     1000,false,0,true,0)$q$, '42501');
reset role;

-- ===========================================================================
-- Kasir Buahbatu: tidak melihat transaksi Dago
-- ===========================================================================
select set_config('request.jwt.claim.sub', '44444444-0000-0000-0000-000000000005', false);
set role authenticated;
do $$ begin
  assert (select count(*) from public.orders) = 0, 'kasir cabang lain melihat order Dago';
  assert (select count(*) from public.payments) = 0, 'kasir cabang lain melihat pembayaran Dago';
  assert (select count(*) from public.shifts) = 0, 'kasir cabang lain melihat shift Dago';
  perform pg_temp.ok('kasir cabang lain tidak melihat transaksi Dago');
end $$;
reset role;

\echo 'SEMUA TES TRANSAKSI LULUS'
