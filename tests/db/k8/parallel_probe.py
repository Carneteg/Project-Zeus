from pathlib import Path
import argparse,datetime,json,os,subprocess,time
from k8_cleanup import restore_helper
parser=argparse.ArgumentParser()
parser.add_argument('--runtime',required=True,type=Path)
parser.add_argument('--output',required=True,type=Path)
args=parser.parse_args()
ROOT=args.runtime.resolve()
OUT=args.output.resolve()
env=os.environ.copy()
for k in ('PGHOSTADDR','PGSERVICE','PGSERVICEFILE','PGPASSWORD','PGPASSFILE'):env.pop(k,None)
env.update(PGHOST=str(ROOT/'socket'),PGPORT='65433',PGUSER='postgres',PGDATABASE='postgres')
def sql(q):
    assert env['PGHOST']==str(ROOT/'socket')
    r=subprocess.run([str(ROOT/'packages/usr/lib/postgresql/17/bin/psql'),'-X','-A','-t','-q','-v','ON_ERROR_STOP=1'],input=q,env=env,text=True,capture_output=True,timeout=10)
    assert r.returncode==0,r.stderr
    return r.stdout.strip()
def obj(q):return json.loads(sql(q))
before=None
report={'scope':'synthetic local helper job1 while job3 is inside300s-bound run; no production access'}
try:
    assert sql('show data_directory;')==str(ROOT/'data')
    before=obj('select to_jsonb(j) from cron.job j where jobid=1;')
    assert before['active'] is False and before['command']=='select 1'
    assert sql("select count(*) from cron.job_run_details where jobid=3 and status='running';")=='1'
    report['before']=before
    sql('create table public.probe_other_job(at timestamptz,cap text);')
    now=datetime.datetime.fromisoformat(sql('select clock_timestamp();'))
    target=now.replace(second=0,microsecond=0)+datetime.timedelta(minutes=1)
    schedule=f'{target.minute} {target.hour} * * *'
    command="insert into public.probe_other_job values(clock_timestamp(),current_setting('statement_timeout'))"
    quoted=command.replace("'","''")
    sql(f"select cron.alter_job(job_id:=1::bigint,schedule:='{schedule}',command:='{quoted}',active:=true);")
    deadline=time.monotonic()+(target-now).total_seconds()+15
    while time.monotonic()<deadline:
        rows=obj("select coalesce(json_agg(to_jsonb(t)),'[]') from public.probe_other_job t;")
        if rows:break
        time.sleep(.5)
    else:raise TimeoutError('Other local job did not run within15s of its minute')
    report['observation']=rows[0]
    report['target_at']=target.isoformat()
    report['delay_seconds']=(datetime.datetime.fromisoformat(rows[0]['at'])-target).total_seconds()
    report['job3_still_running']=sql("select count(*) from cron.job_run_details where jobid=3 and status='running';")=='1'
    report['passed']=rows[0]['cap']=='2min' and 0<=report['delay_seconds']<3 and report['job3_still_running']
    assert report['passed'],report
except BaseException as error:
    report['primary_error']={'type':type(error).__name__,'message':str(error)}
    raise
finally:
    if before is not None:
        restore_helper(sql,obj,before,report,lambda: OUT.write_text(json.dumps(report,indent=2)+'\n'))
    else:
        report['helper_metadata_restored']=False
        OUT.write_text(json.dumps(report,indent=2)+'\n')
    print(json.dumps(report,indent=2),flush=True)
    if not report.get('helper_metadata_restored') and 'primary_error' not in report:
        raise RuntimeError('Helper restoration incomplete')
