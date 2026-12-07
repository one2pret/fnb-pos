# PowerSync

- `sync-config.yaml` — Sync Streams. File ini sumber kebenaran; dashboard PowerSync harus sama isinya.
- Koneksi database: user `powersync_role` (migrasi `20261203000001_powersync_replication.sql`),
  password diisi manual di Supabase, tidak ada di repo.
- Client Auth: Supabase Auth (JWKS), bukan kunci di aplikasi.

## Mengubah aturan sinkron
1. Ubah `sync-config.yaml` lewat PR (sesuaikan juga RLS jalur perangkat bila aturannya berubah).
2. Setelah merge, salin isinya ke dashboard PowerSync → Sync Streams → **Validate** → **Deploy**,
   di instance Development dulu, lalu Production.
