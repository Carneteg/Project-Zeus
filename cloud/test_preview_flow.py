"""Preview leases and independent observations; no real network or secrets."""
import unittest
from cloud.preview_flow import verify_ready
from cloud.publish_flow import PublicationPending
from cloud.publish_validate import PublicationRejected


class PreviewTests(unittest.TestCase):
    def setUp(self):
        self.worker = '22222222-2222-4222-8222-222222222222'
        self.row = {'preview_id': '33333333-3333-4333-8333-333333333333',
                    'task_id': '11111111-1111-4111-8111-111111111111',
                    'commit_sha': 'a'*40, 'url': 'https://demo.vercel.app', 'forsok': 1}
        self.observation = {'source': 'vercel_metadata', 'project_id': 'prj_demo',
                            'commit': 'a'*40, 'url': self.row['url'], 'http_status': 200}
        self.calls = []
        self.observed = []
        self.status = None
        self.lose_ack = False

    def rpc(self, name, args):
        self.calls.append((name, args))
        if name.endswith('_forsok'):
            return [self.row]
        if self.lose_ack:
            raise TimeoutError('synthetic-private-value')
        return {'status': self.status or ('verifierad' if args['p_ok'] else 'vantar'), 'ny': True}

    def resolve(self, task):
        self.assertEqual(task, self.row['task_id'])
        return {'project_id': 'prj_demo', 'allowed_hosts': ['demo.vercel.app']}

    def observe(self, url):
        self.observed.append(url)
        return self.observation

    def run_client(self):
        return verify_ready(worker_id=self.worker, run_id=123, rpc=self.rpc,
                            resolve=self.resolve, observe=self.observe)

    def test_exact_project_url_commit_and_http_200_submit_minimal_evidence(self):
        self.assertEqual(self.run_client()[0]['status'], 'verifierad')
        evidence = self.calls[-1][1]['p_bevis']
        self.assertEqual(set(evidence), {'url', 'commit', 'http_status'})
        self.assertNotIn('completed', str(self.calls))

    def test_wrong_commit_project_url_http_or_untrusted_source_never_verify(self):
        for key, value in [('commit', 'b'*40), ('project_id', 'other'),
                           ('url', 'https://else.vercel.app'), ('http_status', 302),
                           ('http_status', True), ('source', 'page_claim')]:
            with self.subTest(key=key, value=value):
                old = self.observation[key]
                self.observation[key] = value
                self.assertEqual(self.run_client()[0]['status'], 'vantar')
                self.assertIsNone(self.calls[-1][1]['p_bevis'])
                self.observation[key] = old

    def test_unsafe_or_unapproved_origins_are_not_observed(self):
        for url in ['http://demo.vercel.app', 'https://demo.vercel.app@localhost',
                    'https://127.0.0.1', 'https://other.vercel.app',
                    'https://demo.vercel.app:443', 'https://demo.vercel.app?secret=x',
                    'https://demo.vercel.app/#x', 'https://demo.vercel.app\\@localhost']:
            with self.subTest(url=url):
                self.row['url'] = url
                self.assertEqual(self.run_client()[0]['status'], 'vantar')
        self.assertFalse(self.observed)

    def test_observation_error_is_sanitized_and_scheduled_by_db(self):
        def broken(url):
            raise ValueError('synthetic-private-value')
        self.observe = broken
        self.assertEqual(self.run_client()[0]['status'], 'vantar')
        self.assertNotIn('synthetic-private-value', str(self.calls))

    def test_lost_result_ack_keeps_pending_not_completed(self):
        self.lose_ack = True
        with self.assertRaises(PublicationPending) as error:
            self.run_client()
        self.assertNotIn('synthetic-private-value', str(error.exception))

    def test_cancelled_task_is_not_reported_as_verified(self):
        self.status = 'avbruten'
        self.assertEqual(self.run_client()[0]['status'], 'avbruten')

    def test_invalid_lease_stops_before_observing_or_sending_result(self):
        self.row['commit_sha'] = 'not-a-commit'
        with self.assertRaises(PublicationPending):
            self.run_client()
        self.assertFalse(self.observed)
        self.assertEqual(len(self.calls), 1)

    def test_configuration_failure_preserves_lease_without_spending_result_attempt(self):
        for config in [None, {}, {'project_id': 'prj_demo', 'allowed_hosts': []}]:
            with self.subTest(config=config):
                self.calls.clear()
                self.resolve = lambda task: config
                with self.assertRaises(PublicationPending):
                    self.run_client()
                self.assertEqual(len(self.calls), 1)
                self.assertFalse(self.observed)

    def test_configuration_exception_is_sanitized_and_not_submitted(self):
        def broken(task):
            raise RuntimeError('synthetic-private-value')
        self.resolve = broken
        with self.assertRaises(PublicationPending) as error:
            self.run_client()
        self.assertNotIn('synthetic-private-value', str(error.exception))
        self.assertEqual(len(self.calls), 1)

    def test_batch_limit_rejected_before_taking_leases(self):
        for limit in [0, 2, 20, True]:
            with self.assertRaises(PublicationRejected):
                verify_ready(worker_id=self.worker, run_id=123, rpc=self.rpc,
                             resolve=self.resolve, observe=self.observe, limit=limit)
        self.assertFalse(self.calls)

    def test_server_controls_terminal_failure(self):
        self.observation['http_status'] = 503
        self.status = 'misslyckad'
        self.assertEqual(self.run_client()[0]['status'], 'misslyckad')


if __name__ == '__main__':
    unittest.main()
