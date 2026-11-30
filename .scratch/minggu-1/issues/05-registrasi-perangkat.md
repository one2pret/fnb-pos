# 05: Tablet terdaftar ke satu Cabang

**What to build:** setelah login, owner/manager memilih Cabang dan mode (kasir/KDS); tablet tercatat sebagai Perangkat dan ID-nya tersimpan aman di tablet. Kuota perangkat penuh menampilkan pesan "upgrade paket".

**Blocked by:** 03, 04

**Status:** ready-for-agent

- [ ] Perangkat baru muncul di tabel `devices` dengan `outlet_id` yang dipilih
- [ ] Error `quota_exceeded:devices` dan `subscription_inactive:*` dipetakan ke pesan Indonesia
- [ ] Buka ulang aplikasi → langsung masuk ke Cabang terdaftar tanpa memilih lagi
