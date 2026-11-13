"""Local SQL regression for #725. No network, production DSN or model calls.

Uses real main RPC, selector, scheduler and trigger bodies with minimal tables
and explicit stubs for unrelated gates. Not a full Supabase integration proof.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
from concurrent.futures import ThreadPoolExecutor

p = argparse.ArgumentParser()
p.add_argument('--bin-dir', type=Path, required=True)
p.add_argument('--psql', type=Path, required=True)
p.add_argument('--output', type=Path, required=True)
a = p.parse_args()
repo = Path(__file__).resolve().parents[3]
candidate = repo/'docs/reviews/725-textlage-2026-11-13/candidate'
a.output.mkdir(parents=True, exist_ok=False)
root = Path(tempfile.mkdtemp(prefix='zeus725-'))
data, sock = root/'data', root/'socket'
sock.mkdir(mode=0o700)
env = os.environ.copy()
for key in list(env):
    if key.startswith('PG'):
        env.pop(key)
env.update(PGHOST=str(sock), PGPORT='65435', PGUSER='postgres', PGDATABASE='postgres')
config = {}
report = {'scope': 'minimal local SQL fixture; no Supabase/model execution', 'checks': []}

def save():
    (a.output/'report.json').write_text(json.dumps(report, ensure_ascii=False, indent=2)+'\n')

def sql(q, fail=False):
    r = subprocess.run([str(a.psql.resolve()), '-XAtq', '-v', 'ON_ERROR_STOP=1'],
                       input=q, text=True, capture_output=True,
                       env={**env, 'PGOPTIONS': ' '.join('-c '+k+'='+v for k,v in config.items())}, timeout=20)
    if fail:
        assert r.returncode != 0, 'expected rejection'
        return r.stderr
    if r.returncode:
        raise RuntimeError(r.stderr)
    return r.stdout.strip()

def check(name, ok):
    report['checks'].append({'name': name, 'ok': bool(ok)})
    save()
    assert ok, name
    print('PASS', name, flush=True)

def function(file, name):
    text = (repo/'supabase/migrations'/file).read_text()
    return 'create or replace function '+name+text.split('create or replace function '+name, 1)[1].split('$$;', 1)[0]+'$$;'

task = '00000000-0000-4000-8000-000000000003'
def seed():
    config.clear()
    sql("truncate agent_events,agent_tasks,zeus_moln_korningar,dispatched;"
        "select set_config('test.hinder','',false),set_config('test.dispatch_error','',false),set_config('test.admin','yes',false);"
        "insert into agent_tasks(id,goal,status,workspace_id,i_felko,forsok,cost_sek,tokens_in,tokens_out,felko_orsak) "
        f"values('{task}','[TEXTLÄGE] synthetic725','failed','00000000-0000-4000-8000-000000000001',true,1,1.23,7,8,'old failure');"
        f"insert into zeus_moln_korningar(task_id,forsok,status,begard_at,orsak) values('{task}',0,'misslyckad',now()-interval '1 day','runtime_fel');")

def retry():
    return sql(f"select zeus_felko_atgard('{task}','kor_igen')")

try:
    subprocess.run([str(a.bin_dir.resolve()/'initdb'), '-D', str(data), '-A', 'trust', '-U', 'postgres',
                    '--encoding=UTF8', '--locale=C'], check=True, capture_output=True, timeout=40)
    (data/'postgresql.auto.conf').write_text(f"listen_addresses=''\nunix_socket_directories='{sock}'\nport=65435\nfsync=off\n")
    subprocess.run([str(a.bin_dir.resolve()/'pg_ctl'), '-D', str(data), '-l', str(a.output.resolve()/'postgres.log'), '-w', 'start'],
                   check=True, capture_output=True, env=env, timeout=30)
    check('local socket and own data directory', sql('show data_directory') == str(data) and sql('show listen_addresses') == '')
    sources = {
        'rpc': function('042_exekverare_steg5.sql', 'zeus_felko_atgard('),
        'selector': function('210_styrkontroller.sql', 'zeus_moln_nasta_uppdrag('),
        'trigger': function('172_moln_kokopplad_start.sql', 'zeus_moln_uppdrag_vantar('),
        'scheduler': (repo/'supabase/migrations/281_scheduler_fallthrough.sql').read_text(),
    }
    report['source_sha256'] = {k: hashlib.sha256(v.encode()).hexdigest() for k,v in sources.items()}
    report['candidate_sha256'] = {n: hashlib.sha256((candidate/n).read_bytes()).hexdigest() for n in ('install.sql','rollback.sql')}
    sql((Path(__file__).with_name('fixture.sql')).read_text())
    for source in sources.values():
        sql(source)
    sql("create trigger pending after insert or update of status on agent_tasks for each row when(new.status='pending') execute function zeus_moln_uppdrag_vantar();"
        "revoke all on function zeus_felko_atgard(uuid,text) from public,anon,service_role; grant execute on function zeus_felko_atgard(uuid,text) to authenticated;")
    acl = sql("select proacl::text from pg_proc where oid='zeus_felko_atgard(uuid,text)'::regprocedure")
    original_body = sql("select md5(prosrc) from pg_proc where oid='zeus_felko_atgard(uuid,text)'::regprocedure")
    seed(); retry()
    check('original reproduces queued task with no immediate dispatch', sql('select count(*) from dispatched') == '0')
    check('original becomes eligible only after trigger has returned', sql('select zeus_moln_nasta_uppdrag()') == task)
    sql('create or replace view '+(candidate/'rollback.sql').read_text().split('create or replace view ',1)[1])
    sql((candidate/'install.sql').read_text())
    check('RPC execute ACL unchanged', sql("select proacl::text from pg_proc where oid='zeus_felko_atgard(uuid,text)'::regprocedure") == acl)
    for reason in ('', 'molnet_av', 'korning_pagar', 'manadstak', 'nodstopp'):
        seed()
        if reason:
            config['test.hinder'] = reason
        check('retry returns existing contract '+(reason or 'ready'), retry() == 'kor_igen')
        check('dispatch count '+(reason or 'ready'), sql('select count(*) from dispatched') == ('0' if reason else '1'))
        check('cost/token history retained '+(reason or 'ready'), sql(f"select status='pending' and not i_felko and forsok=0 and tidigare_kostnad_sek=1.23 and tidigare_tokens_in=7 and tidigare_tokens_out=8 from agent_tasks where id='{task}'") == 't')
        check('one retry epoch '+(reason or 'ready'), sql("select count(*) from agent_events where event_type='felko_kor_igen'") == '1')
        if reason:
            check('task-linked blocked reason '+reason, sql(f"select count(*) from agent_events where task_id='{task}' and event_type='moln_begaran_nekad' and data->>'orsak'='{reason}'") == '1')
            check('owner stream shows blocked retry '+reason, sql("select count(*) from zeus_handelselogg where rubrik like 'Uppdraget är köat%' and detalj is not null") == '1')
        else:
            check('owner stream says requested, never started', sql("select count(*) from zeus_handelselogg where rubrik='Molnkörning begärd' and detalj='Begärd, ännu inte bevisat startad'") == '1')
        error = sql(f"select zeus_felko_atgard('{task}','kor_igen')", fail=True)
        check('second click cannot retry twice '+(reason or 'ready'), 'ligger inte i felkön' in error and sql("select count(*) from agent_events where event_type='felko_kor_igen'") == '1')
    seed(); config['test.dispatch_error'] = 'yes'; retry()
    check('dispatch failure preserves pending retry', sql(f"select status from agent_tasks where id='{task}'") == 'pending')
    check('failed trigger saves task-linked SQLSTATE', sql("select count(*) from agent_events where event_type='moln_begaran_fel' and data->>'sqlstate'='P0001'") == '1')
    check('failed trigger leaves no phantom request', sql('select count(*) from dispatched') == '0' and sql("select count(*) from zeus_moln_korningar where status='begard'") == '0')
    check('owner stream exposes dispatch failure', sql("select count(*) from zeus_handelselogg where rubrik='Molnbegäran kunde inte skapas'") == '1')
    seed(); config['test.admin'] = 'no'
    check('non-owner still denied', 'bara ägaren' in sql(f"select zeus_felko_atgard('{task}','kor_igen')", fail=True))
    check('denied call writes nothing', sql('select count(*) from agent_events') == '0')
    seed(); sql(f"select zeus_felko_atgard('{task}','avfarda')")
    check('dismiss still cancels without dispatch', sql(f"select status from agent_tasks where id='{task}'") == 'cancelled' and sql('select count(*) from dispatched') == '0')
    seed(); sql("update zeus_workspaces set status='pausad'"); retry()
    check('unselected task gets honest unknown reason', sql("select count(*) from agent_events where event_type='moln_begaran_nekad' and data->>'orsak'='uppdrag_ej_valt'") == '1')
    sql("update zeus_workspaces set status='aktiv'")
    seed()
    with ThreadPoolExecutor(max_workers=2) as pool:
        def competing_retry(_):
            return subprocess.run([str(a.psql.resolve()), '-XAtq', '-v', 'ON_ERROR_STOP=1'],
                input=f"select zeus_felko_atgard('{task}','kor_igen')", text=True,
                capture_output=True, env=env, timeout=20)
        concurrent = list(pool.map(competing_retry, range(2)))
    check('two concurrent owners produce one successful retry', sorted(r.returncode==0 for r in concurrent) == [False,True])
    check('concurrent retry dispatches exactly once', sql('select count(*) from dispatched') == '1' and sql("select count(*) from agent_events where event_type='felko_kor_igen'") == '1')
    check('view remains security invoker', sql("select reloptions @> array['security_invoker=true'] from pg_class where oid='zeus_handelselogg'::regclass") == 't')
    sql(f"insert into agent_events(task_id,event_type,data) values('{task}','moln_begaran_nekad','{{\"orsak\":\"SECRET725\",\"raw\":\"SECRET725\"}}')")
    check('owner stream never exposes arbitrary error payload', 'SECRET725' not in sql('select json_agg(v) from zeus_handelselogg v'))
    check('event stream has stable unique UUID identifiers', sql('select count(*)=count(distinct kalla_id) from zeus_handelselogg') == 't')
    seed()
    check('invalid action still rejected', 'okänd åtgärd' in sql(f"select zeus_felko_atgard('{task}','wrong')", fail=True))
    check('invalid action produces no retry epoch', sql('select count(*) from agent_events') == '0')
    sql((candidate/'install.sql').read_text())
    check('request index installed', sql("select to_regclass('agent_events_moln_begaran_310') is not null") == 't')
    check('install idempotent', sql("select count(*) from pg_proc where oid='zeus_felko_atgard(uuid,text)'::regprocedure") == '1')
    sql((candidate/'rollback.sql').read_text())
    check('rollback restores original function body and ACL', sql("select md5(prosrc) from pg_proc where oid='zeus_felko_atgard(uuid,text)'::regprocedure") == original_body and sql("select proacl::text from pg_proc where oid='zeus_felko_atgard(uuid,text)'::regprocedure") == acl)
    check('rollback removes request index and acceptance function', sql("select to_regclass('agent_events_moln_begaran_310') is null and to_regprocedure('zeus_selftest_felko_omtagning_725()') is null") == 't')
    seed(); retry()
    check('rollback restores original selection timing', sql('select count(*) from dispatched') == '0')
    report['result'] = 'passed'
except BaseException as e:
    report['error'] = {'type': type(e).__name__, 'message': str(e)}
    raise
finally:
    try:
        if (data/'postmaster.pid').exists():
            subprocess.run([str(a.bin_dir.resolve()/'pg_ctl'), '-D', str(data), '-m', 'fast', '-w', 'stop'],
                           check=True, capture_output=True, env=env, timeout=30)
        if (data/'postmaster.pid').exists():
            raise RuntimeError('server may still be alive; retain data')
        shutil.rmtree(root)
        report['cleanup'] = True
    except Exception as e:
        report['cleanup'] = False
        report['cleanup_error'] = str(e)
    save()
    if not report['cleanup']:
        raise RuntimeError('local cleanup failed')
