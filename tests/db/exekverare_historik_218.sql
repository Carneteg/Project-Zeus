-- 218 (Codex R6): självtestet måste fungera mot verklig historik och med en pågående molnkörning, och får inte
-- ändra riktiga dygnsrader. Körs av tests/db/selftest.sh; allt rullas tillbaka.
\set ON_ERROR_STOP on
begin;
do $$
declare
  v_idag date := (now() at time zone 'Europe/Stockholm')::date;
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  t uuid; fore text; efter text; fel text;
begin
  perform set_config('request.jwt.claims', '', true);
  -- Realistisk historik: cron har stängt i går, i förrgår och för 30 dygn sedan.
  perform set_config('zeus.exekverare_fn', '1', true);
  insert into zeus_exekverare_dygnslogg (dag, lage, orsak, underlag) values
    (v_idag - 1, 'arbetade', null, '{"korningar": 3}'),
    (v_idag - 2, 'fel', '1 timmar utan svep', '{"svep_saknade_timmar": 1}'),
    (v_idag - 30, 'vilande', null, '{}');
  perform set_config('zeus.exekverare_fn', '', true);
  select string_agg(dag || ':' || lage || ':' || coalesce(orsak, '') || ':' || underlag::text, '|' order by dag)
    into fore from zeus_exekverare_dygnslogg;

  select string_agg(test || ' – ' || detalj, '; ') into fel from zeus_selftest_exekverare_218() where ok is not true;
  if fel is not null then raise exception '218 historik: självtestet föll med historik: %', fel; end if;

  -- En pågående molnkörning.
  perform set_config('zeus.moln_bygge_uppdrag', '1', true);
  insert into agent_tasks (goal, workspace_id) values ('historik-218', ws) returning id into t;
  perform set_config('zeus.moln_korning_fn', '1', true);
  insert into zeus_moln_korningar (task_id, forsok) values (t, 0);
  perform set_config('zeus.moln_korning_fn', '', true);
  select string_agg(test || ' – ' || detalj, '; ') into fel from zeus_selftest_exekverare_218() where ok is not true;
  if fel is not null then raise exception '218 historik: självtestet föll med en pågående körning: %', fel; end if;

  select string_agg(dag || ':' || lage || ':' || coalesce(orsak, '') || ':' || underlag::text, '|' order by dag)
    into efter from zeus_exekverare_dygnslogg;
  if fore is distinct from efter then raise exception '218 historik: självtestet ändrade riktiga dygnsrader'; end if;
end $$;
rollback;
\echo 'exekverare_historik_218: historik och pågående körning ok, dygnsraderna oförändrade'
