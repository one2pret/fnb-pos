# 02: Skema fondasi aktif di Supabase staging

**What to build:** migrasi `20261130000001_init.sql` terpasang di proyek Supabase staging dan tes RLS lulus di laptop.

**Blocked by:** None (can start immediately; butuh akun dari 00 untuk bagian Supabase)

**Status:** ready-for-human

- [ ] `bash supabase/tests/run_local.sh` lulus di laptop (Postgres 16 via Docker)
- [ ] `supabase link` + `supabase db push` ke staging berhasil
- [ ] Logical replication / publication untuk PowerSync diaktifkan di staging
