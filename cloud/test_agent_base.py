from pathlib import Path
import subprocess
import tempfile
import unittest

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


if __name__ == '__main__':
    unittest.main()
