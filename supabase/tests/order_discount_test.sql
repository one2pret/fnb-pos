-- Tes Diskon Order dengan persetujuan manager (migrasi 20261225000002).
-- Dijalankan sebagai kasir (role authenticated) supaya RLS, grant, dan trigger ikut diuji.
\set ON_ERROR_STOP on
\set QUIET on

insert into public.tenants (id, name) values ('d15c0001-0000-0000-0000-000000000001', 'Tenant Diskon');
insert into public.subscriptions (tenant_id, status, max_outlets, max_users, max_devices) values
  ('d15c0001-0000-0000-0000-000000000001', 'active', 2, 6, 2);
insert into public.outlets (id, tenant_id, name, tax_bps, service_charge_bps, rounding_unit) values
  ('d15c0001-0000-0000-0001-000000000001', 'd15c0001-0000-0000-0000-000000000001', 'Pusat', 1000, 0, 0),
  ('d15c0001-0000-0000-0001-000000000002', 'd15c0001-0000-0000-0000-000000000001', 'Cabang 2', 1000, 0, 0);
insert into auth.users (id, email) values
  ('d15c0002-0000-0000-0000-000000000001', 'owner.diskon@example.com'),
  ('d15c0002-0000-0000-0000-000000000002', 'manager.pusat@example.com'),
  ('d15c0002-0000-0000-0000-000000000003', 'kasir.pusat@example.com'),
  ('d15c0002-0000-0000-0000-000000000004', 'manager.cabang2@example.com');
insert into public.memberships (tenant_id, user_id, outlet_id, role) values
  ('d15c0001-0000-0000-0000-000000000001', 'd15c0002-0000-0000-0000-000000000001', null, 'owner'),
  ('d15c0001-0000-0000-0000-000000000001', 'd15c0002-0000-0000-0000-000000000002', 'd15c0001-0000-0000-0001-000000000001', 'manager'),
  ('d15c0001-0000-0000-0000-000000000001', 'd15c0002-0000-0000-0000-000000000003', 'd15c0001-0000-0000-0001-000000000001', 'cashier'),
  ('d15c0001-0000-0000-0000-000000000001', 'd15c0002-0000-0000-0000-000000000004', 'd15c0001-0000-0000-0001-000000000002', 'manager');
insert into public.devices (id, tenant_id, outlet_id, name, code) values
  ('d15c0001-0000-0000-0005-000000000001', 'd15c0001-0000-0000-0000-000000000001', 'd15c0001-0000-0000-0001-000000000001', 'Tablet Pusat', 'P1');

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

-- Order Rp80.000, diskon 15% = Rp12.000, PB1 10% dari Rp68.000, tanpa service charge.
-- receipt_no, jenis/nilai diskon, alasan, dan penyetuju diisi per kasus.
create or replace function pg_temp.discounted_order(receipt text, dtype text, dvalue bigint, reason text, approver uuid)
returns text language sql as $$
  select format($q$insert into public.orders (tenant_id, outlet_id, shift_id, device_id, receipt_no, order_type,
      tax_bps, prices_include_tax, service_charge_bps, tax_on_service, rounding_unit,
      order_discount_type, order_discount_value, discount_reason, discount_approved_by,
      subtotal, order_discount, discounted_subtotal, service_charge, tax_base, tax, total_before_rounding, rounding, grand_total)
    values ('d15c0001-0000-0000-0000-000000000001', 'd15c0001-0000-0000-0001-000000000001',
      'd15c0001-0000-0000-0006-000000000001', 'd15c0001-0000-0000-0005-000000000001', %L, 'dine_in',
      1000, false, 0, true, 0, %L, %L, %L, %L,
      80000, 12000, 68000, 0, 68000, 6800, 74800, 0, 74800)$q$,
    receipt, dtype, dvalue, reason, approver);
$$;

select set_config('request.jwt.claim.sub', 'd15c0002-0000-0000-0000-000000000003', false);
set role authenticated;

insert into public.shifts (id, tenant_id, outlet_id, device_id, cashier_id, opening_cash) values
  ('d15c0001-0000-0000-0006-000000000001', 'd15c0001-0000-0000-0000-000000000001',
   'd15c0001-0000-0000-0001-000000000001', 'd15c0001-0000-0000-0005-000000000001',
   'd15c0002-0000-0000-0000-000000000003', 0);

do $$ begin
  execute pg_temp.discounted_order('P1-1', 'percent', 1500, 'Promo member', 'd15c0002-0000-0000-0000-000000000002');
  perform pg_temp.ok('order berdiskon disetujui manager Cabang itu diterima');
  execute pg_temp.discounted_order('P1-2', 'amount', 12000, 'Kompensasi', 'd15c0002-0000-0000-0000-000000000001');
  perform pg_temp.ok('owner (tingkat usaha) boleh menyetujui diskon');
end $$;

select pg_temp.expect_fail('diskon tanpa penyetuju ditolak',
  pg_temp.discounted_order('P1-3', 'percent', 1500, 'Promo', null), 'discount_requires_manager');
select pg_temp.expect_fail('diskon tanpa alasan ditolak',
  pg_temp.discounted_order('P1-4', 'percent', 1500, '  ', 'd15c0002-0000-0000-0000-000000000002'), '23514');
select pg_temp.expect_fail('jenis diskon tanpa nilai ditolak',
  pg_temp.discounted_order('P1-5', 'percent', null, 'Promo', 'd15c0002-0000-0000-0000-000000000002'), '23514');
select pg_temp.expect_fail('kasir tidak bisa menyetujui diskon sendiri',
  pg_temp.discounted_order('P1-6', 'percent', 1500, 'Promo', 'd15c0002-0000-0000-0000-000000000003'),
  'discount_requires_manager');
select pg_temp.expect_fail('manager Cabang lain tidak bisa menyetujui diskon',
  pg_temp.discounted_order('P1-7', 'percent', 1500, 'Promo', 'd15c0002-0000-0000-0000-000000000004'),
  'discount_requires_manager');

-- Order tanpa diskon tetap seperti sebelumnya (aplikasi lama tidak mengirim kolom baru).
insert into public.orders (id, tenant_id, outlet_id, shift_id, device_id, receipt_no, order_type,
  tax_bps, prices_include_tax, service_charge_bps, tax_on_service, rounding_unit,
  subtotal, order_discount, discounted_subtotal, service_charge, tax_base, tax, total_before_rounding, rounding, grand_total)
values ('d15c0001-0000-0000-0007-000000000009', 'd15c0001-0000-0000-0000-000000000001',
  'd15c0001-0000-0000-0001-000000000001', 'd15c0001-0000-0000-0006-000000000001',
  'd15c0001-0000-0000-0005-000000000001', 'P1-9', 'takeaway',
  1000, false, 0, true, 0, 10000, 0, 10000, 0, 10000, 1000, 11000, 0, 11000);
select pg_temp.ok('order tanpa diskon tetap diterima');

select pg_temp.expect_fail('diskon tidak bisa ditempel belakangan dengan penyetuju kasir',
  $q$update public.orders set order_discount_type = 'amount', order_discount_value = 1000,
       discount_reason = 'Iseng', discount_approved_by = 'd15c0002-0000-0000-0000-000000000003',
       order_discount = 1000, discounted_subtotal = 9000, tax_base = 9000, tax = 900,
       total_before_rounding = 9900, grand_total = 9900
     where id = 'd15c0001-0000-0000-0007-000000000009'$q$, 'discount_requires_manager');

reset role;
\echo 'SEMUA TES DISKON LULUS'
