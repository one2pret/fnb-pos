# FnB POS

POS F&B berbentuk SaaS: banyak usaha F&B memakai satu sistem, tiap usaha punya cabang, user, dan perangkatnya sendiri, dan kasir tetap bisa bertransaksi tanpa internet.

## Pelanggan SaaS & penagihan

**Tenant**:
Usaha F&B yang berlangganan produk ini; batas isolasi data dan unit kontrak.
_Avoid_: client, company, merchant, akun

**Brand**:
Merek dagang di bawah satu **Tenant**; hanya pengelompokan **Cabang**, tidak ditagih.
_Avoid_: sub-tenant

**Cabang**:
Lokasi fisik milik **Tenant** dengan menu, harga, pajak, dan stoknya sendiri; unit utama penagihan. Di kode: `outlet`.
_Avoid_: store, toko, branch, site

**User**:
Orang yang login ke sistem dan memegang satu atau lebih **Keanggotaan**; ditagih di atas kuota **Langganan**.
_Avoid_: staff, account, pegawai

**Keanggotaan**:
Ikatan **User** dengan satu **Cabang** (atau seluruh **Tenant**) beserta satu **Peran**. Di kode: `membership`.
_Avoid_: assignment, akses

**Peran**:
Kumpulan hak dalam satu **Keanggotaan**: owner, manager, kasir, dapur. Di kode: `role`.
_Avoid_: level, jabatan

**Perangkat**:
Tablet terdaftar ke satu **Cabang** yang menjalankan aplikasi dalam mode kasir atau KDS; ikut dihitung kuota.
_Avoid_: device id (sebagai istilah bisnis), terminal

**Langganan**:
Paket aktif **Tenant** beserta kuota **Cabang**, **User**, dan **Perangkat** serta statusnya (trial, active, past_due, grace, suspended). Di kode: `subscription`.
_Avoid_: lisensi (kecuali dalam percakapan), plan

## Menu

**Produk**:
Item yang dijual di menu. Di kode: `product`.
_Avoid_: item, SKU, barang

**Varian**:
Pilihan yang mengganti harga dasar **Produk** (ukuran Regular/Large). Satu baris order memakai tepat satu varian bila produk punya varian.
_Avoid_: ukuran (sebagai istilah umum)

**Modifier**:
Tambahan atau pilihan pada **Produk** yang harganya ditambahkan per unit (level pedas, extra keju). Dikelompokkan dalam grup dengan aturan minimal/maksimal pilihan.
_Avoid_: topping (sebagai istilah umum), add-on, opsi tambahan

## Order & uang

**Order**:
Satu pesanan pelanggan di satu **Cabang** yang berisi **Baris Order** dan berakhir lunas atau void.
_Avoid_: transaksi (kecuali di laporan), bill, pesanan

**Baris Order**:
Satu **Produk** (dengan **Varian** dan **Modifier**) beserta jumlahnya di dalam **Order**. Di kode: `order_line`.
_Avoid_: item, detail

**Subtotal**:
Jumlah nilai **Baris Order** setelah diskon baris, sebelum **Diskon Order**, **Service Charge**, dan **PB1**.

**Diskon Order**:
Potongan untuk seluruh **Order**, dibagi ke setiap **Baris Order** sebanding nilainya supaya laporan per produk dan **Split Bill** tetap tepat.

**Service Charge**:
Biaya layanan dalam persen yang diatur per **Cabang**, dihitung dari **Subtotal** setelah **Diskon Order**.

**PB1**:
Pajak daerah atas makanan dan minuman restoran (PBJT), persentasenya diatur per **Cabang**. Bisa termasuk dalam harga (inklusif) atau ditambahkan (eksklusif).
_Avoid_: PPN (untuk pajak restoran), tax (di UI)

**Pembulatan**:
Penyesuaian **Grand Total** ke satuan uang tertentu (mis. Rp100) yang diatur per **Cabang**; dicatat sebagai angka terpisah, bukan diam-diam mengubah komponen lain.

**Grand Total**:
Jumlah yang harus dibayar pelanggan: **Subtotal** − **Diskon Order** + **Service Charge** + **PB1** (eksklusif) + **Pembulatan**.

**Split Bill**:
Membagi satu **Order** menjadi beberapa tagihan, per **Baris Order** atau rata per orang.
_Avoid_: pecah bill

**Split Payment**:
Satu tagihan dibayar dengan beberapa **Pembayaran** dengan metode berbeda.
_Avoid_: pecah pembayaran

**Pembayaran**:
Satu pelunasan sebagian atau seluruh tagihan dengan satu metode (tunai, QRIS). Di kode: `payment`.

**Void**:
Pembatalan **Order** atau **Baris Order** yang dicatat sebagai baris baru dengan persetujuan PIN manager; data asal tidak diubah.
_Avoid_: delete, hapus

## Operasional

**Meja**:
Tempat duduk bernomor di satu **Cabang**, dikelompokkan per area (Indoor, Teras); **Order** dine-in bisa terikat ke satu meja. Di kode: `dining_table`.
_Avoid_: table (di kode, bentrok dengan istilah tabel database)

**Bill Terbuka**:
**Order** dine-in yang disimpan dulu (di **Meja** atau dengan nama pelanggan) dan dibayar belakangan; isinya bisa
ditambah selama belum dibayar. Disimpan di server per **Cabang** (tabel `open_bills`) dan terlihat di semua tablet
Cabang itu; saat dibayar menjadi **Order** lunas biasa milik tablet yang membayar, dan bill ditandai lunas (bill
batal tetap tercatat). Bill bukan transaksi uang. Di kode: `open_bill`. UI memakai "bill" karena itu kata yang dipakai kasir.
_Avoid_: open order, tab, pesanan gantung

**Void Order**:
Pembatalan **Order** yang sudah lunas, dicatat sebagai baris baru di `order_voids` dengan persetujuan manager; Order asal tetap tercatat lunas. Order yang belum dibayar cukup dibatalkan (status `cancelled`).

**Shift**:
Periode kerja satu kasir di satu **Perangkat**, dari buka dengan modal awal sampai tutup dengan hitung kas; setiap **Order** terikat ke satu shift.

**Selisih Kas**:
Beda antara kas yang seharusnya ada menurut sistem dan kas yang dihitung kasir saat **Shift** ditutup.

**Station**:
Bagian dapur atau bar yang menerima tiket untuk kategori **Produk** tertentu.

**Bahan**:
Bahan baku yang stoknya dilacak per **Cabang**. Di kode: `ingredient`.

**Resep**:
Daftar **Bahan** dan takarannya untuk satu **Produk** atau **Varian**; dasar pengurangan stok otomatis dan HPP.

**Pergerakan Stok**:
Satu catatan masuk atau keluarnya **Bahan** (pembelian, terpakai karena penjualan, waste, penyesuaian). Stok = jumlah semua pergerakan. Di kode: `stock_move`.
