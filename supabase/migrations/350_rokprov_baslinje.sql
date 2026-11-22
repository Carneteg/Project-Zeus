-- 350: rökprovets sandlåda (343) behandlas som ett projekt utanför baslinjen (237/332). Rött i drift (R1-undantag).
--
-- Läget: rökprovets första natt, 2026-11-22 00:20 UTC, föll. Raden i zeus_rokprov: steg start, avslut fel, hinder
-- "drivaren avbröts: zeus_spärr: ingen byggplan förrän ägaren har svarat Proceed på projektets baslinje". 237:s
-- timsvep (zeus_projektforstaelse_svep) skrev in sandlådan (c0a80343-…01, slug rokprov-sandlada) i baslinjen
-- (zeus_projekt_forstaelse, kalla svep) när 343 hade lagt projektet. Sandlådan har inget repo och inga ägarfiler, så
-- ingen baslinjerapport kan göras, och 343 gör varje ägarfråga om sandlådan till ett ärende hos Claude: Proceed kan
-- aldrig komma. Reproducerat i en PG16-kedja (driftens ordning, scripts/isolerat_prov.bas_ordning): svepet och sedan
-- zeus_rokprov_starta ger exakt driftens hinder.
--
-- Spärrarna i kedjan för ett projekt i baslinjen utan Proceed (senaste definitionen, prövade en i taget i kedjan):
--   a. zeus_byggplan_baslinje_guard (332; trigger före insert på zeus_byggplaner): kastar spärren ovan. Driftens fel.
--   b. zeus_byggorder_baslinje_guard (332) via zeus_projekt_baslinje_godkand (237): med bara a rättad lägger
--      zeus_byggplan_godkann_intern (229) planen men ingen order (raden blir tyst borta, händelse
--      byggorder_vantar_baslinje); natten stannar på steg plan och avgörs.
--   c. provisioneringen (186, 332:s zeus_projekt_infra_ta och zeus_projekt_infra_kontrollera via zeus_startklar_332):
--      sandlådans repo zeus-projekt/rokprov-sandlada provisioneras inte.
--   d. zeus_uppdrag_baslinje_guard (332): byggorderns uppdrag ([BYGGORDER …], projekt_id) nekas.
--   e. zeus_moln_nasta_bygge (343:s version av 339/332): ordern väljs inte. Dispatch (188) har ingen egen spärr.
--   f. Efter provisioneringen: underlaget samlas in ur det nya repot (zeus_projekt_underlag_ta och 262:s
--      zeus_underlag_start_vantar, via zeus_underlag_finns), timsvepet beställer en baslinjeanalys (ett modellanrop)
--      och rapporten blir en ägarfråga som 343 dämpar (hälsoregeln rokprov blir röd). Utan
--      repo ställer svepet frågan "varken ett läsbart repo eller ägarfiler", som 343 också dämpar.
-- b, c, d och e läser alla zeus_projekt_baslinje_godkand; f läser zeus_underlag_finns och, för frågan utan repo,
-- zeus_projekt_baslinje_godkand.
--
-- Rättningen (lösning a i uppdraget: spärren undantar exakt sandlådan, bunden till 343:s zeus_rokprov_projekt(), inte
-- till slug eller namn):
--   1. Ny hjälpfunktion zeus_rokprov_utan_baslinje_350(projekt): sant bara när projektet är zeus_rokprov_projekt()
--      (343: sandlådans fasta id; ett självtests fixtur bara utanför API:t) och projektet inte är Zeus egen cell eller
--      ett importerat repo (zeus_projekt_infra). Finns 343:s zeus_rokprov_projekt() inte (343 återställd) är svaret
--      falskt, så att grindarna aldrig går sönder och undantaget försvinner med sandlådan. Inte security definer
--      (anropas av grindarna, som är det); ingen API-roll får köra den.
--   2. zeus_projekt_baslinje_godkand (237): ... eller zeus_rokprov_utan_baslinje_350(p). Täcker b, c, d, e och
--      frågan utan repo i f.
--   3. zeus_byggplan_baslinje_guard (332): sandlådan släpps igenom som ett projekt utan baslinje (samma gren som
--      förut för projekt som inte är inskrivna). Täcker a.
--   4. zeus_underlag_finns (237): falskt för sandlådan; ingen insamling, ingen start av provisioneringen för
--      underlaget och ingen analys. Täcker f.
-- Varför inte lösning b (en fast baslinje med Proceed): en målprofil (zeus_malprofil) skrivs bara i ägarens session
-- (237:s zeus_forstaelse_guard) och är ägarens egna mål; en migration skulle behöva gå runt den vakten och skriva ett
-- påhittat ägarbeslut. Byggplanens grind kräver dessutom [BASELINE <analys>] och ett gap_steg i varje del, så 343:s
-- drivare skulle också ändras, gapet ger gapstegsfrågor och avsiktsflaggor (265), och underlaget och analysen (f)
-- skulle fortsätta. Lösning a ändrar ingen rad i någon tabell och lämnar varje annat projekts grindar oförändrade.
--
-- Ersätter (md5 av pg_get_functiondef i en PG16-kedja i driftens ordning; 237, 332 och 343 är i drift; Claude läser
-- driftens md5 med SELECT före drift-ja, och kontrollen överst stoppar vid en annan källa):
--   zeus_projekt_baslinje_godkand(uuid)  85af8653ecd2c2530e3d4f8b490cbc79 -> b77e3a542ee5f873c65a23f15f044f38
--   zeus_byggplan_baslinje_guard()       1bf0fc7940889a17dbff60aa142a57ef -> 98d4fb8335d95fd4316bf92e0ee960ec
--   zeus_underlag_finns(uuid)            d753b529452f3b3aedadd03c5a9e8c5e -> 9a028b475d60d6ccd76f2484a1afbdce
-- Ny: zeus_rokprov_utan_baslinje_350(uuid) e0e4f6bbac21da0d42682610c01b61b3, zeus_selftest_rokprov_baslinje_350() 6f4118222b499b7cf480a2d58f10d088.
-- Kräver: zeus_rokprov_projekt() med 343:s md5 6f53fed94ca96cea64934deca382455e.
-- Ägare, ACL ({postgres=X/postgres}), security definer, volatilitet och search_path för de tre är oförändrade
-- (create or replace behåller dem; revoke-satserna är originalens). Inga tabeller, rader, triggrar, inställningar
-- eller cron-jobb ändras; zeus_projekt_forstaelse och underlagskön står kvar som de är.
-- Självtest: zeus_selftest_rokprov_baslinje_350() (5 delar, rullas tillbaka, egna fixturprojekt).
-- Prov: tests/db/rokprov_baslinje_350.sh (i tests/db/selftest.sh) och tests/test_migration_350.py.
-- Återställning: supabase/rollback/350_rokprov_baslinje.sql (de tre källorna ordagrant, hjälpfunktionen och
-- självtestet bort). Återställs före 343.
-- Driftordning: kräver 237, 332 och 343 (i drift). Advisors väntas oförändrade (ingen tabell, inga nya funktioner för
-- API-rollerna; prognos).
-- Kör: select * from zeus_selftest_rokprov_baslinje_350();

-- ================================================================ 1. källkontroll (före allt; inget ändras vid ett stopp)
do $kalla350$
declare
  r record;
  v text;
begin
  if to_regclass('public.zeus_projekt_forstaelse') is null or to_regclass('public.zeus_malprofil') is null
     or to_regclass('public.zeus_projekt_infra') is null or to_regprocedure('public.zeus_startprofil_332(uuid)') is null then
    raise exception 'zeus_spärr: 350 kräver 237 och 332; ingenting ändrat';
  end if;
  if md5(pg_get_functiondef(to_regprocedure('public.zeus_rokprov_projekt()'))) is distinct from '6f53fed94ca96cea64934deca382455e' then
    raise exception 'zeus_spärr: 350 kräver 343:s zeus_rokprov_projekt(); ingenting ändrat';
  end if;
  for r in select * from (values
      ('public.zeus_projekt_baslinje_godkand(uuid)', '85af8653ecd2c2530e3d4f8b490cbc79', 'b77e3a542ee5f873c65a23f15f044f38', 's'),
      ('public.zeus_byggplan_baslinje_guard()', '1bf0fc7940889a17dbff60aa142a57ef', '98d4fb8335d95fd4316bf92e0ee960ec', 'v'),
      ('public.zeus_underlag_finns(uuid)', 'd753b529452f3b3aedadd03c5a9e8c5e', '9a028b475d60d6ccd76f2484a1afbdce', 's')) x(fn, fore, efter, vol) loop
    if to_regprocedure(r.fn) is null then
      raise exception 'zeus_spärr: 350: % saknas; ingenting ändrat', r.fn;
    end if;
    v := md5(pg_get_functiondef(to_regprocedure(r.fn)));
    if v is distinct from r.fore and v is distinct from r.efter then
      raise exception 'zeus_spärr: 350: okänd källa för % (md5 %); ingenting ändrat', r.fn, v;
    end if;
    if not exists (select 1 from pg_proc p where p.oid = to_regprocedure(r.fn)
                     and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = '{postgres=X/postgres}' and p.prosecdef
                     and p.provolatile = r.vol and p.proconfig = array['search_path=public']) then
      raise exception 'zeus_spärr: 350: oväntad ägare, ACL, security, volatilitet eller search_path för %; ingenting ändrat', r.fn;
    end if;
  end loop;
  for r in select * from (values
      ('public.zeus_rokprov_utan_baslinje_350(uuid)', 'e0e4f6bbac21da0d42682610c01b61b3'),
      ('public.zeus_selftest_rokprov_baslinje_350()', '6f4118222b499b7cf480a2d58f10d088')) x(fn, efter) loop
    if to_regprocedure(r.fn) is not null and md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter then
      raise exception 'zeus_spärr: 350: okänd källa för %; ingenting ändrat', r.fn;
    end if;
  end loop;
end $kalla350$;

-- ================================================================ 2. undantaget (ny)
-- Sant bara för rökprovets sandlåda (343:s zeus_rokprov_projekt()), aldrig för Zeus egen cell eller ett importerat repo.
create or replace function public.zeus_rokprov_utan_baslinje_350(p uuid)
returns boolean language plpgsql stable set search_path = public as $$
begin
  -- Utan 343 (återställd) finns ingen sandlåda och inget undantag.
  if p is null or to_regprocedure('public.zeus_rokprov_projekt()') is null then
    return false;
  end if;
  return p = zeus_rokprov_projekt()
     and not exists (select 1 from zeus_projekt_infra i where i.project_id = p and (i.sjalv or i.importerad));
end $$;
revoke all on function public.zeus_rokprov_utan_baslinje_350(uuid) from public, anon, authenticated, service_role;

-- ================================================================ 3. zeus_projekt_baslinje_godkand (237 med undantaget)
-- md5 85af8653ecd2c2530e3d4f8b490cbc79 -> b77e3a542ee5f873c65a23f15f044f38.
CREATE OR REPLACE FUNCTION public.zeus_projekt_baslinje_godkand(p uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select not exists (select 1 from zeus_projekt_forstaelse f where f.project_id = p)
      or exists (select 1 from zeus_malprofil m where m.project_id = p and m.status = 'gallande')
      -- 350: rökprovets sandlåda (343) har ingen baslinje att svara på.
      or zeus_rokprov_utan_baslinje_350(p)
$function$;
revoke all on function public.zeus_projekt_baslinje_godkand(uuid) from public, anon, authenticated, service_role;

-- ================================================================ 4. zeus_byggplan_baslinje_guard (332 med undantaget)
-- md5 1bf0fc7940889a17dbff60aa142a57ef -> 98d4fb8335d95fd4316bf92e0ee960ec.
CREATE OR REPLACE FUNCTION public.zeus_byggplan_baslinje_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  m zeus_malprofil;
  d jsonb;
  v_traff text;
begin
  if not exists (select 1 from zeus_projekt_forstaelse f where f.project_id = new.project_id)
     -- 350: rökprovets sandlåda (343) är som ett projekt utanför baslinjen.
     or zeus_rokprov_utan_baslinje_350(new.project_id) then
    return new;
  end if;
  m := zeus_startprofil_332(new.project_id);
  if m.id is null then
    raise exception 'zeus_spärr: ingen byggplan förrän ägaren har svarat Proceed på projektets baslinje';
  end if;
  if m.analys_id is not null and (case when m.status='utkast' then strpos(new.motivering, '[BASELINE ' || m.analys_id || ']') <> 1 else strpos(new.motivering, '[BASELINE ' || m.analys_id || ']') = 0 end) then
    raise exception 'zeus_spärr: planen hänvisar inte till den godkända baslinjen ([BASELINE %])', m.analys_id;
  end if;
  for d in select value from jsonb_array_elements(new.delar) loop
    if m.status='utkast' and not zeus_startdel_332(new.project_id,m.analys_id,d) then
      raise exception 'zeus_spärr: endast oberoende isolerade startsteg före ägarens riktningsbeslut';
    end if;
    if jsonb_typeof(d -> 'gap_steg') <> 'number'
       or not exists (select 1 from jsonb_array_elements(m.gap) s where (s ->> 'nr')::int = (d ->> 'gap_steg')::int) then
      raise exception 'zeus_spärr: del % spårar inte till ett steg i gapet (gap_steg)', d ->> 'nr';
    end if;
    if exists (select 1 from jsonb_array_elements(m.gap) s
                where (s ->> 'nr')::int = (d ->> 'gap_steg')::int and coalesce(s ->> 'typ', 'bygg') = 'agare') then
      raise exception 'zeus_spärr: del % bygger ett steg som är ägarens (BK-B/C) och ligger i beslutskön', d ->> 'nr';
    end if;
    -- Ett steg som kräver ett av ägarens steg (till exempel en skrivskyddad kontroll av live-läget) byggs först efter hans ja.
    if exists (select 1 from jsonb_array_elements(m.gap) s, jsonb_array_elements(coalesce(s -> 'kraver', '[]'::jsonb)) k
                where (s ->> 'nr')::int = (d ->> 'gap_steg')::int
                  and exists (select 1 from jsonb_array_elements(m.gap) f
                               where (f ->> 'nr')::int = (k #>> '{}')::int and f ->> 'typ' = 'agare')
                  and not exists (select 1 from zeus_agarbeslut a
                                   where a.project_id = new.project_id and a.bunt = 'gapsteg' and a.status in ('ja', 'verkstalld')
                                     and a.rubrik like '%, gapsteg ' || (k #>> '{}') || ': %')) then
      raise exception 'zeus_spärr: del % väntar på ägarens svar på ett gapsteg den kräver', d ->> 'nr';
    end if;
    v_traff := zeus_projekt_skyddad_traff(new.project_id, array(select jsonb_array_elements_text(d -> 'sokvagar')));
    if v_traff is not null then
      raise exception 'zeus_spärr: del % rör en skyddad sökväg: %', d ->> 'nr', v_traff;
    end if;
  end loop;
  return new;
end 
$function$;
revoke all on function public.zeus_byggplan_baslinje_guard() from public, anon, authenticated, service_role;

-- ================================================================ 5. zeus_underlag_finns (237 med undantaget)
-- md5 d753b529452f3b3aedadd03c5a9e8c5e -> 9a028b475d60d6ccd76f2484a1afbdce.
CREATE OR REPLACE FUNCTION public.zeus_underlag_finns(p uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  -- 350: rökprovets sandlåda (343) läses aldrig för en baslinje.
  select not zeus_rokprov_utan_baslinje_350(p) and (
         exists (select 1 from zeus_projekt_infra i where i.project_id = p and (i.importerad or zeus_underlag_repo_last(i)))
      or exists (select 1 from zeus_projektfiler f where f.project_id = p and f.anvand_i_ai and not f.radering_begard))
$function$;
revoke all on function public.zeus_underlag_finns(uuid) from public, anon, authenticated, service_role;

-- ================================================================ 6. självtest
-- Kör: select * from zeus_selftest_rokprov_baslinje_350();  Allt rullas tillbaka. Egna fixturprojekt; sandlådan pekas
-- ut med zeus.rokprov_prov_projekt (343, bara utanför API:t). Inget modellanrop, inget HTTP-anrop.
create or replace function public.zeus_selftest_rokprov_baslinje_350()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  rubriker text[] := array[
    '1. källorna och rättigheterna: de tre grindarna har 350:s källa och originalens rättigheter, ingen API-roll kör undantaget eller självtestet',
    '2. sandlådan i baslinjen utan Proceed: drivaren lägger planen och ordern (steg order), provisioneringen och molnets grindar släpper den, inget underlag läses',
    '3. ett vanligt projekt i baslinjen utan Proceed nekas som förut: ingen plan (spärren), ingen order, ingen provisionering',
    '4. bindningen: undantaget gäller inte ett importerat repo, Zeus egen cell, ett API-anrop, ett projekt utan pekare eller null',
    '5. den riktiga sandlådan: undantaget gäller den utanför API:t när den varken är Zeus egen cell eller ett importerat repo'];
  m text[] := array[null, null, null, null, null];
  rulla constant text := 'zeus_selftest_rollback';
  agare constant text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  sand constant uuid := 'c0a80343-7f3b-4d2e-9b1a-343000000001';
  ws uuid := (select id from zeus_workspaces where slug = 'projekt');
  t_in timestamptz := zeus_rokprov_sluttid((now() at time zone 'UTC')::date) - interval '2 hours';
  v_natt date := (now() at time zone 'UTC')::date;
  sparr constant text := 'zeus_spärr: ingen byggplan förrän ägaren har svarat Proceed på projektets baslinje';
  delar jsonb := jsonb_build_array(jsonb_build_object(
    'nr', 1, 'titel', 'Självtest 350', 'mal', 'Självtest 350: en markör i index.html och ett test som kräver den.',
    'klart_nar', jsonb_build_array('npm test är grönt'), 'sokvagar', jsonb_build_array('index.html', 'tests/rokprov.test.js'),
    'uppskattad_sek', 15, 'klass', 'koda-liten', 'beror_pa', '[]'::jsonb));
  pid uuid; pid2 uuid; zid uuid; ide uuid; plan uuid; o1 uuid;
  r jsonb; r2 jsonb;
  rad record;
  fn text;
  del int;
begin
  -- 1 (bara katalogen)
  if (select md5(pg_get_functiondef(p.oid)) from pg_proc p where p.oid = to_regprocedure('public.zeus_projekt_baslinje_godkand(uuid)'))
       is distinct from 'b77e3a542ee5f873c65a23f15f044f38'
     or (select md5(pg_get_functiondef(p.oid)) from pg_proc p where p.oid = to_regprocedure('public.zeus_byggplan_baslinje_guard()'))
       is distinct from '98d4fb8335d95fd4316bf92e0ee960ec'
     or (select md5(pg_get_functiondef(p.oid)) from pg_proc p where p.oid = to_regprocedure('public.zeus_underlag_finns(uuid)'))
       is distinct from '9a028b475d60d6ccd76f2484a1afbdce'
     or (select md5(pg_get_functiondef(p.oid)) from pg_proc p where p.oid = to_regprocedure('public.zeus_rokprov_utan_baslinje_350(uuid)'))
       is distinct from 'e0e4f6bbac21da0d42682610c01b61b3' then
    m[1] := 'en av grindarna eller undantaget har en annan källa än 350:s';
  else
    foreach fn in array array['public.zeus_projekt_baslinje_godkand(uuid)', 'public.zeus_byggplan_baslinje_guard()',
                              'public.zeus_underlag_finns(uuid)', 'public.zeus_rokprov_utan_baslinje_350(uuid)',
                              'public.zeus_selftest_rokprov_baslinje_350()'] loop
      if not exists (select 1 from pg_proc p where p.oid = to_regprocedure(fn)
                       and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = '{postgres=X/postgres}'
                       and p.proconfig = array['search_path=public']
                       and p.prosecdef = (fn not in ('public.zeus_rokprov_utan_baslinje_350(uuid)', 'public.zeus_selftest_rokprov_baslinje_350()')))
         or has_function_privilege('anon', fn, 'execute') or has_function_privilege('authenticated', fn, 'execute')
         or has_function_privilege('service_role', fn, 'execute') then
        m[1] := coalesce(m[1] || '; ', '') || fn || ' har andra rättigheter än väntat';
      end if;
    end loop;
  end if;

  -- 2-4: egna fixturprojekt, i ett block som rullas tillbaka.
  begin
    update zeus_installningar set varde = '100000' where nyckel = 'budget.manadstak_totalt_sek';
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = 'true' where nyckel = 'rokprov.pa';
    update zeus_installningar set varde = '20' where nyckel = 'rokprov.tak_sek_per_natt';
    update zeus_installningar set varde = '"zeus-projekt"' where nyckel = 'projekt.github_org';
    update zeus_installningar set varde = '15' where nyckel = 'bygge.order_budget_min_liten_sek';
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status, phase, next_action, slug)
    values ('Självtest 350', 'Fixtur för självtest 350. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 350.', 'selftest-rokprov-350')
    returning id into pid;
    insert into board_projects (name, thesis, status, phase, next_action, slug)
    values ('Självtest 350 vanligt', 'Fixtur för självtest 350. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 350.', 'selftest-vanligt-350')
    returning id into pid2;
    perform set_config('request.jwt.claims', '', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values (ws, 'Självtest 350', '{"sammanfattning":"Fixtur för självtest 350."}'::jsonb, 'tobias', 'godkand', pid)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla)
    values (pid, ide, 600, 0, 0, '{}', 'Fixtur för självtest 350.', 'import');
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values (ws, 'Självtest 350 vanligt', '{"sammanfattning":"Fixtur för självtest 350."}'::jsonb, 'tobias', 'godkand', pid2)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla)
    values (pid2, ide, 600, 0, 0, '{}', 'Fixtur för självtest 350.', 'import');
    -- Det vanliga projektet får en föreslagen plan innan det skrivs in, som ett projekt som fanns när baslinjen kom.
    r := zeus_byggplan_foresla(pid2, delar, 'Självtest 350: en plan för ett vanligt projekt.', null);
    -- Båda skrivs in i baslinjen som 237:s timsvep gör, utan rapport och utan målprofil (inget Proceed).
    perform zeus_forstaelse_skriv_in(pid, 'svep');
    perform zeus_forstaelse_skriv_in(pid2, 'svep');
    perform set_config('zeus.rokprov_prov_projekt', pid::text, true);
    if zeus_rokprov_projekt() is distinct from pid
       or not exists (select 1 from zeus_projekt_forstaelse f where f.project_id = pid)
       or exists (select 1 from zeus_malprofil x where x.project_id in (pid, pid2)) then
      raise exception 'fixturen är inte sandlådan i baslinjen utan Proceed';
    end if;

    -- 2
    begin
      if not zeus_rokprov_utan_baslinje_350(pid) or not zeus_projekt_baslinje_godkand(pid) or zeus_underlag_finns(pid) then
        m[2] := 'undantaget gäller inte sandlådan (undantag ' || zeus_rokprov_utan_baslinje_350(pid)::text || ', godkänd '
                || zeus_projekt_baslinje_godkand(pid)::text || ', underlag ' || zeus_underlag_finns(pid)::text || ')';
      else
        r2 := zeus_rokprov_starta(t_in);
        select * into rad from zeus_rokprov x where x.natt = v_natt and x.project_id = pid;
        plan := (r2 ->> 'plan')::uuid; o1 := (r2 ->> 'order')::uuid;
        if r2 ? 'hinder' or plan is null or o1 is null or rad.steg is distinct from 'order' or rad.hinder is not null then
          m[2] := 'drivaren gav ' || r2::text || ' och raden ' || coalesce(to_jsonb(rad)::text, 'saknas');
        elsif not exists (select 1 from zeus_byggorder o where o.id = o1 and o.plan_id = plan and o.project_id = pid and o.status = 'planerad') then
          m[2] := 'ordern lades inte för planen';
        elsif exists (select 1 from agent_events e where e.event_type = 'byggorder_vantar_baslinje' and e.data ->> 'project_id' = pid::text) then
          m[2] := 'byggorderns grind väntade på baslinjen';
        elsif not exists (select 1 from zeus_projekt_infra x where x.project_id = pid and x.repo = 'zeus-projekt/selftest-rokprov-350'
                            and not x.sjalv and not x.importerad)
              or not zeus_startklar_332(pid) or not zeus_projekt_bygg_tillatet(pid) then
          m[2] := 'provisioneringen släpper inte sandlådan';
        else
          -- Efter provisioneringen: repot finns, men underlaget läses ändå inte (ingen analys, ingen ägarfråga).
          update zeus_projekt_infra set status = 'klar' where project_id = pid;
          if zeus_underlag_finns(pid) then
            m[2] := 'sandlådans nya repo blir underlag för en baslinje';
          end if;
        end if;
      end if;
    exception when others then
      m[2] := coalesce(m[2], 'delen föll: ' || sqlerrm);
    end;

    -- 3
    begin
      if zeus_rokprov_utan_baslinje_350(pid2) or zeus_projekt_baslinje_godkand(pid2) or zeus_startklar_332(pid2) then
        m[3] := 'det vanliga projektet räknas som godkänt';
      else
        begin
          r2 := zeus_byggplan_foresla(pid2, delar, 'Självtest 350: en ny plan utan Proceed.', null);
          m[3] := 'en plan föreslogs utan Proceed';
        exception when others then
          if sqlerrm <> sparr then
            m[3] := 'planen nekades av annat skäl: ' || sqlerrm;
          end if;
        end;
        if m[3] is null then
          r2 := zeus_byggplan_godkann_intern((r ->> 'plan_id')::uuid, r ->> 'sha256');
          if r2 ->> 'forsta_order' is not null or exists (select 1 from zeus_byggorder o where o.project_id = pid2) then
            m[3] := 'en order lades utan Proceed: ' || r2::text;
          elsif not exists (select 1 from agent_events e where e.event_type = 'byggorder_vantar_baslinje' and e.data ->> 'project_id' = pid2::text) then
            m[3] := 'ordern väntade inte synligt på baslinjen';
          elsif zeus_startklar_332(pid2) then
            m[3] := 'provisioneringen släpper projektet utan Proceed';
          end if;
        end if;
      end if;
    exception when others then
      m[3] := coalesce(m[3], 'delen föll: ' || sqlerrm);
    end;

    -- 4
    begin
      perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
      if zeus_rokprov_utan_baslinje_350(pid) or zeus_projekt_baslinje_godkand(pid) then
        m[4] := 'undantaget gäller via API:t';
      end if;
      perform set_config('request.jwt.claims', agare, true);
      if m[4] is null and zeus_rokprov_utan_baslinje_350(pid) then
        m[4] := 'undantaget gäller i ägarens session';
      end if;
      perform set_config('request.jwt.claims', '', true);
      if m[4] is null and zeus_rokprov_utan_baslinje_350(null) then
        m[4] := 'undantaget gäller null';
      end if;
      perform set_config('zeus.rokprov_prov_projekt', '', true);
      if m[4] is null and (zeus_rokprov_utan_baslinje_350(pid) or zeus_projekt_baslinje_godkand(pid)) then
        m[4] := 'undantaget gäller ett projekt som inte är sandlådan';
      end if;
      perform set_config('zeus.rokprov_prov_projekt', pid::text, true);
      update zeus_projekt_infra set importerad = true where project_id = pid;
      if m[4] is null and (zeus_rokprov_utan_baslinje_350(pid) or zeus_projekt_baslinje_godkand(pid)) then
        m[4] := 'undantaget gäller ett importerat repo';
      end if;
      update zeus_projekt_infra set importerad = false where project_id = pid;
      if m[4] is null and not zeus_rokprov_utan_baslinje_350(pid) then
        m[4] := 'undantaget kom inte tillbaka för sandlådan';
      end if;
      -- Zeus egen cell (bara project-zeus kan vara den): pekas den ut som sandlåda gäller undantaget ändå inte.
      select i.project_id into zid from zeus_projekt_infra i where i.sjalv order by i.project_id limit 1;
      if zid is not null then
        perform set_config('zeus.rokprov_prov_projekt', zid::text, true);
        if m[4] is null and zeus_rokprov_projekt() = zid and zeus_rokprov_utan_baslinje_350(zid) then
          m[4] := 'undantaget gäller Zeus egen cell';
        end if;
        perform set_config('zeus.rokprov_prov_projekt', pid::text, true);
      end if;
    exception when others then
      m[4] := coalesce(m[4], 'delen föll: ' || sqlerrm);
    end;

    raise exception '%', rulla;
  exception when others then
    if sqlerrm <> rulla then
      for del in 2..4 loop
        m[del] := coalesce(m[del], 'fixturen föll: ' || sqlerrm);
      end loop;
    end if;
  end;

  -- 5 (läser bara)
  begin
    perform set_config('zeus.rokprov_prov_projekt', '', true);
    perform set_config('request.jwt.claims', '', true);
    if zeus_rokprov_utan_baslinje_350(sand) is distinct from
         not exists (select 1 from zeus_projekt_infra i where i.project_id = sand and (i.sjalv or i.importerad)) then
      m[5] := 'undantaget för den riktiga sandlådan är ' || zeus_rokprov_utan_baslinje_350(sand)::text;
    elsif zeus_rokprov_utan_baslinje_350(sand) and (not zeus_projekt_baslinje_godkand(sand) or zeus_underlag_finns(sand)) then
      m[5] := 'den riktiga sandlådan väntar fortfarande på baslinjen';
    end if;
  end;

  for del in 1..5 loop
    test := rubriker[del]; ok := m[del] is null; detalj := coalesce(m[del], 'ok'); return next;
  end loop;
end $$;
revoke all on function public.zeus_selftest_rokprov_baslinje_350() from public, anon, authenticated, service_role;

-- ================================================================ 7. efterkontroll
do $efter350$
declare
  r record;
  st record;
begin
  for r in select * from (values
      ('public.zeus_projekt_baslinje_godkand(uuid)', 'b77e3a542ee5f873c65a23f15f044f38', true, 's'),
      ('public.zeus_byggplan_baslinje_guard()', '98d4fb8335d95fd4316bf92e0ee960ec', true, 'v'),
      ('public.zeus_underlag_finns(uuid)', '9a028b475d60d6ccd76f2484a1afbdce', true, 's'),
      ('public.zeus_rokprov_utan_baslinje_350(uuid)', 'e0e4f6bbac21da0d42682610c01b61b3', false, 's'),
      ('public.zeus_selftest_rokprov_baslinje_350()', '6f4118222b499b7cf480a2d58f10d088', false, 'v')) x(fn, efter, secdef, vol) loop
    if not exists (select 1 from pg_proc p where p.oid = to_regprocedure(r.fn)
                     and md5(pg_get_functiondef(p.oid)) = r.efter
                     and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = '{postgres=X/postgres}'
                     and p.prosecdef = r.secdef and p.provolatile = r.vol and p.proconfig = array['search_path=public']) then
      raise exception '350: % har inte 350:s källa, ägare, ACL, security, volatilitet och search_path', r.fn;
    end if;
    if has_function_privilege('anon', r.fn, 'execute') or has_function_privilege('authenticated', r.fn, 'execute')
       or has_function_privilege('service_role', r.fn, 'execute') then
      raise exception '350: % kan köras av en API-roll', r.fn;
    end if;
  end loop;
  select count(*) filter (where s.ok is true) as gron, count(*) as alla,
         string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true) as roda
    into st from public.zeus_selftest_rokprov_baslinje_350() s;
  if st.alla <> 5 or st.gron <> 5 then
    raise exception '350: självtestet är %/% efter installationen: %', st.gron, st.alla, left(coalesce(st.roda, ''), 1500);
  end if;
end $efter350$;
