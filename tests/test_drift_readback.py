import datetime as dt
import importlib.util
import io
import json
from pathlib import Path
import unittest

spec=importlib.util.spec_from_file_location('drift_readback',Path(__file__).resolve().parents[1]/'scripts/drift_readback.py')
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
TASK='a7000000-0000-4000-8000-000000000001'
ENV={'GITHUB_REPOSITORY':'Carneteg/Project-Zeus','GITHUB_REF':'refs/heads/main','GITHUB_RUN_ID':'123',
 'GITHUB_SHA':'a'*40,'ACTIONS_ID_TOKEN_REQUEST_TOKEN':'request-secret',
 'ACTIONS_ID_TOKEN_REQUEST_URL':'https://vstoken.actions.githubusercontent.com/test?existing=value'}

class Readback(unittest.TestCase):
    def fixture(self,patch=None):
        r={'receipt':{'contract_version':1,'task_id':TASK,'workspace':'zeus','source':'db',
            'snapshot_at':dt.datetime.now(dt.timezone.utc).isoformat()},
           'verified_by':{'kind':'github_oidc','run_id':'123','sha':'a'*40}}
        if patch:patch(r)
        return r
    def test_fixed_destinations_and_separated_credentials(self):
        calls=[]
        def send(req,timeout):
            calls.append(req)
            if len(calls)==1:
                self.assertIn('audience=zeus-readback%3A',req.full_url)
                self.assertEqual(req.get_header('Authorization'),'Bearer request-secret')
                return io.BytesIO(json.dumps({'value':'short-lived-identity'}).encode())
            self.assertEqual(req.full_url,m.ENDPOINT)
            self.assertEqual(req.get_header('Authorization'),'Bearer short-lived-identity')
            self.assertNotIn('request-secret',str(req.headers))
            self.assertEqual(json.loads(req.data),{'task_id':TASK})
            return io.BytesIO(json.dumps(self.fixture()).encode())
        self.assertEqual(m.readback(TASK,ENV,send)['receipt']['task_id'],TASK)
        self.assertEqual(len(calls),2)
    def test_untrusted_context_and_input_never_send_credentials(self):
        for patch in [{'GITHUB_REF':'refs/pull/1/merge'},{'GITHUB_REPOSITORY':'attacker/repo'},
                      {'ACTIONS_ID_TOKEN_REQUEST_URL':'https://attacker.invalid'},
                      {'ACTIONS_ID_TOKEN_REQUEST_URL':'https://vstoken.actions.githubusercontent.com.attacker.invalid'},
                      {'ACTIONS_ID_TOKEN_REQUEST_URL':'https://evil-actions.githubusercontent.com'},
                      {'ACTIONS_ID_TOKEN_REQUEST_URL':'http://vstoken.actions.githubusercontent.com'},
                      {'ACTIONS_ID_TOKEN_REQUEST_URL':'https://vstoken.actions.githubusercontent.com@attacker.invalid'},
                      {'ACTIONS_ID_TOKEN_REQUEST_TOKEN':''}]:
            with self.subTest(patch=patch),self.assertRaises(ValueError):
                m.readback(TASK,{**ENV,**patch},lambda *_a,**_k:self.fail('network'))
        for task in ['bad',TASK+'\n',None]:
            with self.assertRaises(ValueError):m.readback(task,ENV,lambda *_a,**_k:self.fail('network'))
    def test_documented_github_runner_namespace_supports_regional_oidc_hosts(self):
        for host in ['vstoken.actions.githubusercontent.com','pipelines.actions.githubusercontent.com',
                     'pipelinesghubeus6.actions.githubusercontent.com']:
            calls=[]
            def send(req,timeout):
                calls.append(req)
                if len(calls)==1:
                    self.assertEqual(m.urllib.parse.urlsplit(req.full_url).hostname,host)
                return io.BytesIO(json.dumps({'value':'synthetic'} if len(calls)==1 else self.fixture()).encode())
            result=m.readback(TASK,{**ENV,'ACTIONS_ID_TOKEN_REQUEST_URL':'https://'+host+'/oidc'},send)
            self.assertEqual(result['receipt']['task_id'],TASK)
    def test_late_or_foreign_receipts_are_not_accepted(self):
        mutations=[lambda r:r['verified_by'].update(sha='b'*40),lambda r:r['receipt'].update(task_id='other'),
          lambda r:r['receipt'].update(snapshot_at='2020-01-01T00:00:00Z')]
        for patch in mutations:
            calls=[]
            def send(*a,**k):
                calls.append(1)
                return io.BytesIO(json.dumps({'value':'synthetic'} if len(calls)==1 else self.fixture(patch)).encode())
            with self.assertRaises(RuntimeError):m.readback(TASK,ENV,send)
            self.assertEqual(len(calls),2)
    def test_errors_do_not_echo_keys_or_retry(self):
        calls=[]
        def send(*a,**k):calls.append(1);raise OSError('request-secret')
        with self.assertRaisesRegex(RuntimeError,'^readback_failed$'):m.readback(TASK,ENV,send)
        self.assertEqual(len(calls),1)
