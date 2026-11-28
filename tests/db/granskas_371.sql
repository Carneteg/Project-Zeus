-- Kastbart beteendeprov med driftlik baslinje och aktiva produktionstriggers.
begin;
do $$
declare
  project uuid;
  target uuid;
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
  if (select count(*) from zeus_arende where order_id = target and kalla='granskas_timeout' and ansvarig='codex') <> 1 then
    raise exception '371: tekniskt ärende hos Codex saknas';
  end if;
  if zeus_granskas_aterhamta_371() <> 0 then
    raise exception '371: andra svepet behandlade samma order igen';
  end if;
  raise notice '371: åldrad order stoppades med ett ärende';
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
