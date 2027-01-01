# Status proyek (per 31 Desember 2026)

Ringkasan untuk sesi baru (Claude Code, Claude web, atau developer): apa yang sudah jalan, apa yang menunggu,
dan apa yang tersisa menuju pilot **18 Januari 2027**. Perbarui file ini lewat PR setiap kali satu fitur selesai.
Lingkup lengkap: [spec/pos-januari.md](spec/pos-januari.md). Aturan kode: [../CLAUDE.md](../CLAUDE.md).

## Cara kerja tim

- Satu fitur = satu branch + satu draft PR berlabel `uat` dengan langkah uji. Merge hanya oleh Wawan setelah UAT.
- Fitur kecil diuji di **preview web** (link dari komentar bot di PR). Bluetooth/printer hanya bisa diuji lewat **APK**.
- APK debug: `Actions > APK debug > Run workflow` (pilih branch **main** atau branch PR), atau tag `apk-*`.
  Hasil: pre-release `apk-debug-terbaru`. Tanpa GitHub: `bash tool/build_apk_local.sh` (lihat `apps/pos/README.md`).
- Repo **publik sejak 31 Des 2026** (menit GitHub Actions gratis). Jangan commit kunci rahasia; nilai server hanya di
  GitHub Secrets atau `.env.apk` lokal.
- Server uji: Supabase **staging** (migrasi otomatis saat merge ke main) + PowerSync.

## Sudah jalan (di main)

| Area | Isi | PR |
|---|---|---|
| Fondasi | Skema multi-tenant + RLS, `create_tenant`, skema transaksi, CI (core, RLS, Flutter, Edge Functions), preview web | #10, #11, #13, #22, #27 |
| Perangkat | Login owner, pilih Cabang, daftarkan perangkat (akun perangkat, ADR-0006), lepas perangkat | #29, #31, #34, #36, #53 |
| Sinkron offline | Sync Streams PowerSync, menu dan staf dari database lokal terenkripsi | #33, #37, #38, #39 |
| Kasir | Login PIN staf (Argon2id), layar order + modifier + varian, tata letak HP | #14, #15, #17, #26, #30, #40 |
| Transaksi | Buka/tutup Shift dan kas, order tunai tersimpan + terkirim, QRIS statis (perlu verifikasi manager), void dan diskon order dengan PIN manager | #42, #43, #44, #57 |
| Owner | Pantau shift, laporan penjualan harian, kelola menu (kategori, produk, varian) | #44, #45, #51, #54 |
| Pajak | PB1 + service charge per Cabang tersinkron ke kasir | #49 |
| Struk | Struk 58 mm (pratinjau, salinan, void); **cetak ke printer thermal Bluetooth** (Menu kasir > Printer struk; mode Teks/Gambar; otomatis setelah bayar; cetak ulang). Diuji Wawan dengan printer "BlueTooth Printer" 58 mm pada 31 Des | #47, #59 |
| Build | APK hanya di checkpoint; skrip build APK lokal | #56, #60 |

Catatan teknis printer: paket `print_bluetooth_thermal` (Bluetooth Classic/SPP, hanya dimuat lewat conditional import
supaya build web jalan), ESC/POS ditulis sendiri di `apps/pos/lib/features/printer/escpos.dart`, isi struk dari
`layoutReceipt` (sama dengan pratinjau). Printer harus sudah dipasangkan di pengaturan Bluetooth HP.

## Menunggu UAT + merge

- **Meja dan simpan bill** (branch `feat/meja-simpan-bill`, tanpa migrasi): owner/manager mengatur meja per Cabang
  (Owner / Manager > Meja); kasir menyimpan bill di meja atau dengan nama pelanggan, membukanya lagi untuk menambah
  pesanan, lalu membayarnya. Bill tersimpan di tablet itu sampai dibayar (tabel lokal `open_bills`), lalu dikirim
  sebagai Order lunas biasa dengan `dining_table_id`. Tutup Shift ditolak selama ada bill terbuka.
  **Perlu deploy Sync Streams** (`powersync/sync-config.yaml`, tambah `table_areas` + `dining_tables`) di dashboard
  PowerSync supaya meja muncul di tablet; tanpa itu bill tetap bisa disimpan dengan nama.

- **#55 Kelola staf** (tambah, ubah peran, nonaktifkan; Edge Function `add-staff`, migrasi `20261228000001`).
- **#58 Pendaftaran usaha baru** dari layar login (tanpa migrasi).
- Keduanya tidak bentrok satu sama lain maupun dengan main per 31 Des.

## Belum dikerjakan (lingkup pilot)

- Split/merge bill (meja dan simpan bill sudah ada di PR, lihat di atas). Bill terbuka belum terlihat di perangkat
  lain atau di layar owner, dan belum ada cetak tagihan sebelum bayar.
- QRIS dinamis + webhook (menunggu keputusan Xendit/Midtrans, issue #1), split payment, refund.
- Tiket dapur per station + printer dapur (bisa memakai ulang `features/printer`), printer LAN, struk digital.
- Harga per Cabang dari aplikasi (kasir sudah membaca `outlet_prices`, layar atur belum).
- Bahan, resep, pengurangan stok dasar.
- Dashboard owner (`apps/dashboard` masih kosong) dan pembatas kuota langganan di semua layar.
- Layar KDS (opsional, hanya bila sempat).

## Perlu diingat sebelum pilot

- Supabase staging: "Confirm email" dimatikan untuk UAT; sebelum publik pasang SMTP sendiri dan perbaiki Site URL
  (masih `localhost:3000`).
- Di staging masih ada shift uji yang terbuka dan satu pembayaran QRIS belum diverifikasi (data uji, 28 Des).
- Issue terbuka: #1 administrasi (akun, Play Console, payment gateway, outlet pilot), #7 menu offline, #9 uji mockup
  dengan kasir pilot.
