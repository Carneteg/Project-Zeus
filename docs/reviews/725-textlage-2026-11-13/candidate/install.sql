-- UNNUMBERED REVIEW CANDIDATE. Not authorized for production.
do $$ begin if exists(select 1 from pg_proc where oid='public.zeus_felko_atgard(uuid,text)'::regprocedure and md5(prosrc) not in ('feb0e20cc204e73c77f65d8a4ccb753c','3851e8b6954c40389c9079779a58c824')) then raise exception '725: felko source changed; stop'; end if; end $$;
create or replace function zeus_felko_atgard(p_task_id uuid, p_atgard text)
returns text language plpgsql security definer set search_path = public as $$
declare v_task agent_tasks; v_hinder text;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren hanterar felkön';
  end if;
  if p_atgard not in ('kor_igen', 'avfarda') then
    raise exception 'zeus_spärr: okänd åtgärd %', p_atgard;
  end if;
  -- Lock and validate before recording the retry epoch. The pending trigger
  -- must see it; otherwise the previous attempt-0 receipt blocks selection.
  select * into v_task from agent_tasks
   where id=p_task_id and i_felko and status='failed' for update;
  if not found then raise exception 'zeus_spärr: uppdraget ligger inte i felkön'; end if;
  insert into agent_events (task_id,event_type,data)
  values (p_task_id,'felko_'||p_atgard,jsonb_build_object('aktor',zeus_owner_actor()));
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
  -- A queued retry is not a started run. Record the actual global gate or
  -- an explicit unknown selection outcome when this task got no request.
  if p_atgard='kor_igen' and v_task.goal like '[TEXTLÄGE]%'
     and exists(select 1 from zeus_workspaces w where w.id=v_task.workspace_id and w.slug='zeus')
     and not exists(select 1 from zeus_moln_korningar k
       where k.task_id=p_task_id and k.begard_at>=now() and k.status in ('begard','startad')) then
    v_hinder:=zeus_moln_hinder();
    insert into agent_events(task_id,event_type,data)
    values(p_task_id,'moln_begaran_nekad',jsonb_build_object(
      'orsak',coalesce(v_hinder,'uppdrag_ej_valt'),'via','felko_kor_igen'));
  end if;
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
 where k.klar_at is not null
union all
-- Fixed labels only: no goals, arbitrary payloads, exception text or secrets.
select e.created_at,'zeus',null::uuid,'molnkorning',
       case e.event_type when 'moln_begard' then 'Molnkörning begärd'
         when 'moln_begaran_fel' then 'Molnbegäran kunde inte skapas'
         else 'Uppdraget är köat – ingen molnkörning begärd' end,
       case e.event_type when 'moln_begard' then 'Begärd, ännu inte bevisat startad'
         when 'moln_begaran_fel' then 'Startförsöket misslyckades; uppdraget ligger kvar i kön'
         else case e.data->>'orsak'
           when 'molnet_av' then 'Molnet är avstängt'
           when 'vaxeln_av' then 'Växeln är avstängd'
           when 'nodstopp' then 'Nödstoppet är på'
           when 'korning_pagar' then 'En annan molnkörning är begärd eller startad'
           when 'starter_uteblir' then 'Flera molnstarter har uteblivit'
           when 'molnexekveraren_avstangd' then 'Molnexekveraren är avstängd'
           when 'annan_exekverare_pa' then 'En annan exekverare är påslagen'
           when 'manadstak' then 'Molnets månadstak hindrar start'
           else 'Uppdraget valdes inte; en egen molnkörning är ännu inte bekräftad' end end,
       null::numeric,'molnet',md5('molnbegaran725:'||e.id::text)::uuid
  from agent_events e
 where e.task_id is not null and e.event_type in ('moln_begard','moln_begaran_nekad','moln_begaran_fel');
