# 03: Owner baru bisa mendaftarkan usahanya

**What to build:** Edge Function `create-tenant` menerima nama usaha dan nama Cabang pertama dari user yang sudah login, lalu membuat Tenant, Langganan trial (kuota 1 cabang, 3 user, 1 perangkat), `tenant_settings`, Cabang pertama, dan Keanggotaan owner dalam satu transaksi.

**Blocked by:** 02

**Status:** ready-for-agent

- [ ] Dipanggil tanpa login → 401
- [ ] User yang sudah owner tenant lain tetap bisa membuat tenant baru (punya dua Keanggotaan)
- [ ] Gagal di tengah → tidak ada data setengah jadi
- [ ] Tes integrasi dengan Supabase lokal (`supabase start`)
