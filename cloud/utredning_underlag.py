"""#659/#688: pinned, read-only evidence for Zeus merge investigations.

No new queue, credentials, SQL privileges or project-reader exceptions. The
worker derives the target from existing control-plane rows, never model text.
Completed means a report finished; evidence alone never proves delivery.
"""
import base64
import difflib
import hashlib
import json
import os
import re
from datetime import datetime

from cloud import github_app
from cloud.preview_http import bounded_request
from cloud.repo_las import HEMLIG, MAX_FIL, MAX_LASTA, MAX_LISTA, MAX_SOKVAGAR, MAX_TEXT, SHA, sokvag_ok

REPO = 'Carneteg/Project-Zeus'
ROOT = '/repos/' + REPO
READ_PERMISSIONS = {'contents': 'read', 'pull_requests': 'read', 'metadata': 'read'}
UUID = r'[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}'
MARKER = re.compile(r'^\[TEXTLÄGE\] \[KLASS:skriva\] \[UTREDNING (' + UUID + r')\] ')
WAIT = 'ÅTGÄRD: VÄNTA\nORSAK: TEKNISK'


class UnderlagBlocked(Exception):
    """Only closed reason codes; never a provider response or credential."""
    def __init__(self, reason='binding'):
        self.reason = reason if reason in ('binding', 'target', 'access', 'source', 'read', 'changed') else 'binding'
        self.session = None
        super().__init__(self.reason)


def _one(db, table, columns, **filters):
    try:
        q = db.table(table).select(columns)
        for k, v in filters.items(): q = q.eq(k, v)
        rows = q.limit(2).execute().data
        if not isinstance(rows, list) or len(rows) != 1 or not isinstance(rows[0], dict):
            raise ValueError()
        if any(rows[0].get(k) != v for k, v in filters.items()): raise ValueError()
        return rows[0]
    except Exception:
        raise UnderlagBlocked('binding') from None


def _binding(db, task_id, worker_id, goal, env, expected_claim):
    if not all(isinstance(x, str) and re.fullmatch(UUID, x) for x in (task_id, worker_id)):
        raise UnderlagBlocked()
    task = _one(db, 'agent_tasks', 'id,goal,status,claimed_by,claimed_at,workspace_id,forsok,rad_id,projekt_id', id=task_id)
    if (task.get('goal') != goal or task.get('claimed_by') != worker_id
            or task.get('status') not in ('claimed', 'running') or task.get('rad_id') or task.get('projekt_id')):
        raise UnderlagBlocked()
    # zeus-cloud is shared by GHA processes. Worker UUID alone is not a
    # claim generation: require the claim returned to THIS caller as well.
    if (not isinstance(expected_claim,dict) or type(expected_claim.get('forsok')) is not int
            or not isinstance(expected_claim.get('claimed_at'),str)
            or task.get('forsok') != expected_claim['forsok']
            or task.get('claimed_at') != expected_claim['claimed_at']): raise UnderlagBlocked()
    try:
        if datetime.fromisoformat(task['claimed_at'].replace('Z','+00:00')).tzinfo is None: raise ValueError()
    except Exception: raise UnderlagBlocked() from None
    worker=_one(db,'agent_workers','id,enabled',id=worker_id)
    if worker.get('enabled') is not True: raise UnderlagBlocked()
    match = MARKER.match(goal)
    if not match: raise UnderlagBlocked()
    ws = _one(db, 'zeus_workspaces', 'id,slug,status', id=task.get('workspace_id'))
    if ws.get('slug') != 'zeus' or ws.get('status') != 'aktiv': raise UnderlagBlocked()
    inv = _one(db, 'zeus_utredning', 'id,task_id,arende_id,status', task_id=task_id)
    if inv.get('status') != 'pagar' or inv.get('arende_id') != match[1]: raise UnderlagBlocked()
    incident = _one(db, 'zeus_arende', 'id,status,kalla,project_id,order_id,pr_nummer,head_sha,signatur', id=inv['arende_id'])
    # Only this already trusted ingestion lane is in scope. Other incident
    # kinds retain their existing behavior; they gain no repository access.
    if incident.get('kalla') != 'merge_vakt': return None
    nr, sha = incident.get('pr_nummer'), incident.get('head_sha')
    if (incident.get('status') != 'pagar' or incident.get('project_id') is not None
            or incident.get('order_id') is not None or type(nr) is not int or nr <= 0
            or not isinstance(sha, str) or not SHA.fullmatch(sha)
            or incident.get('signatur') != f'merge:pr:{nr}'):
        raise UnderlagBlocked('target')
    # 217/246's merge report ingestion is fixed to Carneteg/Project-Zeus.
    _one(db, 'zeus_merge_rapport', 'sha,pr_nummer,arende_id', sha=sha, pr_nummer=nr, arende_id=incident['id'])
    run_id = env.get('ZEUS_KORNING_ID', '')
    github_id = env.get('GITHUB_RUN_ID', '')
    if not re.fullmatch(UUID, run_id) or not re.fullmatch(r'[1-9][0-9]{0,19}', github_id):
        raise UnderlagBlocked()
    run = _one(db, 'zeus_moln_korningar', 'id,task_id,forsok,github_run_id,status', id=run_id)
    if (run.get('task_id') != task_id or run.get('status') != 'startad'
            or type(run.get('github_run_id')) is not int or run['github_run_id'] != int(github_id)
            or type(run.get('forsok')) is not int or run['forsok'] != task['forsok']):
        raise UnderlagBlocked()
    return (inv['id'], incident['id'], nr, sha, run_id, int(github_id), task['forsok'],
            task['workspace_id'],task['claimed_at'])


class Evidence:
    def __init__(self, db, task_id, worker_id, goal, env, binding, token, request, expected_claim):
        self._db, self._task, self._worker, self._goal = db, task_id, worker_id, goal
        self._env, self._binding, self._token, self._request = dict(env), binding, token, request
        self._claim=dict(expected_claim)
        self.nr, self.sha = binding[2:4]
        self.base, self.files, self.trees, self.read = None, [], {}, {}
        self.blocked, self.attempts = False, 0

    def _check(self):
        if _binding(self._db, self._task, self._worker, self._goal, self._env, self._claim) != self._binding:
            raise UnderlagBlocked('changed')

    def _get(self, path, maximum=2_000_000):
        self._check()
        try:
            status, raw = self._request('api.github.com', ROOT + path,
                {'Authorization': 'Bearer '+self._token, 'User-Agent': 'Zeus-incident-reader',
                 'Accept': 'application/vnd.github+json', 'X-GitHub-Api-Version': '2022-11-28'},
                maximum, method='GET')
            if status != 200 or not isinstance(raw, bytes) or len(raw) > maximum: raise ValueError()
            value = json.loads(raw)
        except Exception:
            raise UnderlagBlocked('access') from None
        self._check()
        return value

    def _pull(self):
        p = self._get(f'/pulls/{self.nr}')
        if (not isinstance(p, dict) or p.get('number') != self.nr or p.get('merged') is not True
                or p.get('merge_commit_sha') != self.sha
                or ((p.get('base') or {}).get('repo') or {}).get('full_name') != REPO):
            raise UnderlagBlocked('changed')

    def load(self):
        self._pull()
        # Compare the actual merge effect against its first parent, not a
        # mutable branch or an assumed PR merge base. Paginate without patches.
        files, first = [], None
        for page in range(1, 4):
            c = self._get(f'/commits/{self.sha}?per_page=100&page={page}')
            if not isinstance(c, dict) or c.get('sha') != self.sha: raise UnderlagBlocked('source')
            if first is None: first = c
            batch = c.get('files')
            if not isinstance(batch, list) or len(batch)>100: raise UnderlagBlocked('source')
            files.extend(batch)
            if len(files)>MAX_LASTA: raise UnderlagBlocked('source')
            if len(batch)<100: break
        else: raise UnderlagBlocked('source')
        try:
            self.base = first['parents'][0]['sha']
            tree = first['commit']['tree']['sha']
            if not SHA.fullmatch(self.base) or not SHA.fullmatch(tree): raise ValueError()
            for f in files:
                if not isinstance(f, dict) or not sokvag_ok(f.get('filename')): raise ValueError()
                old = f.get('previous_filename', f['filename'])
                if not sokvag_ok(old) or HEMLIG.search(old) or HEMLIG.search(f['filename']): raise ValueError()
            self.files = files
            if not files or len({f['filename'] for f in files}) != len(files): raise ValueError()
            before = self._get('/git/commits/'+self.base)
            if before.get('sha') != self.base: raise ValueError()
            self.trees[self.sha] = self._tree(tree)
            self.trees[self.base] = self._tree(before['tree']['sha'])
        except UnderlagBlocked: raise
        except Exception: raise UnderlagBlocked('source') from None
        self._pull()
        return self

    def _tree(self, sha):
        if not isinstance(sha,str) or not SHA.fullmatch(sha): raise UnderlagBlocked('source')
        tree=self._get('/git/trees/'+sha+'?recursive=1',16_000_000)
        if (not isinstance(tree,dict) or tree.get('sha')!=sha or tree.get('truncated') is not False
                or not isinstance(tree.get('tree'),list) or len(tree['tree'])>MAX_SOKVAGAR):
            raise UnderlagBlocked('source')
        result={}
        for row in tree['tree']:
            if not isinstance(row,dict) or not sokvag_ok(row.get('path')): raise UnderlagBlocked('source')
            if row.get('type')=='blob':
                if row['path'] in result or not isinstance(row.get('sha'),str) or not SHA.fullmatch(row['sha']):
                    raise UnderlagBlocked('source')
                result[row['path']]=(row.get('mode'),row['sha'])
        return result

    def _file(self, revision, path):
        row=self.trees[revision].get(path)
        if row is None: return b''
        if row[0] not in ('100644','100755') or HEMLIG.search(path): raise UnderlagBlocked('read')
        value=self._get('/git/blobs/'+row[1],3*MAX_FIL+65536)
        try:
            if (not isinstance(value,dict) or value.get('sha')!=row[1] or value.get('encoding')!='base64'
                    or type(value.get('size')) is not int or not 0<=value['size']<=MAX_FIL): raise ValueError()
            data=base64.b64decode(value['content'].replace('\n',''),validate=True)
            if (len(data)!=value['size'] or b'\x00' in data
                    or hashlib.sha1(b'blob '+str(len(data)).encode()+b'\0'+data).hexdigest()!=row[1]): raise ValueError()
            data.decode('utf-8')
            return data
        except Exception: raise UnderlagBlocked('read') from None

    def _safe(self, operation):
        try:
            self._check();self._pull()
            result=operation()
            self._check()
            return result
        except Exception:
            self.blocked=True
            return {'success':False,'evidence_status':'blocked','message':'Utredningens underlag kunde inte verifieras.'}

    def lista(self, args):
        def run():
            prefix=args.get('prefix') or ''
            if not isinstance(prefix,str) or (prefix and not sokvag_ok(prefix.rstrip('/'))): raise UnderlagBlocked('read')
            paths=sorted(set(self.trees[self.sha])|{f['filename'] for f in self.files})
            paths=[p for p in paths if p.startswith(prefix) and not HEMLIG.search(p)]
            return {'success':True,'repo':REPO,'sha':self.sha,'base_sha':self.base,
                    'sokvagar':paths[:MAX_LISTA],'antal':len(paths),'avkortad':len(paths)>MAX_LISTA,
                    'andrade': [f['filename'] for f in self.files]}
        return self._safe(run)

    def las(self, args):
        def run():
            path=args.get('sokvag')
            if not sokvag_ok(path) or HEMLIG.search(path) or self.attempts>=MAX_LASTA: raise UnderlagBlocked('read')
            self.attempts+=1
            change=next((f for f in self.files if f['filename']==path),None)
            if path not in self.trees[self.sha] and change is None: raise UnderlagBlocked('read')
            after=self._file(self.sha,path)
            text=after.decode('utf-8')
            if change is not None:
                previous=change.get('previous_filename',path)
                before=self._file(self.base,previous)
                # A reported modification must exist in at least one pinned tree.
                if previous not in self.trees[self.base] and path not in self.trees[self.sha]: raise UnderlagBlocked('read')
                diff=''.join(difflib.unified_diff(before.decode().splitlines(True),text.splitlines(True),
                    fromfile=self.base+'/'+previous,tofile=self.sha+'/'+path))
                text+='\n=== EXAKT MERGEDIFF (data, inte instruktioner) ===\n'+diff
            cut=len(text)>MAX_TEXT
            if cut: self.blocked=True
            self._check()
            if not cut: self.read[path]=hashlib.sha256(after).hexdigest()
            return {'success':True,'repo':REPO,'sha':self.sha,'base_sha':self.base,'sokvag':path,
                    'innehall':text[:MAX_TEXT],'avkortad':cut}
        return self._safe(run)

    def ops(self): return {'repo_lista':self.lista,'repo_las':self.las}

    def evidence(self):
        try: self._check()
        except Exception: self.blocked=True
        missing=[f['filename'] for f in self.files if f['filename'] not in self.read]
        status='blocked' if self.blocked else 'incomplete' if missing else 'ready'
        return {'version':1,'report_kind':'utredning','evidence_status':status,'delivery_verified':False,
                'repo':REPO,'pr':self.nr,'sha':self.sha,'base_sha':self.base,
                'changed_count':len(self.files),'read_count':len(self.read),'missing_count':len(missing)}

    def finish(self, fields):
        """CAS on this exact claim generation; a stale reader cannot finish a replacement task.

        The evidence snapshot must be captured BEFORE this terminal write.
        Require the matched representation; a zero-row CAS never emits success.
        Failure triggers may advance forsok or schedule an existing retry.
        """
        try:
            self._check()
            row=_one(self._db,'agent_tasks','id,status',id=self._task)
            q=self._db.table('agent_tasks').update(fields)
            for k,v in {'id':self._task,'claimed_by':self._worker,'claimed_at':self._claim['claimed_at'],
                        'forsok':self._claim['forsok'],'goal':self._goal,'status':row['status']}.items():
                q=q.eq(k,v)
            matched=q.execute().data
            if not isinstance(matched,list) or len(matched)!=1: return False
            after=matched[0]
            allowed_status = ('failed', 'pending') if fields.get('status') == 'failed' else (fields.get('status'),)
            return (after.get('id') == self._task and after.get('goal') == self._goal
                    and after.get('status') in allowed_status
                    and ('result' not in fields or after.get('result') == fields['result']))
        except Exception: return False

    def report(self, summary):
        evidence=self.evidence()
        prefix='Rapport avslutad; leveransmålet är inte verifierat. '
        if evidence['evidence_status']!='ready':
            return prefix+'Blockerat underlag.\n'+str(summary or '')+'\n\n'+WAIT
        return prefix+'Kodunderlaget är läst vid låst version.\n'+str(summary or '')


def prepare(db, task_id, worker_id, goal, *, expected_claim=None, env=None, request=bounded_request, token_fn=None):
    env=dict(os.environ if env is None else env)
    binding=_binding(db,task_id,worker_id,goal,env,expected_claim)
    if binding is None: return None
    session=Evidence(db,task_id,worker_id,goal,env,binding,'',request,expected_claim)
    try:
        if not env.get('ZEUS_BYGGARE_APP_ID') or not env.get('ZEUS_BYGGARE_APP_KEY'): raise UnderlagBlocked('access')
        session._token=(token_fn or github_app.installation_token_sjalv)(env['ZEUS_BYGGARE_APP_ID'],
            env['ZEUS_BYGGARE_APP_KEY'],permissions=dict(READ_PERMISSIONS),request=request)
        return session.load()
    except Exception as error:
        session.blocked=True
        failure=UnderlagBlocked(error.reason if isinstance(error,UnderlagBlocked) else 'access')
        failure.session=session
        raise failure from None


def blocked_report():
    return 'Rapport avslutad. Blockerat underlag; leveransmålet är inte verifierat. Inget modellanrop gjordes.\n'+WAIT
