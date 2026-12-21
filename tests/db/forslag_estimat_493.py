"""Kör migration 493 mot varje godtagen källa i en kastbar lokal PG16-databas (zeus_selftest*).

Prövar: 493 installeras och självtestet blir 5/5, JSON-exemplet och attributen är oförändrade, en andra installation
stoppas, återställningen ger exakt före-läget och tar bort självtestet, 493 går att installera igen, och en okänd källa
stoppar både installationen och återställningen innan något ändras. Inga nycklar, inga anrop utåt.
"""
import json
from pathlib import Path
import re
import subprocess
import sys
from uuid import uuid4

ROOT = Path(__file__).resolve().parents[2]


def kallor():
    sources = json.loads((ROOT / 'tests/fixtures/rollpaket_486.json').read_text(encoding='utf-8'))
    m486 = (ROOT / 'supabase/migrations/486_kommersiell_analys.sql').read_text(encoding='utf-8')
    fore, efter = re.search(r'replace\(ursprung, \$fore486\$(.*?)\$fore486\$, \$efter486\$(.*?)\$efter486\$',
                            m486, re.S).groups()
    return {'485': sources['485'], '485+486': sources['485'].replace(fore, efter)}


def sql():
    migration = (ROOT / 'supabase/migrations/493_forslag_estimat.sql').read_text(encoding='utf-8')
    rollback = (ROOT / 'supabase/rollback/493_forslag_estimat.sql').read_text(encoding='utf-8')
    for version, source in kallor().items():
        yield "begin;"
        yield ("do $r$ declare r text; begin foreach r in array array['anon','authenticated','service_role'] loop "
               "if not exists (select from pg_roles where rolname = r) then execute format('create role %I', r); "
               "end if; end loop; end $r$;")
        yield ("create table public.zeus_produktforslag (id uuid primary key, kostnad_sek numeric, tid_dagar int);"
               "create function public.zeus_selftest_k1_overifierad_485() returns int language sql as 'select 1';")
        yield ("create function public.zeus_produktforslag_rollpaket_433() returns text language sql immutable "
               "set search_path=public,pg_temp as $fixture$" + source + "$fixture$;")
        yield "revoke all on function public.zeus_produktforslag_rollpaket_433() from public, anon, authenticated, service_role;"
        yield ("create temp table fore as select pg_get_functiondef(oid) def, proowner, proacl, proconfig, provolatile, "
               "zeus_produktforslag_rollpaket_433() text from pg_proc "
               "where oid='public.zeus_produktforslag_rollpaket_433()'::regprocedure;")
        yield migration
        yield """do $prov$ declare efter text := zeus_produktforslag_rollpaket_433(); r record; begin
          for r in select * from zeus_selftest_forslag_estimat_493() loop
            if r.ok is not true then raise exception '493: självtestet föll på %', r.test; end if;
          end loop;
          if (select count(*) from zeus_selftest_forslag_estimat_493()) <> 5 then raise exception '493: självtestet är inte 5 delar'; end if;
          if split_part(efter,'{"forslag":',2) <> (select split_part(text,'{"forslag":',2) from fore)
             or efter not like '%uppskattning är ingen gissning%null med skäl är giltiga%Kraven ska gå att mäta:%'
          then raise exception '493: meningen saknas eller JSON-exemplet ändrades'; end if;
          if exists(select from pg_proc p, fore f where p.oid='public.zeus_produktforslag_rollpaket_433()'::regprocedure
             and (p.proowner,p.proacl,p.proconfig,p.provolatile) is distinct from (f.proowner,f.proacl,f.proconfig,f.provolatile))
          then raise exception '493: attribut eller rättigheter ändrades'; end if;
        end $prov$;"""
        block = migration[migration.index('do $andring493$'):migration.index('end $andring493$;')] + 'end $andring493$'
        yield ("do $igen$ begin begin execute $m$" + block + "$m$; raise exception '493: andra installationen gick'; "
               "exception when others then if sqlerrm <> '493: redan installerad' then raise; end if; end; end $igen$;")
        yield rollback
        yield ("do $$ begin if pg_get_functiondef('public.zeus_produktforslag_rollpaket_433()'::regprocedure)<>(select def from fore) "
               "or to_regprocedure('public.zeus_selftest_forslag_estimat_493()') is not null "
               "then raise exception '493: återställningen var inte exakt'; end if; end $$;")
        yield migration
        yield "select count(*) from zeus_selftest_forslag_estimat_493() where ok;"
        # En senare, okänd källa ska stoppa återställningen i stället för att skrivas över.
        yield ("create or replace function public.zeus_produktforslag_rollpaket_433() returns text language sql immutable "
               "set search_path=public,pg_temp as 'select ''senare version''';")
        rblock = rollback[rollback.index('do $andring493$'):rollback.index('end $andring493$;')] + 'end $andring493$'
        yield ("do $negativ$ begin begin execute $rb$" + rblock + "$rb$; raise exception '493: okänd källa återställdes'; "
               "exception when others then if sqlerrm not like '493: oväntad version%' then raise; end if; end; end $negativ$;")
        # Och en okänd källa stoppar installationen.
        yield "drop function public.zeus_selftest_forslag_estimat_493();"
        yield ("do $negativ2$ begin begin execute $m$" + block + "$m$; raise exception '493: okänd källa ändrades'; "
               "exception when others then if sqlerrm not like '493: oväntad version%' then raise; end if; end; end $negativ2$;")
        yield "rollback; select '493: källa " + version + " godkänd, återställning exakt, okänd källa nekad';"


def main(prefix):
    if not re.fullmatch(r'zeus_selftest(?:_[a-zA-Z0-9_]+)?', prefix):
        raise SystemExit('493 kräver en kastbar lokal zeus_selftest-databas')
    database = prefix[:35] + '_493_' + uuid4().hex[:8]
    subprocess.run(['createdb', database], check=True)
    try:
        subprocess.run(['psql', '-X', '-v', 'ON_ERROR_STOP=1', '-q', '-d', database],
                       input='\n'.join(sql()), text=True, check=True)
    finally:
        subprocess.run(['dropdb', '--if-exists', database], check=True)


if __name__ == '__main__':
    main(sys.argv[1])
