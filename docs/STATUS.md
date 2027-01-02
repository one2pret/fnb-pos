# Status proyek (per 2 Januari 2027)

Ringkasan untuk sesi baru (Claude Code, Claude web, atau developer): apa yang sudah jalan, apa yang menunggu,
dan apa yang tersisa menuju pilot **18 Januari 2027**. Perbarui file ini lewat PR setiap kali satu fitur selesai.
Lingkup lengkap: [spec/pos-januari.md](spec/pos-januari.md). Aturan kode: [../CLAUDE.md](../CLAUDE.md).
Kronologi, hasil UAT, dan keputusan yang terbuka: [laporan 2 Januari 2027](laporan/2027-01-02-pengerjaan-pos.md).

**Posisi sekarang:** semua PR sudah masuk main (sampai #66, commit `cf73edf`) dan tidak ada PR fitur yang menunggu. APK
terakhir adalah build 79 dari commit itu. UAT di HP sedang berjalan; yang terpenting, uji jualan offline lalu aplikasi ditutup
paksa, belum terlihat hasilnya di server.

## Cara kerja tim

- Satu fitur = satu branch + satu draft PR berlabel `uat` dengan langkah uji. Merge hanya oleh Wawan setelah UAT.
- Fitur kecil diuji di **preview web** (link dari komentar bot di PR). Bluetooth/printer hanya bisa diuji lewat **APK**.
- APK debug: `Actions > APK debug > Run workflow` (pilih branch **main** atau branch PR), atau tag `apk-*`.
  Hasil: pre-release `apk-debug-terbaru`. Pasang di atas aplikasi lama saat HP menulis **Tersinkron**; jangan dicopot.
  Tanpa GitHub: `bash tool/build_apk_local.sh` (lihat `apps/pos/README.md`).
- Repo **publik sejak 31 Des 2026** (menit GitHub Actions gratis). Jangan commit kunci rahasia; nilai server hanya di
  GitHub Secrets atau `.env.apk` lokal.
- Server uji: Supabase **staging** (migrasi dan Edge Function otomatis saat merge ke main) + PowerSync Development
  (`powersync/sync-config.yaml` disalin dan di-deploy manual di dashboard).
- Migrasi baru harus bernomor lebih besar dari semua migrasi di main. Yang terakhir: `20261231000001_open_bills`.

## Sudah jalan (di main)

| Area | Isi | PR |
|---|---|---|
| Fondasi | Skema multi-tenant + RLS, `create_tenant`, skema transaksi, CI (core, RLS, Flutter, Edge Functions), preview web | #10, #11, #13, #22, #27 |
| Perangkat | Login owner, pilih Cabang, daftarkan perangkat (akun perangkat, ADR-0006), lepas perangkat | #29, #31, #34, #36, #53 |
| Sinkron offline | Sync Streams PowerSync, menu, staf, meja, dan bill dari database lokal terenkripsi. Status "Menyambung…", "Offline", dan "belum terkirim" terbaca utuh di HP | #33, #37, #38, #39, #64 |
| Kasir | Login PIN staf (Argon2id), layar order + modifier + varian, tata letak HP, layar PIN aman saat HP diputar | #14, #15, #17, #26, #30, #40, #54, #66 |
| Transaksi | Buka/tutup Shift dan kas, order tunai tersimpan + terkirim, QRIS statis (perlu verifikasi manager), void dan diskon order dengan PIN manager | #42, #43, #44, #57 |
| Owner | Pantau shift, laporan penjualan harian, kelola menu (kategori, produk, varian), kelola staf (tambah, ubah peran, nonaktifkan, PIN) | #44, #45, #51, #54, #55 |
| Usaha baru | Daftar akun owner, usaha, dan Cabang pertama dari layar masuk (paket trial) | #58 |
| Pajak | PB1 + service charge per Cabang tersinkron ke kasir | #49 |
| Meja dan bill | Owner/manager atur meja per Cabang; kasir simpan bill di meja atau dengan nama, tambah pesanan, bayar belakangan. Tutup Shift ditolak selama bill dari Shift itu masih terbuka. Bill tersimpan di server (`open_bills`) dan terlihat di semua tablet Cabang; yang dibatalkan tetap tercatat | #62, #63, #65 |
| Struk | Struk 58 mm (pratinjau, salinan, void); **cetak ke printer thermal Bluetooth** (Menu kasir > Printer struk; mode Teks/Gambar; otomatis setelah bayar; cetak ulang). Diuji Wawan dengan printer "BlueTooth Printer" 58 mm pada 31 Des | #47, #59 |
| Build | APK hanya di checkpoint; skrip build APK lokal | #56, #60 |

Catatan teknis printer: paket `print_bluetooth_thermal` (Bluetooth Classic/SPP, hanya dimuat lewat conditional import
supaya build web jalan), ESC/POS ditulis sendiri di `apps/pos/lib/features/printer/escpos.dart`, isi struk dari
`layoutReceipt` (sama dengan pratinjau). Printer harus sudah dipasangkan di pengaturan Bluetooth HP.

## UAT di HP (APK, 2 Januari 2027)

Rincian per uji ada di [laporan](laporan/2027-01-02-pengerjaan-pos.md#hasil-uat-di-hp-2-januari-2027).

- **Lulus, cocok dengan server:** 1, 2, 3, 4, 10, 11, 14.
- **Dicentang di dokumen UAT, datanya cocok dengan server:** 5, 6, 8, 9, 12, 15.
- **Sebagian:** 7 (diskon). Belum dipastikan PIN salah ditolak dan struk menulis Diskon 10%.
- **Belum:** 13 (tutup shift ditahan), 16 (dua perangkat), **17 dan 18 (offline lalu aplikasi ditutup paksa)**, 19 sampai 25.
- Hasil #64, #65, dan #66 di HP belum dilaporkan.

## Belum dikerjakan (lingkup pilot)

- Split/merge bill. Bill terbuka belum tampil di layar owner (datanya sudah ada di server), dan belum ada cetak tagihan
  sebelum bayar. Batalkan bill / kurangi item belum memakai PIN manager (menunggu keputusan Wawan).
- QRIS dinamis + webhook (menunggu keputusan Xendit/Midtrans, issue #1), split payment, refund.
- Tiket dapur per station + printer dapur (bisa memakai ulang `features/printer`), printer LAN, struk digital.
- Harga per Cabang dan modifier dari aplikasi (kasir sudah membaca keduanya, layar atur belum).
- Kas masuk/keluar di tengah Shift (tabel `cash_movements` sudah ada, layarnya belum).
- Tombol "Kelola sebagai Owner / Manager" di layar "Shift kasir lain masih terbuka" (usulan dari UAT).
- Bahan, resep, pengurangan stok dasar.
- Dashboard owner (`apps/dashboard` masih kosong) dan pembatas kuota langganan di semua layar.
- Layar KDS (opsional, hanya bila sempat).

## Perlu diingat sebelum pilot

- Supabase staging: "Confirm email" perlu mati selama UAT pendaftaran usaha (uji 22; keadaannya belum dipastikan). Sebelum
  publik pasang SMTP sendiri dan perbaiki Site URL (terakhir tercatat `localhost:3000`).
- Server produksi belum disiapkan. Paket gratis PowerSync berhenti setelah 7 hari tanpa aktivitas.
- Di staging masih ada dua shift uji yang terbuka (24 dan 25 Des) dan dua pembayaran QRIS belum diverifikasi (data uji,
  dicek 2 Jan).
- Issue terbuka: #1 administrasi (akun, Play Console, payment gateway, outlet pilot), #7 menu offline, #9 uji mockup
  dengan kasir pilot.
