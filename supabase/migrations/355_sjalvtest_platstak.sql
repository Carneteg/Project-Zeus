-- 355: självtesternas fixturer oberoende av driftens platstak (028/044), bundet till självtestets egen transaktion.
-- Rött i drift (R1-undantag). Ersätter platstakets grind enforce_active_project_cap (044): BK-C, kräver Tobias drift-ja.
--
-- Läget (drift 2026-11-24 kl. 08:07 UTC, läst med SELECT och självtester i DO-block som avslutas med raise):
--   boardos.platser_fran_start 8, boardos.platser_max 10, board_slot_cap() 8 och 7 aktiva projekt sedan två idéer
--   godkändes i morse (Firecrawl 06:12 UTC och Claude-BugHunter 06:28 UTC). Bara en plats är ledig, så självtester som
--   skapar två eller fler aktiva fixturprojekt nekas av grinden:
--     zeus_selftest_rokprov_baslinje_350  2/5 (del 2, 3 och 4: "fixturen föll: Platstaket är nått: 8 av 10 ...")
--     zeus_selftest_kallrepo_import_330   3/5 (två delar: "Platstaket är nått: 8 av 10 ...")
--     zeus_selftest_frys_agarbeslut_317  20/21 (del 18: "provet föll: Platstaket är nått: 8 av 10 ...")
--   Alla 91 självtester som skapar aktiva projekt (insert i board_projects, zeus_ide_godkann eller zeus_at_test_projekt)
--   och de sex som gör det genom en hjälpare kördes; inga andra föll på taket. Nattpasset 03:15 CET (zeus_natt.pass
--   a47b2ef6, 02:15 UTC, före de två godkännandena, 5 aktiva) hade 350:s självtest 5/5; dess röda svit var
--   zeus_selftest_moln_kokopplad 8/10 ("zeus_spärr: okänd molnkörning"), en annan orsak som 355 inte rör.
--   352 (mergad, inte i drift) kör 350:s självtest som installationsvakt och stoppades därför i torrkörningen
--   ("352: 350:s självtest är 2/5 efter install"). Reproducerat i en PG16-kedja i driftens ordning med 7 av 8 platser.
--
-- Rättningen (samma syfte som 142, 143, 196, 197 och 220, som lyfte taket inom testets egen rollback; här i grinden,
-- eftersom 350:s självtest inte får ändras: 352:s källvakt kräver dess md5):
--   1. zeus_platstak_sjalvtest_355(kontext): sant bara när anropsstacken (GET DIAGNOSTICS PG_CONTEXT, mönstret från 167)
--      har en ram "PL/pgSQL function zeus_selftest_..." i början av en rad och ingen ram för en funktion vars källa
--      innehåller grindens text "Platstaket är nått" (självtester som prövar taket själva: 237:s fore265, 141, 142, och
--      i kedjan 237 och 263). Ett namn inne i en SQL-text på samma rad räknas inte. Läser bara katalogen. Beslutet är
--      bara en grovsil: en radbrytning i SQL-texten (till exempel i en kommentar) kan förfalska en ram. Det som håller
--      taket är kontrollen vid commit (punkt 3), som inte litar på beslutet.
--   2. enforce_active_project_cap: som i 044, utom att ett nytt aktivt projekt över taket släpps igenom när beslutet
--      ovan är sant; projektets id förs då in i transaktionens märkning zeus.platstak_355 (set_config lokal, som rullas
--      tillbaka med självtestets block). Under taket ändras ingenting. Taket, platserna och meddelandet är oförändrade.
--   3. zeus_platstak_commit_355 och den uppskjutna triggern zeus_platstak_355 (constraint trigger, after insert or
--      update på board_projects, deferrable initially deferred, med villkoret att raden är märkt): villkoret prövas när
--      händelsen köas, direkt efter grinden, och är den enda filtreringen. Vid commit prövas varje projekt som då var
--      märkt mot taket igen, utan undantag och utan att märkningen läses igen; att nollställa märkningen efter grinden
--      ändrar alltså ingenting. En fixtur över taket kan aldrig committas:
--      självtesterna rullar tillbaka (och med dem märkningen och triggerhändelsen), och skulle ett självtest committa
--      nekas commit med platstakets fel. En omärkt rad köar ingen händelse alls, så riktiga projekt prövas exakt som
--      förut och ingen väntande händelse stoppar en senare alter table board_projects i samma transaktion.
--   4. 343:s självtest del 9 (rött 00:00-00:20 UTC): "före första natten" prövas vid sluttiden för fixturens första
--      natt minus en minut, med hälsoregelns egen formel (343, zeus_halsa_regel_rokprov rad 696-699), i stället för
--      dagens sluttid. Inget annat i självtestet är ändrat.
-- Riktiga projekt: ett aktivt projekt över taket nekas som förut när det inte läggs inuti ett självtest. Ett projekt
-- som släpps igenom (också med en förfalskad ram) är märkt när händelsen köas och nekas vid commit. Märkningen ger
-- aldrig ett undantag: den läses bara i triggerns villkor, där den lägger till en prövning. Inga rader, inställningar,
-- tak, rättigheter eller cron-jobb ändras.
--
-- Ersätter (md5 av pg_get_functiondef i en PG16-kedja i driftens ordning; samma md5 i drift 2026-11-24, läst med SELECT):
--   enforce_active_project_cap()  7a439c9b6bb64e7c10722c10ede40105 -> 5fb89d59736727deb3e8685fcf83e944
--   zeus_selftest_rokprov_343()   5ec413aa9f52677357e84d5606492f06 -> feaff9fae55f71932c5901f63e1e96ce
-- Nya: zeus_platstak_sjalvtest_355(text) 7064ef193f0976b30718249a0450e470, zeus_platstak_commit_355() 81e3a1e52185a5fa9ed698378736ef0b,
--   zeus_selftest_platstak_355() 28b260a83c8f4ac6266337a754491d5e; triggern zeus_platstak_355 på board_projects.
-- Ägare, ACL (grinden {postgres=X/postgres,service_role=X/postgres}, 343:s självtest {postgres=X/postgres}), security
-- definer, volatilitet och search_path är oförändrade (create or replace behåller dem). De nya funktionerna kan ingen
-- API-roll köra.
-- Självtest: zeus_selftest_platstak_355() (5 delar, rullas tillbaka). Kör: select * from zeus_selftest_platstak_355();
-- Prov: tests/db/sjalvtest_platstak_355.sh (i tests/db/selftest.sh) och tests/test_migration_355.py.
-- Återställning: supabase/rollback/355_sjalvtest_platstak.sql (grinden och 343:s självtest ordagrant, triggern och de
-- nya funktionerna bort). Den går att köra med eller utan 352 i drift: 352 ersätter eller läser inget av det 355 ändrar.
-- Driftordning: kräver 044, 343 och 350 (i drift); körs före 352, vars installationsvakt kör 350:s självtest.

-- ================================================================ 1. källkontroll (före allt; inget ändras vid ett stopp)
do $kalla355$
declare
  r record;
  v text;
begin
  if to_regclass('public.board_projects') is null or to_regprocedure('public.board_slot_cap()') is null
     or to_regprocedure('public.zeus_rokprov_sluttid(date)') is null
     or to_regprocedure('public.zeus_selftest_rokprov_baslinje_350()') is null then
    raise exception 'zeus_spärr: 355 kräver 044, 343 och 350; ingenting ändrat';
  end if;
  for r in select * from (values
      ('public.enforce_active_project_cap()', '7a439c9b6bb64e7c10722c10ede40105', '5fb89d59736727deb3e8685fcf83e944',
       '{postgres=X/postgres,service_role=X/postgres}', true),
      ('public.zeus_selftest_rokprov_343()', '5ec413aa9f52677357e84d5606492f06', 'feaff9fae55f71932c5901f63e1e96ce',
       '{postgres=X/postgres}', false)) x(fn, fore, efter, acl, secdef) loop
    if to_regprocedure(r.fn) is null then
      raise exception 'zeus_spärr: 355: % saknas; ingenting ändrat', r.fn;
    end if;
    v := md5(pg_get_functiondef(to_regprocedure(r.fn)));
    if v is distinct from r.fore and v is distinct from r.efter then
      raise exception 'zeus_spärr: 355: okänd källa för % (md5 %); ingenting ändrat', r.fn, v;
    end if;
    if not exists (select 1 from pg_proc p where p.oid = to_regprocedure(r.fn)
                     and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = r.acl and p.prosecdef = r.secdef
                     and p.provolatile = 'v' and p.proconfig = array['search_path=public']) then
      raise exception 'zeus_spärr: 355: oväntad ägare, ACL, security, volatilitet eller search_path för %; ingenting ändrat', r.fn;
    end if;
  end loop;
  if (select string_agg(t.tgname, ',' order by t.tgname) from pg_trigger t
       where t.tgrelid = 'public.board_projects'::regclass and t.tgfoid = 'public.enforce_active_project_cap()'::regprocedure)
     is distinct from 'board_projects_cap' then
    raise exception 'zeus_spärr: 355: platstakets trigger board_projects_cap saknas eller är fler; ingenting ändrat';
  end if;
  for r in select * from (values
      ('public.zeus_platstak_sjalvtest_355(text)', '7064ef193f0976b30718249a0450e470'),
      ('public.zeus_platstak_commit_355()', '81e3a1e52185a5fa9ed698378736ef0b'),
      ('public.zeus_selftest_platstak_355()', '28b260a83c8f4ac6266337a754491d5e')) x(fn, efter) loop
    if to_regprocedure(r.fn) is not null and md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter then
      raise exception 'zeus_spärr: 355: okänd källa för %; ingenting ändrat', r.fn;
    end if;
  end loop;
  if exists (select 1 from pg_trigger t where t.tgrelid = 'public.board_projects'::regclass and t.tgname = 'zeus_platstak_355'
               and t.tgfoid <> coalesce(to_regprocedure('public.zeus_platstak_commit_355()'), 0)) then
    raise exception 'zeus_spärr: 355: en annan trigger heter zeus_platstak_355; ingenting ändrat';
  end if;
end $kalla355$;

-- ================================================================ 2. beslutet (ny)
-- Sant bara inuti ett självtest som inte prövar taket självt. p_kontext är GET DIAGNOSTICS PG_CONTEXT i grinden.
-- En ram är en rad som börjar med "PL/pgSQL function <namn>(" eller "SQL function "<namn>""; text i en SQL-sats
-- ("SQL statement ...") på samma rad räknas inte, men en radbrytning i SQL-texten kan förfalska en ram. Beslutet är
-- därför bara en grovsil; kontrollen vid commit (4) håller taket. Bara funktioner i public.
create or replace function public.zeus_platstak_sjalvtest_355(p_kontext text)
returns boolean language sql stable set search_path = public as $$
  with ramar as (
    select coalesce(m[1], m[2]) as namn
      from regexp_matches(coalesce(p_kontext, ''),
                          '(?:^|\n)(?:PL/pgSQL function (?:public\.)?([a-z0-9_]+)\(|SQL function "([a-z0-9_]+)")', 'g') m)
  select exists (select 1 from ramar r where r.namn like 'zeus\_selftest\_%')
     and not exists (select 1 from ramar r join pg_proc p on p.proname = r.namn and p.pronamespace = 'public'::regnamespace
                      where r.namn not in ('enforce_active_project_cap', 'zeus_platstak_sjalvtest_355', 'zeus_platstak_commit_355')
                        and strpos(p.prosrc, 'Platstaket är nått') > 0)
$$;
revoke all on function public.zeus_platstak_sjalvtest_355(text) from public, anon, authenticated, service_role;

-- ================================================================ 3. grinden (044, med självtestets undantag)
CREATE OR REPLACE FUNCTION public.enforce_active_project_cap()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare active_count int; cap int; maxtak int := zeus_boardos_tal('boardos.platser_max')::int; v_kontext text;
begin
  if new.status = 'aktiv' then
    select count(*) into active_count from board_projects
    where status = 'aktiv' and id <> new.id;
    cap := public.board_slot_cap();
    if active_count >= cap then
      -- 355: ett självtests egen fixtur (inuti zeus_selftest_*, inte ett självtest av taket) släpps igenom och märks i
      -- transaktionen; zeus_platstak_commit_355 prövar den mot taket igen vid commit, utan undantag.
      get diagnostics v_kontext = pg_context;
      if not public.zeus_platstak_sjalvtest_355(v_kontext) then
        raise exception 'Platstaket är nått: % av % platser är öppna och alla är upptagna. En ny plats öppnas när ett projekt får sin första verifierade intäkt. Pausa eller döda ett projekt först.', cap, maxtak;
      end if;
      perform set_config('zeus.platstak_355', coalesce(current_setting('zeus.platstak_355', true), '') || new.id::text || ',', true);
    end if;
  end if;
  new.updated_at := now();
  if new.status in ('dödad') and new.closed_at is null then
    new.closed_at := now();
  end if;
  return new;
end $function$;

-- ================================================================ 4. kontrollen vid commit (ny)
-- Varje projekt som grinden släppte igenom över taket prövas igen vid commit, utan undantag. Triggerns villkor (att
-- raden är märkt i zeus.platstak_355) prövas när händelsen köas och är den enda filtreringen; märkningen läses inte
-- igen här, så den som nollställer den efter grinden kommer inte förbi taket.
create or replace function public.zeus_platstak_commit_355()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare active_count int; cap int; maxtak int;
begin
  if not exists (select 1 from board_projects b where b.id = new.id and b.status = 'aktiv') then
    return null;
  end if;
  select count(*) into active_count from board_projects where status = 'aktiv' and id <> new.id;
  cap := public.board_slot_cap();
  maxtak := zeus_boardos_tal('boardos.platser_max')::int;
  if active_count >= cap then
    raise exception 'Platstaket är nått: % av % platser är öppna och alla är upptagna. En ny plats öppnas när ett projekt får sin första verifierade intäkt. Pausa eller döda ett projekt först.', cap, maxtak;
  end if;
  return null;
end $$;
revoke all on function public.zeus_platstak_commit_355() from public, anon, authenticated, service_role;

drop trigger if exists zeus_platstak_355 on public.board_projects;
-- Villkoret prövas när händelsen köas (efter grinden) och gör att bara märkta rader köar en händelse: utan märkning
-- lämnar triggern ingen väntande händelse (en väntande händelse stoppar till exempel alter table board_projects senare
-- i samma transaktion). En köad händelse prövas vid commit oavsett vad märkningen är då.
create constraint trigger zeus_platstak_355 after insert or update on public.board_projects
  deferrable initially deferred for each row
  when (strpos(coalesce(current_setting('zeus.platstak_355', true), ''), new.id::text || ',') > 0)
  execute function public.zeus_platstak_commit_355();

-- ================================================================ 5. 343:s självtest (del 9 räknar från fixturens första natt)
CREATE OR REPLACE FUNCTION public.zeus_selftest_rokprov_343()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  namn text[] := array[
    '1. rättigheter och registrering: ingen API-roll kör rökprovets funktioner, vyn bara service_role, triggrarna i rätt ordning, inställningarna, åtta hälsoregler, cron-scheman som hälsan tolkar, de nio ersatta källorna',
    '2. sandlådan: projektet, idén och mandatet (utan publicera, med byggbudget), inget systemkarteuppdrag, stoppförslagen förmarkerade, bindningen gäller bara utanför API:t',
    '3. Mingle: projektet mingle med importerat repo Carneteg/Mingle har en rad i zeus_projektbyggen med en adress',
    '4. drivaren: en natt ger en godkänd plan med en del (15 kr) och en planerad order med nattens markör; en andra start gör ingenting; avstängt och nödstopp startar inget; ingen plan köps och ingen fråga ställs',
    '5. bindningen: Carneteg/zeus-produkter, ett importerat repo, Zeus egen cell, ett annat repo, ett pausat projekt, en tom organisation och organisationen Carneteg nekas; en nekad natt får en rad med hindret och ingen plan',
    '6. stegen: order, moln, bygge, pr och mergad läses ur ordern och molnkörningen och sparas av svepet; en begärd körning räknas med hela tidsgränsen; ett nått steg backar inte',
    '7. taket: reservationer upp till taket går igenom, nästa nekas (budget_spärr), en molnkörning som inte ryms nekas och väljs inte (räknad med orderns tidsgräns, 51 min med 30 godkända), en överhoppad modell och ett annat projekts uppdrag räknas inte; svepet stoppar ordern, ersätter planen och avbryter uppdraget',
    '8. svepet: natten står öppen före sluttiden, stängs efter den (ordern stoppad, planen ersatt), en andra gång ändras inget, en avgjord natt stängs direkt, en plan utanför natten stängs, och en äldre öppen natt stänger inte den nya nattens order',
    '9. hälsoregeln: grön när målet nåddes och före första natten, röd när natten saknas, när den inte nådde målet (med steget som brast), när taket nåddes och när sandlådan inte går att använda; tyst när rökprovet är av; svepet ger ett ärende hos Claude och ingen fråga',
    '10. inga ägarfrågor: en fråga om sandlådan (också med kostnad, via en order i texten eller nattens deltitel) blir ett ärende hos Claude och ingen rad; en annan fråga, och en fråga i en bunt som också nämner ett annat projekts order, släpps in; stoppvakten och planeringen hoppar över sandlådan'];
  fel text[] := array_fill(null::text, array[10]);
  notis text[] := array_fill(null::text, array[10]);
  v_sand constant uuid := 'c0a80343-7f3b-4d2e-9b1a-343000000001';
  v_natt date := (now() at time zone 'UTC')::date;
  t_in timestamptz := zeus_rokprov_sluttid((now() at time zone 'UTC')::date) - interval '2 hours';
  t_ut timestamptz := zeus_rokprov_sluttid((now() at time zone 'UTC')::date) + interval '1 minute';
  t_fore timestamptz;
  pid uuid;
  ide uuid;
  ws uuid := (select id from zeus_workspaces where slug = 'projekt');
  plan uuid;
  o1 uuid;
  tk uuid;
  t2 uuid;
  pid2 uuid;
  o2 uuid;
  q uuid;
  a uuid;
  r jsonb;
  n int;
  n2 int;
  v text;
  i int;
  rad record;
  pr zeus_model_prices;
  rulla text := 'självtest 343: rullas tillbaka';
begin
  perform set_config('zeus.rokprov_prov_projekt', '', true);

  -- 1
  begin
    if exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace
                 and (p.proname like 'zeus\_rokprov\_%' or p.proname in ('zeus_halsa_regel_rokprov', 'zeus_selftest_rokprov_343'))
                 and (has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute')
                      or has_function_privilege('service_role', p.oid, 'execute'))) then
      fel[1] := 'en av rökprovets funktioner kan köras av en API-roll';
    elsif has_table_privilege('service_role', 'zeus_rokprov', 'select') or has_table_privilege('authenticated', 'zeus_rokprov', 'select')
       or has_table_privilege('authenticated', 'zeus_rokprov_lage', 'select') or has_table_privilege('anon', 'zeus_rokprov_lage', 'select')
       or not has_table_privilege('service_role', 'zeus_rokprov_lage', 'select')
       or has_table_privilege('service_role', 'zeus_rokprov_lage', 'insert') then
      fel[1] := 'tabellen eller vyn har fel rättigheter';
    elsif (select count(*) from pg_trigger t where t.tgrelid = 'zeus_vaxel_log'::regclass and not t.tgisinternal
              and t.tgname = 'zeus_vaxel_zzz_rokprov_tak' and t.tgenabled = 'O' and t.tgtype = 7) <> 1
       or exists (select 1 from pg_trigger t where t.tgrelid = 'zeus_vaxel_log'::regclass and not t.tgisinternal
                    and (t.tgtype & 2) = 2 and (t.tgtype & 4) = 4 and t.tgname > 'zeus_vaxel_zzz_rokprov_tak') then
      fel[1] := 'takets trigger saknas, är avstängd eller går inte sist';
    elsif (select count(*) from pg_trigger t where t.tgrelid = 'zeus_moln_korningar'::regclass and not t.tgisinternal
              and t.tgname = 'zeus_moln_zz_rokprov_tak' and t.tgenabled = 'O' and t.tgtype = 7) <> 1
       or not exists (select 1 from pg_trigger t where t.tgrelid = 'zeus_moln_korningar'::regclass and t.tgname = 'zeus_moln_z_parallel_guard')
       or exists (select 1 from pg_trigger t where t.tgrelid = 'zeus_moln_korningar'::regclass and not t.tgisinternal
                    and (t.tgtype & 2) = 2 and (t.tgtype & 4) = 4 and t.tgname > 'zeus_moln_zz_rokprov_tak') then
      fel[1] := 'molnkörningarnas tak-trigger saknas, är avstängd eller går inte sist';
    elsif (select count(*) from pg_trigger t where t.tgrelid = 'zeus_agarbeslut'::regclass and not t.tgisinternal
              and t.tgname = 'zeus_agarbeslut_q_rokprov_343' and t.tgenabled = 'O' and t.tgtype = 7) <> 1
       or not ('zeus_agarbeslut_projekt_fran_plan' < 'zeus_agarbeslut_q_rokprov_343' and 'zeus_agarbeslut_q_rokprov_343' < 'zeus_agarbeslut_routning')
       or not exists (select 1 from pg_trigger t where t.tgrelid = 'zeus_agarbeslut'::regclass and t.tgname = 'zeus_agarbeslut_routning')
       or not exists (select 1 from pg_trigger t where t.tgrelid = 'zeus_agarbeslut'::regclass and t.tgname = 'zeus_agarbeslut_projekt_fran_plan') then
      fel[1] := 'frågornas trigger saknas, är avstängd eller ligger i fel ordning';
    elsif (select string_agg(i2.nyckel || ':' || i2.typ, ',' order by i2.nyckel) from zeus_installningar i2 where i2.nyckel like 'rokprov.%')
          is distinct from 'rokprov.mal_steg:text,rokprov.pa:bool,rokprov.tak_sek_per_natt:heltal' then
      fel[1] := 'inställningarna: ' || coalesce((select string_agg(i2.nyckel, ',') from zeus_installningar i2 where i2.nyckel like 'rokprov.%'), 'inga');
    elsif cardinality(zeus_halsa_regelnamn()) <> 8 or (zeus_halsa_regelnamn())[8] <> 'rokprov'
       or zeus_halsa_rubrik('rokprov') <> 'Nattens rökprov' then
      fel[1] := 'hälsoregeln rokprov är inte registrerad som den åttonde regeln';
    elsif zeus_halsa_cron_minuter('20 0 * * *') is distinct from 1440 or zeus_halsa_cron_minuter('*/5 * * * *') is distinct from 5 then
      fel[1] := 'hälsan tolkar inte rökprovets cron-scheman';
    else
      for rad in select * from (values
          ('zeus_nasta_plan_hinder(uuid)', 'ea1bf7abaa1b8ea57a1211035ed16bcb'),
          ('zeus_stoppvakt()', 'cf4a3a682a3c029d9b0eed4be5b6df3d'),
          ('zeus_projekt_dispatch()', '20ae529d987c69022ca80652abd2b48f'),
          ('zeus_projekt_komponent_dispatch()', '4b7e9cd2e22d771e61b1a61d0e7af168'),
          ('zeus_halsa_regelnamn()', '71d0b5f5dccce6c6332bc52212c7420b'),
          ('zeus_halsa_rubrik(text)', '312bf6fab58de3bcd4263a97e96d7711'),
          ('zeus_halsa_fynd(timestamp with time zone)', 'beca5dc06516fd77e982a03d0e2681d4'),
          ('zeus_selftest_halsa_341()', '8b7873bd9cfc6829c474da292aa47ab7'),
          ('zeus_moln_nasta_bygge()', '6a8c7d05d062e8435ca45123d1c559d7')) x(fn, m) loop
        if md5(pg_get_functiondef(to_regprocedure('public.' || rad.fn))) is distinct from rad.m then
          fel[1] := coalesce(fel[1] || '; ', '') || rad.fn || ' har inte 343:s källa';
        end if;
      end loop;
    end if;
    if fel[1] is null and to_regclass('cron.job') is not null then
      execute $q$select string_agg(j.jobname || '=' || j.schedule || '=' || j.active, ',' order by j.jobname)
                   from cron.job j where j.jobname in ('zeus-rokprov-start', 'zeus-rokprov-svep')$q$ into v;
      if v is distinct from 'zeus-rokprov-start=20 0 * * *=true,zeus-rokprov-svep=*/5 * * * *=true' then
        fel[1] := 'cron: ' || coalesce(v, 'inga jobb');
      end if;
    end if;
  exception when others then fel[1] := sqlerrm;
  end;

  -- 2
  begin
    if not exists (select 1 from board_projects p where p.id = v_sand and p.slug = 'rokprov-sandlada') then
      fel[2] := 'sandlådans projekt finns inte med slugen rokprov-sandlada';
    elsif not exists (select 1 from zeus_projektmandat m join zeus_ideer i2 on i2.id = m.ide_id
                       where m.project_id = v_sand and m.budget_bygge_sek > 0 and not ('publicera' = any (m.mandat))
                         and m.kalla = 'import' and i2.project_id = v_sand and i2.status = 'godkand') then
      fel[2] := 'sandlådans idé eller mandat saknas, saknar byggbudget eller har publicera';
    elsif exists (select 1 from agent_tasks t where t.source = 'systemkarta' and t.goal like '%[SYSTEMKARTA] ' || v_sand::text || '%'
                    and t.status in ('pending', 'claimed', 'running', 'waiting_approval')) then
      fel[2] := 'ett systemkarteuppdrag för sandlådan väntar eller körs';
    elsif (select count(distinct l.kriterium) from zeus_stoppforslag_logg l where l.project_id = v_sand
              and l.kriterium in ('bevis_saknas', 'ingen_efterfragan', 'ingen_intakt', 'lag_intakt')) <> 4 then
      fel[2] := 'stoppförslagen är inte förmarkerade';
    elsif exists (select 1 from zeus_projekt_infra x where x.project_id = v_sand
                    and (x.sjalv or x.importerad or lower(split_part(x.repo, '/', 1)) = 'carneteg')) then
      fel[2] := 'sandlådans infra pekar på Zeus egen cell, ett importerat repo eller Carneteg';
    elsif zeus_rokprov_projekt() <> v_sand then
      fel[2] := 'zeus_rokprov_projekt ger inte sandlådan';
    else
      -- Via API:t (en roll i JWT) gäller aldrig provvärdet.
      perform set_config('zeus.rokprov_prov_projekt', gen_random_uuid()::text, true);
      perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
      if zeus_rokprov_projekt() <> v_sand then
        fel[2] := 'provvärdet för projektet gällde via API:t';
      end if;
      perform set_config('request.jwt.claims', '', true);
      if fel[2] is null and zeus_rokprov_projekt() = v_sand then
        fel[2] := 'provvärdet för projektet gällde inte utanför API:t';
      end if;
      perform set_config('zeus.rokprov_prov_projekt', '', true);
      -- Med en giltig organisation och ett aktivt projekt har sandlådan inget hinder.
      update zeus_installningar set varde = '"zeus-projekt"' where nyckel = 'projekt.github_org';
      if fel[2] is null and exists (select 1 from board_projects p where p.id = v_sand and p.status = 'aktiv'
                                      and p.phase not in ('Pausat', 'Avvecklat') and not zeus_projekt_pausar(p.id))
         and not exists (select 1 from zeus_projekt_infra x where x.project_id = v_sand and x.status = 'blockerad')
         and zeus_rokprov_hinder(v_sand) is not null then
        fel[2] := 'sandlådan har ett hinder: ' || zeus_rokprov_hinder(v_sand);
      end if;
    end if;
    raise exception '%', rulla;
  exception when others then
    if sqlerrm <> rulla then fel[2] := coalesce(fel[2], sqlerrm); end if;
  end;
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.rokprov_prov_projekt', '', true);

  -- 3
  begin
    select string_agg(p.id::text, ',') into v
      from board_projects p join zeus_projekt_infra x on x.project_id = p.id
     where p.slug = 'mingle' and x.importerad and not x.sjalv and x.repo = 'Carneteg/Mingle'
       and not exists (select 1 from zeus_projektbyggen b where b.project_id = p.id and b.slug = 'mingle' and b.url ~ '^https://');
    if v is not null then
      fel[3] := 'Mingle saknar raden i zeus_projektbyggen med en adress';
    end if;
  exception when others then fel[3] := sqlerrm;
  end;

  -- 4-10: fixturen, ett eget projekt som pekas ut som sandlåda
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '100000' where nyckel = 'budget.manadstak_totalt_sek';
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = 'true' where nyckel = 'rokprov.pa';
    update zeus_installningar set varde = '20' where nyckel = 'rokprov.tak_sek_per_natt';
    update zeus_installningar set varde = '"pr"' where nyckel = 'rokprov.mal_steg';
    update zeus_installningar set varde = '"zeus-projekt"' where nyckel = 'projekt.github_org';
    update zeus_installningar set varde = '15' where nyckel = 'bygge.order_budget_min_liten_sek';
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status, phase, next_action, slug)
    values ('Självtest 343', 'Fixtur för självtest 343. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 343.', 'selftest-rokprov-343')
    returning id into pid;
    perform set_config('request.jwt.claims', '', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values (ws, 'Självtest 343', '{"sammanfattning":"Fixtur för självtest 343."}'::jsonb, 'tobias', 'godkand', pid)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla)
    values (pid, ide, 600, 0, 0, '{}', 'Fixtur för självtest 343.', 'import');
    perform set_config('zeus.rokprov_prov_projekt', pid::text, true);
    if zeus_rokprov_projekt() <> pid then
      raise exception 'fixturprojektet pekas inte ut som sandlåda';
    end if;

    -- 4
    begin
      update zeus_installningar set varde = 'false' where nyckel = 'rokprov.pa';
      r := zeus_rokprov_starta(t_in);
      if r is distinct from '{"av": true}'::jsonb or exists (select 1 from zeus_rokprov x where x.project_id = pid) then
        fel[4] := 'avstängt rökprov startade: ' || r::text;
      end if;
      update zeus_installningar set varde = 'true' where nyckel = 'rokprov.pa';
      update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
      r := zeus_rokprov_starta(t_in);
      if fel[4] is null and (r is distinct from '{"nodstopp": true}'::jsonb or exists (select 1 from zeus_rokprov x where x.project_id = pid)) then
        fel[4] := 'nödstoppet stoppade inte starten: ' || r::text;
      end if;
      update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
      r := zeus_rokprov_starta(t_in);
      plan := (r ->> 'plan')::uuid; o1 := (r ->> 'order')::uuid;
      select * into rad from zeus_rokprov x where x.natt = v_natt and x.project_id = pid;
      if fel[4] is not null then
        null;
      elsif plan is null or o1 is null or rad.plan_id is distinct from plan or rad.order_id is distinct from o1
         or rad.steg <> 'order' or rad.avslutad_at is not null or rad.markor !~ ('^rokprov-' || to_char(v_natt, 'YYYYMMDD') || '-[0-9a-f]{8}$') then
        fel[4] := 'starten gav ' || r::text || ' och raden ' || coalesce(to_jsonb(rad)::text, 'saknas');
      elsif not exists (select 1 from zeus_byggplaner b where b.id = plan and b.project_id = pid and b.status = 'godkand'
                          and jsonb_array_length(b.delar) = 1 and b.total_sek = 15 and b.foreslagen_av_task is null) then
        fel[4] := 'planen är inte godkänd med en del på 15 kr';
      elsif not exists (select 1 from zeus_byggorder o where o.id = o1 and o.plan_id = plan and o.project_id = pid and o.status = 'planerad'
                          and o.budget_sek = 15 and o.sokvagar = array['index.html', 'tests/rokprov.test.js']
                          and o.titel = 'Rökprovets nattmarkör ' || v_natt and position(rad.markor in o.mal) > 0
                          and cardinality(o.klart_nar) = 2) then
        fel[4] := 'ordern har fel form: ' || coalesce((select to_jsonb(o)::text from zeus_byggorder o where o.id = o1), 'saknas');
      elsif zeus_rokprov_nadd(plan) <> 'order' then
        fel[4] := 'nått steg efter starten: ' || zeus_rokprov_nadd(plan);
      elsif not exists (select 1 from zeus_projekt_infra x where x.project_id = pid and x.repo = 'zeus-projekt/selftest-rokprov-343'
                          and not x.sjalv and not x.importerad) or zeus_rokprov_hinder(pid) is not null then
        fel[4] := 'provisioneringen köades inte i projektets eget repo: ' || coalesce(zeus_rokprov_hinder(pid), 'ingen rad');
      else
        r := zeus_rokprov_starta(t_in);
        if r ->> 'redan' is distinct from 'true' or (select count(*) from zeus_byggplaner b where b.project_id = pid) <> 1
           or (select count(*) from zeus_rokprov x where x.project_id = pid) <> 1 then
          fel[4] := 'en andra start samma natt gjorde något: ' || r::text;
        elsif exists (select 1 from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || pid::text || ']%') then
          fel[4] := 'ett planeringsuppdrag lades för sandlådan';
        elsif exists (select 1 from zeus_agarbeslut b where b.project_id = pid) then
          fel[4] := 'en ägarfråga ställdes om sandlådan';
        elsif exists (select 1 from agent_tasks t where t.projekt_id = pid and t.source = 'projekt' and t.goal like '[TEXTLÄGE] [PROJEKT]%') then
          fel[4] := 'ett projektuppdrag (zeus-produkter) lades för sandlådan';
        end if;
      end if;
      raise exception '%', rulla;
    exception when others then if sqlerrm <> rulla then fel[4] := coalesce(fel[4], sqlerrm); end if;
    end;

    -- 5
    begin
      insert into zeus_projekt_infra (project_id, slug, repo, team_id, status)
      values (pid, 'selftest-rokprov-343', 'Carneteg/zeus-produkter', 'team_selftest', 'klar');
      if coalesce(zeus_rokprov_hinder(pid), '') not like 'sandlådans repo är Carneteg/zeus-produkter%' then
        fel[5] := 'Carneteg/zeus-produkter: ' || coalesce(zeus_rokprov_hinder(pid), 'inget hinder');
      end if;
      r := zeus_rokprov_starta(t_in);
      if fel[5] is null and (r ->> 'hinder' is null or exists (select 1 from zeus_byggplaner b where b.project_id = pid)
           or not exists (select 1 from zeus_rokprov x where x.natt = v_natt and x.project_id = pid and x.avslut = 'hinder'
                            and x.steg = 'start' and x.plan_id is null and x.hinder like 'sandlådans repo är%')) then
        fel[5] := 'en nekad natt: ' || r::text;
      end if;
      update zeus_projekt_infra set repo = 'zeus-projekt/nagot-annat' where project_id = pid;
      if fel[5] is null and coalesce(zeus_rokprov_hinder(pid), '') not like 'sandlådans repo är zeus-projekt/nagot-annat%' then
        fel[5] := 'ett annat repo: ' || coalesce(zeus_rokprov_hinder(pid), 'inget hinder');
      end if;
      update zeus_projekt_infra set repo = 'Carneteg/Mingle', importerad = true where project_id = pid;
      if fel[5] is null and coalesce(zeus_rokprov_hinder(pid), '') not like 'sandlådans infra är ett importerat repo%' then
        fel[5] := 'ett importerat repo: ' || coalesce(zeus_rokprov_hinder(pid), 'inget hinder');
      end if;
      update zeus_projekt_infra set repo = 'zeus-projekt/selftest-rokprov-343', importerad = false where project_id = pid;
      if fel[5] is null and zeus_rokprov_hinder(pid) is not null then
        fel[5] := 'projektets eget repo nekades: ' || zeus_rokprov_hinder(pid);
      end if;
      update zeus_installningar set varde = '""' where nyckel = 'projekt.github_org';
      if fel[5] is null and coalesce(zeus_rokprov_hinder(pid), '') not like 'projekt.github_org%' then
        fel[5] := 'en tom organisation: ' || coalesce(zeus_rokprov_hinder(pid), 'inget hinder');
      end if;
      update zeus_installningar set varde = '"Carneteg"' where nyckel = 'projekt.github_org';
      if fel[5] is null and coalesce(zeus_rokprov_hinder(pid), '') not like 'projekt.github_org%' then
        fel[5] := 'organisationen Carneteg: ' || coalesce(zeus_rokprov_hinder(pid), 'inget hinder');
      end if;
      update zeus_installningar set varde = '"zeus-projekt"' where nyckel = 'projekt.github_org';
      -- Zeus egen cell (raden med sjalv, Carneteg/Project-Zeus). 228:s vakt binder sjalv till projektet project-zeus,
      -- som slugkontrollen redan nekar; provet sätter därför markeringen på fixturens rad med triggrarna avstängda för
      -- två satser (session_replication_role, bara i den här deltransaktionen). Får rollen inte sätta värdet (42501,
      -- fångat i en egen deltransaktion kring just det anropet) hoppas fallet över och utfallet säger det;
      -- databasprovet (tests/db/rokprov_343.sh) kör det alltid.
      begin
        begin
          perform set_config('session_replication_role', 'replica', true);
        exception when insufficient_privilege then
          notis[5] := 'ok; Zeus egen cell: hoppat (42501)';
        end;
        if notis[5] is null then
          update zeus_projekt_infra set sjalv = false where sjalv and project_id <> pid;
          update zeus_projekt_infra set repo = 'Carneteg/Project-Zeus', slug = 'project-zeus', sjalv = true where project_id = pid;
          perform set_config('session_replication_role', 'origin', true);
          if fel[5] is null and zeus_rokprov_hinder(pid) is distinct from 'sandlådans infra är Zeus egen cell' then
            fel[5] := 'Zeus egen cell: ' || coalesce(zeus_rokprov_hinder(pid), 'inget hinder');
          end if;
        end if;
        raise exception '%', rulla;
      exception when others then
        if sqlerrm <> rulla then fel[5] := coalesce(fel[5], 'Zeus egen cell: ' || sqlerrm); end if;
      end;
      update board_projects set status = 'pausad' where id = pid;
      if fel[5] is null and coalesce(zeus_rokprov_hinder(pid), '') not like 'sandlådans projekt är inte aktivt%' then
        fel[5] := 'ett pausat projekt: ' || coalesce(zeus_rokprov_hinder(pid), 'inget hinder');
      end if;
      if fel[5] is null and coalesce(zeus_rokprov_hinder(gen_random_uuid()), '') <> 'sandlådans projekt finns inte' then
        fel[5] := 'ett projekt som inte finns nekades inte';
      end if;
      raise exception '%', rulla;
    exception when others then if sqlerrm <> rulla then fel[5] := coalesce(fel[5], sqlerrm); end if;
    end;

    -- 6
    begin
      r := zeus_rokprov_starta(t_in);
      plan := (r ->> 'plan')::uuid; o1 := (r ->> 'order')::uuid;
      -- En begärd molnkörning: steget moln, uppdraget hör till sandlådan, och körningen räknas med hela tidsgränsen.
      update zeus_installningar set varde = '30' where nyckel = 'bygge.tid_auto_max_min';
      update zeus_installningar set varde = '8' where nyckel = 'moln.ore_per_minut';
      insert into agent_tasks (goal, workspace_id, status)
      values ('Självtest 343: molnkörningens uppdrag', ws, 'pending')
      returning id into tk;
      perform set_config('zeus.moln_korning_fn', '1', true);
      insert into zeus_moln_korningar (task_id, forsok, byggorder_id) values (tk, 0, o1);
      perform set_config('zeus.moln_korning_fn', '', true);
      r := zeus_rokprov_svep(t_in);
      select * into rad from zeus_rokprov x where x.natt = v_natt and x.project_id = pid;
      if rad.steg <> 'moln' or rad.kostnad_sek <> 2.40 or not zeus_rokprov_ar_uppdrag(tk, pid) then
        fel[6] := 'en begärd molnkörning gav steget ' || rad.steg || ' och kostnaden ' || rad.kostnad_sek;
      end if;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'byggs' where id = o1;
      perform set_config('zeus.byggorder_fn', '', true);
      r := zeus_rokprov_svep(t_in);
      if fel[6] is null and (select x.steg from zeus_rokprov x where x.natt = v_natt and x.project_id = pid) <> 'bygge' then
        fel[6] := 'en order som byggs gav steget ' || (select x.steg from zeus_rokprov x where x.natt = v_natt and x.project_id = pid);
      end if;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'granskas' where id = o1;
      perform set_config('zeus.byggorder_fn', '', true);
      r := zeus_rokprov_svep(t_in);
      if fel[6] is null and (select x.steg || coalesce(x.avslut, '') from zeus_rokprov x where x.natt = v_natt and x.project_id = pid) <> 'pr' then
        fel[6] := 'en inlämnad order gav ' || (select x.steg || coalesce(x.avslut, '') from zeus_rokprov x where x.natt = v_natt and x.project_id = pid);
      end if;
      -- Underkänd med PR: steget pr står kvar (läst ur pr_nummer), och ett nått steg backar inte när ordern stoppas.
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'planerad', pr_nummer = 343 where id = o1;
      perform set_config('zeus.byggorder_fn', '', true);
      if fel[6] is null and zeus_rokprov_nadd(plan) <> 'pr' then
        fel[6] := 'en order med PR-nummer gav steget ' || zeus_rokprov_nadd(plan);
      end if;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set pr_nummer = null where id = o1;
      perform set_config('zeus.byggorder_fn', '', true);
      r := zeus_rokprov_svep(t_in);
      if fel[6] is null and (zeus_rokprov_nadd(plan) <> 'moln'
                             or (select x.steg from zeus_rokprov x where x.natt = v_natt and x.project_id = pid) <> 'pr') then
        fel[6] := 'ett nått steg backade: ' || (select x.steg from zeus_rokprov x where x.natt = v_natt and x.project_id = pid);
      end if;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'godkand' where id = o1;
      perform set_config('zeus.byggorder_fn', '', true);
      r := zeus_rokprov_svep(t_in);
      if fel[6] is null and ((select x.steg || ':' || coalesce(x.avslut, '') from zeus_rokprov x where x.natt = v_natt and x.project_id = pid) <> 'mergad:klar'
                             or (select b.status from zeus_byggplaner b where b.id = plan) = 'ersatt'
                             or (select o.status from zeus_byggorder o where o.id = o1) <> 'godkand') then
        fel[6] := 'en godkänd order gav ' || (select x.steg || ':' || coalesce(x.avslut, '') from zeus_rokprov x where x.natt = v_natt and x.project_id = pid)
                  || ', plan ' || (select b.status from zeus_byggplaner b where b.id = plan);
      end if;
      raise exception '%', rulla;
    exception when others then if sqlerrm <> rulla then fel[6] := coalesce(fel[6], sqlerrm); end if;
    end;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.moln_korning_fn', '', true);

    -- 7
    begin
      select * into pr from zeus_model_prices x
       where x.aktiv and x.provider = 'anthropic' and x.tier <> 'abonnemang'
         and exists (select 1 from zeus_workspaces w where w.id = ws and x.provider = any (w.tillatna_leverantorer))
         and coalesce((zeus_modellanslutning_gate_intern_279(ws, x.provider, x.model) ->> 'allowed')::boolean, false)
       order by x.model limit 1;
      if pr.provider is null then
        perform zeus_testhjalp_projekt_nycklar();
        select * into pr from zeus_model_prices x
         where x.aktiv and x.provider = 'anthropic' and x.tier <> 'abonnemang'
           and exists (select 1 from zeus_workspaces w where w.id = ws and x.provider = any (w.tillatna_leverantorer))
           and coalesce((zeus_modellanslutning_gate_intern_279(ws, x.provider, x.model) ->> 'allowed')::boolean, false)
         order by x.model limit 1;
      end if;
      update zeus_workspaces set status = 'aktiv', vaxel_pa = true, monthly_budget_sek = zeus_workspace_month_spend(id) + 1000 where id = ws;
      r := zeus_rokprov_starta(t_in);
      plan := (r ->> 'plan')::uuid; o1 := (r ->> 'order')::uuid;
      perform set_config('zeus.projekt_fn', '1', true);
      insert into agent_tasks (goal, workspace_id, status)
      values ('Självtest 343: orderns uppdrag i sandlådan', ws, 'pending')
      returning id into tk;
      insert into agent_tasks (goal, workspace_id, status)
      values ('Självtest 343: ett annat projekts uppdrag', ws, 'pending')
      returning id into t2;
      perform set_config('zeus.projekt_fn', '', true);
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set task_id = tk where id = o1;
      perform set_config('zeus.byggorder_fn', '', true);
      if pr.provider is null then
        fel[7] := 'ingen modell att reservera med i arbetsytan projekt';
      elsif not zeus_rokprov_ar_uppdrag(tk, pid) or zeus_rokprov_ar_uppdrag(t2, pid) or zeus_rokprov_ar_uppdrag(tk, v_sand) then
        fel[7] := 'uppdragen hänförs fel till sandlådan';
      else
        -- Godkänd tid 30 min (224:s automatiska tak): körningens tidsgräns är 207:s 51 min, alltså 4,08 kr, inte 2,40.
        -- Vid 15 kr ryms den (19,08 av 20 kr) och räknas sedan med 4,08 kr medan den pågår; vid 16 kr nekas den
        -- (20,08 kr), också av urvalet. Rullas tillbaka.
        begin
          perform set_config('zeus.byggorder_fn', '1', true);
          update zeus_byggorder set godkand_min = 30 where id = o1;
          perform set_config('zeus.byggorder_fn', '', true);
          if zeus_moln_order_timeout_min(o1) <> 51 then
            fel[7] := 'tidsgränsen för en order med 30 godkända minuter är ' || zeus_moln_order_timeout_min(o1) || ' min, inte 51';
          end if;
          insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
          values (ws, tk, 'koda-liten', pr.provider, pr.model, 'reserverad', 15, 'selftest-343:g1');
          if fel[7] is null and zeus_rokprov_moln_hinder(pid, o1) is not null then
            fel[7] := 'en molnkörning med 30 godkända minuter som ryms (15 + 4,08 av 20 kr) nekades: ' || zeus_rokprov_moln_hinder(pid, o1);
          end if;
          if fel[7] is null then
            begin
              perform set_config('zeus.moln_korning_fn', '1', true);
              insert into zeus_moln_korningar (task_id, forsok, byggorder_id) values (tk, 0, o1);
              perform set_config('zeus.moln_korning_fn', '', true);
              if zeus_rokprov_natt_kostnad(v_natt, pid) <> 19.08 then
                fel[7] := 'en pågående körning med 30 godkända minuter räknas med '
                          || (zeus_rokprov_natt_kostnad(v_natt, pid) - 15) || ' kr, inte 4,08';
              end if;
              raise exception '%', rulla;
            exception when others then
              perform set_config('zeus.moln_korning_fn', '', true);
              if sqlerrm <> rulla then fel[7] := coalesce(fel[7], 'en molnkörning som ryms (15 + 4,08 av 20 kr) nekades: ' || sqlerrm); end if;
            end;
          end if;
          insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
          values (ws, tk, 'koda-liten', pr.provider, pr.model, 'reserverad', 1, 'selftest-343:g2');
          if fel[7] is null and coalesce(zeus_rokprov_moln_hinder(pid, o1), '') not like '%molnkörningen kan kosta upp till 4.08 kr' then
            fel[7] := 'molnkörningens hinder vid 16 kr och 30 godkända minuter: ' || coalesce(zeus_rokprov_moln_hinder(pid, o1), 'inget');
          end if;
          if fel[7] is null then
            begin
              perform set_config('zeus.moln_korning_fn', '1', true);
              insert into zeus_moln_korningar (task_id, forsok, byggorder_id) values (tk, 0, o1);
              fel[7] := 'en molnkörning med 30 godkända minuter över taket (16 + 4,08 av 20 kr) gick igenom';
            exception when others then
              if sqlerrm not like 'budget_spärr: rökprovets tak är 20 kr per natt%molnkörningen kan kosta upp till 4.08 kr (343)' then
                fel[7] := 'fel nej för en molnkörning med 30 godkända minuter: ' || sqlerrm;
              end if;
            end;
            perform set_config('zeus.moln_korning_fn', '', true);
          end if;
          raise exception '%', rulla;
        exception when others then
          if sqlerrm <> rulla then fel[7] := coalesce(fel[7], 'godkänd tid 30 min: ' || sqlerrm); end if;
        end;
        perform set_config('zeus.byggorder_fn', '', true);
        perform set_config('zeus.moln_korning_fn', '', true);
        begin
          insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
          values (ws, tk, 'koda-liten', pr.provider, pr.model, 'reserverad', 12, 'selftest-343:1');
          insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
          values (ws, tk, 'koda-liten', pr.provider, pr.model, 'reserverad', 7, 'selftest-343:2');
        exception when others then fel[7] := 'en reservation under taket nekades: ' || sqlerrm;
        end;
        if fel[7] is null and zeus_rokprov_natt_kostnad(v_natt, pid) <> 19 then
          fel[7] := 'nattens kostnad efter 12 + 7 kr: ' || zeus_rokprov_natt_kostnad(v_natt, pid);
        end if;
        -- Molnkörningarna: vid 19 kr ryms ingen körning (värsta fall 30 min x 8 öre = 2,40 kr). Triggern nekar,
        -- urvalet zeus_moln_nasta_bygge prövar samma hinder, ett annat projekt nekas inte, och med taket 22 kr ryms den.
        if fel[7] is null then
          if zeus_rokprov_moln_hinder(pid, o1) is null or zeus_rokprov_moln_hinder(gen_random_uuid(), o1) is not null
             or zeus_rokprov_moln_hinder(null, o1) is not null then
            fel[7] := 'molnkörningens hinder vid 19 kr: ' || coalesce(zeus_rokprov_moln_hinder(pid, o1), 'inget');
          elsif position('and zeus_rokprov_moln_hinder(o.project_id, o.id) is null'
                         in pg_get_functiondef(to_regprocedure('public.zeus_moln_nasta_bygge()'))) = 0 then
            fel[7] := 'urvalet zeus_moln_nasta_bygge prövar inte rökprovets tak';
          else
            begin
              perform set_config('zeus.moln_korning_fn', '1', true);
              insert into zeus_moln_korningar (task_id, forsok, byggorder_id) values (tk, 0, o1);
              fel[7] := 'en molnkörning över taket (19 + 2,40 av 20 kr) gick igenom';
            exception when others then
              if sqlerrm not like 'budget_spärr: rökprovets tak är 20 kr per natt%molnkörningen kan kosta upp till 2.40 kr (343)' then
                fel[7] := 'fel nej för en molnkörning över taket: ' || sqlerrm;
              end if;
            end;
            perform set_config('zeus.moln_korning_fn', '', true);
            update zeus_installningar set varde = '22' where nyckel = 'rokprov.tak_sek_per_natt';
            if fel[7] is null and zeus_rokprov_moln_hinder(pid, o1) is not null then
              fel[7] := 'en molnkörning som ryms (19 + 2,40 av 22 kr) nekades: ' || zeus_rokprov_moln_hinder(pid, o1);
            end if;
            update zeus_installningar set varde = '20' where nyckel = 'rokprov.tak_sek_per_natt';
          end if;
        end if;
        if fel[7] is null then
          begin
            insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
            values (ws, tk, 'koda-liten', pr.provider, pr.model, 'reserverad', 1.01, 'selftest-343:3');
            fel[7] := 'en reservation över taket (19 + 1,01 av 20 kr) gick igenom';
          exception when others then
            if sqlerrm not like 'budget_spärr: rökprovets tak är 20 kr per natt%' then fel[7] := 'fel nej över taket: ' || sqlerrm; end if;
          end;
        end if;
        if fel[7] is null then
          begin
            insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, fel, trace_id)
            values (ws, tk, 'koda-liten', pr.provider, pr.model, 'hoppad', 0, 'självtest 343: överhoppad', 'selftest-343:4');
            insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
            values (ws, t2, 'koda-liten', pr.provider, pr.model, 'reserverad', 50, 'selftest-343:5');
            insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
            values (ws, tk, 'koda-liten', pr.provider, pr.model, 'reserverad', 1, 'selftest-343:6');
          exception when others then fel[7] := 'en överhoppad modell, ett annat uppdrag eller exakt taket nekades: ' || sqlerrm;
          end;
        end if;
        if fel[7] is null and zeus_rokprov_natt_kostnad(v_natt, pid) <> 20 then
          fel[7] := 'nattens kostnad vid taket: ' || zeus_rokprov_natt_kostnad(v_natt, pid);
        end if;
        if fel[7] is null then
          r := zeus_rokprov_svep(t_in);
          select * into rad from zeus_rokprov x where x.natt = v_natt and x.project_id = pid;
          if rad.avslut is distinct from 'tak' or not rad.tak_natt or rad.kostnad_sek <> 20 or rad.avslutad_at is null then
            fel[7] := 'svepet vid taket: ' || to_jsonb(rad)::text;
          elsif (select o.status || ' ' || o.utfall from zeus_byggorder o where o.id = o1) not like 'stoppad Rökprovet: nattens tak är nått (20%' then
            fel[7] := 'ordern stoppades inte av taket: ' || (select o.status || ' ' || coalesce(o.utfall, '') from zeus_byggorder o where o.id = o1);
          elsif (select b.status from zeus_byggplaner b where b.id = plan) <> 'ersatt' then
            fel[7] := 'planen ersattes inte';
          elsif (select t.status from agent_tasks t where t.id = tk) <> 'cancelled' then
            fel[7] := 'orderns väntande uppdrag avbröts inte: ' || (select t.status from agent_tasks t where t.id = tk);
          elsif (select t.status from agent_tasks t where t.id = t2) <> 'pending' then
            fel[7] := 'ett annat projekts uppdrag ändrades';
          end if;
        end if;
      end if;
      raise exception '%', rulla;
    exception when others then if sqlerrm <> rulla then fel[7] := coalesce(fel[7], sqlerrm); end if;
    end;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.projekt_fn', '', true);

    -- 8
    begin
      r := zeus_rokprov_starta(t_in);
      plan := (r ->> 'plan')::uuid; o1 := (r ->> 'order')::uuid;
      r := zeus_rokprov_svep(t_in);
      if (select x.avslutad_at from zeus_rokprov x where x.natt = v_natt and x.project_id = pid) is not null
         or (select o.status from zeus_byggorder o where o.id = o1) <> 'planerad' then
        fel[8] := 'natten stängdes före sluttiden: ' || r::text;
      end if;
      r := zeus_rokprov_svep(t_ut);
      select * into rad from zeus_rokprov x where x.natt = v_natt and x.project_id = pid;
      if fel[8] is null and (rad.avslut is distinct from 'sluttid' or rad.avslutad_at is distinct from t_ut or rad.steg <> 'order'
           or (select o.status || ' ' || o.utfall from zeus_byggorder o where o.id = o1) <> 'stoppad Rökprovet: nattens sluttid 04:30 UTC har passerat (343).'
           or (select b.status from zeus_byggplaner b where b.id = plan) <> 'ersatt') then
        fel[8] := 'efter sluttiden: ' || to_jsonb(rad)::text || ' order ' || (select o.status from zeus_byggorder o where o.id = o1);
      end if;
      r := zeus_rokprov_svep(t_ut + interval '5 minutes');
      if fel[8] is null and ((r ->> 'stangda')::int <> 0
           or (select x.avslutad_at from zeus_rokprov x where x.natt = v_natt and x.project_id = pid) is distinct from t_ut) then
        fel[8] := 'ett andra svep ändrade något: ' || r::text;
      end if;
      -- En plan som läggs utanför natten (till exempel ett nytt försök från 339) stängs av nästa svep.
      r := zeus_byggplan_foresla(pid, (select b.delar from zeus_byggplaner b where b.id = plan), 'Självtest 343: en plan utanför natten.', null);
      r := zeus_byggplan_godkann_intern((r ->> 'plan_id')::uuid, r ->> 'sha256');
      o1 := (r ->> 'forsta_order')::uuid;
      r := zeus_rokprov_svep(t_ut + interval '10 minutes');
      if fel[8] is null and ((r ->> 'stangda')::int < 2 or (select o.status || ' ' || o.utfall from zeus_byggorder o where o.id = o1)
                               <> 'stoppad Rökprovet: ingen natt pågår (343).'
           or exists (select 1 from zeus_byggplaner b where b.project_id = pid and b.status in ('forslag', 'godkand'))) then
        fel[8] := 'en plan utanför natten stängdes inte: ' || r::text;
      end if;
      raise exception '%', rulla;
    exception when others then if sqlerrm <> rulla then fel[8] := coalesce(fel[8], sqlerrm); end if;
    end;
    begin
      -- En äldre natt som står öppen (svepet har inte gått): nästa start avslutar den, och svepet efteråt låter den
      -- nya nattens order vara.
      r := zeus_rokprov_starta(t_in - interval '1 day');
      r := zeus_rokprov_starta(t_in);
      o1 := (r ->> 'order')::uuid;
      r := zeus_rokprov_svep(t_in);
      if (select x.avslut from zeus_rokprov x where x.natt = v_natt - 1 and x.project_id = pid) is distinct from 'sluttid'
         or (select x.avslutad_at from zeus_rokprov x where x.natt = v_natt and x.project_id = pid) is not null
         or (select o.status from zeus_byggorder o where o.id = o1) is distinct from 'planerad'
         or (select count(*) from zeus_byggorder o where o.project_id = pid and o.status = 'stoppad') <> 1 then
        fel[8] := coalesce(fel[8], 'en äldre öppen natt stängde den nya nattens order: ' || r::text);
      end if;
      raise exception '%', rulla;
    exception when others then if sqlerrm <> rulla then fel[8] := coalesce(fel[8], sqlerrm); end if;
    end;
    begin
      r := zeus_rokprov_starta(t_in);
      plan := (r ->> 'plan')::uuid; o1 := (r ->> 'order')::uuid;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'underkand', utfall = 'Självtest 343: underkänd.' where id = o1;
      perform set_config('zeus.byggorder_fn', '', true);
      r := zeus_rokprov_svep(t_in);
      if fel[8] is null and ((select x.avslut from zeus_rokprov x where x.natt = v_natt and x.project_id = pid) is distinct from 'avgjord'
           or (select b.status from zeus_byggplaner b where b.id = plan) <> 'ersatt') then
        fel[8] := 'en avgjord natt stängdes inte: ' || coalesce((select x.avslut from zeus_rokprov x where x.natt = v_natt and x.project_id = pid), 'öppen');
      end if;
      raise exception '%', rulla;
    exception when others then if sqlerrm <> rulla then fel[8] := coalesce(fel[8], sqlerrm); end if;
    end;
    perform set_config('zeus.byggorder_fn', '', true);

    -- 9
    begin
      perform set_config('zeus.halsa_prov_cron', '[]', true);
      update zeus_installningar set varde = '50' where nyckel = 'halsa.max_nya_per_svep';
      -- Före första natten (projektet skapades nyss): grönt. Två dygn senare utan rad: rött.
      -- 355: "före första natten" räknas från fixturens första natt som hälsoregeln gör (den första starten 00:20 UTC
      -- efter att projektet skapades), inte från klockan nu: skapad 00:00-00:20 UTC är dagens natt redan den första.
      t_fore := zeus_rokprov_sluttid((select case when b.created_at <= ((b.created_at at time zone 'UTC')::date::timestamp
                                                                      + interval '20 minutes') at time zone 'UTC'
                                                  then (b.created_at at time zone 'UTC')::date
                                                  else (b.created_at at time zone 'UTC')::date + 1 end
                                        from board_projects b where b.id = pid)) - interval '1 minute';
      if t_fore is null
         or exists (select 1 from zeus_halsa_fynd(t_fore) f where f.regel = 'rokprov' and f.lage = 'rott')
         or not exists (select 1 from zeus_halsa_fynd(t_fore) f where f.regel = 'rokprov' and f.lage = 'ok' and f.signatur = 'halsa:rokprov') then
        fel[9] := 'före första natten var regeln röd: ' || coalesce((select string_agg(f.detalj, ' | ') from zeus_halsa_fynd(t_fore) f where f.regel = 'rokprov'), 'ingen rad');
      elsif (select string_agg(f.signatur, ',') from zeus_halsa_fynd(t_ut + interval '2 days') f where f.regel = 'rokprov' and f.lage = 'rott'
                and f.detalj like 'Rökprovet för natten ' || (v_natt + 2) || ' startade inte%') is distinct from 'halsa:rokprov:natt' then
        fel[9] := 'en natt utan rad var inte röd: ' || coalesce((select string_agg(f.signatur || ' ' || f.detalj, ' | ') from zeus_halsa_fynd(t_ut + interval '2 days') f where f.regel = 'rokprov'), 'ingen rad');
      end if;
      r := zeus_rokprov_starta(t_in);
      plan := (r ->> 'plan')::uuid; o1 := (r ->> 'order')::uuid;
      r := zeus_rokprov_svep(t_ut);
      select f.detalj into v from zeus_halsa_fynd(t_ut) f where f.signatur = 'halsa:rokprov:natt' and f.lage = 'rott';
      if fel[9] is not null then
        null;
      elsif v is null or v not like 'Rökprovet natten ' || v_natt || ' nådde steget order; målet är pr. Det brast före steget moln.%'
         or v not like '%Senaste ordern: stoppad%' or v not like '%Avslut: sluttid.' then
        fel[9] := 'en natt under målet: ' || coalesce(v, 'inget fynd');
      elsif exists (select 1 from zeus_halsa_fynd(t_in) f where f.signatur = 'halsa:rokprov:natt') then
        fel[9] := 'natten var röd före sin sluttid';
      else
        n := (select count(*) from zeus_agarbeslut);
        r := zeus_halsa_kor(t_ut);
        if not exists (select 1 from zeus_arende x where x.kalla = 'halsa' and x.signatur = 'halsa:rokprov:natt' and x.status = 'oppen'
                         and x.klass = 'arbete' and x.ansvarig = 'claude' and x.rubrik like 'Hälsan: Nattens rökprov:%'
                         and x.beskrivning like 'Vad: Rökprovet natten%' and x.underlag ->> 'regel' = 'rokprov') then
          fel[9] := 'hälsans svep gav inget ärende hos Claude för rökprovet: ' || left(r::text, 300);
        elsif (select count(*) from zeus_agarbeslut) <> n then
          fel[9] := 'hälsans svep lade en ägarfråga';
        end if;
        -- Målet order är nått: grönt. Avstängt: tyst.
        update zeus_installningar set varde = '"order"' where nyckel = 'rokprov.mal_steg';
        if fel[9] is null and exists (select 1 from zeus_halsa_fynd(t_ut) f where f.regel = 'rokprov' and f.lage = 'rott') then
          fel[9] := 'en natt som nådde målet var röd';
        end if;
        update zeus_installningar set varde = '"pr"' where nyckel = 'rokprov.mal_steg';
        update zeus_rokprov set tak_natt = true, kostnad_sek = 20, steg = 'pr', fragor = 2 where natt = v_natt and project_id = pid;
        if fel[9] is null and (select string_agg(f.signatur, ',' order by f.signatur) from zeus_halsa_fynd(t_ut) f where f.regel = 'rokprov' and f.lage = 'rott')
             is distinct from 'halsa:rokprov:fragor,halsa:rokprov:tak' then
          fel[9] := 'taket och frågorna: ' || coalesce((select string_agg(f.signatur, ',' order by f.signatur) from zeus_halsa_fynd(t_ut) f where f.regel = 'rokprov' and f.lage = 'rott'), 'inga fynd');
        end if;
        update board_projects set status = 'pausad' where id = pid;
        if fel[9] is null and not exists (select 1 from zeus_halsa_fynd(t_ut) f where f.signatur = 'halsa:rokprov:sandlada'
                                            and f.detalj like 'Rökprovets sandlåda kan inte användas: sandlådans projekt är inte aktivt%') then
          fel[9] := 'en sandlåda som inte går att använda var inte röd';
        end if;
        update zeus_installningar set varde = 'false' where nyckel = 'rokprov.pa';
        if fel[9] is null and exists (select 1 from zeus_halsa_fynd(t_ut) f where f.regel = 'rokprov' and f.lage = 'rott') then
          fel[9] := 'ett avstängt rökprov var rött';
        end if;
      end if;
      raise exception '%', rulla;
    exception when others then if sqlerrm <> rulla then fel[9] := coalesce(fel[9], sqlerrm); end if;
    end;
    perform set_config('zeus.halsa_prov_cron', '', true);

    -- 10
    begin
      r := zeus_rokprov_starta(t_in);
      o1 := (r ->> 'order')::uuid;
      n := (select count(*) from zeus_agarbeslut);
      insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, rekommendation)
      values ('ovrigt', 'Projektet har inget nästa steg: Självtest 343', 'Prov för 343: stoppvaktens fråga om sandlådan.',
              'Zeus föreslår nästa del.', 'Inget görs nu.', 'stoppvakt', pid, 'hog', 'Ja – låt Zeus föreslå nästa del')
      returning id into q;
      a := nullif(current_setting('zeus.beslut_arende', true), '')::uuid;
      if q is not null or (select count(*) from zeus_agarbeslut) <> n then
        fel[10] := 'en fråga om sandlådan släpptes in i beslutskön';
      elsif not exists (select 1 from zeus_arende x where x.id = a and x.kalla = 'rokprov' and x.klass = 'arbete' and x.ansvarig = 'claude'
                          and x.status = 'oppen' and x.project_id = pid and x.signatur like 'rokprov:fraga:stoppvakt:%'
                          and x.rubrik = 'Rökprovet: Projektet har inget nästa steg: Självtest 343') then
        fel[10] := 'frågan blev inget ärende hos Claude';
      elsif (select count(*) from agent_events e where e.event_type = 'rokprov_fraga_dampad' and e.data ->> 'project_id' = pid::text) <> 1 then
        fel[10] := 'dämpningen loggades inte';
      else
        -- Med kostnad (253 routar aldrig en kostnadsfråga som teknisk), via en order i texten och via nattens deltitel.
        insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, kostnad_sek)
        values ('ovrigt', 'Budgeten räcker inte för Del 1: Rökprovets nattmarkör', 'Order ' || o1 || '. Prov för 343: en fråga med kostnad.',
                'Claude höjer orderns budget.', 'Ordern väntar.', 'modellbudget', pid, 'hog', 12);
        insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av)
        values ('ovrigt', 'Självtest 343: en fråga utan projekt', 'Order ' || o1 || ' står still. Prov för 343.', 'Något händer.', 'Inget händer.', 'zeus');
        insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av)
        values ('ovrigt', left('Zeus har stannat: Del 1: Rökprovets nattmarkör ' || v_natt, 200), 'Prov för 343: felköns fråga utan projekt.',
                'Zeus kör uppdraget igen.', 'Uppdraget avfärdas.', 'stoppvakt');
        if (select count(*) from zeus_agarbeslut) <> n
           or (select count(*) from agent_events e where e.event_type = 'rokprov_fraga_dampad' and e.data ->> 'project_id' = pid::text) <> 4 then
          fel[10] := 'en fråga med kostnad, med en order i texten eller med nattens deltitel släpptes in';
        end if;
        r := zeus_rokprov_svep(t_in);
        if fel[10] is null and (select x.fragor from zeus_rokprov x where x.natt = v_natt and x.project_id = pid) <> 4 then
          fel[10] := 'svepet räknade inte de dämpade frågorna: ' || (select x.fragor from zeus_rokprov x where x.natt = v_natt and x.project_id = pid);
        end if;
        -- En annan fråga släpps in som förut (en ägaråtgärd som 253:s routning låter stå i beslutskön, som i 341:s
        -- självtest), och en rad om sandlådan som inte väntar rörs inte.
        insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, status, bunt, pr_nummer, kategori)
        values ('ovrigt', 'Skyddad merge: #999943 självtest 343', 'Exakt kodversion: ' || repeat('a', 40), 'Ditt ja sparas.', 'Ingen merge.',
                'cockpit_atgard', 'vantar', 'cockpit272:999943:' || repeat('a', 40), 999943, 'mandat')
        returning id into q;
        insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, status, verkstalld_at, resultat)
        values ('ovrigt', 'Självtest 343: en avslutad rad', 'Prov för 343: en rad om sandlådan som inte väntar.', 'Något händer.', 'Inget händer.',
                'zeus', pid, 'inaktuell', now(), 'Prov.');
        if fel[10] is null and (q is null or (select b.status from zeus_agarbeslut b where b.id = q) <> 'vantar'
                                or (select count(*) from zeus_agarbeslut) <> n + 2) then
          fel[10] := 'en fråga som inte rör sandlådan, eller en rad som inte väntar, släpptes inte in';
        end if;
      end if;
      -- En fråga i en bunt dämpas bara när varje order som den nämner tillhör sandlådan: med ett annat projekts order
      -- går den förbi dämpningen, med bara sandlådans order dämpas den.
      if fel[10] is null then
        perform set_config('request.jwt.claims', agare, true);
        insert into board_projects (name, thesis, status, phase, next_action, slug)
        values ('Självtest 343 b', 'Fixtur för självtest 343. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 343.', 'selftest-rokprov-343-b')
        returning id into pid2;
        perform set_config('request.jwt.claims', '', true);
        insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
        values (ws, 'Självtest 343 b', '{"sammanfattning":"Fixtur för självtest 343."}'::jsonb, 'tobias', 'godkand', pid2)
        returning id into ide;
        insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla)
        values (pid2, ide, 600, 0, 0, '{}', 'Fixtur för självtest 343.', 'import');
        r := zeus_byggplan_foresla(pid2, (select b.delar from zeus_byggplaner b where b.project_id = pid order by b.created_at desc limit 1),
                                   'Självtest 343: ett annat projekts plan.', null);
        r := zeus_byggplan_godkann_intern((r ->> 'plan_id')::uuid, r ->> 'sha256');
        o2 := (r ->> 'forsta_order')::uuid;
        n2 := (select count(*) from agent_events e where e.event_type = 'rokprov_fraga_dampad' and e.data ->> 'project_id' = pid::text);
        insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, bunt)
        values ('ovrigt', 'Självtest 343: en bunt med två projekt', 'Order ' || o1 || ' och order ' || o2 || ' står still. Prov för 343.',
                'Något händer.', 'Inget händer.', 'zeus', 'selftest343:bunt:' || o2);
        if o2 is null or (select count(*) from agent_events e where e.event_type = 'rokprov_fraga_dampad' and e.data ->> 'project_id' = pid::text) <> n2 then
          fel[10] := 'en fråga i en bunt som också nämner ett annat projekts order dämpades (order ' || coalesce(o2::text, 'saknas') || ')';
        else
          insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, bunt)
          values ('ovrigt', 'Självtest 343: en bunt med sandlådans order', 'Order ' || o1 || ' står still. Prov för 343.',
                  'Något händer.', 'Inget händer.', 'zeus', 'selftest343:bunt:' || o1);
          if (select count(*) from agent_events e where e.event_type = 'rokprov_fraga_dampad' and e.data ->> 'project_id' = pid::text) <> n2 + 1 then
            fel[10] := 'en fråga i en bunt med bara sandlådans order dämpades inte';
          end if;
        end if;
      end if;
      -- Planeringen och stoppvakten: hindret gäller sandlådan och bara den.
      if fel[10] is null and zeus_nasta_plan_hinder(pid) is distinct from 'vantar: rökprovets sandlåda planeras av rökprovet (343)' then
        fel[10] := 'planeringens hinder för sandlådan: ' || coalesce(zeus_nasta_plan_hinder(pid), 'inget');
      elsif fel[10] is null and coalesce(zeus_nasta_plan_hinder(gen_random_uuid()), '') like '%rökprovets sandlåda%' then
        fel[10] := 'planeringens hinder gällde ett annat projekt';
      elsif fel[10] is null and (select count(*) from regexp_matches(
               (select p.prosrc from pg_proc p where p.oid = to_regprocedure('public.zeus_stoppvakt()')),
               'and bp\.id is distinct from zeus_rokprov_projekt\(\)', 'g')) <> 2 then
        fel[10] := 'stoppvaktens två slingor hoppar inte över sandlådan';
      end if;
      raise exception '%', rulla;
    exception when others then if sqlerrm <> rulla then fel[10] := coalesce(fel[10], sqlerrm); end if;
    end;

    raise exception '%', rulla;
  exception when others then
    if sqlerrm <> rulla then
      for i in 4 .. 10 loop
        fel[i] := coalesce(fel[i], 'fixturen: ' || sqlerrm);
      end loop;
    end if;
  end;
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.rokprov_prov_projekt', '', true);
  perform set_config('zeus.byggorder_fn', '', true);
  perform set_config('zeus.projekt_fn', '', true);
  perform set_config('zeus.halsa_prov_cron', '', true);

  for i in 1 .. 10 loop
    test := namn[i]; ok := fel[i] is null; detalj := coalesce(fel[i], notis[i], 'ok');
    return next;
  end loop;
end $function$;
revoke all on function public.zeus_selftest_rokprov_343() from public, anon, authenticated, service_role;

-- ================================================================ 6. självtestet (ny)
-- Får inte innehålla grindens text ordagrant: då vore det självt ett självtest av taket och fick inget undantag.
create or replace function public.zeus_selftest_platstak_355()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  rubriker text[] := array[
    '1. källorna och rättigheterna: grinden, beslutet och kontrollen vid commit har 355:s källa och grindens rättigheter, kontrollen är en uppskjuten trigger som är på, ingen API-roll kör de nya funktionerna',
    '2. beslutet: undantaget gäller bara inuti ett självtest (en ram zeus_selftest_*), aldrig utan självtest, för ett namn på samma rad i en SQL-text, för null eller i ett självtest som prövar taket självt; en ram förfalskad med en radbrytning i SQL-texten ger sant (beslutet är en grovsil, kontrollen vid commit nekar, del 4)',
    '3. full portfölj: 350:s självtest är grönt och 330:s och 317:s faller inte på taket fast alla platser är upptagna; en fixtur över taket märks i transaktionen',
    '4. taket gäller fortfarande: självtesterna som väntar sig nekandet är gröna med full portfölj, och en märkt fixtur över taket kan aldrig committas, inte heller med en förfalskad ram och märkningen nollställd efter grinden',
    '5. inget blir kvar: märkningen är tom, inga fixturer finns och inställningarna är oförändrade'];
  m text[] := array[null, null, null, null, null];
  rulla constant text := 'zeus_selftest_rollback';
  grind constant text := 'PL/pgSQL function enforce_active_project_cap() line 11 at GET DIAGNOSTICS' || chr(10)
    || 'SQL statement "insert into board_projects (name, thesis, status) values ($1, $2, ''aktiv'')"' || chr(10);
  riktig constant text := 'PL/pgSQL function zeus_ide_godkann_kriterier(uuid,text,numeric,numeric,numeric,numeric,text[],jsonb,uuid,jsonb) line 40 at SQL statement';
  sjalv constant text := 'PL/pgSQL function zeus_selftest_rokprov_baslinje_350() line 63 at SQL statement';
  forfalskad constant text := 'insert into board_projects (name, thesis, status) values (''Självtest 355 förfalskad'', '
    || '''Fixtur för självtest 355. Rullas tillbaka.'', ''aktiv'') /*' || chr(10) || 'PL/pgSQL function zeus_selftest_forfalskad_355() line 1' || chr(10) || '*/';
  fore_inst text;
  provare text;
  fn text;
  k int;
  cap int;
  a int;
  b int;
  n int;
  v_over uuid;
  v text;
begin
  select md5(string_agg(x.nyckel || '=' || x.varde::text, '|' order by x.nyckel)) into fore_inst from zeus_installningar x;

  -- 1 (bara katalogen)
  begin
    for fn, v in select * from (values
        ('public.enforce_active_project_cap()', '5fb89d59736727deb3e8685fcf83e944'),
        ('public.zeus_platstak_sjalvtest_355(text)', '7064ef193f0976b30718249a0450e470'),
        ('public.zeus_platstak_commit_355()', '81e3a1e52185a5fa9ed698378736ef0b'),
        ('public.zeus_selftest_rokprov_343()', 'feaff9fae55f71932c5901f63e1e96ce')) x(f, d) loop
      if (select md5(pg_get_functiondef(p.oid)) from pg_proc p where p.oid = to_regprocedure(fn)) is distinct from v then
        m[1] := coalesce(m[1] || '; ', '') || fn || ' har inte 355:s källa';
      end if;
    end loop;
    if not exists (select 1 from pg_proc p where p.oid = 'public.enforce_active_project_cap()'::regprocedure
                     and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = '{postgres=X/postgres,service_role=X/postgres}'
                     and p.prosecdef and p.proconfig = array['search_path=public']) then
      m[1] := coalesce(m[1] || '; ', '') || 'grinden har andra rättigheter än 044';
    end if;
    foreach fn in array array['public.zeus_platstak_sjalvtest_355(text)', 'public.zeus_platstak_commit_355()',
                              'public.zeus_selftest_platstak_355()'] loop
      if not exists (select 1 from pg_proc p where p.oid = to_regprocedure(fn) and pg_get_userbyid(p.proowner) = 'postgres'
                       and p.proacl::text = '{postgres=X/postgres}'
                       and p.proconfig = array[case when fn = 'public.zeus_platstak_commit_355()' then 'search_path=public, pg_temp'
                                                    else 'search_path=public' end])
         or has_function_privilege('anon', fn, 'execute') or has_function_privilege('authenticated', fn, 'execute')
         or has_function_privilege('service_role', fn, 'execute') then
        m[1] := coalesce(m[1] || '; ', '') || fn || ' har andra rättigheter än väntat';
      end if;
    end loop;
    if (select count(*) from pg_trigger t where t.tgrelid = 'public.board_projects'::regclass and t.tgname = 'zeus_platstak_355'
          and t.tgfoid = 'public.zeus_platstak_commit_355()'::regprocedure and t.tgenabled = 'O' and t.tgconstraint <> 0
          and t.tgdeferrable and t.tginitdeferred and t.tgtype = 21
          and pg_get_triggerdef(t.oid) like '%WHEN ((strpos(COALESCE(current_setting(''zeus.platstak_355''::text, true), ''''::text), ((new.id)::text || '',''::text)) > 0))%') <> 1
       or (select count(*) from pg_trigger t where t.tgrelid = 'public.board_projects'::regclass and t.tgname = 'board_projects_cap'
             and t.tgfoid = 'public.enforce_active_project_cap()'::regprocedure and t.tgenabled = 'O' and t.tgtype = 23) <> 1 then
      m[1] := coalesce(m[1] || '; ', '') || 'grindens trigger eller kontrollen vid commit saknas, är avstängd eller har fel form';
    end if;
  exception when others then m[1] := coalesce(m[1], sqlerrm);
  end;

  -- 2 (bara beslutet, med påhittade stackar)
  begin
    select p.proname into provare from pg_proc p
     where p.pronamespace = 'public'::regnamespace and p.proname like 'zeus\_selftest\_%'
       and p.proname not in ('zeus_selftest_platstak_355') and strpos(p.prosrc, 'Platstaket ' || 'är nått') > 0
     order by p.proname limit 1;
    if zeus_platstak_sjalvtest_355(grind || riktig) then
      m[2] := 'undantaget gällde utan självtest';
    elsif not zeus_platstak_sjalvtest_355(grind || riktig || chr(10) || sjalv) then
      m[2] := 'undantaget gällde inte inuti ett självtest';
    elsif not zeus_platstak_sjalvtest_355(grind || replace(sjalv, 'function ', 'function public.')) then
      m[2] := 'undantaget gällde inte för ett schemakvalificerat självtest';
    elsif zeus_platstak_sjalvtest_355(grind || 'SQL statement "select 1 from x; PL/pgSQL function zeus_selftest_x() line 1"' || chr(10) || riktig) then
      m[2] := 'ett självtests namn inne i en SQL-text gav undantaget';
    elsif not zeus_platstak_sjalvtest_355('PL/pgSQL function enforce_active_project_cap() line 11 at GET DIAGNOSTICS' || chr(10)
                                          || 'SQL statement "' || forfalskad || '"' || chr(10) || riktig) then
      m[2] := 'en ram förfalskad med en radbrytning i SQL-texten gav inte sant; delen räknar med att beslutet är en grovsil';
    elsif zeus_platstak_sjalvtest_355(grind || 'PL/pgSQL function annat_zeus_selftest_x() line 1 at SQL statement') then
      m[2] := 'en funktion som inte heter zeus_selftest_* gav undantaget';
    elsif zeus_platstak_sjalvtest_355(null) or zeus_platstak_sjalvtest_355('') then
      m[2] := 'null eller en tom stack gav undantaget';
    elsif provare is null then
      m[2] := 'inget självtest prövar taket; beslutets andra villkor går inte att pröva';
    elsif zeus_platstak_sjalvtest_355(grind || 'PL/pgSQL function ' || provare || '() line 9 at SQL statement' || chr(10) || sjalv) then
      m[2] := 'undantaget gällde i ' || provare || ', som prövar taket självt';
    end if;
  exception when others then m[2] := coalesce(m[2], sqlerrm);
  end;

  -- 3: full portfölj med driftens tak; fixturerna i 350, 330 och 317 får plats, och en fixtur över taket märks.
  begin
    perform set_config('request.jwt.claims', '', true);
    cap := board_slot_cap();
    k := (select count(*) from board_projects where status = 'aktiv');
    while k < cap loop
      insert into board_projects (name, thesis, status) values ('Platsfyllnad 355 ' || k, 'Fixtur för självtest 355. Rullas tillbaka.', 'aktiv');
      k := k + 1;
    end loop;
    if coalesce(current_setting('zeus.platstak_355', true), '') <> '' then
      m[3] := 'märkningen sattes under taket';
    end if;
    if to_regprocedure('public.zeus_selftest_rokprov_baslinje_350()') is null then
      m[3] := coalesce(m[3], '350:s självtest saknas');
    else
      execute 'select count(*) filter (where ok is true), count(*) from public.zeus_selftest_rokprov_baslinje_350()' into a, b;
      if b = 0 or a <> b then
        m[3] := coalesce(m[3], '350:s självtest är ' || a || '/' || b || ' med full portfölj');
      end if;
    end if;
    if to_regprocedure('public.zeus_selftest_kallrepo_import_330()') is not null then
      execute 'select count(*) from public.zeus_selftest_kallrepo_import_330() t where t.ok is not true and t.detalj ilike ''%platstak%''' into n;
      if n > 0 then m[3] := coalesce(m[3], '330:s självtest föll på taket i ' || n || ' delar'); end if;
    end if;
    if to_regprocedure('public.zeus_selftest_frys_agarbeslut_317()') is not null then
      execute 'select count(*) from public.zeus_selftest_frys_agarbeslut_317() t where t.ok is not true and t.detalj ilike ''%platstak%''' into n;
      if n > 0 then m[3] := coalesce(m[3], '317:s självtest föll på taket i ' || n || ' delar'); end if;
    end if;
    if coalesce(current_setting('zeus.platstak_355', true), '') <> '' then
      m[3] := coalesce(m[3], 'märkningen blev kvar efter de andra självtesternas rollback');
    end if;
    insert into board_projects (name, thesis, status) values ('Självtest 355 över', 'Fixtur för självtest 355. Rullas tillbaka.', 'aktiv')
    returning id into v_over;
    if strpos(coalesce(current_setting('zeus.platstak_355', true), ''), v_over::text || ',') = 0 then
      m[3] := coalesce(m[3], 'fixturen över taket märktes inte');
    end if;
    raise exception '%', rulla;
  exception when others then
    if sqlerrm <> rulla then m[3] := coalesce(m[3], 'fixturen föll: ' || sqlerrm); end if;
  end;

  -- 4: självtesterna som väntar sig nekandet (237, 141, 142) med full portfölj, och kontrollen vid commit.
  begin
    perform set_config('request.jwt.claims', '', true);
    cap := board_slot_cap();
    k := (select count(*) from board_projects where status = 'aktiv');
    while k < cap loop
      insert into board_projects (name, thesis, status) values ('Platsfyllnad 355 ' || k, 'Fixtur för självtest 355. Rullas tillbaka.', 'aktiv');
      k := k + 1;
    end loop;
    n := 0;
    foreach fn in array array['zeus_selftest_projektimport_237', 'zeus_selftest_moln_vercel_nyckel', 'zeus_selftest_projekt_produktkrav'] loop
      if to_regprocedure('public.' || fn || '()') is not null then
        begin
          execute format('select count(*), string_agg(t.test || '': '' || coalesce(t.detalj, ''''), ''; '') filter (where t.ok is not true)
                            from public.%I() t where t.test like ''full portfölj%%'' or t.test like ''platstaket är%%''', fn) into a, v;
          if v is not null then m[4] := coalesce(m[4] || '; ', '') || fn || ': ' || v; end if;
          n := n + a;
        end;
      end if;
    end loop;
    if m[4] is null and n = 0 then
      m[4] := 'inget självtest prövar nekandet med full portfölj';
    end if;
    -- En fixtur med förfalskad ram (en radbrytning i en kommentar i SQL-texten) och märkningen nollställd efter grinden:
    -- händelsen köades när raden var märkt, så kontrollen vid commit (här omedelbart) nekar den ändå.
    begin
      execute forfalskad;
      if coalesce(current_setting('zeus.platstak_355', true), '') = '' then
        m[4] := coalesce(m[4], 'den förfalskade fixturen märktes inte');
      end if;
      perform set_config('zeus.platstak_355', '', true);
      set constraints zeus_platstak_355 immediate;
      m[4] := coalesce(m[4], 'en fixtur över taket med märkningen nollställd efter grinden hade kunnat committas');
      raise exception '%', rulla;
    exception when others then
      if sqlerrm <> rulla and sqlerrm not like 'Platstaket %' then
        m[4] := coalesce(m[4], 'nollställd märkning: ' || sqlerrm);
      end if;
    end;
    -- En märkt fixtur över taket: kontrollen vid commit (här omedelbart) nekar den.
    insert into board_projects (name, thesis, status) values ('Självtest 355 commit', 'Fixtur för självtest 355. Rullas tillbaka.', 'aktiv')
    returning id into v_over;
    begin
      set constraints zeus_platstak_355 immediate;
      m[4] := coalesce(m[4], 'en märkt fixtur över taket hade kunnat committas');
    exception when others then
      if sqlerrm not like 'Platstaket %' then m[4] := coalesce(m[4], 'kontrollen vid commit: ' || sqlerrm); end if;
    end;
    raise exception '%', rulla;
  exception when others then
    if sqlerrm <> rulla then m[4] := coalesce(m[4], 'fixturen föll: ' || sqlerrm); end if;
  end;

  -- 5 (läser bara)
  if coalesce(current_setting('zeus.platstak_355', true), '') <> '' then
    m[5] := 'märkningen blev kvar: ' || current_setting('zeus.platstak_355', true);
  elsif exists (select 1 from board_projects b where b.name like 'Platsfyllnad 355 %' or b.name like 'Självtest 355 %') then
    m[5] := 'en fixtur blev kvar';
  elsif (select md5(string_agg(x.nyckel || '=' || x.varde::text, '|' order by x.nyckel)) from zeus_installningar x) is distinct from fore_inst then
    m[5] := 'inställningarna ändrades';
  end if;

  for k in 1..5 loop
    test := rubriker[k]; ok := m[k] is null; detalj := coalesce(m[k], 'ok'); return next;
  end loop;
end $$;
revoke all on function public.zeus_selftest_platstak_355() from public, anon, authenticated, service_role;

-- ================================================================ 7. efterkontroll
do $efter355$
declare
  r record;
  st record;
begin
  for r in select * from (values
      ('public.enforce_active_project_cap()', '5fb89d59736727deb3e8685fcf83e944', '{postgres=X/postgres,service_role=X/postgres}', true, 'v', 'search_path=public'),
      ('public.zeus_selftest_rokprov_343()', 'feaff9fae55f71932c5901f63e1e96ce', '{postgres=X/postgres}', false, 'v', 'search_path=public'),
      ('public.zeus_platstak_sjalvtest_355(text)', '7064ef193f0976b30718249a0450e470', '{postgres=X/postgres}', false, 's', 'search_path=public'),
      ('public.zeus_platstak_commit_355()', '81e3a1e52185a5fa9ed698378736ef0b', '{postgres=X/postgres}', true, 'v', 'search_path=public, pg_temp'),
      ('public.zeus_selftest_platstak_355()', '28b260a83c8f4ac6266337a754491d5e', '{postgres=X/postgres}', false, 'v', 'search_path=public'))
      x(fn, efter, acl, secdef, vol, sp) loop
    if not exists (select 1 from pg_proc p where p.oid = to_regprocedure(r.fn)
                     and md5(pg_get_functiondef(p.oid)) = r.efter
                     and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = r.acl
                     and p.prosecdef = r.secdef and p.provolatile = r.vol and p.proconfig = array[r.sp]) then
      raise exception '355: % har inte 355:s källa, ägare, ACL, security, volatilitet och search_path', r.fn;
    end if;
  end loop;
  select count(*) filter (where s.ok is true) as gron, count(*) as alla,
         string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true) as roda
    into st from public.zeus_selftest_platstak_355() s;
  if st.alla <> 5 or st.gron <> 5 then
    raise exception '355: självtestet är %/% efter installationen: %', st.gron, st.alla, left(coalesce(st.roda, ''), 1500);
  end if;
end $efter355$;
