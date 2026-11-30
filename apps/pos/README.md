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

## Struktur

```
lib/
  app/                  akar aplikasi, tema
  features/
    pin_login/          cubit + halaman + antarmuka sumber data
test/                   tes unit (cubit) dan tes widget (halaman)
```

Setiap fitur punya antarmuka sumber data (`CashierDirectory`, `PinVerifier`) dengan implementasi di memori untuk tes. Implementasi nyata (SQLite/PowerSync) menyusul tanpa mengubah layar.
