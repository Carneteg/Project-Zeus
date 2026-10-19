"""Real Git bundles exercise the untrusted-artifact publication boundary."""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from cloud import publish_validate as p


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
        result = {'schema': 1, 'ok': True, 'commit': commit, 'kommando': 'python -m unittest', 'antal': 3, 'misslyckade': 0}
        return bundle, manifest, result, identity

    def validate(self, values):
        return p.validate_publication(self.repo, *values)

    def test_product_receipt_uses_trusted_target(self):
        receipt = self.validate(self.bundle())
        self.assertEqual(receipt['mal_ref'], 'zeus/p-demo-123')
        self.assertEqual(receipt['changed_paths'], ['demo/index.html'])
        self.assertTrue(receipt['validated'])
        self.assertNotIn('token', json.dumps(receipt))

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

    def test_zeus_requires_explicit_reviewed_paths(self):
        b, m, r, t = self.bundle({'docs/example.txt': 'reviewed'})
        del m['projekt_slug']; del t['projekt_slug']
        m['typ'] = t['typ'] = 'zeus'
        with self.assertRaises(p.PublicationRejected):
            self.validate((b, m, r, t))
        t['allowed_paths'] = ['docs/example.txt']
        self.assertEqual(self.validate((b, m, r, t))['mal_ref'], 'zeus/b-11111111-123')


if __name__ == '__main__':
    unittest.main()
