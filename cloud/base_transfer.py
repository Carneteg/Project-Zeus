"""Transfer a pinned Git base between runners, without checkout credentials.

Only committed objects and one ref travel. No .git/config, hooks, working files
or environment values are copied. Never executes code from the repository.
"""
import argparse
import os
from pathlib import Path
import re
import stat
import subprocess
import tempfile

SHA = re.compile(r'[0-9a-f]{40}')
MAX_BYTES = 256 * 1024 * 1024


class BaseTransferError(RuntimeError):
    pass


def _path(path):
    path = Path(path).absolute()
    if any(p.is_symlink() for p in (path, *path.parents)):
        raise BaseTransferError('Base path contains a link')
    return path


def _git(repo, *args):
    with tempfile.TemporaryDirectory(prefix='zeus-base-home-') as home:
        env = {'PATH': os.defpath, 'HOME': home, 'GIT_CONFIG_GLOBAL': os.devnull,
               'GIT_CONFIG_NOSYSTEM': '1', 'GIT_TERMINAL_PROMPT': '0',
               'GIT_NO_REPLACE_OBJECTS': '1', 'LC_ALL': 'C'}
        try:
            result = subprocess.run(['git', '--no-replace-objects', '-c',
                'core.hooksPath=' + os.devnull, '-c', 'protocol.allow=never',
                '-c', 'protocol.file.allow=always', '-c', 'gc.auto=0',
                '-c', 'maintenance.auto=false', '-C', str(repo), *args],
                env=env, capture_output=True, timeout=120, check=True)
            if len(result.stdout) > 65536:
                raise ValueError()
            return result.stdout.strip().decode('ascii')
        except Exception:
            raise BaseTransferError('Pinned Git base unavailable or invalid') from None


def _sha(value):
    if not isinstance(value, str) or not SHA.fullmatch(value):
        raise BaseTransferError('Invalid pinned base commit')


def pack(repo, output, expected_sha):
    """Trusted preparation job pins main; downstream jobs receive that exact SHA."""
    _sha(expected_sha)
    repo, output = _path(repo), _path(output)
    if output.exists() or not output.parent.is_dir():
        raise BaseTransferError('Base output must be new')
    if (_git(repo, 'rev-parse', '--is-shallow-repository') != 'false'
            or _git(repo, 'rev-parse', 'refs/heads/main') != expected_sha):
        raise BaseTransferError('Base must be complete and match pinned main')
    try:
        _git(repo, 'bundle', 'create', str(output), 'refs/heads/main')
        if not 0 < output.stat().st_size <= MAX_BYTES:
            raise BaseTransferError('Base exceeds transfer limit')
        return expected_sha
    except Exception:
        output.unlink(missing_ok=True)
        raise BaseTransferError('Base package unavailable or exceeds limit') from None


def restore(bundle, destination, expected_sha):
    """Fresh bare object store for validators; never checks out generated files.

    expected_sha must come from the trusted preparation job, never the agent's
    manifest. Both tests and publisher restore the same preparation artifact.
    """
    _sha(expected_sha)
    bundle, destination = _path(bundle), _path(destination)
    info = bundle.stat()
    if not stat.S_ISREG(info.st_mode) or not 0 < info.st_size <= MAX_BYTES:
        raise BaseTransferError('Invalid base package')
    if destination.exists() or not destination.parent.is_dir():
        raise BaseTransferError('Base destination must be new')
    # Git init without templates prevents system/user hooks entering the store.
    destination.mkdir()
    _git(destination, 'init', '--bare', '--template=', '--quiet')
    _git(destination, 'bundle', 'verify', str(bundle))
    advertised = _git(destination, 'bundle', 'list-heads', str(bundle))
    if advertised != expected_sha + ' refs/heads/main':
        raise BaseTransferError('Base package does not match pinned main')
    _git(destination, 'fetch', '--no-tags', '--no-write-fetch-head', str(bundle),
         'refs/heads/main:refs/heads/main')
    if _git(destination, 'rev-parse', 'refs/heads/main') != expected_sha:
        raise BaseTransferError('Restored base commit mismatch')
    return expected_sha


def main(argv=None):
    parser = argparse.ArgumentParser()
    parser.add_argument('operation', choices=('pack', 'restore'))
    parser.add_argument('--source', required=True)
    parser.add_argument('--destination', required=True)
    parser.add_argument('--sha', required=True)
    args = parser.parse_args(argv)
    try:
        operation = pack if args.operation == 'pack' else restore
        print(operation(args.source, args.destination, args.sha))
        return 0
    except Exception:
        print('Git base transfer blocked: missing, mismatched or oversized base')
        return 1


if __name__ == '__main__':
    raise SystemExit(main())
