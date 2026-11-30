-- Tes isolasi tenant, hak akses peran, dan kuota langganan.
-- Dijalankan oleh run_local.sh di database kosong setelah auth_stub.sql + migrasi.
-- Setiap blok DO melempar exception bila harapan tidak terpenuhi (psql ON_ERROR_STOP).
\set ON_ERROR_STOP on
\set QUIET on

-- ---------------------------------------------------------------------------
-- Seed (sebagai superuser, melewati RLS)
-- ---------------------------------------------------------------------------
insert into public.tenants (id, name) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'Kopi Senja'),
  ('bbbbbbbb-0000-0000-0000-000000000001', 'Warung Bu Tini');
insert into public.subscriptions (tenant_id, status, max_outlets, max_users, max_devices) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'active', 2, 3, 1),
  ('bbbbbbbb-0000-0000-0000-000000000001', 'active', 1, 2, 1);
insert into public.outlets (id, tenant_id, name) values
  ('aaaaaaaa-0000-0000-0001-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', 'Senja Dago'),
  ('aaaaaaaa-0000-0000-0001-000000000002', 'aaaaaaaa-0000-0000-0000-000000000001', 'Senja Buahbatu'),
  ('bbbbbbbb-0000-0000-0001-000000000001', 'bbbbbbbb-0000-0000-0000-000000000001', 'Bu Tini Pusat');
insert into auth.users (id, email) values
  ('11111111-0000-0000-0000-000000000001', 'owner.a@example.com'),
  ('11111111-0000-0000-0000-000000000002', 'kasir.a1@example.com'),
  ('11111111-0000-0000-0000-000000000003', 'manager.a2@example.com'),
  ('11111111-0000-0000-0000-000000000004', 'baru.a@example.com'),
  ('22222222-0000-0000-0000-000000000001', 'owner.b@example.com');
insert into public.memberships (tenant_id, user_id, outlet_id, role) values
  ('aaaaaaaa-0000-0000-0000-000000000001', '11111111-0000-0000-0000-000000000001', null, 'owner'),
  ('aaaaaaaa-0000-0000-0000-000000000001', '11111111-0000-0000-0000-000000000002', 'aaaaaaaa-0000-0000-0001-000000000001', 'cashier'),
  ('aaaaaaaa-0000-0000-0000-000000000001', '11111111-0000-0000-0000-000000000003', 'aaaaaaaa-0000-0000-0001-000000000002', 'manager'),
  ('bbbbbbbb-0000-0000-0000-000000000001', '22222222-0000-0000-0000-000000000001', null, 'owner');
insert into public.categories (id, tenant_id, name) values
  ('aaaaaaaa-0000-0000-0002-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', 'Kopi'),
  ('bbbbbbbb-0000-0000-0002-000000000001', 'bbbbbbbb-0000-0000-0000-000000000001', 'Nasi');
insert into public.products (id, tenant_id, category_id, name, base_price) values
  ('aaaaaaaa-0000-0000-0003-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0002-000000000001', 'Kopi Susu Senja', 18000),
  ('bbbbbbbb-0000-0000-0003-000000000001', 'bbbbbbbb-0000-0000-0000-000000000001', 'bbbbbbbb-0000-0000-0002-000000000001', 'Nasi Rames', 15000);
insert into public.devices (tenant_id, outlet_id, name) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0001-000000000001', 'Tablet Kasir 1');

-- Helper untuk melaporkan hasil.
create or replace function pg_temp.ok(msg text) returns void language plpgsql as $$
begin raise notice 'ok  - %', msg; end $$;

-- ===========================================================================
-- Owner tenant A
-- ===========================================================================
select set_config('request.jwt.claim.sub', '11111111-0000-0000-0000-000000000001', false);
set role authenticated;

do $$ begin
  assert (select count(*) from public.tenants) = 1, 'owner A harus melihat tepat 1 tenant';
  assert (select count(*) from public.outlets) = 2, 'owner A harus melihat 2 cabang miliknya';
  assert (select count(*) from public.products) = 1, 'owner A hanya melihat produk tenant A';
  assert not exists (select 1 from public.products where tenant_id = 'bbbbbbbb-0000-0000-0000-000000000001'),
         'produk tenant B bocor ke owner A';
  perform pg_temp.ok('owner A hanya melihat data tenant A');
end $$;

do $$ begin
  begin
    insert into public.products (tenant_id, name, base_price)
    values ('bbbbbbbb-0000-0000-0000-000000000001', 'Produk Selundupan', 1000);
    raise exception 'GAGAL: owner A bisa menulis produk ke tenant B';
  exception when insufficient_privilege then
    perform pg_temp.ok('owner A ditolak menulis ke tenant B (RLS)');
  end;
end $$;

do $$ begin
  begin
    insert into public.products (tenant_id, category_id, name, base_price)
    values ('aaaaaaaa-0000-0000-0000-000000000001', 'bbbbbbbb-0000-0000-0002-000000000001', 'Salah Kategori', 1000);
    raise exception 'GAGAL: produk tenant A bisa memakai kategori tenant B';
  exception when foreign_key_violation then
    perform pg_temp.ok('referensi lintas tenant ditolak (FK komposit)');
  end;
end $$;

do $$ begin
  begin
    insert into public.outlets (tenant_id, name) values ('aaaaaaaa-0000-0000-0000-000000000001', 'Cabang Ketiga');
    raise exception 'GAGAL: cabang ketiga lolos padahal kuota 2';
  exception when raise_exception then
    assert sqlerrm = 'quota_exceeded:outlets', 'pesan salah: ' || sqlerrm;
    perform pg_temp.ok('kuota cabang ditegakkan');
  end;
end $$;

do $$ begin
  begin
    insert into public.memberships (tenant_id, user_id, outlet_id, role)
    values ('aaaaaaaa-0000-0000-0000-000000000001', '11111111-0000-0000-0000-000000000004',
            'aaaaaaaa-0000-0000-0001-000000000001', 'cashier');
    raise exception 'GAGAL: user ke-4 lolos padahal kuota 3';
  exception when raise_exception then
    assert sqlerrm = 'quota_exceeded:users', 'pesan salah: ' || sqlerrm;
    perform pg_temp.ok('kuota user ditegakkan');
  end;
end $$;

do $$ begin
  -- User yang sudah anggota tidak dihitung dua kali saat diberi cabang kedua.
  insert into public.memberships (tenant_id, user_id, outlet_id, role)
  values ('aaaaaaaa-0000-0000-0000-000000000001', '11111111-0000-0000-0000-000000000002',
          'aaaaaaaa-0000-0000-0001-000000000002', 'cashier');
  perform pg_temp.ok('user yang sama di cabang kedua tidak menambah hitungan kuota');
end $$;

do $$ begin
  begin
    insert into public.devices (tenant_id, outlet_id, name)
    values ('aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0001-000000000002', 'Tablet Kedua');
    raise exception 'GAGAL: perangkat kedua lolos padahal kuota 1';
  exception when raise_exception then
    assert sqlerrm = 'quota_exceeded:devices', 'pesan salah: ' || sqlerrm;
    perform pg_temp.ok('kuota perangkat ditegakkan');
  end;
end $$;

do $$ begin
  begin
    update public.subscriptions set max_outlets = 99;
    raise exception 'GAGAL: klien bisa mengubah langganan';
  exception when insufficient_privilege then
    perform pg_temp.ok('langganan tidak bisa diubah dari klien');
  end;
end $$;

do $$ begin
  begin
    update public.outlets set prices_include_tax = true, service_charge_bps = 500
     where id = 'aaaaaaaa-0000-0000-0001-000000000001';
    raise exception 'GAGAL: harga inklusif + service charge diterima';
  exception when check_violation then
    perform pg_temp.ok('harga inklusif PB1 + service charge ditolak (aturan MVP)');
  end;
end $$;

reset role;

-- ===========================================================================
-- Owner tenant B
-- ===========================================================================
select set_config('request.jwt.claim.sub', '22222222-0000-0000-0000-000000000001', false);
set role authenticated;
do $$ begin
  assert (select count(*) from public.products) = 1, 'owner B harus melihat 1 produk';
  assert not exists (select 1 from public.products where id = 'aaaaaaaa-0000-0000-0003-000000000001'),
         'produk tenant A bocor ke owner B';
  assert (select count(*) from public.memberships) = 1, 'owner B hanya melihat keanggotaan tenant B';
  perform pg_temp.ok('owner B tidak melihat data tenant A');
end $$;
reset role;

-- ===========================================================================
-- Kasir cabang A1
-- ===========================================================================
select set_config('request.jwt.claim.sub', '11111111-0000-0000-0000-000000000002', false);
set role authenticated;
do $$ begin
  assert (select count(*) from public.products) = 1, 'kasir membaca menu tenant';
  begin
    insert into public.products (tenant_id, name, base_price)
    values ('aaaaaaaa-0000-0000-0000-000000000001', 'Menu Kasir', 1000);
    raise exception 'GAGAL: kasir bisa menambah menu';
  exception when insufficient_privilege then
    perform pg_temp.ok('kasir tidak bisa mengubah menu');
  end;
  begin
    update public.outlets set tax_bps = 0;
    -- RLS menyaring baris yang tidak boleh diubah: tidak error, tapi 0 baris.
    assert (select tax_bps from public.outlets where id = 'aaaaaaaa-0000-0000-0001-000000000001') = 1000,
           'kasir berhasil mengubah pajak cabang';
    perform pg_temp.ok('kasir tidak bisa mengubah pengaturan cabang');
  end;
end $$;
reset role;

-- Kasir yang hanya terikat A1 (sebelum diberi A2) melihat 1 cabang: cek lewat user manager A2.
-- ===========================================================================
-- Manager cabang A2
-- ===========================================================================
select set_config('request.jwt.claim.sub', '11111111-0000-0000-0000-000000000003', false);
set role authenticated;
do $$
declare n int;
begin
  assert (select count(*) from public.outlets) = 1, 'manager A2 hanya melihat cabang A2';

  update public.outlets set tax_bps = 1100 where id = 'aaaaaaaa-0000-0000-0001-000000000002';
  get diagnostics n = row_count;
  assert n = 1, 'manager A2 harus bisa mengubah pajak cabangnya';

  update public.outlets set tax_bps = 1100 where id = 'aaaaaaaa-0000-0000-0001-000000000001';
  get diagnostics n = row_count;
  assert n = 0, 'manager A2 tidak boleh mengubah cabang A1';
  perform pg_temp.ok('manager hanya mengatur cabangnya sendiri');

  begin
    insert into public.memberships (tenant_id, user_id, outlet_id, role)
    values ('aaaaaaaa-0000-0000-0000-000000000001', '11111111-0000-0000-0000-000000000002',
            'aaaaaaaa-0000-0000-0001-000000000002', 'manager');
    raise exception 'GAGAL: manager bisa mengangkat manager lain';
  exception when insufficient_privilege or unique_violation then
    perform pg_temp.ok('manager tidak bisa mengangkat manager');
  end;
end $$;
reset role;

-- ===========================================================================
-- Langganan suspended: tidak bisa menambah perangkat walau kuota cukup
-- ===========================================================================
update public.subscriptions set status = 'suspended', max_devices = 5
 where tenant_id = 'aaaaaaaa-0000-0000-0000-000000000001';
select set_config('request.jwt.claim.sub', '11111111-0000-0000-0000-000000000001', false);
set role authenticated;
do $$ begin
  begin
    insert into public.devices (tenant_id, outlet_id, name)
    values ('aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0001-000000000002', 'Tablet Saat Suspended');
    raise exception 'GAGAL: perangkat bisa ditambah saat suspended';
  exception when raise_exception then
    assert sqlerrm = 'subscription_inactive:suspended', 'pesan salah: ' || sqlerrm;
    perform pg_temp.ok('langganan suspended memblokir penambahan perangkat');
  end;
end $$;
reset role;

-- ===========================================================================
-- Pengunjung anonim tidak punya akses apa pun
-- ===========================================================================
select set_config('request.jwt.claim.sub', '', false);
set role anon;
do $$ begin
  begin
    perform 1 from public.products;
    raise exception 'GAGAL: anon bisa membaca produk';
  exception when insufficient_privilege then
    perform pg_temp.ok('anon ditolak');
  end;
end $$;
reset role;

\echo 'SEMUA TES RLS LULUS'
