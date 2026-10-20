-- 136: Beständig deploymentpin. Bara nya objekt; ingen aktivering eller nyckel.
-- Målkonfiguration ägs av ägaren, aldrig av genererad kod. Snapshot per bygge.
-- Original-run/attempt skiljs från publicerarens aktuella workflow-run/attempt.
-- Det senare behövs för fencing även när två processer har samma worker-id.
create table zeus_moln_deployment_mal (
  scope_key text primary key,
  projekt_id uuid unique references board_projects(id),
  team_id text not null check (team_id ~ '^team_[A-Za-z0-9]+$'),
  project_id text not null check (project_id ~ '^prj_[A-Za-z0-9]+$'),
  repo_id text not null check (repo_id ~ '^[1-9][0-9]{0,19}$'),
  root_directory text check (root_directory is null or
    (length(root_directory) <= 240 and root_directory ~ '^[A-Za-z0-9_-]+(/[A-Za-z0-9_-]+)*$')),
  updated_at timestamptz not null default now(),
  check (scope_key = case when projekt_id is null then 'zeus' else projekt_id::text end)
);
create table zeus_moln_deployment_checkpoint (
  lage_id uuid primary key references zeus_moln_bygglagen(id),
  binding jsonb not null check (octet_length(binding::text) <= 4096),
  pin jsonb check (pin is null or octet_length(pin::text) <= 4096),
  fence bigint not null default 1 check (fence > 0),
  lease_worker uuid not null references agent_workers(id),
  owner_run_id bigint not null check (owner_run_id > 0),
  owner_attempt int not null check (owner_attempt between 1 and 100),
  lease_until timestamptz not null,
  created_at timestamptz not null default now()
);

create function zeus_moln_deployment_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' or coalesce(current_setting('zeus.deployment_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: deploymentdata skrivs bara av kontrollplanet';
  end if;
  if tg_table_name = 'zeus_moln_deployment_checkpoint' and tg_op = 'UPDATE' then
    if (new.lage_id, new.binding, new.created_at) is distinct from (old.lage_id, old.binding, old.created_at)
       or (old.pin is not null and new.pin is distinct from old.pin)
       or new.fence < old.fence
       or ((new.lease_worker, new.owner_run_id, new.owner_attempt) is distinct from
           (old.lease_worker, old.owner_run_id, old.owner_attempt) and new.fence <= old.fence) then
      raise exception 'zeus_spärr: bindning och sparad pin ändras aldrig; ny ägare kräver ny fence';
    end if;
  end if;
  return new;
end $$;
create trigger zeus_moln_deployment_mal_guard before insert or update or delete on zeus_moln_deployment_mal
  for each row execute function zeus_moln_deployment_guard();
create trigger zeus_moln_deployment_checkpoint_guard before insert or update or delete on zeus_moln_deployment_checkpoint
  for each row execute function zeus_moln_deployment_guard();

-- Ett granskat mål per projekt (null = Zeus självt). Ingen URL eller hemlighet.
create function zeus_moln_deployment_mal_satt(p_projekt uuid, p_team text, p_project text, p_repo text, p_root text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'zeus_spärr: bara ägaren anger deploymentmål'; end if;
  perform set_config('zeus.deployment_fn', '1', true);
  insert into zeus_moln_deployment_mal(scope_key, projekt_id, team_id, project_id, repo_id, root_directory)
  values (coalesce(p_projekt::text, 'zeus'), p_projekt, p_team, p_project, p_repo, p_root)
  on conflict(scope_key) do update set team_id = excluded.team_id, project_id = excluded.project_id,
    repo_id = excluded.repo_id, root_directory = excluded.root_directory, updated_at = now();
  insert into agent_events(event_type,data) values('moln_deployment_mal_satt',
    jsonb_build_object('projekt',p_projekt,'team_id',p_team,'project_id',p_project,'repo_id',p_repo,'root_directory',p_root));
  perform set_config('zeus.deployment_fn', '', true);
end $$;

-- Inre, låsande ägar-/identitetsprövning. Kallas endast från portarna nedan.
create function zeus_moln_deployment_bygge(p_bygge uuid, p_task uuid, p_worker uuid, p_run_id bigint, p_run_attempt int)
returns zeus_moln_bygglagen language plpgsql security definer set search_path = public as $$
declare l zeus_moln_bygglagen; t agent_tasks;
begin
  perform zeus_moln_bygge_exekverare(p_worker);
  select * into l from zeus_moln_bygglagen where id = p_bygge for update;
  if not found or l.task_id is distinct from p_task or l.github_run_id is distinct from p_run_id
     or l.github_run_attempt is distinct from p_run_attempt or l.steg <> 'publicerad'
     or l.publicerar_worker is distinct from p_worker then
    raise exception 'zeus_spärr: inget publicerat bygge för denna identitet och exekverare';
  end if;
  select * into t from agent_tasks where id = p_task for update;
  if t.status <> 'running' or (t.claimed_by is not null and t.claimed_by <> p_worker)
     or (t.projekt_id is null and t.bygg_godkannande_id is null)
     or (t.projekt_id is not null and not zeus_projekt_mandat_tillater(t.projekt_id, 'publicera'))
     or (t.bygg_godkannande_id is not null and not exists
         (select 1 from zeus_bygggodkannanden where id = t.bygg_godkannande_id and status = 'giltig')) then
    raise exception 'zeus_spärr: uppdragets ägare, status eller mandat tillåter inte återupptagning';
  end if;
  return l;
end $$;

-- Port read: tar/förnyar en 10-minuters lease. Ny körning väntar tills den gamla
-- löpt ut. Samma worker-id med annan workflowidentitet är en annan skrivägare.
create function zeus_moln_deployment_hamta(p_bygge uuid, p_task uuid, p_worker uuid,
  p_run_id bigint, p_run_attempt int, p_owner_run_id bigint, p_owner_attempt int)
returns jsonb language plpgsql security definer set search_path = public as $$
declare l zeus_moln_bygglagen; t agent_tasks; c zeus_moln_deployment_checkpoint;
  m zeus_moln_deployment_mal; bind jsonb; tr jsonb; ref text;
begin
  if coalesce(p_owner_run_id, 0) <= 0 or coalesce(p_owner_attempt, 0) not between 1 and 100 then
    raise exception 'zeus_spärr: ogiltig aktuell workflowidentitet';
  end if;
  l := zeus_moln_deployment_bygge(p_bygge,p_task,p_worker,p_run_id,p_run_attempt);
  select * into t from agent_tasks where id = p_task;
  ref := case when t.projekt_id is null then 'zeus/b-' || left(p_task::text,8)
              else 'zeus/p-' || (select slug from board_projects where id = t.projekt_id) end || '-' || p_run_id;
  if l.mal_ref is distinct from ref or l.kvitto is distinct from jsonb_build_object('commit',l.commit_sha,'ref',ref) then
    raise exception 'zeus_spärr: publiceringens kvitto eller mål stämmer inte';
  end if;
  select * into c from zeus_moln_deployment_checkpoint where lage_id = l.id for update;
  if not found then
    select * into m from zeus_moln_deployment_mal where scope_key = coalesce(t.projekt_id::text,'zeus') for share;
    if not found then raise exception 'zeus_spärr: granskat deploymentmål saknas'; end if;
    bind := jsonb_build_object('task_id',p_task,'commit',l.commit_sha,'ref',ref,
       'team_id',m.team_id,'project_id',m.project_id,'repo_id',m.repo_id,'root_directory',m.root_directory);
    perform set_config('zeus.deployment_fn','1',true);
    insert into zeus_moln_deployment_checkpoint(lage_id,binding,lease_worker,owner_run_id,owner_attempt,lease_until)
    values(l.id,bind,p_worker,p_owner_run_id,p_owner_attempt,clock_timestamp()+interval '10 minutes') returning * into c;
    perform set_config('zeus.deployment_fn','',true);
  else
    if (p_owner_run_id,p_owner_attempt) < (c.owner_run_id,c.owner_attempt) then
      raise exception 'zeus_spärr: en äldre workflowkörning får aldrig återta deploymentlåset';
    end if;
    if (c.lease_worker,c.owner_run_id,c.owner_attempt) is distinct from (p_worker,p_owner_run_id,p_owner_attempt)
       and c.lease_until > clock_timestamp() then
      raise exception 'zeus_vänta: en annan körning håller deploymentlåset' using errcode='55P03';
    end if;
    perform set_config('zeus.deployment_fn','1',true);
    update zeus_moln_deployment_checkpoint
      set fence = fence + case when lease_until <= clock_timestamp() or
               (lease_worker,owner_run_id,owner_attempt) is distinct from (p_worker,p_owner_run_id,p_owner_attempt) then 1 else 0 end,
          lease_worker=p_worker, owner_run_id=p_owner_run_id, owner_attempt=p_owner_attempt,
          lease_until=clock_timestamp()+interval '10 minutes'
      where lage_id=l.id returning * into c;
    perform set_config('zeus.deployment_fn','',true);
  end if;
  tr := jsonb_build_object('task_id',p_task,'run_id',p_run_id,'run_attempt',p_run_attempt,
     'commit_sha',l.commit_sha,'typ',case when t.projekt_id is null then 'zeus' else 'projekt' end);
  if t.projekt_id is not null then
    tr := tr || jsonb_build_object('projekt_slug',(select slug from board_projects where id=t.projekt_id));
  end if;
  return jsonb_build_object('identity',jsonb_build_object('build_id',l.id,'task_id',p_task,'run_id',p_run_id,'run_attempt',p_run_attempt),
    'fence',c.fence,'trusted',tr,'publication',jsonb_build_object('steg','publicerad','commit',l.commit_sha,'ref',ref),
    'binding',c.binding,'pin',c.pin);
end $$;

-- Port save: lås och CAS. En annan giltig pin vinner; ingen overwrite.
create function zeus_moln_deployment_spara(p_bygge uuid, p_task uuid, p_worker uuid,
  p_run_id bigint, p_run_attempt int, p_owner_run_id bigint, p_owner_attempt int, p_fence bigint, p_pin jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare l zeus_moln_bygglagen; c zeus_moln_deployment_checkpoint; host text; k text;
begin
  l := zeus_moln_deployment_bygge(p_bygge,p_task,p_worker,p_run_id,p_run_attempt);
  select * into c from zeus_moln_deployment_checkpoint where lage_id=l.id for update;
  if not found or c.fence is distinct from p_fence or c.lease_worker is distinct from p_worker
     or c.owner_run_id is distinct from p_owner_run_id or c.owner_attempt is distinct from p_owner_attempt
     or c.lease_until <= clock_timestamp() then
    raise exception 'zeus_spärr: skrivägaren har ingen giltig deploymentlease';
  end if;
  if p_pin is null or jsonb_typeof(p_pin) <> 'object' or octet_length(p_pin::text)>4096 then
    raise exception 'zeus_spärr: ogiltig deploymentpin';
  end if;
  if (select array_agg(key order by key) from jsonb_object_keys(p_pin) key) is distinct from
     array['allowed_hosts','commit','deployment_id','project_id','ref','task_id','team_id','url']::text[] then
    raise exception 'zeus_spärr: deploymentpin har okända eller saknade fält';
  end if;
  foreach k in array array['task_id','commit','ref','team_id','project_id'] loop
    if p_pin->k is distinct from c.binding->k then raise exception 'zeus_spärr: deploymentpin gäller ett annat mål'; end if;
  end loop;
  host := substring(p_pin->>'url' from '^https://([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.vercel\.app)$');
  if coalesce(p_pin->>'deployment_id','') !~ '^dpl_[A-Za-z0-9]+$'
     or host is null or p_pin->'allowed_hosts' is distinct from jsonb_build_array(host) then
    raise exception 'zeus_spärr: deploymentpin saknar kanonisk adress och deployment-id';
  end if;
  if c.pin is null then
    perform set_config('zeus.deployment_fn','1',true);
    update zeus_moln_deployment_checkpoint set pin=p_pin where lage_id=l.id and pin is null returning * into c;
    perform set_config('zeus.deployment_fn','',true);
  end if;
  return c.pin;
end $$;

-- Beständig återhämtningskö. Ingen claim eller sidoeffekt; read tar låset.
create function zeus_moln_deployment_aterhamta(p_worker uuid,p_antal int default 1)
returns jsonb language plpgsql security definer set search_path = public as $$
declare result jsonb;
begin
  perform zeus_moln_bygge_exekverare(p_worker);
  if coalesce(p_antal,0) not between 1 and 20 then raise exception 'zeus_spärr: ogiltig kögräns'; end if;
  select coalesce(jsonb_agg(v.identity),'[]'::jsonb) into result from (
    select jsonb_build_object('build_id',l.id,'task_id',l.task_id,'run_id',l.github_run_id,'run_attempt',l.github_run_attempt) identity
    from zeus_moln_bygglagen l join agent_tasks t on t.id=l.task_id
    left join zeus_moln_deployment_checkpoint c on c.lage_id=l.id
    where l.steg='publicerad' and l.publicerar_worker=p_worker and t.status='running'
      and (t.claimed_by is null or t.claimed_by=p_worker)
      and (c.lage_id is not null or exists(select 1 from zeus_moln_deployment_mal m
             where m.scope_key=coalesce(t.projekt_id::text,'zeus')))
      and (t.projekt_id is null or zeus_projekt_mandat_tillater(t.projekt_id,'publicera'))
      and (t.bygg_godkannande_id is null or exists(select 1 from zeus_bygggodkannanden g
             where g.id=t.bygg_godkannande_id and g.status='giltig'))
      and not exists(select 1 from zeus_moln_preview v where v.lage_id=l.id)
      and (c.lease_until is null or c.lease_until<=clock_timestamp())
    order by c.lease_until nulls first,l.skapad_at,l.id limit p_antal
  ) v;
  return result;
end $$;

alter table zeus_moln_deployment_mal enable row level security;
alter table zeus_moln_deployment_checkpoint enable row level security;
create policy zeus_moln_deployment_mal_agare on zeus_moln_deployment_mal for select to authenticated using(public.is_admin());
create policy zeus_moln_deployment_checkpoint_agare on zeus_moln_deployment_checkpoint for select to authenticated using(public.is_admin());
revoke all on zeus_moln_deployment_mal,zeus_moln_deployment_checkpoint from public,anon,authenticated,service_role;
grant select on zeus_moln_deployment_mal,zeus_moln_deployment_checkpoint to authenticated;
revoke all on function zeus_moln_deployment_guard() from public,anon,authenticated,service_role;
revoke all on function zeus_moln_deployment_bygge(uuid,uuid,uuid,bigint,int) from public,anon,authenticated,service_role;
revoke all on function zeus_moln_deployment_mal_satt(uuid,text,text,text,text) from public,anon,authenticated,service_role;
grant execute on function zeus_moln_deployment_mal_satt(uuid,text,text,text,text) to authenticated;
revoke all on function zeus_moln_deployment_hamta(uuid,uuid,uuid,bigint,int,bigint,int) from public,anon,authenticated,service_role;
revoke all on function zeus_moln_deployment_spara(uuid,uuid,uuid,bigint,int,bigint,int,bigint,jsonb) from public,anon,authenticated,service_role;
revoke all on function zeus_moln_deployment_aterhamta(uuid,int) from public,anon,authenticated,service_role;
grant execute on function zeus_moln_deployment_hamta(uuid,uuid,uuid,bigint,int,bigint,int),
  zeus_moln_deployment_spara(uuid,uuid,uuid,bigint,int,bigint,int,bigint,jsonb),zeus_moln_deployment_aterhamta(uuid,int) to service_role;

-- Självtest: verkliga 134-övergångar, allt testdata rullas tillbaka.
create function zeus_selftest_moln_deployment_checkpoint()
returns table(test text,ok boolean,detalj text) language plpgsql set search_path=public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  kort jsonb := jsonb_build_object('problem','Frisörer tappar bokningar.','malgrupp','Svenska frisörsalonger',
    'efterfragan',jsonb_build_array(jsonb_build_object('belagg','Frågor i forum','kalla','forum','url','https://example.com/a')),
    'konkurrenter','Två verktyg','intaktsmodell','Abonnemang','kostnad','Låg','risker','Få köpare','stoppvillkor','Ingen försäljning efter 300 kr');
  msgs text[] := array_fill(null::text,array[13]); names text[] := array[
    'rättigheter','saknat mål','rätt identitet och snapshot','CAS och vinnande pin','ny process med samma worker-id',
    'gammal fence nekas','återstart behåller pin','fryst konfiguration','fel byggidentitet',
    'manipulerad adress','återhämtningskö','annan ägare och avbrott','RLS och direktskrivning'];
  worker uuid; other_worker uuid; ide uuid; project uuid; task1 uuid; task2 uuid; build1 uuid; build2 uuid;
  ws uuid := (select id from zeus_workspaces where slug='zeus');
  reply jsonb; state1 jsonb; state2 jsonb; saved jsonb; pin1 jsonb; pin2 jsonb; test1 jsonb;
  sha text; ref1 text; ref2 text; k int; f text; c text := repeat('2',40);
begin
  foreach f in array array['zeus_moln_deployment_hamta(uuid,uuid,uuid,bigint,integer,bigint,integer)',
    'zeus_moln_deployment_spara(uuid,uuid,uuid,bigint,integer,bigint,integer,bigint,jsonb)',
    'zeus_moln_deployment_aterhamta(uuid,integer)'] loop
    if has_function_privilege('anon',f,'execute') or has_function_privilege('authenticated',f,'execute')
       or not has_function_privilege('service_role',f,'execute') then msgs[1]:='RPC-rättigheter fel'; end if;
  end loop;
  if has_function_privilege('service_role','zeus_moln_deployment_bygge(uuid,uuid,uuid,bigint,integer)','execute')
     or has_function_privilege('anon','zeus_moln_deployment_mal_satt(uuid,text,text,text,text)','execute')
     or has_function_privilege('service_role','zeus_moln_deployment_mal_satt(uuid,text,text,text,text)','execute')
     or has_table_privilege('service_role','zeus_moln_deployment_checkpoint','select')
     or has_table_privilege('service_role','zeus_moln_deployment_checkpoint','update') then msgs[1]:='inre väg öppen'; end if;
  begin
    perform set_config('request.jwt.claims','',true);
    update agent_workers set enabled=false where name not like 'selftest%';
    select id into worker from agent_workers where name='zeus-cloud';
    if worker is null then insert into agent_workers(name) values('zeus-cloud') returning id into worker; end if;
    update agent_workers set enabled=true where id=worker;
    insert into agent_workers(name) values('selftest-136-other') returning id into other_worker;
    perform set_config('request.jwt.claims',owner_claims,true);
    reply:=zeus_ide_skapa('Bokningsapp för frisörer 136',kort,null); ide:=(reply->>'ide_id')::uuid;
    perform set_config('request.jwt.claims','',true);
    update agent_tasks set status='completed',result='KÖR (hög): rimligt.' where rad_id=(reply->>'rad_id')::uuid;
    select b.sha into sha from zeus_ide_bedomningar b where b.ide_id=ide order by b.version desc limit 1;
    perform set_config('request.jwt.claims',owner_claims,true);
    project:=(zeus_ide_godkann(ide,sha,60,0,0,array['publicera','organiskt'],null,0)->>'project_id')::uuid;
    perform set_config('request.jwt.claims','',true);
    update zeus_installningar set varde='false' where nyckel='granskning.projekt';
    perform set_config('zeus.projekt_fn','1',true);
    insert into agent_tasks(goal,workspace_id,projekt_id,projekt_typ,status,claimed_by)
      values('[PROJEKT] selftest136a',ws,project,'bygg','running',worker) returning id into task1;
    insert into agent_tasks(goal,workspace_id,projekt_id,projekt_typ,status,claimed_by)
      values('[PROJEKT] selftest136b',ws,project,'bygg','running',worker) returning id into task2;
    perform set_config('zeus.projekt_fn','',true);
    select 'zeus/p-'||slug||'-701','zeus/p-'||slug||'-702' into ref1,ref2 from board_projects where id=project;
    test1:=jsonb_build_object('schema',1,'ok',true,'commit',c,'kommando','pytest','antal',3,'misslyckade',0);
    perform set_config('request.jwt.claims',agent_claims,true);
    build1:=(zeus_moln_bygge_parkera(task1,worker,701,1,repeat('a',64),repeat('1',40),c)->>'id')::uuid;
    perform zeus_moln_bygge_hamta(task1,worker,701,1);
    perform zeus_moln_bygge_kontrollera(task1,worker,701,1,test1,ref1);
    perform zeus_moln_bygge_avsluta(task1,worker,701,1,'publicerad',jsonb_build_object('commit',c,'ref',ref1),null);
    build2:=(zeus_moln_bygge_parkera(task2,worker,702,1,repeat('a',64),repeat('1',40),c)->>'id')::uuid;
    perform zeus_moln_bygge_hamta(task2,worker,702,1);
    perform zeus_moln_bygge_kontrollera(task2,worker,702,1,test1,ref2);
    perform zeus_moln_bygge_avsluta(task2,worker,702,1,'publicerad',jsonb_build_object('commit',c,'ref',ref2),null);

    begin perform zeus_moln_deployment_hamta(build1,task1,worker,701,1,801,1);
      msgs[2]:='mål saknades men lease skapades'; exception when raise_exception then null; end;
    if exists(select 1 from zeus_moln_deployment_checkpoint where lage_id=build1) then msgs[2]:='checkpoint kvar efter fel'; end if;
    if zeus_moln_deployment_aterhamta(worker,20) @> jsonb_build_array(jsonb_build_object('build_id',build1)) then
      msgs[11]:='okopplat mål blockerar andra körbara kandidater';
    end if;
    begin perform zeus_moln_deployment_mal_satt(project,'team_demo','prj_demo','12345','demo');
      msgs[1]:='service_role kunde ange mål'; exception when raise_exception then null; end;
    perform set_config('request.jwt.claims',owner_claims,true);
    perform zeus_moln_deployment_mal_satt(project,'team_demo','prj_demo','12345','demo');
    perform set_config('request.jwt.claims',agent_claims,true);
    state1:=zeus_moln_deployment_hamta(build1,task1,worker,701,1,801,1);
    if state1->'identity' is distinct from jsonb_build_object('build_id',build1,'task_id',task1,'run_id',701,'run_attempt',1)
       or state1->>'fence'<>'1' or state1->'pin' is distinct from 'null'::jsonb or state1->'binding'->>'ref'<>ref1 then msgs[3]:='fel read-snapshot'; end if;
    pin1:=(state1->'binding')-'repo_id'-'root_directory'||jsonb_build_object('deployment_id','dpl_demo',
      'url','https://demo136.vercel.app','allowed_hosts',jsonb_build_array('demo136.vercel.app'));
    saved:=zeus_moln_deployment_spara(build1,task1,worker,701,1,801,1,1,pin1);
    pin2:=pin1||jsonb_build_object('deployment_id','dpl_second','url','https://second136.vercel.app',
      'allowed_hosts',jsonb_build_array('second136.vercel.app'));
    if saved is distinct from pin1 or zeus_moln_deployment_spara(build1,task1,worker,701,1,801,1,1,pin2) is distinct from pin1 then msgs[4]:='CAS ersatte sparad pin'; end if;
    begin perform zeus_moln_deployment_hamta(build1,task1,worker,701,1,802,1);
      msgs[5]:='parallell process med samma worker tog låset'; exception when lock_not_available then null; end;
    perform set_config('zeus.deployment_fn','1',true);
    update zeus_moln_deployment_checkpoint set lease_until=clock_timestamp()-interval '1 second' where lage_id=build1;
    perform set_config('zeus.deployment_fn','',true);
    state2:=zeus_moln_deployment_hamta(build1,task1,worker,701,1,802,1);
    if state2->>'fence'<>'2' then msgs[6]:='fence ökade inte'; end if;
    perform set_config('zeus.deployment_fn','1',true);
    update zeus_moln_deployment_checkpoint set lease_until=clock_timestamp()-interval '1 second' where lage_id=build1;
    perform set_config('zeus.deployment_fn','',true);
    begin perform zeus_moln_deployment_hamta(build1,task1,worker,701,1,801,1);
      msgs[6]:='gammal körning återtog låset'; exception when raise_exception then null; end;
    state2:=zeus_moln_deployment_hamta(build1,task1,worker,701,1,802,1);
    if state2->>'fence'<>'3' or zeus_moln_deployment_spara(build1,task1,worker,701,1,802,1,3,pin1) is distinct from pin1 then
      msgs[6]:='giltig ny fence kunde inte återuppta';
    end if;
    begin perform zeus_moln_deployment_spara(build1,task1,worker,701,1,801,1,1,pin2);
      msgs[6]:='gammal skrivrätt fungerade'; exception when raise_exception then null; end;
    if state2->'pin' is distinct from pin1 or state2->'identity' is distinct from state1->'identity' then msgs[7]:='återstart tappade bindning'; end if;
    perform set_config('request.jwt.claims',owner_claims,true);
    perform zeus_moln_deployment_mal_satt(project,'team_new','prj_new','67890','newroot');
    perform set_config('request.jwt.claims',agent_claims,true);
    state2:=zeus_moln_deployment_hamta(build1,task1,worker,701,1,802,1);
    if state2->'binding' is distinct from state1->'binding' then msgs[8]:='befintligt bygges mål ändrades'; end if;
    begin perform zeus_moln_deployment_hamta(build1,task2,worker,701,1,802,1);
      msgs[9]:='fel task godtogs'; exception when raise_exception then null; end;
    begin perform zeus_moln_deployment_hamta(build1,task1,worker,701,2,802,1);
      msgs[9]:='fel original attempt godtogs'; exception when raise_exception then null; end;
    begin perform zeus_moln_deployment_hamta(build2,task1,worker,701,1,802,1);
      msgs[9]:='fel build godtogs'; exception when raise_exception then null; end;
    begin perform zeus_moln_deployment_spara(build1,task1,worker,701,1,802,1,3,pin1||'{"url":"https://127.0.0.1"}');
      msgs[10]:='privat adress godtogs'; exception when raise_exception then null; end;
    begin perform zeus_moln_deployment_spara(build1,task1,worker,701,1,802,1,3,pin1||'{"extra":"x"}');
      msgs[10]:='okänt fält godtogs'; exception when raise_exception then null; end;
    reply:=zeus_moln_deployment_aterhamta(worker,20);
    if not reply @> jsonb_build_array(jsonb_build_object('build_id',build2)) or reply @> jsonb_build_array(jsonb_build_object('build_id',build1)) then msgs[11]:='kön tog aktiv lease eller tappade oregistrerat bygge'; end if;
    -- Expired poison candidate must not starve a never-attempted build.
    perform set_config('zeus.deployment_fn','1',true);
    update zeus_moln_deployment_checkpoint set lease_until=clock_timestamp()-interval '2 seconds' where lage_id=build1;
    perform set_config('zeus.deployment_fn','',true);
    reply:=zeus_moln_deployment_aterhamta(worker,1);
    if reply->0->>'build_id' is distinct from build2::text then msgs[11]:='försökt bygge svälter oförsökt bygge'; end if;
    perform zeus_moln_deployment_hamta(build2,task2,worker,702,1,803,1);
    perform set_config('zeus.deployment_fn','1',true);
    update zeus_moln_deployment_checkpoint set lease_until=clock_timestamp()-interval '1 second' where lage_id=build2;
    perform set_config('zeus.deployment_fn','',true);
    reply:=zeus_moln_deployment_aterhamta(worker,1);
    if reply->0->>'build_id' is distinct from build1::text then msgs[11]:='kön roterar inte mellan utgångna försök'; end if;
    perform zeus_moln_preview_registrera(task2,worker,702,1,'https://queue136.vercel.app');
    if zeus_moln_deployment_aterhamta(worker,20) @> jsonb_build_array(jsonb_build_object('build_id',build2)) then msgs[11]:='registrerad preview kvar i kön'; end if;
    begin perform zeus_moln_deployment_hamta(build1,task1,other_worker,701,1,802,1);
      msgs[12]:='annan worker godtogs'; exception when raise_exception then null; end;
    perform set_config('request.jwt.claims','',true);
    update agent_tasks set status='failed',error='zeus_spärr: selftest136 avbrott' where id=task1;
    perform set_config('request.jwt.claims',agent_claims,true);
    begin perform zeus_moln_deployment_hamta(build1,task1,worker,701,1,802,1);
      msgs[12]:='avbrutet uppdrag godtogs'; exception when raise_exception then null; end;
    begin update zeus_moln_deployment_checkpoint set pin=pin2 where lage_id=build1;
      msgs[13]:='direkt ändring godtogs'; exception when raise_exception then null; end;
    perform set_config('request.jwt.claims','{"role":"authenticated","email":"other@example.invalid","sub":"00000000-0000-0000-0000-000000000001"}',true);
    set local role authenticated;
    if exists(select 1 from zeus_moln_deployment_checkpoint) or exists(select 1 from zeus_moln_deployment_mal) then msgs[13]:='annan användare såg metadata'; end if;
    reset role;
    raise exception using errcode='ZX136',message='selftest rollback';
  exception when sqlstate 'ZX136' then null;
    when others then reset role; for k in 1..13 loop msgs[k]:=coalesce(msgs[k],SQLSTATE||': '||SQLERRM); end loop;
  end;
  for k in 1..13 loop test:=names[k]; ok:=msgs[k] is null; detalj:=coalesce(msgs[k],'ok'); return next; end loop;
end $$;
revoke all on function zeus_selftest_moln_deployment_checkpoint() from public,anon,authenticated,service_role;
