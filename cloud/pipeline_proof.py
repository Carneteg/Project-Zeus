"""Three-job synthetic proof, NOT a live agent, database or deployment.

The package and Git history are real. Generated tests run only in the existing
Docker sandbox. Publication, database state and Vercel are simulated explicitly.
"""
import argparse
import hashlib
import json
from pathlib import Path
import tempfile

from cloud.pipeline import publish_stage, preview_stage, read_object
from cloud.pipeline_test import main as test_main
from cloud.publish_flow import PublicationPending
from cloud.publish_validate import _git, MAX_BUNDLE

TASK = '11111111-1111-4111-8111-111111111111'
WORKER = '22222222-2222-4222-8222-222222222222'
PREVIEW = '33333333-3333-4333-8333-333333333333'
URL = 'https://synthetic-demo.vercel.app'


def write(path, data):
    Path(path).write_text(json.dumps(data), encoding='utf-8')


def pack_fixture(out, run_id, attempt):
    """Agent stand-in: known fixture, no model call and no product code run."""
    out = Path(out).resolve()
    out.mkdir(parents=True)
    with tempfile.TemporaryDirectory(prefix='zeus-proof-agent-') as tmp:
        repo = Path(tmp)
        _git(repo, 'init', '-q', '-b', 'main')
        _git(repo, 'config', 'user.name', 'Synthetic Zeus proof')
        _git(repo, 'config', 'user.email', 'proof@example.invalid')
        (repo / 'tests').mkdir()
        (repo / 'tests/test_page.py').write_text('import unittest\nfrom pathlib import Path\n'
            'class Page(unittest.TestCase):\n'
            ' def test_heading(self):\n'
            '  self.assertIn("Cloud proof", Path("demo/index.html").read_text())\n')
        (repo / 'demo').mkdir()
        (repo / 'demo/index.html').write_text('Initial page')
        _git(repo, 'add', '.')
        _git(repo, 'commit', '-qm', 'synthetic base')
        base = _git(repo, 'rev-parse', 'HEAD').decode().strip()
        _git(repo, 'bundle', 'create', str(out / 'base.bundle'), 'main')
        (repo / 'demo/index.html').write_text('<!doctype html><html lang="en"><head>'
            '<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">'
            '<title>Cloud proof</title></head><body><main><h1>Cloud proof</h1>'
            '<p>Synthetic fixture, no live product.</p></main></body></html>')
        _git(repo, 'add', '.')
        _git(repo, 'commit', '-qm', 'synthetic build')
        commit = _git(repo, 'rev-parse', 'HEAD').decode().strip()
        _git(repo, 'bundle', 'create', str(out / 'bygge.bundle'), base + '..HEAD')
        trusted = {'task_id': TASK, 'run_id': run_id, 'run_attempt': attempt,
            'bas_sha': base, 'commit_sha': commit,
            'paket_sha256': hashlib.sha256((out / 'bygge.bundle').read_bytes()).hexdigest(),
            'typ': 'projekt', 'projekt_slug': 'demo'}
        write(out / 'bygge.json', {'schema': 1, **trusted})
        # This file is only the proof's synthetic DB, never live authority.
        write(out / 'synthetic-database.json', trusted)
    print(json.dumps({'proof': 'synthetic', 'stage': 'packed', 'commit': commit}))


def import_base(artifact, repo):
    bundle = Path(artifact).resolve() / 'base.bundle'
    if bundle.is_symlink() or not bundle.is_file() or bundle.stat().st_size > MAX_BUNDLE:
        raise ValueError('Synthetic base unavailable')
    Path(repo).mkdir()
    _git(repo, 'init', '--bare', '-q')
    _git(repo, 'fetch', '--no-tags', str(bundle), 'refs/heads/main:refs/heads/main')


def test_fixture(artifact, out):
    with tempfile.TemporaryDirectory(prefix='zeus-proof-test-') as tmp:
        repo = Path(tmp) / 'base'
        import_base(artifact, repo)
        return test_main(['--repo', str(repo), '--artifact', artifact, '--out', out])


def publish_fixture(artifact, results, out, run_id, attempt):
    """Fresh trusted process, lost receipt ACK and replay, no external effects."""
    trusted = read_object(Path(artifact) / 'synthetic-database.json', 4096)
    state = {'ref': None, 'published': False, 'pushes': 0, 'lost_ack': True}
    events = []
    ref = 'zeus/p-demo-' + str(run_id)

    def snapshot(task, worker, original_run, original_attempt):
        if (task, worker, original_run, original_attempt) != (TASK, WORKER, run_id, attempt):
            raise ValueError('Synthetic identity mismatch')
        return trusted

    def rpc(name, args):
        events.append(name)
        if name.endswith('_hamta'):
            return {'ok': True, 'steg': 'publicerad' if state['published'] else 'publicerar',
                    **{key: trusted[key] for key in ('commit_sha', 'bas_sha', 'paket_sha256')}}
        if name.endswith('_kontrollera'):
            return {'ok': True, 'steg': 'pushar', 'ny': True,
                    'commit_sha': trusted['commit_sha'], 'mal_ref': ref}
        if name.endswith('_avsluta'):
            if args['p_utfall'] != 'publicerad':
                raise AssertionError('Fixture must publish successfully')
            state['published'] = True
            if state['lost_ack']:
                state['lost_ack'] = False
                raise TimeoutError('synthetic lost ACK')
            return {'steg': 'publicerad', 'ny': False}
        raise AssertionError('Unexpected synthetic RPC')

    class SyntheticRemote:
        def head(self, typ, target):
            assert (typ, target) == ('projekt', ref)
            return state['ref']
        def push(self, typ, bundle, commit, target):
            assert (typ, target, commit) == ('projekt', ref, trusted['commit_sha'])
            assert hashlib.sha256(Path(bundle).read_bytes()).hexdigest() == trusted['paket_sha256']
            state['pushes'] += 1
            state['ref'] = commit
            return 'pushed'

    with tempfile.TemporaryDirectory(prefix='zeus-proof-publish-') as tmp:
        repo = Path(tmp) / 'base'
        import_base(artifact, repo)
        args = dict(repo=repo, artifact=artifact, results=results, run_id=run_id,
                    run_attempt=attempt, worker_id=WORKER, load_snapshot=snapshot,
                    rpc=rpc, make_remote=lambda _: SyntheticRemote())
        try:
            publish_stage(**args)
        except PublicationPending:
            pass
        else:
            raise AssertionError('Lost receipt ACK was not pending')
        # Replay uses a new composition call, the synthetic DB retains its state.
        receipt = publish_stage(**args)
        assert state['pushes'] == 1 and state['published']

    pin = {'task_id': TASK, 'commit': trusted['commit_sha'], 'ref': ref,
           'team_id': 'team_synthetic', 'project_id': 'prj_synthetic',
           'deployment_id': 'dpl_synthetic', 'url': URL, 'allowed_hosts': [URL[8:]]}
    def preview_rpc(name, args):
        events.append(name)
        if name.endswith('_forsok'):
            return [{'preview_id': PREVIEW, 'task_id': TASK, 'commit_sha': trusted['commit_sha'],
                     'forsok': 1, 'url': URL}]
        assert name.endswith('_resultat') and args['p_ok'] is True
        return {'status': 'verifierad', 'ny': True}
    def get(host, path, headers, maximum):
        if host == 'api.vercel.com':
            assert headers['Authorization'] == 'Bearer synthetic-not-a-key'
            return 200, json.dumps({'id': pin['deployment_id'], 'projectId': pin['project_id'],
                'url': URL[8:], 'readyState': 'READY',
                'gitSource': {'sha': trusted['commit_sha']}}).encode()
        assert host == URL[8:] and 'Authorization' not in headers
        return 200, b'<html>Synthetic preview</html>'
    preview = preview_stage(worker_id=WORKER, run_id=run_id, rpc=preview_rpc,
        load_binding=lambda *_: {'preview_id': PREVIEW, 'task_id': TASK,
            'commit_sha': trusted['commit_sha'], 'url': URL, 'forsok': 1, 'pin': pin},
        vercel_token='synthetic-not-a-key', get=get)
    assert preview[0]['status'] == 'verifierad'
    report = {'proof': 'synthetic', 'live_delivery': False, 'commit': trusted['commit_sha'],
              'publication': receipt, 'preview': preview, 'pushes': state['pushes'],
              'lost_ack_replayed': True, 'events': events}
    Path(out).mkdir(parents=True, exist_ok=True)
    write(Path(out) / 'proof.json', report)
    print(json.dumps(report))


def main(argv=None):
    parser = argparse.ArgumentParser()
    parser.add_argument('stage', choices=('agent', 'test', 'publish'))
    parser.add_argument('--artifact', required=True)
    parser.add_argument('--results')
    parser.add_argument('--out')
    parser.add_argument('--run', type=int, required=True)
    parser.add_argument('--attempt', type=int, required=True)
    args = parser.parse_args(argv)
    if args.stage == 'agent':
        pack_fixture(args.artifact, args.run, args.attempt)
    elif args.stage == 'test':
        test_fixture(args.artifact, args.out)
    else:
        publish_fixture(args.artifact, args.results, args.out, args.run, args.attempt)


if __name__ == '__main__':
    main()
