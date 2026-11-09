"""Incident evidence: real binding/reader against bounded, synthetic DB/GitHub ports."""
import base64
import copy
import hashlib
import json
import unittest
from types import SimpleNamespace

from cloud import utredning_underlag as u

TASK = '00000000-0000-4000-8000-000000000001'
WORKER = '00000000-0000-4000-8000-000000000002'
INCIDENT = '00000000-0000-4000-8000-000000000003'
RUN = '00000000-0000-4000-8000-000000000004'
WS = '00000000-0000-4000-8000-000000000005'
INV = '00000000-0000-4000-8000-000000000006'
SHA, BEFORE, TREE, OLD_TREE = 'a'*40, 'b'*40, 'c'*40, 'd'*40
GOAL = '[TEXTLÄGE] [KLASS:skriva] [UTREDNING '+INCIDENT+'] Utred som data.'
ENV = {'ZEUS_KORNING_ID': RUN, 'GITHUB_RUN_ID': '123', 'ZEUS_BYGGARE_APP_ID': '1',
       'ZEUS_BYGGARE_APP_KEY': 'SYNTHETIC-KEY-DO-NOT-LOG'}


class Query:
    def __init__(self, db, table): self.db, self.table, self.filters = db, table, []
    def select(self, *a): return self
    def eq(self, key, value): self.filters.append((key,value)); return self
    def limit(self, *a): return self
    def update(self,fields): self.fields=fields;return self
    def execute(self):
        selected=[r for r in self.db.rows.get(self.table, []) if all(r.get(k)==v for k,v in self.filters)]
        if hasattr(self,'fields'):
            if self.db.before_update:
                self.db.before_update(self.db);self.db.before_update=None
            selected=[r for r in self.db.rows.get(self.table, []) if all(r.get(k)==v for k,v in self.filters)]
            for r in selected:
                r.update(self.fields)
                if self.db.after_update:self.db.after_update(r)
        return SimpleNamespace(data=copy.deepcopy(selected))


class DB:
    def __init__(self):
        self.before_update=None
        self.after_update=None
        self.rows = {
            'agent_tasks': [dict(id=TASK, goal=GOAL, status='running', claimed_by=WORKER,
                                 claimed_at='2026-11-09T11:00:00Z',workspace_id=WS, forsok=0, rad_id=None, projekt_id=None)],
            'agent_workers': [dict(id=WORKER,enabled=True)],
            'zeus_workspaces': [dict(id=WS, slug='zeus', status='aktiv')],
            'zeus_moln_korningar': [dict(id=RUN, task_id=TASK, forsok=0, github_run_id=123, status='startad')],
            'zeus_utredning': [dict(id=INV, task_id=TASK, arende_id=INCIDENT, status='pagar')],
            'zeus_arende': [dict(id=INCIDENT, status='pagar', kalla='merge_vakt', project_id=None,
                                order_id=None, pr_nummer=689, head_sha=SHA, signatur='merge:pr:689')],
            'zeus_merge_rapport': [dict(sha=SHA, pr_nummer=689,arende_id=INCIDENT)],
        }
    def table(self, name): return Query(self,name)


def blob(data): return hashlib.sha1(b'blob '+str(len(data)).encode()+b'\0'+data).hexdigest()


class GitHub:
    def __init__(self):
        self.calls=[]; self.move=False; self.fail=False; self.truncated=False; self.corrupt=False
        self.files={'README.md':b'Private current code\n', 'src/a.py':b'after\n'}
        self.old={'README.md':b'Private previous code\n', 'src/a.py':b'before\n'}
        self.changed=[dict(filename='src/a.py',status='modified')]
        self.symlink=False
    def __call__(self, host,path,headers,maximum,*,method='GET',body=None):
        self.calls.append((host,path,method,headers))
        assert host=='api.github.com' and method=='GET' and body is None
        assert path.startswith('/repos/Carneteg/Project-Zeus/')
        if self.fail: raise RuntimeError('PROVIDER-SECRET-DO-NOT-LOG')
        root='/repos/Carneteg/Project-Zeus'
        if path==root+'/pulls/689':
            out={'number':689,'merged':True,'merge_commit_sha': ('f'*40 if self.move else SHA),
                 'base':{'repo':{'full_name':'Carneteg/Project-Zeus'}}}
        elif path.startswith(root+'/commits/'+SHA):
            page=int(path.split('page=')[-1]) if 'page=' in path else 1
            out={'sha':SHA,'commit':{'tree':{'sha':TREE}},'parents':[{'sha':BEFORE}],
                 'files':self.changed[(page-1)*100:page*100]}
        elif path==root+'/git/commits/'+BEFORE:
            out={'sha':BEFORE,'tree':{'sha':OLD_TREE}}
        elif '/git/trees/' in path:
            old=OLD_TREE in path; files=self.old if old else self.files
            out={'sha':OLD_TREE if old else TREE,'truncated':self.truncated,
                 'tree':[dict(path=p,type='blob',mode='120000' if self.symlink and p=='src/a.py' else '100644',
                              sha=blob(data)) for p,data in files.items()]}
        elif '/git/blobs/' in path:
            sha=path.rsplit('/',1)[1]; data=next(d for d in list(self.files.values())+list(self.old.values()) if blob(d)==sha)
            out={'sha':sha,'encoding':'base64','size':len(data),
                 'content':base64.b64encode(b'WRONG' if self.corrupt else data).decode()}
        else: return 404,b'{}'
        return 200,json.dumps(out).encode()


class EvidenceTests(unittest.TestCase):
    def setUp(self): self.db,self.gh,self.tokens=DB(),GitHub(),[]
    def prepare(self):
        def token(app,key,**kw):
            self.tokens.append(kw['permissions']); return 'synthetic-read-token'
        return u.prepare(self.db,TASK,WORKER,GOAL,expected_claim=copy.deepcopy(self.db.rows['agent_tasks'][0]),
                         env=ENV,request=self.gh,token_fn=token)

    def test_pinned_code_and_exact_parent_diff_with_read_token_only(self):
        session=self.prepare(); ops=session.ops()
        self.assertEqual(set(ops),{'repo_lista','repo_las'})
        self.assertIn('src/a.py',ops['repo_lista']({})['sokvagar'])
        result=ops['repo_las']({'sokvag':'src/a.py'})
        self.assertTrue(result['success']); self.assertEqual(result['sha'],SHA)
        self.assertIn('-before',result['innehall']); self.assertIn('+after',result['innehall'])
        self.assertEqual(self.tokens,[{'contents':'read','pull_requests':'read','metadata':'read'}])
        self.assertEqual(session.evidence()['evidence_status'],'ready')
        self.assertFalse(session.evidence()['delivery_verified'])
        self.assertNotIn('after',json.dumps(session.evidence()))

    def test_no_token_for_wrong_worker_workspace_run_or_incident(self):
        mutations=[('agent_tasks','claimed_by','other'),('agent_tasks','status','completed'),
                   ('zeus_workspaces','slug','projekt'),('zeus_moln_korningar','task_id','other'),
                   ('zeus_moln_korningar','forsok',1),('zeus_moln_korningar','github_run_id',456),
                   ('zeus_utredning','arende_id','other'),('zeus_arende','project_id','other'),
                   ('zeus_arende','head_sha','main'),('zeus_merge_rapport','pr_nummer',690),
                   ('zeus_merge_rapport','arende_id','other'),('agent_workers','enabled',False)]
        for table,key,value in mutations:
            with self.subTest(table=table,key=key):
                self.db=DB();self.tokens=[];self.gh=GitHub()
                self.db.rows[table][0][key]=value
                with self.assertRaises(u.UnderlagBlocked): self.prepare()
                self.assertEqual(self.tokens,[]);self.assertEqual(self.gh.calls,[])

    def test_goal_text_does_not_grant_or_redirect_access(self):
        self.db.rows['agent_tasks'][0]['goal']=GOAL.replace(INCIDENT,'f'*36)
        with self.assertRaises(u.UnderlagBlocked): self.prepare()
        self.assertFalse(self.tokens)
        self.db=DB();self.db.rows['zeus_utredning']=[]
        with self.assertRaises(u.UnderlagBlocked): self.prepare()

    def test_provider_failure_and_moved_merge_fail_closed_without_raw_error(self):
        for flag in ('fail','move','truncated'):
            self.gh=GitHub();setattr(self.gh,flag,True)
            with self.assertRaises(u.UnderlagBlocked) as ctx: self.prepare()
            self.assertNotIn('SECRET',str(ctx.exception));self.assertNotIn(ENV['ZEUS_BYGGARE_APP_KEY'],str(ctx.exception))

    def test_wrong_repo_or_unmerged_pull_cannot_bind_a_merge_incident(self):
        original=self.gh
        def wrong(host,path,*args,**kw):
            status,raw=original(host,path,*args,**kw)
            if path.endswith('/pulls/689'):
                obj=json.loads(raw);obj['base']['repo']['full_name']='Carneteg/Mingle';raw=json.dumps(obj).encode()
            return status,raw
        self.gh=wrong
        with self.assertRaises(u.UnderlagBlocked): self.prepare()

    def test_claim_revocation_before_and_during_read_returns_no_content(self):
        session=self.prepare();self.db.rows['agent_tasks'][0]['claimed_by']='new-worker'
        out=session.ops()['repo_las']({'sokvag':'src/a.py'})
        self.assertFalse(out['success']);self.assertNotIn('innehall',out)
        self.assertEqual(session.evidence()['evidence_status'],'blocked')

    def test_missing_or_truncated_required_read_cannot_be_finished_as_goal_success(self):
        session=self.prepare()
        self.assertEqual(session.evidence()['evidence_status'],'incomplete')
        text=session.report('Everything done\nÅTGÄRD: STÄNG\nORSAK: TEKNISK')
        self.assertTrue(text.endswith('ÅTGÄRD: VÄNTA\nORSAK: TEKNISK'))
        self.assertIn('leveransmålet är inte verifierat',text)

    def test_symlink_and_secret_paths_are_blocked(self):
        self.gh.symlink=True
        session=self.prepare()
        for path in ('src/a.py','.env','../README.md'):
            out=session.ops()['repo_las']({'sokvag':path})
            self.assertFalse(out['success']);self.assertNotIn('innehall',out)

    def test_blob_hash_mismatch_and_read_failure_latch_blocked(self):
        session=self.prepare();self.gh.corrupt=True
        out=session.ops()['repo_las']({'sokvag':'src/a.py'})
        self.assertFalse(out['success']);self.assertNotIn('innehall',out)
        self.assertEqual(session.evidence()['evidence_status'],'blocked')

    def test_normal_planning_reader_still_denies_carneteg(self):
        from cloud.repo_las import RepoLasare,RepoLasFel
        with self.assertRaises(RepoLasFel): RepoLasare('Carneteg','project-zeus','token')

    def test_terminal_snapshot_stays_ready_after_successful_cas(self):
        session=self.prepare();session.ops()['repo_las']({'sokvag':'src/a.py'})
        summary=session.report('Analys\nÅTGÄRD: VÄNTA\nORSAK: TEKNISK')
        frozen=session.evidence()
        self.assertTrue(session.finish({'status':'completed','result':summary}))
        self.assertEqual(frozen['evidence_status'],'ready')
        self.assertEqual(self.db.rows['agent_tasks'][0]['status'],'completed')

    def test_old_process_cannot_finish_new_claim_with_same_worker_and_attempt(self):
        session=self.prepare()
        def reclaim(db):db.rows['agent_tasks'][0]['claimed_at']='2026-11-09T11:01:00Z'
        self.db.before_update=reclaim
        self.assertFalse(session.finish({'status':'completed','result':'stale'}))
        self.assertEqual(self.db.rows['agent_tasks'][0]['status'],'running')
        self.assertNotIn('result',self.db.rows['agent_tasks'][0])

    def test_failure_trigger_can_advance_attempt_after_owned_cas(self):
        session=self.prepare()
        def trigger(row):
            row['forsok']+=1
            row['status']='pending'
            row['claimed_by']=None
            row['claimed_at']=None
        self.db.after_update=trigger
        self.assertTrue(session.finish({'status':'failed','error':'temporary'}))
        self.assertEqual(self.db.rows['agent_tasks'][0]['forsok'],1)

    def test_revoked_during_network_read_returns_no_private_content(self):
        original=self.gh
        def revoke(host,path,*args,**kw):
            result=original(host,path,*args,**kw)
            if '/git/blobs/' in path:self.db.rows['agent_tasks'][0]['claimed_at']='2026-11-09T11:01:00Z'
            return result
        self.gh=revoke;session=self.prepare()
        out=session.ops()['repo_las']({'sokvag':'README.md'})
        self.assertFalse(out['success']);self.assertNotIn('innehall',out)


if __name__=='__main__': unittest.main()
