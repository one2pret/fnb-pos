# FnB POS SaaS

POS F&B multi-tenant, offline-first. Pilot 18 Januari 2027.

- Aturan proyek & perintah tes: [CLAUDE.md](CLAUDE.md)
- Spesifikasi: [docs/spec/pos-januari.md](docs/spec/pos-januari.md)
- Istilah: [GLOSSARY.md](GLOSSARY.md) · Keputusan: [docs/adr/](docs/adr/)
- Tiket minggu ini: [.scratch/minggu-1/issues/](.scratch/minggu-1/issues/)
- Skill AI yang dipakai: [docs/agents/skills-aihero.md](docs/agents/skills-aihero.md)

## Cek cepat

```bash
node packages/core/tool/verify_vectors.mjs          # konsistensi test vectors
(cd packages/core && dart pub get && dart test)     # logika hitung (Dart)

docker run -d --name fnb-pg -p 54329:5432 -e POSTGRES_PASSWORD=postgres postgres:16
ADMIN_URL=postgres://postgres:postgres@localhost:54329/postgres bash supabase/tests/run_local.sh
```
