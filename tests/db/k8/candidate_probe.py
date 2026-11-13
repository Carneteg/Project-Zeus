"""Prove the unnumbered K8 install/rollback candidate on a fresh local cluster."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile
from k8_cleanup import cleanup_cluster

parser = argparse.ArgumentParser()
parser.add_argument('--runtime', type=Path, required=True)
parser.add_argument('--scratch', type=Path, required=True)
parser.add_argument('--output', type=Path, required=True)
args = parser.parse_args()
args.scratch.mkdir(parents=True, exist_ok=True)
args.output.mkdir(parents=True, exist_ok=False)
root = Path(tempfile.mkdtemp(prefix='k8-candidate-', dir=args.scratch.resolve()))
data, socket = root/'data', root/'socket'
socket.mkdir(mode=0o700)
report = {'scope':'disposable local pg_cron; no production execution','checks':[]}
env = os.environ.copy()
for key in ('PGHOSTADDR','PGSERVICE','PGSERVICEFILE','PGPASSWORD','PGPASSFILE'):
    env.pop(key, None)
env.update(PGHOST=str(socket), PGPORT='65434', PGUSER='postgres', PGDATABASE='postgres')
bin_dir = args.runtime.resolve()/'postgres/bin'
psql = args.runtime.resolve()/'packages/usr/lib/postgresql/17/bin/psql'
source = Path(__file__).resolve().parents[3]/'docs/reviews/k8-job3-2026-11-13/candidate'
forward, rollback = [(source/name).read_text() for name in ('install.sql','rollback.sql')]
report['sha256'] = {name:hashlib.sha256((source/name).read_bytes()).hexdigest() for name in ('install.sql','rollback.sql')}

def save():
    (args.output/'report.json').write_text(json.dumps(report, indent=2)+'\n')

def sql(query, fails=False):
    result = subprocess.run([str(psql),'-XAtq','-v','ON_ERROR_STOP=1'],input=query,
                            text=True,capture_output=True,env=env,timeout=15)
    if fails:
        if result.returncode == 0:
            raise AssertionError('Expected refusal')
        return result.stderr
    if result.returncode:
        raise RuntimeError(result.stderr)
    return result.stdout.strip()

def obj(query):
    return json.loads(sql(query))

def check(name, value):
    report['checks'].append({'name':name,'ok':bool(value)})
    save()
    assert value, name
    print('PASS',name,flush=True)

def snapshot():
    return obj('select json_agg(to_jsonb(j) order by jobid) from cron.job j')

try:
    subprocess.run([str(bin_dir/'initdb'),'-D',str(data),'-A','trust','-U','postgres',
                    '--encoding=UTF8','--locale=en_US.UTF-8'],check=True,capture_output=True,timeout=40)
    (data/'postgresql.auto.conf').write_text(
        f"listen_addresses=''\nunix_socket_directories='{socket}'\nport=65434\n"
        f"shared_preload_libraries='pg_cron'\ncron.database_name='postgres'\ncron.host='{socket}'\n"
        "cron.use_background_workers=off\ncron.launch_active_jobs=off\nstatement_timeout='120s'\ntimezone='UTC'\n")
    subprocess.run([str(bin_dir/'pg_ctl'),'-D',str(data),'-l',str(args.output/'postgres.log'),'-w','start'],
                   env=env,check=True,capture_output=True,timeout=30)
    check('local data directory and no TCP',sql('show data_directory')==str(data) and sql('show listen_addresses')=='')
    sql('create role anon; create role authenticated; create role service_role;'
        'create role "extra K8 role"; create role k8_member;'
        'grant "extra K8 role" to k8_member;')
    for label, fixture in [('no cron schema', ''), ('real CI stubs',
        (Path(__file__).resolve().parents[1]/'supabase_stubs.sql').read_text())]:
        result = sql('begin;\n'+fixture+'\n'+forward+
            "\nselect count(*)=1 and bool_and(ok) and bool_and(detalj like '%inget nattjobb%') "
            "from zeus_selftest_k8_nattbudget();\n"+rollback+
            "\nselect to_regprocedure('public.zeus_selftest_k8_nattbudget()') is null; rollback;")
        check(label+' install/selftest skip and rollback succeeds', result=='t\nt')
        check(label+' leaves no function or cron table',
            sql("select to_regprocedure('public.zeus_selftest_k8_nattbudget()') is null and to_regclass('cron.job') is null")=='t')
    sql('create extension pg_cron;'
        "create function public.zeus_kor_sjalvtester_natt() returns text language sql as $$select 'synthetic'::text$$;"
        "select cron.schedule('other1','0 0 1 1 *','select 1');"
        "select cron.schedule('other2','0 0 1 1 *','select 2');"
        "select cron.schedule('zeus-sjalvtester','15 2 * * *','select public.zeus_kor_sjalvtester_natt()');")
    before = snapshot()
    partial = sql('begin; alter function cron.alter_job(bigint,text,text,text,text,boolean) rename to k8_hidden_alter;\n'
        +forward+"\nselect count(*)=1 and bool_and(ok) from zeus_selftest_k8_nattbudget();\n"
        +rollback+'\nrollback;')
    check('cron table without alter_job skips safely',partial=='t' and snapshot()==before)
    sql('alter default privileges in schema public grant execute on functions to anon, authenticated, service_role, "extra K8 role";')
    dry = sql('begin;\n'+forward+"\nselect count(*)=4 and bool_and(ok) from zeus_selftest_k8_nattbudget(); rollback;")
    check('dry run accepts all four read-only tests',dry=='t')
    check('dry run rolls back command and new test',snapshot()==before and sql("select to_regprocedure('public.zeus_selftest_k8_nattbudget()') is null")=='t')
    sql(forward)
    after = snapshot()
    check('install changes command only',after[:2]==before[:2] and {**after[2],'command':before[2]['command']}==before[2] and after[2]['command']!=before[2]['command'])
    sql(forward)
    check('install idempotent',snapshot()==after)
    check('new selftest 4/4',sql('select count(*)=4 and bool_and(ok) from zeus_selftest_k8_nattbudget()')=='t')
    check('all API roles denied execute',sql("select bool_and(not has_function_privilege(r,'public.zeus_selftest_k8_nattbudget()','execute')) from unnest(array['anon','authenticated','service_role']) r")=='t')
    check('extra default grant and membership denied on first install',sql("select bool_and(not has_function_privilege(r,'public.zeus_selftest_k8_nattbudget()','execute')) from unnest(array['extra K8 role','k8_member']) r")=='t')
    check('new selftest is invoker with fixed search path',sql("select not prosecdef and proconfig=array['search_path=public, pg_temp'] from pg_proc where oid='public.zeus_selftest_k8_nattbudget()'::regprocedure")=='t')
    sql('grant execute on function public.zeus_selftest_k8_nattbudget() to "extra K8 role" with grant option;'
        'set role "extra K8 role"; grant execute on function public.zeus_selftest_k8_nattbudget() to anon; reset role;')
    check('extra role and member can execute before repair',sql("select bool_and(has_function_privilege(r,'public.zeus_selftest_k8_nattbudget()','execute')) from unnest(array['extra K8 role','k8_member','anon']) r")=='t')
    sql(forward)
    check('reinstall revokes arbitrary and inherited/dependent grants',sql("select bool_and(not has_function_privilege(r,'public.zeus_selftest_k8_nattbudget()','execute')) from unnest(array['extra K8 role','k8_member','anon','authenticated','service_role']) r")=='t')
    check('only owner remains in function ACL',sql("select not exists(select 1 from pg_proc p cross join lateral aclexplode(p.proacl) a where p.oid='public.zeus_selftest_k8_nattbudget()'::regprocedure and a.grantee<>p.proowner)")=='t')
    check('owner can still execute all four tests',sql('select count(*)=4 and bool_and(ok) from zeus_selftest_k8_nattbudget()')=='t')
    for direction, script in [('install',forward),('rollback',rollback)]:
        for field, change in [('command',"command='select 999'"),('schedule',"schedule='0 1 * * *'"),('active','active=false'),('database',"database='other'"),('username',"username='other'")]:
            error=sql('begin; update cron.job set '+change+' where jobid=3;\n'+script+'\nrollback;',fails=True)
            check(direction+' refuses changed '+field,'K8 job3' in error and snapshot()==after)
        error=sql('begin; delete from cron.job where jobid=3;\n'+script+'\nrollback;',fails=True)
        check(direction+' refuses missing target','no rows' in error and snapshot()==after)
    for direction, script in [('install',forward),('rollback',rollback)]:
        error=sql("begin; create or replace function public.zeus_selftest_k8_nattbudget() returns table(test text,ok boolean,detalj text) language sql as $$select null::text,false,null::text$$;\n"+script+'\nrollback;',fails=True)
        check(direction+' refuses another selftest source','K8 selftest source changed' in error and snapshot()==after)
    sql(rollback)
    check('rollback restores exact metadata and removes new test',snapshot()==before and sql("select to_regprocedure('public.zeus_selftest_k8_nattbudget()') is null")=='t')
    sql(rollback)
    check('rollback idempotent',snapshot()==before)
    sql(forward)
    check('reinstall after rollback succeeds',sql('select count(*)=4 and bool_and(ok) from zeus_selftest_k8_nattbudget()')=='t')
    sql(rollback)
    check('global timeout remains120s',sql('show statement_timeout')=='2min')
    report['result']='passed'
except BaseException as error:
    report['primary_error']={'type':type(error).__name__,'message':str(error)}
    raise
finally:
    cleanup_cluster(data,socket,bin_dir/'pg_ctl',env,report,save)
    if report['cleanup']:
        root.rmdir()
    if not report['cleanup'] and 'primary_error' not in report:
        raise RuntimeError('Cleanup incomplete')
