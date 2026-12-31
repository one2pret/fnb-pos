# CLAUDE.md — FnB POS SaaS

Aturan proyek untuk agent AI (Claude Code, dsb.) dan developer. Baca file ini sebelum menulis kode.

## Produk

POS F&B berbentuk SaaS multi-tenant. Satu **tenant** (usaha F&B) punya banyak **cabang** dan **user**; cabang, user, dan perangkat ditagih terpisah. Target pertama: pilot POS + operasional outlet di 1–3 outlet, 18 Januari 2027.

- Status terkini (sudah jalan, menunggu merge, sisa pekerjaan): `docs/STATUS.md` — baca di awal sesi, perbarui di PR fitur.
- Spesifikasi teknis: `docs/spec/pos-januari.md`
- Istilah domain: `GLOSSARY.md` — pakai istilah di sana untuk nama kelas, tabel, tes, dan tiket.
- Keputusan arsitektur: `docs/adr/` — jangan melanggar ADR diam-diam; kalau perlu, usulkan ADR baru.

## Struktur repo

```
apps/pos/          Flutter: aplikasi kasir + mode KDS (tablet Android)
apps/dashboard/    Flutter Web: dashboard owner/manager
packages/core/     Dart murni (tanpa Flutter): logika hitung order, pajak, split bill
packages/core/test_vectors/  Kasus uji JSON netral bahasa — sumber kebenaran logika hitung
supabase/migrations/  Skema Postgres + RLS (SQL)
supabase/tests/       Tes isolasi tenant (jalan di Postgres lokal)
docs/                 Spesifikasi, ADR, dokumen agent
.scratch/             Catatan kerja per minggu (tiket ada di GitHub Issues)
```

## Aturan yang tidak boleh dilanggar

1. **Uang = integer rupiah** (`int` di Dart, `bigint` di SQL). Dilarang `double`/`float`/`numeric` berdesimal untuk uang. Persentase = **basis poin** (`int`, 1000 = 10%). Lihat ADR-0002.
2. **Semua logika hitung uang ada di `packages/core`**, bukan di widget, BLoC, atau SQL. Setiap perubahan aturan hitung wajib menambah/ubah kasus di `test_vectors/` lebih dulu. Lihat ADR-0003.
3. **Setiap tabel bisnis punya `tenant_id`**; tabel operasional cabang juga punya `outlet_id`. Setiap tabel baru wajib punya kebijakan RLS **dan** tes isolasi di `supabase/tests/`. Lihat ADR-0004.
4. **Primary key UUID dibuat di perangkat** (offline-first). Jangan pakai serial/auto-increment untuk data yang dibuat kasir.
5. **Transaksi yang sudah dibayar tidak pernah di-UPDATE.** Void/refund = baris baru yang merujuk transaksi asal.
6. **Kunci API pihak ketiga (Xendit/Midtrans, service role Supabase) tidak boleh ada di aplikasi.** Hanya di Edge Functions / secrets.
7. Teks UI berbahasa Indonesia. Nama kode (kelas, fungsi, kolom) bahasa Inggris, kecuali istilah domain yang di GLOSSARY ditetapkan lain.

## Stack & konvensi

- Flutter 3.47+ (target Android 16 / API 36), state management **BLoC** (`flutter_bloc`).
- Widget Material diimpor dari paket **`material_ui`** (`import 'package:material_ui/material_ui.dart';`), bukan `package:flutter/material.dart` yang sudah deprecated sejak Flutter 3.47.
- Database lokal: SQLite via PowerSync SDK `powersync` 2.x dengan enkripsi bawaan (`EncryptionOptions`, SQLite3MultipleCiphers; `hooks.user_defines.sqlite3.source: sqlite3mc` di pubspec). `powersync_sqlcipher` sudah discontinued — jangan dipakai. Web: `dart run powersync:setup_web --encryption`.
- Backend: Supabase (Postgres + RLS + Auth + Edge Functions TypeScript), region Singapura.
- Lint: `package:lints/recommended.yaml` (core), `flutter_lints` (apps).

## Feedback loop (jalankan sering)

| Bagian | Perintah |
|---|---|
| packages/core | `cd packages/core && dart analyze && dart test` |
| Test vectors (cek konsistensi angka) | `node packages/core/tool/verify_vectors.mjs` |
| Migrasi + RLS | `bash supabase/tests/run_local.sh` (butuh Postgres 15+ lokal) |
| apps/pos | `cd apps/pos && flutter analyze && flutter test` |

Semua perintah di atas juga dijalankan GitHub Actions (`.github/workflows/ci.yml`) di setiap PR. Jangan menandai tiket selesai atau merge PR kalau CI merah.

## Alur PR

Satu Issue → satu branch (`feat/<nomor>-<slug>`, `fix/...`, `ci/...`) → satu PR yang menulis `Closes #<nomor>`. PR yang perlu dicoba manusia diberi label `uat` dan deskripsinya memuat langkah uji. Merge hanya oleh manusia.

## Catatan adaptasi skill (TypeScript → Dart)

Skill di `.claude/skills/` berasal dari mattpocock/skills (MIT). Contoh kodenya TypeScript; prinsipnya berlaku sama:
- `jest`/`vitest` → `package:test` (core) / `flutter_test` (apps); mock → `mocktail`, tapi **utamakan fake** daripada mock.
- "typecheck" → `dart analyze`.
- Seam utama yang sudah disepakati: `OrderCalculator.calculate()` dan `splitEqually()` di `packages/core` (diuji lewat test vectors); RLS diuji lewat query sebagai user tenant lain.

## Agent skills

### Issue tracker

GitHub Issues di `one2pret/fnb-pos` (lewat `gh`; di sesi cloud pakai REST `gh api repos/...`, bukan GraphQL). Label: `ready-for-agent`, `ready-for-human`, `needs-info`, plus label minggu (`minggu-1`, …); milestone "Pilot 18 Jan 2027". See `docs/agents/issue-tracker.md`.

### Domain docs

Single-context: `GLOSSARY.md` + `docs/adr/` di root. See `docs/agents/domain.md`.

### Alur kerja yang dipakai

`/grill-with-docs` (pertajam rencana) → `/to-spec` → `/to-tickets` (vertical slice) → `/implement` (memakai `/tdd`) → `/code-review`. Saat bug: `/diagnosing-bugs`. Saat ganti sesi: `/handoff`.
