# apps/pos — aplikasi kasir + mode KDS (Flutter)

Belum di-generate. Buat di laptop (Flutter stable terbaru):

```bash
cd apps/pos
flutter create . --org id.namapt --project-name fnb_pos --platforms android
```

Lalu:

1. `android/app/build.gradle.kts`: set `targetSdk = 36` (wajib Google Play sejak 31 Agustus 2026).
2. `pubspec.yaml`, tambahkan:
   ```yaml
   dependencies:
     flutter_bloc: any        # kunci versi saat menambahkan
     supabase_flutter: any
     powersync_sqlcipher: any # SQLite terenkripsi + sinkronisasi
     fnb_core:
       path: ../../packages/core
   dev_dependencies:
     bloc_test: any
     mocktail: any
   ```
   Jalankan `flutter pub add` untuk tiap paket agar versi terkunci otomatis.
3. Struktur:
   ```
   lib/
     app/            routing, tema, injeksi dependensi
     features/
       device_registration/  (bloc/, data/, view/)
       menu/
       order/
       payment/
       shift/
     shared/         widget & util lintas fitur
   ```
4. Satu package untuk POS dan KDS; mode dipilih dari kolom `devices.mode`.

Printer ESC/POS: evaluasi 2–3 paket Bluetooth/LAN di minggu 3 dengan printer yang benar-benar ada di outlet pilot.
