-- 338: K0/K8. Rättar tre nattprov i #722. Kräver 333.
-- Enbart befintliga självtestfunktioner ändras. Testdata rullas tillbaka.

do $source338$
declare f record;
begin
  for f in select * from (values
    ('public.zeus_selftest_kallrepo_import_330()', '4cce79d0259bef11644e8bfa57d6dd17', '9f0277b2ee50ad471fd1b89ee20205e0', '{postgres=X/postgres}', false),
    ('public.zeus_selftest_l_stadning_333()', '2f4feb497fa8920f010f550108d3599f', '51eeb5cad1414bbb08321fa4fa904af5', '{postgres=X/postgres}', false),
    ('public.zeus_selftest_utfall()', '0dcb7b174ca27a097d4a09d0cff1ab36', 'ec0687190c95ffe85a5efea796e12534', '{postgres=X/postgres,service_role=X/postgres}', true)
  ) as v(signature, source_md5, target_md5, acl, definer)
  loop
    if not exists (
      select 1 from pg_proc
      where oid = to_regprocedure(f.signature)
        and md5(prosrc) in (f.source_md5, f.target_md5)
        and proacl::text = f.acl and prosecdef = f.definer
        and pg_get_userbyid(proowner) = 'postgres'
        and proconfig = array['search_path=public']
    ) then
      raise exception '338: okänd definition eller behörighet för %', f.signature;
    end if;
  end loop;
end $source338$;

CREATE OR REPLACE FUNCTION public.zeus_selftest_kallrepo_import_330()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  msg text;
  plan uuid;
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
      -- Provplanen börjar i det egna testprojektet och kopplas till importen för OMPLANERA.
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, motivering)
      select f, coalesce(max(version), 0) + 1, '[]', 1, repeat('a', 64), 'Självtest omplanering.'
        from zeus_byggplaner where project_id = q returning id into plan;
      update zeus_byggplaner set project_id = q where id = plan;
      if not found then raise exception 'fixturen: omplanens projekt kunde inte sättas'; end if;
      perform set_config('zeus.byggorder_fn', '', true);
      insert into agent_tasks (goal, workspace_id, status, claimed_by, claimed_at)
      values ('[TEXTLÄGE] [OMPLANERA ' || plan || '] Självtest 330 import.', v_ws, 'claimed', w, now()) returning id into t;
      if not found then raise exception 'fixturen: importens planeringsuppdrag nekades'; end if;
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
    when md5(pg_get_functiondef('zeus_byggplan_kalla_327(jsonb)'::regprocedure)) not in ('5fd4c8e9997537df45d8f2e9fa06b3f5', '1f23e78aa56b73a3451fa2b8bef48c35')  -- 333
      then 'zeus_byggplan_kalla_327 är inte 330:s eller 333:s'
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
end $function$;

CREATE OR REPLACE FUNCTION public.zeus_selftest_l_stadning_333()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  m text[] := array_fill(null::text, array[9]);
  rubriker text[] := array[
    'rad 7: 261 test 13 räknar nya frågor om riktiga projekt; bara frågor före provet och svepets baslinjehinder undantas',
    'rad 8: 253 test 1 slår upp BK-A på beslut_ref och giltighet och prövar mandatets form i kontrollen',
    'rad 9: styrkontraktets modellval är deterministiskt (order by provider, model före limit 1)',
    'rad 10: 326 del 4 kräver minst ett Fable-kort i projekt och lägger ett i provet när det saknas',
    'rad 11: modellval_uppgift ger rött när Claude- eller Kimi-raderna saknas (is distinct from och coalesce)',
    'rad 14: ägarfrågans namndel kortas till 180 tecken så att markeringen står kvar; 327:s källkontroll godtar 333',
    'rad 15: kolumnkommentaren för zeus_byggplaner.repo_orsak säger att null också är en plan utanför BYGGPLAN',
    'repot: CHECK godtar versaler, punkt och understreck i repodelen; zeus_repo_lasning_spara sparar ok och fel för ett importerat repo',
    'inga API-rättigheter på självtestet; 327:s och 330:s självtest godtar 333:s källor'];
  d text; n int; q uuid; f uuid; plan uuid; t uuid; t2 uuid; w uuid; r jsonb; v_ws uuid; i int;
begin
  -- 1-5, 7, 8: källtexten bär rättningen (ett beteendeprov skulle kräva en regression i produktionslogik; sviterna själva
  -- körs av nattpasset och av tests/db/l_stadning_333.sh).
  d := pg_get_functiondef('zeus_selftest_incidenter_261()'::regprocedure);
  n := (length(d) - length(replace(d, 'and not (id = any(v_fore325)) and not (coalesce(bunt, '''') like ''baslinjehinder270:%'' and coalesce(project_id = any(v_riktiga325), false)))', '')))
       / length('and not (id = any(v_fore325)) and not (coalesce(bunt, '''') like ''baslinjehinder270:%'' and coalesce(project_id = any(v_riktiga325), false)))');
  if n <> 13 or position('and not coalesce(project_id = any(v_riktiga325), false))' in d) > 0 then
    m[1] := 'räknarna i test 13 är inte 333:s (' || n || ' av 13)';
  end if;
  d := pg_get_functiondef('zeus_fore261_selftest_beslutsrouting_253()'::regprocedure);
  if position('where zeus_mandat_giltigt(bka.id, ''merge'', null)' in d) > 0
     or position('mandat := (select bka.id from zeus_mandat bka where bka.beslut_ref like ''docs/zeus/AUTONOMI.md BK-A%''' in d) = 0
     or position('and zeus_mandat_giltigt(id, ''merge'', null))  -- 333' in d) = 0 then
    m[2] := 'uppslaget av BK-A filtrerar fortfarande på formen, eller kontrollen prövar inte merge';
  end if;
  d := pg_get_functiondef('zeus_selftest_styrkontrakt()'::regprocedure);
  if position(E'order by p.provider, p.model  -- 333\n     limit 1' in d) = 0 then
    m[3] := 'modellvalet i provet med kontraktsbevis saknar order by';
  end if;
  d := pg_get_functiondef('zeus_selftest_fable_koda_stor_326()'::regprocedure);
  if position('ok := msg is null and coalesce(kort, 0) >= 1;' in d) = 0
     or position('insert into zeus_modellanslutningar (workspace_id, provider, model, access_path, klass, capability, status, reason)  -- 333' in d) = 0 then
    m[4] := 'del 4 kan bli grön utan ett Fable-kort';
  elsif (select string_agg(case when s.ok then '1' else '0' end, '' order by s.nr)
           from (select x.ok, row_number() over () nr from zeus_selftest_fable_koda_stor_326() x) s) <> '111111' then
    m[4] := '326:s självtest är inte grönt med 333';
  end if;
  d := pg_get_functiondef('zeus_selftest_modellval_uppgift()'::regprocedure);
  if position('is distinct from ''claude-opus-5-5,claude-sonnet-5-5'' then  -- 333' in d) = 0
     or position('elsif coalesce((select min(ordning) from zeus_routing where klass = ''koda-stor'' and model ilike ''%kimi%'')' in d) = 0 then
    m[5] := 'jämförelserna i test 1 blir fortfarande null när raderna saknas';
  end if;

  -- 6. Rad 14: rubriken (samma uttryck som ägarfrågan) och källkontrollen.
  d := pg_get_functiondef('zeus_byggplan_ur_uppdrag()'::regprocedure);
  if position('left(left(''Godkänn byggplanen för '' || v_namn || '' (version '' || (r ->> ''version'') || '')'', 180)' in d) = 0
     or position('repot lästes inte'' else' in d) = 0 then
    m[6] := 'ägarfrågans rubrik kortar inte namndelen';
  elsif right(left(left('Godkänn byggplanen för ' || repeat('n', 400) || ' (version 1)', 180) || ' – repot lästes inte', 200), 20)
        <> ' – repot lästes inte' then
    m[6] := 'markeringen kapas i rubriken';
  elsif zeus_byggplan_kalla_327() is not null then
    m[6] := '327:s källkontroll underkänner 333: ' || zeus_byggplan_kalla_327();
  elsif coalesce(zeus_byggplan_kalla_327('{"u_md5": "00000000000000000000000000000000"}'), '') not like 'okänd källa för zeus_byggplan_ur_uppdrag%' then
    m[6] := '327:s källkontroll godtar en okänd ägarfråga';
  end if;

  if col_description('zeus_byggplaner'::regclass, (select a.attnum from pg_attribute a where a.attrelid = 'zeus_byggplaner'::regclass
                                                     and a.attname = 'repo_orsak')) is distinct from
     '327: varför repot inte lästes i planeringsuppdraget (zeus_egen_cell, repo_saknas, repo_ej_klart, organisation_utesluten, '
     || 'repo_ogiltigt, repo_lasfel, repo_ej_last); null = repot lästes, eller planen kommer inte från BYGGPLAN. Sätts av databasen när planen tas emot.' then
    m[7] := 'kolumnkommentaren är inte 333:s';
  end if;

  -- 8. Repot: ett importerat och verifierat Carneteg/Mingle (330) läses av exekveraren; läsningen sparas både som ok och
  --     som fel. CHECK nekar fortfarande annat än ägare/repo.
  begin
    if (select pg_get_constraintdef(c.oid) from pg_constraint c where c.conrelid = 'zeus_repo_lasningar'::regclass
          and c.conname = 'zeus_repo_lasningar_repo_check')
       is distinct from 'CHECK ((repo ~ ''^[A-Za-z0-9][A-Za-z0-9-]{0,38}/[A-Za-z0-9][A-Za-z0-9._-]{0,99}$''::text))' then
      raise exception 'CHECK för repot är inte 333:s';
    end if;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('zeus.forstaelse_fn', '1', true);
    v_ws := (select id from zeus_workspaces where slug = 'zeus');
    update zeus_installningar set varde = '"zeus-projekt-prov333"' where nyckel = 'projekt.github_org';
    select imp.project_id into q from zeus_projekt_import imp where imp.repo = 'Carneteg/Mingle';
    if q is null then
      insert into board_projects (name, thesis, status, slug) values ('Självtest 333 import', 'Prov för ett importerat repo.', 'aktiv', 'sjalvtest-import-333')
        returning id into q;
      insert into zeus_projekt_import (project_id, repo, las_forst, bkb_kategorier, mandat_text, motivering)
      values (q, 'Carneteg/Mingle', array['README.md'], array['publicering'], 'Självtest 333: mandat.', 'Självtest 333: motivering.');
      insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, sjalv, importerad, repo_id, repo_sha)
      values (q, 'mingle', 'Carneteg/Mingle', '', 'klar', false, true, '333', repeat('a', 40));
    else
      update zeus_projekt_infra set status = 'klar', importerad = true, repo_id = coalesce(repo_id, '333'),
             repo_sha = coalesce(repo_sha, repeat('a', 40))
       where project_id = q;
    end if;
    -- Ett eget projekt bär den tillfälliga planfixturen.
    insert into board_projects (name, thesis, status, slug) values ('Självtest 333 eget', 'Prov för ett eget repo.', 'aktiv', 'sjalvtest-eget-333')
      returning id into f;
    insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, sjalv)
    values (f, 'sjalvtest-eget-333', 'zeus-projekt-prov333/sjalvtest-eget-333', '', 'klar', false);
    -- Provplanen börjar i det egna testprojektet och kopplas till importen för OMPLANERA.
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, motivering)
    select f, coalesce(max(version), 0) + 1, '[]', 1, repeat('a', 64), 'Självtest omplanering.'
      from zeus_byggplaner where project_id = q returning id into plan;
    update zeus_byggplaner set project_id = q where id = plan;
    if not found then raise exception 'fixturen: omplanens projekt kunde inte sättas'; end if;
    perform set_config('zeus.byggorder_fn', '', true);
    insert into agent_workers (name, enabled) values ('zeus-selftest-333', true) returning id into w;
    insert into agent_tasks (goal, workspace_id, status, claimed_by, claimed_at)
    values ('[TEXTLÄGE] [OMPLANERA ' || plan || '] Självtest 333 ok.', v_ws, 'claimed', w, now()) returning id into t;
    insert into agent_tasks (goal, workspace_id, status, claimed_by, claimed_at)
    values ('[TEXTLÄGE] [OMPLANERA ' || plan || '] Självtest 333 fel.', v_ws, 'claimed', w, now()) returning id into t2;
    if t is null or t2 is null then raise exception 'fixturen: importens planeringsuppdrag nekades'; end if;
    if zeus_repo_for_uppdrag(t, w) ->> 'repo' is distinct from 'Carneteg/Mingle' then
      raise exception 'fixturen: exekveraren får inte Carneteg/Mingle (%)', zeus_repo_for_uppdrag(t, w)::text;
    end if;
    r := zeus_repo_lasning_spara(t, w, jsonb_build_object('status', 'ok', 'repo', 'Carneteg/Mingle', 'sha', repeat('c', 40),
                                                            'gren', 'main', 'sokvagar', jsonb_build_array('README.md'),
                                                            'lasta', jsonb_build_array('README.md')));
    r := zeus_repo_lasning_spara(t2, w, jsonb_build_object('status', 'fel', 'repo', 'Carneteg/Mingle', 'felklass', 'ovrigt',
                                                             'orsak', 'Självtest 333: repot har bytts ut.'));
    if not exists (select 1 from zeus_repo_lasningar l where l.task_id = t and l.repo = 'Carneteg/Mingle' and l.status = 'ok'
                     and l.sha = repeat('c', 40) and l.lasta = array['README.md'])
       or not exists (select 1 from zeus_repo_lasningar l where l.task_id = t2 and l.repo = 'Carneteg/Mingle' and l.status = 'fel'
                        and l.felklass = 'ovrigt') then
      raise exception 'läsningarna sparades inte';
    end if;
    for d in select x from unnest(array['Carneteg/Ming le', 'Carneteg/../x', '-Carneteg/Mingle', 'Carneteg/Mingle/x', 'Carneteg/' || repeat('a', 101)]) x loop
      begin
        update zeus_repo_lasningar set repo = d where task_id = t2;
        m[8] := 'CHECK godtar ' || left(d, 40);
        exit;
      exception when check_violation then null;
      end;
    end loop;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then m[8] := 'avbröts: ' || sqlerrm; end if;
  end;
  perform set_config('zeus.forstaelse_fn', '', true);
  perform set_config('zeus.moln_dispatch_av', '', true);

  -- 9. Rättigheter och följdändringarna i 327:s och 330:s självtest.
  if exists (select 1 from unnest(array['anon', 'authenticated', 'service_role']) r(n)
              where has_function_privilege(r.n, 'zeus_selftest_l_stadning_333()', 'execute')) then
    m[9] := 'en API-roll kan anropa självtestet';
  elsif position('''ac7c51febdbd5e3c1392e09658250047'', ''e0840888adf1aa66a3ba70c1cbfde64f'')  -- 333' in pg_get_functiondef('zeus_selftest_byggplan_repo_327()'::regprocedure)) = 0
     or position('''5fd4c8e9997537df45d8f2e9fa06b3f5'', ''1f23e78aa56b73a3451fa2b8bef48c35'')  -- 333' in pg_get_functiondef('zeus_selftest_kallrepo_import_330()'::regprocedure)) = 0 then
    m[9] := '327:s eller 330:s självtest godtar inte 333:s källor';
  end if;

  perform set_config('request.jwt.claims', '', true);
  for i in 1..9 loop
    test := rubriker[i]; ok := m[i] is null; detalj := coalesce(m[i], 'ok');
    return next;
  end loop;
end $function$;

CREATE OR REPLACE FUNCTION public.zeus_selftest_utfall()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  msg text;
  svar jsonb;
  st jsonb;
  vantat jsonb;
  vantade_mandatfel bigint;
  tid uuid;
  r1 uuid;
  t2 uuid;
  i int;
begin
  -- 1. Idempotent per nyckel; roten och försöket följer rättningskedjan; orsaken maskeras.
  msg := null;
  begin
    tid := zeus_gr_test_bygge(20);
    perform set_config('request.jwt.claims', agent_claims, true);
    r1 := zeus_bygg_rattning(tid, 'Rätta tecknet.');
    svar := zeus_utfall_registrera('t:' || tid || ':leverans', tid, 'leverans', 'misslyckad', 'tester_roda',
                                   'Röda tester; nyckel sk-ant-api03-SYNTETISKT0123456789 och 19900101-1234');
    if not (svar ->> 'ny')::boolean
       or (zeus_utfall_registrera('t:' || tid || ':leverans', tid, 'leverans', 'misslyckad', 'tester_roda',
                                   'Röda tester; nyckel sk-ant-api03-SYNTETISKT0123456789 och 19900101-1234') ->> 'ny')::boolean then
      msg := 'samma nyckel registrerades två gånger';
    elsif (select count(*) from zeus_utfall where task_id = tid) <> 1 then
      msg := 'omstarten dubbelräknade';
    elsif (select orsak from zeus_utfall where task_id = tid) ~ '(SYNTETISKT|19900101)' then
      msg := 'orsaken maskerades inte: ' || (select orsak from zeus_utfall where task_id = tid);
    end if;
    if msg is null then
      svar := zeus_utfall_registrera('t:' || r1 || ':leverans', r1, 'leverans', 'lyckad', 'tester_roda');
      if (select (rot_task_id, forsok, kategori) from zeus_utfall where task_id = r1) is distinct from (tid, 2, null::text) then
        msg := 'rättningen fick fel rot, försök eller kategori';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'utfall: idempotent per nyckel, kedjans rot och försök, maskerad orsak';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Statistiken: förstaförsök, leverans efter rättning, blockerat räknas inte som fel.
  msg := null;
  begin
    tid := zeus_gr_test_bygge(20);
    perform set_config('request.jwt.claims', agent_claims, true);
    r1 := zeus_bygg_rattning(tid, 'Rätta.');
    perform zeus_utfall_registrera('s:' || tid, tid, 'leverans', 'misslyckad', 'granskning_underkand', 'Fel tecken');
    perform zeus_utfall_registrera('s:' || r1, r1, 'leverans', 'lyckad');
    t2 := zeus_gr_test_bygge(20);
    perform set_config('request.jwt.claims', agent_claims, true);
    perform zeus_utfall_registrera('s:' || t2, t2, 'uppdrag', 'blockerad', 'mandat', 'Godkännandet återkallat');
    perform set_config('request.jwt.claims', owner_claims, true);
    -- Den stabila statistikfunktionen och förväntningen läser samma SQL-snapshot.
    -- Workerdata som tillkommer samtidigt ingår därför i båda eller i ingen av dem.
    with underlag as (
      select * from zeus_utfall where created_at >= now() - interval '1 day'
    ), per_rot as (
      select rot_task_id,
             count(*) filter (where steg in ('leverans', 'efterkontroll') and utfall = 'lyckad') > 0 as levererad,
             count(*) filter (where steg in ('leverans', 'efterkontroll', 'uppdrag')
                               and utfall in ('lyckad', 'misslyckad')) > 0 as avslutad,
             count(*) filter (where utfall in ('blockerad', 'avbruten')) > 0 as stoppad,
             max(forsok) - 1 as rattningar
        from underlag group by rot_task_id
    )
    select zeus_larande_statistik(1),
           jsonb_build_object(
             'levererade', count(*) filter (where levererad),
             'avslutade', count(*) filter (where avslutad),
             'stoppade_blockerade_eller_avbrutna', count(*) filter (where stoppad and not levererad),
             'blockerade', (select count(*) from underlag where utfall = 'blockerad'),
             'rattningsrundor_snitt', round(avg(rattningar) filter (where avslutad), 2)
           ),
           (select count(*) from underlag where utfall = 'misslyckad' and kategori = 'mandat')
      into st, vantat, vantade_mandatfel
      from per_rot;

    if not coalesce(st @> vantat, false) or not (st ? 'osakerhet')
       or jsonb_typeof(st -> 'fel_per_kategori') is distinct from 'object'
       or (st ->> 'osakerhet' is not null) is distinct from ((vantat ->> 'avslutade')::int < 10)
       or coalesce((st -> 'fel_per_kategori' -> 'mandat' ->> 'antal')::bigint, 0) <> vantade_mandatfel
       or coalesce((st -> 'fel_per_kategori' -> 'granskning_underkand' ->> 'antal')::bigint, 0) < 1 then
      msg := 'statistiken blev ' || coalesce(st::text, 'null') || '; väntat ' || vantat::text;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'statistik: leverans efter rättning räknas, blockerat är inget fel, osäkerheten redovisas';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Spärrar: ingen ändrar, tar bort eller skriver direkt; anon läser inte statistiken.
  msg := null;
  begin
    tid := zeus_gr_test_bygge(20);
    perform set_config('request.jwt.claims', agent_claims, true);
    perform zeus_utfall_registrera('x:' || tid, tid, 'uppdrag', 'lyckad');
    for i in 1..4 loop
      exit when msg is not null;
      begin
        case i
          when 1 then update zeus_utfall set utfall = 'misslyckad' where task_id = tid;
          when 2 then delete from zeus_utfall where task_id = tid;
          when 3 then insert into zeus_utfall (nyckel, task_id, rot_task_id, forsok, steg, utfall)
                      values ('direkt-' || tid, tid, tid, 1, 'uppdrag', 'lyckad');
          when 4 then perform set_config('request.jwt.claims', owner_claims, true);
                      perform zeus_utfall_registrera('y:' || tid, tid, 'uppdrag', 'lyckad');
        end case;
        msg := 'fall ' || i || ' släpptes igenom';
      exception when others then if sqlerrm not like '%zeus_spärr%' then msg := 'fall ' || i || ': ' || sqlerrm; end if;
      end;
    end loop;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'spärrar: utfall ändras, tas bort eller skrivs aldrig utan exekverarens funktion';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'rättigheter: exekveraren registrerar, ägaren läser';
  ok := has_function_privilege('service_role', 'zeus_utfall_registrera(text,uuid,text,text,text,text,jsonb,text,text,int,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_utfall_registrera(text,uuid,text,text,text,text,jsonb,text,text,int,text)', 'execute')
    and not has_function_privilege('anon', 'zeus_larande_statistik(int)', 'execute')
    and not has_table_privilege('service_role', 'zeus_utfall', 'insert');
  detalj := case when ok then 'ok' else 'en rättighet saknas eller är öppen' end; return next;
end $function$;
