"""Pinned OFFLINE diagnosis, not a passing product/security regression.

Run from this branch's root:
    python3 docs/cloud/reviews/HTTP-FRAMING-20261020.py

PASS means the current incomplete-response defect was reproduced. After a fix,
convert the defect assertions into fail-closed regressions in cloud/, rather
than keeping these diagnostic success expectations. No network or DB is used.
"""
import hashlib
import http.client
import io
import json
from pathlib import Path
import sys
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from cloud.preview_flow import verify_ready
from cloud.preview_http import VercelObserver, bounded_get
from cloud.publish_flow import PublicationPending

PINNED = {
    'cloud/preview_http.py': {
        '28c79497d659c8bd28fecc05ac3e67fe3bb259e0',
        '8bbc063742d7f1e1b4782c82ada9ead87108e53f'},
    'cloud/preview_flow.py': {'69dea9e3c2fc46e776798bb9df4a35b8988c2023'},
    'cloud/publish_flow.py': {'8a9bf814101e136d1d6de5063bd29e055179526f'},
    'cloud/publish_validate.py': {'d3e27870802365bdedaec4b0f6dc309014c935a6'},
}
URL = 'https://demo-immutable.vercel.app'
HOST = 'demo-immutable.vercel.app'
META = {'id': 'dpl_demo', 'url': HOST, 'readyState': 'READY',
        'projectId': 'prj_demo', 'gitSource': {'sha': 'a' * 40}}


def wire(body, length=None, extra=b''):
    headers = b'HTTP/1.1 200 OK\r\nConnection: close\r\n'
    if length is not None:
        headers += b'Content-Length: ' + str(length).encode() + b'\r\n'
    return headers + extra + b'\r\n' + body


class WireSocket:
    def __init__(self, raw):
        self.raw = raw

    def makefile(self, *args):
        return io.BytesIO(self.raw)


class WireConnection:
    """Replace only socket/TLS; parse real HTTP bytes with stdlib."""
    def __init__(self, raw):
        self.response = http.client.HTTPResponse(WireSocket(raw))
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


class FramingDiagnosis(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        for path, allowed in PINNED.items():
            raw = (ROOT / path).read_bytes()
            blob = hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest()
            if blob not in allowed:
                raise AssertionError('Unreviewed source bytes: ' + path + ' ' + blob)

    def fetch(self, raw):
        connection = WireConnection(raw)
        with patch('cloud.preview_http.public_addresses', return_value=['8.8.8.8']), \
             patch('cloud.preview_http._PinnedTLS', return_value=connection):
            result = bounded_get(HOST, '/', {}, 4096)
        self.assertTrue(connection.closed)
        return result, connection

    def test_complete_content_length_positive_control(self):
        result, connection = self.fetch(wire(b'<html>ok</html>', 15))
        self.assertEqual(result, (200, b'<html>ok</html>'))
        self.assertEqual(connection.response.length, 0)

    def test_close_delimited_positive_control(self):
        result, _ = self.fetch(wire(b'<html>ok</html>'))
        self.assertEqual(result, (200, b'<html>ok</html>'))

    def test_complete_chunked_positive_control(self):
        result, _ = self.fetch(wire(b'3\r\nabc\r\n0\r\n\r\n', extra=b'Transfer-Encoding: chunked\r\n'))
        self.assertEqual(result, (200, b'abc'))

    def test_diagnosis_incomplete_content_length_is_accepted(self):
        for body in (b'', b'<html>'):
            with self.subTest(body=body):
                result, connection = self.fetch(wire(body, 30))
                self.assertEqual(result, (200, body))
                self.assertEqual(connection.response.length, 30 - len(body))

    def test_malformed_chunked_body_is_denied_positive_control(self):
        connection = WireConnection(wire(b'3\r\nab', extra=b'Transfer-Encoding: chunked\r\n'))
        with patch('cloud.preview_http.public_addresses', return_value=['8.8.8.8']), \
             patch('cloud.preview_http._PinnedTLS', return_value=connection):
            with self.assertRaises(PublicationPending) as error:
                bounded_get(HOST, '/', {}, 4096)
        self.assertEqual(str(error.exception), 'Preview HTTP response unavailable or denied')
        self.assertTrue(connection.closed)

    def test_diagnosis_real_preview_client_submits_ok_for_missing_page_body(self):
        raw_metadata = json.dumps(META).encode()
        connections = []
        def connect(host, address):
            raw = (wire(raw_metadata, len(raw_metadata)) if host == 'api.vercel.com'
                   else wire(b'', 30))
            connection = WireConnection(raw)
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
            return {'status': 'verifierad' if args['p_ok'] else 'misslyckad', 'ny': True}
        observer = VercelObserver(token='synthetic-not-a-real-key', team_id='team_demo',
                                  bindings={URL: 'dpl_demo'})
        with patch('cloud.preview_http.public_addresses', return_value=['8.8.8.8']), \
             patch('cloud.preview_http._PinnedTLS', side_effect=connect):
            result = verify_ready(worker_id='22222222-2222-4222-8222-222222222222',
                run_id=123, rpc=rpc, observe=observer,
                resolve=lambda task: {'project_id': 'prj_demo', 'allowed_hosts': [HOST]})
        self.assertEqual(result[0]['status'], 'verifierad')
        self.assertEqual(len(calls), 2)
        self.assertTrue(calls[-1][1]['p_ok'])
        self.assertEqual(calls[-1][1]['p_bevis']['http_status'], 200)
        self.assertEqual(connections[-1][1].response.length, 30)
        self.assertTrue(all(connection.closed for _, connection in connections))
        self.assertIn('Authorization', connections[0][1].requests[0][1]['headers'])
        self.assertNotIn('Authorization', connections[1][1].requests[0][1]['headers'])


if __name__ == '__main__':
    unittest.main(verbosity=2)
