# Logika hitung uang hanya di packages/core, dikunci oleh test vectors JSON

Status: accepted (2026-11-30)

Perhitungan total, diskon, service charge, PB1, pembulatan, dan split bill harus jalan di perangkat (offline), jadi ditulis dalam Dart murni di `packages/core`, terpisah dari UI. Kebenarannya ditetapkan oleh kasus uji JSON di `packages/core/test_vectors/` yang nilainya dihitung manual dari contoh nyata, bukan dari kode. Klien lain (dashboard web, server, atau penulisan ulang di bahasa lain) cukup lolos vectors yang sama agar hasilnya identik.

## Consequences

- Aturan hitung baru = tambah vector dulu (merah), baru ubah kode (hijau).
- `tool/verify_vectors.mjs` adalah implementasi referensi kedua (Node) yang memastikan angka di vectors konsisten satu sama lain.
