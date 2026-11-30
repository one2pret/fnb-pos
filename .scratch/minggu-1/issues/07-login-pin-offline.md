# 07: Kasir masuk dengan PIN saat offline

**What to build:** manager mengatur PIN kasir; PIN disimpan sebagai hash di Keanggotaan dan ikut tersinkron, sehingga kasir bisa masuk dengan PIN di Perangkat walau offline. Salah 5 kali → terkunci 5 menit.

**Blocked by:** 06; keputusan algoritma hash (spec, pertanyaan terbuka)

**Status:** needs-info

- [ ] PIN tidak pernah tersimpan dalam bentuk asli di mana pun
- [ ] Kasir hanya bisa masuk di Perangkat milik Cabang tempat ia terdaftar
- [ ] Tes unit untuk verifikasi PIN dan penguncian
