# Setiap perangkat punya akun Supabase Auth sendiri

Status: proposed (2026-12-03)

Tablet kasir/KDS harus menyinkronkan menu, harga Cabang, dan hash PIN kasir lewat PowerSync, lalu mengunggah order — berjam-jam, sering tanpa owner di tempat. PowerSync memverifikasi JWT Supabase Auth dan memakai `auth.user_id()` di Sync Streams untuk menentukan data apa yang dikirim ke klien. Jadi perangkat butuh identitas yang login ke Supabase Auth. Pertanyaannya (spec, "Pertanyaan terbuka" pertama): identitas siapa?

Keputusan: **setiap perangkat terdaftar mendapat akun Supabase Auth khusus perangkat**, dibuat server saat owner/manager mendaftarkannya. Identitas perangkat dibaca dari tabel `devices`, bukan dari `memberships`.

## Cara kerja

1. Owner/manager login di tablet, pilih Cabang, isi nama + mode (layar dari #6).
2. Aplikasi memanggil Edge Function `register-device` dengan JWT owner/manager. Function:
   - memasukkan baris `devices` **memakai JWT pemanggil**, jadi RLS (hanya owner/manager Cabang itu) dan trigger kuota perangkat tetap yang menjaga;
   - membuat user Auth untuk perangkat (email sintetis `device-<device_id>@devices.invalid`, password acak 32 byte, `email_confirm = true`, `app_metadata.kind = 'device'`) memakai secret key yang **hanya ada di Edge Function**;
   - mengisi kolom baru `devices.auth_user_id`;
   - mengembalikan email + password perangkat **satu kali**.
3. Tablet menyimpan kredensial itu terenkripsi (`flutter_secure_storage`), logout owner, lalu login sebagai perangkat. Sesi diperpanjang otomatis lewat refresh token; bila sesi hilang, tablet login ulang dengan kredensial tersimpan tanpa owner.
4. RLS dan Sync Streams mengenali perangkat lewat `devices.auth_user_id = auth.uid()` dan `is_active`:
   - baca: menu tenant, `outlet_prices` **Cabang perangkat itu saja**, kasir + `pin_hash` Cabang itu;
   - tulis: order/pembayaran/shift untuk Cabang itu saja (hak setara kasir, tidak bisa mengubah menu/harga/pengaturan).
5. `created_by` di transaksi = akun perangkat; kasir yang bertugas tetap tercatat di `cashier_id` (dari login PIN).
6. Mencabut perangkat (hilang/dicuri): set `devices.is_active = false` → RLS dan sync langsung menolak; akun Auth-nya di-ban oleh function/dashboard.

## Considered Options

- **Perangkat tetap login sebagai owner/manager yang mendaftarkannya.** Paling sederhana, tapi kasir yang memegang tablet ikut punya hak owner lewat API (ubah harga, lihat semua Cabang); ganti password owner = semua tablet logout; `created_by` menyesatkan. Ditolak — dan #6 sudah sengaja logout owner setelah pendaftaran.
- **Perangkat sebagai `memberships` role cashier/kitchen.** RLS yang ada langsung berlaku, tapi akun perangkat ikut terhitung kuota *user* (trial: 3) dan muncul di daftar karyawan. Ditolak; perangkat sudah punya tabel dan kuota sendiri.
- **JWT kustom ditandatangani kunci sendiri + endpoint JWKS.** Didukung PowerSync, tapi kita harus mengelola kunci, rotasi, dan refresh token sendiri — yang sudah disediakan Supabase Auth.
- **Anonymous sign-in Supabase.** Harus diaktifkan untuk seluruh project (siapa pun dengan publishable key bisa membuat user anonim) dan sesi tidak bisa dipulihkan bila storage hilang.

## Consequences

- Setiap perangkat = 1 user Auth (MAU). Untuk skala pilot jauh di bawah batas paket gratis.
- Butuh migrasi: kolom `devices.auth_user_id`, fungsi `app.current_device()`, kebijakan RLS jalur perangkat + tes isolasi di `supabase/tests/` (ADR-0004).
- Butuh Edge Function `register-device` + workflow deploy. Secret key hanya di environment Edge Function (CLAUDE.md aturan 6).
- Alur #6 berubah: aplikasi tidak lagi `insert` ke `devices` langsung, tapi memanggil `register-device`.
- Sync Streams PowerSync ditulis berdasarkan `devices.auth_user_id`, bukan `memberships`.
