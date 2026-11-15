"""Measure the owner event-log query with real PostgreSQL plans, no network.

Synthetic rows and index creation are rolled back. Does not force planner flags.
"""
from pathlib import Path
import argparse,ast,json,os,subprocess
parser=argparse.ArgumentParser()
parser.add_argument('--psql',type=Path,required=True)
parser.add_argument('--socket',type=Path,required=True)
parser.add_argument('--port',required=True)
parser.add_argument('--database',default='zeus_selftest725')
parser.add_argument('--output',type=Path,required=True)
a=parser.parse_args()
if not a.socket.is_absolute() or not a.socket.is_dir() or not a.database.startswith('zeus_selftest'):
 parser.error('requires a disposable local zeus_selftest database and absolute socket')
r=Path(__file__).resolve().parents[3];ns={}
for n in ast.parse((r/'tests/db/725/full_probe.py').read_text()).body:
 if isinstance(n,ast.Assign) and any(isinstance(t,ast.Name) and t.id=='setup' for t in n.targets):ns['setup']=ast.literal_eval(n.value)
query="select * from zeus_handelselogg order by tid desc limit 20"
step=lambda name: "do $plan725$ declare p jsonb;begin execute 'explain (analyze,buffers,format json) "+query+"' into p;insert into plan725 values('"+name+"',p);end $plan725$;"
s=ns['setup']+(r/'supabase/migrations/310_felko_textlage_omtagning.sql').read_text()+"""
drop index if exists agent_events_moln_begaran_310;
insert into agent_events(event_type,data,created_at)
 select 'noise310','{}',now()-interval '10 days'+g*interval '1 second' from generate_series(1,200000)g;
insert into agent_events(task_id,event_type,data,created_at)
 select '00000000-0000-4000-8000-000000000725','moln_begard','{}',now()-g*interval '1 second' from generate_series(1,100)g;
analyze agent_events;
create temp table plan725(phase text,plan jsonb);
grant select,insert on plan725 to authenticated;
set local request.jwt.claims='{"role":"authenticated","email":"tobias.carneteg@gmail.com"}';
set local role authenticated;
"""+step('before')+"""
reset role;
create index agent_events_moln_begaran_310 on agent_events(created_at desc)
 where task_id is not null and event_type in ('moln_begard','moln_begaran_nekad','moln_begaran_fel');
analyze agent_events;
set local role authenticated;
"""+step('after')+"""
reset role;
select jsonb_agg(jsonb_build_object('phase',phase,'plan',plan)order by phase) from plan725;
rollback;
"""
e={k:v for k,v in os.environ.items() if not k.startswith('PG')};e.update(PGHOST=str(a.socket),PGPORT=a.port,PGUSER='postgres',PGDATABASE=a.database)
p=subprocess.run([str(a.psql.resolve()),'-XAtq','-v','ON_ERROR_STOP=1'],input=s,text=True,capture_output=True,env=e,timeout=120)
if p.returncode:raise RuntimeError(p.stderr)
plans=json.loads(next(x for x in p.stdout.splitlines() if x.startswith('[{')))
def nodes(p):
 yield p
 for child in p.get('Plans',[]):yield from nodes(child)
summary=[]
for v in plans:
 root=v['plan'][0];events=[n for n in nodes(root['Plan']) if n.get('Relation Name')=='agent_events']
 summary.append({'phase':v['phase'],'ms':root['Execution Time'],'event_nodes':[{k:n.get(k) for k in ['Node Type','Index Name','Actual Rows','Rows Removed by Filter','Shared Hit Blocks','Shared Read Blocks']} for n in events]})
assert any(n.get('Index Name')=='agent_events_moln_begaran_310' for v in plans if v['phase']=='after' for n in nodes(v['plan'][0]['Plan']))
a.output.parent.mkdir(parents=True,exist_ok=True)
a.output.write_text(json.dumps({'noise_events':200000,'matching_events':100,'query':query,'role':'authenticated, SQL owner claims','summary':summary,'plans':plans},ensure_ascii=False,indent=2)+'\n')
a.output.with_suffix('.sql').write_text(s)
print(json.dumps(summary,ensure_ascii=False,indent=2))
