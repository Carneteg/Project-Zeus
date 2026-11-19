\set ON_ERROR_STOP on
-- Run in a disposable database with migrations 330, 333 and 332 installed.
begin;
select set_config('zeus.moln_dispatch_av', '1', true);
select set_config('zeus.forstaelse_fn', '1', true);
do $fixture$
declare p uuid; t uuid; i int;
begin
  insert into board_projects (name, thesis, status, slug)
  values ('Mingle prov 338', 'Import utan Proceed', 'aktiv', 'mingle-prov-338')
  returning id into p;
  insert into zeus_projekt_forstaelse (project_id, kalla)
  values (p, 'migration');
  insert into zeus_projekt_import (project_id, repo, las_forst, bkb_kategorier, mandat_text, motivering)
  values (p, 'Carneteg/Mingle', array['README.md'], array['publicering'], 'Självtest 338: mandat för import.', 'Självtest 338: motivering till import.');
  insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, sjalv, importerad, repo_id, repo_sha)
  values (p, 'mingle', 'Carneteg/Mingle', '', 'klar', false, true, '338', repeat('a',40));

  for i in 1..12 loop
    insert into agent_tasks (goal, workspace_id) values ('Prov 338, tidigare avslutat uppdrag ' || i, (select id from zeus_workspaces where slug='zeus')) returning id into t;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    perform zeus_utfall_registrera('prov338:' || t, t, 'uppdrag', 'lyckad');
    perform set_config('request.jwt.claims', '', true);
  end loop;

  if zeus_projekt_baslinje_godkand(p) then raise exception '338: importfixturen har redan Proceed'; end if;
  if (select count(*) from zeus_selftest_kallrepo_import_330() where ok is false) <> 1
     or (select count(*) from zeus_selftest_l_stadning_333() where ok is false) <> 1
     or (select count(*) from zeus_selftest_utfall() where ok is false) <> 1 then
    raise exception '338: fixturen reproducerar inte alla tre röda test';
  end if;
end $fixture$;

\ir ../../supabase/migrations/338_nattprov_fixturer.sql

select * from zeus_selftest_kallrepo_import_330() where not ok;
select * from zeus_selftest_l_stadning_333() where not ok;
select * from zeus_selftest_utfall() where not ok;
do $checks$
begin
  if (select count(*) filter (where ok) from zeus_selftest_kallrepo_import_330()) <> 5
     or (select count(*) filter (where ok) from zeus_selftest_l_stadning_333()) <> 9
     or (select count(*) filter (where ok) from zeus_selftest_utfall()) <> 4 then
    raise exception '338: ett nattprov är fortfarande rött med driftlik fixtur';
  end if;
  if exists (select 1 from board_projects where slug='mingle-prov-338' and zeus_projekt_baslinje_godkand(id)) then
    raise exception '338: importprovet lämnade efter sig ett Proceed';
  end if;
end $checks$;

-- Missing statistics must fail even when both compared fields would have been NULL.
do $missing_statistics$
declare svar text;
begin
  foreach svar in array array['select null::jsonb', 'select ''{}''::jsonb'] loop
    begin
      execute format(
        'create or replace function public.zeus_larande_statistik(p_dagar int default 30)
         returns jsonb language sql stable security definer set search_path=public as %L',
        svar
      );
      if not exists (select 1 from zeus_selftest_utfall() where test like 'statistik:%' and ok is false) then
        raise exception '338: utfallsprovet godtog saknad statistik';
      end if;
      raise exception using errcode='Z0338', message='återställ statistikfunktionen';
    exception when sqlstate 'Z0338' then null;
    end;
  end loop;
end $missing_statistics$;

\ir ../../supabase/rollback/338_nattprov_fixturer.sql

do $rollback_check$
begin
  if (select count(*) from zeus_selftest_kallrepo_import_330() where ok is false) <> 1
     or (select count(*) from zeus_selftest_l_stadning_333() where ok is false) <> 1
     or (select count(*) from zeus_selftest_utfall() where ok is false) <> 1 then
    raise exception '338: återställningen gav inte tillbaka föregående testbeteende';
  end if;
end $rollback_check$;
rollback;
