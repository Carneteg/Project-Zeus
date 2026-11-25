-- K2/K4: uttömd byggplansverifiering blir ett projektbundet tekniskt ärende.
-- 356 ansvarar separat för formatavslag från byggplansgrinden.
create or replace function public.zeus_byggplan_verifiering_arende_362()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $function$
declare
  t public.agent_tasks;
  projekt uuid;
  verifiering bigint;
begin
  -- Workerns slutkvitto kommer efter att den ägarbundna statusuppdateringen lyckats.
  select * into t from public.agent_tasks where id = new.task_id for no key update;
  if not found or t.status <> 'failed' or t.completed_at is null then
    return null;
  end if;
  projekt := substring(t.goal from '^\[TEXTLÄGE\] \[BYGGPLAN ([0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12})\]')::uuid;
  if projekt is null or not exists (select 1 from public.board_projects where id = projekt) then
    return null;
  end if;
  select e.id into verifiering
  from public.agent_events e
  where e.task_id = t.id and e.worker_id = new.worker_id
    and e.event_type = 'agent_verification_exhausted' and e.id < new.id
    and e.id > coalesce((
      select max(s.id) from public.agent_events s
      where s.task_id = t.id and s.event_type = 'task_started' and s.id < new.id
    ), 0)
    and (t.claimed_at is null or e.created_at >= t.claimed_at)
  order by e.created_at desc, e.id desc limit 1;
  if verifiering is null or exists (
    select 1 from public.zeus_arende a where a.kalla = 'byggplan_verifiering' and a.task_id = t.id
  ) then
    return null;
  end if;

  perform public.zeus_arende_oppna(jsonb_build_object(
    'klass', 'arbete', 'kalla', 'byggplan_verifiering',
    'signatur', 'byggplan_verifiering:' || t.id,
    'project_id', projekt, 'task_id', t.id, 'ansvarig', 'claude', 'migration', '362',
    'rubrik', 'Byggplanens verifiering tog slut',
    'beskrivning', 'Planeringsuppdraget avslutades utan verifierad plan. Sista utkastet finns i uppdraget och återkopplingen i verifieringshändelsen.',
    'nasta_atgard', 'Läs det sista verifieringsutfallet och ordna ett nytt planeringsförsök när orsaken är rättad.',
    'underlag', jsonb_build_object('verifieringshandelse', verifiering, 'slutkvitto', new.id)
  ));
  return null;
end $function$;

revoke all on function public.zeus_byggplan_verifiering_arende_362() from public, anon, authenticated, service_role;

drop trigger if exists zeus_byggplan_verifiering_arende_362 on public.agent_events;
create trigger zeus_byggplan_verifiering_arende_362
after insert on public.agent_events
for each row when (
  new.event_type = 'task_finished' and new.task_id is not null and new.worker_id is not null
  and new.data ->> 'status' = 'failed' and new.data ->> 'agent_status' = 'verification_failed'
)
execute function public.zeus_byggplan_verifiering_arende_362();
