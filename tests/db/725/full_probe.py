"""Exercise 725 against the full local migrations, without replacing app functions.

Supabase auth/vault/cron remain the normal local CI stubs. No HTTP identity
or live dispatch is tested. Every scenario rolls back its data and DDL.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess

p = argparse.ArgumentParser()
p.add_argument('--psql', type=Path, required=True)
p.add_argument('--socket', type=Path, required=True)
p.add_argument('--port', required=True)
p.add_argument('--database', default='zeus_selftest725')
p.add_argument('--output', type=Path, required=True)
a = p.parse_args()
if not a.socket.is_absolute() or not a.socket.is_dir() or not a.database.startswith('zeus_selftest'):
    p.error('requires an absolute local socket and a disposable zeus_selftest database')
repo = Path(__file__).resolve().parents[3]
candidate = repo/'docs/reviews/725-textlage-2026-11-13/candidate'
install, rollback = [(candidate/name).read_text() for name in ('install.sql', 'rollback.sql')]
env = {k: v for k, v in os.environ.items() if not k.startswith('PG')}
env.update(PGHOST=str(a.socket), PGPORT=a.port, PGUSER='postgres', PGDATABASE=a.database)
report = {'scope': 'full local migrations, standard Supabase stubs; no live auth or dispatch',
          'candidate_sha256': {n: hashlib.sha256((candidate/n).read_bytes()).hexdigest()
                               for n in ('install.sql', 'rollback.sql')}, 'checks': []}

def run(q):
    r = subprocess.run([str(a.psql.resolve()), '-XAtq', '-v', 'ON_ERROR_STOP=1'],
                       input=q, text=True, capture_output=True, env=env, timeout=60)
    if r.returncode:
        raise RuntimeError(r.stderr)
    return r.stdout.strip()

def check(name, q):
    value = run(q)
    report['checks'].append({'name': name, 'ok': True, 'proof': json.loads(value.splitlines()[-1])})
    print('PASS', name, flush=True)

setup = """
begin;
do $$ begin
 if current_database() not like 'zeus_selftest%' or current_setting('listen_addresses')<>''
    or current_setting('zeus.moln_dispatch_av',true) is distinct from '1' then
  raise exception 'requires isolated local replay with dispatch disabled'; end if;
end $$;
set local request.jwt.claims='';
create temp table proof725(name text primary key);
grant select,insert on proof725 to authenticated;
create function pg_temp.check725(n text, result boolean) returns void language plpgsql as $$
begin if result is not true then raise exception '725 full: %',n; end if;
 insert into proof725 values(n); end $$;
create temp table catalog725 as select
 (select md5(prosrc) from pg_proc where oid='zeus_felko_atgard(uuid,text)'::regprocedure) as rpc,
 (select proacl::text from pg_proc where oid='zeus_felko_atgard(uuid,text)'::regprocedure) as acl,
 md5(pg_get_viewdef('zeus_handelselogg'::regclass,true)) as view,
 (select jsonb_build_array(relowner,relacl::text,reloptions) from pg_class
   where oid='zeus_handelselogg'::regclass) as view_metadata;
update agent_workers set enabled=false;
insert into agent_workers(name,enabled,capabilities) values('zeus-cloud',true,array['board','cloud'])
 on conflict(name) do update set enabled=true,capabilities=excluded.capabilities;
update zeus_workspaces set status='aktiv' where slug='zeus';
update zeus_installningar set varde='true' where nyckel in ('exekverare.molnet','exekverare.via_vaxel');
update zeus_installningar set varde='false' where nyckel='nodstopp';
update zeus_installningar set varde='5000' where nyckel='budget.manadstak_totalt_sek';
insert into agent_tasks(id,goal,status,workspace_id,i_felko,forsok,cost_sek,tokens_in,tokens_out,
 felko_orsak,created_at) values('00000000-0000-4000-8000-000000000725',
 '[TEXTLÄGE] isolated full725','failed',(select id from zeus_workspaces where slug='zeus'),
 true,1,1.23,7,8,'previous failure','2000-01-01');
select set_config('zeus.moln_korning_fn','1',true);
insert into zeus_moln_korningar(id,task_id,forsok,begard_at)
 values('00000000-0000-4000-8000-000000000726','00000000-0000-4000-8000-000000000725',0,now()-interval '1 day');
update zeus_moln_korningar set status='startad',github_run_id=725,startad_at=now()-interval '1 day'
 where id='00000000-0000-4000-8000-000000000726';
update zeus_moln_korningar set status='misslyckad',klar_at=now()-interval '1 day',orsak='runtime_fel'
 where id='00000000-0000-4000-8000-000000000726';
select set_config('zeus.moln_korning_fn','',true);
"""
owner = """
set local request.jwt.claims='{"role":"authenticated","email":"tobias.carneteg@gmail.com"}';
set local role authenticated;
select zeus_felko_atgard('00000000-0000-4000-8000-000000000725','kor_igen');
reset role;
"""
common = """
select pg_temp.check725('pending and leaves error queue',
 exists(select 1 from agent_tasks where id='00000000-0000-4000-8000-000000000725'
 and status='pending' and not i_felko and forsok=0));
select pg_temp.check725('previous cost and token history retained',
 exists(select 1 from agent_tasks where id='00000000-0000-4000-8000-000000000725'
 and tidigare_kostnad_sek=1.23 and tidigare_tokens_in=7 and tidigare_tokens_out=8
 and cost_sek=1.23 and tokens_in=7 and tokens_out=8));
select pg_temp.check725('one retry epoch',
 (select count(*) from agent_events where task_id='00000000-0000-4000-8000-000000000725'
 and event_type='felko_kor_igen')=1);
select pg_temp.check725('RPC ACL preserved',(select proacl::text from pg_proc
 where oid='zeus_felko_atgard(uuid,text)'::regprocedure) is not distinct from (select acl from catalog725));
select pg_temp.check725('view ACL owner and invoker preserved',
 (select jsonb_build_array(relowner,relacl::text,reloptions) from pg_class
 where oid='zeus_handelselogg'::regclass)=(select view_metadata from catalog725));
"""
finish = "select jsonb_build_object('assertions',(select jsonb_agg(name order by name) from proof725)); rollback;"

try:
    check('original ordering bug in full schema', setup+owner+common+"""
select pg_temp.check725('no immediate request',not exists(select 1 from zeus_moln_korningar
 where task_id='00000000-0000-4000-8000-000000000725' and status='begard'));
select pg_temp.check725('eligible after trigger returned',
 zeus_moln_nasta_uppdrag()='00000000-0000-4000-8000-000000000725'::uuid);
"""+finish)
    gates = {
        'success': '',
        'molnet_av': "update zeus_installningar set varde='false' where nyckel='exekverare.molnet';",
        'vaxeln_av': "update zeus_installningar set varde='false' where nyckel='exekverare.via_vaxel';",
        'nodstopp': "update zeus_installningar set varde='true' where nyckel='nodstopp';",
        'molnexekveraren_avstangd': "update agent_workers set enabled=false where name='zeus-cloud';",
        'annan_exekverare_pa': "insert into agent_workers(name,enabled) values('other725',true);",
        'korning_pagar': """insert into agent_tasks(id,goal,status,workspace_id)
          values('00000000-0000-4000-8000-000000000727','[TEXTLÄGE] another725','failed',
            (select id from zeus_workspaces where slug='zeus'));
          select set_config('zeus.moln_korning_fn','1',true);
          insert into zeus_moln_korningar(task_id,forsok)
          values('00000000-0000-4000-8000-000000000727',0);
          select set_config('zeus.moln_korning_fn','',true);""",
        'manadstak': "update zeus_installningar set varde='0' where nyckel='budget.manadstak_totalt_sek';",
        'uppdrag_ej_valt': "update zeus_workspaces set status='pausad' where slug='zeus';",
    }
    for reason, gate in gates.items():
        wanted = 1 if reason=='success' else 0
        assertions = f"""
select pg_temp.check725('expected own request count',
 (select count(*) from zeus_moln_korningar where task_id='00000000-0000-4000-8000-000000000725'
 and status='begard')={wanted});
select pg_temp.check725('no real dispatch',not exists(select 1 from zeus_moln_korningar where dispatchad_at is not null));
"""
        if wanted:
            assertions += """
select pg_temp.check725('request event created',exists(select 1 from agent_events
 where task_id='00000000-0000-4000-8000-000000000725' and event_type='moln_begard'));
set local role authenticated;
select pg_temp.check725('owner RLS stream shows request',exists(select 1 from zeus_handelselogg
 where rubrik='Molnkörning begärd'));
reset role;
"""
        else:
            assertions += f"""
select pg_temp.check725('task linked reason',exists(select 1 from agent_events
 where task_id='00000000-0000-4000-8000-000000000725' and event_type='moln_begaran_nekad'
 and data->>'orsak'='{reason}'));
"""
        check('candidate '+reason, setup+install+gate+owner+common+assertions+finish)
    check('project event scope and fixed failure labels', setup+install+(repo/'tests/db/725/view_events.sql').read_text()+finish)
    check('candidate idempotence and exact rollback', setup+install+install+rollback+"""
select pg_temp.check725('new request index removed',to_regclass('agent_events_moln_begaran_310') is null);
select pg_temp.check725('new acceptance function removed',to_regprocedure('zeus_selftest_felko_omtagning_725()') is null);
select pg_temp.check725('original RPC restored',(select md5(prosrc) from pg_proc
 where oid='zeus_felko_atgard(uuid,text)'::regprocedure)=(select rpc from catalog725));
select pg_temp.check725('original view restored',md5(pg_get_viewdef('zeus_handelselogg'::regclass,true))=(select view from catalog725));
"""+finish)
    check('real owner guard denies nonowner', setup+install+"""
set local request.jwt.claims='{"role":"authenticated","email":"outsider@example.invalid"}';
set local role authenticated;
do $$ begin
 begin
 perform zeus_felko_atgard('00000000-0000-4000-8000-000000000725','kor_igen');
 raise exception 'unexpected success';
 exception when others then
 if sqlerrm not like '%bara ägaren%' then raise; end if;
 end;
end $$;
reset role;
select pg_temp.check725('no epoch from denied call',not exists(select 1 from agent_events
 where event_type='felko_kor_igen'));
set local role authenticated;
select pg_temp.check725('nonowner RLS cannot see events',not exists(select 1 from zeus_handelselogg));
reset role;
"""+finish)
    report['result'] = 'passed'
except BaseException as e:
    report['error'] = str(e)
    raise
finally:
    a.output.parent.mkdir(parents=True, exist_ok=True)
    a.output.write_text(json.dumps(report, ensure_ascii=False, indent=2)+'\n')
