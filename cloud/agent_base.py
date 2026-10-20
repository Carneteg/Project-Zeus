"""Bind fresh cloud worktrees to credential-free, pinned local Git bases.

Runs before the agent, without model/provider/database credentials. The worker's
existing prepare() can then fetch origin/main locally, without a GitHub token.
This does not enable builds or support fetching old rework branches.
"""
import argparse
import os
from pathlib import Path
import re
import tempfile

from cloud.base_transfer import BaseTransferError, _git, _path, _sha, restore


# The only local keys a fresh, credential-free checkout needs. Everything else
# fails closed: proxies, branch/submodule/LFS URLs, ssh and askpass commands,
# URL rewrites, includes and credential helpers alike.
ALLOWED_CONFIG = re.compile(
    r'core\.(repositoryformatversion|filemode|bare|logallrefupdates|ignorecase|precomposeunicode|symlinks)'
    r'|extensions\.objectformat|gc\.auto|user\.(name|email)'
    r'|remote\.[a-z0-9_-]+\.(url|fetch)|branch\.[^\s]+\.(remote|merge)')

# What `git sparse-checkout disable` writes to config.worktree, each set to false.
SPARSE_RESIDUE = {'core.sparsecheckout', 'core.sparsecheckoutcone', 'index.sparse'}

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
    # --local excludes config.worktree even when Git will use it later. A real
    # actions/checkout leaves one behind: `git sparse-checkout disable` writes it
    # and checkout then unsets extensions.worktreeConfig. Only that dormant,
    # all-false sparse residue is accepted; anything else in it fails closed.
    worktree_config = repo / '.git' / 'config.worktree'
    if worktree_config.is_symlink():
        raise BaseTransferError('Credential-bearing Git configuration is forbidden')
    if worktree_config.exists():
        if not worktree_config.is_file():
            raise BaseTransferError('Credential-bearing Git configuration is forbidden')
        residue = _git(repo, 'config', '-z', '--no-includes', '--file', str(worktree_config.resolve()), '--list')
        for name, _, value in (e.partition('\n') for e in residue.split('\0') if e):
            if name.lower() not in SPARSE_RESIDUE or value.lower() != 'false':
                raise BaseTransferError('Credential-bearing Git configuration is forbidden')
    # Values are read only to check them here and never appear in an error.
    # -z keeps a value with line breaks from posing as another key.
    entries = [e.partition('\n') for e in _git(repo, 'config', '-z', '--no-includes', '--local', '--list').split('\0') if e]
    remotes = set(_git(repo, 'remote').splitlines())
    for name, _, value in entries:
        name = name.lower()
        if not ALLOWED_CONFIG.fullmatch(name):
            raise BaseTransferError('Credential-bearing Git configuration is forbidden')
        # branch.<name>.remote may hold a URL instead of a remote's name.
        if name.endswith('.remote') and name.startswith('branch.') and value not in remotes:
            raise BaseTransferError('Credential-bearing Git configuration is forbidden')
    for remote in remotes:
        urls = _git(repo, 'remote', 'get-url', '--all', remote).splitlines()
        if any('@' in url or '?' in url or '#' in url for url in urls):
            raise BaseTransferError('Credential-bearing Git configuration is forbidden')



# Diagnostics may only print these fixed labels: a section name is free text in
# Git and can itself carry a secret, so anything unknown becomes one label.
KNOWN_SECTIONS = ('branch', 'core', 'credential', 'extensions', 'gc', 'http', 'include',
                  'includeif', 'index', 'lfs', 'protocol', 'remote', 'submodule', 'url', 'user')
UNKNOWN_SECTION = 'okänd sektion'


def _label(name):
    section = name.split('.', 1)[0].lower()
    return next((known for known in KNOWN_SECTIONS if known == section), UNKNOWN_SECTION)


def config_diagnosis(repo):
    """Why _reject_credentials refused, as fixed labels only: never values, never names."""
    repo = Path(repo)
    names = [e.split('\n', 1)[0] for e in _git(repo, 'config', '-z', '--no-includes', '--local', '--list').split('\0') if e]
    local = sorted({_label(n) for n in names if not ALLOWED_CONFIG.fullmatch(n.lower())})
    worktree = repo / '.git' / 'config.worktree'
    if worktree.is_symlink():
        extra = ['config.worktree är en symlänk']
    elif worktree.is_file():
        rest = [e.split('\n', 1)[0] for e in _git(repo, 'config', '-z', '--no-includes', '--file', str(worktree.resolve()), '--list').split('\0') if e]
        extra = ['config.worktree: ' + label for label in sorted({_label(n) for n in rest if n.lower() not in SPARSE_RESIDUE})]
    else:
        extra = ['config.worktree är inte en vanlig fil'] if worktree.exists() else []
    return local + extra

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

