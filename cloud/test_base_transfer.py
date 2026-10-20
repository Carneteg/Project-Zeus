from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

from cloud.base_transfer import pack, restore, BaseTransferError, main


class BaseTransferTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.repo = self.root / 'source'
        self.repo.mkdir()
        self.git('init', '-q', '-b', 'main')
        self.git('config', 'user.name', 'Test')
        self.git('config', 'user.email', 'test@example.invalid')
        (self.repo / 'app.py').write_text('print(1)\n')
        self.git('add', 'app.py')
        self.git('commit', '-qm', 'Base')
        self.sha = self.git('rev-parse', 'HEAD')
        self.bundle = self.root / 'base.bundle'
        self.dest = self.root / 'restored.git'

    def git(self, *args):
        return subprocess.check_output(['git', '-C', str(self.repo), *args],
                                       stderr=subprocess.DEVNULL).decode().strip()

    def test_real_bundle_has_objects_but_no_credentials_config_or_hooks(self):
        secret = 'synthetic-do-not-transfer'
        self.git('config', 'http.extraheader', secret)
        (self.repo / '.git' / 'hooks' / 'post-checkout').write_text(secret)
        (self.repo / 'untracked-secret').write_text(secret)
        pack(self.repo, self.bundle, self.sha)
        restore(self.bundle, self.dest, self.sha)
        self.assertEqual(subprocess.check_output(['git', '--git-dir', str(self.dest),
                         'show', 'main:app.py']).decode(), 'print(1)\n')
        self.assertNotIn(secret, (self.dest / 'config').read_text())
        self.assertEqual(list((self.dest / 'hooks').glob('*')), [])
        self.assertFalse((self.dest / 'untracked-secret').exists())
        self.assertNotIn(secret.encode(), self.bundle.read_bytes())

    def test_pack_wrong_pinned_main(self):
        with self.assertRaises(BaseTransferError):
            pack(self.repo, self.bundle, 'f' * 40)
        self.assertFalse(self.bundle.exists())

    def test_restore_wrong_pinned_commit(self):
        pack(self.repo, self.bundle, self.sha)
        with self.assertRaises(BaseTransferError):
            restore(self.bundle, self.dest, 'f' * 40)

    def test_no_overwrite_of_bundle_or_destination(self):
        pack(self.repo, self.bundle, self.sha)
        with self.assertRaises(BaseTransferError):
            pack(self.repo, self.bundle, self.sha)
        self.dest.mkdir()
        with self.assertRaises(BaseTransferError):
            restore(self.bundle, self.dest, self.sha)

    def test_link_and_linked_parent_rejected(self):
        pack(self.repo, self.bundle, self.sha)
        link = self.root / 'link'
        link.symlink_to(self.bundle)
        with self.assertRaises(BaseTransferError):
            restore(link, self.dest, self.sha)
        link.unlink()
        link.symlink_to(self.root, target_is_directory=True)
        with self.assertRaises(BaseTransferError):
            restore(link / 'base.bundle', self.dest, self.sha)

    def test_corrupt_bundle_and_oversize(self):
        self.bundle.write_bytes(b'not a bundle')
        with self.assertRaises(BaseTransferError):
            restore(self.bundle, self.dest, self.sha)
        with patch('cloud.base_transfer.MAX_BYTES', 2):
            with self.assertRaises(BaseTransferError):
                restore(self.bundle, self.root / 'other.git', self.sha)

    def test_extra_advertised_branch_rejected(self):
        self.git('branch', 'extra')
        self.git('bundle', 'create', str(self.bundle), '--all')
        with self.assertRaises(BaseTransferError):
            restore(self.bundle, self.dest, self.sha)

    def test_shallow_base_rejected(self):
        (self.repo / '.git' / 'shallow').write_text(self.sha + '\n')
        with self.assertRaises(BaseTransferError):
            pack(self.repo, self.bundle, self.sha)

    def test_cli_sanitizes_error(self):
        with patch('builtins.print') as output:
            self.assertEqual(main(['pack', '--source', str(self.repo), '--destination',
                str(self.bundle), '--sha', 'secret-value']), 1)
        self.assertNotIn('secret-value', str(output.call_args))


if __name__ == '__main__':
    unittest.main()
