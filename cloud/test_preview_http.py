"""No credentials or network: exercise observer and verify_ready together."""
import copy
import json
import unittest
from unittest.mock import patch

from cloud.preview_flow import verify_ready, PreviewConfigurationError
from cloud.preview_http import VercelObserver, public_addresses, bounded_get
from cloud.publish_flow import PublicationPending


class ObserverTests(unittest.TestCase):
    def setUp(self):
        self.url = 'https://demo-immutable.vercel.app'
        self.metadata = {'id': 'dpl_demo', 'url': 'demo-immutable.vercel.app',
                         'readyState': 'READY', 'projectId': 'prj_demo',
                         'gitSource': {'sha': 'a'*40}}
        self.requests = []
        self.api_status = 200
        self.page_status = 200

    def get(self, host, path, headers, maximum):
        self.requests.append((host, path, headers, maximum))
        if host == 'api.vercel.com':
            return self.api_status, json.dumps(self.metadata).encode()
        return self.page_status, b'<html>untrusted-page</html>'

    def observer(self, **extra):
        return VercelObserver(token='synthetic-test-token', team_id='team_demo',
                              bindings={self.url: 'dpl_demo'}, get=self.get, **extra)

    def test_metadata_and_page_are_independent_and_credentials_are_separated(self):
        observer = self.observer()
        result = observer(self.url)
        self.assertEqual(result, {'source': 'vercel_metadata', 'project_id': 'prj_demo',
                                 'commit': 'a'*40, 'url': self.url, 'http_status': 200})
        self.assertIn('Authorization', self.requests[0][2])
        self.assertNotIn('Authorization', self.requests[1][2])
        self.assertIn('/dpl_demo?', self.requests[0][1])
        self.assertIn('teamId=team_demo', self.requests[0][1])
        self.assertNotIn('synthetic-test-token', repr(observer))

    def test_bad_metadata_never_fetches_product(self):
        for key, value in [('id', 'dpl_other'), ('url', 'alias.vercel.app'),
                           ('readyState', 'BUILDING'), ('projectId', None),
                           ('gitSource', {}), ('gitSource', {'sha': 'invalid'})]:
            with self.subTest(key=key):
                old = copy.deepcopy(self.metadata)
                self.metadata[key] = value
                self.requests.clear()
                with self.assertRaises(PublicationPending):
                    self.observer()(self.url)
                self.assertEqual(len(self.requests), 1)
                self.metadata = old

    def test_missing_binding_makes_no_request(self):
        with self.assertRaises(PreviewConfigurationError):
            self.observer()('https://other.vercel.app')
        self.assertFalse(self.requests)

    def test_api_auth_errors_preserve_attempt(self):
        for status in [401, 403]:
            self.api_status = status
            with self.assertRaises(PreviewConfigurationError):
                self.observer()(self.url)

    def test_api_redirect_error_and_malformed_json_never_fetch_product(self):
        for status in [302, 404, 429, 500]:
            self.requests.clear()
            self.api_status = status
            with self.assertRaises(PublicationPending):
                self.observer()(self.url)
            self.assertEqual(len(self.requests), 1)
        self.get = lambda *args: (200, b'{not-json')
        with self.assertRaises(PublicationPending):
            self.observer()(self.url)

    def test_page_redirect_or_error_is_not_success(self):
        for status in [302, 401, 403, 503]:
            self.page_status = status
            self.assertEqual(self.observer()(self.url)['http_status'], status)

    def test_bad_configuration_has_no_network(self):
        for url in ['http://demo.vercel.app', 'https://127.0.0.1',
                    'https://demo.vercel.app:443', 'https://demo.vercel.app/path',
                    'https://demo.vercel.app?key=x', 'https://api.vercel.com']:
            with self.assertRaises(PreviewConfigurationError):
                VercelObserver(token='synthetic', team_id='team_demo',
                               bindings={url: 'dpl_demo'}, get=self.get)
        self.assertFalse(self.requests)

    def test_observer_error_does_not_leak_raw_transport_message(self):
        def broken(*args):
            raise RuntimeError('synthetic-private-value')
        self.get = broken
        with self.assertRaises(PublicationPending) as error:
            self.observer()(self.url)
        self.assertNotIn('synthetic-private-value', str(error.exception))

    def test_real_flow_with_observer_submits_independent_evidence(self):
        calls = []
        row = {'preview_id': '33333333-3333-4333-8333-333333333333',
               'task_id': '11111111-1111-4111-8111-111111111111',
               'commit_sha': 'a'*40, 'url': self.url, 'forsok': 1}
        def rpc(name, args):
            calls.append((name, args))
            return [row] if name.endswith('_forsok') else {'status': 'verifierad', 'ny': True}
        args = dict(worker_id='22222222-2222-4222-8222-222222222222', run_id=123,
                    rpc=rpc, resolve=lambda task: {'project_id': 'prj_demo',
                    'allowed_hosts': ['demo-immutable.vercel.app']}, observe=self.observer())
        self.assertEqual(verify_ready(**args)[0]['status'], 'verifierad')
        self.assertEqual(calls[-1][1]['p_bevis']['commit'], 'a'*40)
        calls.clear()
        self.api_status = 403
        with self.assertRaises(PublicationPending):
            verify_ready(**args)
        self.assertEqual(len(calls), 1)

    def test_dns_private_mixed_and_empty_are_denied(self):
        for addresses in [[], ['127.0.0.1'], ['::1'], ['169.254.169.254'],
                          ['8.8.8.8', '10.0.0.1']]:
            with patch('cloud.preview_http.subprocess.run') as process:
                process.return_value.stdout = json.dumps(addresses).encode()
                with self.assertRaises(PublicationPending):
                    public_addresses('demo.vercel.app')
                self.assertEqual(process.call_args.kwargs['timeout'], 5)
                self.assertEqual(process.call_args.kwargs['env'], {})

    def test_dns_public_passes_and_dns_error_is_sanitized(self):
        with patch('cloud.preview_http.subprocess.run') as process:
            process.return_value.stdout = b'["8.8.8.8"]'
            self.assertEqual(public_addresses('demo.vercel.app'), ['8.8.8.8'])
            process.side_effect = TimeoutError('synthetic-private-value')
            with self.assertRaises(PublicationPending) as error:
                public_addresses('demo.vercel.app')
            self.assertNotIn('synthetic-private-value', str(error.exception))

    def test_http_size_encoding_and_transport_are_bounded_and_closed(self):
        for headers, chunks in [({'Content-Length': '9999999'}, []),
                                ({'Content-Encoding': 'gzip'}, []),
                                ({}, [b'x'*11])]:
            with patch('cloud.preview_http.public_addresses', return_value=['8.8.8.8']), \
                 patch('cloud.preview_http._PinnedTLS') as tls:
                response = tls.return_value.getresponse.return_value
                response.status = 200
                response.getheader.side_effect = lambda name, default=None: headers.get(name, default)
                response.read1.side_effect = chunks
                with self.assertRaises(PublicationPending):
                    bounded_get('demo.vercel.app', '/', {}, 10)
                tls.return_value.close.assert_called_once()

    def test_http_redirect_is_returned_without_following(self):
        with patch('cloud.preview_http.public_addresses', return_value=['8.8.8.8']), \
             patch('cloud.preview_http._PinnedTLS') as tls:
            response = tls.return_value.getresponse.return_value
            response.status = 302
            response.getheader.side_effect = lambda name, default=None: default
            response.read1.return_value = b''
            self.assertEqual(bounded_get('demo.vercel.app', '/', {}, 10), (302, b''))
            tls.return_value.request.assert_called_once()
            tls.return_value.close.assert_called_once()


if __name__ == '__main__':
    unittest.main()
