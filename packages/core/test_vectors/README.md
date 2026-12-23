# Test vectors: aturan hitung order

File JSON di folder ini adalah **sumber kebenaran** perhitungan uang (ADR-0003). Setiap implementasi (Dart di `packages/core`, referensi Node di `tool/verify_vectors.mjs`, dan klien lain di masa depan) wajib menghasilkan angka yang sama persis.

Nilai `expected` dihitung manual dari contoh nyata. Jangan pernah mengisinya dengan menjalankan kode lalu menyalin hasilnya.

## Satuan

- Uang: integer rupiah.
- Persen: basis poin (`bps`), 1000 = 10%.
- Pembulatan persen: **setengah ke atas** ke rupiah terdekat, `floor((x * bps + 5000) / 10000)`.

## Urutan hitung (harga eksklusif PB1)

1. `lineGross = (unitPrice + Σ modifier.price) × qty`
2. Diskon baris: persen → `round(lineGross × bps)`; nominal → `min(amount, lineGross)`. `lineNet = lineGross − lineDiscount`.
3. `subtotal = Σ lineNet`
4. Diskon Order: persen → `round(subtotal × bps)`; nominal → `min(amount, subtotal)`.
5. Diskon Order dibagi ke baris sebanding `lineNet` dengan **sisa terbesar**: tiap baris dapat `floor(orderDiscount × lineNet / subtotal)`, lalu sisa rupiah diberikan satu per satu ke baris dengan pecahan sisa terbesar; bila sama, baris yang lebih awal didahulukan.
6. `discountedSubtotal = subtotal − orderDiscount`
7. `serviceCharge = round(discountedSubtotal × serviceBps)`
8. `taxBase = discountedSubtotal + (taxOnService ? serviceCharge : 0)`
9. `tax = round(taxBase × taxBps)`
10. `totalBeforeRounding = discountedSubtotal + serviceCharge + tax`
11. Pembulatan ke `roundingUnit` (0 = tanpa pembulatan), setengah ke atas: `grandTotal = floor((total + unit/2) / unit) × unit`; `rounding = grandTotal − totalBeforeRounding` (bisa negatif).

## Harga inklusif PB1

Langkah 1–6 sama. Lalu:

- `tax = discountedSubtotal − round(discountedSubtotal × 10000 / (10000 + taxBps))` (pembagian dibulatkan setengah ke atas)
- `serviceCharge = 0`, `taxBase = discountedSubtotal − tax`
- `totalBeforeRounding = discountedSubtotal`, lalu langkah 11.
- Service charge > 0 dengan harga inklusif = error `service_charge_not_supported_with_inclusive_tax` (aturan MVP, sama dengan constraint di database).

## Validasi

- `qty` harus bilangan bulat > 0, selain itu error `qty_must_be_positive`. Qty desimal (produk timbang) belum didukung.
- Diskon tidak pernah melebihi nilai yang didiskon (dibatasi ke nilai itu, bukan error).

## Split rata

`splitEqually(total, n)`: setiap bagian `floor(total / n)`, sisa rupiah ditambahkan satu per satu ke bagian paling awal. Jumlah bagian selalu sama dengan `total`.

## Format

- `order_totals.json`: `{ cases: [{ name, settings, lines, orderDiscount?, expected | expectedError }] }`
- `split_equally.json`: `{ cases: [{ name, total, parts, expected }] }`

## Kembalian tunai

`change = amountReceived - amountDue`. Tidak masuk JSON test vectors (bukan aturan hitung Order) — diuji langsung di `cash_payment_test.dart`. Keduanya harus ≥ 0, selain itu error `amount_must_not_be_negative`.

## Tutup Shift (`shift_cash.json`)

- `expectedCash = openingCash + cashSales`. `cashSales` = jumlah `amount` pembayaran tunai (setelah kembalian).
- `cashDifference = countedCash - expectedCash` (Selisih Kas): positif = lebih, negatif = kurang.
- Nilai masukan negatif → `amount_must_not_be_negative`.
