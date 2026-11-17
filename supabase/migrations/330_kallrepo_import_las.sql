-- 330: planeraren får läsa ett importerat och verifierat Carneteg-repo (Mingle). Zeus egna repon läses aldrig den här vägen.
--
-- Beslut: Tobias 2026-11-17, "ja till dessa: Läsrätt till importerade Carneteg-repon (Mingle)". Project-Zeus ingår
-- inte i beslutet och förblir uteslutet. Tobias har samma dag själv satt appen Zeus byggare till "Only select
-- repositories" (Mingle och Project-Zeus) och lagt en regel för main i Carneteg/Mingle (PR krävs, ingen force push,
-- ingen bypass för appen). Underlag: UTREDNING-CARNETEG-LASRATT (bara SELECT i drift 2026-11-17).
--
-- Före 330 gav zeus_projekt_kallrepo (250) null för Mingle: villkoret zeus_projekt_repo_giltigt (186) godtar aldrig
-- organisationen Carneteg. Planeraren (BYGGPLAN och OMPLANERA) fick därför inget repo att läsa, och 327 markerade
-- planen med repo_orsak organisation_utesluten. Provisioneringens underlag (237) och byggvägen (240) läser redan Mingle
-- på egna vägar; 330 ger planeringens läsväg samma slags egen gren och rör inte projektvägens villkor.
--
-- 1. Källkontroll först (inline, före varje ändring). zeus_projekt_kallrepo har 250:s md5(pg_get_functiondef)
--    f0fd69b549dac2f285f6e280f7dd8215 eller 330:s, zeus_repo_for_uppdrag driftens e96be54ad80544859bc8264e155ea7da
--    eller 330:s, och 327:s zeus_byggplan_kalla_327 driftens f9850cd03d32491c6c6ec4420fb1dfff eller 330:s (lästa med
--    SELECT i drift 2026-11-17), med driftens ägare, ACL, security, volatilitet och search_path. Finns 330:s hjälpare
--    redan ska den vara 330:s. Annars stoppar "zeus_spärr: 330: ..." och ingenting ändras.
-- 2. zeus_projekt_kallrepo_import(projekt), ny: repot när projektets infrarad är importerad (237) och verifierad av
--    provisioneringen (status klar, repo_id och repo_sha satta), inte Zeus egen cell (sjalv), exakt samma repo som
--    importen, ägaren exakt Carneteg, inte Carneteg/Project-Zeus eller Carneteg/zeus-produkter, giltigt enligt 237:s
--    zeus_projekt_import_repo_giltigt och med i appens urval. Urvalet speglar installationens "Only select
--    repositories" utan Project-Zeus och står fast i funktionen (i dag bara Carneteg/Mingle): ett nytt repo kräver en
--    ny migration och ett nytt ja. Annars null.
-- 3. zeus_projekt_kallrepo(projekt): 250:s villkor ordagrant, plus en andra gren (märkt 330) som ger
--    zeus_projekt_kallrepo_import. Grenarna utesluter varandra: den första kräver en annan ägare än Carneteg
--    (zeus_projekt_repo_giltigt), den andra exakt Carneteg.
-- 4. zeus_repo_for_uppdrag(uppdrag, exekverare): samma svar som förut, plus "importerad" (sant bara när repot är
--    importens, enligt databasen) och för en import "repo_id" (det id som provisioneringen verifierade, 237).
--    Exekveraren läser då med en läsnyckel för exakt det repot (cloud/repo_las.py, github_app.installation_token_import
--    med contents read och metadata read) och läser ingenting om GitHubs repo har ett annat id, ett annat full_name
--    eller är en fork (granskningen av 26e3fc34, M1; samma mönster som 237 i cloud/provision.py). Modellen väljer
--    aldrig repo och aldrig väg.
-- 5. zeus_byggplan_kalla_327 (327:s källkontroll, används av 327:s självtest) godtar också 330:s
--    zeus_projekt_kallrepo; i övrigt ordagrant. Utan det blir zeus_selftest_byggplan_repo_327 röd efter 330.
-- 6. Självtest zeus_selftest_kallrepo_import_330 (fixturerna rullas tillbaka, ingen API-roll): det importerade
--    repot ger repot och importerad; Project-Zeus, ett overifierat repo, ett repo i en annan organisation och ett
--    repo utanför appens urval nekas; källorna och rättigheterna.
-- 7. Efterkontroll.
--
-- Inga nya rättigheter: hjälparen och självtestet har alla rättigheter återkallade för public, anon, authenticated och
-- service_role; de ersatta funktionerna behåller ägare och ACL. Inga tabeller, inga rader och ingen dynamisk SQL.
-- zeus_projekt_repo_giltigt (186), github_app.installation_token och provisioneringens villkor ändras inte.
-- Driftordning: kräver 237, 250 och 327. 237 och 250 är i drift; 327 är driftsatt 2026-11-17 (zeus-drift-godkand
-- körning 65) men står under ej_i_drift i STATUS.json tills kvittot är mergat, och grinden väntar på det.
-- Självtest: select * from zeus_selftest_kallrepo_import_330();
-- Prov: tests/db/kallrepo_import_330.sh (i tests/db/selftest.sh) och tests/test_migration_330.py.
-- Återställning: supabase/rollback/330_kallrepo_import_las.sql (driftens tre definitioner ordagrant).

-- ================================================================ 1. källkontroll
do $kalla330$
declare
  v_fel text;
begin
  if to_regprocedure('public.zeus_projekt_kallrepo(uuid)') is null
     or to_regprocedure('public.zeus_repo_for_uppdrag(uuid,uuid)') is null
     or to_regprocedure('public.zeus_kalluppdrag_las(uuid,uuid)') is null
     or to_regprocedure('public.zeus_byggplan_kalla_327(jsonb)') is null
     or to_regprocedure('public.zeus_projekt_repo_giltigt(text,text)') is null
     or to_regprocedure('public.zeus_projekt_import_repo_giltigt(text)') is null
     or to_regclass('public.zeus_projekt_import') is null
     or not exists (select 1 from information_schema.columns where table_schema = 'public'
                     and table_name = 'zeus_projekt_infra' and column_name = 'importerad') then
    raise exception 'zeus_spärr: 330: kräver 237, 250 och 327; ingenting ändrat';
  end if;
  select case
    when md5(pg_get_functiondef(p.oid)) not in ('f0fd69b549dac2f285f6e280f7dd8215', '43d873ed4eebb1575adfe22750d59f5e')
      then 'okänd källa för zeus_projekt_kallrepo (md5 ' || md5(pg_get_functiondef(p.oid)) || ')'
    when pg_get_userbyid(p.proowner) <> 'postgres' or coalesce(p.proacl::text, '') <> '{postgres=X/postgres}'
         or not p.prosecdef or p.provolatile <> 's' or coalesce(array_to_string(p.proconfig, ','), '') <> 'search_path=public'
      then 'oväntad ägare, ACL, security, volatilitet eller search_path för zeus_projekt_kallrepo (' || coalesce(p.proacl::text, '') || ')'
    end into v_fel
    from pg_proc p where p.oid = 'public.zeus_projekt_kallrepo(uuid)'::regprocedure;
  if v_fel is null then
    select case
      when md5(pg_get_functiondef(p.oid)) not in ('e96be54ad80544859bc8264e155ea7da', '26309613d0c481e51d7a7f8338578b1e')
        then 'okänd källa för zeus_repo_for_uppdrag (md5 ' || md5(pg_get_functiondef(p.oid)) || ')'
      when pg_get_userbyid(p.proowner) <> 'postgres' or coalesce(p.proacl::text, '') <> '{postgres=X/postgres,service_role=X/postgres}'
           or not p.prosecdef or p.provolatile <> 's' or coalesce(array_to_string(p.proconfig, ','), '') <> 'search_path=public'
        then 'oväntad ägare, ACL, security, volatilitet eller search_path för zeus_repo_for_uppdrag (' || coalesce(p.proacl::text, '') || ')'
      end into v_fel
      from pg_proc p where p.oid = 'public.zeus_repo_for_uppdrag(uuid,uuid)'::regprocedure;
  end if;
  if v_fel is null then
    select case
      when md5(pg_get_functiondef(p.oid)) not in ('f9850cd03d32491c6c6ec4420fb1dfff', '5fd4c8e9997537df45d8f2e9fa06b3f5')
        then 'okänd källa för zeus_byggplan_kalla_327 (md5 ' || md5(pg_get_functiondef(p.oid)) || ')'
      when pg_get_userbyid(p.proowner) <> 'postgres' or coalesce(p.proacl::text, '') <> '{postgres=X/postgres}'
           or p.prosecdef or p.provolatile <> 's' or coalesce(array_to_string(p.proconfig, ','), '') <> 'search_path=public'
        then 'oväntad ägare, ACL, security, volatilitet eller search_path för zeus_byggplan_kalla_327 (' || coalesce(p.proacl::text, '') || ')'
      end into v_fel
      from pg_proc p where p.oid = 'public.zeus_byggplan_kalla_327(jsonb)'::regprocedure;
  end if;
  if v_fel is null and to_regprocedure('public.zeus_projekt_kallrepo_import(uuid)') is not null then
    select case
      when md5(pg_get_functiondef(p.oid)) <> '4cf0cb78348da74a7a1e476a5ed81cd3'
        then 'okänd källa för zeus_projekt_kallrepo_import (md5 ' || md5(pg_get_functiondef(p.oid)) || ')'
      when pg_get_userbyid(p.proowner) <> 'postgres' or coalesce(p.proacl::text, '') <> '{postgres=X/postgres}'
        then 'oväntad ägare eller ACL för zeus_projekt_kallrepo_import (' || coalesce(p.proacl::text, '') || ')'
      end into v_fel
      from pg_proc p where p.oid = 'public.zeus_projekt_kallrepo_import(uuid)'::regprocedure;
  end if;
  if v_fel is not null then
    raise exception 'zeus_spärr: 330: %; ingenting ändrat', v_fel;
  end if;
end $kalla330$;

-- ================================================================ 2. det importerade repot
-- 330: ett importerat (237) och verifierat Carneteg-repo i appens urval, annars null. Aldrig Zeus egna repon.
create or replace function zeus_projekt_kallrepo_import(p_projekt uuid)
returns text language sql stable security definer set search_path = public as $$
  select i.repo from zeus_projekt_infra i
    join zeus_projekt_import imp on imp.project_id = i.project_id
   where i.project_id = p_projekt and i.status = 'klar' and i.importerad and not coalesce(i.sjalv, false)
     and i.repo_id is not null and i.repo_sha is not null
     and i.repo = imp.repo
     and split_part(i.repo, '/', 1) = 'Carneteg'
     and lower(i.repo) not in ('carneteg/project-zeus', 'carneteg/zeus-produkter')
     and zeus_projekt_import_repo_giltigt(i.repo)
     -- Appens urval (Only select repositories: Mingle och Project-Zeus, Tobias 2026-11-17) utan Project-Zeus.
     and i.repo = any (array['Carneteg/Mingle'])
$$;
revoke all on function zeus_projekt_kallrepo_import(uuid) from public, anon, authenticated, service_role;

-- ================================================================ 3. kallrepo med den andra grenen
create or replace function zeus_projekt_kallrepo(p_projekt uuid)
returns text language sql stable security definer set search_path = public as $$
  select i.repo from zeus_projekt_infra i
   where i.project_id = p_projekt and i.status = 'klar' and not coalesce(i.sjalv, false)
     and i.repo <> 'Carneteg/zeus-produkter' and zeus_projekt_repo_giltigt(i.repo, i.slug)
  union all
  -- 330: ett importerat och verifierat Carneteg-repo i appens urval (zeus_projekt_kallrepo_import).
  select r.repo from (select zeus_projekt_kallrepo_import(p_projekt) as repo) r where r.repo is not null
  limit 1
$$;

-- ================================================================ 4. exekverarens svar
create or replace function zeus_repo_for_uppdrag(p_task uuid, p_worker uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare u jsonb := zeus_kalluppdrag_las(p_task, p_worker); v_repo text := u ->> 'repo'; v_imp boolean;
begin
  -- 330: databasen avgör läsvägen; sant bara när repot är projektets import.
  v_imp := v_repo is not null and v_repo is not distinct from zeus_projekt_kallrepo_import((u ->> 'project_id')::uuid);
  return jsonb_build_object('project_id', u ->> 'project_id', 'repo', v_repo,
                            'org', case when v_repo is not null then split_part(v_repo, '/', 1) end,
                            'slug', case when v_repo is not null then split_part(v_repo, '/', 2) end,
                            'importerad', v_imp,
                            -- 330 (M1): läsningen binds till det repo_id som provisioneringen verifierade.
                            'repo_id', case when v_imp then (select i.repo_id from zeus_projekt_infra i
                                                              where i.project_id = (u ->> 'project_id')::uuid) end);
end $$;

-- ================================================================ 5. 327:s källkontroll godtar 330:s kallrepo
CREATE OR REPLACE FUNCTION public.zeus_byggplan_kalla_327(p_ers jsonb DEFAULT '{}'::jsonb)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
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
    -- 330: också 330:s zeus_projekt_kallrepo (250:s villkor ordagrant plus importens gren).
    when v ->> 'kall_md5' is distinct from 'f0fd69b549dac2f285f6e280f7dd8215' and v ->> 'kall_md5' is distinct from '43d873ed4eebb1575adfe22750d59f5e'
      then 'okänd källa för zeus_projekt_kallrepo (md5 ' || coalesce(v ->> 'kall_md5', '?') || ')'
    else null end;
end $function$
;

-- ================================================================ 6. självtest
-- Kör: select * from zeus_selftest_kallrepo_import_330();  Fixturerna rullas tillbaka.
create or replace function zeus_selftest_kallrepo_import_330()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  msg text;
  q uuid;
  f uuid;
  t uuid;
  w uuid;
  u jsonb;
  v_repo text;
  v_ws uuid := (select id from zeus_workspaces where slug = 'zeus');
begin
  -- Fixturen: ett importerat och verifierat Carneteg-repo i appens urval. Finns Carneteg/Mingle redan (drift) används
  -- det projektet; annars skapas ett. Allt rullas tillbaka.
  -- 1. Det importerade repot: kallrepo ger exakt repot och exekverarens svar säger importerad; ett projekt i
  --    projektorganisationen är som före 330 (importerad false).
  msg := null;
  begin
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('zeus.forstaelse_fn', '1', true);
    update zeus_installningar set varde = '"zeus-projekt-prov330"' where nyckel = 'projekt.github_org';
    select imp.project_id into q from zeus_projekt_import imp where imp.repo = 'Carneteg/Mingle';
    if q is null then
      insert into board_projects (name, thesis, status, slug) values ('Självtest 330 import', 'Prov för ett importerat repo.', 'aktiv', 'sjalvtest-import-330')
        returning id into q;
      insert into zeus_projekt_import (project_id, repo, las_forst, bkb_kategorier, mandat_text, motivering)
      values (q, 'Carneteg/Mingle', array['README.md'], array['publicering'], 'Självtest 330: mandat.', 'Självtest 330: motivering.');
      insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, sjalv, importerad, repo_id, repo_sha)
      values (q, 'mingle', 'Carneteg/Mingle', '', 'klar', false, true, '330', repeat('a', 40));
    else
      update zeus_projekt_infra set status = 'klar', importerad = true, repo_id = coalesce(repo_id, '330'),
             repo_sha = coalesce(repo_sha, repeat('a', 40))
       where project_id = q;
    end if;
    -- Ett projekt i projektorganisationen (som Polymorphic), oberoende av importen.
    insert into board_projects (name, thesis, status, slug) values ('Självtest 330 eget', 'Prov för ett eget repo.', 'aktiv', 'sjalvtest-eget-330')
      returning id into f;
    insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, sjalv)
    values (f, 'sjalvtest-eget-330', 'zeus-projekt-prov330/sjalvtest-eget-330', '', 'klar', false);
    insert into agent_workers (name, enabled) values ('zeus-selftest-330', true) returning id into w;
    -- Ett planeringsuppdrag läggs för det egna projektet (ingen baslinje håller det) och pekas sedan om till importen,
    -- så att provet också gäller ett importerat projekt vars baslinje väntar på ägaren (Mingle i drift).
    insert into agent_tasks (goal, workspace_id, status, claimed_by, claimed_at)
    values ('[TEXTLÄGE] [BYGGPLAN ' || f || '] Självtest 330.', v_ws, 'claimed', w, now()) returning id into t;
    u := zeus_repo_for_uppdrag(t, w);
    if zeus_projekt_kallrepo(f) is distinct from 'zeus-projekt-prov330/sjalvtest-eget-330' then
      msg := 'projektorganisationens repo är inte läsbart: ' || coalesce(zeus_projekt_kallrepo(f), 'null');
    elsif zeus_projekt_kallrepo_import(f) is not null then
      msg := 'projektorganisationens repo räknas som import';
    elsif u ->> 'repo' is distinct from 'zeus-projekt-prov330/sjalvtest-eget-330' or u ->> 'org' is distinct from 'zeus-projekt-prov330'
          or u ->> 'slug' is distinct from 'sjalvtest-eget-330' or (u ->> 'importerad')::boolean is distinct from false
          or u ->> 'repo_id' is not null then
      msg := 'exekverarens svar för ett eget repo: ' || u::text;
    elsif zeus_projekt_kallrepo(q) is distinct from 'Carneteg/Mingle' then
      msg := 'det importerade repot är inte läsbart: ' || coalesce(zeus_projekt_kallrepo(q), 'null');
    elsif zeus_projekt_kallrepo_import(q) is distinct from 'Carneteg/Mingle' then
      msg := 'importens gren ger ' || coalesce(zeus_projekt_kallrepo_import(q), 'null');
    elsif zeus_projekt_repo_giltigt('Carneteg/Mingle', 'mingle') then
      msg := '186:s projektväg godtar Carneteg';
    end if;
    if msg is null then
      update agent_tasks set goal = replace(goal, f::text, q::text) where id = t;
      u := zeus_repo_for_uppdrag(t, w);
      if u ->> 'repo' is distinct from 'Carneteg/Mingle' or u ->> 'org' is distinct from 'Carneteg'
         or u ->> 'slug' is distinct from 'Mingle' or (u ->> 'importerad')::boolean is distinct from true
         or u ->> 'project_id' is distinct from q::text
         or u ->> 'repo_id' is distinct from (select i.repo_id from zeus_projekt_infra i where i.project_id = q) then
        msg := 'exekverarens svar för importen: ' || u::text;
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'importerat och verifierat Carneteg-repo: kallrepo ger repot och exekverarens svar importerad; ett eget repo som förut';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Project-Zeus nekas: Zeus egen cell ger null, och Project-Zeus och zeus-produkter kan varken bli en import eller en
  --    importerad infrarad; en infrarad med zeus-produkter (som 146) ger null.
  msg := null;
  begin
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('zeus.forstaelse_fn', '1', true);
    select i.project_id into q from zeus_projekt_infra i where i.sjalv;
    if q is null then
      insert into board_projects (name, thesis, status, slug) values ('Zeus självtest 330', 'Prov för Zeus egen cell.', 'aktiv', 'project-zeus')
        returning id into q;
      insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, sjalv)
      values (q, 'project-zeus', 'Carneteg/Project-Zeus', '', 'klar', true);
    end if;
    update zeus_projekt_infra set status = 'klar', repo_id = coalesce(repo_id, '330'), repo_sha = coalesce(repo_sha, repeat('a', 40))
     where project_id = q;
    if zeus_projekt_kallrepo(q) is not null or zeus_projekt_kallrepo_import(q) is not null then
      msg := 'Zeus egen cell fick ett repo att läsa';
    end if;
    if msg is null then
      begin
        update zeus_projekt_infra set importerad = true where project_id = q;
        msg := 'Zeus egen cell kunde märkas som importerad';
      exception when check_violation then null;
      end;
    end if;
    if msg is null then
      insert into board_projects (name, thesis, status, slug) values ('Självtest 330 PZ', 'Prov för Project-Zeus som import.', 'aktiv', 'sjalvtest-pz-330')
        returning id into f;
      begin
        insert into zeus_projekt_import (project_id, repo, las_forst, bkb_kategorier, mandat_text, motivering)
        values (f, 'carneteg/project-zeus', array['README.md'], array['publicering'], 'Självtest 330: mandat.', 'Självtest 330: motivering.');
        msg := 'Project-Zeus kunde registreras som import';
      exception when check_violation then null;
      end;
    end if;
    if msg is null then
      begin
        insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, sjalv, importerad, repo_id, repo_sha)
        values (f, 'project-zeus', 'Carneteg/Project-Zeus', '', 'klar', false, true, '330', repeat('a', 40));
        msg := 'Project-Zeus kunde bli en importerad infrarad';
      exception when check_violation then null;
      end;
    end if;
    if msg is null then
      insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, sjalv, importerad, repo_id, repo_sha)
      values (f, 'project-zeus', 'Carneteg/Project-Zeus', '', 'klar', false, false, '330', repeat('a', 40));
      if zeus_projekt_kallrepo(f) is not null or zeus_projekt_kallrepo_import(f) is not null then
        msg := 'en icke-importerad infrarad med Carneteg/Project-Zeus fick ett repo att läsa';
      end if;
    end if;
    if msg is null then
      insert into board_projects (name, thesis, status, slug) values ('Självtest 330 produkter', 'Prov för zeus-produkter.', 'aktiv', 'sjalvtest-produkter-330')
        returning id into f;
      insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, sjalv, repo_id, repo_sha)
      values (f, 'sjalvtest-produkter-330', 'Carneteg/zeus-produkter', '', 'klar', false, '330', repeat('a', 40));
      if zeus_projekt_kallrepo(f) is not null then
        msg := 'zeus-produkter fick ett repo att läsa';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'Project-Zeus nekas: egen cell null, ingen import eller importerad infrarad för Project-Zeus eller zeus-produkter';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Ett overifierat repo nekas: utan repo_id, utan repo_sha, inte klar, inte märkt importerad, eller ett annat repo
  --    än importens ger null.
  msg := null;
  begin
    perform set_config('zeus.forstaelse_fn', '1', true);
    select imp.project_id into q from zeus_projekt_import imp where imp.repo = 'Carneteg/Mingle';
    if q is null then
      insert into board_projects (name, thesis, status, slug) values ('Självtest 330 overifierad', 'Prov för ett overifierat repo.', 'aktiv', 'sjalvtest-overifierad-330')
        returning id into q;
      insert into zeus_projekt_import (project_id, repo, las_forst, bkb_kategorier, mandat_text, motivering)
      values (q, 'Carneteg/Mingle', array['README.md'], array['publicering'], 'Självtest 330: mandat.', 'Självtest 330: motivering.');
      insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, sjalv, importerad, repo_id, repo_sha)
      values (q, 'mingle', 'Carneteg/Mingle', '', 'klar', false, true, '330', repeat('a', 40));
    end if;
    update zeus_projekt_infra set status = 'klar', importerad = true, repo = 'Carneteg/Mingle', repo_id = '330', repo_sha = repeat('a', 40)
     where project_id = q;
    if zeus_projekt_kallrepo(q) is distinct from 'Carneteg/Mingle' then
      msg := 'fixturen är inte läsbar: ' || coalesce(zeus_projekt_kallrepo(q), 'null');
    end if;
    update zeus_projekt_infra set repo_id = null where project_id = q;
    if msg is null and zeus_projekt_kallrepo(q) is not null then msg := 'ett repo utan repo_id läses'; end if;
    update zeus_projekt_infra set repo_id = '330', repo_sha = null where project_id = q;
    if msg is null and zeus_projekt_kallrepo(q) is not null then msg := 'ett repo utan repo_sha läses'; end if;
    update zeus_projekt_infra set repo_sha = repeat('a', 40), status = 'vantar' where project_id = q;
    if msg is null and zeus_projekt_kallrepo(q) is not null then msg := 'ett repo som inte är klart läses'; end if;
    update zeus_projekt_infra set status = 'klar', importerad = false where project_id = q;
    if msg is null and zeus_projekt_kallrepo(q) is not null then msg := 'en infrarad som inte är importerad läses'; end if;
    update zeus_projekt_infra set importerad = true where project_id = q;
    if msg is null and zeus_projekt_kallrepo(q) is distinct from 'Carneteg/Mingle' then msg := 'fixturen blev inte läsbar igen'; end if;
    -- En import av ett annat repo, men infraraden pekar på ett repo i urvalet: läses inte.
    insert into board_projects (name, thesis, status, slug) values ('Självtest 330 annat', 'Prov för ett annat repo än importens.', 'aktiv', 'sjalvtest-annat-330')
      returning id into f;
    insert into zeus_projekt_import (project_id, repo, las_forst, bkb_kategorier, mandat_text, motivering)
    values (f, 'Carneteg/Sjalvtest-Annat-330', array['README.md'], array['publicering'], 'Självtest 330: mandat.', 'Självtest 330: motivering.');
    insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, sjalv, importerad, repo_id, repo_sha)
    values (f, 'mingle', 'Carneteg/Mingle', '', 'klar', false, true, '330', repeat('a', 40));
    if msg is null and (zeus_projekt_kallrepo(f) is not null or zeus_projekt_kallrepo_import(f) is not null) then
      msg := 'ett infrarepo som skiljer sig från importens läses';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'overifierat repo nekas: utan repo_id eller repo_sha, inte klart, inte importerat eller annat repo än importens';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 4. En annan organisation och ett repo utanför appens urval nekas, fast importen och infraraden är verifierade.
  msg := null;
  begin
    perform set_config('zeus.forstaelse_fn', '1', true);
    update zeus_installningar set varde = '"zeus-projekt-prov330"' where nyckel = 'projekt.github_org';
    insert into board_projects (name, thesis, status, slug) values ('Självtest 330 annan org', 'Prov för en annan organisation.', 'aktiv', 'sjalvtest-annan-330')
      returning id into q;
    insert into zeus_projekt_import (project_id, repo, las_forst, bkb_kategorier, mandat_text, motivering)
    values (q, 'annan-org-330/Mingle', array['README.md'], array['publicering'], 'Självtest 330: mandat.', 'Självtest 330: motivering.');
    insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, sjalv, importerad, repo_id, repo_sha)
    values (q, 'mingle', 'annan-org-330/Mingle', '', 'klar', false, true, '330', repeat('a', 40));
    if zeus_projekt_kallrepo(q) is not null or zeus_projekt_kallrepo_import(q) is not null then
      msg := 'ett importerat repo i en annan organisation läses';
    end if;
    -- Projektorganisationen som import, med ett namn som inte är projektets slug: inte heller Carneteg.
    insert into board_projects (name, thesis, status, slug) values ('Självtest 330 projektorg', 'Prov för projektorganisationen.', 'aktiv', 'sjalvtest-projorg-330')
      returning id into q;
    insert into zeus_projekt_import (project_id, repo, las_forst, bkb_kategorier, mandat_text, motivering)
    values (q, 'zeus-projekt-prov330/Annat-Repo', array['README.md'], array['publicering'], 'Självtest 330: mandat.', 'Självtest 330: motivering.');
    insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, sjalv, importerad, repo_id, repo_sha)
    values (q, 'sjalvtest-projorg-330', 'zeus-projekt-prov330/Annat-Repo', '', 'klar', false, true, '330', repeat('a', 40));
    if msg is null and (zeus_projekt_kallrepo(q) is not null or zeus_projekt_kallrepo_import(q) is not null) then
      msg := 'ett importerat repo i projektorganisationen räknas som Carneteg-import';
    end if;
    -- Carneteg, men inte i appens urval.
    insert into board_projects (name, thesis, status, slug) values ('Självtest 330 urval', 'Prov för ett repo utanför urvalet.', 'aktiv', 'sjalvtest-urval-330')
      returning id into q;
    insert into zeus_projekt_import (project_id, repo, las_forst, bkb_kategorier, mandat_text, motivering)
    values (q, 'Carneteg/Sjalvtest-Urval-330', array['README.md'], array['publicering'], 'Självtest 330: mandat.', 'Självtest 330: motivering.');
    insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, sjalv, importerad, repo_id, repo_sha)
    values (q, 'sjalvtest-urval-330', 'Carneteg/Sjalvtest-Urval-330', '', 'klar', false, true, '330', repeat('a', 40));
    if msg is null and (zeus_projekt_kallrepo(q) is not null or zeus_projekt_kallrepo_import(q) is not null) then
      msg := 'ett Carneteg-repo utanför appens urval läses';
    elsif msg is null and not zeus_projekt_import_repo_giltigt('Carneteg/Sjalvtest-Urval-330') then
      msg := 'fixturen utanför urvalet är inte ett giltigt importrepo (provet prövar då fel sak)';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'annan organisation och repo utanför appens urval nekas, fast importen är verifierad';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 5. Källorna och rättigheterna: 330:s tre funktioner och hjälparen, driftens ägare och ACL, 327:s källkontroll godtar
  --    läget och stoppar fortfarande en annan kallrepo, inga API-rättigheter på hjälparen eller självtestet.
  msg := case
    when md5(pg_get_functiondef('zeus_projekt_kallrepo(uuid)'::regprocedure)) <> '43d873ed4eebb1575adfe22750d59f5e'
      then 'zeus_projekt_kallrepo är inte 330:s'
    when md5(pg_get_functiondef('zeus_repo_for_uppdrag(uuid,uuid)'::regprocedure)) <> '26309613d0c481e51d7a7f8338578b1e'
      then 'zeus_repo_for_uppdrag är inte 330:s'
    when md5(pg_get_functiondef('zeus_projekt_kallrepo_import(uuid)'::regprocedure)) <> '4cf0cb78348da74a7a1e476a5ed81cd3'
      then 'zeus_projekt_kallrepo_import är inte 330:s'
    when md5(pg_get_functiondef('zeus_byggplan_kalla_327(jsonb)'::regprocedure)) <> '5fd4c8e9997537df45d8f2e9fa06b3f5'
      then 'zeus_byggplan_kalla_327 är inte 330:s'
    when (select coalesce(p.proacl::text, '') from pg_proc p where p.oid = 'zeus_projekt_kallrepo(uuid)'::regprocedure) <> '{postgres=X/postgres}'
      or (select coalesce(p.proacl::text, '') from pg_proc p where p.oid = 'zeus_repo_for_uppdrag(uuid,uuid)'::regprocedure)
         <> '{postgres=X/postgres,service_role=X/postgres}'
      then 'kallrepo eller zeus_repo_for_uppdrag har fått andra rättigheter'
    when zeus_byggplan_kalla_327() is not null then '327:s källkontroll underkänner 330: ' || zeus_byggplan_kalla_327()
    when coalesce(zeus_byggplan_kalla_327('{"kall_md5": "00000000000000000000000000000000"}'), '') not like 'okänd källa för zeus_projekt_kallrepo%'
      then '327:s källkontroll godtar en annan kallrepo'
    when zeus_byggplan_kalla_327('{"kall_md5": "f0fd69b549dac2f285f6e280f7dd8215"}') is not null
      then '327:s källkontroll underkänner 250:s kallrepo'
    when exists (select 1 from unnest(array['zeus_projekt_kallrepo_import(uuid)', 'zeus_selftest_kallrepo_import_330()',
                                            'zeus_projekt_kallrepo(uuid)']) x(n),
                        unnest(array['anon', 'authenticated', 'service_role']) r(n)
                  where has_function_privilege(r.n, x.n, 'execute'))
      then 'en API-roll kan anropa hjälparen, kallrepo eller självtestet'
    when exists (select 1 from unnest(array['anon', 'authenticated']) r(n)
                  where has_function_privilege(r.n, 'zeus_repo_for_uppdrag(uuid,uuid)', 'execute'))
      then 'anon eller authenticated kan anropa zeus_repo_for_uppdrag'
    else null end;
  test := 'källorna är 330:s med driftens ägare och ACL; 327:s källkontroll godtar 250 och 330 men ingen annan; inga API-rättigheter';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
end $$;
revoke all on function zeus_selftest_kallrepo_import_330() from public, anon, authenticated, service_role;

-- ================================================================ 7. efterkontroll
do $efter330$
begin
  if md5(pg_get_functiondef('zeus_projekt_kallrepo(uuid)'::regprocedure)) <> '43d873ed4eebb1575adfe22750d59f5e'
     or md5(pg_get_functiondef('zeus_repo_for_uppdrag(uuid,uuid)'::regprocedure)) <> '26309613d0c481e51d7a7f8338578b1e'
     or md5(pg_get_functiondef('zeus_projekt_kallrepo_import(uuid)'::regprocedure)) <> '4cf0cb78348da74a7a1e476a5ed81cd3'
     or md5(pg_get_functiondef('zeus_byggplan_kalla_327(jsonb)'::regprocedure)) <> '5fd4c8e9997537df45d8f2e9fa06b3f5' then
    raise exception 'zeus_spärr: 330: efter bytet är källorna inte 330:s';
  end if;
  if zeus_byggplan_kalla_327() is not null then
    raise exception 'zeus_spärr: 330: 327:s källkontroll underkänner läget: %', zeus_byggplan_kalla_327();
  end if;
  if (select coalesce(p.proacl::text, '') from pg_proc p where p.oid = 'zeus_projekt_kallrepo(uuid)'::regprocedure) <> '{postgres=X/postgres}'
     or (select coalesce(p.proacl::text, '') from pg_proc p where p.oid = 'zeus_repo_for_uppdrag(uuid,uuid)'::regprocedure)
        <> '{postgres=X/postgres,service_role=X/postgres}'
     or (select coalesce(p.proacl::text, '') from pg_proc p where p.oid = 'zeus_projekt_kallrepo_import(uuid)'::regprocedure) <> '{postgres=X/postgres}'
     or (select coalesce(p.proacl::text, '') from pg_proc p where p.oid = 'zeus_selftest_kallrepo_import_330()'::regprocedure) <> '{postgres=X/postgres}' then
    raise exception 'zeus_spärr: 330: oväntade rättigheter efter bytet';
  end if;
end $efter330$;
