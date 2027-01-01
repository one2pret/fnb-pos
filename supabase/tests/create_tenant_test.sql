-- Tes pendaftaran tenant (#4). Seam: public.create_tenant(nama usaha, nama cabang pertama),
-- dipanggil sebagai user yang sudah login (authenticated), bukan sebagai superuser.
\set ON_ERROR_STOP on
\set QUIET on

insert into auth.users (id, email) values
  ('33333333-0000-0000-0000-000000000001', 'pemilik.baru@example.com'),
  ('33333333-0000-0000-0000-000000000002', 'orang.lain@example.com');

create or replace function pg_temp.ok(msg text) returns void language plpgsql as $$
begin raise notice 'ok  - %', msg; end $$;

-- ---------------------------------------------------------------------------
-- Tanpa login: ditolak
-- ---------------------------------------------------------------------------
select set_config('request.jwt.claim.sub', '', false);
set role authenticated;
do $$ begin
  begin
    perform public.create_tenant('Warung Tanpa Login', 'Pusat');
    raise exception 'GAGAL: create_tenant jalan tanpa login';
  exception when raise_exception then
    assert sqlerrm = 'not_authenticated', 'pesan salah: ' || sqlerrm;
    perform pg_temp.ok('pendaftaran tanpa login ditolak');
  end;
end $$;
reset role;

-- ---------------------------------------------------------------------------
-- User login mendaftarkan usaha pertamanya
-- ---------------------------------------------------------------------------
select set_config('request.jwt.claim.sub', '33333333-0000-0000-0000-000000000001', false);
set role authenticated;
do $$
declare
  t uuid;
  s public.subscriptions;
begin
  t := public.create_tenant('Bakso Pak Kumis', 'Cabang Cihampelas');

  assert (select name from public.tenants where id = t) = 'Bakso Pak Kumis', 'tenant tidak terbaca pemiliknya';
  assert (select count(*) from public.outlets where tenant_id = t) = 1, 'harus ada tepat 1 cabang';
  assert (select name from public.outlets where tenant_id = t) = 'Cabang Cihampelas', 'nama cabang salah';
  assert exists (select 1 from public.memberships
                 where tenant_id = t and user_id = auth.uid() and role = 'owner' and outlet_id is null),
         'pendaftar harus jadi owner seluruh tenant';
  assert exists (select 1 from public.tenant_settings where tenant_id = t), 'tenant_settings tidak dibuat';

  select * into s from public.subscriptions where tenant_id = t;
  assert s.status = 'trial', 'langganan baru harus trial';
  assert (s.max_outlets, s.max_users, s.max_devices) = (1, 3, 1), 'kuota trial harus 1 cabang, 3 user, 1 perangkat';
  perform pg_temp.ok('tenant, langganan trial, cabang, dan owner terbentuk sekaligus');

  -- Owner bisa langsung memakai tenant barunya (RLS mengenali keanggotaannya).
  insert into public.categories (tenant_id, name) values (t, 'Bakso');
  perform pg_temp.ok('owner baru langsung bisa mengisi menu');
end $$;

do $$
declare before_count int;
begin
  select count(*) into before_count from public.tenants;
  begin
    perform public.create_tenant('Usaha Setengah Jadi', '   ');
    raise exception 'GAGAL: nama cabang kosong diterima';
  exception when check_violation then
    null;
  end;
  assert (select count(*) from public.tenants) = before_count, 'tenant setengah jadi tertinggal';
  perform pg_temp.ok('gagal di tengah tidak meninggalkan data setengah jadi');
end $$;

do $$
declare t2 uuid;
begin
  t2 := public.create_tenant('Bakso Pak Kumis Franchise', 'Cabang Dago');
  assert (select count(*) from public.memberships where user_id = auth.uid() and role = 'owner') = 2,
         'user yang sama harus bisa memiliki dua tenant';
  perform pg_temp.ok('satu user bisa menjadi owner dua tenant');
end $$;
reset role;

-- ---------------------------------------------------------------------------
-- Alur layar "Daftar usaha baru": owner baru menyimpan namanya di profiles (upsert milik sendiri),
-- lalu create_tenant. Urutan dan hak akses ini yang dipakai aplikasi.
-- ---------------------------------------------------------------------------
insert into auth.users (id, email) values ('33333333-0000-0000-0000-000000000003', 'daftar.dari.aplikasi@example.com');
select set_config('request.jwt.claim.sub', '33333333-0000-0000-0000-000000000003', false);
set role authenticated;
do $$
declare t uuid;
begin
  insert into public.profiles (user_id, full_name) values (auth.uid(), 'Kumis')
    on conflict (user_id) do update set full_name = excluded.full_name;
  -- Diulang (mis. tombol ditekan lagi setelah sinyal putus) tetap aman.
  insert into public.profiles (user_id, full_name) values (auth.uid(), 'Pak Kumis')
    on conflict (user_id) do update set full_name = excluded.full_name;
  t := public.create_tenant('Bakso Dari Aplikasi', 'Pusat');
  assert (select full_name from public.profiles where user_id = auth.uid()) = 'Pak Kumis', 'nama owner tidak tersimpan';
  assert (select count(*) from public.outlets where tenant_id = t) = 1, 'cabang pertama tidak terbentuk';
  perform pg_temp.ok('owner baru dari aplikasi: simpan nama lalu daftar usaha');
end $$;
do $$ begin
  begin
    insert into public.profiles (user_id, full_name) values ('33333333-0000-0000-0000-000000000002', 'Menyamar');
    raise exception 'GAGAL: bisa menulis profil orang lain';
  exception when insufficient_privilege then
    perform pg_temp.ok('tidak bisa menulis profil orang lain');
  end;
end $$;
reset role;

-- ---------------------------------------------------------------------------
-- User lain tidak melihat tenant tersebut
-- ---------------------------------------------------------------------------
select set_config('request.jwt.claim.sub', '33333333-0000-0000-0000-000000000002', false);
set role authenticated;
do $$ begin
  assert not exists (select 1 from public.tenants where name like 'Bakso Pak Kumis%'),
         'tenant orang lain bocor';
  perform pg_temp.ok('tenant baru tidak terlihat oleh user lain');
end $$;
reset role;

\echo 'SEMUA TES CREATE_TENANT LULUS'
