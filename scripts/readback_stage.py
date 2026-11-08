"""One disposable Supabase branch only; no production writes or model calls.

Branch service/anon keys remain local to this protected job and are never
printed, exported, or uploaded. No owner identity is emulated in SQL.
"""
import base64
from decimal import Decimal
import json
import os
import re
import uuid
from scripts.readback_activate import http, require, ReleaseError, verify_release_context, PROJECT

STAGE = 'ctpxnbukfwuvicvzbkdr'
BRANCH = 'test-267-readback-release'
API = 'https://api.supabase.com/v1/projects/'
RPC = 'https://' + STAGE + '.supabase.co/rest/v1/rpc/zeus_kontrollkvitto'


def branch_key(keys, role):
    try:
        key = next(k['api_key'] for k in keys if k.get('name') == role)
        parts = key.split('.')
        claims = json.loads(base64.urlsafe_b64decode(parts[1] + '=' * (-len(parts[1]) % 4)))
        if len(parts) != 3 or claims.get('ref') != STAGE or claims.get('role') != role:
            raise ValueError()
        return key
    except Exception:
        raise ReleaseError('stage_key_scope_invalid') from None


def check(env=None, send=http):
    env = os.environ if env is None else env
    verify_release_context(env)
    run, attempt = env.get('GITHUB_RUN_ID', ''), env.get('GITHUB_RUN_ATTEMPT', '')
    if not re.fullmatch('[1-9][0-9]{0,19}', run) or not re.fullmatch('[1-9][0-9]{0,9}', attempt):
        raise ReleaseError('stage_run_invalid')
    token = env.get('SUPABASE_ACCESS_TOKEN')
    if not token:
        raise ReleaseError('missing_supabase_identity')
    def management(project, path, method='GET', data=None):
        if project not in {PROJECT, STAGE} or (method != 'GET' and project != STAGE):
            raise ReleaseError('stage_target_denied')
        code, body = send(API + project + path, method, token, data)
        require(code, {200, 201})
        return body
    branches = management(PROJECT, '/branches')
    if isinstance(branches, dict):
        branches = branches.get('branches', [])
    if not any(b.get('project_ref') == STAGE and b.get('parent_project_ref') == PROJECT
               and b.get('name') == BRANCH and b.get('is_default') is False and b.get('with_data') is False
               for b in branches):
        raise ReleaseError('stage_parent_or_isolation_invalid')
    migrations = management(STAGE, '/database/migrations')
    if not any(m.get('name') == '267_drift_laskvitto' for m in migrations):
        raise ReleaseError('stage_267_missing')
    keys = management(STAGE, '/api-keys?reveal=true')
    server, anon = branch_key(keys, 'service_role'), branch_key(keys, 'anon')
    task, foreign, log = [str(uuid.uuid5(uuid.NAMESPACE_URL, 'zeus-stage267-' + run + '-' + attempt + '-' + suffix))
                          for suffix in ['task', 'foreign', 'log']]
    sql = f"""
update public.zeus_workspaces set status='aktiv',vaxel_pa=true,
 monthly_budget_sek=greatest(monthly_budget_sek,500) where slug='zeus';
insert into public.agent_tasks(id,goal,workspace_id)
values ('{task}','[TEXTLÄGE] selftest267 stage HTTP',(select id from public.zeus_workspaces where slug='zeus')),
 ('{foreign}','[TEXTLÄGE] selftest267 foreign',(select id from public.zeus_workspaces where slug='projekt'));
insert into public.zeus_vaxel_log(id,workspace_id,task_id,klass,provider,model,steg,status,kostnad_sek,
 exekverare,prompt_version,trace_id,styrkontrakt_version,styrkontrakt_sha256)
select '{log}',w.id,'{task}','klassa',p.provider,p.model,1,'reserverad',0.1234,
 'selftest','selftest-267','selftest-267-stage-{run}-{attempt}',
 'zeus-governance-v2','9e4ee2938c4b8564d9061d69059dc6619863bfde98c56d1101ceee6d33709fdd'
from public.zeus_workspaces w cross join lateral (select provider,model from public.zeus_model_prices
 where aktiv and provider='anthropic' and tier<>'abonnemang' order by model limit 1) p where w.slug='zeus';
update public.agent_tasks set status='completed',completed_at=now() where id='{task}';
"""
    management(STAGE, '/database/query', 'POST', {'query': sql})
    def rpc(key, args):
        return send(RPC, 'POST', key, args, {'apikey': key})
    code, receipt = rpc(server, {'p_task_id': task})
    require(code, {200})
    if (receipt.get('task_id') != task or receipt.get('workspace') != 'zeus'
            or Decimal(str(receipt['accounting']['reserved_sek'])) != Decimal('0.1234')
            or receipt['accounting']['settled'] is not False):
        raise ReleaseError('stage_reservation_receipt_invalid')
    management(STAGE, '/database/query', 'POST', {'query':
        f"update public.zeus_vaxel_log set status='klar',kostnad_sek=0.0896,tokens_in=10,tokens_out=2 where id='{log}';"})
    code, receipt = rpc(server, {'p_task_id': task})
    require(code, {200})
    if (receipt.get('task_id') != task or receipt.get('workspace') != 'zeus'
            or Decimal(str(receipt['accounting']['booked_sek'])) != Decimal('0.0896')
            or Decimal(str(receipt['accounting']['reserved_sek'])) != 0
            or receipt['accounting']['settled'] is not True):
        raise ReleaseError('stage_final_accounting_invalid')
    # PostgREST maps PostgreSQL's no_data_found (P0002) to HTTP 500.
    # Accept only this exact missing-task exception, never an arbitrary 500.
    code, missing = rpc(server, {'p_task_id': foreign})
    if (code != 500 or not isinstance(missing, dict) or missing.get('code') != 'P0002'
            or missing.get('message') != 'kontrollkvitto: uppdrag saknas'):
        raise ReleaseError('stage_foreign_task_not_rejected')
    for key, args, allowed in [(anon, {'p_task_id': task}, {401, 403, 404}),
            (server, {'p_task_id': task, 'sql': 'select 1'}, {400, 404}),
            (server, {'p_task_id': [task]}, {400})]:
        code, _ = rpc(key, args)
        require(code, allowed)
    return {'branch': STAGE, 'task_id': task, 'checks': 6, 'result': 'passed',
            'production_writes': 0, 'model_calls': 0}


def main():
    try:
        print(json.dumps(check()))
        return 0
    except ReleaseError as error:
        print('Stage test stopped: ' + str(error))
        return 1
    except Exception:
        print('Stage test stopped: unexpected response; no automatic retry.')
        return 1


if __name__ == '__main__':
    raise SystemExit(main())
