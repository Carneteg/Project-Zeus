#!/usr/bin/env bash
set -euo pipefail

if ! command -v psql >/dev/null 2>&1; then
  echo "SKIP: psql saknas lokalt, kör samma prov i PG16/CI." >&2
  exit 0
fi
case "${PGDATABASE:-}" in
  zeus_selftest_*) ;;
  *) echo "STOPP: kör bara mot en kastbar zeus_selftest_-databas." >&2; exit 2 ;;
esac
good="$(python -m cloud.test_qa_matning --fixture)"
bad="$(python -m cloud.test_qa_matning --fixture --drop K3)"
psql -X -v ON_ERROR_STOP=1 -v good="$good" -v bad="$bad" <<'SQL'
do $$
declare
  g jsonb := :'good'::jsonb;
  b jsonb := :'bad'::jsonb;
begin
  if cardinality(public.zeus_qa_matfel_482(g->'u', g->'s')) <> 0 then
    raise exception 'producer fixture was rejected';
  end if;
  if cardinality(public.zeus_qa_matfel_482(b->'u', b->'s')) = 0 then
    raise exception 'missing K3 was accepted';
  end if;
end $$;
SQL
