"""DNS address-policy regression tests; subprocess/TLS are always mocked."""
import json
import ssl
import unittest
from unittest.mock import patch

from cloud.preview_http import _global_unicast, bounded_get, public_addresses
from cloud.publish_flow import PublicationPending


NAT64_DENIED = ('64:ff9b::127.0.0.1', '64:ff9b::169.254.169.254',
                 '64:ff9b::10.0.0.1', '64:ff9b::8.8.8.8',
                 '64:ff9b:1::7f00:1', '64:ff9b:1::a9fe:a9fe')
IPV4_COMPATIBLE_DENIED = ('::127.0.0.1', '::169.254.169.254',
                           '::10.0.0.1', '::8.8.8.8')
TRANSLATION_DENIED = NAT64_DENIED + IPV4_COMPATIBLE_DENIED
SITE_LOCAL_DENIED = ('fec0::', 'fec0::1',
                     'feff:ffff:ffff:ffff:ffff:ffff:ffff:ffff')
RESERVED_IPV6_DENIED = ('4000::1', '5f00::1', 'fbff::1')
MAPPED_IPV4_DENIED = ('::ffff:127.0.0.1', '::ffff:10.0.0.1',
                      '::ffff:169.254.169.254', '::ffff:224.0.0.1',
                      '::ffff:240.0.0.1', '::ffff:100.64.0.1')
DENIED = ('224.0.0.1', '239.255.255.250', 'ff02::1', 'ff0e::1',
          '2606:4700:4700::1111%lo',
          '2606:4700:4700::1111%1') + TRANSLATION_DENIED + \
          SITE_LOCAL_DENIED + RESERVED_IPV6_DENIED + MAPPED_IPV4_DENIED


class PreviewAddressPolicyTests(unittest.TestCase):
    def test_multicast_and_scoped_addresses_are_denied(self):
        for address in DENIED:
            with self.subTest(address=address), \
                 patch('cloud.preview_http.subprocess.run') as process:
                process.return_value.stdout = json.dumps([address]).encode()
                with self.assertRaises(PublicationPending):
                    public_addresses('demo-immutable.vercel.app')

    def test_ipv6_translation_prefixes_are_denied(self):
        for address in TRANSLATION_DENIED:
            with self.subTest(address=address):
                self.assertFalse(_global_unicast(address))

    def test_non_public_ipv6_classes_are_denied(self):
        for address in SITE_LOCAL_DENIED + RESERVED_IPV6_DENIED + MAPPED_IPV4_DENIED:
            with self.subTest(address=address):
                self.assertFalse(_global_unicast(address))

    def test_mixed_answers_are_denied_regardless_of_order(self):
        for address in DENIED:
            for addresses in ([address, '8.8.8.8'], ['8.8.8.8', address]):
                with self.subTest(addresses=addresses), \
                     patch('cloud.preview_http.subprocess.run') as process:
                    process.return_value.stdout = json.dumps(addresses).encode()
                    with self.assertRaises(PublicationPending):
                        public_addresses('demo-immutable.vercel.app')

    def test_denial_happens_before_tls_or_http_with_no_raw_error(self):
        for address in DENIED:
            with self.subTest(address=address), \
                 patch('cloud.preview_http.subprocess.run') as process, \
                 patch('cloud.preview_http._PinnedTLS') as tls:
                process.return_value.stdout = json.dumps([address]).encode()
                with self.assertRaises(PublicationPending) as error:
                    bounded_get('demo-immutable.vercel.app', '/',
                                {'Authorization': 'Bearer synthetic-only'}, 1000)
                tls.assert_not_called()
                self.assertEqual(str(error.exception),
                                 'Preview HTTP response unavailable or denied')
                self.assertNotIn(address, str(error.exception))
                self.assertNotIn('synthetic-only', str(error.exception))

    def test_global_unicast_ipv4_ipv6_and_mapped_ipv4_still_pass(self):
        addresses = ['8.8.8.8', '2606:4700:4700::1111',
                     '2001:4860:4860::8888', '::ffff:8.8.8.8']
        with patch('cloud.preview_http.subprocess.run') as process:
            process.return_value.stdout = json.dumps(addresses).encode()
            self.assertEqual(public_addresses('demo-immutable.vercel.app'), addresses)
            self.assertEqual(process.call_args.kwargs['timeout'], 5)
            self.assertEqual(process.call_args.kwargs['env'], {})

    def test_runner_forwarder_is_allowed_for_github_api_only(self):
        # Some GitHub runners answer 127.0.0.2 for api.github.com; the build orders stopped on it 2026-12-26.
        def answer(host, addresses):
            with patch('cloud.preview_http.subprocess.run') as process:
                process.return_value.stdout = json.dumps(addresses).encode()
                return public_addresses(host)
        self.assertEqual(answer('api.github.com', ['127.0.0.2']), ['127.0.0.2'])
        for host, addresses in (('demo-immutable.vercel.app', ['127.0.0.2']), ('api.vercel.com', ['127.0.0.2']),
                                ('api.github.com.example.com', ['127.0.0.2']), ('api.github.com', ['127.0.0.1']),
                                ('api.github.com', ['127.0.0.2', '127.0.0.3']), ('api.github.com', ['10.0.0.1']),
                                ('api.github.com', ['127.0.0.2', '140.82.114.6'])):
            with self.subTest(host=host, addresses=addresses), self.assertRaises(PublicationPending):
                answer(host, addresses)

    def test_runner_forwarder_must_present_the_certificate_of_github(self):
        with patch('cloud.preview_http.subprocess.run') as process, \
             patch('cloud.preview_http.socket.create_connection') as connect, \
             patch('cloud.preview_http.ssl.create_default_context') as context:
            process.return_value.stdout = b'["127.0.0.2"]'
            context.return_value.wrap_socket.side_effect = ssl.SSLCertVerificationError('synthetic')
            with self.assertRaises(PublicationPending):
                bounded_get('api.github.com', '/zen', {}, 1000)
            self.assertEqual(connect.call_args.args[0], ('127.0.0.2', 443))
            self.assertEqual(context.return_value.wrap_socket.call_args.kwargs['server_hostname'], 'api.github.com')


if __name__ == '__main__':
    unittest.main()

