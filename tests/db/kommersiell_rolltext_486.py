"""Execute migration 486 against each supported source in a disposable local PG16 database."""
import json
from pathlib import Path
import re
import subprocess
import sys
from uuid import uuid4

ROOT = Path(__file__).resolve().parents[2]


def sql():
    sources = json.loads((ROOT / 'tests/fixtures/rollpaket_486.json').read_text(encoding='utf-8'))
    migration = (ROOT / 'supabase/migrations/486_kommersiell_analys.sql').read_text(encoding='utf-8')
    rollback = (ROOT / 'supabase/rollback/486_kommersiell_analys.sql').read_text(encoding='utf-8')
    for version, source in sources.items():
        yield "begin; create function public.zeus_produktforslag_rollpaket_433() returns text language sql immutable set search_path=public,pg_temp as $fixture$" + source + "$fixture$;"
        yield "revoke all on function public.zeus_produktforslag_rollpaket_433() from public;"
        yield "create temp table fore as select pg_get_functiondef(oid) def, proowner, proacl, proconfig, provolatile, zeus_produktforslag_rollpaket_433() text from pg_proc where oid='public.zeus_produktforslag_rollpaket_433()'::regprocedure;"
        yield migration
        yield """do $prov$ declare efter text := zeus_produktforslag_rollpaket_433(); begin
          if efter not like '%Kommersiell analys före byggbeslut%test av efterfrågan%betalningsvilja%testköp%'
             or length(efter)>6000 or split_part(efter,'{"forslag":',2)<>(select split_part(text,'{"forslag":',2) from fore)
          then raise exception '486: analysen eller det befintliga JSON-formatet skadades'; end if;
          if exists(select from pg_proc p, fore f where p.oid='public.zeus_produktforslag_rollpaket_433()'::regprocedure
             and (p.proowner,p.proacl,p.proconfig,p.provolatile) is distinct from (f.proowner,f.proacl,f.proconfig,f.provolatile))
          then raise exception '486: attribut eller rättigheter ändrades'; end if;
        end $prov$;"""
        yield rollback
        yield "do $$ begin if pg_get_functiondef('public.zeus_produktforslag_rollpaket_433()'::regprocedure)<>(select def from fore) then raise exception '486: återställningen var inte exakt'; end if; end $$;"
        yield migration
        # A later, unrecognised source must prevent rollback, not be overwritten.
        yield "create or replace function public.zeus_produktforslag_rollpaket_433() returns text language sql immutable set search_path=public,pg_temp as 'select ''senare version''';"
        block = rollback[rollback.index('do $andring486$'):].strip().rstrip(';')
        yield "do $negativ$ begin begin execute $rollback$" + block + "$rollback$; raise exception '486: okänd källa återställdes'; exception when others then if sqlerrm not like '486: oväntad version%' then raise; end if; end; end $negativ$;"
        yield "rollback; select '486: källa " + version + " godkänd, återställning exakt och okänd senare källa nekad';"


def main(prefix):
    if not re.fullmatch(r'zeus_selftest(?:_[a-zA-Z0-9_]+)?', prefix):
        raise SystemExit('486 kräver en kastbar lokal zeus_selftest-databas')
    database = prefix[:35] + '_486_' + uuid4().hex[:8]
    subprocess.run(['createdb', database], check=True)
    try:
        subprocess.run(['psql', '-X', '-v', 'ON_ERROR_STOP=1', '-q', '-d', database],
                       input='\n'.join(sql()), text=True, check=True)
    finally:
        subprocess.run(['dropdb', '--if-exists', database], check=True)


if __name__ == '__main__':
    main(sys.argv[1])
