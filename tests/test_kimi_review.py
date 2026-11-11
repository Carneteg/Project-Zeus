import base64
import copy
import hashlib
import io
import json
import unittest
from scripts import kimi_review as kr

HEAD, BASE, SOURCE, MERGE_BASE = 'b' * 40, 'a' * 40, 'c' * 40, 'f' * 40


def blob(text):
    raw = text.encode()
    oid = hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest()
    return oid, {'sha': oid, 'size': len(raw), 'encoding': 'base64', 'content': base64.b64encode(raw).decode()}


class FakeAPI:
    def __init__(self):
        self.env = {'GITHUB_RUN_ID': '12345', 'GITHUB_SHA': SOURCE}
        self.old, self.oldblob = blob('print("före")')
        self.new, self.newblob = blob('print("efter")')
        self.pr = {'state': 'open', 'base': {'ref': 'main', 'sha': BASE, 'repo': {'full_name': kr.REPO}},
                   'head': {'sha': HEAD, 'repo': {'full_name': kr.REPO}}, 'changed_files': 1}
        self.files = [{'filename': 'app.py', 'status': 'modified'}]
        self.broker_calls = []
        self.mutate_after_quote = False
        self.mutate_after_review = False
        self.quote = None
        self.paths = []
        self.comparison = {'base_commit': {'sha': BASE}, 'merge_base_commit': {'sha': MERGE_BASE}}

    def identity(self):
        return 'identity'

    def github(self, path):
        self.paths.append(path)
        if path == '/pulls/660':
            return copy.deepcopy(self.pr)
        if path == f'/compare/{BASE}...{HEAD}?per_page=1':
            return copy.deepcopy(self.comparison)
        if '/files?' in path:
            return self.files if path.endswith('page=1') else []
        if '/comments?' in path:
            return []
        if '/git/trees/' in path:
            oid = self.old if BASE in path or MERGE_BASE in path else self.new
            return {'truncated': False, 'tree': [{'path': 'app.py', 'type': 'blob', 'mode': '100644', 'sha': oid}]}
        if path.startswith('/git/blobs/'):
            return copy.deepcopy(self.oldblob if self.old in path else self.newblob)
        if '/check-runs?' in path:
            return {'total_count': 1, 'check_runs': [{'name': 'publish', 'status': 'completed', 'conclusion': 'failure'}]}
        if path.endswith('/status'):
            return {'total_count': 0, 'statuses': []}
        raise AssertionError(path)

    def broker(self, identity, request):
        self.broker_calls.append(request['mode'])
        if request['mode'] == 'quote':
            self.quote = {'repo': kr.REPO, 'pr': 660, 'head_sha': HEAD, 'base_sha': BASE, 'provider': 'moonshot',
                          'model': 'kimi-k3', 'reserved_sek': 1, 'packet_sha256': kr.packet_digest(request['packet'])}
            if self.mutate_after_quote:
                self.pr['head']['sha'] = 'd' * 40
            return {'kind': 'quote', 'quote': copy.deepcopy(self.quote), 'quote_sha256': 'e' * 64}
        if self.mutate_after_review:
            self.pr['head']['sha'] = 'd' * 40
        return {'kind': 'review', 'quote': copy.deepcopy(self.quote), 'quote_sha256': 'e' * 64,
                'verified_by': {'run_id': '12345', 'sha': SOURCE}, 'cost_sek': 0.1,
                'receipt_id': '00000000-0000-4000-8000-000000000001'}


class PacketTests(unittest.TestCase):
    def test_main_advanced_reads_predecessor_from_merge_base(self):
        class AdvancedMain(FakeAPI):
            def __init__(self):
                super().__init__()
                self.main_oid, self.main_blob = blob('print("senare ändring på main")')

            def github(self, path):
                if path == f'/git/trees/{BASE}?recursive=1':
                    return {'truncated': False, 'tree': [
                        {'path': 'app.py', 'type': 'blob', 'mode': '100644', 'sha': self.main_oid}]}
                if path == f'/git/blobs/{self.main_oid}':
                    return self.main_blob
                return super().github(path)

        api = AdvancedMain()
        p = kr.packet(api, 660, HEAD)
        self.assertEqual(p['files'][0]['before'], 'print("före")')
        self.assertEqual(p['files'][0]['after'], 'print("efter")')
        self.assertEqual(p['base_sha'], BASE)
        self.assertEqual(json.loads(p['context'])['merge_base_sha'], MERGE_BASE)
        self.assertIn(f'/git/trees/{MERGE_BASE}?recursive=1', api.paths)
        self.assertNotIn(f'/git/trees/{BASE}?recursive=1', api.paths)

    def test_unverified_comparison_never_requests_quote(self):
        for comparison in (None, [], {}, {'merge_base_commit': {'sha': MERGE_BASE}},
                           {'base_commit': None, 'merge_base_commit': {'sha': MERGE_BASE}},
                           {'base_commit': {'sha': 'd' * 40}, 'merge_base_commit': {'sha': MERGE_BASE}},
                           {'base_commit': {'sha': BASE}, 'merge_base_commit': None},
                           {'base_commit': {'sha': BASE}, 'merge_base_commit': {'sha': 'short'}},
                           {'base_commit': {'sha': BASE}, 'merge_base_commit': {'sha': 'F' * 40}},
                           {'base_commit': {'sha': BASE}, 'merge_base_commit': {'sha': 123}}):
            with self.subTest(comparison=comparison):
                api = FakeAPI()
                api.comparison = comparison
                with self.assertRaisesRegex(kr.ReviewFailure, 'merge_base_unverified'):
                    kr.run(api, 660, HEAD, 20, True)
                self.assertEqual(api.broker_calls, [])

    def test_comparison_read_failure_never_falls_back_to_base_tip(self):
        class FailedComparison(FakeAPI):
            def github(self, path):
                if path.startswith('/compare/'):
                    raise kr.ReviewFailure('request_failed')
                return super().github(path)
        api = FailedComparison()
        with self.assertRaisesRegex(kr.ReviewFailure, 'request_failed'):
            kr.run(api, 660, HEAD, 20, True)
        self.assertEqual(api.broker_calls, [])

    def test_merge_base_equal_to_base_tip_is_supported(self):
        api = FakeAPI()
        api.comparison['merge_base_commit']['sha'] = BASE
        p = kr.packet(api, 660, HEAD)
        self.assertEqual(p['files'][0]['before'], 'print("före")')
        self.assertEqual(p['base_sha'], BASE)

    def test_merge_base_is_bound_by_existing_packet_digest(self):
        api = FakeAPI()
        p = kr.packet(api, 660, HEAD)
        api.comparison['merge_base_commit']['sha'] = BASE
        other = kr.packet(api, 660, HEAD)
        self.assertEqual(p['files'], other['files'])
        self.assertNotEqual(kr.packet_digest(p), kr.packet_digest(other))

    def test_base_change_during_packet_denies_before_quote(self):
        class MovedBase(FakeAPI):
            def github(self, path):
                result = super().github(path)
                if path.startswith('/compare/'):
                    self.pr['base']['sha'] = 'd' * 40
                return result
        api = MovedBase()
        with self.assertRaisesRegex(kr.ReviewFailure, 'base_changed'):
            kr.run(api, 660, HEAD, 20, True)
        self.assertEqual(api.broker_calls, [])

    def test_renamed_and_removed_files_use_merge_base_paths(self):
        class Renamed(FakeAPI):
            def github(self, path):
                result = super().github(path)
                if path == f'/git/trees/{MERGE_BASE}?recursive=1':
                    result['tree'][0]['path'] = 'old.py'
                return result
        api = Renamed()
        api.files = [{'filename': 'app.py', 'previous_filename': 'old.py', 'status': 'renamed'}]
        self.assertEqual(kr.packet(api, 660, HEAD)['files'][0],
                         {'path': 'app.py', 'before': 'print("före")', 'after': 'print("efter")'})
        api.files = [{'filename': 'old.py', 'status': 'removed'}]
        self.assertEqual(kr.packet(api, 660, HEAD)['files'][0],
                         {'path': 'old.py', 'before': 'print("före")', 'after': None})

    def test_reads_complete_utf8_versions_and_red_checks(self):
        p = kr.packet(FakeAPI(), 660, HEAD)
        self.assertEqual(p['files'][0]['before'], 'print("före")')
        self.assertEqual(p['files'][0]['after'], 'print("efter")')
        self.assertEqual(p['checks'][0]['conclusion'], 'failure')

    def test_incomplete_file_list_never_becomes_full_review(self):
        api = FakeAPI()
        api.pr['changed_files'] = 2
        with self.assertRaisesRegex(kr.ReviewFailure, 'file_list_incomplete'):
            kr.packet(api, 660, HEAD)

    def test_wrong_head_wrong_repo_and_closed_pr_denied(self):
        for change in ('head', 'repo', 'closed'):
            api = FakeAPI()
            if change == 'head':
                api.pr['head']['sha'] = 'd' * 40
            elif change == 'repo':
                api.pr['head']['repo']['full_name'] = 'other/repo'
            else:
                api.pr['state'] = 'closed'
            with self.assertRaises(kr.ReviewFailure):
                kr.packet(api, 660, HEAD)

    def test_hash_and_length_are_verified(self):
        for key, value in [('sha', 'd' * 40), ('size', 9999), ('content', base64.b64encode(b'changed').decode())]:
            api = FakeAPI()
            api.newblob[key] = value
            with self.assertRaisesRegex(kr.ReviewFailure, 'blob_unverified'):
                kr.packet(api, 660, HEAD)

    def test_symlink_and_binary_denied(self):
        api = FakeAPI()
        with self.assertRaisesRegex(kr.ReviewFailure, 'unsupported_file_type'):
            kr.content(api, {'app.py': {'type': 'blob', 'mode': '120000', 'sha': api.new}}, 'app.py')
        api.new, api.newblob = blob('binary\0data')
        with self.assertRaisesRegex(kr.ReviewFailure, 'blob_unverified'):
            kr.content(api, {'app.py': {'type': 'blob', 'mode': '100644', 'sha': api.new}}, 'app.py')

    def test_truncated_tree_fails_closed(self):
        class Bad(FakeAPI):
            def github(self, path):
                if '/git/trees/' in path:
                    return {'truncated': True, 'tree': []}
                return super().github(path)
        with self.assertRaisesRegex(kr.ReviewFailure, 'tree_incomplete'):
            kr.packet(Bad(), 660, HEAD)

    def test_missing_checks_not_called_green(self):
        class Bad(FakeAPI):
            def github(self, path):
                if '/check-runs' in path:
                    return {'total_count': 101, 'check_runs': []}
                return super().github(path)
        with self.assertRaisesRegex(kr.ReviewFailure, 'checks_incomplete'):
            kr.packet(Bad(), 660, HEAD)


class RunTests(unittest.TestCase):
    def test_base_change_after_quote_denies_before_payment(self):
        class MovedBase(FakeAPI):
            def broker(self, identity, request):
                result = super().broker(identity, request)
                if request['mode'] == 'quote':
                    self.pr['base']['sha'] = 'd' * 40
                return result
        api = MovedBase()
        with self.assertRaisesRegex(kr.ReviewFailure, 'base_changed'):
            kr.run(api, 660, HEAD, 20, True)
        self.assertEqual(api.broker_calls, ['quote'])

    def test_quote_default_never_calls_review(self):
        api = FakeAPI()
        self.assertEqual(kr.run(api, 660, HEAD, 20)['kind'], 'quote')
        self.assertEqual(api.broker_calls, ['quote'])

    def test_one_review_with_receipt(self):
        api = FakeAPI()
        r = kr.run(api, 660, HEAD, 20, True)
        self.assertTrue(r['current_head'])
        self.assertEqual(api.broker_calls, ['quote', 'review'])

    def test_head_change_before_payment_denies(self):
        api = FakeAPI()
        api.mutate_after_quote = True
        with self.assertRaises(kr.ReviewFailure):
            kr.run(api, 660, HEAD, 20, True)
        self.assertEqual(api.broker_calls, ['quote'])

    def test_head_change_after_payment_retains_cost_receipt(self):
        api = FakeAPI()
        api.mutate_after_review = True
        r = kr.run(api, 660, HEAD, 20, True)
        self.assertFalse(r['current_head'])
        self.assertEqual(r['cost_sek'], 0.1)

    def test_bad_budget_denied_without_requests(self):
        for cap in (0, 51, float('nan'), float('inf'), True):
            api = FakeAPI()
            with self.assertRaises(kr.ReviewFailure):
                kr.run(api, 660, HEAD, cap, True)
            self.assertEqual(api.broker_calls, [])

    def test_provider_failure_is_not_retried(self):
        class Failed(FakeAPI):
            def broker(self, identity, request):
                if request['mode'] == 'review':
                    self.broker_calls.append('review')
                    raise kr.ReviewFailure('request_failed')
                return super().broker(identity, request)
        api = Failed()
        result = kr.run(api, 660, HEAD, 20, True)
        self.assertEqual(result['kind'], 'unsettled')
        self.assertIsNone(result['cost_sek'])
        self.assertEqual(api.broker_calls, ['quote', 'review'])


class BoundaryTests(unittest.TestCase):
    def test_broker_http_failure_retains_only_valid_receipt_id(self):
        receipt = '00000000-0000-4000-8000-000000000001'
        for candidate, expected in ((receipt, receipt), ('private-token', None), (None, None)):
            def failed(*args, **kwargs):
                body = json.dumps({'receipt_id': candidate, 'error': 'private-token'}).encode()
                raise kr.urllib.error.HTTPError(kr.ENDPOINT, 502, 'private-token', {}, io.BytesIO(body))
            result = kr.API({}, failed).broker('private-token', {'mode': 'review'})
            self.assertEqual(result, {'kind': 'unsettled', 'receipt_id': expected})

    def test_errors_never_echo_credentials_or_transport_body(self):
        def failed(*args, **kwargs):
            raise RuntimeError('private-token-and-response')
        api = kr.API({}, failed)
        with self.assertRaises(kr.ReviewFailure) as caught:
            api.request('https://api.github.com', token='private-token')
        self.assertEqual(str(caught.exception), 'request_failed')

    def test_arbitrary_oidc_host_rejected_before_network(self):
        env = {'GITHUB_REPOSITORY': kr.REPO, 'GITHUB_REF': 'refs/heads/main', 'GITHUB_EVENT_NAME': 'workflow_dispatch',
               'GITHUB_RUN_ATTEMPT': '1', 'GITHUB_ACTOR': 'Carneteg', 'GITHUB_SHA': SOURCE,
               'ACTIONS_ID_TOKEN_REQUEST_URL': 'https://attacker.test/token'}
        with self.assertRaisesRegex(kr.ReviewFailure, 'untrusted_oidc_endpoint'):
            kr.API(env, lambda *a, **k: self.fail('network called')).identity()

    def test_workflow_has_no_provider_or_database_secret_or_pr_checkout(self):
        from pathlib import Path
        text = Path('.github/workflows/zeus-kimi-review.yml').read_text()
        self.assertNotIn('secrets.', text)
        self.assertNotIn('pull_request_target', text)
        self.assertNotIn('schedule:', text)
        self.assertIn('ref: ${{ github.sha }}', text)
        self.assertIn('execute:', text)
        self.assertIn('default: false', text)


if __name__ == '__main__':
    unittest.main()

