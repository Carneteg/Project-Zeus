from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

from cloud.agent_base import bind
from cloud.base_transfer import pack, BaseTransferError


class AgentBaseTests(unittest.TestCase):
    def git(self, repo, *args):
        return subprocess.check_output(['git', '-C', str(repo), *args],
            stderr=subprocess.DEVNULL).decode().strip()

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.bases = self.root / 'bases'
        self.bases.mkdir()
        self.repos, self.shas = {}, {}
        for typ in ('zeus', 'products'):
            repo = self.root / typ
            repo.mkdir()
            self.git(repo, 'init', '-q', '-b', 'main')
            self.git(repo, 'config', 'user.name', 'Test')
            self.git(repo, 'config', 'user.email', 'test@example.invalid')
            (repo / 'index.html').write_text(typ)
            self.git(repo, 'add', 'index.html')
            self.git(repo, 'commit', '-qm', 'Initial')
            self.repos[typ] = repo
            self.shas[typ] = self.git(repo, 'rev-parse', 'HEAD')
            pack(repo, self.bases / (typ + '.bundle'), self.shas[typ])
        self.dest = self.root / 'agent-products'

    def bind(self, **overrides):
        args = dict(zeus_repo=self.repos['zeus'], products_repo=self.dest,
            bases=self.bases, zeus_sha=self.shas['zeus'], products_sha=self.shas['products'])
        return bind(**(args | overrides))

    def test_worker_style_fetch_and_worktree_both_use_local_pinned_main(self):
        self.bind()
        for typ, repo in (('zeus', self.repos['zeus']), ('products', self.dest)):
            self.git(repo, 'fetch', '--no-tags', 'origin', 'main')
            self.assertEqual(self.git(repo, 'rev-parse', 'FETCH_HEAD'), self.shas[typ])
            tree = self.root / (typ + '-worktree')
            self.git(repo, 'worktree', 'add', '--detach', str(tree), self.shas[typ])
            self.assertEqual((tree / 'index.html').read_text(), typ)
            self.assertEqual(self.git(repo, 'config', 'core.hooksPath'), '/dev/null')
            self.assertFalse(self.git(repo, 'remote', 'get-url', 'origin').startswith('https:'))

    def test_bad_second_bundle_does_not_change_first_repository(self):
        self.git(self.repos['zeus'], 'remote', 'add', 'origin', 'https://example.invalid/original')
        (self.bases / 'products.bundle').write_bytes(b'corrupt')
        with self.assertRaises(BaseTransferError):
            self.bind()
        self.assertEqual(self.git(self.repos['zeus'], 'remote', 'get-url', 'origin'),
                         'https://example.invalid/original')
        self.assertFalse(self.dest.exists())

    def test_source_changed_since_pin_rejected(self):
        (self.repos['zeus'] / 'index.html').write_text('changed')
        with self.assertRaises(BaseTransferError):
            self.bind()

    def test_wrong_source_commit_rejected(self):
        with self.assertRaises(BaseTransferError):
            self.bind(zeus_sha='f' * 40)

    def test_existing_product_repo_is_never_rebound(self):
        with self.assertRaises(BaseTransferError):
            self.bind(products_repo=self.repos['products'])
        self.assertEqual(self.git(self.repos['products'], 'rev-parse', 'HEAD'), self.shas['products'])

    def test_nested_product_destination_rejected(self):
        with self.assertRaises(BaseTransferError):
            self.bind(products_repo=self.repos['zeus'] / 'nested')

    def test_symlinked_bundle_parent_rejected(self):
        link = self.root / 'linked'
        link.symlink_to(self.bases, target_is_directory=True)
        with self.assertRaises(BaseTransferError):
            self.bind(bases=link)

    def test_saved_credentials_rejected_before_any_repository_change(self):
        for key in ('http.https://github.com/.extraheader', 'credential.helper',
                    'include.path', 'remote.origin.pushurl'):
            with self.subTest(key=key):
                self.git(self.repos['zeus'], 'config', key, 'synthetic-private-value')
                with self.assertRaises(BaseTransferError) as error:
                    self.bind()
                self.assertNotIn('synthetic-private-value', str(error.exception))
                self.assertFalse(self.dest.exists())
                self.git(self.repos['zeus'], 'config', '--unset', key)

    def test_credential_url_rejected_without_echoing_value(self):
        self.git(self.repos['zeus'], 'remote', 'add', 'origin',
                 'https://synthetic-private-value@example.invalid/repo')
        with self.assertRaises(BaseTransferError) as error:
            self.bind()
        self.assertNotIn('synthetic-private-value', str(error.exception))
        self.assertFalse(self.dest.exists())

    def assert_config_rejected(self):
        repo = self.repos['zeus']
        before = (repo / '.git/config').read_bytes()
        with patch('cloud.agent_base._harden') as harden:
            with self.assertRaises(BaseTransferError) as error:
                self.bind()
            harden.assert_not_called()
        self.assertNotIn('synthetic-private-value', str(error.exception))
        self.assertEqual((repo / '.git/config').read_bytes(), before)
        self.assertFalse(self.dest.exists())

    def test_worktree_credentials_rejected_before_binding(self):
        repo = self.repos['zeus']
        self.git(repo, 'config', 'extensions.worktreeConfig', 'true')
        self.git(repo, 'config', '--worktree', 'credential.helper', 'synthetic-private-value')
        config = repo / '.git/config.worktree'
        before = config.read_bytes()
        self.assert_config_rejected()
        self.assertEqual(config.read_bytes(), before)

    def test_url_rewrite_credentials_rejected_before_binding(self):
        self.git(self.repos['zeus'], 'config',
                 'url.https://synthetic-private-value@example.invalid/.insteadOf',
                 'https://example.invalid/')
        self.assert_config_rejected()

    def test_push_url_rewrite_credentials_rejected_before_binding(self):
        self.git(self.repos['zeus'], 'config',
                 'url.https://synthetic-private-value@example.invalid/.pushInsteadOf',
                 'https://example.invalid/')
        self.assert_config_rejected()

    def test_dormant_worktree_config_rejected(self):
        config = self.repos['zeus'] / '.git/config.worktree'
        config.write_text('[credential]\nhelper = synthetic-private-value\n')
        self.assert_config_rejected()

    def test_symlinked_worktree_config_rejected_without_following(self):
        target = self.root / 'synthetic-config'
        target.write_text('[credential]\nhelper = synthetic-private-value\n')
        (self.repos['zeus'] / '.git/config.worktree').symlink_to(target)
        self.assert_config_rejected()

    def test_worktree_extension_rejected_without_config_file(self):
        self.git(self.repos['zeus'], 'config', 'extensions.worktreeConfig', 'true')
        self.assert_config_rejected()

    def test_additional_remote_url_credentials_rejected(self):
        repo = self.repos['zeus']
        self.git(repo, 'remote', 'add', 'origin', 'https://example.invalid/clean')
        self.git(repo, 'config', '--add', 'remote.origin.url',
                 'https://synthetic-private-value@example.invalid/second')
        self.assert_config_rejected()

    def test_remaining_credential_keys_rejected_before_binding(self):
        keys = ('includeIf.gitdir:/synthetic/.path',
                'http.https://example.invalid/.sslKey',
                'http.https://example.invalid/.sslCert',
                'http.https://example.invalid/.cookieFile')
        for key in keys:
            with self.subTest(key=key):
                self.git(self.repos['zeus'], 'config', key, 'synthetic-private-value')
                self.assert_config_rejected()
                self.git(self.repos['zeus'], 'config', '--unset', key)

    def test_remote_query_and_fragment_rejected_before_binding(self):
        for suffix in ('?synthetic-private-value', '#synthetic-private-value'):
            with self.subTest(suffix=suffix):
                self.git(self.repos['zeus'], 'config', 'remote.origin.url',
                         'https://example.invalid/repo' + suffix)
                self.assert_config_rejected()

    def test_unlisted_credential_bearing_keys_fail_closed(self):
        # #102 review: every key below passed the old denylist into the agent checkout.
        keys = (('http.proxy', 'http://u:synthetic-private-value@proxy.invalid'),
                ('http.https://example.invalid/.proxy', 'http://u:synthetic-private-value@proxy.invalid'),
                ('remote.origin.proxy', 'http://u:synthetic-private-value@proxy.invalid'),
                ('branch.main.pushRemote', 'https://synthetic-private-value@example.invalid/r'),
                ('submodule.x.url', 'https://synthetic-private-value@example.invalid/s'),
                ('lfs.url', 'https://synthetic-private-value@example.invalid/l'),
                ('core.sshCommand', 'ssh -i /synthetic-private-value/key'),
                ('core.askPass', '/synthetic-private-value/askpass'),
                ('http.emptyAuth', 'true'),
                ('color.ui', 'synthetic-private-value'))
        for key, value in keys:
            with self.subTest(key=key):
                self.git(self.repos['zeus'], 'config', key, value)
                self.assert_config_rejected()
                self.git(self.repos['zeus'], 'config', '--unset', key)

    def test_branch_remote_must_name_a_configured_remote(self):
        repo = self.repos['zeus']
        self.git(repo, 'config', 'branch.main.remote', 'https://synthetic-private-value@example.invalid/r')
        self.assert_config_rejected()
        self.git(repo, 'config', 'branch.main.remote', 'missing')
        self.assert_config_rejected()

    def test_actions_checkout_sparse_residue_still_binds(self):
        # Exactly what actions/checkout leaves: sparse-checkout disable, then
        # extensions.worktreeConfig unset. Found by the preflight on a real checkout.
        repo = self.repos['zeus']
        self.git(repo, 'sparse-checkout', 'disable')
        self.git(repo, 'config', '--local', '--unset-all', 'extensions.worktreeConfig')
        self.assertTrue((repo / '.git/config.worktree').is_file())
        self.bind()
        self.assertTrue(self.dest.exists())

    def test_sparse_residue_with_anything_else_is_rejected(self):
        config = self.repos['zeus'] / '.git/config.worktree'
        for text in ('[core]\n\tsparseCheckout = true\n',
                     '[core]\n\tsparseCheckout = false\n[credential]\n\thelper = synthetic-private-value\n',
                     '[core]\n\tsshCommand = ssh -i /synthetic-private-value\n'):
            with self.subTest(text=text.split('\n')[-2]):
                config.write_text(text)
                self.assert_config_rejected()
        config.unlink()

    def test_diagnosis_prints_only_fixed_labels(self):
        from cloud.agent_base import config_diagnosis, KNOWN_SECTIONS, UNKNOWN_SECTION
        repo = self.repos['zeus']
        marker = 'sk-proj-' + 'a' * 24  # synthetic; a section name is free text in Git
        self.git(repo, 'config', marker + '.x', 'synthetic-private-value')
        self.git(repo, 'config', 'http.https://synthetic-private-value@example.invalid/.proxy', 'x')
        (repo / '.git/config.worktree').write_text('[%s]\n\tx = synthetic-private-value\n' % marker)
        labels = config_diagnosis(repo)
        text = repr(labels)
        self.assertNotIn(marker, text)
        self.assertNotIn('synthetic-private-value', text)
        self.assertNotIn('example.invalid', text)
        self.assertIn(UNKNOWN_SECTION, labels)
        self.assertIn('http', labels)
        self.assertIn('config.worktree: ' + UNKNOWN_SECTION, labels)
        allowed = set(KNOWN_SECTIONS) | {UNKNOWN_SECTION}
        for label in labels:
            self.assertIn(label.removeprefix('config.worktree: '), allowed)

    def test_ordinary_checkout_keys_still_bind(self):
        repo = self.repos['zeus']
        self.git(repo, 'remote', 'add', 'origin', 'https://example.invalid/clean')
        self.git(repo, 'config', 'gc.auto', '0')
        self.git(repo, 'config', 'branch.main.remote', 'origin')
        self.git(repo, 'config', 'branch.main.merge', 'refs/heads/main')
        self.bind()
        self.assertTrue(self.dest.exists())


if __name__ == '__main__':
    unittest.main()


