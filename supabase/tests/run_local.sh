#!/usr/bin/env bash
# Menjalankan semua migrasi + tes RLS di database Postgres sementara.
#
# Pakai:
#   ADMIN_URL=postgres://postgres:postgres@localhost:54329/postgres bash supabase/tests/run_local.sh
#
# Butuh Postgres 15+ (untuk "unique nulls not distinct"). Cara cepat di laptop:
#   docker run -d --name fnb-pg -p 54329:5432 -e POSTGRES_PASSWORD=postgres postgres:16
set -euo pipefail

ADMIN_URL="${ADMIN_URL:-postgres://postgres:postgres@localhost:54329/postgres}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
DB="fnb_test_$$"
TEST_URL="${ADMIN_URL%/*}/${DB}"

psql "$ADMIN_URL" -qX -c "create database ${DB}" >/dev/null
trap 'psql "$ADMIN_URL" -qX -c "drop database if exists ${DB} with (force)" >/dev/null' EXIT

psql "$TEST_URL" -qX -v ON_ERROR_STOP=1 -f "$ROOT/supabase/tests/auth_stub.sql" >/dev/null
for f in "$ROOT"/supabase/migrations/*.sql; do
  echo "migrasi: $(basename "$f")"
  psql "$TEST_URL" -qX -v ON_ERROR_STOP=1 -f "$f" >/dev/null
done

for f in "$ROOT"/supabase/tests/*_test.sql "$ROOT"/supabase/tests/rls_isolation.sql; do
  [ -f "$f" ] || continue
  echo "tes: $(basename "$f")"
  psql "$TEST_URL" -qX -v ON_ERROR_STOP=1 -f "$f" 2>&1 | sed -n 's/^.*NOTICE:  //p; /LULUS/p; /ERROR/p; /DETAIL/p; /CONTEXT/p'
done
