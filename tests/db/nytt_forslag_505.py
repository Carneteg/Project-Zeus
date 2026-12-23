"""Kör migration 505 mot driftens källor i en kastbar lokal PG16-databas (zeus_selftest*).

Beställningen, före planen och underlaget är driftens källor (tests/fixtures/nytt_forslag_505.json, avlästa 2026-12-23).
Övriga tabeller och funktioner är minsta möjliga stubbar för det funktionerna läser.

Prövar med rader: felet före 505 (planen läggs mot det färdigbyggda förslaget); efter 505 läggs planen som förut utan
ägarens nya mål, med ett krav kvar att bygga, med ett mål från Proceed, med en order som är underkänd eller äldre än
förslaget och med ett mål som är äldre än förslaget; med nytt mål beställs ett förslag och ingen plan läggs; ett
förslag som väntar, ett pågående uppdrag och tre per dygn bromsar; Ändra ger en ny version; ett Nej stänger tills
ägaren sätter ett nytt mål; ett godkänt nytt förslag planeras. Dessutom mutationer, återställning och okänd källa.
Inga nycklar, inga anrop utåt.
"""
import json
from pathlib import Path
import re
import subprocess
import sys
from uuid import uuid4

ROOT = Path(__file__).resolve().parents[2]
KALLOR = json.loads((ROOT / 'tests/fixtures/nytt_forslag_505.json').read_text(encoding='utf-8'))
MIG = (ROOT / 'supabase/migrations/505_nytt_forslag_efter_byggt.sql').read_text(encoding='utf-8')
ATER = (ROOT / 'supabase/rollback/505_nytt_forslag_efter_byggt.sql').read_text(encoding='utf-8')
M494 = (ROOT / 'supabase/migrations/494_forslag_underlag.sql').read_text(encoding='utf-8')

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
create table public.zeus_byggorder (id uuid primary key default gen_random_uuid(), project_id uuid, klart_nar text[],
  status text, created_at timestamptz);
create table public.zeus_malprofil (id uuid primary key default gen_random_uuid(), project_id uuid, version int,
  status text, profil jsonb, gap jsonb, kalla text, skapad_at timestamptz);
create table public.zeus_produktforslag (id uuid primary key default gen_random_uuid(), project_id uuid, version int,
  status text, vad text, for_vem text, funktioner jsonb, ingar_inte jsonb, krav jsonb, ytor jsonb, team jsonb,
  kostnad_sek numeric, tid_dagar int, alternativ jsonb, antaganden jsonb, farskhet text, agarens_svar text,
  agarens_kommentar text, besvarad_at timestamptz, skapad_at timestamptz default now());
create table public.zeus_produktforslag_fraga (project_id uuid, amne text, fraga text, svar text, svarad_at timestamptz);
create table public.agent_tasks (id uuid primary key default gen_random_uuid(), goal text, status text default 'pending',
  created_at timestamptz default now());
create table public.agent_events (id bigserial primary key, task_id uuid, event_type text, data jsonb);
create function public.zeus_budget_text_452(numeric) returns text language sql as $$ select 'obegränsad' $$;
create function public.zeus_byggplan_kvar(uuid) returns numeric language sql as $$ select null::numeric $$;
create function public.zeus_selftest_forslag_underlag_494() returns int language sql as 'select 1';
create function public.zeus_produktforslag_galler_433(uuid) returns boolean language sql as 'select $1 is not null';
create function public.zeus_produktforslag_i_sjalvtest_433(text) returns boolean language sql as 'select false';
create function public.zeus_fixtur_agd_466(uuid, text) returns boolean language sql as 'select false';
create function public.zeus_planvanta_466(uuid) returns void language sql as 'select';
create function public.zeus_forslagsstopp_448(uuid, boolean) returns void language sql as 'select';
create function public.zeus_produktforslag_rollpaket_433() returns text language sql as $$ select 'rollpaket' $$;
create function public.zeus_produktforslag_planmal_433(uuid) returns text language sql as $$ select ' GAMLA KRAVEN' $$;
create function public.zeus_produktforslag_uppdrag_433(uuid) returns setof public.agent_tasks language sql as
  $$ select * from agent_tasks where goal like '[ROLL:pm ' || $1 || ']%' $$;
create function public.zeus_roll_vack_415(p uuid, a text, b text, c uuid, u text, d jsonb, e text) returns jsonb
language plpgsql as $$ declare v uuid; begin
  insert into agent_tasks (goal) values ('[ROLL:pm ' || p || '] ' || u) returning id into v;
  return jsonb_build_object('lagt', true, 'task_id', v);
end $$;
"""

HJALP = r"""
create trigger fore_plan before insert on public.agent_tasks for each row
  when (new.goal like '[TEXTLÄGE] [BYGGPLAN %') execute function public.zeus_produktforslag_fore_plan_433();
-- Ett färdigbyggt förslag: godkänt för tio dagar sedan, båda kraven i godkända ordrar (ett med andra versaler).
create function public.lagg(p uuid) returns void language plpgsql as $$ begin
  insert into board_projects (id, name) values (p, 'Provprojekt');
  insert into zeus_produktforslag (project_id, version, status, vad, krav, agarens_svar, besvarad_at, skapad_at)
  values (p, 1, 'godkand', 'Prototyp', '[{"text": "Krav ett syns", "matt": "x"}, {"text": "Krav två syns", "matt": "x"}]',
          'godkann', now() - interval '10 days', now() - interval '11 days');
  insert into zeus_byggorder (project_id, klart_nar, status, created_at) values
    (p, array['Sidan svarar', 'KRAV ett syns i listan'], 'godkand', now() - interval '9 days'),
    (p, array['Krav två syns'], 'godkand', now() - interval '8 days');
end $$;
create function public.mal(p uuid, k text, t timestamptz) returns void language plpgsql as $$ begin
  update zeus_malprofil set status = 'ersatt' where project_id = p and status = 'gallande';
  insert into zeus_malprofil (project_id, version, status, profil, gap, kalla, skapad_at)
  values (p, 2, 'gallande', '{"karaktar": "Hela tjänsten"}', '[{"steg": "Lagring"}]', k, t);
end $$;
-- Ett planeringsförsök: 'plan', 'forslag' (nytt förslagsuppdrag, ingen plan) eller 'inget'.
create function public.forsok(p uuid) returns text language plpgsql as $$
declare v uuid; antal int := (select count(*) from agent_tasks where goal like '[ROLL:pm ' || p || ']%'); begin
  insert into agent_tasks (goal) values ('[TEXTLÄGE] [BYGGPLAN ' || p || '] mål') returning id into v;
  if v is not null then
    return case when (select goal from agent_tasks where id = v) like '%GAMLA KRAVEN' then 'plan' else 'fel' end;
  end if;
  return case when (select count(*) from agent_tasks where goal like '[ROLL:pm ' || p || ']%') = antal + 1
              then 'forslag' else 'inget' end;
end $$;
create function public.vanta(namn text, fick text, vantat text) returns void language plpgsql as $$ begin
  if fick is distinct from vantat then raise exception '505: %: väntade %, fick %', namn, vantat, fick; end if;
end $$;
"""

BETEENDE = r"""
do $b$
declare p uuid; u text; f uuid;
begin
  p := gen_random_uuid(); perform lagg(p);
  perform vanta('utan målprofil', forsok(p), 'plan');
  if zeus_produktforslag_underlag_433(p) like '%(505)%' then raise exception '505: underlaget ändrades utan ägarens mål'; end if;
  perform mal(p, 'agare_proceed', now());
  perform vanta('målprofil från Proceed', forsok(p), 'plan');
  perform mal(p, 'agare', now() - interval '10 days 1 hour');
  perform vanta('målprofil äldre än förslaget', forsok(p), 'plan');
  perform mal(p, 'agare', now() - interval '1 hour');
  update zeus_byggorder set status = 'underkand' where project_id = p and klart_nar = array['Krav två syns'];
  perform vanta('ett krav är inte byggt', forsok(p), 'plan');
  update zeus_byggorder set status = 'godkand', created_at = now() - interval '12 days'
   where project_id = p and klart_nar = array['Krav två syns'];
  perform vanta('ordern är äldre än förslaget', forsok(p), 'plan');
  update zeus_byggorder set created_at = now() - interval '8 days' where project_id = p;
  update zeus_byggorder set project_id = gen_random_uuid() where project_id = p and klart_nar = array['Krav två syns'];
  perform vanta('ordern hör till ett annat projekt', forsok(p), 'plan');
  insert into zeus_byggorder (project_id, klart_nar, status, created_at) values (p, array['Krav två syns'], 'godkand', now() - interval '1 day');
  u := zeus_produktforslag_underlag_433(p);
  if u not like '%Ägarens målbeskrivning v2%"Hela tjänsten"%"Lagring"%färdigbyggt (505)%Förra förslaget v1 (godkand)%' then
    raise exception '505: underlaget saknar målbeskrivningen: %', u;
  end if;
  perform vanta('färdigbyggt och nytt mål', forsok(p), 'forslag');
  perform vanta('ett uppdrag pågår', forsok(p), 'inget');
  update agent_tasks set status = 'done' where goal like '[ROLL:pm ' || p || ']%';
  insert into zeus_produktforslag (project_id, version, status, vad, krav) values (p, 2, 'forslag', 'Hela', '[]') returning id into f;
  perform vanta('förslaget väntar på svar', forsok(p), 'inget');
  update zeus_produktforslag set status = 'andring', agarens_svar = 'andra', besvarad_at = now() where id = f;
  perform vanta('Ändra ger en ny version', forsok(p), 'forslag');
  update agent_tasks set status = 'done' where goal like '[ROLL:pm ' || p || ']%';
  update zeus_produktforslag set status = 'avslagen', agarens_svar = 'nej', besvarad_at = now() - interval '30 minutes' where id = f;
  perform vanta('Nej: inget nytt förslag', forsok(p), 'plan');
  perform mal(p, 'agare', now());
  perform vanta('nytt mål efter Nej', forsok(p), 'forslag');
  update agent_tasks set status = 'done' where goal like '[ROLL:pm ' || p || ']%';
  perform vanta('tre uppdrag på ett dygn', forsok(p), 'inget');
  update zeus_produktforslag set status = 'ersatt' where project_id = p;
  update zeus_produktforslag set status = 'godkand', krav = '[{"text": "Lagring finns"}]', besvarad_at = now() + interval '1 minute' where id = f;
  perform vanta('det nya förslaget planeras', forsok(p), 'plan');
  -- Faller beställningen läggs ingen plan, och felet loggas.
  p := gen_random_uuid(); perform lagg(p); perform mal(p, 'agare', now());
  alter function public.zeus_produktforslag_uppdrag_433(uuid) rename to uppdrag_borta;
  perform vanta('beställningen faller', forsok(p), 'inget');
  alter function public.uppdrag_borta(uuid) rename to zeus_produktforslag_uppdrag_433;
  if not exists (select from agent_events where event_type = 'produktforslag_fel_433' and data ->> 'steg' = 'nytt_mal_505'
                   and data ->> 'project_id' = p::text) then raise exception '505: felet loggades inte'; end if;
  -- Ett förslag utan läsbar kravtext räknas aldrig som byggt.
  update zeus_produktforslag set krav = '[{"text": " "}]' where project_id = p;
  perform vanta('krav utan text', forsok(p), 'plan');
  update zeus_produktforslag set krav = '[]' where project_id = p;
  perform vanta('inga krav', forsok(p), 'plan');
  -- Första förslaget nekat utan godkänt förslag: målet öppnar inget (oförändrat).
  update zeus_produktforslag set status = 'avslagen' where project_id = p;
  if zeus_produktforslag_bestall_433(p, 'prov') ->> 'orsak' <> 'ägaren sa nej till förslaget' then
    raise exception '505: ett Nej utan godkänt förslag släpptes'; end if;
end $b$;
"""

FORE = r"""
do $f$ declare p uuid := gen_random_uuid(); begin
  perform lagg(p); perform mal(p, 'agare', now());
  perform vanta('före 505 läggs en plan mot det färdigbyggda', forsok(p), 'plan');
end $f$;
"""

SJALV = """do $s$ begin if (select count(*) filter (where ok) || '/' || count(*) from zeus_selftest_nytt_forslag_505()) <> '6/6'
  then raise exception '505: självtestet är inte 6/6'; end if; end $s$;"""

# Varje mutation ska fällas av beteendet. Källkontrollen efter bytet tas bort, annars stoppar den redan installationen.
MUTATIONER = {
    'ägarens mål': ("m.status = 'gallande' and m.kalla = 'agare'\n", "m.status = 'gallande'\n"),
    'målets ålder': ("m.skapad_at > (select max(n.besvarad_at)", "now() > (select max(n.besvarad_at)"),
    'Nej räknas': ("n.status in ('godkand', 'avslagen'))", "n.status in ('godkand'))"),
    'byggd order': ("o.status = 'godkand' and o.created_at", "o.created_at"),
    'orderns tid': (" and o.created_at >= f.besvarad_at", ""),
    'orderns projekt': ("o.project_id = p_projekt and o.status", "o.status"),
    'tom kravtext': ("and btrim(coalesce(k ->> 'text', '')) <> ''", ""),
    'inga krav': ("and jsonb_array_length(f.krav) > 0", ""),
    'nej-bromsen': ("when s.status = 'avslagen' and not zeus_forslag_nytt_mal_505(p_projekt) then$b$", "when s.status = 'avslagen' then$b$"),
}


def bas():
    yield STUBBAR
    # 494:s två hjälpfunktioner ur migrationen, sedan driftens tre källor.
    for namn, tagg in (('zeus_forslag_helhet_494', 'helhet494'), ('zeus_forslag_kommentarer_494', 'komm494')):
        yield re.search(r'create function public\.%s\(.*?\$%s\$.*?\$%s\$;' % (namn, tagg, tagg), M494, re.S)[0]
    for namn in ('zeus_produktforslag_underlag_433', 'zeus_produktforslag_bestall_433', 'zeus_produktforslag_fore_plan_433'):
        yield KALLOR[namn] + ';'
    yield ("revoke all on function public.zeus_produktforslag_underlag_433(uuid), public.zeus_produktforslag_bestall_433(uuid, text), "
           "public.zeus_produktforslag_fore_plan_433() from public, anon, authenticated, service_role;")
    yield HJALP
    yield ("create temp table fore as select p.oid, pg_get_functiondef(p.oid) def, proowner, proacl::text acl from pg_proc p "
           "where pronamespace = 'public'::regnamespace;")


SAMMA = """do $j$ begin if exists (select from fore f left join pg_proc p on p.oid = f.oid where pg_get_functiondef(p.oid) is distinct from f.def
     or p.proowner is distinct from f.proowner or p.proacl::text is distinct from f.acl)
  or (select count(*) from fore) <> (select count(*) from pg_proc where pronamespace = 'public'::regnamespace) then
  raise exception '505: återställningen var inte exakt'; end if; end $j$;"""


def prov():
    yield 'begin;'
    yield from bas()
    yield FORE
    yield MIG
    yield SJALV
    yield """do $r$ begin if exists (select from fore f join pg_proc p on p.oid = f.oid where p.proowner <> f.proowner
      or p.proacl::text is distinct from f.acl) then raise exception '505: ägare eller rättigheter ändrades'; end if; end $r$;"""
    yield BETEENDE
    yield ("do $i$ begin begin execute $m$" + MIG[MIG.index('do $sparr505$'):MIG.index('end $sparr505$;')] + "end $sparr505$$m$; "
           "raise exception 'andra installationen gick'; exception when others then "
           "if sqlerrm <> '505: redan installerad' then raise; end if; end; end $i$;")
    yield ATER
    yield SAMMA
    yield ATER
    yield SAMMA
    yield MIG
    yield SJALV
    # En senare ändring stoppar återställningen, en okänd källa stoppar installationen.
    yield ("create or replace function public.zeus_produktforslag_fore_plan_433() returns trigger language plpgsql as "
           "$x$ begin return new; end $x$;")
    yield ("do $n$ begin begin execute $m$" + ATER.split('drop function')[0] + "$m$; raise exception 'okänd källa återställdes'; "
           "exception when others then if sqlerrm not like '505: senare ändring i %' then raise; end if; end; end $n$;")
    yield 'rollback;'
    yield 'begin;'
    yield from bas()
    yield ("create or replace function public.zeus_produktforslag_fore_plan_433() returns trigger language plpgsql as "
           "$x$ begin return new; end $x$;")
    patch = MIG[MIG.index('create function public.zeus_forslag_nytt_mal_505'):MIG.index('create function public.zeus_selftest_nytt_forslag_505')]
    yield ("do $n$ begin begin execute $m$" + patch + "$m$; raise exception 'okänd källa godtogs'; "
           "exception when others then if sqlerrm not like '505: oväntad version av %' then raise; end if; end; end $n$;")
    yield 'rollback;'


def kor(db, rader):
    return subprocess.run(['psql', '-X', '-v', 'ON_ERROR_STOP=1', '-q', '-o', '/dev/null', '-d', db], input='\n'.join(rader),
                          text=True, capture_output=True)


def main(prefix):
    if not re.fullmatch(r'zeus_selftest(?:_[a-zA-Z0-9_]+)?', prefix):
        raise SystemExit('505 kräver en kastbar lokal zeus_selftest-databas')
    db = prefix[:35] + '_505_' + uuid4().hex[:8]
    subprocess.run(['createdb', db], check=True)
    try:
        r = kor(db, prov())
        if r.returncode:
            raise SystemExit(r.stderr)
        for namn, (a, b) in MUTATIONER.items():
            if MIG.count(a) != 1:
                raise SystemExit(f'505: mutationen {namn} hittar inte exakt en rad')
            mut = MIG.replace(a, b).replace('<> r.efter then', '<> r.efter and false then')
            r = kor(db, ['begin;', *bas(), mut, BETEENDE, 'rollback;'])
            if not r.returncode or '505: ' not in r.stderr:
                raise SystemExit(f'505: mutationen {namn} fälldes inte av beteendet: {r.stderr[-500:]}')
            print('505 mutation', namn + ':', re.search(r'505: [^\n]*', r.stderr)[0])
    finally:
        subprocess.run(['dropdb', '--if-exists', db], check=True)
    print(f'505 OK: självtest 6/6, beteende, återställning exakt, okänd källa nekad, {len(MUTATIONER)} mutationer fälls')


if __name__ == '__main__':
    main(sys.argv[1])
