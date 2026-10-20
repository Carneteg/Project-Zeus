-- 139: approved projects acquire infrastructure automatically. No generated code runs here.
-- Tobias 2026-10-20: allocate a repository/build root and required hosting, report blockers.
-- Reuse the existing private product monorepo; no separate paid account or database is created.
create table zeus_projekt_infra (
  project_id uuid primary key references board_projects(id),
  slug text not null,
  repo text not null,
  team_id text not null,
  status text not null default 'vantar' check(status in ('vantar','forbereder','klar','blockerad')),
  service text check(service in ('github','vercel','system')),
  code text,
  http_status int,
  repo_id text,
  repo_sha text,
  vercel_project text,
  lease uuid,
  owner_run bigint,
  lease_until timestamptz,
  attempts int not null default 0,
  retry_at timestamptz not null default now(),
  checked_at timestamptz,
  created_at timestamptz not null default now()
);
alter table zeus_projekt_infra enable row level security;
revoke all on zeus_projekt_infra from public,anon,authenticated,service_role;
grant select on zeus_projekt_infra to authenticated;
create policy infra_owner_read on zeus_projekt_infra for select to authenticated using(public.is_admin());

create function zeus_projekt_infra_koa() returns trigger
language plpgsql security definer set search_path=public as $$
begin
  insert into zeus_projekt_infra(project_id,slug,repo,team_id)
  values(new.project_id,new.slug,
    coalesce(zeus_installning('projekt.repo')#>>'{}',''),
    coalesce(nullif(zeus_installning('projekt.vercel_team')#>>'{}',''),'team_PuWBYrjpPCi6WVCNAvUazNJY'))
  on conflict(project_id) do nothing;
  return new;
end $$;
revoke all on function zeus_projekt_infra_koa() from public,anon,authenticated,service_role;
create trigger zeus_projekt_infra_koa after insert on zeus_projektbyggen
for each row execute function zeus_projekt_infra_koa();

-- Existing approved projects also enter the queue; no historical task is rewritten.
insert into zeus_projekt_infra(project_id,slug,repo,team_id)
select b.project_id,b.slug,coalesce(zeus_installning('projekt.repo')#>>'{}',''),
  coalesce(nullif(zeus_installning('projekt.vercel_team')#>>'{}',''),'team_PuWBYrjpPCi6WVCNAvUazNJY')
from zeus_projektbyggen b join zeus_projektmandat m on m.project_id=b.project_id
where 'publicera'=any(m.mandat) on conflict(project_id) do nothing;

create function zeus_projekt_infra_ta(p_run_id bigint) returns jsonb
language plpgsql security definer set search_path=public as $$
declare j zeus_projekt_infra;
begin
  if zeus_request_role()<>'service_role' or coalesce(p_run_id,0)<=0 then
    raise exception 'zeus_spärr: bara betrodd provisionering';
  end if;
  if (zeus_installning('nodstopp')#>>'{}')::boolean then return null; end if;
  select q.* into j from zeus_projekt_infra q
  where q.status<>'klar' and q.retry_at<=now()
    and (q.lease_until is null or q.lease_until<=clock_timestamp())
    and zeus_projekt_mandat_tillater(q.project_id,'publicera')
  order by q.checked_at nulls first,q.created_at,q.project_id
  limit 1 for update skip locked;
  if not found then return null; end if;
  update zeus_projekt_infra set status='forbereder',lease=gen_random_uuid(),owner_run=p_run_id,
    lease_until=clock_timestamp()+interval '5 minutes',checked_at=clock_timestamp(),attempts=attempts+1
    where project_id=j.project_id returning * into j;
  return jsonb_build_object('project_id',j.project_id,'slug',j.slug,'repo',j.repo,'team_id',j.team_id,
    'lease',j.lease,'run_id',j.owner_run,'existing_project',coalesce(
      (select project_id from zeus_moln_deployment_mal where scope_key=j.project_id::text),
      (select vercel_projekt from zeus_projektbyggen where project_id=j.project_id)));
end $$;

create function zeus_projekt_infra_kontrollera(p_project uuid,p_lease uuid,p_run_id bigint) returns jsonb
language plpgsql security definer set search_path=public as $$
declare j zeus_projekt_infra;
begin
  if zeus_request_role()<>'service_role' then raise exception 'zeus_spärr: bara betrodd provisionering'; end if;
  select * into j from zeus_projekt_infra where project_id=p_project for update;
  if not found or j.status<>'forbereder' or j.lease is distinct from p_lease
    or j.owner_run is distinct from p_run_id or j.lease_until<=clock_timestamp()
    or not zeus_projekt_mandat_tillater(p_project,'publicera')
    or (zeus_installning('nodstopp')#>>'{}')::boolean then
    raise exception 'zeus_spärr: provisioneringens lease eller mandat är inte giltigt';
  end if;
  return jsonb_build_object('project_id',j.project_id,'slug',j.slug,'repo',j.repo,'team_id',j.team_id,
    'lease',j.lease,'run_id',j.owner_run,'existing_project',coalesce(
      (select project_id from zeus_moln_deployment_mal where scope_key=j.project_id::text),
      (select vercel_projekt from zeus_projektbyggen where project_id=j.project_id)));
end $$;

-- Bound key read for this project's current lease, never a general Vault reader.
create function zeus_projekt_infra_nyckel(p_project uuid,p_lease uuid,p_run_id bigint,p_kind text) returns text
language plpgsql security definer set search_path=public as $$
begin
  perform zeus_projekt_infra_kontrollera(p_project,p_lease,p_run_id);
  if p_kind is null or p_kind not in ('github','vercel') then
    raise exception 'zeus_spärr: bara projektets infrastrukturåtkomst';
  end if;
  insert into agent_events(event_type,data) values('projekt_infrastruktur_nyckel',
    jsonb_build_object('project_id',p_project,'run_id',p_run_id,'kind',p_kind));
  return zeus_edge_read_secret('zeus',p_kind);
end $$;
revoke all on function zeus_projekt_infra_nyckel(uuid,uuid,bigint,text) from public,anon,authenticated,service_role;
grant execute on function zeus_projekt_infra_nyckel(uuid,uuid,bigint,text) to service_role;

create function zeus_projekt_infra_resultat(p_project uuid,p_lease uuid,p_run_id bigint,p_result jsonb) returns jsonb
language plpgsql security definer set search_path=public as $$
declare j zeus_projekt_infra; m zeus_moln_deployment_mal; c text; existing_vercel text;
begin
  perform zeus_projekt_infra_kontrollera(p_project,p_lease,p_run_id);
  select * into j from zeus_projekt_infra where project_id=p_project for update;
  if jsonb_typeof(p_result)<>'object' or octet_length(p_result::text)>2048 then
    raise exception 'zeus_spärr: ogiltigt infrastrukturkvitto';
  end if;
  if p_result->>'status'='klar' then
    if (select array_agg(k order by k) from jsonb_object_keys(p_result) k)
        is distinct from array['repo_id','repo_sha','status','vercel_project']::text[]
      or coalesce(p_result->>'repo_id','') !~ '^[1-9][0-9]{0,19}$'
      or coalesce(p_result->>'repo_sha','') !~ '^[0-9a-f]{40}$'
      or coalesce(p_result->>'vercel_project','') !~ '^prj_[A-Za-z0-9]+$'
      or j.repo<>'Carneteg/zeus-produkter' or j.team_id !~ '^team_[A-Za-z0-9]+$' then
      raise exception 'zeus_spärr: infrastrukturen matchar inte projektets frysta mål';
    end if;
    -- Conflicting configuration is a durable user-visible hindrance, not an exception loop.
    select vercel_projekt into existing_vercel from zeus_projektbyggen where project_id=p_project for update;
    select * into m from zeus_moln_deployment_mal where scope_key=p_project::text;
    if (existing_vercel is not null and existing_vercel is distinct from p_result->>'vercel_project')
       or (m.scope_key is not null and (m.team_id,m.project_id,m.repo_id,m.root_directory) is distinct from
           (j.team_id,p_result->>'vercel_project',p_result->>'repo_id',j.slug)) then
      return zeus_projekt_infra_resultat(p_project,p_lease,p_run_id,
        '{"status":"blockerad","service":"system","code":"conflict","http_status":null}'::jsonb);
    end if;
    -- Only create a missing target. Never replace an owner's existing deployment mapping.
    perform set_config('zeus.deployment_fn','1',true);
    insert into zeus_moln_deployment_mal(scope_key,projekt_id,team_id,project_id,repo_id,root_directory)
    values(p_project::text,p_project,j.team_id,p_result->>'vercel_project',p_result->>'repo_id',j.slug)
    on conflict(scope_key) do nothing;
    perform set_config('zeus.deployment_fn','',true);
    select * into m from zeus_moln_deployment_mal where scope_key=p_project::text;
    if (m.team_id,m.project_id,m.repo_id,m.root_directory) is distinct from
       (j.team_id,p_result->>'vercel_project',p_result->>'repo_id',j.slug) then
      return zeus_projekt_infra_resultat(p_project,p_lease,p_run_id,
        '{"status":"blockerad","service":"system","code":"conflict","http_status":null}'::jsonb);
    end if;
    perform set_config('zeus.projekt_fn','1',true);
    update zeus_projektbyggen set vercel_projekt=p_result->>'vercel_project'
      where project_id=p_project and vercel_projekt is null;
    perform set_config('zeus.projekt_fn','',true);
    if (select vercel_projekt from zeus_projektbyggen where project_id=p_project)
        is distinct from p_result->>'vercel_project' then
      return zeus_projekt_infra_resultat(p_project,p_lease,p_run_id,
        '{"status":"blockerad","service":"system","code":"conflict","http_status":null}'::jsonb);
    end if;
    update zeus_projekt_infra set status='klar',service=null,code=null,http_status=null,
      repo_id=p_result->>'repo_id',repo_sha=p_result->>'repo_sha',vercel_project=p_result->>'vercel_project',
      checked_at=clock_timestamp(),lease_until=null where project_id=p_project;
  else
    c:=p_result->>'code';
    if (select array_agg(k order by k) from jsonb_object_keys(p_result) k)
        is distinct from array['code','http_status','service','status']::text[]
      or p_result->>'status'<>'blockerad'
      or coalesce(c,'') not in ('credentials','permission','quota','conflict','transport','configuration','unavailable')
      or coalesce(p_result->>'service','') not in ('github','vercel','system')
      or (p_result->>'http_status' is not null and (p_result->>'http_status')::int not between 100 and 599) then
      raise exception 'zeus_spärr: okänd hinderkod';
    end if;
    update zeus_projekt_infra set status='blockerad',service=p_result->>'service',code=c,
      http_status=(p_result->>'http_status')::int,checked_at=clock_timestamp(),lease_until=null,
      retry_at=clock_timestamp()+case when c='transport' then interval '5 minutes' else interval '1 hour' end
      where project_id=p_project;
  end if;
  insert into agent_events(event_type,data) values('projekt_infrastruktur',
    jsonb_build_object('project_id',p_project,'status',p_result->>'status','service',p_result->>'service','code',c));
  return jsonb_build_object('project_id',p_project,'status',p_result->>'status');
end $$;

revoke all on function zeus_projekt_infra_ta(bigint),zeus_projekt_infra_kontrollera(uuid,uuid,bigint),
  zeus_projekt_infra_resultat(uuid,uuid,bigint,jsonb) from public,anon,authenticated,service_role;
grant execute on function zeus_projekt_infra_ta(bigint),zeus_projekt_infra_kontrollera(uuid,uuid,bigint),
  zeus_projekt_infra_resultat(uuid,uuid,bigint,jsonb) to service_role;

create view zeus_projekt_infrastruktur with(security_invoker=true) as
select q.project_id,q.slug,q.repo,q.team_id,q.status,q.service,q.code,q.http_status,
  q.repo_id,q.repo_sha,q.vercel_project,q.checked_at,q.retry_at,q.created_at,
  case q.code
    when 'credentials' then 'Sparad åtkomst saknas. Lägg till eller anslut rätt nyckel under Inställningar.'
    when 'permission' then 'Åtkomsten nekades. Kontrollera att anslutningen får hantera projektets repo och Vercel-team.'
    when 'quota' then 'Leverantören stoppar förberedelsen: kvot, lagringsutrymme, anropsgräns eller abonnemangsgräns. Kontrollera kontots gränser.'
    when 'conflict' then 'Namnet eller byggmappen används av en annan resurs. Inget befintligt projekt har skrivits över.'
    when 'configuration' then 'Repo eller Vercel-team stämmer inte med den godkända byggplatsen. Kontrollera projektinställningarna.'
    when 'transport' then 'Tjänsten svarade inte säkert. Nästa försök läser tillbaka resurserna innan något skapas.'
    when 'unavailable' then 'Tjänsten är tillfälligt otillgänglig. Förberedelsen försöks igen automatiskt.'
  end as hinder
from zeus_projekt_infra q where public.is_admin();
revoke all on zeus_projekt_infrastruktur from public,anon;
grant select on zeus_projekt_infrastruktur to authenticated;

-- No new key, account, paid plan, model call, build execution or delivery-completed state.

create function zeus_selftest_projekt_infrastruktur()
returns table(test text,ok boolean,detalj text) language plpgsql set search_path=public as $$
declare
  claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  kort jsonb := '{"problem":"Frisörer tappar bokningar.","malgrupp":"Svenska frisörsalonger","efterfragan":[{"belagg":"Frågor","kalla":"forum","url":"https://example.com/a"}],"konkurrenter":"Två verktyg","intaktsmodell":"Abonnemang","kostnad":"Låg","risker":"Få köpare","stoppvillkor":"Ingen försäljning efter 300 kr"}';
  s jsonb; j jsonb; ide uuid; rad uuid; pid uuid; sha text; m text[]:=array_fill(null::text,array[7]); n int; src text;
begin
  begin
    perform set_config('request.jwt.claims',claims,true);
    update zeus_installningar set varde='"Carneteg/zeus-produkter"'::jsonb where nyckel='projekt.repo';
    update zeus_installningar set varde='false'::jsonb where nyckel='nodstopp';
    s:=zeus_ide_skapa('Infrastruktur självtest139',kort,null);
    ide:=(s->>'ide_id')::uuid;rad:=(s->>'rad_id')::uuid;
    perform set_config('request.jwt.claims','',true);
    update agent_tasks set status='completed',result='KÖR (hög): rimligt.' where rad_id=rad;
    select b.sha into sha from zeus_ide_bedomningar b where ide_id=ide order by version desc limit 1;
    perform set_config('request.jwt.claims',claims,true);
    s:=zeus_ide_godkann(ide,sha,0.5,0,0,array['publicera'],null,0);pid:=(s->>'project_id')::uuid;
    if (select count(*) from zeus_projekt_infra where project_id=pid)<>1 then m[1]:='godkännandet skapade inte exakt en förberedelserad';end if;
    -- Isolate from real queued projects, entirely inside the rolled-back test block.
    perform set_config('request.jwt.claims','',true);
    update zeus_projekt_infra set retry_at=now()+interval '1 day' where project_id<>pid;
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    j:=zeus_projekt_infra_ta(901);
    if j->>'project_id' is distinct from pid::text or j->>'repo' is distinct from 'Carneteg/zeus-produkter'
       or zeus_projekt_infra_ta(902) is not null then m[2]:='lease eller fryst mål är fel'; end if;
    begin
      perform zeus_projekt_infra_kontrollera(pid,(j->>'lease')::uuid,902);m[3]:='annan körning fick leasen';
    exception when others then if sqlerrm not like 'zeus_spärr:%' then raise;end if;end;
    -- Expiry is tested separately from wrong actor, and a new random lease fences the old one.
    update zeus_projekt_infra set lease_until=clock_timestamp()-interval '1 second' where project_id=pid;
    begin
      perform zeus_projekt_infra_kontrollera(pid,(j->>'lease')::uuid,901);m[3]:=coalesce(m[3],'utgången lease godkändes');
    exception when others then if sqlerrm not like 'zeus_spärr:%' then raise;end if;end;
    s:=zeus_projekt_infra_ta(901);
    if s->>'lease'=j->>'lease' then m[3]:=coalesce(m[3],'utgången lease fick ingen ny token');end if;
    begin
      perform zeus_projekt_infra_kontrollera(pid,(j->>'lease')::uuid,901);m[3]:=coalesce(m[3],'gammal token överlevde övertagandet');
    exception when others then if sqlerrm not like 'zeus_spärr:%' then raise;end if;end;
    j:=s;
    begin
      perform zeus_projekt_infra_nyckel(pid,(j->>'lease')::uuid,901,'openai');m[6]:='annan nyckeltyp gick att läsa';
    exception when others then
      -- A missing Vault key must not mask a removed kind gate.
      if sqlerrm is distinct from 'zeus_spärr: bara projektets infrastrukturåtkomst' then
        m[6]:='fel nyckeltyp stoppades inte av infrastrukturgrinden';
      end if;
    end;
    begin
      perform zeus_projekt_infra_kontrollera(pid,gen_random_uuid(),901);m[3]:=coalesce(m[3],'annan lease godkändes');
    exception when others then if sqlerrm not like 'zeus_spärr:%' then raise;end if;end;
    begin
      perform zeus_projekt_infra_nyckel(pid,gen_random_uuid(),901,'vercel');m[6]:=coalesce(m[6],'nyckelläsning saknade leasegrind');
    exception when others then
      if sqlerrm is distinct from 'zeus_spärr: provisioneringens lease eller mandat är inte giltigt' then
        m[6]:=coalesce(m[6],'nyckelläsningen stoppades av fel grind');
      end if;
    end;
    perform zeus_projekt_infra_resultat(pid,(j->>'lease')::uuid,901,
      '{"status":"blockerad","service":"github","code":"quota","http_status":429}');
    perform set_config('request.jwt.claims',claims,true);
    if not exists(select 1 from zeus_projekt_infrastruktur where project_id=pid and status='blockerad'
      and code='quota' and hinder like '%lagringsutrymme%') then m[4]:='kvoten syns inte med tydlig orsak';end if;
    perform set_config('request.jwt.claims','',true);
    update zeus_projekt_infra set retry_at=now() where project_id=pid;
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    s:=zeus_projekt_infra_ta(902);
    if s->>'lease'=j->>'lease' then m[3]:=coalesce(m[3],'en gammal lease återanvändes');end if;
    j:=s;
    perform zeus_projekt_infra_resultat(pid,(j->>'lease')::uuid,902,
      jsonb_build_object('status','klar','repo_id','42','repo_sha',repeat('a',40),'vercel_project','prj_selftest139'));
    if not exists(select 1 from zeus_projekt_infra where project_id=pid and status='klar')
       or (select vercel_projekt from zeus_projektbyggen where project_id=pid) is distinct from 'prj_selftest139'
       or not exists(select 1 from zeus_moln_deployment_mal where projekt_id=pid and repo_id='42'
         and root_directory=j->>'slug' and project_id='prj_selftest139') then m[5]:='klar byggplats registrerades inte';end if;
    -- A ready resource is never a delivered product or a completed build task.
    if exists(select 1 from zeus_projektbyggen where project_id=pid and (status='klar' or url is not null)) then
      m[5]:=coalesce(m[5],'resursberedskap påstod färdig leverans');end if;
    if zeus_projekt_infra_ta(903) is not null then m[5]:=coalesce(m[5],'klar rad togs igen');end if;
    if has_table_privilege('service_role','zeus_projekt_infra','select')
       or has_table_privilege('authenticated','zeus_projekt_infra','insert')
       or has_table_privilege('anon','zeus_projekt_infrastruktur','select')
       or has_function_privilege('authenticated','zeus_projekt_infra_ta(bigint)','execute')
       or has_function_privilege('authenticated','zeus_projekt_infra_nyckel(uuid,uuid,bigint,text)','execute')
       or has_function_privilege('anon','zeus_projekt_infra_nyckel(uuid,uuid,bigint,text)','execute') then
      m[6]:='rättigheterna är för vida';end if;
    perform set_config('request.jwt.claims','{"role":"authenticated","email":"annan@example.com"}',true);
    if exists(select 1 from zeus_projekt_infrastruktur) then m[6]:=coalesce(m[6],'annan användare såg infrastrukturen');end if;
    set local role authenticated;
    if exists(select 1 from zeus_projekt_infra) then m[6]:=coalesce(m[6],'annan användare såg tabellen direkt');end if;
    reset role;
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    begin
      perform zeus_projekt_infra_resultat(pid,(j->>'lease')::uuid,902,
        '{"status":"blockerad","service":"system","code":"transport","http_status":null}');
      m[7]:='gammalt kvitto skrev över klar status';
    exception when others then if sqlerrm not like 'zeus_spärr:%' then raise;end if;end;
    -- Existing target conflict must be stored without changing the target or the build's URL/status.
    update zeus_projekt_infra set status='blockerad',retry_at=now() where project_id=pid;
    j:=zeus_projekt_infra_ta(904);
    perform set_config('zeus.deployment_fn','1',true);
    update zeus_moln_deployment_mal set repo_id='999' where projekt_id=pid;
    perform set_config('zeus.deployment_fn','',true);
    s:=zeus_projekt_infra_resultat(pid,(j->>'lease')::uuid,904,
      jsonb_build_object('status','klar','repo_id','42','repo_sha',repeat('a',40),'vercel_project','prj_selftest139'));
    if s->>'status' is distinct from 'blockerad'
       or not exists(select 1 from zeus_projekt_infra where project_id=pid and status='blockerad' and code='conflict')
       or (select repo_id from zeus_moln_deployment_mal where projekt_id=pid) is distinct from '999' then
      m[7]:=coalesce(m[7],'befintligt mål skrevs över eller konflikten sparades inte');end if;
    -- Independently prove the older 081 project ID cannot be overwritten.
    -- Restore the 136 fixture first so that its guard cannot mask this case.
    perform set_config('zeus.deployment_fn','1',true);
    update zeus_moln_deployment_mal set repo_id='42' where projekt_id=pid;
    perform set_config('zeus.deployment_fn','',true);
    perform set_config('zeus.projekt_fn','1',true);
    update zeus_projektbyggen set vercel_projekt='prj_existing139' where project_id=pid;
    perform set_config('zeus.projekt_fn','',true);
    update zeus_projekt_infra set retry_at=now() where project_id=pid;
    j:=zeus_projekt_infra_ta(908);
    s:=zeus_projekt_infra_resultat(pid,(j->>'lease')::uuid,908,
      jsonb_build_object('status','klar','repo_id','42','repo_sha',repeat('a',40),'vercel_project','prj_selftest139'));
    if s->>'status' is distinct from 'blockerad'
       or not exists(select 1 from zeus_projekt_infra where project_id=pid and status='blockerad' and code='conflict')
       or (select vercel_projekt from zeus_projektbyggen where project_id=pid) is distinct from 'prj_existing139' then
      m[7]:=coalesce(m[7],'081-kopplingen skrevs över eller konflikten sparades inte');end if;
    -- A valid lease alone must not survive a pause/revoked execution mandate.
    update zeus_projekt_infra set retry_at=now() where project_id=pid;
    j:=zeus_projekt_infra_ta(905);
    perform set_config('request.jwt.claims','',true);
    update board_projects set status='pausad' where id=pid;
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    begin
      perform zeus_projekt_infra_kontrollera(pid,(j->>'lease')::uuid,905);m[3]:=coalesce(m[3],'pausat mandat fick fortsätta');
    exception when others then
      if sqlerrm is distinct from 'zeus_spärr: provisioneringens lease eller mandat är inte giltigt' then raise;end if;
    end;
    update zeus_projekt_infra set lease_until=now()-interval '1 second' where project_id=pid;
    if zeus_projekt_infra_ta(906) is not null then m[2]:=coalesce(m[2],'pausat projekt togs ur kön');end if;
    perform set_config('request.jwt.claims','',true);
    update board_projects set status='aktiv' where id=pid;
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    j:=zeus_projekt_infra_ta(907);
    perform set_config('request.jwt.claims',claims,true);
    update zeus_installningar set varde='true'::jsonb where nyckel='nodstopp';
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    begin
      perform zeus_projekt_infra_kontrollera(pid,(j->>'lease')::uuid,907);m[3]:=coalesce(m[3],'nödstopp ignorerades');
    exception when others then
      if sqlerrm is distinct from 'zeus_spärr: provisioneringens lease eller mandat är inte giltigt' then raise;end if;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm<>'zeus_selftest_rollback' then
      for n in 1..7 loop m[n]:=coalesce(m[n],sqlerrm);end loop;
    end if;
  end;
  perform set_config('request.jwt.claims','',true);
  for n in 1..7 loop
    test:=(array['godkännande köar en byggplats','en lease och fryst projektmål','fel ägare och gammal lease nekas',
      'kvotspärr syns med åtgärd','resursberedskap är inte leverans','RLS och RPC-rättigheter','gammal kvittens skriver inte över'])[n];
    ok:=m[n] is null;detalj:=coalesce(m[n],'ok');return next;
  end loop;
end $$;
revoke all on function zeus_selftest_projekt_infrastruktur() from public,anon,authenticated,service_role;
