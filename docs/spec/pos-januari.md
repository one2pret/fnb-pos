# Spesifikasi POS F&B SaaS — Pilot Januari 2027

Versi repo dari dokumen diskusi "Spesifikasi Teknis POS F&B SaaS — Fase Januari" (Claude Docs, 28 Nov 2026). Mulai 30 Nov 2026 **file ini sumber utamanya**; perubahan lewat PR.

## Tujuan

Pilot POS + operasional outlet di 1–3 outlet mulai **18 Januari 2027**. Gate: 2 minggu tanpa kasir manual dan 0 transaksi hilang.

## Model SaaS

Tenant → Brand (opsional) → Cabang; User terikat lewat Keanggotaan per cabang; Perangkat terdaftar ke cabang. Cabang, User, dan Perangkat ditagih sesuai kuota Langganan (istilah: `GLOSSARY.md`).

Usulan harga awal (belum final): Rp199.000/cabang/bulan termasuk 1 perangkat POS + 3 user; user tambahan Rp25.000; perangkat tambahan Rp49.000; add-on Food Cost & HPP Rp99.000/cabang setelah Januari. Penagihan otomatis belum masuk lingkup Januari — hanya kuota dan pembatasnya.

| Status Langganan | Dampak |
|---|---|
| trial / active | normal |
| past_due (hari 1–7) | banner ke owner; kasir normal |
| grace (hari 8–14) | tidak bisa menambah cabang/user/perangkat; kasir normal |
| suspended (hari 15+) | transaksi baru diblokir; data bisa diekspor |

## Lingkup Januari

Masuk: onboarding tenant/cabang/user/perangkat; menu, varian, modifier, harga per cabang; order dine-in/takeaway, meja, simpan bill, split/merge bill; tunai + QRIS dinamis, split payment; struk printer Bluetooth/LAN + struk digital; mode offline penuh; tiket dapur per station (printer); shift & kas; void/refund/diskon manual dengan PIN manager; PB1 + service charge per cabang; bahan, resep, pengurangan stok dasar; dashboard penjualan dasar; kuota langganan. Layar KDS hanya bila sempat (minggu 6).

Ditunda: waiter app, self-order QR, integrasi ojol, EDC kartu, modul Marketing, purchasing, stock opname, akuntansi, absensi, penagihan otomatis.

## Keputusan teknis

- Stack: ADR-0001 (Flutter + Supabase + PowerSync). State management **BLoC**. Dashboard **Flutter Web** (dapat diganti tanpa menyentuh POS).
- Uang & persen: ADR-0002. Logika hitung: ADR-0003 (`packages/core` + `test_vectors/`). Multi-tenant: ADR-0004.
- Fitur per tenant (feature flag) di `tenant_settings.features` (jsonb), bukan di kode.

## Skema

Sudah ada (migrasi `20261130000001_init.sql`): `tenants`, `subscriptions` (status + kuota sebagai kolom), `tenant_settings`, `brands`, `outlets` (pengaturan hitung), `profiles`, `memberships`, `devices`, `categories`, `products`, `product_variants`, `modifier_groups`, `modifiers`, `product_modifier_groups`, `outlet_prices`.

Sudah ada (migrasi `…0002_create_tenant.sql`): RPC `create_tenant`.

Sudah ada (migrasi `…0003_transactions.sql`): `table_areas`, `dining_tables`, `shifts`, `cash_movements`, `orders`, `order_lines`, `order_line_modifiers`, `payments`, `order_voids`, RPC `verify_static_qris`, kolom `devices.code` untuk nomor struk.

Menyusul per tiket: `kitchen_stations`, `kitchen_tickets`; `ingredients`, `units`, `unit_conversions`, `recipes`, `recipe_lines`, `stock_moves`. (`payment_events`, `audit_logs`, `approvals` dari rencana awal ternyata tidak perlu: persetujuan tercatat di kolom `void_approved_by`/`approved_by`/`verified_by`, dan baris transaksi sendiri sudah tidak bisa diubah.)

Konvensi: UUID dibuat di perangkat; uang `bigint`; `tenant_id` di semua tabel bisnis, `outlet_id` di tabel operasional; referensi lintas tabel memakai FK komposit `(tenant_id, id)` agar tidak bisa lintas tenant; order yang sudah dibayar tidak di-UPDATE; void/refund = baris baru.

## Alur transaksi

1. Buka Shift (modal awal) — tanpa Shift tidak ada Order.
2. Buat Order, tambah Baris Order (varian, modifier, catatan); kirim tiket ke Station.
3. Hitung total di perangkat dengan `OrderCalculator`; hasil disimpan di Order.
4. Bayar: tunai; QRIS dinamis lewat Edge Function + webhook (butuh internet); saat offline QRIS statis ditandai "perlu verifikasi"; Split Payment didukung.
5. Cetak struk; stok Bahan berkurang lewat Pergerakan Stok sesuai Resep.
6. Tutup Shift: hitung kas, catat Selisih Kas.

Struk 58 mm tercetak ke printer thermal Bluetooth (Classic/SPP, ESC/POS mode teks atau gambar) dari perangkat kasir; pilihan printer disimpan per perangkat (PR #59).

Offline: nomor struk = kode perangkat + tanggal + urutan; antrian upload PowerSync; master data (menu, harga, PIN hash) ada di perangkat; indikator "terakhir sinkron"; peringatan ke owner bila offline > 24 jam.

## Peran

| Peran | Cakupan | Bisa | Tidak bisa |
|---|---|---|---|
| owner | seluruh tenant | semua, termasuk cabang, user, perangkat | — |
| manager | tenant atau satu cabang | menu (bila tingkat tenant), pengaturan cabang, perangkat, kasir/dapur cabangnya, approve void | langganan, cabang lain, mengangkat manager |
| cashier | satu cabang | order, pembayaran, shift sendiri | mengubah menu/harga/pengaturan |
| kitchen | satu cabang | tiket station | transaksi |

Ditegakkan oleh RLS dan diuji di `supabase/tests/rls_isolation.sql`.

## Pertanyaan terbuka

- [ ] Autentikasi perangkat: perangkat login sebagai akun manager yang mendaftarkannya, atau akun perangkat khusus? Menentukan aturan sync PowerSync dan siapa yang tercatat di `created_by`. → usulan: akun perangkat khusus, lihat ADR-0006.
- [ ] Algoritma hash PIN yang bisa diverifikasi offline di Dart (usulan: argon2id via package `cryptography`).
- [ ] Payment gateway: Xendit atau Midtrans (ajukan keduanya, pakai yang disetujui lebih dulu).
- [ ] Outlet pilot dan perangkat yang tersedia di sana.
- [ ] Harga final dan pilot fee.
