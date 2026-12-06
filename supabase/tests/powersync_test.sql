-- Publication PowerSync: hanya schema public, tidak pernah schema auth.
do $$
declare n int;
begin
  select count(*) into n from pg_publication_tables where pubname = 'powersync' and schemaname = 'auth';
  if n <> 0 then raise exception 'GAGAL: % tabel auth ikut publication powersync', n; end if;
  raise notice 'ok  - tabel auth (hash password, sesi) tidak direplikasi ke PowerSync';

  select count(*) into n from pg_publication_tables
   where pubname = 'powersync' and schemaname = 'public' and tablename in ('outlet_prices', 'products', 'memberships', 'devices');
  if n <> 4 then raise exception 'GAGAL: tabel master belum lengkap di publication (% dari 4)', n; end if;
  raise notice 'ok  - tabel master public ikut publication';

  if exists (select 1 from pg_roles where rolname = 'powersync_role' and rolcanlogin) then
    raise exception 'GAGAL: migrasi tidak boleh membuat powersync_role bisa login (password di luar repo)';
  end if;
  raise notice 'ok  - powersync_role dibuat tanpa login/password';

  if not has_table_privilege('powersync_role', 'public.outlet_prices', 'select') then
    raise exception 'GAGAL: powersync_role tidak bisa membaca public.outlet_prices';
  end if;
  raise notice 'ok  - powersync_role bisa membaca tabel public';
  raise notice 'SEMUA TES POWERSYNC LULUS';
end $$;
