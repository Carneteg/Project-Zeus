-- G-E 480. Utkastet är bildbundet redan vid INSERT.
-- Ingen omskrivning av historiska förslag. Äldre dubbletter ersätts först
-- vid nästa verifierade version för den månaden.
alter table public.zeus_fordelning_forslag
  alter column status set default 'utkast',
  drop constraint if exists zeus_fordelning_forslag_check,
  drop constraint if exists fordelning_status_480,
  add column if not exists avslag_480 text,
  add constraint fordelning_status_480 check (
    status in ('utkast','bekraftad','ersatt','underkand')
    and (status in ('bekraftad','ersatt') or bild_id is not null)
    and (status='underkand')=(avslag_480 is not null));

do $$
declare gamla uuid[];
begin
  select coalesce(array_agg(id),'{}') into gamla from public.zeus_fordelning_forslag
  where status='bekraftad' and manad in (select manad from public.zeus_fordelning_forslag
    where status='bekraftad' group by manad having count(*)>1);
  execute format('create unique index en_bekraftad_480 on public.zeus_fordelning_forslag(manad)
    where status=''bekraftad'' and id <> all (%L::uuid[])',gamla);
end $$;

-- Agentens completed avges bara efter positiv oberoende verifiering.
-- Samma claim, frysta bild och exakta utkast. Ett negativt besked har veto.
create function public.zeus_kvitto_480(p_bild uuid,p_utkast uuid)
returns boolean language sql stable set search_path=public,pg_temp as $$
  select exists (
    select from zeus_fordelning_bild b join agent_tasks t on t.id=b.task_id
    join agent_events e on e.task_id=t.id and e.worker_id=b.worker_id
    where b.id=p_bild and t.status='completed' and t.verifierad_bild=b.id
      and e.event_type='agent_completed' and e.created_at>=b.skapad_at
      and e.data->>'bild_sha256'=b.sha256 and e.data->>'bild_id'=b.id::text
      and e.data->>'utkast_id'=p_utkast::text
      and not exists (select from agent_events n where n.task_id=t.id and n.worker_id=b.worker_id
        and n.created_at>=b.skapad_at and n.event_type in
          ('agent_verification_failed','agent_verification_unavailable','agent_verification_exhausted')))
$$;

create function public.zeus_forslagsgrind_480() returns trigger
language plpgsql security definer set search_path=public,pg_temp as $$
begin
  if tg_op='INSERT' then
    if new.status<>'utkast' then raise exception '480: endast utkast'; end if;
    return new;
  end if;
  if (to_jsonb(new)-array['status','bild_id','avslag_480']) is distinct from
     (to_jsonb(old)-array['status','bild_id','avslag_480'])
     or (new.bild_id is distinct from old.bild_id and
        (old.bild_id is not null or old.status<>'utkast' or new.status<>'utkast')) then
    raise exception '480: låst innehåll';
  end if;
  if old.status='bekraftad' and new.status='ersatt' then return new; end if;
  if old.status<>'utkast' then raise exception '480: slutligt förslag'; end if;
  if new.status in ('utkast','underkand') then return new; end if;
  if new.status<>'bekraftad' or not zeus_kvitto_480(new.bild_id,new.id) then
    raise exception '480: förslaget saknar verifiering';
  end if;
  perform pg_advisory_xact_lock(hashtext('zeus_fordelning_forslag'),hashtext(new.manad::text));
  if exists(select from zeus_fordelning_forslag where manad=new.manad
            and status='bekraftad' and version>=new.version) then
    raise exception '480: inaktuell version';
  end if;
  update zeus_fordelning_forslag set status='ersatt' where manad=new.manad and status='bekraftad';
  return new;
end $$;
create trigger forslag_480 before insert or update on public.zeus_fordelning_forslag
for each row execute function public.zeus_forslagsgrind_480();

create function public.zeus_beslutsgrind_480() returns trigger
language plpgsql security definer set search_path=public,pg_temp as $$
begin
  if tg_op='UPDATE' or not exists (
    select from zeus_boardutkast d join zeus_fordelning_forslag f on f.id=new.forslag_id
    where d.typ='beslut' and d.data->>'p_forslag'=f.id::text and f.status='bekraftad'
      and zeus_kvitto_480(f.bild_id,f.id) and zeus_kvitto_480(d.bild_id,d.id)
      and d.data->>'p_beslut'=new.beslut and d.data->>'p_motivering'=new.motivering
      and nullif(d.data->'p_poster','null') is not distinct from new.poster
      and (new.beslut='avslagen' or f.risk_beslut='godkand')) then
    raise exception '480: beslutet saknar verifiering';
  end if;
  return new;
end $$;
create trigger beslut_480 before insert or update on public.zeus_fordelning_beslut
for each row execute function public.zeus_beslutsgrind_480();

create function public.zeus_avslag_480() returns trigger
language plpgsql security definer set search_path=public,pg_temp as $$
begin
  update zeus_fordelning_forslag f set status='underkand',
    avslag_480=coalesce(nullif(trim(new.error),''),'Ingen godkänd verifiering')
  from zeus_fordelning_bild b where f.bild_id=b.id and f.status='utkast'
    and b.task_id=old.id and b.worker_id=old.claimed_by and b.claim_at=old.claimed_at;
  return new;
end $$;
create trigger avslag_480 after update of status on public.agent_tasks
for each row when (new.status in ('failed','cancelled') and old.status is distinct from new.status
  and old.goal like '%[FORDELNING]%') execute function public.zeus_avslag_480();
revoke all on function public.zeus_kvitto_480(uuid,uuid),public.zeus_forslagsgrind_480(),
  public.zeus_beslutsgrind_480(),public.zeus_avslag_480() from public,anon,authenticated,service_role;

-- Privata fixturer för 180, 472 och 480. Samma RPC och terminalväg som workern.
create function public.zeus_prov_event_480(b uuid, typ text default 'agent_completed')
returns void language sql set search_path=public,pg_temp as $$
  insert into agent_events(task_id,worker_id,event_type,created_at,data)
  select i.task_id,i.worker_id,$2,clock_timestamp(),jsonb_build_object(
    'bild_id',i.id,'bild_sha256',i.sha256,'utkast_id',coalesce(f.id,d.id))
  from zeus_fordelning_bild i left join zeus_fordelning_forslag f on f.bild_id=i.id
    left join zeus_boardutkast d on d.bild_id=i.id and d.typ='beslut' where i.id=b
$$;

create function public.zeus_prov_utkast_480(risk text, sammanf text, forslag uuid default null,
                                          klart boolean default true)
returns uuid language plpgsql set search_path=public,pg_temp as $$
declare w uuid; t uuid; b uuid; f uuid;
begin
  insert into agent_workers(name) values('prov480-'||gen_random_uuid()) returning id into w;
  insert into agent_tasks(goal,workspace_id,status,claimed_at,claimed_by)
    select '[TEXTLÄGE] '||case when forslag is null then '[FORDELNING]' else '[FORDELNING-BESLUT]' end
      ||' prov '||w,id,'running',now(),w from zeus_workspaces where slug='zeus' returning id into t;
  b:=(zeus_fordelning_bild_472(t,w,jsonb_build_object('forslag',jsonb_build_object('id',forslag),
    'projektantal',9,'leveranser',13))->>'bild_id')::uuid;
  if forslag is null then
    f:=zeus_fordelning_utkast_472(b,'forslag',jsonb_build_object(
      'p_poster','[]'::jsonb,'p_risk_beslut',risk,'p_sammanfattning',sammanf));
  else
    f:=zeus_fordelning_utkast_472(b,'beslut',jsonb_build_object(
      'p_forslag',forslag,'p_beslut','godkand','p_motivering',sammanf));
  end if;
  if not klart then return b; end if;
  perform zeus_prov_event_480(b);
  update agent_tasks set status='completed',verifierad_bild=b where id=t;
  return f;
end $$;
revoke all on function public.zeus_prov_event_480(uuid,text),
  public.zeus_prov_utkast_480(text,text,uuid,boolean) from public,anon,authenticated,service_role;

create function public.zeus_selftest_fordelning_grind_480()
returns table(test text,ok boolean,detalj text)
language plpgsql security definer set search_path=public,pg_temp as $$
declare
  b uuid; t uuid; f uuid; g uuid;
  s text:='Decemberprov utan tilldelning.';
  svar boolean[]:='{}';
  namn text[]:=array['negativ verifiering','orsak','direkt bekräftelse','en per månad',
                     'beslut utan kvitto','direkt beslut','verifierat beslut','före skrivning'];
begin
  begin
    perform set_config('request.jwt.claims','',true);
    update zeus_installningar set varde='"skugga"' where nyckel='fordelning.lage';
    b:=zeus_prov_utkast_480('godkand',s,null,false);
    select task_id into strict t from zeus_fordelning_bild where id=b;
    perform zeus_prov_event_480(b,'agent_verification_failed');
    perform zeus_prov_event_480(b);
    begin
      update agent_tasks set status='completed',verifierad_bild=b where id=t;
      svar:=array_append(svar,false);
    exception when raise_exception then
      svar:=array_append(svar,sqlerrm='480: förslaget saknar verifiering');
    end;
    update agent_tasks set status='failed',error='0 mot 13 leveranser, 8 mot 9 projekt' where id=t;
    svar:=array_append(svar,exists(select from zeus_fordelning_forslag where bild_id=b
      and status='underkand' and avslag_480 like '0 mot 13%'));
    begin
      update zeus_fordelning_forslag set status='bekraftad' where bild_id=b;
      svar:=array_append(svar,false);
    exception when raise_exception then svar:=array_append(svar,sqlerrm='480: slutligt förslag');
    end;
    f:=zeus_prov_utkast_480('godkand',s);
    g:=zeus_prov_utkast_480('godkand',s);
    svar:=array_append(svar,exists(select from zeus_fordelning_forslag where id=f and status='ersatt')
       and (select count(*)=1 and bool_and(id=g) from zeus_fordelning_forslag
            where manad=zeus_manad_nu() and status='bekraftad'));
    b:=zeus_prov_utkast_480(null,s,g,false);
    select task_id into strict t from zeus_fordelning_bild where id=b;
    begin
      update agent_tasks set status='completed',verifierad_bild=b where id=t;
      svar:=array_append(svar,false);
    exception when raise_exception then svar:=array_append(svar,sqlerrm='480: beslutet saknar verifiering');
    end;
    begin
      perform zeus_fordelning_besluta(g,'godkand',null,s);
      svar:=array_append(svar,false);
    exception when raise_exception then svar:=array_append(svar,sqlerrm='480: beslutet saknar verifiering');
    end;
    perform zeus_prov_event_480(b);
    update agent_tasks set status='completed',verifierad_bild=b where id=t;
    svar:=array_append(svar,exists(select from zeus_fordelning_beslut where forslag_id=g and beslut='godkand'));
    svar:=array_append(svar,(select count(*)=2 from pg_trigger where
      (tgrelid,tgname) in (('public.zeus_fordelning_forslag'::regclass,'forslag_480'),
      ('public.zeus_fordelning_beslut'::regclass,'beslut_480')) and (tgtype::int & 23)=23 and tgenabled in ('O','A')));
    raise exception 'rollback 480';
  exception when raise_exception then
    if sqlerrm<>'rollback 480' then raise; end if;
  end;
  return query select namn[i],coalesce(svar[i],false),format('480 fall %s',i) from generate_subscripts(namn,1) i;
end $$;
revoke all on function public.zeus_selftest_fordelning_grind_480() from public,anon,authenticated,service_role;
-- Anpassa endast fixturerna i tidigare prov. Krav och räknare är oförändrade.
do $$
declare src text;
begin
  src:=pg_get_functiondef('public.zeus_selftest_fordelning()'::regprocedure);
  if md5(src)<>'c67b98ebb649463c1ad9931f122b2497' then raise exception '480: okänd källa zeus_selftest_fordelning'; end if;
  src:=replace(src,$a$zeus_fordelning_spara_forslag('[]'::jsonb, $a$,$b$zeus_prov_utkast_480($b$);
  src:=replace(src,$a$zeus_fordelning_besluta(f1, 'godkand', null, 'Boarden godkänner provet.')$a$,$b$zeus_prov_utkast_480(null, 'Boarden godkänner provet.', f1)$b$);
  if md5(src)<>'2a84d43139b3a689fec77974e0f6cebd' then raise exception '480: fel byte zeus_selftest_fordelning'; end if;
  execute src;
  src:=pg_get_functiondef('public.zeus_selftest_grundstabilitet_472()'::regprocedure);
  if md5(src)<>'e6b177f2afd243447717591ad19e8230' then raise exception '480: okänd källa zeus_selftest_grundstabilitet_472'; end if;
  src:=replace(src,$a$where id=f and status='utkast')
          and not$a$,$b$where id=f and status='underkand' and avslag_480 is not null)
          and not$b$);
  src:=replace(src,$a$        begin
          update agent_tasks set status='completed',verifierad_bild=b$a$,$b$        perform zeus_prov_event_480(b);
        begin
          update agent_tasks set status='completed',verifierad_bild=b$b$);
  src:=replace(src,$a$    update agent_tasks set status='completed',verifierad_bild=b where id=t;
    prov:=array_append(prov,(select count(*)=1 from zeus_fordelning_beslut$a$,$b$    perform zeus_prov_event_480(b);
    update agent_tasks set status='completed',verifierad_bild=b where id=t;
    prov:=array_append(prov,(select count(*)=1 from zeus_fordelning_beslut$b$);
  if md5(src)<>'e002e883a94fd356d79e90cc1b8334df' then raise exception '480: fel byte zeus_selftest_grundstabilitet_472'; end if;
  execute src;
end $$;

-- Återanvänd exakt 180:s validering, versionslås och tak med bild-id i samma INSERT.
do $$
declare src text:=pg_get_functiondef('public.zeus_fordelning_spara_forslag(jsonb,text,text)'::regprocedure);
begin
  if md5(src)<>'400730d0510a753d7ef7c440bde624c4' then raise exception '480: okänd skrivare 180'; end if;
  src:=replace(src,'CREATE OR REPLACE FUNCTION public.zeus_fordelning_spara_forslag(',
    'CREATE FUNCTION public.zeus_fordelning_spara_480(p_bild uuid, ');
  src:=replace(src,'SET search_path TO ''public''','SET search_path TO ''public'', ''pg_temp''');
  src:=replace(src,'insert into zeus_fordelning_forslag (manad','insert into zeus_fordelning_forslag (bild_id,manad');
  execute replace(src,'values (v_manad,','values (p_bild,v_manad,');
end $$;
revoke all on function public.zeus_fordelning_spara_480(uuid,jsonb,text,text) from public,anon,authenticated,service_role;

do $$
declare src text:=pg_get_functiondef('public.zeus_fordelning_utkast_472(uuid,text,jsonb)'::regprocedure);
begin
  if md5(src)<>'5febda86ec93cbad8d0447bbff1da44e' then raise exception '480: okänd källa 472'; end if;
  src:=replace(src,'v_id := zeus_fordelning_spara_forslag(p_data','v_id := zeus_fordelning_spara_480(b.id,p_data');
  if md5(src)<>'fda2574f00ea5ca086215b9280600416' then raise exception '480: fel byte 472'; end if;
  execute src;
end $$;
