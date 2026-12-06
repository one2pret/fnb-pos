-- User database + publication untuk PowerSync (ADR-0001).
--
-- PowerSync membaca perubahan data lewat logical replication. Sengaja TIDAK memakai
-- "FOR ALL TABLES" seperti contoh di dokumentasi PowerSync: itu ikut mereplikasi
-- tabel schema auth (hash password, token sesi). Yang dibagikan hanya schema public.
-- Data mana yang sampai ke tiap perangkat diatur Sync Streams (ADR-0006), bukan di sini.
--
-- Password TIDAK ditulis di repo. Role dibuat NOLOGIN; owner mengaktifkannya sekali
-- di SQL Editor Supabase:
--   alter role powersync_role with login password '<password kuat>';
-- lalu password yang sama diisi di dashboard PowerSync.

do $$
begin
  if not exists (select 1 from pg_roles where rolname = 'powersync_role') then
    create role powersync_role with nologin replication bypassrls;
  end if;
end $$;

grant usage on schema public to powersync_role;
grant select on all tables in schema public to powersync_role;
-- Tabel yang dibuat migrasi berikutnya (oleh role yang sama) otomatis ikut terbaca.
alter default privileges in schema public grant select on tables to powersync_role;

-- Nama publication wajib "powersync". Tabel baru di schema public otomatis ikut.
do $$
begin
  if not exists (select 1 from pg_publication where pubname = 'powersync') then
    create publication powersync for tables in schema public;
  end if;
end $$;
