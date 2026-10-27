\set ON_ERROR_STOP on
-- Local/CI only: exact stack through165, before its first166 apply.
-- Reapply166 twice inside rollback to prove ACL/owner parity and idempotence.
begin;
select set_config('request.jwt.claims','',true);
create temp table kain166_security as
 select oid,proacl,proowner,proconfig,prosecdef,provolatile from pg_proc
 where oid in ('kain_slutfor(uuid,uuid,text,bigint,text,jsonb,text,integer,integer,numeric)'::regprocedure,
 'zeus_uppdrag_reservation_avstam(uuid,numeric)'::regprocedure);
create temp table kain166_unchanged as
 select oid,pg_get_functiondef(oid) as definition from pg_proc where oid in (
  'zeus_vaxel_update_guard()'::regprocedure,'zeus_vaxel_avstam(uuid,numeric)'::regprocedure,
  'zeus_uppdrag_reservation_avsluta()'::regprocedure,'zeus_uppdrag_styrkontrakt_guard()'::regprocedure);
create temp table kain166_table_security as
 select oid,relacl,relowner,relrowsecurity from pg_class
 where oid in ('kain_uppdrag'::regclass,'agent_tasks'::regclass,'zeus_uppdrag_reservation'::regclass);
update zeus_workspaces set monthly_budget_sek=greatest(monthly_budget_sek,500) where slug='zeus';
update zeus_installningar set varde=to_jsonb(ceil(zeus_budget_global_total())+100)
 where nyckel='budget.manadstak_totalt_sek';
update zeus_installningar set varde='false' where nyckel='nodstopp';
-- Synthesize the historical zero artifact BEFORE166, in both ledgers.
-- The central reservation remains authoritative and unknown.
create temp table kain166_legacy(job uuid,task uuid,token uuid,fence bigint);
grant select on kain166_legacy to authenticated,service_role;
do $$ declare tok uuid; j jsonb; c kain_uppdrag; begin
 insert into kain_tokens(name,token_sha256,workspace_ids,agent_profiles)
 select 'legacy-166',repeat('b',64),array[id],array['legacy-166'] from zeus_workspaces where slug='zeus'
 returning id into tok;
 j:=zeus_kain_uppdrag_skapa_v2('zeus','legacy-166-artifact','legacy-166','{}',1,3,100);
 select * into strict c from kain_claim(tok,'legacy-166',300);
 perform kain_kor(tok,c.id,'legacy-166',c.fence);
 perform kain_slutfor(tok,c.id,'legacy-166',c.fence,'failed',null,'unknown receipt',0,0,null);
 update agent_tasks set cost_sek=0 where id=c.task_id;
 update kain_uppdrag set cost_sek=0 where id=c.id;
 if not exists(select 1 from zeus_uppdrag_reservation where task_id=c.task_id and status='okand_kostnad') then
  raise exception '166 invalid historical fixture'; end if;
 insert into kain166_legacy values(c.id,c.task_id,tok,c.fence);
end $$;
-- States actually admitted by the pre166 RPC/trigger chain. Six fixtures
-- span terminal completed/failed and nonterminal waiting_approval with NULL/0.
create temp table kain166_state_matrix(task uuid,job uuid,initial_status text,artifact_zero boolean);
grant select on kain166_state_matrix to service_role;
do $$ declare tok uuid; j jsonb; c kain_uppdrag; st text; artifact boolean; begin
 insert into kain_tokens(name,token_sha256,workspace_ids,agent_profiles)
 select 'matrix-166',repeat('c',64),array[id],array['matrix-166'] from zeus_workspaces where slug='zeus'
 returning id into tok;
 foreach st in array array['failed','completed','waiting_approval'] loop
  foreach artifact in array array[false,true] loop
   j:=zeus_kain_uppdrag_skapa_v2('zeus','matrix-166-'||st||'-'||artifact,'matrix-166','{}',1,3,100);
   select * into strict c from kain_claim(tok,'matrix-166',300);
   perform kain_kor(tok,c.id,'matrix-166',c.fence);
   perform kain_slutfor(tok,c.id,'matrix-166',c.fence,'failed',null,'unknown receipt',0,0,null);
   if st<>'failed' then update agent_tasks set status=st where id=c.task_id; end if;
   if artifact then
    update agent_tasks set cost_sek=0 where id=c.task_id;
    update kain_uppdrag set cost_sek=0 where id=c.id;
   end if;
   if not exists(select 1 from zeus_uppdrag_reservation where task_id=c.task_id and status='okand_kostnad') then
    raise exception '166 invalid pre166 matrix state %/%',st,artifact; end if;
   insert into kain166_state_matrix values(c.task_id,c.id,st,artifact);
  end loop;
 end loop;
end $$;
\ir ../../supabase/migrations/166_kain_unknown_cost_null.sql
\ir ../../supabase/migrations/166_kain_unknown_cost_null.sql

do $$ begin
 if exists(select 1 from kain166_security b join pg_proc p on p.oid=b.oid
  where (p.proacl,p.proowner,p.proconfig,p.prosecdef,p.provolatile)
    is distinct from (b.proacl,b.proowner,b.proconfig,b.prosecdef,b.provolatile)) then
  raise exception '166 changed existing RPC security properties';
 end if;
 if exists(select 1 from kain166_unchanged b where b.definition is distinct from pg_get_functiondef(b.oid)) then
  raise exception '166 overwrote accounting/governance';
 end if;
 if exists(select 1 from kain166_table_security b join pg_class c on c.oid=b.oid
  where (c.relacl,c.relowner,c.relrowsecurity) is distinct from (b.relacl,b.relowner,b.relrowsecurity)) then
  raise exception '166 changed table ACL/owner/RLS';
 end if;
 if exists(select 1 from pg_attribute a where a.attrelid='kain_uppdrag'::regclass and a.attname='cost_sek'
  and (a.attnotnull or a.atthasdef)) then raise exception '166 NULL/default contract failed'; end if;
end $$;
create function pg_temp.reject166(p_sql text,p_message text) returns void language plpgsql as $$
declare rejected boolean:=false;
begin
 begin execute p_sql;
 exception when others then
  if position(p_message in sqlerrm)=0 then raise; end if;
  rejected:=true;
 end;
 if not rejected then raise exception '166 expected rejection %: %',p_message,p_sql; end if;
end $$;
create temp table kain166_fixture(kind text,job uuid,task uuid,token uuid,fence bigint);
grant select on kain166_fixture to service_role,authenticated;
create temp table kain166_baseline as select zeus_budget_global_total() as exposure,zeus_manad_kostnad() as booked;

do $$
declare token uuid; st text; kind text; j jsonb; claimed kain_uppdrag;
begin
 insert into kain_tokens(name,token_sha256,workspace_ids,agent_profiles)
 select 'selftest-166',repeat('a',64),array[id],array['selftest-166'] from zeus_workspaces where slug='zeus'
 returning id into token;
 foreach st in array array['completed','failed'] loop
  foreach kind in array array['null','known','zero','invalid'] loop
   j:=zeus_kain_uppdrag_skapa_v2('zeus','selftest-166-'||st||'-'||kind,'selftest-166','{}',1,3,100);
   if (select cost_sek from kain_uppdrag where id=(j->>'id')::uuid) is not null then
    raise exception '166 new job default is not NULL'; end if;
   select * into strict claimed from kain_claim(token,'selftest-166',300);
   if claimed.id is distinct from (j->>'id')::uuid then raise exception '166 wrong fixture claimed'; end if;
   perform kain_kor(token,claimed.id,'selftest-166',claimed.fence);
   insert into kain166_fixture values(st||'-'||kind,claimed.id,claimed.task_id,token,claimed.fence);
  end loop;
 end loop;
end $$;

set local role service_role;
select set_config('request.jwt.claims','{"role":"service_role"}',true);
do $$
declare r record; bad numeric; st text;
begin
 for r in select * from kain166_fixture loop
  st:=split_part(r.kind,'-',1);
  if r.kind like '%-invalid' then
   foreach bad in array array[-1::numeric,'NaN'::numeric,'Infinity'::numeric,'-Infinity'::numeric] loop
    perform pg_temp.reject166(format('select kain_slutfor(%L,%L,%L,%s,%L,null,null,0,0,%L::numeric)',
      r.token,r.job,'selftest-166',r.fence,st,bad),'kostnaden måste vara ett ändligt belopp');
   end loop;
   if not exists(select 1 from kain_uppdrag where id=r.job and status='running' and cost_sek is null) then
    raise exception '166 invalid RPC partially wrote'; end if;
  else
   perform kain_framsteg(r.token,r.job,'selftest-166',r.fence,'{"type":"runner_spawned"}',null);
   perform kain_slutfor(r.token,r.job,'selftest-166',r.fence,st,'{"ok":true}','synthetic error',2,3,
     case when r.kind like '%-known' then 0.5 when r.kind like '%-zero' then 0 else null end);
   -- Terminal rows cannot be released with the same fence.
   perform pg_temp.reject166(format('select kain_frigor(%L,%L,%L,%s,%L,0)',
    r.token,r.job,'selftest-166',r.fence,'no release'),'uppdraget är redan');
  end if;
 end loop;
end $$;
reset role;
select set_config('request.jwt.claims','',true);

do $$
declare r record; j jsonb; before_exposure numeric; assignment text; token uuid;
begin
 for r in select * from kain166_fixture where kind not like '%-invalid' loop
  if (select count(*) from kain_uppdrag_events where uppdrag_id=r.job and event='framsteg'
       and data->>'type'='runner_spawned')<>1 then raise exception '166 spawn event count'; end if;
  if r.kind like '%-null' then
   if not exists(select 1 from kain_uppdrag k join agent_tasks a on a.id=k.task_id
     join zeus_uppdrag_reservation res on res.task_id=a.id where k.id=r.job
     and k.cost_sek is null and a.cost_sek is null and res.status='okand_kostnad' and res.belopp_sek=1
     and a.styrkontrakt_version='zeus-governance-v1' and a.styrkontrakt_sha256 is not null) then
    raise exception '166 NULL lost reservation/accounting/governance'; end if;
   before_exposure:=zeus_budget_global_total();
   foreach assignment in array array['status=''pending''','status=''claimed''','status=''running''',
      'status=''cancelled''','cost_sek=0'] loop
    perform pg_temp.reject166(format('update agent_tasks set %s where id=%L',assignment,r.task),
      'okänd kostnad måste stämmas av');
   end loop;
   if r.kind='failed-null' then
    perform set_config('request.jwt.claims','{"role":"authenticated","email":"tobias.carneteg@gmail.com"}',true);
    perform pg_temp.reject166(format('select zeus_felko_atgard(%L,%L)',r.task,'kor_igen'),'okänd kostnad måste stämmas av');
    perform pg_temp.reject166(format('select zeus_felko_atgard(%L,%L)',r.task,'avfarda'),'okänd kostnad måste stämmas av');
    perform set_config('request.jwt.claims','',true);
   end if;
   j:=zeus_kain_uppdrag_skapa_v2('zeus','selftest-166-'||r.kind,'selftest-166','{}',1,3,100);
   if j->>'id'<>r.job::text or not (j->>'duplicate')::boolean then raise exception '166 duplicate retried'; end if;
   perform zeus_kain_uppdrag_stoppa(r.job,'terminal NULL must stay terminal');
   if zeus_budget_global_total() is distinct from before_exposure then raise exception '166 NULL released exposure'; end if;
  else
   if not exists(select 1 from kain_uppdrag k join agent_tasks a on a.id=k.task_id
     join zeus_uppdrag_reservation res on res.task_id=a.id where k.id=r.job
     and k.cost_sek=case when r.kind like '%-zero' then 0 else 0.5 end
     and a.cost_sek=k.cost_sek and res.status='avraknad') then raise exception '166 known cost not booked'; end if;
  end if;
 end loop;
 -- The remaining running fixtures are the only claim candidates; make them
 -- ineligible before checking that terminal unknown work is never reclaimed.
 update kain_uppdrag set lease_until=now()+interval '1 hour' where id in
  (select job from kain166_fixture where kind like '%-invalid');
 select f.token into token from kain166_fixture f limit 1;
 if exists(select 1 from kain_claim(token,'selftest-166',300)) then raise exception '166 reclaimed terminal work'; end if;
 if zeus_budget_global_total() is distinct from (select exposure+5 from kain166_baseline) then
  raise exception '166 exposure must retain two NULL and two running reservations plus known cost'; end if;
 if zeus_manad_kostnad() is distinct from (select booked+1 from kain166_baseline) then
  raise exception '166 monetary booking mismatch'; end if;
end $$;

-- Real service_role can UPDATE tasks through its existing privileges; the
-- trigger, rather than a fixture-only ACL denial, must reject every state edge.
create temp table kain166_matrix_before as select zeus_budget_global_total() as exposure,zeus_manad_kostnad() as booked;
set local role service_role;
select set_config('request.jwt.claims','{"role":"service_role"}',true);
do $$ declare r record; target text; begin
 for r in select * from kain166_state_matrix loop
  foreach target in array array['pending','claimed','running','waiting_approval','completed','failed','cancelled','done_test'] loop
   if target=r.initial_status then
    update agent_tasks set status=target where id=r.task; -- identity update is harmless
   else
    perform pg_temp.reject166(format('update agent_tasks set status=%L where id=%L',target,r.task),
     'okänd kostnad måste stämmas av');
   end if;
  end loop;
  perform pg_temp.reject166(format('update agent_tasks set cost_sek=%s where id=%L',
    case when r.artifact_zero then 'null' else '0' end,r.task),'okänd kostnad måste stämmas av');
  if r.initial_status in ('failed','completed') then
   perform pg_temp.reject166(format($chain$do $step$ begin
    update agent_tasks set status='waiting_approval' where id=%L;
    update agent_tasks set status='cancelled' where id=%L;
   end; $step$ $chain$,r.task,r.task),'okänd kostnad måste stämmas av');
  end if;
 end loop;
end $$;
reset role;
select set_config('request.jwt.claims','',true);
do $$ begin
 if exists(select 1 from kain166_state_matrix f join agent_tasks a on a.id=f.task
   join zeus_uppdrag_reservation r on r.task_id=a.id where a.status<>f.initial_status
    or a.cost_sek is distinct from case when f.artifact_zero then 0::numeric else null::numeric end
    or r.status<>'okand_kostnad' or r.belopp_sek<>1)
  or zeus_budget_global_total() is distinct from (select exposure from kain166_matrix_before)
  or zeus_manad_kostnad() is distinct from (select booked from kain166_matrix_before) then
  raise exception '166 state bypass changed reservation, cost or exposure'; end if;
end $$;

-- Both legacy zeroes must survive166 verbatim, but never override unknown.
select set_config('request.jwt.claims','{"role":"authenticated","email":"tobias.carneteg@gmail.com"}',true);
do $$ declare r kain166_legacy; bad numeric; booked numeric; begin
 select * into strict r from kain166_legacy;
 if (select cost_sek from kain_uppdrag where id=r.job)<>0
   or (select cost_sek from agent_tasks where id=r.task)<>0 then
  raise exception '166 rewrote historical zeros'; end if;
 perform pg_temp.reject166(format('select zeus_felko_atgard(%L,''kor_igen'')',r.task),'okänd kostnad måste stämmas av');
 perform pg_temp.reject166(format('select zeus_felko_atgard(%L,''avfarda'')',r.task),'okänd kostnad måste stämmas av');
 perform pg_temp.reject166(format('update agent_tasks set status=''claimed'' where id=%L',r.task),'okänd kostnad måste stämmas av');
 perform pg_temp.reject166(format('select kain_frigor(%L,%L,''legacy-166'',%s,''no release'',0)',r.token,r.job,r.fence),'uppdraget är redan');
 if exists(select 1 from kain_claim(r.token,'legacy-166',300)) then raise exception '166 reclaimed historical unknown'; end if;
 foreach bad in array array[-1::numeric,'NaN'::numeric,'Infinity'::numeric,'-Infinity'::numeric,null::numeric] loop
  perform pg_temp.reject166(format('select zeus_uppdrag_reservation_avstam(%L,%L::numeric)',r.task,bad),'');
  if not exists(select 1 from zeus_uppdrag_reservation where task_id=r.task and status='okand_kostnad' and belopp_sek=1) then
   raise exception '166 historical bad settlement partially wrote'; end if;
 end loop;
 -- Positive explicit owner settlement must replace BOTH0 artifact accounting.
 booked:=zeus_manad_kostnad();
 perform zeus_uppdrag_reservation_avstam(r.task,0.25);
 if not exists(select 1 from zeus_uppdrag_reservation res join agent_tasks a on a.id=res.task_id
   where res.task_id=r.task and res.status='avraknad' and a.cost_sek=0.25)
   or zeus_manad_kostnad() is distinct from booked+0.25 then
  raise exception '166 historical positive owner settlement was not booked'; end if;
 perform zeus_felko_atgard(r.task,'avfarda');
 if not exists(select 1 from agent_tasks where id=r.task and status='cancelled' and cost_sek=0.25)
   or zeus_manad_kostnad() is distinct from booked+0.25 then
  raise exception '166 post-reconciliation action lost actual cost'; end if;
end $$;
select set_config('request.jwt.claims','',true);

-- Existing explicit owner reconciliation remains usable, but nonfinite
-- parameters must roll back both reservation and task atomically.
select set_config('request.jwt.claims','{"role":"authenticated","email":"tobias.carneteg@gmail.com"}',true);
do $$ declare t uuid := (select task from kain166_fixture where kind='completed-null'); bad numeric; begin
 foreach bad in array array[-1::numeric,'NaN'::numeric,'Infinity'::numeric,'-Infinity'::numeric,null::numeric] loop
  perform pg_temp.reject166(format('select zeus_uppdrag_reservation_avstam(%L,%L::numeric)',t,bad),'');
  if not exists(select 1 from zeus_uppdrag_reservation where task_id=t and status='okand_kostnad' and belopp_sek=1)
   or (select cost_sek from agent_tasks where id=t) is not null then
   raise exception '166 invalid owner settlement partially wrote'; end if;
 end loop;
 perform zeus_uppdrag_reservation_avstam(t,0.25);
 if not exists(select 1 from zeus_uppdrag_reservation r join agent_tasks a on a.id=r.task_id
   where r.task_id=t and r.status='avraknad' and a.cost_sek=0.25) then
  raise exception '166 verified owner settlement not booked'; end if;
end $$;
select set_config('request.jwt.claims','',true);

-- Real regression suites keep immutable163, nonresearch osaker164 and research146.
do $$ declare r record; role_name text; begin
 for r in select * from zeus_selftest_styrkontrakt() loop
  if r.ok is not true then raise exception '166 governance: % %',r.test,r.detalj; end if;
 end loop;
 for r in select * from zeus_selftest_larande_kontroll() loop
  if r.ok is not true then raise exception '166 accounting: % %',r.test,r.detalj; end if;
 end loop;
 foreach role_name in array array['anon','authenticated','service_role'] loop
  if has_function_privilege(role_name,'kain_unknown_task_guard_166()','execute')
    or has_function_privilege(role_name,'kain_reservation_cost_guard_166()','execute') then
   raise exception '166 exposed internal guard to %',role_name; end if;
 end loop;
 if has_function_privilege('anon','kain_slutfor(uuid,uuid,text,bigint,text,jsonb,text,integer,integer,numeric)','execute')
  or has_function_privilege('authenticated','kain_slutfor(uuid,uuid,text,bigint,text,jsonb,text,integer,integer,numeric)','execute')
  or not has_function_privilege('service_role','kain_slutfor(uuid,uuid,text,bigint,text,jsonb,text,integer,integer,numeric)','execute') then
  raise exception '166 kain_slutfor ACL mismatch'; end if;
end $$;
rollback;
