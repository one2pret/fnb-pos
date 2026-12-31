# apps/pos — aplikasi kasir + mode KDS (Flutter)

Sudah ada: layar **login PIN kasir** (BLoC/Cubit) dengan data contoh, plus tes unit dan tes widget. CI menjalankan `flutter analyze` dan `flutter test` di setiap PR.

```bash
cd apps/pos
flutter pub get
flutter test
```

## Menjalankan di tablet/emulator (sekali di laptop)

Folder platform Android belum di-commit. Buat sekali:

```bash
cd apps/pos
flutter create . --org id.namapt --project-name fnb_pos --platforms android
```

Lalu di `android/app/build.gradle.kts` set `targetSdk = 36` (wajib Google Play sejak 31 Agustus 2026), commit folder `android/`, dan jalankan `flutter run`.

Data contoh di `lib/main.dart`: Rina (PIN 1234), Dimas (5678), Sari (0000).

## Build APK di laptop sendiri (tanpa menit GitHub Actions)

Sama dengan workflow APK debug, tapi jalan di Mac/Linux sendiri: gratis, tanpa kuota, dan bisa dipakai
saat GitHub Actions tidak bisa jalan.

```bash
cp tool/env.apk.example .env.apk   # sekali, lalu isi URL dan publishable key staging
bash tool/build_apk_local.sh       # hasil: build-local/fnb-pos-debug.apk
bash tool/build_apk_local.sh --install   # sekalian pasang ke HP lewat USB
```

Butuh Flutter dan Android Studio (`flutter doctor` hijau untuk Android). APK memakai kunci debug bersama
yang sama dengan CI, jadi bisa menimpa APK dari GitHub tanpa menghapus data; kunci di `~/.android` tidak diubah.

## Terhubung ke Supabase (login owner)

Tanpa konfigurasi, aplikasi jalan dalam **mode demo** (langsung ke login PIN). Untuk login owner
dengan email lalu melihat daftar Cabang, isi alamat project dan **publishable key** saat build/run:

```bash
flutter run --dart-define=SUPABASE_URL=https://<ref>.supabase.co \
            --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_...
```

Workflow preview web dan APK mengisi ini otomatis dari secret repo. Jangan pernah memakai
secret key (`sb_secret_...`) di aplikasi; `SupabaseConfig` menolaknya.

## Struktur

```
lib/
  app/                  akar aplikasi, tema
  features/
    pin_login/          cubit + halaman + antarmuka sumber data
test/                   tes unit (cubit) dan tes widget (halaman)
```

Setiap fitur punya antarmuka sumber data (`CashierDirectory`, `PinVerifier`) dengan implementasi di memori untuk tes. Implementasi nyata (SQLite/PowerSync) menyusul tanpa mengubah layar.
