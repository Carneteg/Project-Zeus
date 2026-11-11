"""Fixed read-only task receipt using a short-lived GitHub OIDC identity. No DB key."""
import argparse
import datetime as dt
import json
import os
import re
import tempfile
import urllib.parse
import urllib.request
from pathlib import Path

AUDIENCE = 'zeus-readback:zxxxmxrhvhxpvgqebqhb'
ENDPOINT = 'https://zxxxmxrhvhxpvgqebqhb.supabase.co/functions/v1/drift-lasare'
UUID = re.compile(r'[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}\Z')

class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


def readback(task_id, environ=None, open_request=None):
    env = os.environ if environ is None else environ
    if not isinstance(task_id, str) or not UUID.fullmatch(task_id):
        raise ValueError('invalid_task_id')
    if env.get('GITHUB_REPOSITORY') != 'Carneteg/Project-Zeus' or env.get('GITHUB_REF') != 'refs/heads/main':
        raise ValueError('untrusted_workflow')
    raw = env.get('ACTIONS_ID_TOKEN_REQUEST_URL', '')
    parsed = urllib.parse.urlsplit(raw)
    # GitHub documents a service namespace, not one permanently fixed runner host.
    if parsed.scheme != 'https' or not re.fullmatch(r'[a-z0-9][a-z0-9-]*\.actions\.githubusercontent\.com', parsed.hostname or '') or parsed.username or parsed.password or parsed.port:
        raise ValueError('untrusted_oidc_endpoint')
    token = env.get('ACTIONS_ID_TOKEN_REQUEST_TOKEN')
    if not token:
        raise ValueError('missing_workflow_identity')
    query = [(k,v) for k,v in urllib.parse.parse_qsl(parsed.query) if k != 'audience'] + [('audience',AUDIENCE)]
    url = urllib.parse.urlunsplit(parsed._replace(query=urllib.parse.urlencode(query),fragment=''))
    send = open_request or urllib.request.build_opener(NoRedirect()).open
    try:
        request = urllib.request.Request(url, headers={'Authorization':'Bearer '+token})
        with send(request, timeout=15) as response:
            identity = json.loads(response.read(32769))['value']
        if not isinstance(identity,str) or not identity or len(identity)>16384:
            raise ValueError()
        request = urllib.request.Request(ENDPOINT, data=json.dumps({'task_id':task_id}).encode(),
            method='POST',headers={'Authorization':'Bearer '+identity,'Content-Type':'application/json'})
        with send(request, timeout=30) as response:
            body = response.read(256001)
        if len(body)>256000:
            raise ValueError()
        result = json.loads(body)
        receipt = result['receipt']
        attestation = result['verified_by']
        if receipt.get('contract_version') != 1 or receipt.get('task_id') != task_id or receipt.get('workspace') != 'zeus' or receipt.get('source') != 'db':
            raise ValueError()
        if attestation != {'kind':'github_oidc','run_id':env.get('GITHUB_RUN_ID'),'sha':env.get('GITHUB_SHA')}:
            raise ValueError()
        stamp = dt.datetime.fromisoformat(receipt['snapshot_at'].replace('Z','+00:00'))
        if stamp.tzinfo is None or abs((dt.datetime.now(dt.timezone.utc)-stamp).total_seconds())>180:
            raise ValueError()
        return result
    except Exception:
        # Exceptions and HTTP bodies can echo either identity. Only fixed errors leave this boundary.
        raise RuntimeError('readback_failed') from None


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('--task-id',required=True)
    parser.add_argument('--output',default='zeus-kontrollkvitto.json')
    args=parser.parse_args()
    try:
        result=readback(args.task_id)
        target=Path(args.output)
        fd,name=tempfile.mkstemp(prefix='.readback-',dir=str(target.parent))
        try:
            with os.fdopen(fd,'w') as out:
                json.dump(result,out,ensure_ascii=False,indent=2)
                out.write('\n')
            os.replace(name,target)
        finally:
            if os.path.exists(name):os.unlink(name)
        print('Kontrollkvitto hämtat. Ingen uppdragsstatus eller bokföring ändrad.')
        return 0
    except Exception:
        print('Kontrollkvittot kunde inte verifieras; ingen automatisk omkörning.')
        return 1

if __name__=='__main__':
    raise SystemExit(main())
