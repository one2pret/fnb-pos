# apps/dashboard — dashboard owner/manager (Flutter Web)

Dibuat setelah apps/pos berjalan (minggu 6 di timeline):

```bash
cd apps/dashboard
flutter create . --org id.namapt --project-name fnb_dashboard --platforms web
```

Hanya berbicara ke Supabase (Auth + Postgres dengan RLS). Logika hitung memakai `packages/core` yang sama.
Bisa diganti Next.js nanti tanpa menyentuh POS (lihat ADR-0001).
