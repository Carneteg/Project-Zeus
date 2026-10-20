-- 143: owner additions after project start (#120).
-- New append-only records, task requirement snapshots and reviewed gate extensions.
-- No existing rows, budgets, mandates, flags, credentials or schedules are changed on installation.
create table zeus_projekt_tillagg (
 id uuid primary key, project_id uuid not null references board_projects(id),
 forvantad_version int not null check(forvantad_version >= 0),
 version int not null check(version >= 1),
 text text not null check(length(text) between 10 and 1000 and text=btrim(text)),
 karta_task uuid references agent_tasks(id), tidigare_url text,
 created_at timestamptz not null default now()
);
create index zeus_projekt_tillagg_projekt on zeus_projekt_tillagg(project_id, created_at desc);
create table zeus_projekt_kravbindning (
 task_id uuid primary key references agent_tasks(id),
 project_id uuid not null references board_projects(id),
 version int not null check(version >= 0),
 created_at timestamptz not null default now()
);
create or replace function zeus_projekt_tillagg_guard()
returns trigger language plpgsql set search_path=public as $$
begin
 if tg_op <> 'INSERT' or coalesce(current_setting('zeus.tillagg_fn',true),'') <> '1' then
  raise exception 'zeus_spärr: tillägg och kravbindning är beständiga och skrivs bara av databasens funktioner';
 end if;
 return new;
end $$;
create trigger zeus_projekt_tillagg_guard before insert or update or delete on zeus_projekt_tillagg for each row execute function zeus_projekt_tillagg_guard();
create trigger zeus_projekt_tillagg_trunc before truncate on zeus_projekt_tillagg for each statement execute function zeus_projekt_tillagg_guard();
create trigger zeus_projekt_kravbindning_guard before insert or update or delete on zeus_projekt_kravbindning for each row execute function zeus_projekt_tillagg_guard();
create trigger zeus_projekt_kravbindning_trunc before truncate on zeus_projekt_kravbindning for each statement execute function zeus_projekt_tillagg_guard();
alter table zeus_projekt_tillagg enable row level security;
alter table zeus_projekt_kravbindning enable row level security;
create policy zeus_projekt_tillagg_agare on zeus_projekt_tillagg for select to authenticated using(public.is_admin());
create policy zeus_projekt_kravbindning_agare on zeus_projekt_kravbindning for select to authenticated using(public.is_admin());
revoke all on zeus_projekt_tillagg, zeus_projekt_kravbindning from public,anon,authenticated,service_role;
grant select on zeus_projekt_tillagg, zeus_projekt_kravbindning to authenticated;

create or replace function zeus_projekt_tillagg_aktuellt(p_task uuid)
returns boolean language sql stable security definer set search_path=public as $$
 select case when t.projekt_id is null or t.projekt_typ <> 'bygg'
    or not exists(select 1 from zeus_projekt_tillagg a where a.project_id=t.projekt_id)
  then true else exists(select 1 from zeus_projekt_kravbindning k
   where k.task_id=t.id and k.project_id=t.projekt_id and k.version=
    coalesce((select max(p.version) from zeus_projekt_produktkrav p where p.project_id=t.projekt_id),0)) end
 from agent_tasks t where t.id=p_task
$$;

create or replace function zeus_projekt_krav_bind()
returns trigger language plpgsql security definer set search_path=public as $$
declare v_flag text := coalesce(current_setting('zeus.tillagg_fn',true),'');
begin
 if new.projekt_id is not null and new.projekt_typ='bygg' and new.status in ('claimed','running') then
  perform set_config('zeus.tillagg_fn','1',true);
  insert into zeus_projekt_kravbindning(task_id,project_id,version)
   values(new.id,new.projekt_id,coalesce((select max(version) from zeus_projekt_produktkrav where project_id=new.projekt_id),0))
   on conflict(task_id) do nothing;
  perform set_config('zeus.tillagg_fn',v_flag,true);
 end if;
 return new;
end $$;
create trigger zeus_projekt_krav_bind after insert or update of status on agent_tasks for each row execute function zeus_projekt_krav_bind();

create or replace function zeus_projekt_krav_slut_guard()
returns trigger language plpgsql security definer set search_path=public as $$
begin
 if new.projekt_id is not null and new.projekt_typ='bygg' and new.status='completed'
    and old.status is distinct from new.status then
  -- Serialize a terminal acknowledgement with a simultaneous addition.
  perform 1 from board_projects where id=new.projekt_id for update;
  if zeus_projekt_tillagg_aktuellt(new.id) is not true then
   raise exception 'zeus_spärr: projektets kravversion har ändrats; nytt bygge krävs';
  end if;
 end if;
 return new;
end $$;
create trigger zeus_projekt_krav_slut_guard before update of status on agent_tasks for each row execute function zeus_projekt_krav_slut_guard();

create or replace function zeus_projekt_lagg_till(p_projekt uuid,p_request uuid,p_version int,p_text text)
returns jsonb language plpgsql security definer set search_path=public as $$
declare a zeus_projekt_tillagg; k zeus_projekt_produktkrav; s text; v_text text:=btrim(p_text);
 v_version int; r jsonb; v_task uuid; v_karta uuid; v_url text; v_andrad boolean:=false;
 v_flag text:=coalesce(current_setting('zeus.tillagg_fn',true),'');
begin
 if not public.is_admin() then raise exception 'zeus_spärr: bara ägaren lägger till i projekt'; end if;
 if p_projekt is null or p_request is null or p_version is null or p_version<0
    or v_text is null or length(v_text) not between 10 and 1000 then
  raise exception 'zeus_spärr: ange projekt, request-id, kravversion och 10–1000 tecken';
 end if;
 select status into s from board_projects where id=p_projekt for update;
 if not found or s='dödad' or not exists(select 1 from zeus_projektmandat where project_id=p_projekt) then
  raise exception 'zeus_spärr: projektet saknas, är avslutat eller saknar mandat';
 end if;
 -- Replay is checked before current version: an acknowledged request remains retryable.
 select * into a from zeus_projekt_tillagg where id=p_request;
 if found then
  if a.project_id<>p_projekt or a.text<>v_text or a.forvantad_version<>p_version then
   raise exception 'zeus_spärr: request-id används redan för ett annat tillägg';
  end if;
  return jsonb_build_object('request_id',a.id,'project_id',a.project_id,'version',a.version,'ny',false,'status','sparat');
 end if;
 select * into k from zeus_projekt_produktkrav where project_id=p_projekt order by version desc limit 1;
 v_version:=coalesce(k.version,0);
 if v_version<>p_version then raise exception 'zeus_spärr: kraven har ändrats; läs senaste versionen och skicka igen'; end if;
 perform set_config('zeus.tillagg_fn','1',true);
 -- Existing in-flight tasks retain the version from before the addition.
 insert into zeus_projekt_kravbindning(task_id,project_id,version)
  select id,projekt_id,v_version from agent_tasks
   where projekt_id=p_projekt and projekt_typ='bygg' and status in ('claimed','running')
  on conflict(task_id) do nothing;
 if not exists(select 1 from jsonb_array_elements_text(coalesce(k.bestallda,'[]')) e where lower(e)=lower(v_text)) then
  r:=zeus_projekt_satt_produktkrav(p_projekt,coalesce(k.bestallda,'[]')||jsonb_build_array(v_text),
    coalesce(k.acceptans,'[]'),coalesce(k.forslag,'[]'),'agaren');
  v_version:=(r->>'version')::int;
  v_andrad:=true;
  -- Reopen development, preserving the prior usable delivery and its receipt.
  select url into v_url from zeus_projektbyggen where project_id=p_projekt;
  perform set_config('zeus.projekt_fn','1',true);
  update zeus_projektbyggen set status='vantar' where project_id=p_projekt and status='klar';
  perform set_config('zeus.projekt_fn','',true);
  if s='aktiv' then
   -- A not-yet-started plan reads the latest requirements. The single executor
   -- runs one queued follow-up after an in-flight plan, even if that plan fails.
   select id into v_karta from agent_tasks where source='systemkarta'
    and goal like '%[SYSTEMKARTA] '||p_projekt||'%' and status='pending' order by created_at desc limit 1;
   if v_karta is null then
    perform set_config('zeus.systemkarta_fn','1',true);
    insert into agent_tasks(goal,workspace_id,source)
     values('[TEXTLÄGE] [SYSTEMKARTA] '||p_projekt||' Ägaren har lagt till produktkrav. Jämför senaste projekt_lage/systemkarta_underlag med det som är byggt. Uppdatera systemkartan med berörda komponenter, beroenden och synliga hinder. Uppskattad insats är inte faktisk kostnad. Inga köp eller nya mandat.',
      (select id from zeus_workspaces where slug='zeus'),'systemkarta') returning id into v_karta;
    perform set_config('zeus.systemkarta_fn','',true);
   end if;
  end if;
 end if;
 insert into zeus_projekt_tillagg(id,project_id,forvantad_version,version,text,karta_task,tidigare_url)
  values(p_request,p_projekt,p_version,v_version,v_text,v_karta,v_url);
 perform set_config('zeus.tillagg_fn',v_flag,true);
 -- Existing queue, quotas, reservations, mandates and kill switches stay authoritative.
 if s='aktiv' and v_andrad then v_task:=zeus_projekt_uppdrag(p_projekt,'bygg'); end if;
 insert into agent_events(event_type,data) values('projekt_tillagg_sparat',
  jsonb_build_object('project_id',p_projekt,'request_id',p_request,'version',v_version,'karta_task',v_karta,'bygg_task',v_task));
 return jsonb_build_object('request_id',p_request,'project_id',p_projekt,'version',v_version,'ny',v_andrad,
   'status',case when v_task is null then 'vantar' else 'koat' end);
end $$;
revoke all on function zeus_projekt_tillagg_guard() from public,anon,authenticated,service_role;
revoke all on function zeus_projekt_tillagg_aktuellt(uuid) from public,anon,authenticated,service_role;
revoke all on function zeus_projekt_krav_bind() from public,anon,authenticated,service_role;
revoke all on function zeus_projekt_krav_slut_guard() from public,anon,authenticated,service_role;
revoke all on function zeus_projekt_lagg_till(uuid,uuid,int,text) from public,anon,authenticated,service_role;
grant execute on function zeus_projekt_lagg_till(uuid,uuid,int,text) to authenticated;

create view zeus_projekt_tillagg_status with(security_invoker=true) as
select a.id,a.project_id,a.version,a.text,a.created_at,
 case when not exists(select 1 from zeus_projekt_produktkrav p,
       jsonb_array_elements_text(p.bestallda) e
       where p.project_id=a.project_id and p.version=(select max(v.version) from zeus_projekt_produktkrav v where v.project_id=a.project_id)
       and lower(btrim(e))=lower(a.text)) then 'ersatt'
  when exists(select 1 from zeus_projekt_kravbindning k join agent_tasks t on t.id=k.task_id
      join zeus_projekt_produktkrav p on p.project_id=k.project_id and p.version=k.version
      where k.project_id=a.project_id and k.version>=a.version and t.status='completed'
        and exists(select 1 from jsonb_array_elements_text(p.bestallda) e where lower(btrim(e))=lower(a.text))) then 'klar'
  when exists(select 1 from zeus_projekt_kravbindning k join agent_tasks t on t.id=k.task_id
      where k.project_id=a.project_id and k.version>=a.version and t.status in ('claimed','running')) then 'pagaende'
  else 'vantar' end as status
from zeus_projekt_tillagg a;
revoke all on zeus_projekt_tillagg_status from public,anon,authenticated,service_role;
grant select on zeus_projekt_tillagg_status to authenticated;

-- Minimal extensions to the existing final publication/completion gates.
create or replace function zeus_moln_bygge_hinder(p_task uuid, p_worker uuid, p_commit text)
returns text language plpgsql stable security definer set search_path = public as $$
declare
  t agent_tasks%rowtype;
  v_budget numeric;
  v_anvant numeric;
begin
  select * into t from agent_tasks where id = p_task;
  if not found or t.status <> 'running' then
    return 'uppdraget är inte längre igång (' || coalesce(t.status, 'saknas') || ')';
  end if;
  if zeus_projekt_tillagg_aktuellt(p_task) is not true then
    return 'projektets kravversion har ändrats; nytt bygge krävs';
  end if;
  if t.claimed_by is distinct from p_worker then
    return 'uppdraget har bytt exekverare';
  end if;
  if t.bygg_godkannande_id is null and t.projekt_id is null then
    return 'uppdraget är inget bygge';
  end if;
  if t.bygg_godkannande_id is not null
     and not exists (select 1 from zeus_bygggodkannanden where id = t.bygg_godkannande_id and status = 'giltig') then
    return 'bygggodkännandet är återkallat';
  end if;
  if t.projekt_id is not null then
    if not zeus_projekt_mandat_tillater(t.projekt_id, 'publicera') then
      return 'projektet saknar publicera i mandatet eller är inte aktivt';
    end if;
    -- 133: det oföränderliga mandatet plus ägarens senare godkända höjningar.
    if zeus_projekt_forbrukat(t.projekt_id) > zeus_projekt_bygg_budget(t.projekt_id) then
      return 'projektets byggbudget är förbrukad';
    end if;
  end if;
  v_budget := coalesce(t.budget_sek, (zeus_installning('uppdrag.standardbudget_sek') #>> '{}')::numeric, 0);
  select coalesce(sum(kostnad_sek), 0) into v_anvant from zeus_vaxel_log
   where task_id = p_task and status in ('reserverad', 'klar', 'fel');
  if v_anvant > v_budget then
    return 'uppdragets budget är förbrukad';
  end if;
  if coalesce((zeus_installning(case when t.projekt_id is not null then 'granskning.projekt' else 'granskning.bygge' end)
               #>> '{}')::boolean, true)
     and not exists (select 1 from zeus_granskningar g
                      where g.task_id = p_task and g.godkand and p_commit like g.commit_sha || '%') then
    return 'ingen godkänd granskning av just den här committen';
  end if;
  return null;
end $$;

create or replace function zeus_projekt_klar(p_task uuid, p_sammanfattning text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks := zeus_projekt_krav_uppdrag(p_task);
begin
  perform 1 from board_projects where id=t.projekt_id for update;
  if zeus_projekt_tillagg_aktuellt(p_task) is not true then
    raise exception 'zeus_spärr: projektets kravversion har ändrats; nytt bygge krävs';
  end if;
  if t.projekt_typ <> 'bygg' then
    raise exception 'zeus_spärr: bara ett bygguppdrag markerar bygget som klart';
  end if;
  if length(btrim(coalesce(p_sammanfattning, ''))) < 20 then
    raise exception 'zeus_spärr: beskriv vad som är byggt (minst 20 tecken)';
  end if;
  if (select senaste_commit from zeus_projektbyggen where project_id = t.projekt_id) is null then
    raise exception 'zeus_spärr: inget är pushat för projektet än';
  end if;
  perform set_config('zeus.projekt_fn', '1', true);
  update zeus_projektbyggen set status = 'klar', klar_at = now(), sammanfattning = left(btrim(p_sammanfattning), 2000)
   where project_id = t.projekt_id;
  perform set_config('zeus.projekt_fn', '', true);
  return jsonb_build_object('projekt_id', t.projekt_id, 'status', 'klar');
end $$;

create or replace function zeus_moln_preview_avsluta_uppdrag(p_preview uuid, p_status text, p_orsak text)
returns void language plpgsql security definer set search_path = public as $$
declare v zeus_moln_preview%rowtype;
begin
  select * into v from zeus_moln_preview where id = p_preview;
  if zeus_projekt_tillagg_aktuellt(v.task_id) is not true then
    update agent_tasks set status='failed',completed_at=now(),claimed_by=null,claimed_at=null,
      error='zeus_spärr: tidigare kravversion är ersatt; tillägget väntar på nästa bygge'
      where id=v.task_id and status='running' and claimed_by is null;
    insert into agent_events(task_id,event_type,data) values(v.task_id,'projekt_tillagg_tidigare_version',jsonb_build_object('preview',v.id));
    return;
  end if;
  if p_status = 'verifierad' then
    update agent_tasks set status = 'completed', completed_at = now(), claimed_by = null, claimed_at = null,
           result = left(coalesce(result || E'\n\n', '') || 'Molnbygge: preview verifierad (' || v.url || ').', 20000)
     where id = v.task_id and status = 'running' and claimed_by is null;
  elsif p_status = 'misslyckad' then
    update agent_tasks set status = 'failed', completed_at = now(), claimed_by = null, claimed_at = null,
           -- Previewn har redan haft sina egna återförsök. zeus_spärr gör att 042 inte startar ett
           -- nytt bygge automatiskt (zeus_tillfalligt_fel); uppdraget går till felkön och ägaren avgör.
           error = left('Molnbygget: previewn kunde inte verifieras (zeus_spärr: inget nytt bygge startas automatiskt). '
                        || coalesce(p_orsak, ''), 500)
     where id = v.task_id and status = 'running' and claimed_by is null;
  end if;
  insert into agent_events (task_id, event_type, data)
  values (v.task_id, 'moln_preview_' || p_status, jsonb_build_object('preview', v.id, 'url', v.url, 'forsok', v.forsok));
end $$;

create or replace function zeus_moln_preview_resultat(p_preview uuid, p_worker uuid, p_run_id bigint, p_ok boolean,
                                                      p_bevis jsonb default null, p_orsak text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v zeus_moln_preview%rowtype;
  l zeus_moln_bygglagen%rowtype;
  t agent_tasks%rowtype;
  fel text;
  ny_status text;
  ny_forsok int;
begin
  perform zeus_moln_bygge_exekverare(p_worker);
  if p_ok is null or (p_bevis is not null and octet_length(p_bevis::text) > 4000) or length(coalesce(p_orsak, '')) > 500 then
    raise exception 'zeus_spärr: ogiltigt utfall, bevis eller orsak';
  end if;
  select * into v from zeus_moln_preview where id = p_preview for update;
  if not found then
    raise exception 'zeus_spärr: previewn finns inte';
  end if;
  if v.status <> 'vantar' then
    if v.lease_worker = p_worker and v.lease_run_id = p_run_id and p_ok = (v.status in ('verifierad', 'avbruten'))
       and (not p_ok or v.bevis = p_bevis) then
      return jsonb_build_object('status', v.status, 'ny', false);
    end if;
    raise exception 'zeus_spärr: previewn är redan avslutad (%)', v.status;
  end if;
  if v.lease_worker is distinct from p_worker or v.lease_run_id is distinct from p_run_id
     or v.lease_until is null or v.lease_until <= now() then
    raise exception 'zeus_spärr: körningen har ingen giltig lease på previewn';
  end if;
  select * into l from zeus_moln_bygglagen where id = v.lage_id;
  select * into t from agent_tasks where id = v.task_id for update;
  if p_ok then
    if p_bevis is null or jsonb_typeof(p_bevis) <> 'object' then
      fel := 'beviset saknas';
    elsif p_bevis -> 'http_status' is distinct from '200'::jsonb then
      fel := 'previewn svarade inte 200';
    elsif p_bevis ->> 'commit' is distinct from l.commit_sha then
      fel := 'previewn visar en annan commit än bygget';
    elsif p_bevis ->> 'url' is distinct from v.url then
      fel := 'beviset gäller en annan adress';
    end if;
  else
    fel := coalesce(nullif(btrim(p_orsak), ''), 'försöket misslyckades utan orsak');
  end if;
  ny_forsok := v.forsok + 1;  -- det här rapporterade utfallet
  if fel is null then
    -- Completed bara för ett uppdrag som fortfarande väntar på previewn (running utan exekverare).
    ny_status := case when t.status = 'running' and t.claimed_by is null and zeus_projekt_tillagg_aktuellt(t.id) is true then 'verifierad' else 'avbruten' end;
  elsif ny_forsok >= v.max_forsok or v.utgar_at <= now() then
    ny_status := 'misslyckad';
  else
    ny_status := 'vantar';
  end if;
  perform set_config('zeus.moln_preview_fn', '1', true);
  update zeus_moln_preview
     set status = ny_status,
         forsok = ny_forsok,
         bevis = case when fel is null then p_bevis else bevis end,
         orsak = case when ny_status = 'avbruten'
                      then 'Uppdraget var ' || t.status || case when t.claimed_by is not null then ' hos en annan exekverare' else '' end
                           || ' när previewn verifierades.'
                      else left(fel, 500) end,
         klar_at = case when ny_status = 'vantar' then null else now() end,
         nasta_forsok_at = case when ny_status = 'vantar'
                                then now() + make_interval(mins => least(30, (2 ^ ny_forsok)::int)) else nasta_forsok_at end,
         lease_until = case when ny_status = 'vantar' then null else lease_until end
   where id = v.id;
  perform set_config('zeus.moln_preview_fn', '', true);
  if ny_status in ('verifierad', 'misslyckad', 'avbruten') then
    perform zeus_moln_preview_avsluta_uppdrag(v.id, ny_status, fel);
  else
    insert into agent_events (task_id, worker_id, event_type, data)
    values (v.task_id, p_worker, 'moln_preview_forsok', jsonb_build_object('preview', v.id, 'forsok', ny_forsok, 'orsak', left(fel, 300)));
  end if;
  return jsonb_build_object('status', ny_status, 'ny', true, 'orsak', fel);
end $$;
