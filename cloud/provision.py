"""Trusted infrastructure allocation. No generated code, builds or paid account creation.

Each operation starts from a DB lease for an owner-approved project. Provider
responses and keys never become logs or stored error messages. Replays read
existing resources and refuse to adopt another project's root or marker.
"""
import base64
import json
import os
from pathlib import Path
import re

from cloud.preview_http import bounded_infrastructure_request as bounded_request
from cloud.preview_flow import _uuid
from cloud.rpc_http import CloudRPC
from cloud.publish_validate import _json
from cloud.github_app import installation_token

REPO = 'Carneteg/zeus-produkter'
PROVISIONING_APPROVED = True  # owner request 2026-10-20; reviewed infrastructure only


class Blocked(Exception):
    def __init__(self, service, code, status=None):
        self.service, self.code, self.status = service, code, status
        super().__init__('Infrastructure preparation blocked')


class API:
    def __init__(self, service, token, request=bounded_request):
        if (not isinstance(token, str) or not token or len(token) > 8192
                or any(ord(c) <= 32 or ord(c) >= 127 for c in token)):
            raise Blocked(service, 'credentials')
        self.service, self._token, self.request = service, token, request

    def call(self, path, *, method='GET', data=None):
        host = {'github': 'api.github.com', 'vercel': 'api.vercel.com'}[self.service]
        headers = {'Authorization': 'Bearer ' + self._token, 'Accept': 'application/json',
                   'Content-Type': 'application/json', 'User-Agent': 'Zeus-infrastructure'}
        if self.service == 'github':
            headers['X-GitHub-Api-Version'] = '2022-11-28'
        try:
            body = None if data is None else json.dumps(data, ensure_ascii=True).encode()
            status, raw = self.request(host, path, headers, 65536, method=method, body=body)
            value = _json(b'{"data":' + raw + b'}', 65560)['data']
            return status, value
        except Exception:
            raise Blocked(self.service, 'transport') from None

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
        raise Blocked(self.service, code, status)


def identity(job):
    if (not isinstance(job, dict) or set(job) != {'project_id','slug','repo','team_id','lease','run_id','existing_project'}
            or not _uuid(job['project_id']) or not _uuid(job['lease'])
            or not (job['repo'] == REPO or own_repo(job['repo'], job['slug']))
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


MALL = Path(__file__).resolve().parents[1] / 'projektmall'
MALL_MAX = 48000


def template_files(slug, root=MALL):
    """Projektmallen (projektmall/) som (sökväg, text) med projektets slug insatt. Bara vanliga
    textfiler; inga symlänkar, och hela mallen ryms i ett enda anrop."""
    if not isinstance(slug, str) or not re.fullmatch('[a-z0-9][a-z0-9-]{1,28}[a-z0-9]', slug):
        raise Blocked('github', 'configuration')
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
        total += len(text.encode())
        files.append((rel, text))
    if not files or total > MALL_MAX or not any(r == '.github/workflows/ci.yml' for r, _ in files):
        raise Blocked('system', 'configuration')
    return files


def seed_template(gh, path, job, marker, gate):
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
               for rel, text in template_files(job['slug'])]
    entries.append({'path': 'ZEUS-PROJECT.json', 'mode': '100644', 'type': 'blob',
                    'content': json.dumps(marker, sort_keys=True) + '\n'})
    gate()
    status, tree = gh.call(path + '/git/trees', method='POST', data={'base_tree': base_tree, 'tree': entries})
    tree_sha = tree.get('sha') if isinstance(tree, dict) else None
    if status != 201 or not _sha(tree_sha):
        gh.denied(status, tree)
    gate()
    status, candidate = gh.call(path + '/git/commits', method='POST', data={
        'message': 'Bind repository to approved Zeus project ' + job['slug'] + ' (projektmall 1)',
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


def prepare_own(job, *, gh, gate, vercel_token, request):
    """186: the project's own private repository and a Vercel project bound to the whole repository.

    The repository is created in the organisation only when missing. An existing repository is
    adopted only if its root marker names this project, or if it still holds nothing but the
    initial commit (a replay after a crash between creation and marker). Nothing is ever forced.
    """
    org, name = job['repo'].split('/')
    path = '/repos/' + job['repo']
    marker = {'schema': 1, 'project_id': job['project_id'], 'slug': job['slug']}
    status, repo = gh.call(path)
    if status == 404:
        gate()
        status, created = gh.call('/orgs/' + org + '/repos', method='POST', data={
            'name': name, 'private': True, 'auto_init': True, 'has_wiki': False,
            'description': 'Privat källkod för ett projekt som Zeus bygger.'})
        if status not in (201, 422):
            gh.denied(status, created)
        status, repo = gh.call(path)
    if status != 200:
        gh.denied(status, repo)
    if (not isinstance(repo, dict) or repo.get('full_name') != job['repo'] or repo.get('private') is not True
            or repo.get('archived') or repo.get('disabled') or repo.get('default_branch') != 'main'
            or type(repo.get('id')) is not int or repo['id'] <= 0):
        raise Blocked('github', 'configuration')
    status, content = gh.call(path + '/contents/ZEUS-PROJECT.json?ref=main')
    if status == 200:
        try:
            if content.get('type') != 'file' or _json(base64.b64decode(content['content']), 1024) != marker:
                raise ValueError()
        except Exception:
            raise Blocked('github', 'conflict') from None
    elif status == 404:
        status, commits = gh.call(path + '/commits?sha=main&per_page=2')
        if status != 200 or not isinstance(commits, list) or len(commits) != 1:
            raise Blocked('github', 'conflict')
        seed_template(gh, path, job, marker, gate)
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
            or str(link.get('repoId')) != str(repo['id'])
            or not isinstance(project.get('id'), str) or not re.fullmatch('prj_[A-Za-z0-9]+', project['id'])):
        raise Blocked('vercel', 'conflict')
    gate()
    return {'status': 'klar', 'repo_id': str(repo['id']), 'repo_sha': head, 'vercel_project': project['id']}


def run_one(*, run_id, rpc, github_token, vercel_token, request=bounded_request):
    job = rpc('zeus_projekt_infra_ta', {'p_run_id':run_id})
    if job is None:
        return {'status':'tom_ko'}
    try:
        result = prepare(job, rpc=rpc, github_token=github_token, vercel_token=vercel_token, request=request)
    except Blocked as error:
        result = {'status':'blockerad','service':error.service,'code':error.code,'http_status':error.status}
    # Failure to acknowledge is not retried blindly; lease expiry enables reconciliation.
    receipt = rpc('zeus_projekt_infra_resultat', {'p_project':job['project_id'],
        'p_lease':job['lease'],'p_run_id':run_id,'p_result':result})
    if (not isinstance(receipt,dict) or set(receipt)!={'project_id','status'}
            or receipt['project_id']!=job['project_id'] or receipt['status'] not in (result['status'],'blockerad')):
        raise Blocked('system','transport')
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
        def token(job, kind):
            try:
                if kind=='github' and job['repo']!=REPO:
                    # 186: a short-lived token from the GitHub App, installed only in the projects' organisation.
                    return installation_token(job['repo'].split('/')[0],
                        os.environ.get('ZEUS_BYGGARE_APP_ID',''), os.environ.get('ZEUS_BYGGARE_APP_KEY',''))
                if kind=='github' and os.environ.get('ZEUS_PRODUKTER_TOKEN'):
                    return os.environ['ZEUS_PRODUKTER_TOKEN']
                return rpc('zeus_projekt_infra_nyckel', {'p_project':job['project_id'],
                    'p_lease':job['lease'],'p_run_id':run,'p_kind':kind})
            except Exception:
                raise Blocked(kind,'credentials') from None
        # A bounded batch, no model calls and no generated-code execution.
        for _ in range(5):
            result = run_one(run_id=run, rpc=rpc,
                github_token=token,vercel_token=token)
            print(json.dumps(result, ensure_ascii=True))
            if result['status']=='tom_ko':
                break
        return 0
    except Exception:
        print('{"status":"oklar","code":"infrastructure_transport_or_configuration"}')
        return 1


if __name__=='__main__':
    raise SystemExit(main())
