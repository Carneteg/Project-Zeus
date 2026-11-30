-- Kastbart beteendeprov med driftlik baslinje och aktiva produktionstriggers.
begin;
do $$
declare
  project uuid;
  target uuid;
  tidigare_arende uuid;
  tidigare_fraga uuid;
  aterhamtade int;
begin
  select id into strict project from board_projects where name = 'Annat 367 bygger';
  perform set_config('zeus.modellbudget_prov', '1', true);
  perform set_config('zeus.moln_dispatch_av', '1', true);
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = 'granskas', uppdaterad_at = now() - interval '61 minutes'
    where project_id = project and status = 'planerad' returning id into strict target;
  perform set_config('zeus.byggorder_fn', '', true);
  if zeus_granskas_aterhamta_371() <> 1 then
    raise exception '371: återhämtningen behandlade inte ordern';
  end if;
  if not exists (select 1 from zeus_byggorder where id = target and status = 'stoppad') then
    raise exception '371: ordern stoppades inte';
  end if;
  if (select count(*) from zeus_arende where order_id = target and kalla='stoppad_del' and underlag ->> 'typ' = 'granskas_timeout' and ansvarig='codex') <> 1 then
    raise exception '371: tekniskt ärende hos Codex saknas';
  end if;
  if zeus_granskas_aterhamta_371() <> 0 then
    raise exception '371: andra svepet behandlade samma order igen';
  end if;
  update zeus_arende
     set ansvarig = 'claude', nasta_atgard = 'Utred det tidigare stoppet.',
         underlag = jsonb_build_object('typ', 'hinder')
   where order_id = target and kalla = 'stoppad_del' and status = 'oppen'
   returning id into strict tidigare_arende;
  tidigare_fraga := zeus_stopp_fraga_339(target, 'Fråga som blev kvar efter det tidigare stoppet.');
  if not exists (select 1 from zeus_agarbeslut where id = tidigare_fraga and status = 'vantar') then
    raise exception '371: fixturen saknar en väntande stoppfråga';
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = 'granskas', uppdaterad_at = now() - interval '61 minutes' where id = target;
  perform set_config('zeus.byggorder_fn', '', true);
  aterhamtade := zeus_granskas_aterhamta_371(target);
  if aterhamtade <> 1
     or not exists (select 1 from zeus_arende where id = tidigare_arende and status = 'oppen'
                      and ansvarig = 'codex' and nasta_atgard like 'Codex:%' and underlag ->> 'typ' = 'granskas_timeout')
     or not exists (select 1 from zeus_agarbeslut where id = tidigare_fraga and status = 'inaktuell') then
    raise exception '371: gammalt ärende eller väntande fråga hanterades inte vid nytt granskningshinder';
  end if;
  perform zeus_arende_uppdatera(id, 'lost', 'Prov 371.') from zeus_arende
    where order_id = target and kalla = 'stoppad_del' and underlag ->> 'typ' = 'granskas_timeout';
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = 'granskas', uppdaterad_at = now() - interval '61 minutes' where id = target;
  perform set_config('zeus.byggorder_fn', '', true);
  if zeus_granskas_aterhamta_371() <> 1 then
    raise exception '371: ny granskningsincident behandlades inte';
  end if;
  if (select count(*) from zeus_arende where order_id = target and kalla = 'stoppad_del' and underlag ->> 'typ' = 'granskas_timeout' and status = 'oppen') <> 1 then
    raise exception '371: ny granskningsincident saknar öppet ärende';
  end if;
  perform zeus_stopp_svep_339();
  perform zeus_stopp_svep_339();
  if (select count(*) from zeus_arende where order_id = target and status in ('oppen', 'pagar')) <> 1
     or exists (select 1 from zeus_agarbeslut b join zeus_byggorder o on o.id = target
                where b.bunt = zeus_stopp_bunt_339(o.plan_id, o.del_nr) and b.status = 'vantar')
     or exists (select 1 from zeus_byggorder o where o.foregaende = target)
     or exists (select 1 from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || project || ']%') then
    raise exception '371: efterföljande svep skapade ett extra ärende, en fråga eller ett byggförsök';
  end if;
  raise notice '371: en ny incident får ett öppet ärende och senare svep skapar inget dubblettarbete';
end $$;
rollback;

begin;
do $$
declare
  project uuid;
  target uuid;
  task uuid;
  recovered integer;
begin
  select id into strict project from board_projects where name = 'Annat 367 bygger';
  insert into agent_tasks (goal, workspace_id)
    select '[TEXTLÄGE] Prov 371', id from zeus_workspaces where slug = 'zeus'
    returning id into task;
  perform set_config('zeus.modellbudget_prov', '1', true);
  perform set_config('zeus.moln_dispatch_av', '1', true);
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = 'granskas', task_id = task, uppdaterad_at = now() - interval '61 minutes'
    where project_id = project and status = 'planerad' returning id into strict target;
  perform set_config('zeus.byggorder_fn', '', true);
  begin
    perform set_config('zeus.moln_korning_fn', '1', true);
    insert into zeus_moln_korningar (task_id, forsok, byggorder_id) values (task, 0, target);
    perform set_config('zeus.moln_korning_fn', '', true);
    if zeus_granskas_aterhamta_371() <> 0
       or not exists (select 1 from zeus_byggorder where id = target and status = 'granskas') then
      raise exception '371: aktiv molnkörning skyddades inte';
    end if;
    raise sqlstate 'P0371';
  exception when sqlstate 'P0371' then
    null;
  end;
  recovered := zeus_granskas_aterhamta_371();
  if recovered <> 1
     or not exists (select 1 from zeus_byggorder where id = target and status = 'planerad' and task_id = task) then
    raise exception '371: väntande uppdrag återställdes inte';
  end if;
  raise notice '371: aktiv körning skyddades; utan körning återställdes den väntande ordern';
end $$;
rollback;

-- Prov av stoppvaktens isolering. Den ersatta definitionen återställs av ROLLBACK.
begin;
create or replace function public.zeus_granskas_aterhamta_371(p_order uuid default null)
returns integer language plpgsql security definer set search_path = public as $$
begin
  raise exception 'Framkallat fel i 371';
end $$;
select zeus_stopp_svep_339();
do $$
begin
  if not exists (select 1 from agent_events e join board_projects p on p.id::text = e.data ->> 'project_id'
                 where p.name = 'Polymorphic 367' and e.event_type = 'stopp367_omplanering') then
    raise exception '371: fel i återhämtningen rullade tillbaka 367:s arbete';
  end if;
end $$;
rollback;
