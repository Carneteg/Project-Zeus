"""Bind fresh cloud worktrees to credential-free, pinned local Git bases.

Runs before the agent, without model/provider/database credentials. The worker's
existing prepare() can then fetch origin/main locally, without a GitHub token.
This does not enable builds or support fetching old rework branches.
"""
import argparse
import os
from pathlib import Path
import tempfile

from cloud.base_transfer import BaseTransferError, _git, _path, _sha, restore


def _harden(repo, bundle):
    for name, value in (
        ('core.hooksPath', os.devnull), ('core.fsmonitor', 'false'),
        ('core.attributesFile', os.devnull), ('credential.helper', ''),
        ('protocol.allow', 'never'), ('protocol.file.allow', 'always'),
        ('submodule.recurse', 'false'), ('remote.origin.url', str(bundle)),
        ('remote.origin.fetch', '+refs/heads/main:refs/remotes/origin/main'),
    ):
        _git(repo, 'config', '--local', '--replace-all', name, value)


def _reject_credentials(repo):
    # --local excludes config.worktree even when Git will use it later. Fresh
    # cloud checkouts must not carry this second configuration scope at all.
    worktree_config = repo / '.git' / 'config.worktree'
    if worktree_config.exists() or worktree_config.is_symlink():
        raise BaseTransferError('Credential-bearing Git configuration is forbidden')
    # Read key NAMES only. Never return configuration values in an error.
    names = _git(repo, 'config', '--no-includes', '--local', '--name-only', '--list').lower().splitlines()
    if any(name.startswith(('credential.', 'include.', 'includeif.'))
           or name == 'extensions.worktreeconfig'
           or (name.startswith('url.') and name.endswith(('.insteadof', '.pushinsteadof')))
           or (name.startswith('http.') and name.endswith(('.extraheader', '.cookiefile', '.sslcert', '.sslkey')))
           or (name.startswith('remote.') and name.endswith('.pushurl')) for name in names):
        raise BaseTransferError('Credential-bearing Git configuration is forbidden')
    for remote in _git(repo, 'remote').splitlines():
        urls = _git(repo, 'remote', 'get-url', '--all', remote).splitlines()
        if any('@' in url or '?' in url or '#' in url for url in urls):
            raise BaseTransferError('Credential-bearing Git configuration is forbidden')


def bind(*, zeus_repo, products_repo, bases, zeus_sha, products_sha):
    """Both SHAs are preparation-job outputs, never generated artifact values."""
    _sha(zeus_sha)
    _sha(products_sha)
    zeus_repo, products_repo, bases = map(_path, (zeus_repo, products_repo, bases))
    if not (zeus_repo / '.git').is_dir() or (zeus_repo / '.git').is_symlink():
        raise BaseTransferError('Trusted checkout must have its own Git directory')
    _reject_credentials(zeus_repo)
    if (_git(zeus_repo, 'rev-parse', 'HEAD') != zeus_sha
            or Path(_git(zeus_repo, 'rev-parse', '--show-toplevel')).resolve() != zeus_repo.resolve()
            or _git(zeus_repo, 'status', '--porcelain', '--untracked-files=no')):
        raise BaseTransferError('Trusted checkout does not match pinned source')
    if (products_repo.exists() or not products_repo.parent.is_dir()
            or products_repo.is_relative_to(zeus_repo)
            or zeus_repo.is_relative_to(products_repo)):
        raise BaseTransferError('Product base must be new and separate')
    # Validate both self-contained packages BEFORE altering either repository.
    with tempfile.TemporaryDirectory(prefix='zeus-verified-bases-') as tmp:
        for typ, sha in (('zeus', zeus_sha), ('products', products_sha)):
            restore(bases / (typ + '.bundle'), Path(tmp) / (typ + '.git'), sha)
    products_repo.mkdir()
    _git(products_repo, 'init', '--template=', '--quiet')
    _git(products_repo, 'fetch', '--no-tags', '--no-write-fetch-head',
         str(bases / 'products.bundle'), 'refs/heads/main:refs/heads/main')
    _harden(products_repo, bases / 'products.bundle')
    _harden(zeus_repo, bases / 'zeus.bundle')
    return {'zeus': zeus_sha, 'products': products_sha}


def main(argv=None):
    parser = argparse.ArgumentParser()
    for name in ('zeus-repo', 'products-repo', 'bases', 'zeus-sha', 'products-sha'):
        parser.add_argument('--' + name, required=True)
    args = parser.parse_args(argv)
    try:
        bind(**vars(args))
        print('Pinned local Git bases ready; build activation unchanged')
        return 0
    except Exception:
        print('Build base preparation blocked: invalid source, package or destination')
        return 1


if __name__ == '__main__':
    raise SystemExit(main())

