"""Offline contract reproduction. No Docker, network, keys or provider writes.

Only the literal, trusted unittest fixture below runs on the host. -S emulates
the stdlib-only Python sandbox; it is NOT a Docker execution receipt.
"""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

from cloud import sandlada
from cloud.publish_validate import PublicationRejected, _git, validate_publication

TASK = '11111111-1111-4111-8111-111111111111'
TEST = ('import unittest\nfrom pathlib import Path\n'
        'class Page(unittest.TestCase):\n'
        ' def test_page(self):\n'
        '  self.assertIn("Fixture", Path("demo/index.html").read_text())\n')


def fixture(placement):
    with tempfile.TemporaryDirectory(prefix='zeus-product-contract-') as tmp:
        root = Path(tmp)
        repo = root / 'repo'
        repo.mkdir()
        _git(repo, 'init', '-q', '-b', 'main')
        _git(repo, 'config', 'user.name', 'Zeus contract reproduction')
        _git(repo, 'config', 'user.email', 'test@example.invalid')
        (repo / 'README.md').write_text('Synthetic product monorepo\n')
        (repo / 'demo').mkdir()
        (repo / 'demo/ZEUS-PROJECT.json').write_text('{}\n')
        if placement == 'preseeded_root':
            (repo / 'tests').mkdir()
            (repo / 'tests/test_page.py').write_text(TEST)
        _git(repo, 'add', '.')
        _git(repo, 'commit', '-qm', 'fixture base')
        base = _git(repo, 'rev-parse', 'HEAD').decode().strip()
        (repo / 'demo/index.html').write_text('<!doctype html><title>Fixture</title><h1>Fixture</h1>')
        if placement in ('product', 'root'):
            tests = repo / ('demo/tests' if placement == 'product' else 'tests')
            tests.mkdir()
            (tests / 'test_page.py').write_text(TEST)
        _git(repo, 'add', '.')
        _git(repo, 'commit', '-qm', 'fixture build')
        commit = _git(repo, 'rev-parse', 'HEAD').decode().strip()
        bundle = root / 'build.bundle'
        _git(repo, 'bundle', 'create', str(bundle), base + '..HEAD')
        trusted = dict(task_id=TASK, run_id=123, run_attempt=1, bas_sha=base,
            commit_sha=commit, paket_sha256=hashlib.sha256(bundle.read_bytes()).hexdigest(),
            typ='projekt', projekt_slug='demo')
        # A hypothetical green receipt isolates the publication path policy.
        green = dict(schema=1, ok=True, commit=commit, kommando=' '.join(sandlada.TEST_COMMAND),
                     antal=1, misslyckade=0)
        try:
            validate_publication(repo, bundle, dict(schema=1, **trusted), green, trusted)
            publication = 'accepted'
        except PublicationRejected as exc:
            publication = str(exc)
        # No model output is executed: TEST is a fixed trusted fixture above.
        check = subprocess.run([sys.executable, '-S', *sandlada.TEST_COMMAND[1:]],
            cwd=repo, capture_output=True, timeout=10,
            env={'PATH': os.environ.get('PATH', ''), 'PYTHONDONTWRITEBYTECODE': '1'})
        def stream(*args, **kwargs):
            return check.returncode, check.stdout + check.stderr, None
        result = sandlada.run_tests(repo, commit, stream=stream, remove=lambda _: None)
        return dict(placement=placement, tests=result['antal'], test_ok=result['ok'],
                    publication=publication, subprocess_rc=check.returncode)


def main():
    rows = [fixture(p) for p in ('none', 'product', 'root', 'preseeded_root')]
    assert rows[0]['tests'] == 0 and rows[0]['test_ok'] is False
    assert rows[0]['publication'] == 'accepted'
    assert rows[1]['test_ok'] is False and rows[1]['publication'] != 'accepted'
    assert rows[2]['tests'] == 1 and rows[2]['test_ok'] is True
    assert rows[2]['publication'] == 'Change outside allowed product files'
    assert rows[3]['tests'] == 1 and rows[3]['test_ok'] is True
    assert rows[3]['publication'] == 'accepted'
    print(json.dumps({'gap_reproduced': True, 'docker_executed': False,
                      'live_delivery': False, 'cases': rows}, ensure_ascii=False, indent=2))


if __name__ == '__main__':
    main()
