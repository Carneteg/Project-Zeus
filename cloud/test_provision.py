import base64
import copy
import json
import unittest
from unittest.mock import patch

from cloud.provision import API, Blocked, prepare, run_one, run_planrepo_one, REPO
from cloud.rpc_http import CloudRPC
from cloud.publish_validate import PublicationRejected
from cloud.preview_http import bounded_infrastructure_request
from cloud.publish_flow import PublicationPending

PROJECT='11111111-1111-4111-8111-111111111111'
LEASE='22222222-2222-4222-8222-222222222222'
JOB={'project_id':PROJECT,'lease':LEASE,'run_id':123,'slug':'poddar',
     'repo':REPO,'team_id':'team_demo','existing_project':None}


class ProvisionTests(unittest.TestCase):
    def setUp(self):
        self.calls=[];self.checks=[];self.marker=None;self.vc=None
        self.repo={'id':42,'full_name':REPO,'private':True,'default_branch':'main'}
        self.sha='a'*40;self.revoked=False
        self.pending_marker=None;self.candidate_parent=None;self.ref_creations=0

    def rpc(self,name,args):
        self.checks.append((name,args))
        if name.endswith('_ta'):return copy.deepcopy(JOB)
        if name.endswith('_resultat'):
            self.receipt=args['p_result']
            return {'project_id':PROJECT,'status':self.receipt['status']}
        if self.revoked:raise Blocked('system','permission')
        return copy.deepcopy(JOB)

    def request(self,host,path,headers,maximum,*,method,body):
        self.calls.append((host,path,method))
        data=json.loads(body) if body else None
        self.assertNotIn('synthetic-key',path)
        if host=='api.github.com':
            self.assertEqual(headers['Authorization'],'Bearer synthetic-key')
            if path=='/repos/'+REPO:return 200,json.dumps(self.repo).encode()
            if '/git/ref/heads/main' in path:return 200,json.dumps({'object':{'sha':self.sha}}).encode()
            if '/git/commits/' in path:return 200,json.dumps({'tree':{'sha':'b'*40}}).encode()
            if path.endswith('/git/trees'):
                self.assertEqual(data['base_tree'],'b'*40)
                self.assertEqual(len(data['tree']),1)
                self.assertEqual(data['tree'][0]['path'],'poddar/ZEUS-PROJECT.json')
                self.pending_marker=base64.b64encode(data['tree'][0]['content'].encode()).decode()
                return 201,json.dumps({'sha':'e'*40}).encode()
            if path.endswith('/git/commits'):
                self.candidate_parent=data['parents'][0]
                return 201,json.dumps({'sha':'c'*40}).encode()
            if path.endswith('/git/refs/heads/main'):
                self.assertIs(data['force'],False)
                if data['sha']!=self.sha:
                    if self.sha!=self.candidate_parent:return 422,b'{"message":"not fast forward"}'
                    self.sha=data['sha'];self.marker=self.pending_marker;self.ref_creations+=1
                return 200,json.dumps({'object':{'sha':self.sha}}).encode()
            if '/contents/poddar?ref=' in path:
                return (200,b'[{"name":"ZEUS-PROJECT.json"}]') if self.marker else (404,b'{}')
            if 'ZEUS-PROJECT.json' in path:
                if method=='PUT':
                    self.assertNotIn('sha',data)
                    self.marker=data['content'];return 201,b'{}'
                return (200,json.dumps({'type':'file','content':self.marker}).encode()) if self.marker else (404,b'{}')
        if host=='api.vercel.com':
            self.assertEqual(headers['Authorization'],'Bearer synthetic-vercel')
            if method=='POST':
                self.assertEqual(data['rootDirectory'],'poddar')
                self.assertEqual(data['gitRepository']['repo'],REPO)
                self.vc={'id':'prj_demo','name':'zeus-poddar','rootDirectory':'poddar',
                    'accountId':'team_demo','link':{'type':'github','org':'Carneteg','repo':'zeus-produkter','repoId':42}}
                return 200,json.dumps(self.vc).encode()
            return (200,json.dumps(self.vc).encode()) if self.vc else (404,b'{}')
        self.fail('Unexpected provider request')

    def prepare(self,job=None,request=None):
        return prepare(job or copy.deepcopy(JOB),rpc=self.rpc,github_token='synthetic-key',
            vercel_token='synthetic-vercel',request=request or self.request)

    def test_planrepo_lease_only_touches_github(self):
        job = {key: JOB[key] for key in ('project_id', 'slug', 'lease', 'run_id')}
        job['repo'] = 'zeus-projekt/' + job['slug']
        job['setup_token'] = '33333333-3333-4333-8333-333333333333'
        marker = base64.b64encode(json.dumps(
            {'schema': 1, 'project_id': PROJECT, 'slug': job['slug']}).encode()).decode()

        def rpc(name, args):
            if name == 'zeus_planrepo_resultat_383':
                self.assertEqual(args['p_result'], {'status': 'repo_klar', 'repo_id': '42', 'repo_sha': self.sha})
                return {'project_id': PROJECT, 'status': 'repo_klar'}
            self.assertIn(name, ('zeus_planrepo_ta_383', 'zeus_planrepo_kontrollera_383'))
            return job

        def request(host, path, headers, maximum, *, method, body):
            self.assertEqual(host, 'api.github.com')
            self.assertEqual(method, 'GET')
            if path.endswith('/contents/ZEUS-PROJECT.json?ref=main'):
                return 200, json.dumps({'type': 'file', 'content': marker}).encode()
            if path.endswith('/git/ref/heads/main'):
                return 200, json.dumps({'object': {'sha': self.sha}}).encode()
            self.assertEqual(path, '/repos/' + job['repo'])
            return 200, json.dumps(dict(self.repo, full_name=job['repo'])).encode()

        self.assertEqual(run_planrepo_one(run_id=123, rpc=rpc, github_token=lambda j, kind: 'synthetic-key',
                                          request=request),
                         {'project_id': PROJECT, 'status': 'repo_klar'})

    def test_planrepo_creates_private_repo_before_seeding(self):
        job = {key: JOB[key] for key in ('project_id', 'slug', 'lease', 'run_id')}
        job['repo'] = 'zeus-projekt/' + job['slug']
        job['setup_token'] = '33333333-3333-4333-8333-333333333333'
        requests = []
        seed_call_count = 0
        marker = base64.b64encode(json.dumps(
            {'schema': 1, 'project_id': PROJECT, 'slug': job['slug']}).encode()).decode()

        def rpc(name, args):
            if name == 'zeus_planrepo_resultat_383':
                self.assertEqual(args['p_result']['status'], 'repo_klar')
                return {'project_id': PROJECT, 'status': 'repo_klar'}
            return job

        def request(host, path, headers, maximum, *, method, body):
            nonlocal seed_call_count
            self.assertEqual(host, 'api.github.com')
            requests.append((path, method))
            if len(requests) == 1 and not existing:
                return 404, b'{}'
            if method == 'POST':
                self.assertEqual(path, '/orgs/zeus-projekt/repos')
                self.assertIs(json.loads(body)['private'], True)
                return 201, b'{}'
            if path.endswith('/contents/ZEUS-PROJECT.json?ref=main'):
                seed_call_count += 1
                return (404, b'{}') if seed_call_count == 1 else (200, json.dumps({'content': marker}).encode())
            if '/commits?sha=main' in path:
                return 200, b'[{}]'
            if path.endswith('/git/ref/heads/main'):
                return 200, json.dumps({'object': {'sha': self.sha}}).encode()
            return 200, json.dumps(dict(self.repo, full_name=job['repo'],
                                        description='Privat källkod för ett projekt som Zeus bygger. Zeus setup ' + job['setup_token'])).encode()

        for existing in (False, True):
            with self.subTest(existing=existing), patch('cloud.provision.seed_template') as seed:
                requests.clear()
                seed_call_count = 0
                self.assertEqual(run_planrepo_one(run_id=123, rpc=rpc, github_token=lambda j, kind: 'synthetic-key',
                                                  request=request)['status'], 'repo_klar')
                seed.assert_called_once()
                self.assertTrue(seed.call_args.kwargs['skip_ci'])
                self.assertEqual(any(method == 'POST' for _, method in requests), not existing)

    def test_pinned_own_repo_cannot_be_replaced_or_reseeded(self):
        repo = 'zeus-projekt/' + JOB['slug']
        job = dict(JOB, repo=repo, importerad=False, repo_id='42')
        path = '/repos/' + repo
        marker_path = path + '/contents/ZEUS-PROJECT.json?ref=main'
        for responses in (
            [(path, 404, {})],
            [(path, 200, dict(self.repo, full_name=repo, id=77))],
            [(path, 200, dict(self.repo, full_name=repo)), (marker_path, 404, {})],
        ):
            with self.subTest(responses=responses):
                calls = []

                def request(host, actual_path, headers, maximum, *, method, body):
                    calls.append((host, actual_path, method))
                    self.assertLessEqual(len(calls), len(responses))
                    expected_path, status, raw = responses[len(calls) - 1]
                    self.assertEqual((host, actual_path, method), ('api.github.com', expected_path, 'GET'))
                    return status, json.dumps(raw).encode()

                with self.assertRaises(Blocked) as error:
                    prepare(job, rpc=lambda *args: job, github_token='synthetic-key',
                            vercel_token='synthetic-vercel', request=request)
                self.assertEqual(error.exception.code, 'conflict')
                self.assertEqual(len(calls), len(responses))

    def test_allocate_and_replay_reads_same_owned_resources_without_another_write(self):
        self.assertEqual(self.prepare(),{'status':'klar','repo_id':'42','repo_sha':self.sha,'vercel_project':'prj_demo'})
        writes=len([x for x in self.calls if x[2] in ('POST','PUT')])
        self.assertEqual(self.ref_creations,1)
        self.prepare()
        self.assertEqual(len([x for x in self.calls if x[2] in ('POST','PUT')]),writes)
        self.assertEqual(self.ref_creations,1)

    def test_marker_from_another_project_is_never_overwritten(self):
        self.marker=base64.b64encode(json.dumps({'schema':1,'project_id':LEASE,'slug':'poddar'}).encode()).decode()
        with self.assertRaises(Blocked) as e:self.prepare()
        self.assertEqual(e.exception.code,'conflict')
        self.assertFalse(any(x[2]!='GET' for x in self.calls))

    def test_existing_unmarked_directory_is_not_adopted(self):
        original=self.request
        def request(host,path,headers,maximum,*,method,body):
            if '/contents/poddar?ref=' in path:return 200,b'[{"name":"index.html"}]'
            return original(host,path,headers,maximum,method=method,body=body)
        with self.assertRaises(Blocked) as e:self.prepare(request=request)
        self.assertEqual(e.exception.code,'conflict')
        self.assertFalse(any(x[2]!='GET' for x in self.calls))

    def test_vercel_wrong_root_repo_or_team_is_not_adopted(self):
        self.prepare()
        for field,value in [('rootDirectory','other'),('accountId','team_other'),('link',{})]:
            original=copy.deepcopy(self.vc);self.vc[field]=value
            with self.subTest(field=field),self.assertRaises(Blocked):self.prepare()
            self.vc=original

    def test_public_archived_or_wrong_repository_stops_before_writes(self):
        for field,value in [('private',False),('archived',True),('full_name','Carneteg/other')]:
            original=copy.deepcopy(self.repo);self.repo[field]=value
            with self.assertRaises(Blocked):self.prepare()
            self.assertFalse(any(x[2]!='GET' for x in self.calls));self.repo=original

    def test_mandate_revocation_stops_before_resource_mutation(self):
        self.revoked=True
        with self.assertRaises(Blocked):self.prepare()
        self.assertFalse(self.calls)

    def test_fresh_gate_before_each_creation(self):
        original=self.request
        def request(*args,**kw):
            result=original(*args,**kw)
            if 'ZEUS-PROJECT.json' in args[1] and kw['method']=='GET' and result[0]==404:self.revoked=True
            return result
        with self.assertRaises(Blocked):self.prepare(request=request)
        self.assertFalse(any(x[2]!='GET' for x in self.calls))

    def test_provider_errors_are_classified_without_private_text(self):
        for status,text,code in [(401,'synthetic-private','permission'),(403,'maximum number of projects','quota'),
                                  (429,'synthetic-private','quota'),(507,'synthetic-private','quota'),
                                  (409,'synthetic-private','conflict'),(503,'synthetic-private','unavailable')]:
            with self.subTest(status=status),self.assertRaises(Blocked) as e:
                API('vercel','synthetic-key').denied(status,{'message':text})
            self.assertEqual(e.exception.code,code)
            self.assertNotIn(text,str(e.exception))

    def test_timeout_receipt_is_safe_and_next_attempt_reconciles(self):
        original=self.request
        def request(*args,**kw):
            result=original(*args,**kw)
            if args[0]=='api.vercel.com' and kw['method']=='POST':raise TimeoutError('synthetic-private')
            return result
        result=run_one(run_id=123,rpc=self.rpc,github_token='synthetic-key',
                       vercel_token='synthetic-vercel',request=request)
        self.assertEqual(result['status'],'blockerad')
        self.assertEqual(self.receipt['code'],'transport')
        self.assertNotIn('synthetic-private',json.dumps(self.receipt))
        self.prepare()
        self.assertEqual(len([x for x in self.calls if x[0]=='api.vercel.com' and x[2]=='POST']),1)

    def test_malicious_job_never_selects_other_repository_or_host(self):
        for field,value in [('repo','Carneteg/other'),('slug','../other'),('team_id','team_demo&x=1'),('run_id',True)]:
            with self.assertRaises(Blocked):self.prepare({**JOB,field:value})
        self.assertFalse(self.calls)

    def test_existing_registered_missing_project_is_not_replaced(self):
        job={**JOB,'existing_project':'prj_missing'}
        def rpc(name,args):return job
        with self.assertRaises(Blocked):
            prepare(job,rpc=rpc,github_token='synthetic-key',vercel_token='synthetic-vercel',request=self.request)
        self.assertFalse(any(x[0]=='api.vercel.com' and x[2]=='POST' for x in self.calls))

    def test_vault_transport_requires_current_project_lease_and_infra_kind(self):
        requests=[]
        def req(*args,**kw):requests.append(args);return 200,b'"synthetic-vercel"'
        rpc=CloudRPC(api_key='synthetic-key',request=req)
        args={'p_project':PROJECT,'p_lease':LEASE,'p_run_id':123,'p_kind':'vercel'}
        for invalid in ({**args,'p_kind':'openai'},{**args,'p_lease':'bad'}):
            with self.assertRaises(PublicationRejected):rpc('zeus_projekt_infra_nyckel',invalid)
        with self.assertRaises(PublicationRejected):
            rpc('zeus_edge_read_secret',{'p_workspace':'zeus','p_kind':'vercel'})
        self.assertFalse(requests)
        self.assertEqual(rpc('zeus_projekt_infra_nyckel',args),'synthetic-vercel')

    def test_put_transport_only_accepts_fixed_allocation_files_before_any_dns(self):
        with patch('cloud.preview_http._bounded_request', return_value=(201,b'{}')) as transport:
            bounded_infrastructure_request('api.github.com','/repos/'+REPO+'/contents/README.md',{},1024,method='PUT',body=b'{}')
            self.assertEqual(transport.call_count,1)
            transport.reset_mock()
            for host,path in [('other.example','/repos/'+REPO+'/contents/README.md'),
                              ('api.github.com','/repos/Carneteg/other/contents/README.md'),
                              ('api.github.com','/repos/'+REPO+'/contents/poddar/index.html'),
                              ('api.github.com','/repos/'+REPO+'/contents/../README.md')]:
                with self.assertRaises(PublicationPending):
                    bounded_infrastructure_request(host,path,{},1024,method='PUT',body=b'{}')
            transport.assert_not_called()

    def test_concurrent_foreign_root_rejects_reference_update_and_is_not_adopted(self):
        original=self.request;foreign=False
        def request(host,path,headers,maximum,*,method,body):
            nonlocal foreign
            if foreign and '/contents/poddar?ref=' in path:return 200,b'[{"name":"index.html"}]'
            result=original(host,path,headers,maximum,method=method,body=body)
            if path.endswith('/git/commits') and method=='POST':
                self.sha='d'*40;foreign=True
            return result
        with self.assertRaises(Blocked) as e:self.prepare(request=request)
        self.assertEqual(e.exception.code,'conflict')
        self.assertEqual(self.ref_creations,0)
        self.assertIsNone(self.marker)
        self.assertFalse(any(x[0]=='api.vercel.com' for x in self.calls))

    def test_explicit_denied_push_permission_never_becomes_ready(self):
        self.repo['permissions']={'push':False}
        with self.assertRaises(Blocked) as e:self.prepare()
        self.assertEqual(e.exception.code,'permission')
        self.assertFalse(any(x[2]!='GET' for x in self.calls))

    def test_readonly_token_cannot_pass_replay_even_when_user_push_permission_is_true(self):
        self.prepare();self.repo['permissions']={'push':True}
        original=self.request
        def request(host,path,headers,maximum,*,method,body):
            if method!='GET':return 403,b'{"message":"token scope denied"}'
            return original(host,path,headers,maximum,method=method,body=body)
        with self.assertRaises(Blocked) as e:self.prepare(request=request)
        self.assertEqual(e.exception.code,'permission')

    def test_ref_patch_transport_never_allows_force_or_other_refs(self):
        with patch('cloud.preview_http._bounded_request',return_value=(200,b'{}')) as transport:
            for path,payload in [('/repos/'+REPO+'/git/refs/heads/main',{'sha':'a'*40,'force':True}),
                                 ('/repos/'+REPO+'/git/refs/heads/other',{'sha':'a'*40,'force':False})]:
                with self.assertRaises(PublicationPending):
                    bounded_infrastructure_request('api.github.com',path,{},1024,method='PATCH',body=json.dumps(payload).encode())
            transport.assert_not_called()
            bounded_infrastructure_request('api.github.com','/repos/'+REPO+'/git/refs/heads/main',{},1024,
                method='PATCH',body=json.dumps({'sha':'a'*40,'force':False}).encode())
            self.assertEqual(transport.call_count,1)

    def test_missing_repo_is_created_private_only_for_authenticated_owner(self):
        original=self.request;exists=False
        def request(host,path,headers,maximum,*,method,body):
            nonlocal exists
            if host=='api.github.com' and path=='/repos/'+REPO and not exists:return 404,b'{}'
            if path=='/user':return 200,b'{"login":"Carneteg"}'
            if path=='/user/repos':
                payload=json.loads(body);self.assertTrue(payload['private']);self.assertTrue(payload['auto_init'])
                exists=True;return 201,b'{}'
            return original(host,path,headers,maximum,method=method,body=body)
        self.assertEqual(self.prepare(request=request)['status'],'klar')

    def test_wrong_token_owner_does_not_create_a_repository_in_another_account(self):
        calls=[]
        def request(host,path,headers,maximum,*,method,body):
            calls.append((path,method))
            return (200,b'{"login":"other"}') if path=='/user' else (404,b'{}')
        with self.assertRaises(Blocked):self.prepare(request=request)
        self.assertFalse(any(method!='GET' for path,method in calls))

    def test_empty_existing_repo_is_initialized_create_only(self):
        original=self.request;has_main=False;initializations=[]
        def request(host,path,headers,maximum,*,method,body):
            nonlocal has_main
            if host=='api.github.com' and '/git/ref/heads/main' in path and not has_main:return 404,b'{}'
            if path.endswith('/contents/README.md'):
                payload=json.loads(body);self.assertNotIn('sha',payload)
                initializations.append(payload);has_main=True;return 201,b'{}'
            return original(host,path,headers,maximum,method=method,body=body)
        self.assertEqual(self.prepare(request=request)['status'],'klar')
        self.assertEqual(len(initializations),1)

    def test_lost_database_ack_is_not_a_reason_for_another_provider_write(self):
        original=self.rpc;finished=False
        def rpc(name,args):
            nonlocal finished
            if name.endswith('_ta') and finished:return None
            result=original(name,args)
            if name.endswith('_resultat'):
                finished=True;raise PublicationPending('synthetic-private-value')
            return result
        with self.assertRaises(PublicationPending):
            run_one(run_id=123,rpc=rpc,github_token='synthetic-key',vercel_token='synthetic-vercel',request=self.request)
        count=len(self.calls)
        self.assertEqual(run_one(run_id=123,rpc=rpc,github_token='synthetic-key',
            vercel_token='synthetic-vercel',request=self.request),{'status':'tom_ko'})
        self.assertEqual(len(self.calls),count)

    def test_database_conflict_receipt_overrides_local_resource_success(self):
        original=self.rpc
        def rpc(name,args):
            if name.endswith('_resultat'):return {'project_id':PROJECT,'status':'blockerad'}
            return original(name,args)
        self.assertEqual(run_one(run_id=123,rpc=rpc,github_token='synthetic-key',
            vercel_token='synthetic-vercel',request=self.request),{'project_id':PROJECT,'status':'blockerad'})


if __name__=='__main__':unittest.main()
