-- Tes kelola staf (20261228000001_staff_management.sql): nama staf, profil staf nonaktif,
-- dan penguncian staf yang masih memegang shift terbuka. Aksi dijalankan sebagai role
-- authenticated supaya RLS dan grant ikut diuji.
\set ON_ERROR_STOP on
\set QUIET on

-- ---------------------------------------------------------------------------
-- Seed (superuser)
-- ---------------------------------------------------------------------------
insert into public.tenants (id, name) values
  ('a1a1a1a1-0000-0000-0000-000000000001', 'Kopi Staf'),
  ('b2b2b2b2-0000-0000-0000-000000000001', 'Tenant Lain Staf');
insert into public.subscriptions (tenant_id, status, max_outlets, max_users, max_devices) values
  ('a1a1a1a1-0000-0000-0000-000000000001', 'active', 2, 8, 2),
  ('b2b2b2b2-0000-0000-0000-000000000001', 'active', 1, 3, 1);
insert into public.outlets (id, tenant_id, name) values
  ('a1a1a1a1-0000-0000-0001-000000000001', 'a1a1a1a1-0000-0000-0000-000000000001', 'Dago'),
  ('a1a1a1a1-0000-0000-0001-000000000002', 'a1a1a1a1-0000-0000-0000-000000000001', 'Buahbatu'),
  ('b2b2b2b2-0000-0000-0001-000000000001', 'b2b2b2b2-0000-0000-0000-000000000001', 'Lain');
insert into auth.users (id, email) values
  ('a7000000-0000-0000-0000-000000000001', 'owner.staf@example.com'),
  ('a7000000-0000-0000-0000-000000000002', 'manager.dago.staf@example.com'),
  ('a7000000-0000-0000-0000-000000000003', 'staff-kasir-dago@staff.invalid'),
  ('a7000000-0000-0000-0000-000000000004', 'staff-kasir-buahbatu@staff.invalid'),
  ('a7000000-0000-0000-0000-000000000005', 'staff-nonaktif-dago@staff.invalid'),
  ('a7000000-0000-0000-0000-000000000006', 'dua.tenant@example.com'),
  ('a7000000-0000-0000-0000-000000000007', 'owner.lain@example.com'),
  ('a7000000-0000-0000-0000-000000000008', 'staff-kasir-shift@staff.invalid'),
  ('a7000000-0000-0000-0000-000000000009', 'device-staf@devices.invalid'),
  ('a7000000-0000-0000-0000-000000000010', 'staff-nonaktif-buahbatu@staff.invalid');
insert into public.profiles (user_id, full_name) values
  ('a7000000-0000-0000-0000-000000000003', 'Rina'),
  ('a7000000-0000-0000-0000-000000000004', 'Budi'),
  ('a7000000-0000-0000-0000-000000000005', 'Sari Lama'),
  ('a7000000-0000-0000-0000-000000000006', 'Dua Tenant'),
  ('a7000000-0000-0000-0000-000000000008', 'Joko'),
  ('a7000000-0000-0000-0000-000000000010', 'Tono');
insert into public.memberships (id, tenant_id, user_id, outlet_id, role, is_active) values
  ('a1000000-0000-0000-0000-000000000001', 'a1a1a1a1-0000-0000-0000-000000000001', 'a7000000-0000-0000-0000-000000000001', null, 'owner', true),
  ('a1000000-0000-0000-0000-000000000002', 'a1a1a1a1-0000-0000-0000-000000000001', 'a7000000-0000-0000-0000-000000000002', 'a1a1a1a1-0000-0000-0001-000000000001', 'manager', true),
  ('a1000000-0000-0000-0000-000000000003', 'a1a1a1a1-0000-0000-0000-000000000001', 'a7000000-0000-0000-0000-000000000003', 'a1a1a1a1-0000-0000-0001-000000000001', 'cashier', true),
  ('a1000000-0000-0000-0000-000000000004', 'a1a1a1a1-0000-0000-0000-000000000001', 'a7000000-0000-0000-0000-000000000004', 'a1a1a1a1-0000-0000-0001-000000000002', 'cashier', true),
  ('a1000000-0000-0000-0000-000000000005', 'a1a1a1a1-0000-0000-0000-000000000001', 'a7000000-0000-0000-0000-000000000005', 'a1a1a1a1-0000-0000-0001-000000000001', 'cashier', false),
  ('a1000000-0000-0000-0000-000000000006', 'a1a1a1a1-0000-0000-0000-000000000001', 'a7000000-0000-0000-0000-000000000006', 'a1a1a1a1-0000-0000-0001-000000000001', 'cashier', true),
  ('a1000000-0000-0000-0000-000000000008', 'a1a1a1a1-0000-0000-0000-000000000001', 'a7000000-0000-0000-0000-000000000008', 'a1a1a1a1-0000-0000-0001-000000000001', 'cashier', true),
  ('a1000000-0000-0000-0000-000000000010', 'a1a1a1a1-0000-0000-0000-000000000001', 'a7000000-0000-0000-0000-000000000010', 'a1a1a1a1-0000-0000-0001-000000000002', 'cashier', false),
  ('b1000000-0000-0000-0000-000000000006', 'b2b2b2b2-0000-0000-0000-000000000001', 'a7000000-0000-0000-0000-000000000006', 'b2b2b2b2-0000-0000-0001-000000000001', 'cashier', true),
  ('b1000000-0000-0000-0000-000000000007', 'b2b2b2b2-0000-0000-0000-000000000001', 'a7000000-0000-0000-0000-000000000007', null, 'owner', true);
insert into public.devices (id, tenant_id, outlet_id, name, code, auth_user_id, is_active) values
  ('a1000000-0000-0000-0005-000000000001', 'a1a1a1a1-0000-0000-0000-000000000001', 'a1a1a1a1-0000-0000-0001-000000000001', 'Tablet Dago', 'S1', 'a7000000-0000-0000-0000-000000000009', true);
-- Joko masih memegang shift terbuka di Dago.
insert into public.shifts (id, tenant_id, outlet_id, device_id, cashier_id, opening_cash, created_by) values
  ('a1000000-0000-0000-0006-000000000001', 'a1a1a1a1-0000-0000-0000-000000000001', 'a1a1a1a1-0000-0000-0001-000000000001',
   'a1000000-0000-0000-0005-000000000001', 'a7000000-0000-0000-0000-000000000008', 200000, 'a7000000-0000-0000-0000-000000000009');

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
create or replace function pg_temp.expect_count(label text, stmt text, expected int) returns void
language plpgsql as $$
declare n int;
begin
  execute 'select count(*) from (' || stmt || ') q' into n;
  if n <> expected then raise exception 'GAGAL: % — diharapkan %, dapat %', label, expected, n; end if;
  raise notice 'ok  - %', label;
end $$;
create or replace function pg_temp.expect_text(label text, stmt text, expected text) returns void
language plpgsql as $$
declare v text;
begin
  execute stmt into v;
  if v is distinct from expected then raise exception 'GAGAL: % — diharapkan %, dapat %', label, expected, v; end if;
  raise notice 'ok  - %', label;
end $$;

-- ===========================================================================
-- Owner
-- ===========================================================================
select set_config('request.jwt.claim.sub', 'a7000000-0000-0000-0000-000000000001', false);
set role authenticated;

select pg_temp.expect_count('owner melihat staf nonaktif beserta namanya',
  $$select 1 from public.profiles where user_id = 'a7000000-0000-0000-0000-000000000005' and full_name = 'Sari Lama'$$, 1);
select public.set_staff_name('a1000000-0000-0000-0000-000000000003', '  Rina Wati ');
select pg_temp.expect_text('owner mengganti nama kasir (spasi dirapikan)',
  $$select full_name from public.profiles where user_id = 'a7000000-0000-0000-0000-000000000003'$$, 'Rina Wati');
select public.set_staff_name('a1000000-0000-0000-0000-000000000002', 'Manager Dago');
select pg_temp.expect_text('owner mengganti nama manager (profil belum ada → dibuat)',
  $$select full_name from public.profiles where user_id = 'a7000000-0000-0000-0000-000000000002'$$, 'Manager Dago');
select pg_temp.expect_fail('nama kosong ditolak',
  $$select public.set_staff_name('a1000000-0000-0000-0000-000000000003', '   ')$$, 'invalid_name');
select pg_temp.expect_fail('nama lebih dari 60 huruf ditolak',
  $$select public.set_staff_name('a1000000-0000-0000-0000-000000000003', repeat('a', 61))$$, 'invalid_name');
select pg_temp.expect_fail('orang yang juga tergabung di tenant lain tidak bisa diganti namanya',
  $$select public.set_staff_name('a1000000-0000-0000-0000-000000000006', 'Ganti')$$, 'forbidden');
select pg_temp.expect_fail('keanggotaan yang tidak ada → forbidden',
  $$select public.set_staff_name('a1000000-0000-0000-0000-0000000000ff', 'Siapa')$$, 'forbidden');

-- Ubah peran dan nonaktifkan lewat RLS yang sudah ada.
update public.memberships set role = 'kitchen' where id = 'a1000000-0000-0000-0000-000000000004';
select pg_temp.expect_text('owner mengubah peran kasir menjadi dapur',
  $$select role::text from public.memberships where id = 'a1000000-0000-0000-0000-000000000004'$$, 'kitchen');
update public.memberships set is_active = false where id = 'a1000000-0000-0000-0000-000000000004';
select pg_temp.expect_count('owner menonaktifkan staf tanpa shift terbuka',
  $$select 1 from public.memberships where id = 'a1000000-0000-0000-0000-000000000004' and not is_active$$, 1);
update public.memberships set is_active = true where id = 'a1000000-0000-0000-0000-000000000004';
select pg_temp.expect_count('owner mengaktifkan lagi staf',
  $$select 1 from public.memberships where id = 'a1000000-0000-0000-0000-000000000004' and is_active$$, 1);

select pg_temp.expect_fail('staf yang memegang shift terbuka tidak bisa dinonaktifkan',
  $$update public.memberships set is_active = false where id = 'a1000000-0000-0000-0000-000000000008'$$,
  'staff_has_open_shift');
select pg_temp.expect_fail('staf yang memegang shift terbuka tidak bisa dipindah ke dapur',
  $$update public.memberships set role = 'kitchen' where id = 'a1000000-0000-0000-0000-000000000008'$$,
  'staff_has_open_shift');
update public.memberships set role = 'manager' where id = 'a1000000-0000-0000-0000-000000000008';
select pg_temp.expect_count('kasir dengan shift terbuka masih boleh diangkat jadi manager (tetap bisa tutup shift)',
  $$select 1 from public.memberships where id = 'a1000000-0000-0000-0000-000000000008' and role = 'manager'$$, 1);
update public.memberships set role = 'cashier' where id = 'a1000000-0000-0000-0000-000000000008';
reset role;

-- ===========================================================================
-- Manager Dago
-- ===========================================================================
select set_config('request.jwt.claim.sub', 'a7000000-0000-0000-0000-000000000002', false);
set role authenticated;

select pg_temp.expect_count('manager melihat nama staf nonaktif di Cabangnya',
  $$select 1 from public.profiles where user_id = 'a7000000-0000-0000-0000-000000000005'$$, 1);
select pg_temp.expect_count('manager tidak melihat nama staf nonaktif Cabang lain',
  $$select 1 from public.profiles where user_id = 'a7000000-0000-0000-0000-000000000010'$$, 0);
select public.set_staff_name('a1000000-0000-0000-0000-000000000005', 'Sari');
select pg_temp.expect_text('manager mengganti nama kasir di Cabangnya',
  $$select full_name from public.profiles where user_id = 'a7000000-0000-0000-0000-000000000005'$$, 'Sari');
select pg_temp.expect_fail('manager tidak bisa mengganti nama kasir Cabang lain',
  $$select public.set_staff_name('a1000000-0000-0000-0000-000000000004', 'Budi X')$$, 'forbidden');
select pg_temp.expect_fail('manager tidak bisa mengganti nama manager (dirinya sendiri lewat jalur staf)',
  $$select public.set_staff_name('a1000000-0000-0000-0000-000000000002', 'Bos')$$, 'forbidden');
select pg_temp.expect_fail('manager tidak bisa mengganti nama owner',
  $$select public.set_staff_name('a1000000-0000-0000-0000-000000000001', 'Bos')$$, 'forbidden');

update public.memberships set is_active = true where id = 'a1000000-0000-0000-0000-000000000005';
select pg_temp.expect_count('manager mengaktifkan lagi kasir di Cabangnya',
  $$select 1 from public.memberships where id = 'a1000000-0000-0000-0000-000000000005' and is_active$$, 1);
update public.memberships set is_active = false where id = 'a1000000-0000-0000-0000-000000000005';
select pg_temp.expect_count('manager menonaktifkan kasir di Cabangnya',
  $$select 1 from public.memberships where id = 'a1000000-0000-0000-0000-000000000005' and not is_active$$, 1);
update public.memberships set is_active = false where id = 'a1000000-0000-0000-0000-000000000004';
select pg_temp.expect_count('manager tidak bisa menonaktifkan staf Cabang lain (0 baris berubah)',
  $$select 1 from public.memberships where id = 'a1000000-0000-0000-0000-000000000004' and is_active$$, 0);
reset role;
select pg_temp.expect_count('staf Cabang lain tetap aktif',
  $$select 1 from public.memberships where id = 'a1000000-0000-0000-0000-000000000004' and is_active$$, 1);

-- ===========================================================================
-- Kasir, perangkat, owner tenant lain
-- ===========================================================================
select set_config('request.jwt.claim.sub', 'a7000000-0000-0000-0000-000000000003', false);
set role authenticated;
select pg_temp.expect_fail('kasir tidak bisa mengganti nama staf lain',
  $$select public.set_staff_name('a1000000-0000-0000-0000-000000000008', 'Joko X')$$, 'forbidden');
reset role;

select set_config('request.jwt.claim.sub', 'a7000000-0000-0000-0000-000000000009', false);
set role authenticated;
select pg_temp.expect_fail('akun perangkat tidak bisa mengganti nama staf',
  $$select public.set_staff_name('a1000000-0000-0000-0000-000000000003', 'Rina X')$$, 'forbidden');
reset role;

select set_config('request.jwt.claim.sub', 'a7000000-0000-0000-0000-000000000007', false);
set role authenticated;
select pg_temp.expect_fail('owner tenant lain tidak bisa mengganti nama staf tenant ini',
  $$select public.set_staff_name('a1000000-0000-0000-0000-000000000003', 'Rina X')$$, 'forbidden');
select pg_temp.expect_count('owner tenant lain tidak melihat nama staf nonaktif tenant ini',
  $$select 1 from public.profiles where user_id = 'a7000000-0000-0000-0000-000000000005'$$, 0);
reset role;

select set_config('request.jwt.claim.sub', '', false);
set role anon;
select pg_temp.expect_fail('anon tidak bisa memanggil set_staff_name',
  $$select public.set_staff_name('a1000000-0000-0000-0000-000000000003', 'Rina X')$$, '42501');
reset role;

select pg_temp.expect_text('nama Rina tidak berubah oleh pihak yang tidak berhak',
  $$select full_name from public.profiles where user_id = 'a7000000-0000-0000-0000-000000000003'$$, 'Rina Wati');

\echo 'SEMUA TES KELOLA STAF LULUS'
