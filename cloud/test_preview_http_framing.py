"""Real stdlib HTTP framing; no credentials, DNS, TLS or network."""
import http.client
import io
import json
import unittest
from unittest.mock import patch

from cloud.preview_flow import verify_ready
from cloud.preview_http import VercelObserver, bounded_get
from cloud.publish_flow import PublicationPending


URL = 'https://demo-immutable.vercel.app'
HOST = 'demo-immutable.vercel.app'
META = {'id': 'dpl_demo', 'url': HOST, 'readyState': 'READY',
        'projectId': 'prj_demo', 'gitSource': {'sha': 'a' * 40}}


def _wire(body, length=None, extra=b''):
    headers = b'HTTP/1.1 200 OK\r\nConnection: close\r\n'
    if length is not None:
        headers += b'Content-Length: ' + str(length).encode() + b'\r\n'
    return headers + extra + b'\r\n' + body


class _WireSocket:
    def __init__(self, raw):
        self.raw = raw

    def makefile(self, *args):
        return io.BytesIO(self.raw)


class _WireConnection:
    """Replace only socket/TLS; parse real wire bytes with http.client."""
    def __init__(self, raw):
        self.response = http.client.HTTPResponse(_WireSocket(raw))
        self.requests = []
        self.closed = False

    def request(self, *args, **kwargs):
        self.requests.append((args, kwargs))

    def getresponse(self):
        self.response.begin()
        return self.response

    def close(self):
        self.closed = True
        self.response.close()


class BoundedResponseFramingTests(unittest.TestCase):
    def fetch(self, raw):
        connection = _WireConnection(raw)
        with patch('cloud.preview_http.public_addresses', return_value=['8.8.8.8']), \
             patch('cloud.preview_http._PinnedTLS', return_value=connection):
            result = bounded_get(HOST, '/', {}, 4096)
        self.assertTrue(connection.closed)
        return result, connection

    def denied(self, raw):
        connection = _WireConnection(raw)
        with patch('cloud.preview_http.public_addresses', return_value=['8.8.8.8']), \
             patch('cloud.preview_http._PinnedTLS', return_value=connection):
            with self.assertRaises(PublicationPending) as error:
                bounded_get(HOST, '/', {}, 4096)
        self.assertEqual(str(error.exception),
                         'Preview HTTP response unavailable or denied')
        self.assertTrue(connection.closed)
        return connection

    def test_complete_content_length_is_accepted(self):
        result, connection = self.fetch(_wire(b'<html>ok</html>', 15))
        self.assertEqual(result, (200, b'<html>ok</html>'))
        self.assertEqual(connection.response.length, 0)

    def test_truncated_content_length_is_denied(self):
        for body in (b'', b'<html>'):
            with self.subTest(body=body):
                connection = self.denied(_wire(body, 30))
                self.assertEqual(connection.response.length, 30 - len(body))

    def test_close_delimited_body_is_accepted(self):
        result, _ = self.fetch(_wire(b'<html>ok</html>'))
        self.assertEqual(result, (200, b'<html>ok</html>'))

    def test_complete_chunked_body_is_accepted(self):
        result, _ = self.fetch(_wire(
            b'3\r\nabc\r\n0\r\n\r\n', extra=b'Transfer-Encoding: chunked\r\n'))
        self.assertEqual(result, (200, b'abc'))

    def test_truncated_chunked_body_is_denied(self):
        self.denied(_wire(b'3\r\nab', extra=b'Transfer-Encoding: chunked\r\n'))

    def test_preview_flow_cannot_submit_positive_evidence_for_truncated_page(self):
        metadata = json.dumps(META).encode()
        connections = []

        def connect(host, address):
            raw = (_wire(metadata, len(metadata)) if host == 'api.vercel.com'
                   else _wire(b'', 30))
            connection = _WireConnection(raw)
            connections.append((host, connection))
            return connection

        calls = []
        row = {'preview_id': '33333333-3333-4333-8333-333333333333',
               'task_id': '11111111-1111-4111-8111-111111111111',
               'commit_sha': 'a' * 40, 'url': URL, 'forsok': 1}

        def rpc(name, args):
            calls.append((name, args))
            if name.endswith('_forsok'):
                return [row]
            return {'status': 'verifierad' if args['p_ok'] else 'misslyckad',
                    'ny': True}

        observer = VercelObserver(token='synthetic-not-a-real-key',
                                  team_id='team_demo', bindings={URL: 'dpl_demo'})
        with patch('cloud.preview_http.public_addresses', return_value=['8.8.8.8']), \
             patch('cloud.preview_http._PinnedTLS', side_effect=connect):
            result = verify_ready(
                worker_id='22222222-2222-4222-8222-222222222222', run_id=123,
                rpc=rpc, observe=observer,
                resolve=lambda task: {'project_id': 'prj_demo',
                                       'allowed_hosts': [HOST]})
        self.assertEqual(result[0]['status'], 'misslyckad')
        self.assertEqual(len(calls), 2)
        self.assertFalse(calls[-1][1]['p_ok'])
        self.assertIsNone(calls[-1][1]['p_bevis'])
        self.assertTrue(all(connection.closed for _, connection in connections))
        self.assertIn('Authorization', connections[0][1].requests[0][1]['headers'])
        self.assertNotIn('Authorization', connections[1][1].requests[0][1]['headers'])


if __name__ == '__main__':
    unittest.main()
