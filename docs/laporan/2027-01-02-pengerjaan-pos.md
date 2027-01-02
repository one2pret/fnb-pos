# Laporan pengerjaan POS FnB (30 November 2026 sampai 2 Januari 2027)

Catatan apa yang sudah dikerjakan, diuji, dan diputuskan, untuk Wawan dan untuk sesi Claude Code atau Claude web
berikutnya. Ditulis 2 Januari 2027 pukul 21.45 WIB dari riwayat PR, data di Supabase staging (hanya dibaca), dan dokumen
"UAT dan demo APK POS FnB". Laporan ini potret satu waktu dan tidak diperbarui lagi. Keadaan terbaru selalu ada di
[../STATUS.md](../STATUS.md).

## Ringkasan

- **Alur kasir inti sudah jalan di HP.** Buka shift, order, bayar tunai dan QRIS statis, diskon, void, meja dan bill, cetak
  struk Bluetooth, sampai tutup shift sudah ada di main dan di APK build 79.
- **Syarat "0 transaksi hilang" belum terbukti penuh.** Satu order offline sudah lulus, tetapi jualan offline lalu aplikasi
  ditutup paksa (uji 17 dan 18) belum terlihat di server. Itu uji terpenting berikutnya.
- **Pilot 18 Januari 2027 tinggal 16 hari.** Tiket dapur, QRIS dinamis, stok dan resep, split bill, dan dashboard owner
  belum dikerjakan. Perlu diputuskan mana yang wajib ada pada hari pertama pilot.

Syarat lulus pilot menurut [spesifikasi](../spec/pos-januari.md): 2 minggu tanpa kasir manual dan 0 transaksi hilang, di
1 sampai 3 outlet.

## Fitur yang sudah selesai

Semua PR di bawah sudah di-merge ke main. Sampai laporan ini ditulis ada 47 PR yang masuk dan tidak ada PR lain yang terbuka.

| Area | Yang bisa dilakukan sekarang | PR |
|---|---|---|
| Fondasi | Database multi-tenant dengan RLS, tabel transaksi, tes otomatis di setiap PR, preview web, migrasi staging otomatis | #10, #11, #13, #22, #27, #28 |
| Perangkat | Owner masuk dengan email, memilih Cabang, mendaftarkan dan melepas perangkat | #29, #31, #32, #34, #35, #36, #53 |
| Offline | Menu, staf, meja, dan transaksi tersimpan di database lokal terenkripsi, lalu dikirim saat tersambung | #33, #37, #38, #39, #42 |
| Kasir | Masuk dengan PIN, order dengan modifier dan varian, dine-in atau takeaway, tata letak HP | #14, #15, #17, #24, #25, #26, #30, #40, #41, #54 |
| Shift dan kas | Buka dan tutup shift, hitung laci dulu baru melihat angka sistem, selisih wajib diberi alasan | #42, #43 |
| Pembayaran | Tunai dengan kembalian, QRIS statis yang dicek manager | #42, #44 |
| Persetujuan manager | Void dan diskon order memakai alasan dan PIN manager, juga saat offline | #44, #57 |
| Pajak | PB1 dan service charge per Cabang ikut tersinkron ke kasir | #49 |
| Struk | Struk 58 mm, salinan, cetak ke printer Bluetooth (mode teks atau gambar) | #47, #59 |
| Owner / Manager | Pantau shift, laporan harian, kelola menu, kelola staf, kelola meja | #44, #45, #51, #54, #55, #62 |
| Meja dan bill | Simpan bill di meja atau dengan nama, tambah pesanan, bayar belakangan, terlihat di semua tablet Cabang | #62, #63 |
| Usaha baru | Owner mendaftarkan usaha dan Cabang pertama langsung dari layar masuk | #58 |
| Perbaikan dari UAT | Status sinkron terbaca di HP, Simpan bill lebih jelas, layar PIN aman diputar | #64, #65, #66 |
| Build dan catatan | APK hanya dibuat saat diminta, skrip build di laptop, peta progres, catatan status | #20, #56, #60, #61 |

## Kronologi

Waktu dalam WIB.

| Tanggal | Yang terjadi |
|---|---|
| 30 Nov sampai 2 Des | Skema database, tes otomatis, preview web, kerangka aplikasi, layar PIN dan order, login owner |
| 3 sampai 12 Des | Akun khusus perangkat (ADR-0006), sinkron PowerSync, menu dari database lokal, PIN staf sungguhan |
| 21 Des | Posisi proyek diperiksa terhadap target. PIN staf (#40) masuk main |
| 23 Des | Order, bayar tunai, dan shift mulai benar-benar tersimpan dan terkirim (#42) |
| 24 Des | UAT menemukan kas shift salah hitung setelah pembayaran terkirim, lalu diperbaiki (#43). QRIS statis, void, dan pantau shift masuk (#44, #45) |
| 25 Des | Struk, pajak tersinkron, laporan harian, dan lepas perangkat masuk pagi hari (#47, #49, #51, #53). Kelola menu dan varian (#54), APK hanya saat diminta (#56), dan diskon (#57) menyusul |
| 28 Des | Nomor migrasi kelola staf (#55) lebih tua dari migrasi diskon yang sudah ada di staging, jadi diganti menjadi `20261228000001` sebelum di-merge |
| 29 sampai 31 Des | Cetak struk Bluetooth selesai dan lulus uji dengan printer 58 mm (#59) |
| 31 Des | GitHub Actions berhenti karena masalah tagihan. Skrip build di laptop dibuat (#60) dan repo dijadikan publik. Catatan status (#61) serta meja dan bill (#62) masuk |
| 1 Jan | Kelola staf (#55), bill di server (#63), dan pendaftaran usaha (#58) di-merge berurutan |
| 2 Jan | Sync Streams di-deploy ke PowerSync Development, UAT di HP dimulai, tiga perbaikan HP masuk (#64, #65, #66), APK build 79 terbit |

## Hasil UAT di HP, 2 Januari 2027

Dokumen UAT berisi 25 uji. "Cocok di server" berarti datanya sudah dilihat di Supabase staging.

| Uji | Isi | Hasil |
|---|---|---|
| 1 | Transaksi tunai tanpa internet | **Lulus.** Order Rp36.850 masuk server setelah tersambung, tanpa dobel |
| 2, 4 | Tutup shift lama, buka shift baru | **Lulus.** Kas Rp277.000, selisih Rp0. Shift baru bermodal Rp200.000 |
| 3 | Buat meja | **Lulus.** 10 meja muncul di kasir |
| 5 | Bayar tunai dan cetak struk | Dicentang. Order Rp36.850 cocok di server. Tercatat uang pas, jadi kembalian Rp13.150 di langkah uji tidak ikut teruji |
| 6 | Varian | Dicentang. Cireng (Coklat) Rp3.850 cocok di server |
| 7 | Diskon 10% | **Sebagian.** Potongan Rp3.000, alasan, dan persetujuan manager cocok di server. Belum dipastikan: PIN salah ditolak dan struk menulis Diskon 10% |
| 8 | QRIS statis | Dicentang. Rp5.500 cocok di server dan masih menunggu dicek manager |
| 9 | Void | Dicentang. Order Rp3.850 di uji 6 tercatat di-void beserta alasannya |
| 10, 11, 14 | Simpan bill, tambah pesanan, bayar bill | **Lulus.** Rp36.850 menjadi Rp40.700, dibayar Rp50.000, kembalian Rp9.300 |
| 12 | Meja terisi dan bill bernama | Dicentang. Dua bill terbuka cocok di server |
| 13 | Tutup shift ditahan selama ada bill | **Belum tercatat.** Shift baru ditutup setelah kedua bill dibatalkan, tetapi pesan penolakannya belum dilaporkan |
| 15 | Pindah meja dan batalkan bill | Dicentang. Kedua bill berstatus batal di server |
| 16 | Dua perangkat | **Belum.** Wajib sebelum pilot |
| 17, 18 | Jualan offline, aplikasi ditutup paksa, lalu tersambung lagi | **Belum.** Order offline dari uji ini belum ada di server |
| 19, 20 | Tutup shift dengan selisih, cek QRIS dan laporan harian | **Belum** |
| 21 sampai 25 | Lepas perangkat, usaha baru, menu, staf, dan meja untuk data demo | **Belum** |

"Dicentang" berarti ditandai di dokumen UAT dan datanya cocok, tetapi hasil di layar atau di kertas belum dilaporkan terpisah.

Shift uji ditutup pukul 21.40 dengan kas seharusnya Rp344.100 dan dihitung Rp344.100. Angka itu cocok bila dihitung ulang:
modal Rp200.000 ditambah empat order lewat tunai yang tidak di-void (Rp29.700, Rp36.850, Rp40.700, Rp36.850). QRIS dan order
yang di-void memang tidak dihitung. Dari 20 order yang ada di staging, tidak ada nomor struk ganda dan tidak ada order lunas
tanpa pembayaran.

Karena shift ditutup sebelum uji 17, angka acuan uji 19 dan 20 di dokumen UAT perlu dihitung ulang.

### Temuan dan perbaikannya

| Temuan | Penyebab | Hasil |
|---|---|---|
| Tulisan "ada transaksi belum terkirim" terpotong di HP, dan status langsung "Offline" saat aplikasi dibuka lagi | Nama Cabang dan status berbagi satu baris. Android memutus koneksi saat aplikasi di belakang layar | Diperbaiki di #64: status punya baris sendiri dan menulis "Menyambung…" dulu |
| Bill dikira sudah tersimpan, padahal baru memilih meja | Keranjang hanya menulis "Meja 1". Pada percobaan ulang order langsung dibayar. Percobaan pertama kemungkinan sama, tetapi tidak bisa dipastikan | Diperbaiki di #65: tertulis "belum disimpan", pesan gagal tampil di depan, dan tombol terjangkau saat HP miring |
| Daftar kasir berganti kotak merah setelah HP diputar di layar PIN | Aliran data dari database lokal didengarkan dua kali. Ini bug lama | Diperbaiki di #66, lengkap dengan tes memutar HP |
| Setelah Kunci layar, status sinkron hilang dan perubahan pajak tidak terbaca | Penyebab yang sama | Diperbaiki di #66 |
| Manager yang masuk dengan PIN tertahan di "Shift kasir lain masih terbuka" | Sesuai rancangan, karena satu perangkat hanya punya satu shift terbuka. Petunjuk ke area Owner / Manager kurang jelas | **Belum dikerjakan.** Usulan: tambah tombol "Kelola sebagai Owner / Manager" |
| Label tetap "bill tersimpan" saat bill terbuka diubah tetapi belum disimpan ulang | Label tidak membedakan perubahan yang belum disimpan | **Belum dikerjakan.** Kecil |

Perbaikan #64 sampai #66 lulus tes otomatis dan ada di APK build 79. Hasilnya di HP belum dilaporkan.

## Yang belum selesai untuk lingkup pilot

- Tiket dapur per station dan printer dapur.
- QRIS dinamis dengan webhook, split payment, dan refund.
- Split dan merge bill, serta cetak tagihan sebelum bayar.
- Bahan, resep, dan pengurangan stok dasar.
- Harga per Cabang dan modifier yang bisa diatur dari aplikasi. Kasir sudah bisa memakai keduanya.
- Dashboard owner di web (`apps/dashboard` baru berisi README) dan pembatas kuota langganan di semua layar.
- Kas masuk dan keluar, printer LAN, dan struk digital.

## Risiko

1. **Offline dengan aplikasi ditutup paksa belum terbukti.** Order yang sudah dibayar ditulis ke database lokal dan antreannya
   dikirim ulang saat tersambung, tetapi hanya selama aplikasi terbuka. Keranjang yang belum dibayar atau disimpan memang hilang
   bila aplikasi ditutup paksa.
2. **Bill yang dibayar di dua tablet saat sama-sama offline bisa menjadi dua order.** Ini batasan rancangan #63. Uji 16 perlu
   dijalankan sebelum pilot memakai lebih dari satu tablet.
3. **Kasir bisa membatalkan bill dan mengurangi item tanpa PIN manager.** Pembatalannya tercatat di server.
4. **Yang dipakai masih server uji.** Project produksi, paket berbayar, dan pengiriman email sendiri belum disiapkan. PowerSync
   gratis berhenti setelah 7 hari tanpa aktivitas.
5. **Lingkup lebih besar dari sisa waktu.** Tanpa pemangkasan, daftar di atas sulit selesai dan teruji dalam 16 hari.

## Keputusan yang menunggu Wawan

1. **Lingkup hari pertama pilot:** mana dari daftar "belum selesai" yang wajib dan mana yang menyusul.
2. **PIN manager untuk membatalkan bill atau mengurangi item:** perlu atau tidak.
3. **Xendit atau Midtrans untuk QRIS dinamis.** Selama belum dipilih, pilot memakai QRIS statis yang dicek manager.
4. **Paket berbayar Supabase dan PowerSync** untuk server produksi.
5. **SMTP sendiri dan Site URL** sebelum pendaftaran usaha dibuka untuk umum.
6. **Outlet pilot** beserta tablet dan printernya (issue #1), lalu uji dengan kasir pilot (issue #9).

## Urutan berikutnya yang disarankan

1. Jalankan uji 17 dan 18 dengan APK build 79, lalu cocokkan ordernya di server.
2. Selesaikan uji 13, sisa uji 7, dan uji 19 sampai 25. Jalankan uji 16 dengan dua perangkat.
3. Putuskan lingkup hari pertama pilot dan soal PIN manager.
4. Kerjakan tiket dapur, karena `features/printer` bisa dipakai ulang.
5. Siapkan server produksi, lalu latihan satu hari penuh di outlet pilot sebelum 18 Januari.

## Cara melanjutkan

1. Baca [../STATUS.md](../STATUS.md) dan [../../CLAUDE.md](../../CLAUDE.md) di awal sesi.
2. Satu perubahan memakai satu branch dan satu draft PR. Beri label `uat` dan tulis langkah ujinya bila perlu dicoba manusia.
3. Tunggu CI hijau. Wawan yang menguji, menekan **Ready for review**, lalu **Merge**. Claude tidak melakukan merge.
4. Migrasi dan Edge Function terpasang sendiri ke Supabase staging setelah merge. Beri migrasi baru nomor yang lebih besar
   dari semua migrasi di main, karena nomor yang lebih tua dari yang sudah terpasang bisa ditolak saat deploy.
5. Perubahan `powersync/sync-config.yaml` tidak terpasang sendiri. Salin isinya ke dashboard PowerSync Development, lalu Deploy.

### Membuat dan memasang APK

1. Di GitHub buka **Actions**, pilih **APK debug**, lalu **Run workflow** dengan branch **main**. Tag berawalan `apk-` juga bisa.
   Tanpa GitHub, jalankan `bash tool/build_apk_local.sh` di laptop.
2. Tunggu sampai selesai, lalu buka rilis `apk-debug-terbaru` dan pastikan commit-nya sama dengan main.
3. Di HP, pastikan statusnya **Tersinkron**.
4. Pasang APK langsung di atas aplikasi lama. **Jangan copot aplikasi dan jangan hapus datanya**, karena transaksi yang belum
   terkirim dan pendaftaran perangkat ikut hilang.

APK terakhir saat laporan ini ditulis adalah build 79 dari commit `cf73edf`, diunggah 2 Januari pukul 21.15 WIB.

Repo ini publik. Jangan menulis kunci, token, password, PIN sungguhan, email, alamat server, atau data pelanggan di kode, PR,
maupun dokumen.
