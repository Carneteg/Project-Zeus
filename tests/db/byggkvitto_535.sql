-- Fristående funktionsprov i tom, lokal PG16. Kör inte på X7 eller i drift.
\set ON_ERROR_STOP on
begin;
do $$
begin
  if current_database() <> 'zeus_selftest_535' or inet_server_addr() is not null
     or to_regclass('public.agent_tasks') is not null then
    raise exception '535 kräver tom lokal testdatabas';
  end if;
end $$;
create role anon;
create role authenticated;
create role service_role;
create table board_projects(id uuid,projektklass text);
create table zeus_rokprov(project_id uuid);
create table agent_tasks(id uuid,projekt_id uuid,projekt_typ text,status text,goal text);
create table agent_events(task_id uuid,event_type text,data jsonb,created_at timestamptz default now());
create table zeus_byggplaner(id uuid,project_id uuid,status text,foreslagen_av_task uuid,delar jsonb);
create table zeus_byggorder(id uuid,project_id uuid,plan_id uuid,task_id uuid,del_nr int,
  forsok int,status text,mal text);
create table zeus_moln_korningar(id uuid,task_id uuid,github_run_id bigint,status text,byggorder_id uuid);
create table zeus_vaxel_log(id uuid,workspace_id uuid,task_id uuid,status text,exekverare text,
  prompt_version text,trace_id text,klass text);
create table zeus_vaxel_forsok_324(log_id uuid,workspace_id uuid,request_key text);
create function zeus_request_role() returns text language sql as $$select 'service_role'::text$$;
create function zeus_rokprov_projekt() returns uuid language sql as $$select 'c0a80343-7f3b-4d2e-9b1a-343000000001'::uuid$$;
create function zeus_lardom_regel_510(text) returns text language sql as $$
  select case $1 when 'ci_verifiering' then 'Kontrollera CI.' when 'orderkrav' then 'Kontrollera krav.' end
$$;
create function zeus_byggorder_mal(uuid) returns text language sql as $$
  select mal||' Historik: Kontrollera krav.' from zeus_byggorder where id=$1
$$;
\ir ../../supabase/migrations/535_byggkvitto.sql
do $$
declare
  p uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); t uuid:=gen_random_uuid();
  pl uuid:=gen_random_uuid(); o uuid:=gen_random_uuid(); k uuid:=gen_random_uuid();
  l uuid:=gen_random_uuid(); w uuid:=gen_random_uuid(); h text; d jsonb; prov text;
  fn regprocedure:='public.zeus_byggkvitto_535(uuid,bigint,uuid,uuid,int,text)'::regprocedure;
begin
  if has_function_privilege('anon',fn,'execute') or has_function_privilege('authenticated',fn,'execute')
     or not has_function_privilege('service_role',fn,'execute') then raise exception '535: rättigheter'; end if;
  insert into board_projects values(p,'intakt');
  insert into agent_tasks values(t,p,'bygg','running',null),
    (b,null,null,'completed',E'Privat\n\nBekräftade tekniska råd för planen:\n- Kontrollera CI.\n- Kontrollera krav.');
  insert into agent_events(task_id,event_type,data) values
    (b,'byggplan_planering',jsonb_build_object('project_id',p,'planeringsrad_516',array['ci_verifiering','orderkrav'])),
    (b,'byggplan_foreslagen',jsonb_build_object('plan_id',pl));
  insert into zeus_byggplaner values(pl,p,'godkand',b,'[{"nr":1,"mal":"Kontrollera CI."},{"nr":2,"mal":"Kontrollera krav."}]');
  insert into zeus_byggorder values(o,p,pl,t,1,2,'byggs','Privat. Kontrollera CI.');
  insert into zeus_moln_korningar values(k,t,123,'startad',o);
  insert into zeus_vaxel_log values(l,w,t,'klar','zeus-cloud','zeus_projektbygge_v1',t||':koda-liten:1','koda-liten');
  insert into zeus_vaxel_forsok_324 values(l,w,t||':koda-liten:1:123');
  h:=encode(sha256(convert_to(zeus_byggorder_mal(o),'UTF8')),'hex');
  foreach prov in array array['fel run','annan order i körningen','fel uppdrag','fel order','fel försök','fel mål','annat projekt',
    'rök','annan källa','fel kod','fel ordning','fel plan','utan svar','dubblett logg','saknad nyckel','fel format','senare varv','annan körning','dubbelt ursprung','fel text'] loop
    begin
      case prov
        when 'annan order i körningen' then
          update zeus_moln_korningar set byggorder_id=gen_random_uuid() where id=k;
        when 'annan källa' then update agent_tasks set projekt_id=gen_random_uuid() where id=b;
        when 'dubblett logg' then insert into zeus_vaxel_forsok_324 select * from zeus_vaxel_forsok_324;
        when 'saknad nyckel' then delete from zeus_vaxel_forsok_324;
        when 'fel format' then update agent_events set data=jsonb_set(data,'{planeringsrad_516}','{}')
          where event_type='byggplan_planering';
        when 'annat projekt' then update zeus_byggplaner set project_id=gen_random_uuid();
        when 'rök' then insert into zeus_rokprov values(p);
        -- 516 skriver alltid koderna i stigande ordning. Avvikande källa ger inget kvitto.
        when 'fel ordning' then update agent_events set data=jsonb_set(data,'{planeringsrad_516}','["orderkrav","ci_verifiering"]')
          where event_type='byggplan_planering';
        when 'fel kod' then update agent_events set data=jsonb_set(data,'{planeringsrad_516}','["okand"]')
          where event_type='byggplan_planering';
        when 'fel plan' then update agent_events set data='{}' where event_type='byggplan_foreslagen';
        when 'utan svar' then update zeus_vaxel_log set status='fel';
        when 'senare varv' then update zeus_vaxel_log set trace_id=t||':koda-liten:2';
        when 'annan körning' then update zeus_vaxel_forsok_324 set request_key=t||':koda-liten:1:222';
        when 'dubbelt ursprung' then insert into agent_events select * from agent_events where event_type='byggplan_planering';
        when 'fel text' then update agent_tasks set goal='Privat' where id=b;
        else null;
      end case;
      perform zeus_byggkvitto_535(k,case when prov='fel run' then 999 else 123 end,
        case when prov='fel order' then gen_random_uuid() else o end,
        case when prov='fel uppdrag' then b else t end,
        case when prov='fel försök' then 1 else 2 end,
        case when prov='fel mål' then repeat('0',64) else h end);
      if exists(select from agent_events where event_type='byggkvitto_535') then
        raise exception '535: falskt kvitto %',prov;
      end if;
      raise exception using errcode='ZX535';
    exception when sqlstate 'ZX535' then null;
    end;
  end loop;
  perform zeus_byggkvitto_535(k,123,o,t,2,h);
  perform zeus_byggkvitto_535(k,123,o,t,2,h);
  select data into strict d from agent_events where event_type='byggkvitto_535' and task_id=t;
  if d->'i_ordermal' is distinct from '["ci_verifiering"]'::jsonb
     or d->'i_plandel' is distinct from '["ci_verifiering"]'::jsonb
     or d->'planeringsrad_516' is distinct from '["ci_verifiering","orderkrav"]'::jsonb
     or d->>'vaxel_log_id' is distinct from l::text
     or d::text like '%Privat%' or d::text like '%Kontrollera%' or strpos(d::text,h)>0 then
    raise exception '535: fel avgränsning';
  end if;
end $$;
\ir ../../supabase/rollback/535_byggkvitto.sql
do $$
begin
  if to_regprocedure('public.zeus_byggkvitto_535(uuid,bigint,uuid,uuid,int,text)') is not null
     or (select count(*) from agent_events where event_type='byggkvitto_535')<>1 then
    raise exception '535: fel efter återställning';
  end if;
end $$;
\ir ../../supabase/migrations/535_byggkvitto.sql
rollback;
