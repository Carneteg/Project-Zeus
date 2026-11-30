-- Same entrypoint as pg_cron; all fixtures and newly written log rows roll back.
begin;

create function public.zeus_selftest_nightly_role_probe()
returns table(test text, ok boolean, detalj text)
language plpgsql security invoker set search_path=public as $$
begin
  set local role authenticated;
  reset role;
  return query select 'real role switch through nightly runner'::text, true, 'ok'::text;
end $$;
revoke all on function public.zeus_selftest_nightly_role_probe() from public, anon, authenticated, service_role;

-- A second eligible project makes a global dispatch count non-zero.
-- The budget assertion in the existing selftest must only judge its own project.
do $seed$
declare
  r jsonb; ide uuid; rad uuid; sha text; pid uuid;
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
begin
  perform set_config('request.jwt.claims', owner_claims, true);
  r := public.zeus_ide_skapa('Nightly separat dispatchprojekt', jsonb_build_object(
    'problem','Frisörer missar bokningar.','malgrupp','Svenska frisörer',
    'efterfragan',jsonb_build_array(jsonb_build_object('belagg','Frågor i forum','kalla','forum','url','https://example.com/nightly')),
    'konkurrenter','Andra verktyg','intaktsmodell','Engångsköp','kostnad','Låg','risker','Få köpare',
    'stoppvillkor','Ingen försäljning efter pilot'),null);
  ide := (r->>'ide_id')::uuid; rad := (r->>'rad_id')::uuid;
  perform set_config('request.jwt.claims','',true);
  update public.agent_tasks set status='completed',result='KÖR (hög): rimligt.' where rad_id=rad;
  select x.sha into sha from public.zeus_ide_bedomningar x where x.ide_id=ide order by x.version desc limit 1;
  perform set_config('request.jwt.claims',owner_claims,true);
  r := public.zeus_ide_godkann(ide,sha,60,0,0,array['publicera'],null,0);
  pid := (r->>'project_id')::uuid;
  perform set_config('request.jwt.claims','',true);
  perform public.zeus_testdata_delat_projekt_fixtur_374(pid);
  update public.agent_tasks set status='completed',created_at=now()-interval '2 days' where projekt_id=pid;
  if not found then
    raise exception 'Nightly dispatch fixture has no project tasks';
  end if;
end $seed$;

create temp table nightly_before as select jsonb_build_object(
  'projects',(select jsonb_agg(to_jsonb(t) order by t.id) from public.board_projects t),
  'tasks',(select jsonb_agg(to_jsonb(t) order by t.id) from public.agent_tasks t),
  'builds',(select jsonb_agg(to_jsonb(t) order by t.project_id) from public.zeus_projektbyggen t),
  'mandates',(select jsonb_agg(to_jsonb(t) order by t.project_id) from public.zeus_projektmandat t),
  'settings',(select jsonb_agg(to_jsonb(t) order by t.nyckel) from public.zeus_installningar t)
) snapshot;

create temp table nightly_results as select * from public.zeus_kor_sjalvtester_natt();
do $check$
declare after_state jsonb; bad text;
begin
  select string_agg(funktion || ' ' || ok || '/' || totalt, ', ') into bad
    from nightly_results where ok<>totalt or totalt<1;
  if bad is not null then raise exception 'Nightly integration failed: %',bad; end if;
  if not exists(select 1 from nightly_results where funktion='zeus_selftest_nightly_role_probe' and ok=1 and totalt=1) then
    raise exception 'Role probe was not run'; end if;
  if (select prosecdef from pg_proc where oid='public.zeus_kor_sjalvtester_natt()'::regprocedure) then
    raise exception 'Nightly runner must remain SECURITY INVOKER'; end if;
  if has_function_privilege('anon','public.zeus_kor_sjalvtester_natt()','execute')
     or has_function_privilege('authenticated','public.zeus_kor_sjalvtester_natt()','execute')
     or has_function_privilege('service_role','public.zeus_kor_sjalvtester_natt()','execute') then
    raise exception 'Nightly runner exposed to an application role'; end if;
  select jsonb_build_object(
    'projects',(select jsonb_agg(to_jsonb(t) order by t.id) from public.board_projects t),
    'tasks',(select jsonb_agg(to_jsonb(t) order by t.id) from public.agent_tasks t),
    'builds',(select jsonb_agg(to_jsonb(t) order by t.project_id) from public.zeus_projektbyggen t),
    'mandates',(select jsonb_agg(to_jsonb(t) order by t.project_id) from public.zeus_projektmandat t),
    'settings',(select jsonb_agg(to_jsonb(t) order by t.nyckel) from public.zeus_installningar t)
  ) into after_state;
  if after_state is distinct from (select snapshot from nightly_before) then
    raise exception 'Nightly selftests modified portfolio, tasks, builds, mandates or settings'; end if;
end $check$;
select count(*) as suites, sum(ok) as passed, sum(totalt) as total from nightly_results;
rollback;
