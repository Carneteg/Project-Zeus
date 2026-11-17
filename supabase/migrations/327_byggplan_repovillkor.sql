-- 327: planeringsmålet (BYGGPLAN) får samma repovillkor som bindningen (250), och en plan som byggts utan läst repo
-- markeras i databasen och i ägarfrågan.
--
-- Underlag: UTREDNING-BYGGPLAN-REPO-2026-11-17 (bara SELECT i drift). zeus_byggplan_planeringsmal (230) hämtade repot ur
-- zeus_projekt_infra utan villkor och bad agenten läsa Carneteg/Project-Zeus. Repoverktygen binds däremot med
-- zeus_projekt_kallrepo (250), som avsiktligt utesluter Zeus egen cell (sjalv) och organisationen Carneteg. Prompten krävde
-- alltså en läsning som bindningen aldrig ger: alla tre BYGGPLAN för Zeus sedan 2026-11-10 misslyckades (14/11 och 16/11
-- utan plan, 17/11 underkänd i verifieringen). Tobias 2026-11-17 "bra, fortsätt" på förslaget att rätta BYGGPLAN, och
-- mandatet 2026-11-16 "det ingår i ditt mandat". Tobias tillägg samma dag: det ska synas tydligt och gå att följa upp
-- när repot inte kunde läsas (granskningen av 5d2bb816, M1).
--
-- 1. Källkontroll innan något ändras (zeus_byggplan_kalla_327): zeus_byggplan_planeringsmal har driftens
--    md5(pg_get_functiondef) 1b3666d86815e6f31a63d78d4e16c9a4 (230, läst med SELECT i drift 2026-11-17) eller 327:s
--    7d58d41e5f233302ccb7b3a6e96cdef2, ägare postgres, ACL {postgres=X/postgres,service_role=X/postgres}, security definer,
--    stable och search_path=public; zeus_byggplan_ur_uppdrag (triggern som tar emot planen och skapar ägarfrågan "Godkänn
--    byggplanen", 230) har driftens md5 349be111eb156a98d5e7b5efaffe808a eller 327:s ac7c51febdbd5e3c1392e09658250047,
--    ägare postgres, ACL {postgres=X/postgres}, security definer och search_path=public; zeus_projekt_kallrepo är 250:s
--    (md5 f0fd69b5…). Ingen senare migration (231-326) har en spärr som läser de två funktionernas definition.
-- 2. zeus_byggplan_repo_orsak(projekt): null när zeus_projekt_kallrepo ger ett repo, annars en fast orsak:
--    zeus_egen_cell, repo_saknas, repo_ej_klart, organisation_utesluten eller repo_ogiltigt.
-- 3. zeus_byggplan_planeringsmal: 230:s text ordagrant med två ändringar (signatur, ägare, ACL, security och search_path
--    oförändrade): repot hämtas med zeus_projekt_kallrepo(p_projekt), och när det inte kan läsas ersätts Underlag-raden
--    av en rad som säger att repot inte kan läsas och varför, ber om "repo_last": false och "repo_orsak" i JSON-blocket
--    och om "kraver_kod": true på delar som bygger på befintlig kod. Ett projekt med ett giltigt repo får samma text som
--    före 327.
-- 4. Händelsen: triggern zeus_byggplan_utan_repo (after insert på agent_tasks, mål som börjar med [TEXTLÄGE] [BYGGPLAN )
--    skriver byggplan_utan_repo i agent_events med project_id, orsak och repo när repot inte kan läsas. Bara BYGGPLAN:
--    ett OMPLANERA-uppdrag (250) skapas bara för ett projekt med kallrepo, och kan repot då inte läsas körs ingen modell
--    (workern loggar repo_lasning_vantar) och ingen plan föreslås; det finns alltså ingen plan att markera.
-- 5. Planen: kolumnen zeus_byggplaner.repo_orsak (null = repot lästes i uppdraget) sätts när planen tas emot (before
--    insert, samma mönster som 250:s repo_lasning_id), ur databasens egen bedömning och aldrig ur modellens svar:
--    uppdragets händelse byggplan_utan_repo, annars zeus_byggplan_repo_orsak, annars uppdragets läsning (250):
--    repo_lasfel när läsningen misslyckades och repo_ej_last när ingen läsning registrerades. Workerns händelse
--    repo_lasning_ej_bunden använder samma ord (repo_lasfel, repo_ej_last; utan_kallrepo = någon av orsakerna i 2).
-- 6. Ägarfrågan: zeus_byggplan_ur_uppdrag (230:s, ordagrant med tillägg märkta 327) sätter "– repot lästes inte" i
--    rubriken och börjar förklaringen med "OBS: repot lästes inte (orsak: …) …" och hur många delar som har
--    "kraver_kod": true, när planens repo_orsak är satt; händelsen byggplan_foreslagen får repo_orsak. Med läst repo är
--    rubriken och förklaringen som förut.
-- 7. Självtest zeus_selftest_byggplan_repo_327 (rullas tillbaka, ingen API-roll).
-- 8. Efterkontroll.
--
-- Inga nya rättigheter: de nya funktionerna har alla rättigheter återkallade för public, anon, authenticated och
-- service_role, och kolumnen får inga egna. Inga befintliga rader ändras. Ingen dynamisk SQL (ingen EXECUTE-sats).
-- Driftordning: kräver 230 och 250, som är i drift. Oberoende av 325 och 326.
-- Självtest: select * from zeus_selftest_byggplan_repo_327();
-- Prov: tests/db/byggplan_repo_327.sh (i tests/db/selftest.sh) och tests/test_migration_327.py.
-- Återställning: supabase/rollback/327_byggplan_repovillkor.sql (driftens två funktioner ordagrant; kolumnen står kvar).

-- ================================================================ 1. källkontroll
-- Bedömningen ligger i en funktion så att självtestet kan pröva den. p_ers ersätter avlästa värden (bara i självtestet).
create or replace function zeus_byggplan_kalla_327(p_ers jsonb default '{}'::jsonb)
returns text language plpgsql stable set search_path = public as $$
declare
  v jsonb;
begin
  if to_regprocedure('public.zeus_byggplan_planeringsmal(uuid)') is null
     or to_regprocedure('public.zeus_byggplan_ur_uppdrag()') is null
     or to_regprocedure('public.zeus_projekt_kallrepo(uuid)') is null
     or to_regprocedure('public.zeus_projekt_repo_giltigt(text,text)') is null
     or to_regprocedure('public.zeus_kalluppdrag_projekt(text)') is null
     or to_regclass('public.zeus_projekt_infra') is null or to_regclass('public.agent_events') is null
     or to_regclass('public.zeus_byggplaner') is null or to_regclass('public.zeus_repo_lasningar') is null then
    return 'kräver 230 och 250';
  end if;
  select jsonb_build_object(
           'md5', md5(pg_get_functiondef(p.oid)), 'agare', pg_get_userbyid(p.proowner), 'acl', p.proacl::text,
           'secdef', p.prosecdef, 'volatil', p.provolatile::text, 'config', array_to_string(p.proconfig, ','),
           'kall_md5', md5(pg_get_functiondef('public.zeus_projekt_kallrepo(uuid)'::regprocedure)))
    into v
    from pg_proc p where p.oid = 'public.zeus_byggplan_planeringsmal(uuid)'::regprocedure;
  select v || jsonb_build_object(
           'u_md5', md5(pg_get_functiondef(p.oid)), 'u_agare', pg_get_userbyid(p.proowner), 'u_acl', p.proacl::text,
           'u_secdef', p.prosecdef, 'u_config', array_to_string(p.proconfig, ','))
    into v
    from pg_proc p where p.oid = 'public.zeus_byggplan_ur_uppdrag()'::regprocedure;
  v := v || coalesce(p_ers, '{}'::jsonb);
  return case
    when v ->> 'md5' is distinct from '1b3666d86815e6f31a63d78d4e16c9a4' and v ->> 'md5' is distinct from '7d58d41e5f233302ccb7b3a6e96cdef2'
      then 'okänd källa för zeus_byggplan_planeringsmal (md5 ' || coalesce(v ->> 'md5', '?') || ')'
    when v ->> 'agare' is distinct from 'postgres' or v ->> 'acl' is distinct from '{postgres=X/postgres,service_role=X/postgres}'
      then 'oväntad ägare eller ACL för zeus_byggplan_planeringsmal (' || coalesce(v ->> 'agare', '?') || ', ' || coalesce(v ->> 'acl', '?') || ')'
    when v ->> 'secdef' is distinct from 'true' or v ->> 'volatil' is distinct from 's' or v ->> 'config' is distinct from 'search_path=public'
      then 'oväntad security, volatilitet eller search_path för zeus_byggplan_planeringsmal'
    when v ->> 'u_md5' is distinct from '349be111eb156a98d5e7b5efaffe808a' and v ->> 'u_md5' is distinct from 'ac7c51febdbd5e3c1392e09658250047'
      then 'okänd källa för zeus_byggplan_ur_uppdrag (md5 ' || coalesce(v ->> 'u_md5', '?') || ')'
    when v ->> 'u_agare' is distinct from 'postgres' or v ->> 'u_acl' is distinct from '{postgres=X/postgres}'
         or v ->> 'u_secdef' is distinct from 'true' or v ->> 'u_config' is distinct from 'search_path=public'
      then 'oväntad ägare, ACL, security eller search_path för zeus_byggplan_ur_uppdrag (' || coalesce(v ->> 'u_agare', '?') || ', ' || coalesce(v ->> 'u_acl', '?') || ')'
    when v ->> 'kall_md5' is distinct from 'f0fd69b549dac2f285f6e280f7dd8215'
      then 'okänd källa för zeus_projekt_kallrepo (md5 ' || coalesce(v ->> 'kall_md5', '?') || ')'
    else null end;
end $$;
revoke all on function zeus_byggplan_kalla_327(jsonb) from public, anon, authenticated, service_role;

do $kalla327$
declare v text := zeus_byggplan_kalla_327();
begin
  if v is not null then
    raise exception 'zeus_spärr: 327: %; planeringsmålet och ägarfrågan är orörda', v;
  end if;
end $kalla327$;

-- ================================================================ 2. orsaken när repot inte kan läsas
create or replace function zeus_byggplan_repo_orsak(p_projekt uuid)
returns text language plpgsql stable security definer set search_path = public as $$
declare
  i zeus_projekt_infra;
begin
  if zeus_projekt_kallrepo(p_projekt) is not null then
    return null;
  end if;
  select * into i from zeus_projekt_infra where project_id = p_projekt;
  return case
    when coalesce(i.sjalv, false) then 'zeus_egen_cell'
    when i.project_id is null or coalesce(i.repo, '') = '' then 'repo_saknas'
    when i.status is distinct from 'klar' then 'repo_ej_klart'
    when i.repo = 'Carneteg/zeus-produkter' or lower(split_part(i.repo, '/', 1)) = 'carneteg' then 'organisation_utesluten'
    else 'repo_ogiltigt' end;
end $$;
revoke all on function zeus_byggplan_repo_orsak(uuid) from public, anon, authenticated, service_role;

-- ================================================================ 3. planeringsmålet (230:s, två ändringar märkta 327)
CREATE OR REPLACE FUNCTION public.zeus_byggplan_planeringsmal(p_projekt uuid)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  p board_projects;
  pl zeus_byggplaner;
  v_repo text;
  v_uppfoljning boolean;
  v_foregaende text;
  v_orsak text;
begin
  select * into p from board_projects where id = p_projekt;
  if p.id is null then
    return null;
  end if;
  select * into pl from zeus_byggplaner where project_id = p_projekt order by version desc limit 1;
  v_uppfoljning := coalesce(pl.status = 'klar', false);
  -- 327: repot hämtas med samma villkor som bindningen (250). Kan det inte läsas står orsaken i v_orsak.
  v_repo := zeus_projekt_kallrepo(p_projekt);
  v_orsak := case when v_repo is null then coalesce(zeus_byggplan_repo_orsak(p_projekt), 'repo_saknas') end;
  if v_uppfoljning then
    select string_agg((d ->> 'nr') || '. ' || left(d ->> 'titel', 200) || ': '
                      || coalesce(left(regexp_replace(o.utfall, '\s+', ' ', 'g'), 300), 'godkänd utan utfallstext')
                      || coalesce(' (' || round(o.kostnad_sek, 2) || ' kr)', '')
                      || coalesce(' PR #' || o.pr_nummer, ''), E'\n' order by (d ->> 'nr')::int)
      into v_foregaende
      from jsonb_array_elements(pl.delar) d
      left join lateral (select x.utfall, x.kostnad_sek, x.pr_nummer from zeus_byggorder x
                          where x.plan_id = pl.id and x.del_nr = (d ->> 'nr')::int and x.status = 'godkand'
                          order by x.uppdaterad_at desc limit 1) o on true;
  end if;
  return left('[TEXTLÄGE] [BYGGPLAN ' || p.id || '] '
      || case when v_uppfoljning
              then 'Föreslå nästa byggplan för projektet "' || p.name || '". Det är en uppföljande plan: plan v'
                   || pl.version || ' är klar, alla ' || jsonb_array_length(pl.delar) || ' delar är godkända.'
              else 'Föreslå en byggplan för projektet "' || p.name || '".' end
      || coalesce(E'\n\nTes: ' || left(p.thesis, 600), '')
      || coalesce(E'\nMål: ' || left(p.goal_metric, 300), '')
      || coalesce(E'\nStoppvillkor: ' || left(p.stop_criteria, 300), '')
      || coalesce(E'\nFas: ' || p.phase, '')
      || case when v_uppfoljning then
           E'\n\nFöregående plan v' || pl.version || ' (klar ' || coalesce(to_char(pl.klar_at at time zone 'Europe/Stockholm', 'YYYY-MM-DD'), '') || '): '
           || left(pl.motivering, 600)
           || coalesce(E'\nUtfall per del:\n' || v_foregaende, '')
         else '' end
      || case when v_repo is not null then
           E'\n\nUnderlag: läs projektets underlag i repot ' || v_repo || ' innan du föreslår delarna: '
           || 'docs/*/UNDERLAG.md (för Polymorphic docs/poly/UNDERLAG.md) om filen finns, och README.md. '
           || 'Planen ska bygga vidare på det som redan finns i repot.'
         else  -- 327: repot kan inte läsas; ingen läsning begärs, och planen ska säga det uttryckligen
           E'\n\nRepot kan inte läsas i det här uppdraget (repo_orsak ' || v_orsak || ': '
           || case v_orsak
                when 'zeus_egen_cell' then 'Zeus egen kod läses inte av planeringens läsare'
                when 'repo_saknas' then 'projektet har inget registrerat repo'
                when 'repo_ej_klart' then 'repot är inte färdigt provisionerat'
                when 'organisation_utesluten' then 'repot ligger i en organisation som planeringens läsare inte når'
                else 'repot stämmer inte med projektets organisation och namn' end
           || '). Försök inte läsa repot: repo_lista och repo_las är inte bundna, och fetch_url når inte ett privat repo. '
           || 'Gissa inga sökvägar. Skriv i JSON-blocket, före "delar": "repo_last": false, "repo_orsak": "' || v_orsak || '". '
           || 'Ge varje del som bygger på befintlig kod "kraver_kod": true och lista det du antar i "antaganden"; '
           || 'en del som bara skapar nya filer får "kraver_kod": false och anger dem i "nya".'
         end
      || coalesce(E'\n\nKrav (senaste versionen):\n' || (
           select string_agg('- ' || left(k.bar_text, 400), E'\n')
             from zeus_projekt_krav_innehall k
            where k.project_id = p.id
              and k.version = (select max(version) from zeus_projekt_krav_innehall where project_id = p.id)), '')
      || E'\n\nByggbudget kvar: ' || round(zeus_byggplan_kvar(p.id), 2) || ' kr. Summan av delarna får inte vara högre.'
      || coalesce(E'\n\nÄgarens kommentar till förra förslaget: ' || (
           select left(b.kommentar, 600) from zeus_agarbeslut b join zeus_byggplaner x on x.id = b.byggplan_id
            where x.project_id = p.id and b.kommentar is not null order by b.besvarad_at desc nulls last limit 1), '')
      || coalesce(E'\n\nLärdomar från tidigare byggordrar (alla projekt):\n' || zeus_bygg_lardomar(null, 5), '')
      || case when v_uppfoljning
              then E'\n\nRegler: 1–20 delar i ordning. Skelettet finns redan: bygg vidare på det som är klart och'
                   || ' upprepa inte delar som redan är godkända. Varje del har titel, mål, 1–10 prov för när den är'
                   || ' klar, 1–20 tillåtna'
              else E'\n\nRegler: 1–20 delar i ordning. Del 1 är alltid ett skelett: minsta sida från början till slut med'
                   || ' CI och förhandsvisning. Varje del har titel, mål, 1–10 prov för när den är klar, 1–20 tillåtna' end
      || ' sökvägar (relativa, utan .. och utan .github), en uppskattad kostnad i kronor och klassen koda-liten'
      || ' eller koda-stor. Ingenting publiceras.'
      || E'\n\nSvara med en kort motivering och sist ett enda JSON-block mellan ```json och ```:\n'
      || '{"motivering": "...", "delar": [{"nr": 1, "titel": "...", "mal": "...", "klart_nar": ["..."],'
      || ' "sokvagar": ["..."], "uppskattad_sek": 50, "klass": "koda-liten"}]}', 8000);  -- 229: 50 kr
end $function$
;

-- ================================================================ 4. händelsen byggplan_utan_repo
create or replace function zeus_byggplan_utan_repo_327()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_projekt uuid;
  v_orsak text;
begin
  begin
    v_projekt := zeus_kalluppdrag_projekt(new.goal);
    if v_projekt is not null and exists (select 1 from board_projects where id = v_projekt) then
      v_orsak := zeus_byggplan_repo_orsak(v_projekt);
      if v_orsak is not null then
        insert into agent_events (task_id, event_type, data)
        values (new.id, 'byggplan_utan_repo',
                jsonb_build_object('project_id', v_projekt, 'orsak', v_orsak, 'migration', '327',
                                   'repo', (select nullif(i.repo, '') from zeus_projekt_infra i where i.project_id = v_projekt)));
      end if;
    end if;
  exception when others then
    -- Markeringen får aldrig stoppa planeringsuppdraget.
    raise warning 'zeus_byggplan_utan_repo_327: %', sqlerrm;
  end;
  return null;
end $$;
revoke all on function zeus_byggplan_utan_repo_327() from public, anon, authenticated, service_role;

create or replace trigger zeus_byggplan_utan_repo after insert on agent_tasks
  for each row when (new.goal like '[TEXTLÄGE] [BYGGPLAN %')
  execute function zeus_byggplan_utan_repo_327();

-- ================================================================ 5. planens markering
alter table zeus_byggplaner add column if not exists repo_orsak text;
comment on column zeus_byggplaner.repo_orsak is
  '327: varför repot inte lästes i planeringsuppdraget (zeus_egen_cell, repo_saknas, repo_ej_klart, organisation_utesluten, '
  'repo_ogiltigt, repo_lasfel, repo_ej_last); null = repot lästes. Sätts av databasen när planen tas emot.';

-- Databasens bedömning för ett planeringsuppdrag: händelsen när uppdraget lades, annars projektets läge nu, annars
-- uppdragets läsning (250).
create or replace function zeus_byggplan_plan_repo_orsak(p_task uuid, p_projekt uuid)
returns text language plpgsql stable security definer set search_path = public as $$
declare
  v text;
  s text;
begin
  select e.data ->> 'orsak' into v from agent_events e
   where e.task_id = p_task and e.event_type = 'byggplan_utan_repo' order by e.created_at desc limit 1;
  if v is not null then
    return v;
  end if;
  v := zeus_byggplan_repo_orsak(p_projekt);
  if v is not null then
    return v;
  end if;
  select l.status into s from zeus_repo_lasningar l where l.task_id = p_task and l.project_id = p_projekt;
  return case when s is null then 'repo_ej_last' when s <> 'ok' then 'repo_lasfel' else null end;
end $$;
revoke all on function zeus_byggplan_plan_repo_orsak(uuid, uuid) from public, anon, authenticated, service_role;

create or replace function zeus_byggplan_repo_orsak_satt_327()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  begin
    if new.foreslagen_av_task is not null
       and exists (select 1 from agent_tasks t where t.id = new.foreslagen_av_task and t.goal like '[TEXTLÄGE] [BYGGPLAN %') then
      new.repo_orsak := zeus_byggplan_plan_repo_orsak(new.foreslagen_av_task, new.project_id);
    end if;
  exception when others then
    -- Markeringen får aldrig stoppa planen; kan den inte bedömas räknas repot som oläst.
    new.repo_orsak := 'repo_ej_last';
    raise warning 'zeus_byggplan_repo_orsak_satt_327: %', sqlerrm;
  end;
  return new;
end $$;
revoke all on function zeus_byggplan_repo_orsak_satt_327() from public, anon, authenticated, service_role;

create or replace trigger zeus_byggplaner_repo_orsak before insert on zeus_byggplaner
  for each row execute function zeus_byggplan_repo_orsak_satt_327();

-- Raden i ägarfrågan. Antalet delar med "kraver_kod": true räknas ur planen.
create or replace function zeus_byggplan_repo_obs(p_orsak text, p_delar jsonb)
returns text language sql immutable set search_path = public as $$
  select case when p_orsak is null then null else
    'OBS: repot lästes inte (orsak: ' || p_orsak || ') – delar som kräver befintlig kod ska vara markerade "kraver_kod": true; '
    || (select count(*) from jsonb_array_elements(case when jsonb_typeof(p_delar) = 'array' then p_delar else '[]'::jsonb end) d
         where d ->> 'kraver_kod' = 'true')
    || ' av ' || (case when jsonb_typeof(p_delar) = 'array' then jsonb_array_length(p_delar) else 0 end)
    || E' delar är det. Planen bygger på antaganden om koden.\n\n' end
$$;
revoke all on function zeus_byggplan_repo_obs(text, jsonb) from public, anon, authenticated, service_role;

-- ================================================================ 6. ägarfrågan (230:s zeus_byggplan_ur_uppdrag, tillägg märkta 327)
CREATE OR REPLACE FUNCTION public.zeus_byggplan_ur_uppdrag()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_projekt uuid;
  v_json jsonb;
  r jsonb;
  v_fraga uuid;
  v_namn text;
  v_repo_orsak text;
begin
  begin
    v_projekt := substring(new.goal from '^\[TEXTLÄGE\] \[BYGGPLAN ([0-9a-f-]{36})\]')::uuid;
    v_json := substring(new.result from '```json\s*(\{.*\})\s*```')::jsonb;
    if v_projekt is null or v_json is null then
      raise exception 'zeus_spärr: svaret saknar ett JSON-block med planen';
    end if;
    r := zeus_byggplan_foresla(v_projekt, v_json -> 'delar', v_json ->> 'motivering', new.id);
    select name into v_namn from board_projects where id = v_projekt;
    -- 327: databasens egen bedömning (sparad på planen när den togs emot), aldrig modellens text.
    select pl.repo_orsak into v_repo_orsak from zeus_byggplaner pl where pl.id = (r ->> 'plan_id')::uuid;
    v_fraga := zeus_agarbeslut_skapa('ovrigt',
      left('Godkänn byggplanen för ' || v_namn || ' (version ' || (r ->> 'version') || ')'
           || case when v_repo_orsak is not null then ' – repot lästes inte' else '' end, 200),  -- 327
      left(coalesce(zeus_byggplan_repo_obs(v_repo_orsak, v_json -> 'delar'), '')  -- 327
           || 'Zeus föreslår ' || jsonb_array_length(v_json -> 'delar') || ' delar för totalt ' || (r ->> 'total_sek')
           || ' kr. Motivering: ' || coalesce(v_json ->> 'motivering', '') || E'\n\nDelar: '
           || (select string_agg((x ->> 'nr') || '. ' || (x ->> 'titel') || ' (' || (x ->> 'uppskattad_sek') || ' kr)', '; ')
                 from jsonb_array_elements(v_json -> 'delar') x), 4000),
      'Planen godkänns direkt i exakt den här versionen. Zeus ger första ordern och bygger del för del inom budgeten.',
      'Planen avslås. Med en kommentar föreslår Zeus en ny inom ett dygn, med kommentaren som underlag; utan kommentar väntar Zeus 7 dagar.',  -- 230
      null, null, (r ->> 'total_sek')::numeric, 'zeus');
    update zeus_agarbeslut set byggplan_id = (r ->> 'plan_id')::uuid where id = v_fraga;
    insert into agent_events (task_id, event_type, data)
    values (new.id, 'byggplan_foreslagen', jsonb_build_object('plan_id', r ->> 'plan_id', 'fraga', v_fraga,
                                                              'repo_orsak', v_repo_orsak));  -- 327
  exception when others then
    insert into agent_events (task_id, event_type, data)
    values (new.id, 'byggplan_forslag_nekat', jsonb_build_object('orsak', left(sqlerrm, 300)));
  end;
  return null;
end $function$
;

-- ================================================================ 7. självtest
-- Kör: select * from zeus_selftest_byggplan_repo_327();  Fixturerna rullas tillbaka.
create or replace function zeus_selftest_byggplan_repo_327()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  msg text;
  q uuid;
  t uuid;
  v_text text;
  v_repo text;
  v_ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  underlag constant text := E'\n\nUnderlag: läs projektets underlag i repot ';
begin
  -- 1. Zeus egen cell: ingen begäran om repoläsning, men orsaken, "repo_last": false och "kraver_kod": true; uppdraget
  --    får händelsen byggplan_utan_repo med orsaken zeus_egen_cell, och en plan ur uppdraget får samma orsak.
  msg := null;
  begin
    perform set_config('zeus.moln_dispatch_av', '1', true);
    select i.project_id into q from zeus_projekt_infra i where i.sjalv;
    if q is null then
      insert into board_projects (name, thesis, status, slug) values ('Zeus självtest 327', 'Prov för Zeus egen cell.', 'aktiv', 'project-zeus')
        returning id into q;
      insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, sjalv)
      values (q, 'project-zeus', 'Carneteg/Project-Zeus', '', 'klar', true);
    end if;
    update board_projects set status = 'aktiv' where id = q and status <> 'aktiv';
    v_text := zeus_byggplan_planeringsmal(q);
    if zeus_byggplan_repo_orsak(q) is distinct from 'zeus_egen_cell' then
      msg := 'orsaken är ' || coalesce(zeus_byggplan_repo_orsak(q), 'null');
    elsif position(underlag in v_text) > 0 or position('innan du föreslår delarna' in v_text) > 0 then
      msg := 'målet ber fortfarande om repoläsning';
    elsif position('Repot kan inte läsas i det här uppdraget (repo_orsak zeus_egen_cell:' in v_text) = 0 then
      msg := 'målet säger inte att repot inte kan läsas';
    elsif position('"repo_last": false, "repo_orsak": "zeus_egen_cell"' in v_text) = 0 then
      msg := 'målet ber inte om markeringen repo_last och repo_orsak';
    elsif position('Ge varje del som bygger på befintlig kod "kraver_kod": true' in v_text) = 0 then
      msg := 'målet ber inte om "kraver_kod": true';
    end if;
    if msg is null then
      insert into agent_tasks (goal, workspace_id) values (v_text, v_ws) returning id into t;
      if not exists (select 1 from agent_events e where e.task_id = t and e.event_type = 'byggplan_utan_repo'
                       and e.data ->> 'orsak' = 'zeus_egen_cell' and e.data ->> 'project_id' = q::text) then
        msg := 'uppdraget fick ingen händelse byggplan_utan_repo med orsaken zeus_egen_cell';
      elsif zeus_byggplan_plan_repo_orsak(t, q) is distinct from 'zeus_egen_cell' then
        msg := 'planen ur uppdraget får orsaken ' || coalesce(zeus_byggplan_plan_repo_orsak(t, q), 'null');
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'Zeus egen cell: ingen repoläsning begärs; orsaken och "kraver_kod": true står i målet, i agent_events och på planen';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Ett projekt med ett giltigt repo under projektorganisationen: samma Underlag-rad som före 327, ingen markering
  --    och ingen händelse. Planens markering följer uppdragets läsning (250): ingen läsning ger repo_ej_last, en lyckad
  --    ingen markering och en misslyckad repo_lasfel.
  msg := null;
  begin
    perform set_config('zeus.moln_dispatch_av', '1', true);
    update zeus_installningar set varde = '"zeus-projekt-prov"' where nyckel = 'projekt.github_org';
    insert into board_projects (name, thesis, status, slug) values ('Självtest 327 repo', 'Prov för ett läsbart repo.', 'aktiv', 'sjalvtest-repo-327')
      returning id into q;
    insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, sjalv)
    values (q, 'sjalvtest-repo-327', 'zeus-projekt-prov/sjalvtest-repo-327', '', 'klar', false);
    v_repo := zeus_projekt_kallrepo(q);
    v_text := zeus_byggplan_planeringsmal(q);
    if v_repo is distinct from 'zeus-projekt-prov/sjalvtest-repo-327' then
      msg := 'fixturens repo är inte läsbart: ' || coalesce(v_repo, 'null');
    elsif zeus_byggplan_repo_orsak(q) is not null then
      msg := 'ett läsbart repo fick orsaken ' || zeus_byggplan_repo_orsak(q);
    elsif position(underlag || 'zeus-projekt-prov/sjalvtest-repo-327 innan du föreslår delarna: '
                   || 'docs/*/UNDERLAG.md (för Polymorphic docs/poly/UNDERLAG.md) om filen finns, och README.md. '
                   || 'Planen ska bygga vidare på det som redan finns i repot.' || E'\n\nByggbudget kvar: ' in v_text) = 0 then
      msg := 'Underlag-raden är inte densamma som före 327';
    elsif position('repo_last' in v_text) > 0 or position('repo_orsak' in v_text) > 0 or position('kan inte läsas' in v_text) > 0 then
      msg := 'ett läsbart repo fick markeringen för ett oläsbart';
    end if;
    if msg is null then
      insert into agent_tasks (goal, workspace_id) values (v_text, v_ws) returning id into t;
      if exists (select 1 from agent_events e where e.task_id = t and e.event_type = 'byggplan_utan_repo') then
        msg := 'ett läsbart repo fick händelsen byggplan_utan_repo';
      elsif zeus_byggplan_plan_repo_orsak(t, q) is distinct from 'repo_ej_last' then
        msg := 'utan läsning får planen ' || coalesce(zeus_byggplan_plan_repo_orsak(t, q), 'null') || ', inte repo_ej_last';
      else
        insert into zeus_repo_lasningar (task_id, project_id, repo, status, sha, gren, sokvagar)
        values (t, q, v_repo, 'ok', repeat('a', 40), 'main', array['README.md']);
        if zeus_byggplan_plan_repo_orsak(t, q) is not null then
          msg := 'med en lyckad läsning får planen ' || zeus_byggplan_plan_repo_orsak(t, q);
        else
          update zeus_repo_lasningar set status = 'fel', felklass = 'natverk', sha = null, gren = null, sokvagar = '{}'
           where task_id = t;
          if zeus_byggplan_plan_repo_orsak(t, q) is distinct from 'repo_lasfel' then
            msg := 'med en misslyckad läsning får planen ' || coalesce(zeus_byggplan_plan_repo_orsak(t, q), 'null');
          end if;
        end if;
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ett giltigt repo: samma Underlag-rad som före 327, ingen händelse; planen markeras efter uppdragets läsning';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Ägarfrågans rad: OBS med orsaken och antalet delar med "kraver_kod": true; ingen rad när repot lästes.
  msg := case
    when zeus_byggplan_repo_obs(null, '[{"nr": 1}]'::jsonb) is not null then 'en rad när repot lästes'
    when zeus_byggplan_repo_obs('zeus_egen_cell', '[{"nr": 1, "kraver_kod": true}, {"nr": 2, "kraver_kod": false}, {"nr": 3}]'::jsonb)
         is distinct from 'OBS: repot lästes inte (orsak: zeus_egen_cell) – delar som kräver befintlig kod ska vara markerade '
                          || E'"kraver_kod": true; 1 av 3 delar är det. Planen bygger på antaganden om koden.\n\n'
      then 'raden: ' || coalesce(zeus_byggplan_repo_obs('zeus_egen_cell', '[{"nr": 1, "kraver_kod": true}, {"nr": 2}, {"nr": 3}]'::jsonb), 'null')
    when zeus_byggplan_repo_obs('repo_saknas', 'null'::jsonb) not like 'OBS: repot lästes inte (orsak: repo_saknas)%0 av 0 delar%'
      then 'raden utan delar'
    when position('zeus_byggplan_repo_obs(v_repo_orsak' in pg_get_functiondef('zeus_byggplan_ur_uppdrag()'::regprocedure)) = 0
      or position('repot lästes inte'' else' in pg_get_functiondef('zeus_byggplan_ur_uppdrag()'::regprocedure)) = 0
      then 'ägarfrågan använder inte raden eller rubriken'
    when not exists (select 1 from pg_trigger g where g.tgrelid = 'zeus_byggplaner'::regclass and g.tgname = 'zeus_byggplaner_repo_orsak'
                       and g.tgfoid = 'zeus_byggplan_repo_orsak_satt_327()'::regprocedure and g.tgenabled = 'O')
      then 'triggern zeus_byggplaner_repo_orsak saknas eller är av'
    else null end;
  test := 'ägarfrågan: "OBS: repot lästes inte (orsak: …)" och antalet delar med "kraver_kod": true, ur planens repo_orsak';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 4. Källkontrollen: godtar läget nu (327:s källor) och driftens, och stoppar en okänd källa, fel ACL, fel ägare, fel
  --    security och en annan zeus_projekt_kallrepo. Självtestet och hjälparna är stängda för API-rollerna.
  msg := case
    when zeus_byggplan_kalla_327() is not null then 'läget nu underkänns: ' || zeus_byggplan_kalla_327()
    when md5(pg_get_functiondef('zeus_byggplan_planeringsmal(uuid)'::regprocedure)) <> '7d58d41e5f233302ccb7b3a6e96cdef2'
      then 'planeringsmålet är inte 327:s'
    when md5(pg_get_functiondef('zeus_byggplan_ur_uppdrag()'::regprocedure)) <> 'ac7c51febdbd5e3c1392e09658250047'
      then 'ägarfrågans funktion är inte 327:s'
    when zeus_byggplan_kalla_327('{"md5": "1b3666d86815e6f31a63d78d4e16c9a4", "u_md5": "349be111eb156a98d5e7b5efaffe808a"}') is not null
      then 'driftens källor (230) underkänns'
    when coalesce(zeus_byggplan_kalla_327('{"md5": "00000000000000000000000000000000"}'), '') not like 'okänd källa för zeus_byggplan_planeringsmal%'
      then 'en okänd källa för planeringsmålet godtas'
    when coalesce(zeus_byggplan_kalla_327('{"u_md5": "00000000000000000000000000000000"}'), '') not like 'okänd källa för zeus_byggplan_ur_uppdrag%'
      then 'en okänd källa för ägarfrågan godtas'
    when coalesce(zeus_byggplan_kalla_327('{"acl": "{postgres=X/postgres,service_role=X/postgres,anon=X/postgres}"}'), '') not like 'oväntad ägare eller ACL%'
      then 'en ändrad ACL godtas'
    when coalesce(zeus_byggplan_kalla_327('{"u_acl": "{postgres=X/postgres,service_role=X/postgres}"}'), '') not like 'oväntad ägare, ACL%'
      then 'en ändrad ACL för ägarfrågan godtas'
    when coalesce(zeus_byggplan_kalla_327('{"agare": "supabase_admin"}'), '') not like 'oväntad ägare eller ACL%' then 'en annan ägare godtas'
    when coalesce(zeus_byggplan_kalla_327('{"secdef": false}'), '') not like 'oväntad security%' then 'security invoker godtas'
    when coalesce(zeus_byggplan_kalla_327('{"config": "search_path=public, pg_temp"}'), '') not like 'oväntad security%' then 'en annan search_path godtas'
    when coalesce(zeus_byggplan_kalla_327('{"kall_md5": "00000000000000000000000000000000"}'), '') not like 'okänd källa för zeus_projekt_kallrepo%'
      then 'en annan zeus_projekt_kallrepo godtas'
    when not exists (select 1 from pg_trigger g where g.tgrelid = 'agent_tasks'::regclass and g.tgname = 'zeus_byggplan_utan_repo'
                       and g.tgfoid = 'zeus_byggplan_utan_repo_327()'::regprocedure and g.tgenabled = 'O')
      then 'triggern zeus_byggplan_utan_repo saknas eller är av'
    when exists (select 1 from unnest(array['zeus_selftest_byggplan_repo_327()', 'zeus_byggplan_kalla_327(jsonb)',
                                            'zeus_byggplan_repo_orsak(uuid)', 'zeus_byggplan_plan_repo_orsak(uuid,uuid)',
                                            'zeus_byggplan_repo_obs(text,jsonb)']) f(n),
                        unnest(array['anon', 'authenticated', 'service_role']) r(n)
                  where has_function_privilege(r.n, f.n, 'execute'))
      then 'en API-roll kan anropa självtestet eller en hjälpare'
    else null end;
  test := 'källkontrollen godtar 230:s och 327:s källor och stoppar okänd källa, ACL, ägare, security och kallrepo';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
end $$;
revoke all on function zeus_selftest_byggplan_repo_327() from public, anon, authenticated, service_role;

-- ================================================================ 8. efterkontroll
do $efter327$
begin
  if zeus_byggplan_kalla_327() is not null then
    raise exception 'zeus_spärr: 327: efter bytet: %', zeus_byggplan_kalla_327();
  end if;
  if md5(pg_get_functiondef('zeus_byggplan_planeringsmal(uuid)'::regprocedure)) <> '7d58d41e5f233302ccb7b3a6e96cdef2'
     or md5(pg_get_functiondef('zeus_byggplan_ur_uppdrag()'::regprocedure)) <> 'ac7c51febdbd5e3c1392e09658250047' then
    raise exception 'zeus_spärr: 327: planeringsmålet eller ägarfrågan blev inte 327:s';
  end if;
  if not exists (select 1 from pg_trigger g where g.tgrelid = 'agent_tasks'::regclass and g.tgname = 'zeus_byggplan_utan_repo'
                   and g.tgfoid = 'zeus_byggplan_utan_repo_327()'::regprocedure and g.tgenabled = 'O')
     or not exists (select 1 from pg_trigger g where g.tgrelid = 'zeus_byggplaner'::regclass and g.tgname = 'zeus_byggplaner_repo_orsak'
                      and g.tgfoid = 'zeus_byggplan_repo_orsak_satt_327()'::regprocedure and g.tgenabled = 'O') then
    raise exception 'zeus_spärr: 327: en trigger saknas';
  end if;
  if not exists (select 1 from information_schema.columns
                  where table_schema = 'public' and table_name = 'zeus_byggplaner' and column_name = 'repo_orsak' and data_type = 'text') then
    raise exception 'zeus_spärr: 327: kolumnen zeus_byggplaner.repo_orsak saknas';
  end if;
  if exists (select 1 from pg_proc p
              where p.oid in ('zeus_byggplan_kalla_327(jsonb)'::regprocedure, 'zeus_byggplan_repo_orsak(uuid)'::regprocedure,
                              'zeus_byggplan_utan_repo_327()'::regprocedure, 'zeus_selftest_byggplan_repo_327()'::regprocedure,
                              'zeus_byggplan_plan_repo_orsak(uuid,uuid)'::regprocedure, 'zeus_byggplan_repo_orsak_satt_327()'::regprocedure,
                              'zeus_byggplan_repo_obs(text,jsonb)'::regprocedure)
                and (pg_get_userbyid(p.proowner) <> 'postgres' or p.proacl::text is distinct from '{postgres=X/postgres}')) then
    raise exception 'zeus_spärr: 327: en ny funktion har fel ägare eller rättigheter';
  end if;
end $efter327$;
