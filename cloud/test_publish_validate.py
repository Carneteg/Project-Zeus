"""Real Git bundles exercise the untrusted-artifact publication boundary."""
import base64
import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch
from cloud import publish_validate as p
import ast


class PublicationTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.repo = self.root / 'repo'
        self.repo.mkdir()
        self.git('init', '-q', '-b', 'main')
        self.git('config', 'user.email', 'test@example.invalid')
        self.git('config', 'user.name', 'Test')
        (self.repo / 'README.md').write_text('trusted base')
        self.git('add', '.')
        self.git('commit', '-qm', 'base')
        self.base = self.git('rev-parse', 'HEAD')

    def git(self, *args):
        env = dict(os.environ, GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM='1')
        return subprocess.run(['git', '-c', 'gc.auto=0', '-c', 'maintenance.auto=false', '-C', str(self.repo), *args],
                              env=env, capture_output=True, text=True, check=True).stdout.strip()

    def bundle(self, files=None, symlink=None):
        for name, content in (files or {'demo/index.html': '<h1>Hello</h1>'}).items():
            f = self.repo / name
            f.parent.mkdir(parents=True, exist_ok=True)
            f.write_text(content)
        if symlink:
            os.symlink('/etc/passwd', self.repo / symlink)
        self.git('add', '.')
        self.git('commit', '-qm', 'product')
        commit = self.git('rev-parse', 'HEAD')
        bundle = self.root / 'build.bundle'
        self.git('bundle', 'create', str(bundle), self.base + '..HEAD')
        identity = {'task_id': '11111111-1111-4111-8111-111111111111', 'run_id': 123, 'run_attempt': 1,
                    'bas_sha': self.base, 'commit_sha': commit, 'paket_sha256': hashlib.sha256(bundle.read_bytes()).hexdigest(),
                    'typ': 'projekt', 'projekt_slug': 'demo'}
        manifest = {'schema': 1, **identity}
        result = {'schema': 1, 'ok': True, 'commit': commit, 'kommando': 'python -m unittest discover -v -s zeus_tests/demo', 'katalog': 'zeus_tests/demo', 'antal': 3, 'misslyckade': 0}
        return bundle, manifest, result, identity

    def validate(self, values):
        return p.validate_publication(self.repo, *values)

    def test_product_receipt_uses_trusted_target(self):
        receipt = self.validate(self.bundle())
        self.assertEqual(receipt['mal_ref'], 'zeus/p-demo-123')
        self.assertEqual(receipt['changed_paths'], ['demo/index.html'])
        self.assertTrue(receipt['validated'])
        self.assertNotIn('token', json.dumps(receipt))

    def test_project_test_files_are_scanned_without_execution(self):
        values = self.bundle({'demo/index.html': 'ok',
            'zeus_tests/demo/test_page.py': 'raise RuntimeError("never execute")'})
        self.assertTrue(self.validate(values)['validated'])
        for change in ({'katalog': 'zeus_tests/other'}, {'kommando': 'python -m unittest'},
                       {'katalog': 'tests'}, {'katalog': None}):
            with self.subTest(change=change), self.assertRaises(p.PublicationRejected):
                self.validate((values[0], values[1], {**values[2], **change}, values[3]))

    def test_test_filename_policy_matches_worker_without_importing_worker(self):
        # Read the reviewed literal only; publisher must not import worker code.
        source = Path(__file__).resolve().parents[1] / 'leverans.py'
        assignments = [node for node in ast.parse(source.read_text()).body
            if isinstance(node, ast.Assign)
            and any(isinstance(target, ast.Name) and target.id == 'PROJEKT_TESTFIL'
                    for target in node.targets)]
        self.assertEqual(len(assignments), 1)
        import re
        policy = re.compile(ast.literal_eval(assignments[0].value.args[0]))
        names = ['test_x.py', 'test_0.py', 'test_a_b.py', 'test_' + 'x' * 60 + '.py',
                 'test_.py', 'test_ü.py', 'test_A.py', 'test_' + 'x' * 61 + '.py',
                 'test_x.py.txt', 'helper.py', '__init__.py', 'sub/test_x.py']
        for name in names:
            with self.subTest(name=name):
                self.assertEqual(p._product_path('zeus_tests/demo/' + name, 'demo'),
                                 policy.fullmatch(name) is not None)

    def test_unicode_test_name_is_rejected_in_real_bundle(self):
        values = self.bundle({'demo/index.html': 'ok',
            'zeus_tests/demo/test_ü.py': 'raise RuntimeError("never execute")'})
        with self.assertRaisesRegex(p.PublicationRejected, 'outside allowed'):
            self.validate(values)

    def test_maximum_worker_test_name_is_accepted_without_execution(self):
        name = 'zeus_tests/demo/test_' + 'x' * 60 + '.py'
        values = self.bundle({'demo/index.html': 'ok',
            name: 'raise RuntimeError("never execute")'})
        self.assertTrue(self.validate(values)['validated'])

    def test_unchanged_invalid_own_test_name_is_rejected(self):
        path = self.repo / 'zeus_tests/demo/test_.py'
        path.parent.mkdir(parents=True)
        path.write_text('raise RuntimeError("never execute")')
        self.git('add', '.')
        self.git('commit', '-qm', 'existing malformed own test')
        self.base = self.git('rev-parse', 'HEAD')
        with self.assertRaisesRegex(p.PublicationRejected, 'Unsupported product file'):
            self.validate(self.bundle())

    def test_test_scope_is_flat_and_project_bound(self):
        for path in ('zeus_tests/other/test_page.py', 'zeus_tests/demo/sub/test_page.py',
                     'zeus_tests/demo/helper.py', 'tests/test_page.py'):
            with self.subTest(path=path), self.assertRaises(p.PublicationRejected):
                self.validate(self.bundle({'demo/index.html': path, path: 'x=1'}))

    def test_test_credentials_modes_and_sizes_are_rejected(self):
        secret = 'github_pat_' + 'x' * 50
        values = self.bundle({'demo/index.html': 'ok', 'zeus_tests/demo/test_secret.py': secret})
        with self.assertRaisesRegex(p.PublicationRejected, 'Credential'):
            self.validate(values)
        with patch.object(p, 'MAX_FILE', 20), self.assertRaises(p.PublicationRejected):
            self.validate(values)
        (self.repo / 'zeus_tests/demo/test_secret.py').write_text('x=1')
        (self.repo / 'zeus_tests/demo/test_secret.py').chmod(0o755)
        values = self.bundle({'demo/index.html': 'new'})
        with self.assertRaisesRegex(p.PublicationRejected, 'Links'):
            self.validate(values)


    def test_tampered_bundle_is_rejected(self):
        b, m, r, t = self.bundle()
        b.write_bytes(b.read_bytes() + b'tampered')
        with self.assertRaisesRegex(p.PublicationRejected, 'checksum'):
            self.validate((b, m, r, t))

    def test_identity_mismatch_or_injected_target_is_rejected(self):
        b, m, r, t = self.bundle()
        for key, value in [('run_attempt', 2), ('task_id', 'other'), ('projekt_slug', 'other'), ('schema', True), ('mal_ref', 'main')]:
            with self.subTest(key=key), self.assertRaises(p.PublicationRejected):
                self.validate((b, {**m, key: value}, r, t))

    def test_wrong_commit_red_or_contradictory_test_is_rejected(self):
        b, m, r, t = self.bundle()
        for change in [{'commit': 'a'*40}, {'ok': False}, {'misslyckade': 1}, {'antal': 0},
                       {'hoppade': 3}, {'forvantade_fel': 3}, {'sekunder': float('nan')}, {'antal': True}]:
            with self.subTest(change=change), self.assertRaises(p.PublicationRejected):
                self.validate((b, m, {**r, **change}, t))

    def test_cross_project_file_is_rejected(self):
        with self.assertRaisesRegex(p.PublicationRejected, 'outside'):
            self.validate(self.bundle({'demo/index.html': 'ok', 'other/data.txt': 'no'}))

    def test_symlink_is_rejected(self):
        with self.assertRaisesRegex(p.PublicationRejected, 'Links'):
            self.validate(self.bundle(symlink='demo/link.txt'))

    def test_credential_is_rejected_without_echoing_it(self):
        secret = 'github_pat_' + 'x' * 50
        with self.assertRaises(p.PublicationRejected) as error:
            self.validate(self.bundle({'demo/index.html': secret}))
        self.assertNotIn(secret, str(error.exception))

    def test_unsupported_file_is_rejected(self):
        with self.assertRaises(p.PublicationRejected):
            self.validate(self.bundle({'demo/index.html': 'ok', 'demo/run.py': 'print(1)'}))

    def test_missing_index_is_rejected(self):
        with self.assertRaisesRegex(p.PublicationRejected, 'index'):
            self.validate(self.bundle({'demo/style.css': 'body{}'}))

    def test_bundle_with_extra_advertised_ref_is_rejected(self):
        b, m, r, t = self.bundle()
        self.git('branch', 'extra')
        self.git('bundle', 'create', str(b), 'main', 'extra', '^' + self.base)
        t['paket_sha256'] = m['paket_sha256'] = hashlib.sha256(b.read_bytes()).hexdigest()
        with self.assertRaisesRegex(p.PublicationRejected, 'exactly'):
            self.validate((b, m, r, t))

    def test_duplicate_json_key_is_rejected(self):
        b, m, r, t = self.bundle()
        raw = json.dumps(m)[:-1] + ',"run_id":123}'
        with self.assertRaises(p.PublicationRejected):
            self.validate((b, raw, r, t))

    def test_zeus_requires_explicit_reviewed_probe_pair(self):
        script = 'scripts/zeus_cloud_probe_20261027_v5.py'
        test = 'tests/test_zeus_cloud_probe_20261027_v5.py'
        b, m, r, t = self.bundle({script: 'print("ok")\n', test: 'x = 1\n'})
        del m['projekt_slug']; del t['projekt_slug']
        m['typ'] = t['typ'] = 'zeus'
        r.pop('katalog'); r['kommando'] = 'python -m unittest discover -v -s tests'
        with self.assertRaises(p.PublicationRejected):
            self.validate((b, m, r, t))
        t['allowed_paths'] = [script, test]
        self.assertEqual(self.validate((b, m, r, t))['mal_ref'], 'zeus/b-11111111-123')

    def seed_other_product(self):
        other = self.repo / 'other'
        other.mkdir()
        (other / 'link.txt').symlink_to('/etc/passwd')
        (other / 'tool.sh').write_text('#!/bin/sh\nexit 0\n')
        (other / 'tool.sh').chmod(0o755)
        for i in range(8):
            (other / ('file%d.txt' % i)).write_text('unrelated' * 100)
        self.git('add', '.')
        self.git('commit', '-qm', 'other product')
        self.base = self.git('rev-parse', 'HEAD')

    def test_unrelated_product_does_not_consume_limits_or_block_modes(self):
        self.seed_other_product()
        with patch.object(p, 'MAX_FILES', 2), patch.object(p, 'MAX_TREE', 100):
            receipt = self.validate(self.bundle())
        self.assertEqual(receipt['tree_bytes'], len('<h1>Hello</h1>'))

    def test_own_product_still_has_file_and_byte_limits(self):
        values = self.bundle({'demo/index.html': 'ok', 'demo/a.txt': 'x' * 100})
        for name, limit in [('MAX_FILES', 1), ('MAX_TREE', 50), ('MAX_FILE', 50)]:
            with self.subTest(name=name), patch.object(p, name, limit):
                with self.assertRaisesRegex(p.PublicationRejected, 'size limit'):
                    self.validate(values)

    def test_long_tree_listing_within_file_limit_is_accepted(self):
        files = {'demo/index.html': 'ok'}
        for i in range(1900):
            files['demo/' + str(i).zfill(4) + 'x' * 215 + '.txt'] = 'x'
        self.assertTrue(self.validate(self.bundle(files))['validated'])

    def test_service_credentials_are_rejected_without_echo(self):
        tokens = ['sb_secret_' + 'x' * 32, 'sk_live_' + 'x' * 32,
                  'rk_live_' + 'x' * 32, 'whsec_' + 'x' * 32,
                  'AKIA' + 'A' * 16, 'AIza' + 'a' * 35]
        header = base64.urlsafe_b64encode(b'{"alg":"HS256"}').rstrip(b'=').decode()
        for role in ['service_role', '\\u0073ervice_role']:
            payload = ('{"role":"' + role + '"}').encode()
            tokens.append(header + '.' + base64.urlsafe_b64encode(payload).rstrip(b'=').decode() + '.' + 'x' * 43)
        for token in tokens:
            with self.subTest(kind=token[:5]):
                # A fresh real bundle for every credential; no scanner-only mock.
                values = self.bundle({'demo/index.html': token})
                with self.assertRaisesRegex(p.PublicationRejected, 'Credential') as error:
                    self.validate(values)
                self.assertNotIn(token, str(error.exception))

    def test_public_keys_and_anon_jwt_remain_allowed(self):
        header = base64.urlsafe_b64encode(b'{"alg":"HS256"}').rstrip(b'=').decode()
        payload = base64.urlsafe_b64encode(b'{"role":"anon"}').rstrip(b'=').decode()
        content = 'pk_live_' + 'x' * 32 + ' sb_publishable_' + 'x' * 32
        content += ' ' + header + '.' + payload + '.' + 'x' * 43
        self.assertTrue(self.validate(self.bundle({'demo/index.html': content}))['validated'])

    def test_unchanged_own_credentials_still_block_publication(self):
        demo = self.repo / 'demo'
        demo.mkdir()
        (demo / 'old.js').write_text('sb_secret_' + 'x' * 32)
        self.git('add', '.')
        self.git('commit', '-qm', 'existing own file')
        self.base = self.git('rev-parse', 'HEAD')
        with self.assertRaisesRegex(p.PublicationRejected, 'Credential'):
            self.validate(self.bundle())

    def test_unchanged_own_link_still_blocks_publication(self):
        demo = self.repo / 'demo'
        demo.mkdir()
        (demo / 'old.txt').symlink_to('/etc/passwd')
        self.git('add', '.')
        self.git('commit', '-qm', 'existing own link')
        self.base = self.git('rev-parse', 'HEAD')
        with self.assertRaisesRegex(p.PublicationRejected, 'Links'):
            self.validate(self.bundle())

    def test_malformed_jwt_is_not_executed_or_echoed(self):
        for payload in [b'not-json', b'{"role":', b'[]']:
            token = 'eyJhbGciOiJIUzI1NiJ9.' + base64.urlsafe_b64encode(payload).rstrip(b'=').decode() + '.signature'
            with self.subTest(payload=payload):
                self.assertFalse(p.contains_credential(token.encode()))


if __name__ == '__main__':
    unittest.main()

