-- Change reviewed in fixtures only. Do not copy to supabase/migrations without assignment.
do $pant_kallvakt$
declare f record; v oid;
begin
  for f in select * from (values
    ('public.zeus_byggplan_planera()', '53b6561d56b6155df1ec24c6b43f94dd'),
    ('public.zeus_riktning_korrigera(uuid,text)', '5852e2e962ec595bbaa9f5d78572e21b'),
    ('public.zeus_moln_nasta_uppdrag()', 'e2251191099824b5b29a9c24d2099b70'),
    ('public.zeus_plan_omforsok_356(uuid)', 'aa78a356371fe2c50a39de2ef61488de')
  ) q(sig, sums) loop
    v := to_regprocedure(f.sig);
    if v is null or md5(pg_get_functiondef(v)) is distinct from f.sums then
      raise exception 'Zeus riktning omtag: källversionen för % har ändrats, omgranska före drift', f.sig;
    end if;
  end loop;
end $pant_kallvakt$;
-- Isolated selector, not a deployment migration. No grant and no queue mutation.
create or replace function public.zeus_riktning_kvot_kandidat(p_project uuid)
returns uuid language sql stable set search_path to public, pg_temp as $$
 select t.id
 from board_projects p
 join zeus_projektmandat m on m.project_id=p.id
 cross join lateral (select zeus_plan_omforsok_356(p.id) v) s
 join agent_tasks t on t.id::text=s.v->>'senaste_task'
 join zeus_workspaces w on w.id=t.workspace_id and w.slug='zeus'
 join lateral (
   select ov.* from zeus_overstyrningar ov
   where ov.project_id=p.id and ov.kontroll='riktning'
   order by ov.skapad_at desc,ov.id desc limit 1
 ) o on o.till->>'uppdrag'=t.id::text and o.ersatt_av is null and o.kalla='byggplan'
 join zeus_byggplaner b on b.project_id=p.id and b.status='godkand' and b.id::text=o.fran->>'plan_id'
 where p.id=p_project and p.status='aktiv' and p.phase not in ('Pausat','Avvecklat')
   and not zeus_projekt_pausar(p.id)
   and coalesce((zeus_installning('bygge.planera_auto') #>> '{}')::boolean,false)
   and not coalesce((zeus_installning('nodstopp') #>> '{}')::boolean,true)
   and m.budget_bygge_sek>0 and zeus_byggplan_kvar(p.id)>=greatest(t.budget_sek,5)
   and t.budget_sek>0
   and zeus_projekt_atagande_400(p.id)+t.budget_sek<=zeus_projekt_budget_400(p.id)
   and t.goal like '[TEXTLÄGE] [BYGGPLAN ' || p.id || ']%'
   and t.status='failed' and t.i_felko is true and t.felko_at is not null
   and s.v->>'stopp'='kvot' and s.v->'tillats'='true'::jsonb
   and (nullif(s.v->>'reserv','') is not null or (s.v->>'nasta_provning')::timestamptz<=now())
   and zeus_startklar_332(p.id)
   and not exists(select 1 from zeus_byggplaner f where f.project_id=p.id and f.status='forslag')
   and not exists(select 1 from agent_tasks a where a.goal like '[TEXTLÄGE] [BYGGPLAN ' || p.id || ']%'
       and a.status in ('pending','claimed','running','waiting_approval'))
   and not exists(select 1 from agent_events e where e.task_id=t.id and e.event_type='riktning_kvot_omtag'
       and e.data->'felko_at'=to_jsonb(t.felko_at))
   and (select count(*) from agent_events e where e.event_type='riktning_kvot_omtag'
       and e.data->>'project_id'=p.id::text and e.created_at>now()-interval '24 hours')
       < least(coalesce((s.v->>'max')::int,0),2)
   and exists(select 1 from agent_events e where e.task_id=t.id and e.event_type='byggplan_planering'
       and e.data->>'via'='riktning' and e.data->>'project_id'=p.id::text and e.data->>'overstyrning'=o.id::text)
 limit 1
$$;
revoke all on function public.zeus_riktning_kvot_kandidat(uuid) from public, anon, authenticated, service_role;

-- Candidate only; migration numbering/reservation and exact-head review remain.
-- Must not acquire the global budget lock here. The ordinary dispatcher can
-- fall through to a build and takes its build-order lock before budget.
create or replace function public.zeus_riktning_kvot_kopa()
returns uuid language plpgsql set search_path to public, pg_temp as $$
declare
  p_id uuid;
  t_id uuid;
  t agent_tasks;
begin
  if zeus_moln_hinder() is not null then return null; end if;
  -- Same ordering as the ordinary dispatcher; do not wait behind other work.
  if not pg_try_advisory_xact_lock(hashtext('zeus_moln_begar')) then return null; end if;
  select p.id, k.t_id into p_id,t_id
    from board_projects p
    cross join lateral (select zeus_riktning_kvot_kandidat(p.id) t_id) k
    where p.status='aktiv' and k.t_id is not null
    order by p.created_at,p.id limit 1
    for no key update of p skip locked;
  if t_id is null then return null; end if;
  select * into t from agent_tasks where id=t_id for update skip locked;
  if not found or zeus_riktning_kvot_kandidat(p_id) is distinct from t.id then return null; end if;

  -- Use the ordinary retry epoch before moving to pending (725). No
  -- artificial worker acknowledgement, raising budgets or change of goal.
  insert into agent_events(task_id,event_type,data,created_at)
  values(t.id,'felko_kor_igen',jsonb_build_object('aktor','zeus','via','riktning_kvot_omtag','project_id',p_id),
         now()-interval '1 microsecond');
  insert into agent_events(task_id,event_type,data)
  values(t.id,'riktning_kvot_omtag',jsonb_build_object('project_id',p_id,'felko_at',t.felko_at));
  perform set_config('zeus.uppdrag_fn','1',true);
  update agent_tasks set status='pending', i_felko=false, forsok=0, nasta_forsok_at=null,
    claimed_by=null, claimed_at=null, started_at=null, completed_at=null,
    tidigare_kostnad_sek=coalesce(cost_sek,0), tidigare_tokens_in=coalesce(tokens_in,0),
    tidigare_tokens_out=coalesce(tokens_out,0)
    where id=t.id and status='failed' and i_felko and felko_at=t.felko_at;
  if not found then
    raise exception 'Zeus omtag: felköposten ändrades före återkö';
  end if;
  perform set_config('zeus.uppdrag_fn','',true);
  return t.id;
end
$$;
revoke all on function public.zeus_riktning_kvot_kopa() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.zeus_byggplan_planera()
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_projekt uuid;
  v_id uuid;
  r record;
begin
  if not coalesce((zeus_installning('bygge.planera_auto') #>> '{}')::boolean, false)
     or coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return null;
  end if;
  -- 356: aldrig tystnad. Ett projekt vars senaste planförslag nekades och som inte kan pröva igen får ett ärende, och
  -- ärendet stängs när planeringen fungerar igen.
  begin
    update zeus_arende a
       set status = 'lost', stangd_at = now(), uppdaterad_at = now(),
           utfall = 'Planeringen fungerar igen: projektet har ett planförslag eller en godkänd plan (356).'
     where a.kalla = 'byggplan_omforsok' and a.signatur = 'byggplan356:' || a.project_id and a.status in ('oppen', 'pagar')
       and not coalesce((zeus_plan_omforsok_356(a.project_id) ->> 'nekad')::boolean, false)
       and (exists (select 1 from zeus_byggplaner b where b.project_id = a.project_id and b.status in ('forslag', 'godkand'))
            or exists (select 1 from agent_tasks t join agent_events e on e.task_id = t.id and e.event_type = 'byggplan_foreslagen'
                        where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || a.project_id || ']%' and e.created_at >= a.skapad_at));
    for r in
      select p.id from board_projects p
       where p.status = 'aktiv'
         and exists (select 1 from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || p.id || ']%')
         and not exists (select 1 from zeus_arende a where a.kalla = 'byggplan_omforsok' and a.signatur = 'byggplan356:' || p.id
                           and (a.status in ('oppen', 'pagar')
                                or (select t.id::text from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || p.id || ']%'
                                     order by t.created_at desc, t.id desc limit 1) in (a.task_id::text, a.underlag ->> 'senaste_task')))
         and coalesce(zeus_nasta_plan_hinder(p.id), '') like '%(356, ärende hos claude)'
       order by p.created_at
       limit 20
    loop
      perform zeus_plan_arende_356(r.id, zeus_plan_omforsok_356(r.id), null);
    end loop;
    perform zeus_plan_arenden_409();  -- 409: ett tekniskt stopp ligger hos zeus
  exception when others then
    perform zeus_plan_fel_356(null, 'planera', sqlstate, sqlerrm);
  end;
  -- Avgränsat omtag av exakt den redan beställda ägarriktningen, inte en ny plan.
  begin
    v_id := zeus_riktning_kvot_kopa();
    if v_id is not null then return v_id; end if;
  exception when others then
    perform zeus_plan_fel_356(null, 'riktning_kvot_omtag', sqlstate, sqlerrm);
  end;
  select p.id into v_projekt
    from board_projects p join zeus_projektmandat m on m.project_id = p.id
   where p.status = 'aktiv' and m.budget_bygge_sek > 0
     -- 400: ett nytt projekt utan förståelserad, byggplan och projektbygge väntar på att baslinjen beställs.
     and not (p.created_at > now() - interval '1 hour'
              and not exists (select 1 from zeus_projekt_forstaelse f where f.project_id = p.id)
              and not exists (select 1 from zeus_byggplaner b0 where b0.project_id = p.id)
              and not exists (select 1 from zeus_projektbyggen pb where pb.project_id = p.id))
     and zeus_byggplan_kvar(p.id) >= 5
     and not exists (select 1 from zeus_byggplaner b where b.project_id = p.id and b.status in ('forslag', 'godkand'))
     and not exists (select 1 from agent_tasks t
                      where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || p.id || ']%'
                        and (t.status in ('pending', 'claimed', 'running', 'waiting_approval')
                             or (t.created_at > now() - interval '24 hours' and not zeus_plan_formatfel_356(t.id))))  -- 356
     -- 230: också projekt vars senaste plan är klar, med spärren mot loopar (zeus_nasta_plan_hinder)
     and zeus_nasta_plan_hinder(p.id) is null
   order by p.created_at
   limit 1;
  if v_projekt is null then
    return null;
  end if;
  -- 230: samma väg som stoppvakten; uppdraget och händelsen läggs av zeus_nasta_plan_lagg.
  v_id := zeus_nasta_plan_lagg(v_projekt, 'planera');
  return v_id;
end $function$
;

CREATE OR REPLACE FUNCTION public.zeus_riktning_korrigera(p_projekt uuid, p_instruktion text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_instr text;
  pl zeus_byggplaner;
  v_prefix text := '[TEXTLÄGE] [BYGGPLAN ' || p_projekt || '] ';
  v_mal text;
  v_task uuid;
  v_id bigint;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren korrigerar ett projekts riktning';
  end if;
  v_instr := zeus_overstyrning_orsak(p_instruktion);
  -- Serialize the direction check and insert with the automatic retry.
  -- The automatic route uses SKIP LOCKED, so it never waits on this project
  -- while holding the ordinary dispatcher lock.
  perform 1 from board_projects where id = p_projekt for no key update;
  if not exists (select 1 from board_projects p join zeus_projektmandat m on m.project_id = p.id
                  where p.id = p_projekt and p.status = 'aktiv' and m.budget_bygge_sek > 0) then
    raise exception 'zeus_spärr: projektet är inte aktivt eller saknar byggbudget';
  end if;
  if exists (select 1 from agent_tasks t where t.goal like v_prefix || '%'
               and t.status in ('pending', 'claimed', 'running', 'waiting_approval')) then
    raise exception 'zeus_spärr: ett planeringsuppdrag för projektet pågår redan; svara på dess förslag först';
  end if;
  select * into pl from zeus_byggplaner where project_id = p_projekt and status = 'godkand';
  v_mal := zeus_byggplan_planeringsmal(p_projekt);
  if v_mal is null or left(v_mal, length(v_prefix)) <> v_prefix then
    raise exception 'zeus_spärr: planeringsuppdraget kunde inte skrivas';
  end if;
  v_mal := v_prefix || 'ÄGARENS RIKTNING (gäller före allt annat nedan): ' || v_instr
           || E'\nFöreslå en ny version av byggplanen som följer riktningen. Inget byggs på den förrän ägaren har sagt ja.'
           || E'\n\n' || substr(v_mal, length(v_prefix) + 1);
  insert into agent_tasks (goal, workspace_id)
  values (v_mal, (select id from zeus_workspaces where slug = 'zeus'))
  returning id into v_task;
  v_id := zeus_overstyrning_logga(p_projekt, 'riktning', 'byggplan', pl.id::text, null,
    case when pl.id is null then jsonb_build_object('plan', null)
         else jsonb_build_object('plan_id', pl.id, 'version', pl.version, 'delar', jsonb_array_length(pl.delar),
                                 'total_sek', pl.total_sek) end,
    jsonb_build_object('instruktion', v_instr, 'uppdrag', v_task),
    v_instr,
    jsonb_build_object('status', 'planering_lagd', 'uppdrag', v_task,
                       'nasta_steg', 'Zeus föreslår en ny planversion; den gäller först efter ägarens ja.'));
  insert into agent_events (task_id, event_type, data)
  values (v_task, 'byggplan_planering', jsonb_build_object('project_id', p_projekt, 'via', 'riktning', 'overstyrning', v_id));
  return jsonb_build_object('overstyrning_id', v_id, 'project_id', p_projekt, 'uppdrag', v_task,
                            'galler_nu', pl.id, 'status', 'planering_lagd');
end $function$
;
