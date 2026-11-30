# Skill AI Hero (mattpocock/skills) di proyek ini

Sumber: https://www.aihero.dev/skills · repo https://github.com/mattpocock/skills (lisensi MIT, commit di `.claude/skills/SOURCE-COMMIT`).

## Yang dipasang di `.claude/skills/`

| Skill | Dipakai untuk | Kapan |
|---|---|---|
| `grill-with-docs` (+ `grilling`, `domain-modeling`) | Menginterogasi rencana sampai jelas, sambil mengisi `GLOSSARY.md` dan ADR | Awal setiap modul (mis. sebelum Pembayaran, Shift) |
| `to-spec` | Menyusun spesifikasi modul dari diskusi | Setelah grilling selesai |
| `to-tickets` | Memecah spesifikasi jadi tiket vertical slice dengan dependensi | Setelah spec disetujui |
| `implement` | Mengerjakan satu tiket | Harian |
| `tdd` | Siklus merah → hijau di seam yang disepakati | Dipanggil oleh `implement` |
| `code-review` | Review dua sumbu: standar repo (CLAUDE.md) dan kesesuaian dengan spec | Sebelum merge PR |
| `codebase-design` | Kosakata modul/seam/interface | Saat menentukan batas modul |
| `diagnosing-bugs` | Mencari akar bug secara sistematis | Saat ada bug dari outlet |
| `handoff` | Ringkasan untuk melanjutkan di sesi/orang lain | Ganti sesi atau ganti developer |

## Yang sengaja tidak dipasang (sekarang)

- `wayfinder`, `prototype`, `research`: berguna untuk eksplorasi ide; arah produk Januari sudah dikunci di spec.
- `triage`: baru berguna setelah ada laporan bug dari banyak outlet.
- `software-factory`/Ralph (agent jalan tanpa diawasi): terlalu berisiko untuk kode uang dan sinkronisasi sebelum test suite matang.
- `setup-matt-pocock-skills`: sudah dikerjakan manual (lihat `docs/agents/`).

## Adaptasi untuk Dart/Flutter

Contoh di skill memakai TypeScript/Jest. Padanannya ada di `CLAUDE.md` bagian "Catatan adaptasi skill". Intinya:

- Test di seam publik, bukan internal. Seam pertama: `OrderCalculator.calculate()` dan `splitEqually()`.
- Nilai yang diharapkan berasal dari sumber independen (contoh hitungan manual di test vectors), bukan dihitung ulang dengan cara yang sama seperti kode. Ini sejalan dengan anti-pattern "tautological test" di skill `tdd`.
- Vertical slice: setiap tiket menembus skema → sinkronisasi → UI → tes, dan bisa didemokan sendiri.

## Memasang/memperbarui di laptop

Skill sudah ikut repo, jadi cukup buka repo di Claude Code. Untuk memperbarui dari sumbernya:

```bash
npx skills@latest add mattpocock/skills   # pilih skill yang sama
# atau versi plugin yang auto-update (read-only):
claude plugins install mattpocock-skills
```

Setelah repo GitHub dibuat: ganti `docs/agents/issue-tracker.md` dengan isi `docs/agents/issue-tracker-github.md.next` supaya `to-tickets` membuat GitHub Issues, bukan file lokal.
