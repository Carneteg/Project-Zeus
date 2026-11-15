-- Minimal local model. Real selector/scheduler/RPC/trigger are loaded separately.
create role anon; create role authenticated; create role service_role;
create table zeus_workspaces(id uuid primary key,slug text,status text);
create table agent_workers(id uuid primary key,name text,enabled boolean);
create table agent_tasks(id uuid primary key default gen_random_uuid(),goal text,status text,
 workspace_id uuid,projekt_id uuid,board_project_id uuid,created_at timestamptz default now(),
 i_felko boolean default false,forsok int default 0,nasta_forsok_at timestamptz,
 claimed_by uuid,claimed_at timestamptz,started_at timestamptz,completed_at timestamptz,
 cost_sek numeric,tokens_in int,tokens_out int,tidigare_kostnad_sek numeric,
 tidigare_tokens_in int,tidigare_tokens_out int,felko_orsak text,
 rad_roll text,rad_id uuid,vantar_pa uuid,source text,bygg_godkannande_id uuid);
create table agent_events(id bigint generated always as identity primary key,task_id uuid,
 event_type text,data jsonb default '{}',created_at timestamptz default now());
create table zeus_moln_korningar(id uuid primary key default gen_random_uuid(),task_id uuid,
 forsok int,status text default 'begard',byggorder_id uuid,begard_at timestamptz default now(),
 klar_at timestamptz,github_run_id bigint,orsak text,kostnad_sek numeric);
create table dispatched(id uuid);
create function is_admin() returns boolean language sql stable as $$select coalesce(current_setting('test.admin',true),'yes')='yes'$$;
create function zeus_owner_actor() returns text language sql as $$select 'ägaren'::text$$;
create function zeus_parkerat_klart(uuid) returns boolean language sql stable as $$select false$$;
create function zeus_projekt_pausar(uuid) returns boolean language sql stable as $$select false$$;
create function zeus_rad_domaren_vantar(uuid) returns boolean language sql stable as $$select false$$;
create function zeus_rad_board_vantar(uuid) returns boolean language sql stable as $$select false$$;
create function zeus_uppdrag_vantar(uuid) returns boolean language sql stable as $$select false$$;
create function zeus_uppdrag_formaga_saknas(text,boolean,uuid) returns boolean language sql stable as $$select false$$;
create function zeus_moln_omforsokbar(text) returns boolean language sql immutable as $$select coalesce($1='start_uteblev',false)$$;
create function zeus_moln_hinder() returns text language sql stable as $$
 select coalesce(nullif(current_setting('test.hinder',true),''),
   case when exists(select 1 from zeus_moln_korningar where status in ('begard','startad')) then 'korning_pagar' end)$$;
create function zeus_moln_begar_bygge_intern() returns uuid language sql as $$select null::uuid$$;
create function zeus_budget_globalt_lasa() returns void language sql as $$select pg_advisory_xact_lock(725)$$;
create function zeus_moln_logga(text,jsonb) returns void language sql as $$insert into agent_events(event_type,data) values($1,$2)$$;
create function zeus_moln_dispatch(uuid) returns void language plpgsql as $$
begin
 if current_setting('test.dispatch_error',true)='yes' then raise exception 'synthetic dispatch failure'; end if;
 insert into dispatched values($1);
end $$;
-- Tables needed by the unchanged existing event view's UNION branches.
create table zeus_agarbeslut(id uuid,besvarad_at timestamptz,project_id uuid,rubrik text,status text,kommentar text,kostnad_sek numeric,verkstalld_at timestamptz,resultat text,fragat_av text);
create table zeus_installning_logg(id uuid,created_at timestamptz,tabell text,nyckel jsonb,handling text,andrade_falt text[],aktor text);
create table board_requests(id uuid,answered_at timestamptz,project_id uuid,title text,status text,answer text,value_sek numeric);
create table zeus_budgetbegaran(id uuid,beslutad_at timestamptz,manad date,status text,kommentar text,beviljat_sek numeric);
create table zeus_eskaleringar(id uuid,besvarad_at timestamptz,kod text,svar text,kommentar text);
create table zeus_byggorder(id uuid,uppdaterad_at timestamptz,project_id uuid,del_nr int,titel text,status text,utfall text,kostnad_sek numeric);
insert into zeus_workspaces values('00000000-0000-4000-8000-000000000001','zeus','aktiv');
insert into agent_workers values('00000000-0000-4000-8000-000000000002','zeus-cloud',true);
