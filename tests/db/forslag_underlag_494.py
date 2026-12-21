"""Kör migration 494 mot varje godtagen källa i en kastbar lokal PG16-databas (zeus_selftest*).

Rollpaketet tas från 485:s källa i drift med 493 (och 486) pålagda, underlaget från källan i drift
(tests/fixtures/underlag_494.json). Tabellerna är minsta möjliga stubbar för de kolumner funktionerna läser.

Prövar: 494 installeras och självtestet blir 8/8; underlaget har förra förslaget i sin helhet och ägarens
kommentarer till alla versioner, äldst först; en plan som är äldre än ett förslag som inte är godkänt visas inte,
en nyare visas och en lång motivering märks som avkortad; förnyelsen avbryter och beställer om bara ett väntande
förslagsuppdrag med ett annat rollpaket; en andra installation stoppas; återställningen ger exakt före-läget och
494 går att installera igen; en okänd källa stoppar både installationen och återställningen innan något ändras.
Inga nycklar, inga anrop utåt.
"""
import json
from pathlib import Path
import re
import subprocess
import sys
from uuid import uuid4

ROOT = Path(__file__).resolve().parents[2]


def ersatt(migration, tagg, kalla):
    fore, efter = re.search(r'replace\(ursprung, \$fore%s\$(.*?)\$fore%s\$, \$efter%s\$(.*?)\$efter%s\$' % ((tagg,) * 4),
                            migration, re.S).groups()
    assert kalla.count(fore) == 1, tagg
    return kalla.replace(fore, efter)


def rollpaket():
    k485 = json.loads((ROOT / 'tests/fixtures/rollpaket_486.json').read_text(encoding='utf-8'))['485']
    m486 = (ROOT / 'supabase/migrations/486_kommersiell_analys.sql').read_text(encoding='utf-8')
    m493 = (ROOT / 'supabase/migrations/493_forslag_estimat.sql').read_text(encoding='utf-8')
    return {'493': ersatt(m493, '493', k485), '486+493': ersatt(m493, '493', ersatt(m486, '486', k485))}


UNDERLAG = json.loads((ROOT / 'tests/fixtures/underlag_494.json').read_text(encoding='utf-8'))['466']

STUBBAR = r"""
do $r$ declare r text; begin foreach r in array array['anon','authenticated','service_role'] loop
  if not exists (select from pg_roles where rolname = r) then execute format('create role %I', r); end if;
end loop; end $r$;
create table public.board_projects (id uuid primary key, name text, thesis text, goal_metric text, stop_criteria text,
  phase text, projektklass text default 'prov');
create table public.zeus_projekt_avsikt (project_id uuid, nyckel text, varde text, status text);
create table public.zeus_projekt_krav_innehall (project_id uuid, version int, bar_text text);
create table public.zeus_byggplaner (id uuid primary key default gen_random_uuid(), project_id uuid, version int,
  status text, total_sek numeric, motivering text, created_at timestamptz default now());
create table public.zeus_produktforslag (id uuid primary key default gen_random_uuid(), project_id uuid, version int,
  status text, vad text, for_vem text, funktioner jsonb, ingar_inte jsonb, krav jsonb, ytor jsonb, team jsonb,
  kostnad_sek numeric, tid_dagar int, alternativ jsonb, antaganden jsonb, farskhet text, agarens_svar text,
  agarens_kommentar text, skapad_at timestamptz default now());
create table public.zeus_produktforslag_fraga (project_id uuid, amne text, fraga text, svar text, svarad_at timestamptz);
create table public.agent_tasks (id uuid primary key default gen_random_uuid(), goal text, status text default 'pending',
  claimed_by uuid, error text, created_at timestamptz default now());
create table public.agent_events (id bigserial primary key, task_id uuid, event_type text, data jsonb);
create function public.zeus_budget_text_452(numeric) returns text language sql as $$ select 'obegränsad' $$;
create function public.zeus_byggplan_kvar(uuid) returns numeric language sql as $$ select null::numeric $$;
create function public.zeus_selftest_forslag_estimat_493() returns int language sql as 'select 1';
-- 433:s beställning, förenklad till det 415 skriver: rollhuvud, rollpaket med sha256 och händelsen roll_vackt.
create function public.zeus_produktforslag_bestall_433(p uuid, o text) returns jsonb language plpgsql as $$
declare v uuid; rp text := zeus_produktforslag_rollpaket_433();
begin
  if exists (select from agent_tasks t join agent_events e on e.task_id = t.id and e.event_type = 'roll_vackt'
              where e.data ->> 'project_id' = p::text and t.status in ('pending', 'claimed', 'running')) then
    return jsonb_build_object('lagt', false, 'orsak', 'ett förslagsuppdrag pågår');
  end if;
  if (select count(*) from agent_tasks t join agent_events e on e.task_id = t.id and e.event_type = 'roll_vackt'
       where e.data ->> 'project_id' = p::text and t.created_at > now() - interval '24 hours') >= 3 then
    return jsonb_build_object('lagt', false, 'orsak', 'tre förslagsuppdrag det senaste dygnet');
  end if;
  insert into agent_tasks (goal) values ('[TEXTLÄGE] [KLASS:skriva] [ROLL:pm ' || p || '] Rollpaket (styrkontrakt, sha256 '
    || encode(sha256(convert_to(rp, 'UTF8')), 'hex') || E'):\n' || rp || E'\n\n' || zeus_produktforslag_underlag_433(p))
  returning id into v;
  insert into agent_events (task_id, event_type, data) values (v, 'roll_vackt', jsonb_build_object('project_id', p,
    'roll', 'pm', 'ref', jsonb_build_object('typ', 'produktforslag_433', 'orsak', o)));
  return jsonb_build_object('lagt', true, 'task_id', v);
end $$;
"""

BETEENDE = r"""
do $b$
declare
  p uuid := '00000000-0000-4000-8000-000000000494';
  q uuid := '00000000-0000-4000-8000-000000000495';
  u text; gammal uuid; aktuell uuid; plockad uuid; svar jsonb; ny uuid;
begin
  insert into board_projects (id, name, thesis) values (p, 'Provprojekt', 'Tes'), (q, 'Andra', 'Tes 2');
  insert into zeus_byggplaner (project_id, version, status, total_sek, motivering, created_at)
  values (p, 11, 'avslagen', 95, 'Gammal plan om annonser ' || repeat('x', 500), now() - interval '10 days');
  insert into zeus_produktforslag (project_id, version, status, vad, funktioner, krav, kostnad_sek, tid_dagar,
    agarens_svar, agarens_kommentar, skapad_at)
  values (p, 1, 'ersatt', 'Gratisvy', '["Visa priser"]', '[]', 100, 5, 'andra',
          'Gör om till Pro: betalt larm, abonnemang.', now() - interval '9 days'),
         (p, 2, 'andring', 'Pro med larm', '["E-postlarm", "Betallänk"]',
          '[{"text": "Erbjudande med betallänk publicerat", "matt": "länken svarar"}]', 95, 5, 'andra',
          'Samma förslag, lägg till underlag.', now() - interval '7 days');
  u := zeus_produktforslag_underlag_433(p);
  if u not like '%Förra förslaget v2 (andring), i sin helhet (494): {%"E-postlarm"%"Betallänk"%Erbjudande med betallänk publicerat%' then
    raise exception '494: förra förslaget saknas i sin helhet: %', u;
  end if;
  if u not like '%- v1 (andra): Gör om till Pro: betalt larm, abonnemang.' || E'\n' || '- v2 (andra): Samma förslag, lägg till underlag.%' then
    raise exception '494: ägarens kommentarer saknas eller står i fel ordning: %', u;
  end if;
  if u like '%Gammal plan om annonser%' or u not like '%Senaste plan v11 (avslagen) är äldre än förra förslaget och visas inte (494).%' then
    raise exception '494: den äldre planen visas: %', u;
  end if;
  update zeus_byggplaner set created_at = now() where project_id = p;
  u := zeus_produktforslag_underlag_433(p);
  if u not like '%Senaste plan v11 (avslagen, 95.00 kr): Gammal plan om annonser x%x … (avkortad)%' then
    raise exception '494: en nyare plan visas inte eller saknar avkortad: %', u;
  end if;
  u := zeus_produktforslag_underlag_433(q);
  if u not like '%Projektet har ingen plan ännu.%' or u like '%Förra förslaget%' or u like '%Ägarens kommentarer%' then
    raise exception '494: projektet utan plan och förslag fick fel underlag: %', u;
  end if;
  -- Förnyelsen: ett väntande uppdrag med gammalt rollpaket byts, ett aktuellt och ett plockat står kvar.
  insert into agent_tasks (goal) values ('[TEXTLÄGE] [KLASS:skriva] [ROLL:pm ' || p || '] Rollpaket (styrkontrakt, sha256 '
    || repeat('a', 64) || E'):\nRollpaket produktförslag (433, 452), version 2. gammalt') returning id into gammal;
  insert into agent_events (task_id, event_type, data) values (gammal, 'roll_vackt', jsonb_build_object('project_id', p,
    'roll', 'pm', 'ref', jsonb_build_object('typ', 'produktforslag_433')));
  insert into agent_tasks (goal, status, claimed_by) values ('[TEXTLÄGE] [KLASS:skriva] [ROLL:pm ' || q
    || '] Rollpaket (styrkontrakt, sha256 ' || repeat('b', 64) || E'):\nRollpaket produktförslag', 'claimed', gen_random_uuid())
  returning id into plockad;
  insert into agent_events (task_id, event_type, data) values (plockad, 'roll_vackt', jsonb_build_object('project_id', q,
    'roll', 'pm', 'ref', jsonb_build_object('typ', 'produktforslag_433')));
  svar := zeus_produktforslag_fornya_494();
  if (select status from agent_tasks where id = gammal) <> 'cancelled'
     or (select error from agent_tasks where id = gammal) not like '494: ersatt%'
     or (select status from agent_tasks where id = plockad) <> 'claimed'
     or jsonb_array_length(svar -> 'fornyade') <> 1 then
    raise exception '494: förnyelsen gjorde fel: %', svar;
  end if;
  ny := (svar -> 'fornyade' -> 0 ->> 'nytt')::uuid;
  if (select goal from agent_tasks where id = ny) not like '%sha256 ' || (svar ->> 'rollpaket_sha256') || '):%i sin helhet (494)%'
     or not exists (select from agent_events where task_id = gammal and event_type = 'produktforslag_fornyat_494'
                      and data ->> 'nytt_uppdrag' = ny::text) then
    raise exception '494: det nya uppdraget har inte aktuell text eller saknar händelsen';
  end if;
  svar := zeus_produktforslag_fornya_494();
  if jsonb_array_length(svar -> 'fornyade') <> 0 or (select status from agent_tasks where id = ny) <> 'pending' then
    raise exception '494: ett aktuellt uppdrag förnyades: %', svar;
  end if;
  -- Dygnsgränsen: lägger beställningen inget nytt uppdrag står det gamla kvar, och felet loggas.
  update agent_tasks set status = 'failed' where id = ny;
  insert into agent_tasks (goal) values ('[TEXTLÄGE] [KLASS:skriva] [ROLL:pm ' || p || '] Rollpaket (styrkontrakt, sha256 '
    || repeat('c', 64) || E'):\nRollpaket produktförslag (433, 452), version 2. gammalt') returning id into gammal;
  insert into agent_events (task_id, event_type, data) values (gammal, 'roll_vackt', jsonb_build_object('project_id', p,
    'roll', 'pm', 'ref', jsonb_build_object('typ', 'produktforslag_433')));
  svar := zeus_produktforslag_fornya_494();
  if (select status from agent_tasks where id = gammal) <> 'pending' or jsonb_array_length(svar -> 'fornyade') <> 0
     or not exists (select from agent_events where task_id = gammal and event_type = 'produktforslag_fornyat_fel_494'
                      and data ->> 'fel' like '494: inget nytt förslagsuppdrag lades (tre förslagsuppdrag%') then
    raise exception '494: avbrottet rullades inte tillbaka vid dygnsgränsen: %', svar;
  end if;
  -- Ett mål utan känt rollhuvud rörs inte.
  update agent_tasks set goal = '[TEXTLÄGE] [KLASS:skriva] [ROLL:pm ' || p || '] utan rollpaket' where id = gammal;
  delete from agent_tasks where id <> gammal and goal like '%' || p || '%';
  svar := zeus_produktforslag_fornya_494();
  if (select status from agent_tasks where id = gammal) <> 'pending' then
    raise exception '494: ett mål utan rollhuvud avbröts';
  end if;
  -- Längd: högst de fyra senaste kommentarerna, ett långt förslag märks avkortat, de besvarade frågorna står kvar.
  insert into zeus_produktforslag (project_id, version, status, vad, agarens_svar, agarens_kommentar, skapad_at)
  select p, v, 'ersatt', repeat('v', 5000), 'andra', 'Kommentar ' || v || ' ' || repeat('k', 1500), now() - interval '1 day' * (20 - v)
    from generate_series(3, 7) v;
  insert into zeus_projekt_avsikt (project_id, nyckel, varde, status)
  select p, 'nyckel_' || n, repeat('a', 300), 'gallande' from generate_series(1, 12) n;
  insert into zeus_produktforslag_fraga (project_id, amne, fraga, svar, svarad_at)
  select p, 'amne_' || n, repeat('f', 200), repeat('s', 300), now() - interval '1 hour' * (20 - n) from generate_series(1, 15) n;
  insert into zeus_produktforslag_fraga (project_id, amne, fraga, svar, svarad_at) values (p, 'amne_x', 'Fråga?', 'Svar X', now());
  u := zeus_produktforslag_underlag_433(p);
  if u not like '%- (3 äldre kommentarer visas inte)%' or u like '%- v1 (andra)%' or u like '%- v3 (andra)%'
     or u not like '%- v7 (andra): Kommentar 7 %' or u not like '%… (avkortad)%Ägarens kommentarer%'
     or u not like '%amne_x: Fråga? Svar: Svar X' or u not like '%Kommentar 7 k%k … (avkortad)%'
     or length(u) >= 24000 then
    raise exception '494: längdtaket kapar fel: % tecken', length(u);
  end if;
end $b$;
"""


def sql():
    migration = (ROOT / 'supabase/migrations/494_forslag_underlag.sql').read_text(encoding='utf-8')
    rollback = (ROOT / 'supabase/rollback/494_forslag_underlag.sql').read_text(encoding='utf-8')
    block = migration[migration.index('do $sparr494$'):migration.index('end $sparr494$;')] + 'end $sparr494$'
    for version, paket in rollpaket().items():
        yield "begin;"
        yield STUBBAR
        yield ("create function public.zeus_produktforslag_rollpaket_433() returns text language sql immutable "
               "set search_path=public,pg_temp as $fixture$" + paket + "$fixture$;")
        yield ("create function public.zeus_produktforslag_underlag_433(p_projekt uuid) returns text language plpgsql "
               "stable security definer set search_path=public,pg_temp as $fixture$" + UNDERLAG + "$fixture$;")
        yield ("revoke all on function public.zeus_produktforslag_rollpaket_433(), "
               "public.zeus_produktforslag_underlag_433(uuid) from public, anon, authenticated, service_role;")
        yield ("create temp table fore as select p.oid, pg_get_functiondef(p.oid) def, proowner, proacl, proconfig, "
               "provolatile, prosecdef from pg_proc p where p.oid in ('public.zeus_produktforslag_rollpaket_433()'::regprocedure, "
               "'public.zeus_produktforslag_underlag_433(uuid)'::regprocedure);")
        yield "create temp table json_fore as select split_part(zeus_produktforslag_rollpaket_433(), '{\"forslag\":', 2) j;"
        yield migration
        yield """do $prov$ declare r record; begin
          for r in select * from zeus_selftest_forslag_underlag_494() loop
            if r.ok is not true then raise exception '494: självtestet föll på %', r.test; end if;
          end loop;
          if (select count(*) from zeus_selftest_forslag_underlag_494()) <> 8 then raise exception '494: självtestet är inte 8 delar'; end if;
          if split_part(zeus_produktforslag_rollpaket_433(), '{"forslag":', 2) <> (select j from json_fore) then
            raise exception '494: JSON-exemplet ändrades'; end if;
          if exists(select from pg_proc p join fore f on f.oid = p.oid
             where (p.proowner,p.proacl,p.proconfig,p.provolatile,p.prosecdef)
                   is distinct from (f.proowner,f.proacl,f.proconfig,f.provolatile,f.prosecdef))
          then raise exception '494: attribut eller rättigheter ändrades'; end if;
        end $prov$;"""
        yield "savepoint beteende;"
        yield BETEENDE
        yield "rollback to beteende;"
        yield ("do $igen$ begin begin execute $m$" + block + "$m$; raise exception '494: andra installationen gick'; "
               "exception when others then if sqlerrm <> '494: redan installerad' then raise; end if; end; end $igen$;")
        yield rollback
        yield ("do $$ begin if exists(select from fore f where pg_get_functiondef(f.oid) <> f.def) "
               "or to_regprocedure('public.zeus_selftest_forslag_underlag_494()') is not null "
               "or to_regprocedure('public.zeus_produktforslag_fornya_494()') is not null "
               "or to_regclass('public.zeus_kalla_494') is not null "
               "then raise exception '494: återställningen var inte exakt'; end if; end $$;")
        yield migration
        yield ("do $$ begin if (select count(*) from zeus_selftest_forslag_underlag_494() where ok) <> 8 then "
               "raise exception '494: ominstallationen föll'; end if; end $$;")
        # En senare, okänd ändring av rollpaketet stoppar återställningen innan något ändras.
        yield ("create or replace function public.zeus_produktforslag_rollpaket_433() returns text language sql immutable "
               "set search_path=public,pg_temp as 'select ''senare version''';")
        yield ("do $negativ$ begin begin execute $rb$" + rollback.replace('drop ', '-- drop ') + "$rb$; "
               "raise exception '494: okänd källa återställdes'; exception when others then "
               "if sqlerrm not like '494: senare ändring i %' then raise; end if; end; end $negativ$;")
        yield "rollback;"
        # En okänd källa stoppar installationen.
        yield "begin;"
        yield STUBBAR
        yield ("create function public.zeus_produktforslag_rollpaket_433() returns text language sql immutable "
               "set search_path=public,pg_temp as $fixture$" + paket + " $fixture$;")
        yield ("create function public.zeus_produktforslag_underlag_433(p_projekt uuid) returns text language plpgsql "
               "stable security definer set search_path=public,pg_temp as $fixture$" + UNDERLAG + "$fixture$;")
        yield ("do $negativ2$ begin begin execute $m$" + block + "$m$; raise exception '494: okänd källa godtogs'; "
               "exception when others then if sqlerrm <> '494: oväntad version av projektledarens rollpaket' then raise; "
               "end if; end; end $negativ2$;")
        yield "rollback; select '494: källa " + version + " godkänd, beteende, återställning exakt, okänd källa nekad';"


def main(prefix):
    if not re.fullmatch(r'zeus_selftest(?:_[a-zA-Z0-9_]+)?', prefix):
        raise SystemExit('494 kräver en kastbar lokal zeus_selftest-databas')
    database = prefix[:35] + '_494_' + uuid4().hex[:8]
    subprocess.run(['createdb', database], check=True)
    try:
        subprocess.run(['psql', '-X', '-v', 'ON_ERROR_STOP=1', '-q', '-d', database],
                       input='\n'.join(sql()), text=True, check=True)
    finally:
        subprocess.run(['dropdb', '--if-exists', database], check=True)


if __name__ == '__main__':
    main(sys.argv[1])
