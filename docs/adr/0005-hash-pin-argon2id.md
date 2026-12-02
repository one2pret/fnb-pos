# Hash PIN kasir dengan Argon2id, diverifikasi offline di Dart

Status: accepted (2026-12-01)

PIN kasir (4-6 digit) disimpan sebagai hash di `memberships.pin_hash`, disinkron ke tablet lewat PowerSync supaya login tetap jalan saat outlet tanpa internet (#7, #8). Tablet harus bisa memverifikasi PIN tanpa memanggil server. Itu menyingkirkan bcrypt (umumnya lewat binding native, menyulitkan build web/Android sekaligus) dan mendorong ke algoritma yang tersedia murni di Dart untuk semua target: Android, dan web (dipakai untuk preview UAT).

Pilihan: **Argon2id** lewat `package:cryptography` (implementasi murni Dart, RFC 9106, jalan di VM/Android/web tanpa native plugin). Parameter mengikuti rekomendasi OWASP untuk Argon2id: `memory=19456` KiB (~19 MiB), `iterations=2`, `parallelism=1`, `hashLength=32`. Di tablet modern ini berjalan di bawah 500ms — cukup cepat untuk dipakai berkali-kali sehari oleh kasir, cukup berat untuk membuat tebak-paksa offline tidak murah meski ruang PIN kecil.

Format penyimpanan string tunggal (mirip PHC string) supaya parameter bisa dinaikkan nanti tanpa merusak hash lama:

```
argon2id$m=19456,t=2,p=1$<salt base64>$<hash base64>
```

Pembuatan hash (saat owner mengatur PIN) terjadi di Edge Function, bukan di tablet — konsisten dengan aturan #6 di `CLAUDE.md` (device tidak pernah menyentuh rahasia/penciptaan kredensial). Tablet hanya **memverifikasi**, mem-parsing parameter dari string yang tersimpan, menurunkan ulang hash dengan PIN yang diketik, lalu membandingkan secara constant-time.

## Consequences

- `apps/pos` menambah dependensi `cryptography` (murni Dart, tanpa plugin native — aman untuk target web dan Android).
- Edge Function pembuat/pengubah PIN wajib menghasilkan string dengan format yang sama persis (didokumentasikan di sini, dites lewat `pin_hash_test.dart` sebagai referensi format).
- Menaikkan parameter nanti tidak memaksa migrasi semua hash lama — parameter dibaca dari string, bukan dihardcode di kedua sisi.
- PIN tetap berentropi rendah; pertahanan utama tetap limit 5x gagal → kunci 5 menit yang sudah ada di `PinLoginCubit`, bukan kerasnya hash semata.
