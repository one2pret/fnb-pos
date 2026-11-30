# 06: Menu Cabang tetap tampil saat offline (demo Jumat)

**What to build:** aturan sync PowerSync mengirim menu tenant dan harga Cabang ke Perangkat; layar menu membaca dari SQLite lokal, termasuk Varian dan Modifier, dengan harga dihitung lewat `packages/core`.

**Blocked by:** 05

**Status:** ready-for-agent

- [ ] Menu tampil, WiFi dimatikan, aplikasi ditutup dan dibuka lagi → menu tetap tampil
- [ ] Perubahan harga di dashboard/SQL muncul di tablet setelah online tanpa restart
- [ ] Perangkat Cabang lain tenant yang sama tidak menerima `outlet_prices` Cabang ini
- [ ] Indikator "terakhir sinkron" tampil di layar
