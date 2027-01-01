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
good="$(python -m cloud.qa_matning --fixture)"
bad="$(python -m cloud.qa_matning --fixture --drop K3)"
psql -X -v ON_ERROR_STOP=1 -v good="$good" -v bad="$bad" <<'SQL'
begin;
create temporary table qa_fixture_1631 (g jsonb, b jsonb) on commit drop;
insert into qa_fixture_1631 values (:'good'::jsonb, :'bad'::jsonb);
do $$
declare
  g jsonb;
  b jsonb;
  f jsonb;
  fel text[];
begin
  select f.g, f.b into strict g, b from pg_temp.qa_fixture_1631 f;
  if cardinality(public.zeus_qa_matfel_482(g->'u', g->'s')) is distinct from 0 then
    raise exception 'producer fixture was rejected';
  end if;
  fel := public.zeus_qa_matfel_482(b->'u', b->'s');
  if fel is distinct from array['K3 saknas'] then
    raise exception 'unexpected result for missing K3: %', fel;
  end if;
  -- K2 mäts som sant. Om gränsen är false måste utfallet vara ej_uppfyllt.
  f := jsonb_set(g, '{u,krav,1,text}', to_jsonb('HTML-text / | Zeus [QA fakta.webbprov.qa_k2 = false]'::text));
  fel := public.zeus_qa_matfel_482(f->'u', f->'s');
  if fel is distinct from array['K2 utfallet strider mot gränsen'] then
    raise exception 'incorrect verdict for K2 was not detected: %', fel;
  end if;
  f := jsonb_set(f, '{s,krav,1,utfall}', '"ej_uppfyllt"');
  if cardinality(public.zeus_qa_matfel_482(f->'u', f->'s')) is distinct from 0 then
    raise exception 'observed true with unmet false condition rejected';
  end if;
  f := jsonb_set(f, '{s,krav,1,varde}', 'false');
  fel := public.zeus_qa_matfel_482(f->'u', f->'s');
  if fel is distinct from array['K2 saknar styrkt värde, källa eller gräns'] then
    raise exception 'incorrect value for K2 was not detected: %', fel;
  end if;
end $$;
rollback;
SQL
