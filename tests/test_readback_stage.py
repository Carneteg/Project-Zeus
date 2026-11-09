import base64
import json
from pathlib import Path
import unittest
import uuid
from scripts import readback_stage as s

ENV = {'GITHUB_REPOSITORY': 'Carneteg/Project-Zeus', 'GITHUB_REF': 'refs/heads/main',
       'GITHUB_EVENT_NAME': 'workflow_dispatch', 'GITHUB_SHA': 'a' * 40,
       'GITHUB_ACTOR': 'Carneteg', 'GITHUB_ACTOR_ID': '83163288', 'GITHUB_TRIGGERING_ACTOR': 'Carneteg',
       'GITHUB_RUN_ID': '123', 'GITHUB_RUN_ATTEMPT': '1', 'SUPABASE_ACCESS_TOKEN': 'management-only'}


def token(role, ref=s.STAGE):
    payload = base64.urlsafe_b64encode(json.dumps({'role': role, 'ref': ref}).encode()).decode().rstrip('=')
    return 'eyJhbGciOiJIUzI1NiJ9.' + payload + '.synthetic'


class Stage(unittest.TestCase):
    def test_real_client_flow_never_writes_to_production_or_exposes_keys(self):
        task = str(uuid.uuid5(uuid.NAMESPACE_URL, 'zeus-stage267-123-1-task'))
        calls = []
        reads = []
        server, anon = token('service_role'), token('anon')
        def send(url, method, key=None, data=None, extra_headers=None):
            calls.append((url, method, key, data))
            if url.startswith(s.API):
                self.assertEqual(key, 'management-only')
                self.assertIsNone(extra_headers)
                if method != 'GET':
                    self.assertEqual(url, s.API + s.STAGE + '/database/query')
                if url.endswith('/branches'):
                    return 200, [{'name': s.BRANCH, 'project_ref': s.STAGE, 'parent_project_ref': s.PROJECT,
                                  'is_default': False, 'with_data': False}]
                if url.endswith('/database/migrations'):
                    return 200, [{'name': '267_drift_laskvitto'}]
                if '/api-keys?' in url:
                    return 200, [{'name': 'service_role', 'api_key': server}, {'name': 'anon', 'api_key': anon}]
                return 200, []
            self.assertEqual(url, s.RPC)
            self.assertEqual(extra_headers, {'apikey': key})
            if key == anon:
                return 403, {}
            self.assertEqual(key, server)
            if 'sql' in data:
                return 404, {}
            if isinstance(data['p_task_id'], list):
                return 400, {}
            if data['p_task_id'] != task:
                return 500, {'code': 'P0002', 'message': 'kontrollkvitto: uppdrag saknas'}
            reads.append(1)
            return 200, {'task_id': task, 'workspace': 'zeus', 'accounting':
                {'reserved_sek': 0.1234 if len(reads) == 1 else 0, 'settled': len(reads) == 2, 'booked_sek': 0.0896}}
        result = s.check(ENV, send)
        self.assertEqual(result['checks'], 6)
        self.assertEqual(result['production_writes'], 0)
        self.assertFalse(any(k in json.dumps(result) for k in [server, anon, 'management-only']))
        self.assertEqual(len([c for c in calls if c[1] == 'POST' and c[0].startswith(s.API)]), 2)

    def test_unrelated_server_error_is_never_a_successful_isolation_test(self):
        task = str(uuid.uuid5(uuid.NAMESPACE_URL, 'zeus-stage267-123-1-task'))
        reads = []
        def send(url, method, key=None, data=None, extra_headers=None):
            if url.endswith('/branches'):
                return 200, [{'name': s.BRANCH, 'project_ref': s.STAGE, 'parent_project_ref': s.PROJECT,
                              'is_default': False, 'with_data': False}]
            if url.endswith('/database/migrations'):
                return 200, [{'name': '267_drift_laskvitto'}]
            if '/api-keys?' in url:
                return 200, [{'name': role, 'api_key': token(role)} for role in ['service_role', 'anon']]
            if url.endswith('/database/query'):
                return 200, []
            if data['p_task_id'] != task:
                return 500, {'code': 'XX000', 'message': 'unrelated server error'}
            reads.append(1)
            return 200, {'task_id': task, 'workspace': 'zeus', 'accounting':
                {'reserved_sek': 0.1234 if len(reads) == 1 else 0, 'settled': len(reads) == 2, 'booked_sek': 0.0896}}
        with self.assertRaisesRegex(s.ReleaseError, '^stage_foreign_task_not_rejected$'):
            s.check(ENV, send)

    def test_wrong_parent_and_owner_stop_before_keys_or_database_writes(self):
        calls = []
        def wrong_parent(url, method, *args):
            calls.append((url, method))
            return 200, [{'name': s.BRANCH, 'project_ref': s.STAGE, 'parent_project_ref': 'other',
                          'is_default': False, 'with_data': False}]
        with self.assertRaises(s.ReleaseError):
            s.check(ENV, wrong_parent)
        self.assertEqual(calls, [(s.API + s.PROJECT + '/branches', 'GET')])
        with self.assertRaises(s.ReleaseError):
            s.check({**ENV, 'GITHUB_ACTOR_ID': '99'}, lambda *_a: self.fail('network'))
        with self.assertRaises(s.ReleaseError):
            s.check({**ENV, 'GITHUB_RUN_ID': '1;bad'}, lambda *_a: self.fail('network'))

    def test_a_production_or_wrong_role_key_never_becomes_a_branch_credential(self):
        for key in [token('service_role', s.PROJECT), token('anon'), 'invalid']:
            with self.assertRaisesRegex(s.ReleaseError, '^stage_key_scope_invalid$'):
                s.branch_key([{'name': 'service_role', 'api_key': key}], 'service_role')

    def test_workflow_is_owner_main_only_and_management_key_is_protected(self):
        text = (Path(__file__).resolve().parents[1] / '.github/workflows/zeus-readback-stage.yml').read_text()
        self.assertIn("github.ref == 'refs/heads/main' && github.repository == 'Carneteg/Project-Zeus'", text)
        self.assertIn("github.actor_id == '83163288' && github.triggering_actor == 'Carneteg'", text)
        self.assertIn('environment: zeus-drift', text)
        self.assertIn('persist-credentials: false', text)
        self.assertIn('ref: ${{ github.sha }}', text)
        self.assertNotIn('ZEUS_PRODUKTER_TOKEN', text)
        self.assertNotIn('pull_request', text)
