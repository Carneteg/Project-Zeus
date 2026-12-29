"""Trusted infrastructure allocation. No generated code, builds or paid account creation.

Each operation starts from a DB lease for an owner-approved project. Provider
responses and keys never become logs or stored error messages. Replays read
existing resources and refuse to adopt another project's root or marker.
"""
import base64
import hashlib
import html
import json
import os
from pathlib import Path
import re
from urllib.parse import quote

from cloud.preview_http import bounded_infrastructure_request as bounded_request, ResponseTooLarge, ResponseTimeout
from cloud.preview_flow import _uuid
from cloud.rpc_http import CloudRPC, HOST as SUPABASE_HOST
from cloud.publish_flow import DatabaseDenied
from cloud.publish_validate import _json
from cloud.github_app import AppTokenError, installation_token, installation_token_import, IMPORT_READ_PERMISSIONS

REPO = 'Carneteg/zeus-produkter'
PROVISIONING_APPROVED = True  # owner request 2026-10-20; reviewed infrastructure only


class Blocked(Exception):
    # reason: 237, a short fixed text for the owner (never a provider message, key or token).
    # atgard: 237, set only when the owner can act (install the app, choose the repository or the read depth);
    # every other hindrance is technical and is retried without a question.
    def __init__(self, service, code, status=None, reason=None, atgard=None, kind=None):
        self.service, self.code, self.status, self.reason, self.atgard = service, code, status, reason, atgard
        self.kind = kind
        super().__init__('Infrastructure preparation blocked')


class API:
    def __init__(self, service, token, request=bounded_request):
        if (not isinstance(token, str) or not token or len(token) > 8192
                or any(ord(c) <= 32 or ord(c) >= 127 for c in token)):
            raise Blocked(service, 'credentials')
        self.service, self._token, self.request = service, token, request

    def call(self, path, *, method='GET', data=None, maximum=65536):
        host = {'github': 'api.github.com', 'vercel': 'api.vercel.com'}[self.service]
        headers = {'Authorization': 'Bearer ' + self._token, 'Accept': 'application/json',
                   'Content-Type': 'application/json', 'User-Agent': 'Zeus-infrastructure'}
        if self.service == 'github':
            headers['X-GitHub-Api-Version'] = '2022-11-28'
        try:
            body = None if data is None else json.dumps(data, ensure_ascii=True).encode()
            status, raw = self.request(host, path, headers, maximum, method=method, body=body)
        except ResponseTooLarge:
            raise Blocked(self.service, 'configuration', reason='for_stort_svar: svaret överskred läsgränsen',
                          kind='for_stort_svar') from None
        except (ResponseTimeout, TimeoutError):
            raise Blocked(self.service, 'transport', reason='timeout: läsningen tog för lång tid',
                          kind='timeout') from None
        except Exception:
            raise Blocked(self.service, 'transport') from None
        # Also bound injected transports; JSON errors are not network errors.
        if isinstance(raw, (bytes, bytearray)) and len(raw) > maximum:
            raise Blocked(self.service, 'configuration', reason='for_stort_svar: svaret överskred läsgränsen',
                          kind='for_stort_svar')
        try:
            value = _json(b'{"data":' + raw + b'}', maximum + 24)['data']
        except Exception:
            if status >= 400:
                self.denied(status)
            raise Blocked(self.service, 'configuration', reason='json: svaret innehöll ogiltig JSON',
                          kind='json') from None
        return status, value

    def denied(self, status, value=None):
        # Provider messages are used only for bounded classification, never persisted.
        text = json.dumps(value, ensure_ascii=True).lower()[:65536]
        if status in (402, 413, 429, 507) or (status in (403, 422) and any(
                word in text for word in ('quota', 'rate_limit', 'rate limit', 'storage', 'limit_exceeded', 'plan_limit', 'too_many_projects', 'maximum number', 'repository limit', 'project limit', 'limit reached', 'no space', 'disk full'))):
            code = 'quota'
        elif status in (401, 403, 404):
            code = 'permission'
        elif status in (409, 422):
            code = 'conflict'
        elif status >= 500:
            code = 'unavailable'
        else:
            code = 'configuration'
        raise Blocked(self.service, code, status, kind='http_status')


JOB_KEYS = {'project_id','slug','repo','team_id','lease','run_id','existing_project'}


def identity(job):
    # 237: the job also says whether the repository is imported; older databases do not send the key.
    # 401: an optional 'mall' names the project template (MALLAR); older databases do not send it.
    if isinstance(job, dict) and 'mall' in job and job['mall'] not in MALLAR:
        raise Blocked('system', 'configuration')
    if (not isinstance(job, dict) or set(job) - {'mall'} not in (JOB_KEYS, JOB_KEYS | {'importerad'}, JOB_KEYS | {'importerad', 'repo_id'})
            or job.get('importerad', False) not in (True, False)
            or not (job.get('repo_id') is None or (isinstance(job['repo_id'], str) and re.fullmatch('[1-9][0-9]{0,19}', job['repo_id'])))
            or not _uuid(job['project_id']) or not _uuid(job['lease'])
            or not (imported_repo(job['repo']) if job.get('importerad') else
                    (job['repo'] == REPO or own_repo(job['repo'], job['slug'])))
            or type(job['run_id']) is not int or job['run_id'] <= 0
            or not isinstance(job['slug'], str) or not re.fullmatch('[a-z0-9][a-z0-9-]{1,28}[a-z0-9]', job['slug'])
            or not isinstance(job['team_id'], str) or not re.fullmatch('team_[A-Za-z0-9]+', job['team_id'])):
        raise Blocked('system', 'configuration')
    if job['existing_project'] is not None and (not isinstance(job['existing_project'], str)
            or not re.fullmatch('prj_[A-Za-z0-9]+', job['existing_project'])):
        raise Blocked('system', 'configuration')
    return job


def own_repo(repo, slug):
    """186: a project's own private repository <organisation>/<slug>, never under Carneteg."""
    match = isinstance(repo, str) and isinstance(slug, str) and re.fullmatch(
        r'([A-Za-z0-9][A-Za-z0-9-]{0,38})/([a-z0-9][a-z0-9-]{1,28}[a-z0-9])', repo)
    return bool(match) and match.group(1).lower() != 'carneteg' and match.group(2) == slug


def imported_repo(repo):
    """237: an existing repository the owner imported, <owner>/<name>; never Zeus own repositories."""
    match = isinstance(repo, str) and re.fullmatch(r'([A-Za-z0-9][A-Za-z0-9-]{0,38})/([A-Za-z0-9._-]{1,100})', repo)
    return (bool(match) and match.group(2) not in ('.', '..')
            and repo.lower() not in ('carneteg/project-zeus', 'carneteg/zeus-produkter'))


def _sha(value):
    return isinstance(value,str) and re.fullmatch('[0-9a-f]{40}',value) is not None


def allocate_root(gh, job, gate):
    """Reserve a missing root against a pinned tree; never commit onto an advanced HEAD.

    Contents PUT cannot atomically reserve a directory. A commit with exactly
    one reviewed parent plus a non-force ref update rejects concurrent commits.
    Existing owned roots need a no-op ref write probe, not just GET permission.
    """
    path='/repos/'+REPO
    marker={'schema':1,'project_id':job['project_id'],'slug':job['slug']}
    marker_path=path+'/contents/'+job['slug']+'/ZEUS-PROJECT.json'
    for _ in range(3):
        gate()
        status, branch=gh.call(path+'/git/ref/heads/main')
        head=branch.get('object',{}).get('sha') if isinstance(branch,dict) else None
        if status!=200 or not _sha(head):
            gh.denied(status,branch)
        status, content=gh.call(marker_path+'?ref='+head)
        if status==200:
            try:
                if content.get('type')!='file' or _json(base64.b64decode(content['content']),1024)!=marker:
                    raise ValueError()
            except Exception:
                raise Blocked('github','conflict') from None
            gate()
            # No new commit or data change; proves this token can currently write this ref.
            status, value=gh.call(path+'/git/refs/heads/main',method='PATCH',data={'sha':head,'force':False})
            if status in (409,422):
                continue
            if status!=200:
                gh.denied(status,value)
            if not isinstance(value,dict) or value.get('object',{}).get('sha')!=head:
                raise Blocked('github','transport')
            return head
        if status!=404:
            gh.denied(status,content)
        status, directory=gh.call(path+'/contents/'+job['slug']+'?ref='+head)
        if status==200:
            raise Blocked('github','conflict')
        if status!=404:
            gh.denied(status,directory)
        status, commit=gh.call(path+'/git/commits/'+head)
        base_tree=commit.get('tree',{}).get('sha') if isinstance(commit,dict) else None
        if status!=200 or not _sha(base_tree):
            raise Blocked('github','transport')
        gate()
        status, tree=gh.call(path+'/git/trees',method='POST',data={'base_tree':base_tree,'tree':[
            {'path':job['slug']+'/ZEUS-PROJECT.json','mode':'100644','type':'blob',
             'content':json.dumps(marker,sort_keys=True)+'\n'}]})
        tree_sha=tree.get('sha') if isinstance(tree,dict) else None
        if status!=201 or not _sha(tree_sha):
            gh.denied(status,tree)
        gate()
        status, candidate=gh.call(path+'/git/commits',method='POST',data={
            'message':'Allocate approved Zeus project '+job['slug'],'tree':tree_sha,'parents':[head]})
        candidate_sha=candidate.get('sha') if isinstance(candidate,dict) else None
        if status!=201 or not _sha(candidate_sha):
            gh.denied(status,candidate)
        gate()
        status, result=gh.call(path+'/git/refs/heads/main',method='PATCH',data={'sha':candidate_sha,'force':False})
        if status in (409,422):
            continue
        if status!=200:
            gh.denied(status,result)
        if not isinstance(result,dict) or result.get('object',{}).get('sha')!=candidate_sha:
            raise Blocked('github','transport')
        return candidate_sha
    raise Blocked('github','transport')


def prepare(job, *, rpc, github_token, vercel_token, request=bounded_request):
    job = identity(job)
    args = {'p_project':job['project_id'], 'p_lease':job['lease'], 'p_run_id':job['run_id']}

    def gate():
        fresh = rpc('zeus_projekt_infra_kontrollera', args)
        if fresh != job:
            raise Blocked('system', 'configuration')

    gate()
    gh = API('github', github_token(job, 'github') if callable(github_token) else github_token, request)
    if job.get('importerad'):
        return verify_import(job, gh=gh, gate=gate)
    if job['repo'] != REPO:
        return prepare_own(job, gh=gh, gate=gate, vercel_token=vercel_token, request=request)
    path = '/repos/' + REPO
    status, repo = gh.call(path)
    if status == 404:
        who_status, who = gh.call('/user')
        if who_status != 200 or not isinstance(who, dict) or who.get('login') != 'Carneteg':
            raise Blocked('github','permission',who_status)
        gate()
        status, created = gh.call('/user/repos', method='POST', data={
            'name':'zeus-produkter', 'private':True, 'auto_init':True,
            'description':'Privat källkod för digitala produkter byggda av Zeus.'})
        # Even a conflict or uncertain earlier creation is reconciled by name.
        if status not in (201, 422):
            gh.denied(status, created)
        status, repo = gh.call(path)
    if status != 200:
        gh.denied(status, repo)
    if (not isinstance(repo, dict) or repo.get('full_name') != REPO or repo.get('private') is not True
            or repo.get('archived') or repo.get('disabled') or repo.get('default_branch') != 'main'
            or type(repo.get('id')) is not int or repo['id'] <= 0):
        raise Blocked('github', 'configuration')
    if isinstance(repo.get('permissions'),dict) and repo['permissions'].get('push') is False:
        raise Blocked('github','permission',403)
    status, branch = gh.call(path + '/git/ref/heads/main')
    if status == 404:
        gate()
        status, result = gh.call(path + '/contents/README.md', method='PUT', data={
            'message':'Initialize Zeus product build repository',
            'content':base64.b64encode(b'# Zeus products\nPrivate product sources.\n').decode(), 'branch':'main'})
        if status not in (201, 409, 422):
            gh.denied(status, result)
        status, branch = gh.call(path + '/git/ref/heads/main')
    if status != 200:
        gh.denied(status, branch)
    sha=allocate_root(gh,job,gate)

    gate()
    token = vercel_token(job, 'vercel') if callable(vercel_token) else vercel_token
    vc = API('vercel', token, request)
    project_name = 'zeus-' + job['slug']
    query = '?teamId=' + job['team_id']
    status, project = vc.call('/v9/projects/' + (job['existing_project'] or project_name) + query)
    if status == 404 and not job['existing_project']:
        gate()
        status, result = vc.call('/v11/projects' + query, method='POST', data={
            'name':project_name,'framework':None,'gitRepository':{'type':'github','repo':REPO},
            'rootDirectory':job['slug'],'publicSource':False,
            'commandForIgnoringBuildStep':'git diff --quiet HEAD^ HEAD .'})
        if status not in (200, 201, 409):
            vc.denied(status, result)
        status, project = vc.call('/v9/projects/' + project_name + query)
    if status != 200:
        vc.denied(status, project)
    link = project.get('link', {}) if isinstance(project, dict) else {}
    if (not isinstance(project, dict) or project.get('name') != project_name
            or project.get('accountId') != job['team_id'] or project.get('rootDirectory') != job['slug']
            or link.get('type') != 'github' or link.get('org') != 'Carneteg' or link.get('repo') != 'zeus-produkter'
            or str(link.get('repoId')) != str(repo['id'])
            or not isinstance(project.get('id'), str) or not re.fullmatch('prj_[A-Za-z0-9]+',project['id'])):
        raise Blocked('vercel', 'conflict')
    gate()
    return {'status':'klar','repo_id':str(repo['id']),'repo_sha':sha,'vercel_project':project['id']}


def import_token(owner, name, app_id, app_key, **kwargs):
    """237: the read-only token for an imported repository. An app that is not installed on the repository is a
    visible permission hindrance (404), not a generic credentials failure."""
    try:
        return installation_token_import(owner, name, app_id, app_key, **kwargs)
    except AppTokenError as error:
        if error.args and error.args[0] == 'not_installed':
            raise Blocked('github', 'permission', 404,
                          'GitHub svarade 404: appen Zeus byggare är inte installerad på ' + owner + '/' + name,
                          'installera_app') from None
        raise Blocked('github', 'credentials', None,
                      'ingen läsnyckel för ' + owner + '/' + name + ' (appen Zeus byggare)') from None


def _ref_path(branch):
    """A default branch as GitHub reports it, checked with git's own rules for a branch name (git check-ref-format)
    and URL-encoded for the request, so that every valid name can be read and nothing else reaches the path."""
    if (not isinstance(branch, str) or not 1 <= len(branch) <= 200 or branch == '@'
            or branch.startswith(('/', '-')) or branch.endswith(('/', '.')) or '..' in branch or '//' in branch
            or '@{' in branch or any(ord(c) < 32 or ord(c) == 127 or c in ' ~^:?*[\\' for c in branch)
            or any(part.startswith('.') or part.endswith('.lock') for part in branch.split('/'))):
        raise Blocked('github', 'configuration')
    return quote(branch, safe='/')


def verify_import(job, *, gh, gate):
    """237: an imported repository is only verified. Read the repository and the head of its default branch with
    the app's read-only token. Nothing is created, seeded, written or bound to Vercel, whatever the answers are."""
    path = '/repos/' + job['repo']
    status, repo = gh.call(path)
    if status != 200:
        gh.denied(status, repo)
    check_import_repo(job, repo)
    # 237: a repository with the same name but another id is another repository; never adopted.
    if job.get('repo_id') is not None and str(repo['id']) != job['repo_id']:
        raise Blocked('github', 'conflict', None, job['repo'] + ' har bytts ut (annat repo_id än vid importen)', 'valj_repo')
    branch = _ref_path(repo.get('default_branch'))
    status, ref = gh.call(path + '/git/ref/heads/' + branch)
    head = ref.get('object', {}).get('sha') if isinstance(ref, dict) else None
    if status != 200 or not _sha(head):
        gh.denied(status, ref)
    gate()
    return {'status': 'klar', 'repo_id': str(repo['id']), 'repo_sha': head}


def check_import_repo(job, repo):
    """237: the repository is the one the owner named, owned by that account, not a fork and not archived."""
    owner = repo.get('owner') if isinstance(repo, dict) else None
    if (not isinstance(repo, dict) or not isinstance(repo.get('full_name'), str)
            or repo['full_name'].lower() != job['repo'].lower()
            or type(repo.get('id')) is not int or repo['id'] <= 0):
        raise Blocked('github', 'configuration', None, 'GitHub gav ett annat repo än ' + job['repo'], 'valj_repo')
    if repo.get('fork') is not False:
        raise Blocked('github', 'configuration', None, job['repo'] + ' är en fork (eller okänt); bara ägarens egna repon', 'valj_repo')
    if repo.get('archived') or repo.get('disabled'):
        raise Blocked('github', 'configuration', None, job['repo'] + ' är arkiverat eller avstängt', 'valj_repo')
    if (not isinstance(owner, dict) or not isinstance(owner.get('login'), str)
            or owner['login'].lower() != job['repo'].split('/')[0].lower()):
        raise Blocked('github', 'configuration', None, 'ägaren av ' + job['repo'] + ' stämmer inte med importen', 'valj_repo')


# ================================================================ 237: projektets underlag, skrivskyddat

UNDERLAG_JOB_KEYS = {'project_id', 'lease', 'run_id', 'omgang', 'repo', 'repo_id', 'importerad', 'djup', 'las_forst', 'filer'}
UTDRAG_MAX = 12000
RPC_MAX = 36000
MAX_FILES = 40
# 237: the deep read (djup) reads every text file in the repository within these bounds, the same as the database's
# (600 excerpts, 600 000 characters per round). Large files are split into parts that overlap by more than the
# longest quotation the database accepts (300 characters), so that every quotation fits in one part.
DJUP_MAX_FILES = 600
DJUP_MAX_CHARS = 600000
DJUP_FILE_MAX_BYTES = 200_000
DJUP_PART = 11000
DJUP_OVERLAP = 400
DJUP_MAX_PARTS = 20
TEXT_SUFFIXES = ('.md', '.mdx', '.txt', '.rst', '.adoc', '.json', '.jsonc', '.yml', '.yaml', '.toml', '.ini', '.cfg',
                 '.py', '.js', '.jsx', '.mjs', '.cjs', '.ts', '.tsx', '.mts', '.cts', '.vue', '.svelte', '.astro',
                 '.html', '.htm', '.css', '.scss', '.sass', '.less', '.sql', '.sh', '.bash', '.ps1', '.rb', '.go',
                 '.rs', '.java', '.kt', '.kts', '.swift', '.m', '.h', '.c', '.cc', '.cpp', '.hpp', '.cs', '.php',
                 '.graphql', '.gql', '.prisma', '.proto', '.xml', '.svg', '.env.example', '.gitignore', '.dockerignore')
TEXT_NAMES = ('Dockerfile', 'Makefile', 'Procfile', 'LICENSE', 'CNAME', '.nvmrc', '.npmrc', '.editorconfig')
LOCK_FILES = ('package-lock.json', 'yarn.lock', 'pnpm-lock.yaml', 'bun.lockb', 'Cargo.lock', 'poetry.lock',
              'Gemfile.lock', 'composer.lock', 'go.sum', 'uv.lock')
DEPENDENCY_FILES = ('package.json', 'app.json', 'app.config.js', 'app.config.ts', 'eas.json', 'requirements.txt',
                    'pyproject.toml', 'Cargo.toml', 'go.mod', 'Gemfile', 'composer.json', 'deno.json')
TREE_SKIP = ('node_modules/', '.git/', 'vendor/', 'dist/', 'build/', '.expo/', 'Pods/', 'wiki/images/')
STORAGE_BUCKET = 'zeus-projektfiler'


def underlag_identity(job):
    if (not isinstance(job, dict) or set(job) != UNDERLAG_JOB_KEYS or not _uuid(job['project_id'])
            or not _uuid(job['lease']) or type(job['run_id']) is not int or job['run_id'] <= 0
            or type(job['omgang']) is not int or job['omgang'] <= 0 or job['importerad'] not in (True, False)
            or job['djup'] not in ('standard', 'djup')
            or not (job['repo'] is None or imported_repo(job['repo']))
            or (job['importerad'] and job['repo'] is None)
            or (job['repo'] is not None and not (isinstance(job['repo_id'], str) and re.fullmatch('[1-9][0-9]{0,19}', job['repo_id'])))
            or (job['repo'] is None and job['repo_id'] is not None)
            or not isinstance(job['las_forst'], list) or not 1 <= len(job['las_forst']) <= 12
            or not all(isinstance(x, str) and re.fullmatch(r'[A-Za-z0-9_][A-Za-z0-9_./-]{0,199}', x) and '..' not in x
                       for x in job['las_forst'])
            or not isinstance(job['filer'], list) or len(job['filer']) > 25):
        raise Blocked('system', 'configuration')
    for f in job['filer']:
        if (not isinstance(f, dict) or set(f) != {'id', 'filnamn', 'storage_sokvag', 'typ', 'sha256'}
                or not _uuid(f['id']) or f['typ'] not in ('txt', 'md', 'pdf', 'docx')
                or not isinstance(f['sha256'], str) or not re.fullmatch('[0-9a-f]{64}', f['sha256'])
                or not isinstance(f['storage_sokvag'], str)
                or not f['storage_sokvag'].startswith(job['project_id'] + '/')
                or not re.fullmatch(r'[0-9a-f-]{36}/[0-9a-f-]{36}/[A-Za-z0-9][A-Za-z0-9._-]{0,199}', f['storage_sokvag'])
                or not isinstance(f['filnamn'], str) or not 1 <= len(f['filnamn']) <= 200):
            raise Blocked('system', 'configuration')
    return job


def _utdrag(kalla, sokvag, text, sha=None, last=True, avkortad=False, del_=1):
    text = (text or '').replace('\x00', '')
    if len(text) > UTDRAG_MAX:
        text, avkortad = text[:UTDRAG_MAX], True
    return {'kalla': kalla, 'sokvag': sokvag[:300], 'sha': sha or '', 'text': text, 'last': bool(last and text.strip()),
            'avkortad': avkortad, 'del': del_}


def _escaped(c):
    return 1 if ' ' <= c <= '~' and c not in '"\\' else (12 if ord(c) > 0xFFFF else 6)


def _parts(text):
    """237 (djup): split a large file into overlapping parts of at most DJUP_PART characters and an RPC-safe escaped
    size (non-ASCII text is escaped in the request); True when the file was longer than the parts."""
    budget = RPC_MAX - 2000
    out, start = [], 0
    while start < len(text) and len(out) < DJUP_MAX_PARTS:
        end, size = start, 0
        while end < len(text) and end - start < DJUP_PART:
            size += _escaped(text[end])
            if size > budget:
                break
            end += 1
        out.append(text[start:end])
        if end >= len(text):
            return out, False
        start = max(end - DJUP_OVERLAP, start + 1)
    return out, start < len(text)


def is_text_path(path):
    name = path.rsplit('/', 1)[-1]
    if name in LOCK_FILES or name.endswith('.min.js') or name.endswith('.min.css') or name.endswith('.map'):
        return False
    return name in TEXT_NAMES or name.lower().endswith(TEXT_SUFFIXES)


def _fits(project, fil):
    """Shorten the excerpt until the RPC body stays within the transport's bound (ASCII-escaped JSON)."""
    while len(json.dumps({'p_project': project, 'p_fil': fil}, ensure_ascii=True)) > RPC_MAX and fil['text']:
        fil = dict(fil, text=fil['text'][:int(len(fil['text']) * 0.8)], avkortad=True)
    return fil


def docx_text(data):
    import html
    import io
    import zipfile
    try:
        with zipfile.ZipFile(io.BytesIO(data)) as z:
            info = z.getinfo('word/document.xml')
            if info.file_size > 20_000_000:
                raise ValueError()
            xml = z.read(info).decode('utf-8', 'replace')
    except Exception:
        return ''
    xml = re.sub(r'</w:p>', '\n', xml)
    return html.unescape(re.sub(r'<[^>]+>', '', xml))


def file_text(data, typ):
    if typ in ('txt', 'md'):
        try:
            return data.decode('utf-8-sig')
        except UnicodeDecodeError:
            return data.decode('cp1252', 'replace')
    if typ == 'docx':
        return docx_text(data)
    return ''  # pdf: not extracted in the infrastructure job (no dependencies); listed as unreadable.


def collect(job, *, gh, storage):
    """The project's own material, read-only: the owner's files, the read-first files, dependency files, the
    file structure and recent commits. Returns excerpts; never writes to the repository."""
    out = []
    for f in job['filer']:
        data = storage(f['storage_sokvag'])
        if data is None or hashlib.sha256(data).hexdigest() != f['sha256']:
            out.append(_utdrag('agarfil', 'agarfil/' + f['filnamn'], '', f['sha256'], last=False))
            continue
        # Owner requirements often end beyond the first 12k characters. Use
        # the same overlapping, transport-safe parts as the deep repo read.
        # Never mark a partial owner document as a successful complete read.
        text = file_text(data, f['typ']).replace('\x00', '')
        if job['djup'] != 'djup':
            fil = _utdrag('agarfil', 'agarfil/' + f['filnamn'], text, f['sha256'])
            if fil['avkortad'] or _fits(job['project_id'], fil) != fil:
                raise Blocked('system', 'configuration', None,
                              'Ägarfilen kräver flera delar; välj djup läsning eller dela upp filen.')
            out.append(fil)
            continue
        parts, cut = _parts(text)
        if cut:
            raise Blocked('system', 'configuration', None,
                          'En ägarfil är för stor för fullständig läsning; dela upp filen.')
        for i, part in enumerate(parts or [''], 1):
            out.append(_utdrag('agarfil', 'agarfil/' + f['filnamn'], part, f['sha256'], del_=i))
    if gh is not None and job['repo']:
        path = '/repos/' + job['repo']
        status, repo = gh.call(path)
        if status != 200:
            gh.denied(status, repo)
        if job['importerad']:
            check_import_repo(job, repo)
        elif not isinstance(repo, dict) or not isinstance(repo.get('full_name'), str) \
                or repo['full_name'].lower() != job['repo'].lower():
            raise Blocked('github', 'configuration', None, 'GitHub gav ett annat repo än ' + job['repo'])
        if str(repo.get('id')) != job['repo_id']:
            raise Blocked('github', 'conflict', None, job['repo'] + ' har ett annat repo_id än vid importen', 'valj_repo')
        status, ref = gh.call(path + '/git/ref/heads/' + _ref_path(repo.get('default_branch')))
        head = ref.get('object', {}).get('sha') if isinstance(ref, dict) else None
        if status != 200 or not _sha(head):
            gh.denied(status, ref)
        # 237 (Qodo #560, fynd 5): filstrukturen och commitarna är en del av underlaget. Ett fel från GitHub är ett
        # hinder som för innehållet, aldrig en tyst lucka i en omgång som annars räknas som klar.
        status, tree = gh.call(path + '/git/trees/' + head + '?recursive=1', maximum=4_000_000)
        if status != 200 or not isinstance(tree, dict) or not isinstance(tree.get('tree'), list):
            gh.denied(status, tree)
        if job['djup'] == 'djup' and tree.get('truncated') is not False:
            # Qodo #560: a truncated tree is not the whole repository; a deep read on it would look complete.
            raise Blocked('github', 'configuration', None,
                          'GitHub gav ett avkortat filträd för ' + job['repo'] + '; djup läsning går inte, välj standard',
                          'valj_djup')
        paths, blobs = [], {}
        for t in tree['tree']:
            if (isinstance(t, dict) and t.get('type') == 'blob' and isinstance(t.get('path'), str)
                    and not any(t['path'].startswith(x) for x in TREE_SKIP) and '/node_modules/' not in t['path']):
                paths.append(t['path'])
                blobs[t['path']] = t
        out.append(_utdrag('struktur', '(struktur)', '\n'.join(paths[:1500]), tree.get('sha') if _sha(tree.get('sha')) else None,
                           avkortad=len(paths) > 1500 or bool(tree.get('truncated'))))
        status, commits = gh.call(path + '/commits?sha=' + head + '&per_page=15', maximum=1_000_000)
        if status != 200 or not isinstance(commits, list):
            gh.denied(status, commits)
        rows = []
        for c in commits[:15]:
            if isinstance(c, dict) and _sha(c.get('sha')) and isinstance(c.get('commit'), dict):
                msg = str(c['commit'].get('message') or '').split('\n', 1)[0][:200]
                when = str((c['commit'].get('committer') or {}).get('date') or '')[:20]
                rows.append(c['sha'][:7] + ' ' + when + ' ' + msg)
        out.append(_utdrag('commits', '(commits)', '\n'.join(rows)))
        wanted = list(dict.fromkeys(job['las_forst'] + ['README.md'] + [d for d in DEPENDENCY_FILES if d in paths]))
        selected = wanted[:max(0, MAX_FILES - len(out))]
        for name in selected:
            status, content = gh.call(path + '/contents/' + quote(name, safe='/') + '?ref=' + head, maximum=1_500_000)
            if status == 200 and isinstance(content, dict) and content.get('type') == 'file' \
                    and content.get('encoding') == 'base64':
                try:
                    data = base64.b64decode(content.get('content') or '')
                except Exception:
                    data = b''
                out.append(_utdrag('repo', name, data.decode('utf-8', 'replace'),
                                   content.get('sha') if _sha(content.get('sha')) else None))
            elif status in (404, 200):
                out.append(_utdrag('repo', name, '', last=False))
            else:
                gh.denied(status, content)
        if job['djup'] == 'djup':
            out += deep_read(path, head, paths, blobs, gh, set(selected), out)
    limit = DJUP_MAX_FILES if job['djup'] == 'djup' else MAX_FILES
    if len(out) > limit or (job['djup'] == 'djup' and sum(len(u['text']) for u in out) > DJUP_MAX_CHARS):
        # collect() returns the full set before run_underlag_one sends its
        # first excerpt. Reject the actual combined payload, not a guessed
        # reservation that also blocks otherwise valid owner-only reads.
        raise Blocked('system', 'configuration', None,
                      'Det samlade underlaget ryms inte i en fullständig läsning; dela upp underlaget.')
    return out


def deep_read(path, head, paths, blobs, gh, done, already):
    """237 (djup): every text file within the bounds, read-only through the blob API, large files in parts."""
    out = []
    chars = sum(len(u['text']) for u in already)
    count = len(already)
    # Requirements must precede large source trees within the existing shared
    # bound. GitHub's path order can exhaust it before reaching docs/.
    def documentation(name):
        return name.startswith('docs/') and name.lower().endswith(('.md', '.txt', '.rst'))

    for name in sorted(paths, key=lambda name: not documentation(name)):
        if name in done or not is_text_path(name):
            continue
        blob = blobs.get(name) or {}
        size, sha = blob.get('size'), blob.get('sha')
        if type(size) is not int or size > DJUP_FILE_MAX_BYTES or not _sha(sha):
            if documentation(name):
                raise Blocked('system', 'configuration', None,
                              'Dokumentationen kan inte läsas fullständigt; dela upp underlaget.')
            continue
        if count >= DJUP_MAX_FILES or chars >= DJUP_MAX_CHARS:
            if documentation(name):
                raise Blocked('system', 'configuration', None,
                              'Dokumentationen ryms inte i en fullständig läsning; dela upp underlaget.')
            break
        status, content = gh.call(path + '/git/blobs/' + sha, maximum=int(size * 1.4) + 4096)
        if status != 200 or not isinstance(content, dict) or content.get('encoding') != 'base64':
            if documentation(name) or status in (401, 403):
                gh.denied(status, content)
            continue
        try:
            data = base64.b64decode(content.get('content') or '')
        except Exception:
            if documentation(name):
                raise Blocked('system', 'configuration', None,
                              'Dokumentationen kunde inte avkodas fullständigt.')
            continue
        if b'\x00' in data[:8000]:
            if documentation(name):
                raise Blocked('system', 'configuration', None,
                              'Dokumentationen innehåller binär data och kunde inte läsas.')
            continue  # binary despite the name
        parts, cut = _parts(data.decode('utf-8', 'replace'))
        if documentation(name) and (cut or count + len(parts) > DJUP_MAX_FILES
                                   or chars + sum(map(len, parts)) > DJUP_MAX_CHARS):
            raise Blocked('system', 'configuration', None,
                          'Dokumentationen ryms inte i en fullständig läsning; dela upp underlaget.')
        for i, part in enumerate(parts, 1):
            if count >= DJUP_MAX_FILES or chars + len(part) > DJUP_MAX_CHARS:
                break
            out.append(_utdrag('repo', name, part, sha, avkortad=cut and i == len(parts), del_=i))
            count, chars = count + 1, chars + len(part)
    return out


def run_underlag_one(*, run_id, rpc, github_token, storage, request=bounded_request):
    job = rpc('zeus_projekt_underlag_ta', {'p_run_id': run_id})
    if job is None:
        return {'status': 'tom_ko'}
    args = {'p_project': job.get('project_id'), 'p_lease': job.get('lease'), 'p_run_id': run_id}
    failure_kind = None
    try:
        job = underlag_identity(job)
        gh = API('github', github_token(job), request) if job['repo'] else None
        for fil in collect(job, gh=gh, storage=storage):
            rpc('zeus_projekt_underlag_fil', dict(args, p_fil=_fits(job['project_id'], fil)))
        result = {'status': 'klar', 'code': None}
    except Blocked as error:
        # 237: the reason is shown to the owner; a fixed text from this module, never a provider message.
        result = {'status': 'blockerad', 'code': error.code}
        failure_kind = error.kind
        reason = error.reason or (('GitHub svarade ' + str(error.status) + ' på ' + str(job.get('repo')))
                                  if error.status else None)
        if isinstance(reason, str) and len(reason.strip()) >= 3:
            result['orsak'] = reason.strip()[:200]
        # Only what the owner can do becomes a question: an app that cannot see the repository (403/404 from
        # GitHub), or the repository or read depth to choose. A 401 is an invalid or expired token that the workflow
        # mints itself: technical, like quota, keys and transport, and retried without a question.
        atgard = error.atgard or ('installera_app' if error.code == 'permission' and error.service == 'github'
                                  and error.status in (403, 404) else None)
        if atgard:
            result['atgard'] = atgard
    try:
        receipt = rpc('zeus_projekt_underlag_klar', dict(args, p_result=result))
    except DatabaseDenied:
        # No readable excerpt at all: a durable, visible hindrance, not a loop.
        receipt = rpc('zeus_projekt_underlag_klar', dict(args, p_result={'status': 'blockerad', 'code': 'configuration'}))
    if not isinstance(receipt, dict) or receipt.get('project_id') != job.get('project_id'):
        raise Blocked('system', 'transport')
    if failure_kind is not None and receipt.get('status') == 'blockerad':
        return dict(receipt, felklass=failure_kind)
    return receipt


MALL = Path(__file__).resolve().parents[1] / 'projektmall'
MALL_MAX = 64000
# 401: the project templates by name. Builder 4 (projektmall/ and the workflows) adds templates here and fills
# mall_for_plan; this module only seeds the template the job names, and an unknown name is refused.
MALLAR = {'statisk': MALL}


def mall_for_plan(plan):
    """401: the template name (a key in MALLAR) for an approved build plan (zeus_byggplaner: 'delar', 'motivering').

    Always 'statisk': the repository is seeded before the first plan exists (383), so there is no plan to choose from.
    What a later plan needs beyond the static template (a database, functions) is added when the order that needs it
    is built, see cloud/grund.py. Never raises."""
    return 'statisk'


def mall_rot(mall):
    """401: the directory of a named template; an unknown name is a configuration error, never a fallback."""
    if not isinstance(mall, str) or mall not in MALLAR:
        raise Blocked('system', 'configuration')
    return MALLAR[mall]


def template_files(slug, root=MALL, *, avsandare=None):
    """Projektmallen (projektmall/) som (sökväg, text) med projektets slug insatt. Bara vanliga
    textfiler; inga symlänkar, och hela mallen ryms i ett enda anrop."""
    if not isinstance(slug, str) or not re.fullmatch('[a-z0-9][a-z0-9-]{1,28}[a-z0-9]', slug):
        raise Blocked('github', 'configuration')
    if avsandare is None:
        avsandare = os.environ.get('ZEUS_AVSANDARE', '')
    namn = html.escape(avsandare.strip())
    files, total = [], 0
    for p in sorted(Path(root).rglob('*')):
        if p.is_symlink():
            raise Blocked('system', 'configuration')
        if not p.is_file():
            continue
        rel = p.relative_to(root).as_posix()
        if rel == 'ZEUS-PROJECT.json' or '..' in rel.split('/'):
            raise Blocked('system', 'configuration')
        text = p.read_text(encoding='utf-8').replace('{{slug}}', slug)
        if rel.endswith('.html'):
            text = text.replace('{{avsandare}}', namn)
        total += len(text.encode())
        files.append((rel, text))
    if not files or total > MALL_MAX or not any(r == '.github/workflows/ci.yml' for r, _ in files):
        raise Blocked('system', 'configuration')
    return files


def seed_template(gh, path, job, marker, gate, *, skip_ci=False):
    """Steg 3: projektmarkören och projektmallen (CI, prov, ORDER.md) i en commit ovanpå den enda
    initiala commiten, med en ref-uppdatering utan force. Byggets nycklar kan aldrig ändra CI;
    bara provisioneringen har behörigheten Workflows."""
    gate()
    status, branch = gh.call(path + '/git/ref/heads/main')
    head = branch.get('object', {}).get('sha') if isinstance(branch, dict) else None
    if status != 200 or not _sha(head):
        gh.denied(status, branch)
    status, commit = gh.call(path + '/git/commits/' + head)
    base_tree = commit.get('tree', {}).get('sha') if isinstance(commit, dict) else None
    if status != 200 or not _sha(base_tree):
        raise Blocked('github', 'transport')
    entries = [{'path': rel, 'mode': '100644', 'type': 'blob', 'content': text}
               for rel, text in template_files(job['slug'], mall_rot(job.get('mall') or 'statisk'))]
    entries.append({'path': 'ZEUS-PROJECT.json', 'mode': '100644', 'type': 'blob',
                    'content': json.dumps(marker, sort_keys=True) + '\n'})
    gate()
    status, tree = gh.call(path + '/git/trees', method='POST', data={'base_tree': base_tree, 'tree': entries})
    tree_sha = tree.get('sha') if isinstance(tree, dict) else None
    if status != 201 or not _sha(tree_sha):
        gh.denied(status, tree)
    gate()
    status, candidate = gh.call(path + '/git/commits', method='POST', data={
        'message': ('Bind repository to approved Zeus project ' + job['slug'] + ' (projektmall 1)'
                    + (' [skip ci]' if skip_ci else '')),
        'tree': tree_sha, 'parents': [head]})
    candidate_sha = candidate.get('sha') if isinstance(candidate, dict) else None
    if status != 201 or not _sha(candidate_sha):
        gh.denied(status, candidate)
    gate()
    status, result = gh.call(path + '/git/refs/heads/main', method='PATCH',
                             data={'sha': candidate_sha, 'force': False})
    if status in (409, 422):
        raise Blocked('github', 'conflict')
    if status != 200:
        gh.denied(status, result)
    if not isinstance(result, dict) or result.get('object', {}).get('sha') != candidate_sha:
        raise Blocked('github', 'transport')
    return candidate_sha


def prepare_own_repo(job, *, gh, gate, setup_token=None):
    """Prepare the project's own private repository.

    The repository is created in the organisation only when missing. An existing repository is
    adopted only if its root marker names this project, or if it still holds nothing but the
    initial commit (a replay after a crash between creation and marker). Nothing is ever forced.
    """
    org, name = job['repo'].split('/')
    path = '/repos/' + job['repo']
    pinned_repo_id = job.get('repo_id')
    marker = {'schema': 1, 'project_id': job['project_id'], 'slug': job['slug']}
    description = 'Privat källkod för ett projekt som Zeus bygger.'
    if setup_token is not None:
        description += ' Zeus setup ' + setup_token
    status, repo = gh.call(path)
    if status == 404:
        if pinned_repo_id is not None:
            raise Blocked('github', 'conflict')
        gate()
        status, created = gh.call('/orgs/' + org + '/repos', method='POST', data={
            'name': name, 'private': True, 'auto_init': True, 'has_wiki': False,
            'description': description})
        if status not in (201, 422):
            gh.denied(status, created)
        status, repo = gh.call(path)
    if status != 200:
        gh.denied(status, repo)
    if (not isinstance(repo, dict) or repo.get('full_name') != job['repo'] or repo.get('private') is not True
            or repo.get('archived') or repo.get('disabled') or repo.get('default_branch') != 'main'
            or type(repo.get('id')) is not int or repo['id'] <= 0):
        raise Blocked('github', 'configuration')
    if pinned_repo_id is not None and str(repo['id']) != pinned_repo_id:
        raise Blocked('github', 'conflict')
    status, content = gh.call(path + '/contents/ZEUS-PROJECT.json?ref=main')
    if status == 200:
        try:
            if content.get('type') != 'file' or _json(base64.b64decode(content['content']), 1024) != marker:
                raise ValueError()
        except Exception:
            raise Blocked('github', 'conflict') from None
    elif status == 404:
        if pinned_repo_id is not None or (setup_token is not None and repo.get('description') != description):
            raise Blocked('github', 'conflict')
        status, commits = gh.call(path + '/commits?sha=main&per_page=2', maximum=1_000_000)
        if status != 200 or not isinstance(commits, list) or len(commits) != 1:
            raise Blocked('github', 'conflict')
        seed_template(gh, path, job, marker, gate, skip_ci=setup_token is not None)
        status, content = gh.call(path + '/contents/ZEUS-PROJECT.json?ref=main')
        try:
            if status != 200 or _json(base64.b64decode(content['content']), 1024) != marker:
                raise ValueError()
        except Exception:
            raise Blocked('github', 'conflict') from None
    else:
        gh.denied(status, content)
    status, branch = gh.call(path + '/git/ref/heads/main')
    head = branch.get('object', {}).get('sha') if isinstance(branch, dict) else None
    if status != 200 or not _sha(head):
        gh.denied(status, branch)

    gate()
    return str(repo['id']), head


def prepare_own(job, *, gh, gate, vercel_token, request):
    repo_id, head = prepare_own_repo(job, gh=gh, gate=gate)
    org, name = job['repo'].split('/')
    gate()
    token = vercel_token(job, 'vercel') if callable(vercel_token) else vercel_token
    vc = API('vercel', token, request)
    project_name = 'zeus-' + job['slug']
    query = '?teamId=' + job['team_id']
    status, project = vc.call('/v9/projects/' + (job['existing_project'] or project_name) + query)
    if status == 404 and not job['existing_project']:
        gate()
        status, result = vc.call('/v11/projects' + query, method='POST', data={
            'name': project_name, 'framework': None, 'gitRepository': {'type': 'github', 'repo': job['repo']},
            'publicSource': False})
        if status not in (200, 201, 409):
            vc.denied(status, result)
        status, project = vc.call('/v9/projects/' + project_name + query)
    if status != 200:
        vc.denied(status, project)
    link = project.get('link', {}) if isinstance(project, dict) else {}
    if (not isinstance(project, dict) or project.get('name') != project_name
            or project.get('accountId') != job['team_id'] or project.get('rootDirectory') not in (None, '')
            or link.get('type') != 'github' or link.get('org') != org or link.get('repo') != name
            or str(link.get('repoId')) != repo_id
            or not isinstance(project.get('id'), str) or not re.fullmatch('prj_[A-Za-z0-9]+', project['id'])):
        raise Blocked('vercel', 'conflict')
    gate()
    return {'status': 'klar', 'repo_id': repo_id, 'repo_sha': head, 'vercel_project': project['id']}


def run_one(*, run_id, rpc, github_token, vercel_token, request=bounded_request):
    job = rpc('zeus_projekt_infra_ta', {'p_run_id':run_id})
    if job is None:
        return {'status':'tom_ko'}
    try:
        result = prepare(job, rpc=rpc, github_token=github_token, vercel_token=vercel_token, request=request)
    except Blocked as error:
        result = {'status':'blockerad','service':error.service,'code':error.code,'http_status':error.status}
        # 237: the owner's action (install the app, choose the repository), only when this module set one. The
        # database checks it against the service, the code and the HTTP status; everything else is retried.
        if error.atgard in ('installera_app', 'valj_repo'):
            result['atgard'] = error.atgard
    # Failure to acknowledge is not retried blindly; lease expiry enables reconciliation.
    receipt = rpc('zeus_projekt_infra_resultat', {'p_project':job['project_id'],
        'p_lease':job['lease'],'p_run_id':run_id,'p_result':result})
    if (not isinstance(receipt,dict) or set(receipt)!={'project_id','status'}
            or receipt['project_id']!=job['project_id'] or receipt['status'] not in (result['status'],'blockerad')):
        raise Blocked('system','transport')
    return receipt


TJANST_JOB_KEYS = {'tjanst_id', 'project_id', 'team_id', 'vercel_project', 'env_namn', 'lease', 'run_id'}
TJANST_MAX = 8000


def tjanst_identity(job, run_id):
    """401: one claimed project service. Every field is checked before any key is read."""
    if (not isinstance(job, dict) or set(job) != TJANST_JOB_KEYS
            or not _uuid(job['tjanst_id']) or not _uuid(job['project_id']) or not _uuid(job['lease'])
            or type(job['run_id']) is not int or job['run_id'] != run_id
            or not isinstance(job['team_id'], str) or not re.fullmatch('team_[A-Za-z0-9]+', job['team_id'])
            or not isinstance(job['vercel_project'], str)
            or not re.fullmatch('prj_[A-Za-z0-9]+', job['vercel_project'])
            or not isinstance(job['env_namn'], str) or not re.fullmatch('[A-Z][A-Z0-9_]{1,63}', job['env_namn'])):
        raise Blocked('system', 'configuration')
    return job


def run_tjanst_env_one(*, run_id, rpc, request=bounded_request):
    """401: set one project service's secret as an encrypted environment variable in the project's own Vercel project.

    The database hands out one service under a lease (zeus_projekt_tjanst_ta_401). The Vercel key and the secret are
    read through the server for exactly that lease (zeus_projekt_tjanst_nyckel_401, zeus_projekt_tjanst_varde_401;
    Vault, audited without the value). The secret goes only into the request body to api.vercel.com: never into the
    repository, a log line, an exception text or the result, which carries a fixed code only."""
    job = rpc('zeus_projekt_tjanst_ta_401', {'p_run_id': run_id})
    if job is None:
        return {'status': 'tom_ko'}
    job = tjanst_identity(job, run_id)
    args = {'p_tjanst': job['tjanst_id'], 'p_lease': job['lease'], 'p_run_id': run_id}
    try:
        try:
            token = rpc('zeus_projekt_tjanst_nyckel_401', args)
            secret = rpc('zeus_projekt_tjanst_varde_401', args)
        except Blocked:
            raise
        except Exception:
            raise Blocked('system', 'credentials') from None
        if not isinstance(secret, str) or not 8 <= len(secret) <= TJANST_MAX:
            raise Blocked('system', 'credentials')
        vc = API('vercel', token, request)
        path = ('/v10/projects/' + job['vercel_project'] + '/env?upsert=true&teamId=' + job['team_id'])
        status, svar = vc.call(path, method='POST', data={
            'key': job['env_namn'], 'value': secret, 'type': 'encrypted', 'target': ['production', 'preview']})
        secret = None
        if status not in (200, 201):
            vc.denied(status, svar)
        result = {'ok': True}
    except Blocked as error:
        secret = None
        result = {'ok': False, 'service': error.service, 'code': error.code}
    except Exception:
        # Any other failure still ends the lease with a fixed code; the exception text is never kept (it could
        # quote the request body).
        secret = None
        result = {'ok': False, 'service': 'system', 'code': 'transport'}
    receipt = rpc('zeus_projekt_tjanst_resultat_401', {**args, 'p_resultat': result})
    if (not isinstance(receipt, dict) or receipt.get('tjanst_id') != job['tjanst_id']
            or receipt.get('status') != ('satt' if result['ok'] else 'fel')):
        raise Blocked('system', 'transport')
    return {'status': receipt['status'], 'tjanst_id': job['tjanst_id'],
            **({} if result['ok'] else {'code': result['code']})}


def run_planrepo_one(*, run_id, rpc, github_token, request=bounded_request):
    """383: repo and template only. Never call Vercel from this lease."""
    job = rpc('zeus_planrepo_ta_383', {'p_run_id': run_id})
    if job is None:
        return None
    if (not isinstance(job, dict) or set(job) != {'project_id', 'slug', 'repo', 'lease', 'run_id', 'setup_token'}
            or not _uuid(job['project_id']) or not _uuid(job['lease']) or not _uuid(job['setup_token'])
            or type(job['run_id']) is not int or job['run_id'] != run_id
            or not own_repo(job['repo'], job['slug'])):
        raise Blocked('system', 'configuration')
    args = {'p_project': job['project_id'], 'p_lease': job['lease'], 'p_run_id': run_id}

    def gate():
        if rpc('zeus_planrepo_kontrollera_383', args) != job:
            raise Blocked('system', 'configuration')

    try:
        gate()
        gh = API('github', github_token(job, 'github'), request)
        repo_id, sha = prepare_own_repo(job, gh=gh, gate=gate, setup_token=job['setup_token'])
        result = {'status': 'repo_klar', 'repo_id': repo_id, 'repo_sha': sha}
    except Blocked as error:
        result = {'status': 'blockerad', 'code': error.code}
    receipt = rpc('zeus_planrepo_resultat_383', dict(args, p_result=result))
    if receipt != {'project_id': job['project_id'], 'status': result['status']}:
        raise Blocked('system', 'transport')
    return receipt


def main():
    try:
        if (not PROVISIONING_APPROVED or os.environ.get('GITHUB_REPOSITORY') != 'Carneteg/Project-Zeus'
                or os.environ.get('GITHUB_REF') != 'refs/heads/main'):
            raise Blocked('system','configuration')
        run = int(os.environ.get('GITHUB_RUN_ID','0'))
        if run <= 0:
            raise Blocked('system','configuration')
        rpc = CloudRPC(api_key=os.environ.get('SUPABASE_SERVICE_ROLE_KEY',''))
        app_id, app_key = os.environ.get('ZEUS_BYGGARE_APP_ID',''), os.environ.get('ZEUS_BYGGARE_APP_KEY','')
        def token(job, kind):
            try:
                if kind=='github' and job.get('importerad'):
                    # 237: a read-only token for exactly the imported repository (the app installed on it).
                    owner, name = job['repo'].split('/')
                    return import_token(owner, name, app_id, app_key)
                if kind=='github' and job['repo']!=REPO:
                    # 186: a short-lived token from the GitHub App, installed only in the projects' organisation.
                    return installation_token(job['repo'].split('/')[0],
                        os.environ.get('ZEUS_BYGGARE_APP_ID',''), os.environ.get('ZEUS_BYGGARE_APP_KEY',''))
                if kind=='github' and os.environ.get('ZEUS_PRODUKTER_TOKEN'):
                    return os.environ['ZEUS_PRODUKTER_TOKEN']
                return rpc('zeus_projekt_infra_nyckel', {'p_project':job['project_id'],
                    'p_lease':job['lease'],'p_run_id':run,'p_kind':kind})
            except Blocked:
                raise
            except Exception:
                raise Blocked(kind,'credentials') from None
        # A bounded batch, no model calls and no generated-code execution.
        for _ in range(5):
            result = run_one(run_id=run, rpc=rpc,
                github_token=token,vercel_token=token)
            print(json.dumps(result, ensure_ascii=True))
            if result['status']=='tom_ko':
                break
        # 401: the projects' services (Stripe, e-mail, Supabase, API keys) into their own Vercel projects, from Vault
        # through the server. Before migration 401 is installed the RPC does not exist; nothing above is affected.
        try:
            for _ in range(5):
                result = run_tjanst_env_one(run_id=run, rpc=rpc)
                print(json.dumps({'tjanst': result['status'], **({'code': result['code']} if 'code' in result else {})},
                                 ensure_ascii=True))
                if result['status'] == 'tom_ko':
                    break
        except Exception:
            print('{"tjanst":"oklar"}')
        planrepo_failed = False
        try:
            for _ in range(5):
                result = run_planrepo_one(run_id=run, rpc=rpc, github_token=token)
                if result is None:
                    break
                print(json.dumps(result, ensure_ascii=True))
            rpc('zeus_planrepo_forlagg_383', {})
        except Exception:
            # The lease may have changed state. Leave repo work for reconciliation,
            # but keep collecting underlag for projects on the independent read path.
            planrepo_failed = True
            print('{"planrepo":"oklar","code":"infrastructure_transport_or_configuration"}')
        # 237: the projects' own material, read-only, for the baseline (a bounded batch).
        key = os.environ.get('SUPABASE_SERVICE_ROLE_KEY', '')
        def underlag_token(job):
            try:
                owner, name = job['repo'].split('/')
                if job['importerad']:
                    return import_token(owner, name, app_id, app_key)
                return installation_token(owner, app_id, app_key, permissions=IMPORT_READ_PERMISSIONS,
                                          repositories=[name])
            except Blocked:
                raise
            except Exception:
                raise Blocked('github', 'credentials', None, 'ingen läsnyckel för ' + job['repo'] + ' (appen Zeus byggare)') from None
        def storage(path):
            headers = {'apikey': key, 'Accept': 'application/octet-stream'}
            if not key.startswith('sb_secret_'):
                headers['Authorization'] = 'Bearer ' + key
            try:
                status, data = bounded_request(SUPABASE_HOST, '/storage/v1/object/' + STORAGE_BUCKET + '/' + quote(path, safe='/'),
                                               headers, 10_500_000)
            except Exception:
                return None
            return data if status == 200 else None
        # Before migration 237 is installed the RPCs do not exist; the infrastructure result above still stands.
        try:
            for _ in range(3):
                result = run_underlag_one(run_id=run, rpc=rpc, github_token=underlag_token, storage=storage)
                underlag_result = {'underlag': result.get('status')}
                if result.get('felklass') in ('for_stort_svar', 'timeout', 'json', 'http_status'):
                    underlag_result['felklass'] = result['felklass']
                print(json.dumps(underlag_result, ensure_ascii=True))
                if result['status']=='tom_ko':
                    break
        except Exception:
            print('{"underlag":"oklar"}')
        return 1 if planrepo_failed else 0
    except Exception:
        print('{"status":"oklar","code":"infrastructure_transport_or_configuration"}')
        return 1


if __name__=='__main__':
    raise SystemExit(main())
