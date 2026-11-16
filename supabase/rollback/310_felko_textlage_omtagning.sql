-- Rollback 310: återställ känd föreversion, behåll händelsehistorik.

do $$ begin if to_regprocedure('public.zeus_selftest_felko_omtagning_725()') is not null and (select md5(prosrc) from pg_proc where oid=to_regprocedure('public.zeus_selftest_felko_omtagning_725()')) is distinct from '2b0a961ebfe0a72b1a45d208b4173113' then raise exception '725: selftest source changed; stop'; end if; end $$;
do $$ begin if exists(select 1 from pg_proc where oid='public.zeus_felko_atgard(uuid,text)'::regprocedure and md5(prosrc) not in ('feb0e20cc204e73c77f65d8a4ccb753c','3e5610b61293f69d1a9fd0f9c49f97f8')) then raise exception '725: felko source changed; stop'; end if; end $$;

do $$ begin
 if md5(pg_get_viewdef('public.zeus_handelselogg'::regclass,true)) not in
   ('b3ac8e2f22ea313b98b40c355aba8e23','9ffabac011c1e9fb64886116f6f062e7') then
  raise exception '725: event view source changed; stop';
 end if;
end $$;

do $index310$ begin
 if to_regclass('public.agent_events_moln_begaran_310') is not null and
  (md5(pg_get_indexdef(to_regclass('public.agent_events_moln_begaran_310'))) is distinct from
    '45575c983e2a49eeacd1bb2d4d9bb0fc' or not coalesce((select indisvalid from pg_index where indexrelid=to_regclass('public.agent_events_moln_begaran_310')),false)) then
  raise exception '310: unknown or invalid request-event index; stop';
 end if;
end $index310$;
create or replace function zeus_felko_atgard(p_task_id uuid, p_atgard text)
returns text language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren hanterar felkön';
  end if;
  if p_atgard not in ('kor_igen', 'avfarda') then
    raise exception 'zeus_spärr: okänd åtgärd %', p_atgard;
  end if;
  perform set_config('zeus.uppdrag_fn', '1', true);
  if p_atgard = 'kor_igen' then
    update agent_tasks
       set status = 'pending', i_felko = false, forsok = 0, nasta_forsok_at = null,
           claimed_by = null, claimed_at = null, started_at = null, completed_at = null,
           tidigare_kostnad_sek = coalesce(cost_sek, 0),
           tidigare_tokens_in = coalesce(tokens_in, 0),
           tidigare_tokens_out = coalesce(tokens_out, 0),
           felko_orsak = felko_orsak || ' Körs igen av ägaren.'
     where id = p_task_id and i_felko and status = 'failed';
  else
    update agent_tasks
       set status = 'cancelled', i_felko = false,
           felko_orsak = felko_orsak || ' Avfärdad av ägaren.'
     where id = p_task_id and i_felko and status = 'failed';
  end if;
  if not found then
    raise exception 'zeus_spärr: uppdraget ligger inte i felkön';
  end if;
  perform set_config('zeus.uppdrag_fn', '', true);
  insert into agent_events (task_id, event_type, data)
  values (p_task_id, 'felko_' || p_atgard, jsonb_build_object('aktor', zeus_owner_actor()));
  return p_atgard;
end $$;

create or replace view zeus_handelselogg with (security_invoker = true) as
select a.besvarad_at as tid, case when a.project_id is null then 'zeus' else 'projekt' end as niva,
       a.project_id, 'beslut'::text as typ, a.rubrik, 'Svar: ' || a.status || coalesce(' · ' || a.kommentar, '') as detalj,
       a.kostnad_sek, 'agaren'::text as aktor, a.id as kalla_id
  from zeus_agarbeslut a where a.besvarad_at is not null
union all
select a.verkstalld_at, case when a.project_id is null then 'zeus' else 'projekt' end, a.project_id,
       'verkstallt', a.rubrik, a.status || coalesce(' · ' || a.resultat, ''), null::numeric, a.fragat_av, a.id
  from zeus_agarbeslut a where a.verkstalld_at is not null
union all
select l.created_at, 'zeus', null::uuid, 'installning', l.tabell || ' ' || (l.nyckel #>> '{}'),
       l.handling || coalesce(' · ' || array_to_string(l.andrade_falt, ', '), ''), null::numeric,
       l.aktor, l.id
  from zeus_installning_logg l
union all
select r.answered_at, case when r.project_id is null then 'zeus' else 'projekt' end, r.project_id,
       'styrelse', r.title, r.status || coalesce(' · ' || r.answer, ''), r.value_sek, 'agaren', r.id
  from board_requests r where r.answered_at is not null
union all
select g.beslutad_at, 'zeus', null::uuid, 'budget', 'Mer pengar för ' || to_char(g.manad, 'YYYY-MM'),
       g.status || coalesce(' · ' || g.kommentar, ''), g.beviljat_sek, 'agaren', g.id
  from zeus_budgetbegaran g where g.beslutad_at is not null
union all
select e.besvarad_at, 'zeus', null::uuid, 'eskalering', 'Eskalering: ' || e.kod,
       coalesce(e.svar, '') || coalesce(' · ' || e.kommentar, ''), null::numeric, 'agaren', e.id
  from zeus_eskaleringar e where e.besvarad_at is not null
union all
select o.uppdaterad_at, 'projekt', o.project_id, 'byggorder', 'Del ' || o.del_nr || ': ' || o.titel,
       o.status || coalesce(' · ' || left(o.utfall, 300), ''), o.kostnad_sek, 'zeus', o.id
  from zeus_byggorder o where o.status in ('godkand', 'underkand', 'stoppad')
union all
select k.klar_at, case when coalesce(o.project_id, t.board_project_id) is null then 'zeus' else 'projekt' end,
       coalesce(o.project_id, t.board_project_id), 'molnkorning',
       'Molnkörning ' || coalesce(k.github_run_id::text, k.id::text),
       k.status || coalesce(' · ' || k.orsak, ''), k.kostnad_sek, 'molnet', k.id
  from zeus_moln_korningar k
  left join zeus_byggorder o on o.id = k.byggorder_id
  left join agent_tasks t on t.id = k.task_id
 where k.klar_at is not null;

drop function if exists zeus_selftest_felko_omtagning_725();

drop index if exists public.agent_events_moln_begaran_310;
