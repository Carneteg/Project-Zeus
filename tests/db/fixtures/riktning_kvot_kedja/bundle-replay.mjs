import assert from 'node:assert/strict';
import {PGlite} from '@electric-sql/pglite';
import {readFile} from 'node:fs/promises';
const socket=process.env.ZEUS_LOCAL_PG16_SOCKET;
let pgConfig, db;
if(socket){
  const database=process.env.ZEUS_LOCAL_PG16_DB;
  const port=Number(process.env.ZEUS_LOCAL_PG16_PORT||5432);
  if(!socket.startsWith('/') || !/^zeus_riktning_test_[a-z0-9_]+$/.test(database||'') || !Number.isInteger(port)) {
    throw Error('A local socket and a fresh disposable zeus_riktning_test_* database are mandatory');
  }
  pgConfig={host:socket,database,port,user:process.env.USER,connectionTimeoutMillis:1500,statement_timeout:5000};
  const {Client}=await import('pg');
  const pg=new Client(pgConfig);
  await pg.connect();
  const version=Number((await pg.query('show server_version_num')).rows[0].server_version_num);
  if(Math.floor(version/10000)!==16 || (await pg.query("select count(*)::int v from pg_tables where schemaname='public'")).rows[0].v!==0){
    await pg.end();throw Error('Use an empty local PostgreSQL 16 test database');
  }
  db={query:(...args)=>pg.query(...args),exec:(sql)=>pg.query(sql),close:()=>pg.end()};
}else{db=new PGlite();}
const v=async(q,args=[]) => (await db.query(q,args)).rows[0].v;
const id=x=>'00000000-0000-4000-8000-'+String(x).padStart(12,'0');
const [p,b,t,w,f]=[1,2,3,4,5].map(id);
await db.exec(`
do $$begin
  if not exists(select 1 from pg_roles where rolname='anon') then create role anon; end if;
  if not exists(select 1 from pg_roles where rolname='authenticated') then create role authenticated; end if;
  if not exists(select 1 from pg_roles where rolname='service_role') then create role service_role; end if;
end$$;
create table board_projects(id uuid,status text,phase text,created_at timestamptz default now());
create table zeus_byggplaner(id uuid,project_id uuid,status text);
create table zeus_projektmandat(project_id uuid,budget_bygge_sek numeric);
create table zeus_projekt_forstaelse(project_id uuid);
create table zeus_projektbyggen(project_id uuid);
create table zeus_arende(status text,kalla text,signatur text,project_id uuid,task_id uuid,underlag jsonb,skapad_at timestamptz,stangd_at timestamptz,uppdaterad_at timestamptz,utfall text);
create table agent_tasks(id uuid,goal text,status text,created_at timestamptz default now(),workspace_id uuid,i_felko boolean default true,felko_at timestamptz default now(),budget_sek numeric default 30);
create table agent_events(task_id uuid,event_type text,data jsonb,created_at timestamptz default now());
create table zeus_workspaces(id uuid,slug text);
create table zeus_overstyrningar(id bigint,project_id uuid,kontroll text,kalla text,fran jsonb,till jsonb,ersatt_av bigint,skapad_at timestamptz default now());
create table flags(k text primary key,v jsonb);
create table queue_spy(project_id uuid);
create function zeus_installning(text) returns jsonb language sql stable as $$select v from flags where k=$1$$;
create function zeus_nasta_plan_hinder(uuid) returns text language sql stable as $$select 'vantar: en plan väntar på ja eller byggs' where exists(select 1 from zeus_byggplaner b where project_id=$1 and status='godkand')$$;
create function zeus_startklar_332(uuid) returns boolean language sql stable as $$select true$$;
create function zeus_projekt_pausar(uuid) returns boolean language sql stable as $$select false$$;
create function zeus_byggplan_kvar(uuid) returns numeric language sql stable as $$select (v #>> '{}')::numeric from flags where k='kvar'$$;
create function zeus_projekt_atagande_400(uuid) returns numeric language sql stable as $$select 470::numeric$$;
create function zeus_projekt_budget_400(uuid) returns numeric language sql stable as $$select (v #>> '{}')::numeric from flags where k='budget400'$$;
create function zeus_plan_formatfel_356(uuid) returns boolean language sql stable as $$select true$$;
create function zeus_plan_omforsok_356(uuid) returns jsonb language sql stable as $$select v from flags where k='409'$$;
create function zeus_plan_arende_356(uuid,jsonb,uuid) returns void language sql as $$select$$;
create function zeus_plan_arenden_409() returns void language sql as $$select$$;
create function zeus_plan_fel_356(uuid,text,text,text) returns void language plpgsql as $$begin raise exception 'Unexpected failure in cron: %',$4; end$$;
create function zeus_nasta_plan_lagg(uuid,text) returns uuid language sql as $$insert into queue_spy values($1) returning project_id$$;
insert into flags values ('bygge.planera_auto','true'),('nodstopp','false'),('kvar','500'),('budget400','500');
`);
for(const file of ['zeus_byggplan_planera.sql','candidate.sql'])await db.exec(await readFile(file,'utf8'));
await db.query("insert into board_projects(id,status,phase) values($1,'aktiv','Bygge'),($2,'aktiv','Bygge')",[p,f]);
await db.query("insert into zeus_byggplaner values($1,$2,'godkand')",[b,p]);
await db.query("insert into zeus_projektmandat values($1,500)",[p]);
await db.query("insert into zeus_workspaces values($1,'zeus')",[w]);
await db.query("insert into agent_tasks(id,goal,status,workspace_id) values($1,'[TEXTLÄGE] [BYGGPLAN '||$2::text||'] Ägarens riktning','failed',$3)",[t,p,w]);
await db.query("insert into zeus_overstyrningar(id,project_id,kontroll,kalla,fran,till) values(1,$1,'riktning','byggplan',$2,$3)",[p,{plan_id:b},{uppdrag:t}]);
await db.query("insert into agent_events(task_id,event_type,data) values($1,'byggplan_planering',$2)",[t,{via:'riktning',project_id:p,overstyrning:1}]);
const q409={senaste_task:t,nasta_provning:'2000-01-01T00:00:00Z',tillats:true,nekad:true,stopp:'kvot'};
await db.query("insert into flags values('409',$1)",[q409]);
assert.equal(await v('select zeus_byggplan_planera() v'),null);
assert.equal(await v('select count(*)::int v from queue_spy'),0);
console.log('PASS baseline: actual installed hourly planner drops due technical correction with existing approved plan.');
const c=(project=p)=>v('select zeus_riktning_kvot_kandidat($1) v',[project]);
assert.equal(await c(),t);
assert.equal(await c(f),null);
for(const [sql,undo] of [
 ["update flags set v='true' where k='nodstopp'","update flags set v='false' where k='nodstopp'"],
 ["update flags set v='29.99' where k='kvar'","update flags set v='500' where k='kvar'"],
 ["update flags set v='499.99' where k='budget400'","update flags set v='500' where k='budget400'"],
 ["update board_projects set phase='Pausat'","update board_projects set phase='Bygge'"],
 ["update agent_tasks set status='pending'","update agent_tasks set status='failed'"],
 ["update zeus_overstyrningar set ersatt_av=2","update zeus_overstyrningar set ersatt_av=null"],
 ["update zeus_byggplaner set status='sparrad'","update zeus_byggplaner set status='godkand'"],
 ["update flags set v=jsonb_set(v,'{stopp}',to_jsonb('policy'::text)) where k='409'","update flags set v=jsonb_set(v,'{stopp}',to_jsonb('kvot'::text)) where k='409'"],
 ["update flags set v=jsonb_set(v,'{nasta_provning}',to_jsonb('2100-01-01T00:00:00Z'::text)) where k='409'","update flags set v=jsonb_set(v,'{nasta_provning}',to_jsonb('2000-01-01T00:00:00Z'::text)) where k='409'"],
 ["update agent_events set data=jsonb_set(data,'{overstyrning}','2')","update agent_events set data=jsonb_set(data,'{overstyrning}','1')"]
]){await db.exec(sql);assert.equal(await c(),null,sql);await db.exec(undo);assert.equal(await c(),t,undo);}
await db.query("insert into agent_events(task_id,event_type) values($1,'riktning_kvot_omtag')",[t]);assert.equal(await c(),null);
console.log('PASS candidate: one existing task ID, cross-project and 11 guard/duplicate negatives; original cron untouched.');

// Reset duplicate fixture. The rest is an isolated transaction/worker replay; no live RPC, CI or provider.
await db.exec(`
delete from agent_events where event_type='riktning_kvot_omtag';
alter table agent_tasks add column projekt_id uuid, add column nasta_forsok_at timestamptz, add column rad_roll text, add column rad_id uuid, add column vantar_pa uuid, add column source text, add column bygg_godkannande_id uuid, add column forsok int default 0;
alter table agent_tasks add column claimed_by uuid, add column claimed_at timestamptz, add column started_at timestamptz, add column completed_at timestamptz, add column cost_sek numeric default 1.08, add column tokens_in int default 24, add column tokens_out int default 9, add column tidigare_kostnad_sek numeric, add column tidigare_tokens_in int, add column tidigare_tokens_out int;
create function zeus_moln_hinder() returns text language sql stable as $$select v #>> '{}' from flags where k='moln_hinder'$$;
alter table zeus_workspaces add column status text default 'aktiv';
create table agent_workers(id uuid default gen_random_uuid(),name text,enabled boolean);
insert into agent_workers(name,enabled) values ('zeus-cloud',true);
create table zeus_moln_korningar(task_id uuid,forsok int,orsak text,begard_at timestamptz);
create function zeus_parkerat_klart(uuid) returns boolean language sql stable as $$select false$$;
create function zeus_rad_domaren_vantar(uuid) returns boolean language sql stable as $$select false$$;
create function zeus_rad_board_vantar(uuid) returns boolean language sql stable as $$select false$$;
create function zeus_uppdrag_vantar(uuid) returns boolean language sql stable as $$select false$$;
create function zeus_uppdrag_formaga_saknas(text,boolean,uuid) returns boolean language sql stable as $$select false$$;
create function zeus_moln_omforsokbar(text) returns boolean language sql stable as $$select false$$;
create table runs(task_id uuid unique,status text,run_id uuid unique default gen_random_uuid());
create table fixture_order(project_id uuid, part int, rev text, closed boolean default false, unique(project_id,part));
create function fixture_dispatch() returns trigger language plpgsql as $$
begin
  if new.status='pending' and old.status='failed' and zeus_moln_nasta_uppdrag()=new.id then
    insert into runs(task_id,status) values(new.id,'begard') on conflict do nothing;
  end if;
  return new;
end $$;
create trigger fixture_dispatch after update of status on agent_tasks for each row execute function fixture_dispatch();
`);
await db.exec(await readFile('zeus_moln_nasta_uppdrag.sql','utf8'));
await db.query("insert into zeus_moln_korningar values($1,0,'ingen_modell',now()-interval '2 hours')",[t]);
// An unsafe implementation would requeue without recording the epoch before the pending trigger.
await db.query("update agent_tasks set status='pending',i_felko=false where id=$1",[t]);
assert.equal(await v('select zeus_moln_nasta_uppdrag() v'),null);
assert.equal(await v('select count(*)::int v from runs'),0);
await db.query("update agent_tasks set status='failed',i_felko=true where id=$1",[t]);
await db.exec(await readFile('queue-candidate.sql','utf8'));
await db.exec(await readFile('integrated-cron.sql','utf8'));
for(const rol of ['anon','authenticated','service_role']){
  assert.equal(await v("select has_function_privilege($1,'public.zeus_riktning_kvot_kopa()','execute') v",[rol]),false);
  assert.equal(await v("select has_function_privilege($1,'public.zeus_riktning_kvot_kandidat(uuid)','execute') v",[rol]),false);
}

const cron=()=>v('select zeus_byggplan_planera() v');
await db.exec(`insert into flags values('moln_hinder','"starter_uteblir"')`);
assert.equal(await cron(),null);
assert.equal(await v('select count(*)::int v from runs'),0);
await db.exec("delete from flags where k='moln_hinder'");
assert.equal(await cron(),t);
assert.equal(await cron(),null);
assert.equal(Number(await v("select tidigare_kostnad_sek v from agent_tasks")),1.08);
assert.equal(await v("select tidigare_tokens_in v from agent_tasks"),24);
assert.equal(await v('select count(*)::int v from runs'),1);
assert.equal(await v('select count(*)::int v from agent_tasks'),1);
assert.equal(await v('select status v from runs'),'begard');
assert.equal(await v('select count(*)::int v from fixture_order'),0);
console.log('PASS queue: installed cloud selector rejects stale epoch; candidate replay queues same task once, not a worker start.');
// Simulated workers explicitly supply credential-free test results.
assert.equal(await v("select count(*)::int v from runs where status='startad'"),0);
const built='1'.repeat(40), stale='2'.repeat(40);
await db.query("insert into fixture_order(project_id,part,rev) values($1,4,$2)",[p,built]);
const receipt=async(project,rev,criteriaPassed)=>await db.query("update fixture_order set closed=true where project_id=$1 and part=4 and not closed and rev=$2 and $3::boolean and exists(select 1 from runs where task_id=$4 and status='startad') returning part",[project,rev,criteriaPassed,t]);
assert.equal((await receipt(p,built,true)).rows.length,0); // convincing receipt, but no matching claim
await db.query("update runs set status='startad' where task_id=$1 and status='begard'",[t]);
await db.query("update agent_tasks set status='running' where id=$1",[t]);
assert.equal((await receipt(f,built,true)).rows.length,0);
assert.equal((await receipt(p,stale,true)).rows.length,0);
assert.equal((await receipt(p,built,false)).rows.length,0);
assert.equal(await v('select closed v from fixture_order'),false);
assert.equal((await receipt(p,built,true)).rows.length,1);
assert.equal(await v('select closed v from fixture_order'),true);
assert.equal((await receipt(p,built,true)).rows.length,0);
console.log('PASS simulated end: delayed start, wrong project/version and failed check do not complete; exact positive receipt closes part 4.');

// Phase 1: a fresh 409 episode on the same task after normal worker start.
await db.query("update agent_tasks set status='failed',i_felko=true,felko_at=now()+interval '1 second' where id=$1",[t]);
await db.exec("delete from runs");
assert.equal(await cron(),null);
assert.equal(await v("select count(*)::int v from runs"),0);
console.log('REPRO 1: new 409-eligible quota episode is silently blocked by the first episode receipt.');
// Isolate the reserve rule with no preceding candidate retry marker.
await db.exec("delete from agent_events where event_type='riktning_kvot_omtag'");
await db.query("update flags set v=$1 where k='409'",[{...q409,reserv:'fixture/verified',nasta_provning:'2100-01-01T00:00:00Z'}]);
assert.equal(await c(),null);
console.log('REPRO 2: 409 explicitly allows verified reserve now; candidate nevertheless forces wait until reset.');

// Load the new implementation only after recording the original negative reproduction.
await db.exec(await readFile('candidate-v2.sql','utf8'));
await db.query("update flags set v=$1 where k='409'",[{...q409,max:3,reserv:'fixture/verified',nasta_provning:'2100-01-01T00:00:00Z'}]);
assert.equal(await c(),t);
assert.equal(await cron(),t);
assert.equal(await v("select count(*)::int v from runs"),1);
assert.equal(await cron(),null);
console.log('PASS v2: a role-verified reserve can resume before the quota reset, once.');
await db.query("update agent_tasks set status='failed',i_felko=true,felko_at=now()+interval '1 second' where id=$1",[t]);
await db.exec("delete from runs");
assert.equal(await cron(),t);
assert.equal(await v("select count(*)::int v from runs"),1);
await db.query("update agent_tasks set status='failed',i_felko=true,felko_at=now()+interval '2 seconds' where id=$1",[t]);
await db.exec("delete from runs");
assert.equal(await cron(),null);
assert.equal(await v("select count(*)::int v from runs"),0);
console.log('PASS v2: different failure episode can retry, duplicate cannot; two automated retries max per project in 24h.');

// Same-session ordered replay of both lock winners. True two-session case is a separate PG16 gate.
await db.exec(`
alter table zeus_overstyrningar alter column id set not null;
alter table zeus_overstyrningar alter column id add generated by default as identity (start with 100);
alter table zeus_byggplaner add column version int default 2, add column delar jsonb default '[]', add column total_sek numeric default 30;
alter table agent_tasks alter column id set default gen_random_uuid();
alter table agent_tasks alter column status set default 'pending';
create function is_admin() returns boolean language sql stable as $$ select coalesce((select (v #>> '{}')::boolean from flags where k='owner'),false) $$;
create function zeus_overstyrning_orsak(text) returns text language sql stable as $$select $1$$;
create function zeus_byggplan_planeringsmal(uuid) returns text language sql stable as $$select '[TEXTLÄGE] [BYGGPLAN ' || $1 || '] fixture direction'$$;
create function zeus_overstyrning_logga(uuid,text,text,text,uuid,jsonb,jsonb,text,jsonb) returns bigint language sql
as $$insert into zeus_overstyrningar(project_id,kontroll,kalla,fran,till) values ($1,$2,$3,$6,$7) returning id$$;
insert into flags values('owner','false');
delete from agent_events where event_type='riktning_kvot_omtag';
`);
await db.exec(await readFile('direction-candidate.sql','utf8'));
await db.query("update flags set v=$1 where k='409'",[{...q409,max:3}]);
const direct=()=>v("select zeus_riktning_korrigera($1,'Ny testinriktning, inte externa data') v",[p]);
await assert.rejects(direct,/bara ägaren/);
await db.exec("update flags set v='true' where k='owner'");
assert.equal(await cron(),t);
await assert.rejects(direct,/pågår redan/);
assert.equal(await v("select count(*)::int v from agent_tasks"),1);
console.log('PASS ordered retry first: a second direction cannot enqueue while the first is active; admin gate intact.');
await db.query("update agent_tasks set status='failed',i_felko=true,felko_at=now()+interval '3 seconds' where id=$1",[t]);
await db.exec("delete from runs");
const direction=await direct();
assert.notEqual(direction.uppdrag,t);
assert.equal(await c(),null);
assert.equal(await cron(),null);
assert.equal(await v("select count(*)::int v from agent_tasks where status='pending'"),1);
console.log('PASS ordered direction first: stale automatic retry is not queued after a newer direction.');

if(pgConfig){
  const {Client}=await import('pg');
  const second=new Client(pgConfig);
  await second.connect();
  const sv=async(sql,args=[])=>(await second.query(sql,args)).rows[0].v;
  const otherCron=()=>sv('select zeus_byggplan_planera() v');
  const otherDirect=()=>sv("select zeus_riktning_korrigera($1,'Ny riktning i ett samtidigt prov') v",[p]);
  const reset=async()=>{
    await db.query("delete from zeus_overstyrningar where id>1");
    await db.query("delete from agent_tasks where id<>$1",[t]);
    await db.query("update agent_tasks set status='failed',i_felko=true,felko_at=now() where id=$1",[t]);
    await db.query("delete from agent_events where event_type in ('riktning_kvot_omtag','felko_kor_igen') or task_id<>$1",[t]);
    await db.exec("delete from runs");
  };
  try{
    await reset();
    // Owner commits on the first connection only after cron has had a chance to act.
    await db.exec("begin");
    const owner=await direct();
    assert.notEqual(owner.uppdrag,t);
    assert.equal(await otherCron(),null); // must SKIP LOCKED, not time out
    await db.exec("commit");
    assert.equal(await otherCron(),null);
    assert.equal(await v("select count(*)::int v from agent_tasks where status='pending'"),1);
    console.log('PASS PG16 two sessions: owner lock wins; cron neither waits nor queues old task.');
    await reset();
    await db.exec("begin");
    assert.equal(await cron(),t);
    const pid=(await second.query('select pg_backend_pid() pid')).rows[0].pid;
    let done=false;
    const pending=otherDirect().then(result=>({result}),error=>({error})).finally(()=>{done=true;});
    let waited=false;
    for(let i=0;i<80;i++){
      if(done)break;
      if(await v("select pg_blocking_pids($1) @> array[pg_backend_pid()] v",[pid])){waited=true;break;}
      await new Promise(resolve=>setTimeout(resolve,25));
    }
    await db.exec("commit");
    const got=await pending;
    assert.equal(waited,true,'owner transaction must genuinely wait on cron/project row');
    assert.match(got.error?.message||'',/pågår redan/);
    assert.equal(await v("select count(*)::int v from agent_tasks where status='pending'"),1);
    console.log('PASS PG16 two sessions: cron lock wins; owner waits and sees existing pending task.');
  }finally{
    await db.exec('rollback').catch(()=>undefined);
    await second.end();
  }
}else{
  console.log('SKIP PG16 two sessions: no disposable local PostgreSQL socket configured.');
}
await db.exec(await readFile('rollback-v3.sql','utf8'));
assert.equal(await v("select to_regprocedure('public.zeus_riktning_kvot_kopa()')::text v"),null);
assert.equal(await cron(),null);
console.log('PASS rollback: restores ordinary cron and removes internal helper.');
await db.exec(await readFile('zeus_plan_omforsok_356.sql','utf8'));
await db.exec(await readFile('migration-review.sql','utf8'));
assert.notEqual(await v("select to_regprocedure('public.zeus_riktning_kvot_kopa()')::text v"),null);
await db.exec(await readFile('rollback-review.sql','utf8'));
assert.equal(await v("select to_regprocedure('public.zeus_riktning_kvot_kopa()')::text v"),null);
assert.equal(await v("select md5(pg_get_functiondef('public.zeus_byggplan_planera()'::regprocedure)) v"),'53b6561d56b6155df1ec24c6b43f94dd');
assert.equal(await v("select md5(pg_get_functiondef('public.zeus_riktning_korrigera(uuid,text)'::regprocedure)) v"),'5852e2e962ec595bbaa9f5d78572e21b');
const badGuard=(await readFile('migration-review.sql','utf8')).replace('53b6561d56b6155df1ec24c6b43f94dd','00000000000000000000000000000000');
await assert.rejects(async()=>db.exec(badGuard),/källversionen/);
assert.equal(await v("select to_regprocedure('public.zeus_riktning_kvot_kopa()')::text v"),null);
console.log('PASS bundle: four exact source identities, successful apply/rollback, mismatch fails closed.');
await db.close();
