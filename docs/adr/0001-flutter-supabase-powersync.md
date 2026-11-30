# Flutter + Supabase + PowerSync untuk POS offline-first

Status: accepted (2026-11-30)

Kasir harus bisa mencetak ke printer thermal Bluetooth/LAN, membuka laci kas, dan bertransaksi berjam-jam tanpa internet. Karena itu POS dan KDS dibuat native dengan Flutter (tim sudah menguasainya), data ditulis dulu ke SQLite di perangkat, dan PowerSync menyinkronkannya ke Postgres Supabase. Kami tidak menulis mesin sinkronisasi sendiri karena itu bagian tersulit dan paling rawan kehilangan transaksi.

## Considered Options

- **PWA/web**: distribusi termudah, tapi akses Bluetooth dan penyimpanan offline jangka panjang di browser tidak andal untuk kasir.
- **Odoo POS**: fitur dasar cepat, tapi UI sulit dibuat khas dan menjadi ketergantungan yang ingin dihindari; Odoo tetap opsi untuk back office akuntansi.
- **Backend sendiri + sinkronisasi sendiri**: kontrol penuh, tapi tidak realistis untuk target pilot 18 Januari 2027.
- **React Native**: setara secara teknis; tidak dipilih karena tim tidak kuat di TypeScript/React.

## Consequences

- PowerSync Cloud (paket gratis) dipakai untuk pilot; pindah ke Open Edition self-host bila skala/biaya menuntut.
- Supabase sejak 30 Okt 2026 tidak mengekspos tabel `public` ke Data API secara default: setiap tabel butuh `grant` eksplisit + RLS.
