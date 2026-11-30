# Multi-tenant dengan satu database dan Row Level Security

Status: accepted (2026-11-30)

Semua tenant berbagi satu database Postgres; pemisahnya adalah kolom `tenant_id` di setiap tabel bisnis dan kebijakan RLS yang memeriksa keanggotaan user. Database per tenant terlalu mahal dioperasikan oleh tim 3 orang, dan PowerSync perlu satu sumber replikasi.

## Consequences

- Tabel baru tanpa RLS + tes isolasi = tidak boleh di-merge.
- Fungsi pembantu `app.is_tenant_member()` / `app.has_outlet_role()` bersifat `security definer` dan jadi satu-satunya tempat logika akses; kebijakan tabel memanggilnya.
- Kuota Langganan (cabang, user, perangkat) ditegakkan oleh trigger di database, bukan hanya di aplikasi.
