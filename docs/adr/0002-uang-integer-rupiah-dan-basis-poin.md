# Uang sebagai integer rupiah, persen sebagai basis poin

Status: accepted (2026-11-30)

Semua nilai uang disimpan dan dihitung sebagai bilangan bulat rupiah (`int` di Dart, `bigint` di SQL), dan semua persentase (pajak, service charge, diskon) sebagai basis poin (`1000` = 10%). Floating point menghasilkan selisih sen yang membuat total kasir, laporan, dan rekonsiliasi QRIS tidak cocok; integer membuat hasil sama persis di Dart, SQL, dan TypeScript.

## Consequences

- Setiap perkalian persen dibulatkan **setengah ke atas** per komponen (service charge, PB1), lalu Grand Total dibulatkan sesuai satuan Pembulatan cabang. Aturan rinci ada di `packages/core/test_vectors/README.md`.
- Diskon Order dibagi ke Baris Order dengan metode sisa terbesar (largest remainder) supaya jumlahnya selalu tepat.
