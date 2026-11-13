from pathlib import Path
import datetime, hashlib, json, os, shutil, subprocess, time

ROOT = Path('/workspace/zeus-k8-cron-probe')
OUT = Path('/workspace/zeus-redesign-evidence/k8-pgcron-probe-20261113')
OUT.mkdir(exist_ok=True)
BIN = ROOT / 'postgres/bin'
PSQL = ROOT / 'packages/usr/lib/postgresql/17/bin/psql'
DATA = ROOT / 'data'
SOCKET = ROOT / 'socket'
OLD = 'select public.zeus_kor_sjalvtester_natt()'
NEW = "set statement_timeout = '300s'; select public.zeus_kor_sjalvtester_natt()"
FORWARD = Path('/workspace/zeus-redesign-evidence/k8-job3-forward-review-only.sql').read_text()
ROLLBACK = Path('/workspace/zeus-redesign-evidence/k8-job3-rollback-review-only.sql').read_text()
report = {'scope': 'disposable local cluster only, synthetic function, no production execution',
          'main': 'd272f70ca6f3dbde8778b9e0389706f7629c7889', 'checks': [], 'runs': [],
          'source_pgcron_tag': 'v1.6.4', 'header_client_packages': 'Debian PostgreSQL17.11',
          'server': 'PostgreSQL17.6 Maven artifact, en_US.UTF-8',
          'source_forward_sha256': hashlib.sha256(FORWARD.encode()).hexdigest(),
          'source_rollback_sha256': hashlib.sha256(ROLLBACK.encode()).hexdigest(),
          'cleanup': False}
env = os.environ.copy()
for k in ('PGHOSTADDR','PGSERVICE','PGSERVICEFILE','PGPASSWORD','PGPASSFILE'):
    env.pop(k, None)
env.update(PGHOST=str(SOCKET), PGPORT='65433', PGUSER='postgres', PGDATABASE='postgres')

def save():
    (OUT/'report.json').write_text(json.dumps(report, ensure_ascii=False, indent=2)+'\n')

def sql(q, expected=0):
    assert env['PGHOST'] == str(SOCKET)
    result = subprocess.run([str(PSQL), '-X','-A','-t','-q','-v','ON_ERROR_STOP=1'],
                            input=q, text=True, capture_output=True, env=env, timeout=15)
    if expected == 0 and result.returncode:
        raise RuntimeError(result.stderr)
    if expected != 0 and result.returncode == 0:
        raise AssertionError('Expected SQL refusal, but command succeeded')
    return result

def value(q):
    return sql(q).stdout.strip()

def obj(q):
    return json.loads(value(q))

def check(name, condition, evidence=None):
    report['checks'].append({'name':name,'ok':bool(condition),'evidence':evidence})
    save()
    assert condition, name
    print('PASS', name, flush=True)

def snapshot():
    return obj("select json_agg(to_jsonb(j) order by jobid) from cron.job j;")

def run_once(label, sleep_seconds):
    sql(f'update public.probe_mode set sleep_seconds={sleep_seconds};')
    # Local fixture timetable only. A daily next-minute slot avoids repeated
    # interval execution and does not require cancelling the running job.
    server_now = datetime.datetime.fromisoformat(value('select clock_timestamp();'))
    next_minute = server_now.replace(second=0,microsecond=0)+datetime.timedelta(minutes=1)
    schedule = f'{next_minute.minute} {next_minute.hour} * * *'
    previous = int(value('select coalesce(max(runid),0) from cron.job_run_details where jobid=3;'))
    sql(f"select cron.alter_job(job_id:=3::bigint,schedule:='{schedule}');")
    report['phase'] = label
    save()
    print('RUN',label,'local schedule',schedule,'sleep',sleep_seconds,flush=True)
    deadline = time.monotonic()+sleep_seconds+110
    saw_running = False
    row = None
    while time.monotonic()<deadline:
        rows = obj(f"select coalesce(json_agg(to_jsonb(r)),'[]') from (select runid,status,return_message,start_time,end_time,extract(epoch from end_time-start_time) as seconds from cron.job_run_details where jobid=3 and runid>{previous} order by runid limit 1) r;")
        if rows:
            row=rows[0]
            if row['status']=='running' and not saw_running:
                saw_running=True
                print('RUNNING',label,row['runid'],flush=True)
            if row['status'] in ('succeeded','failed'):
                break
        time.sleep(0.5)
    else:
        raise TimeoutError('Local probe did not finish: '+label)
    report['runs'].append({'label':label,'sleep_seconds':sleep_seconds,'fixture_schedule':schedule,**row})
    save()
    print('FINISHED',label,row['status'],row['seconds'],flush=True)
    sql("select cron.alter_job(job_id:=3::bigint,schedule:='15 2 * * *');")
    return row

started=False
try:
    assert not DATA.exists(), 'Do not overwrite a cluster'
    SOCKET.mkdir(mode=0o700)
    with (OUT/'init.log').open('w') as log:
        subprocess.run([str(BIN/'initdb'),'-D',str(DATA),'-A','trust','-U','postgres',
                        '--encoding=UTF8','--locale=en_US.UTF-8'],stdout=log,stderr=subprocess.STDOUT,
                       check=True,timeout=40)
    (DATA/'postgresql.auto.conf').write_text(
        "listen_addresses=''\nunix_socket_directories='"+str(SOCKET)+"'\nport=65433\n"
        "shared_preload_libraries='pg_cron'\ncron.database_name='postgres'\n"
        "cron.host='"+str(SOCKET)+"'\ncron.use_background_workers=off\n"
        "cron.log_run=on\nstatement_timeout='120s'\njit=off\n")
    subprocess.run([str(BIN/'pg_ctl'),'-D',str(DATA),'-l',str(OUT/'postgres.log'),'-w','start'],
                   env=env,check=True,timeout=30)
    started=True
    check('fixed local data directory',value('show data_directory;')==str(DATA))
    check('no TCP listener',value('show listen_addresses;')=='')
    sql('create extension pg_cron;')
    report['actual_environment']=obj("select json_build_object('server',version(),'pgcron_sql_version',(select extversion from pg_extension where extname='pg_cron'),'background_workers',current_setting('cron.use_background_workers'),'timeout',current_setting('statement_timeout'),'host',current_setting('cron.host'));")
    sql('''create table public.probe_mode(sleep_seconds numeric not null);
insert into public.probe_mode values(130);
create table public.probe_observations(phase text, cap text, at timestamptz);
create function public.zeus_kor_sjalvtester_natt() returns text language plpgsql as $$
begin
  insert into public.probe_observations values('started',current_setting('statement_timeout'),clock_timestamp());
  perform pg_sleep((select sleep_seconds::double precision from public.probe_mode));
  insert into public.probe_observations values('completed',current_setting('statement_timeout'),clock_timestamp());
  return 'local synthetic fixture only';
end $$;
select cron.schedule('unrelated-fixture1','0 0 1 1 *','select 1');
select cron.schedule('unrelated-fixture2','0 0 1 1 *','select 2');
select cron.alter_job(job_id:=1::bigint,active:=false);
select cron.alter_job(job_id:=2::bigint,active:=false);
select cron.schedule('zeus-natt-fixture','15 2 * * *','select public.zeus_kor_sjalvtester_natt()');''')
    before=snapshot()
    check('synthetic target has existing job id3',before[2]['jobid']==3,before)
    baseline=run_once('baseline_global120',130)
    check('original command is cancelled by120s',baseline['status']=='failed' and 'statement timeout' in baseline['return_message'] and 119<=float(baseline['seconds'])<123,baseline)
    check('timeout rolls back synthetic function writes',value('select count(*) from public.probe_observations;')=='0')
    sql(FORWARD)
    after=snapshot()
    check('forward changes target command only',after[0:2]==before[0:2] and {**after[2],'command':OLD}==before[2],after)
    sql(FORWARD)
    check('forward idempotent',snapshot()==after)
    check('independent connection keeps global120s',value('show statement_timeout;')=='2min')
    for label,alter in [('command',"command='select 999'"),('schedule',"schedule='0 1 * * *'"),('active','active=false'),('database',"database='other'"),('username',"username='other'")]:
        result=sql('BEGIN; UPDATE cron.job SET '+alter+' WHERE jobid=3;\n'+FORWARD+'\nROLLBACK;',expected=1)
        check('refuses changed '+label,'K8 job3' in result.stderr and snapshot()==after,result.stderr.strip())
    forward=run_once('forward300_allows130',130)
    check('same cron command succeeds beyond old120s',forward['status']=='succeeded' and 129<=float(forward['seconds'])<135,forward)
    observations=obj('select json_agg(to_jsonb(p) order by at) from public.probe_observations p;')
    check('actual scheduled function sees300s',len(observations)==2 and all(x['cap']=='5min' for x in observations),observations)
    sql('truncate public.probe_observations;')
    bounded=run_once('forward300_cancels310',310)
    check('new bound is finite300s',bounded['status']=='failed' and 'statement timeout' in bounded['return_message'] and 299<=float(bounded['seconds'])<303,bounded)
    check('300s cancellation also rolls back writes',value('select count(*) from public.probe_observations;')=='0')
    sql(ROLLBACK)
    check('rollback restores exact original cron metadata',snapshot()==before)
    sql(ROLLBACK)
    check('rollback idempotent',snapshot()==before)
    rollback=run_once('rollback_restores_global120',0.01)
    check('restored old command actually runs',rollback['status']=='succeeded',rollback)
    observations=obj('select json_agg(to_jsonb(p) order by at) from public.probe_observations p;')
    check('scheduled rollback sees global120s',len(observations)==2 and all(x['cap']=='2min' for x in observations),observations)
    check('other job rows and final target metadata preserved',snapshot()==before)
    check('global timeout unchanged at end',value('show statement_timeout;')=='2min')
    report['result']='all probe assertions passed'
    save()
finally:
    if started:
        subprocess.run([str(BIN/'pg_ctl'),'-D',str(DATA),'-m','fast','-w','stop'],env=env,timeout=30)
    if DATA.exists() and (DATA/'PG_VERSION').read_text().strip()=='17':
        shutil.rmtree(DATA)
    if SOCKET.exists():
        shutil.rmtree(SOCKET)
    report['cleanup']=not DATA.exists() and not SOCKET.exists()
    save()
    print('LOCAL CLUSTER CLEANUP',report['cleanup'],flush=True)
