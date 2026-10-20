"""Real bundles across composed publication boundaries; no real credentials."""
import copy
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

from cloud.pipeline import publish_stage, read_object, preview_stage
from cloud.publish_flow import PublicationPending, DatabaseDenied
from cloud.publish_validate import PublicationRejected
from cloud import test_publish_flow as flows
from cloud import test_deployment_lookup as deployments
from cloud.test_deployment_lookup import TASK, WORKER, PREVIEW, COMMIT, URL


class PipelineTests(unittest.TestCase):
    def setUp(self):
        self.flow = flows.FlowTests()
        self.flow.setUp()
        self.addCleanup(self.flow.doCleanups)
        self.flow.prepare()
        self.original = copy.deepcopy(self.flow.trusted)
        f = self.flow
        self.artifact = f.root / 'artifact'
        self.results = f.root / 'results'
        self.artifact.mkdir()
        self.results.mkdir()
        shutil.copyfile(f.b, self.artifact / 'bygge.bundle')
        self.write(self.artifact / 'bygge.json', f.m)
        self.write(self.results / 'test-resultat.json', f.result)
        self.quality = {'commit': f.trusted['commit_sha'], 'checks': {
            'mutation': {'antal': 0, 'korda': 0, 'dodade': 0, 'overlevande': [],
                         'ej_korda': 0, 'mutanter': [], 'ok': True},
            'visuell': {'ok': True, 'fel': [], 'varningar': [], 'vyer': ['desktop', 'mobil'],
                        'sidor': 1, 'tillstand': {}, 'skarmbilder': []}}}
        self.write_quality()
        self.snapshots = []
        self.remotes = []

    @staticmethod
    def write(path, data):
        path.write_text(json.dumps(data), encoding='utf-8')

    def write_quality(self):
        self.write(self.results / 'quality-envelope.json', self.quality)

    def snapshot(self, task, worker, run, attempt):
        self.snapshots.append((task, worker, run, attempt))
        return copy.deepcopy(self.flow.trusted)

    def remote(self, trusted):
        self.remotes.append(trusted)
        return self.flow

    def run_stage(self, **kwargs):
        return publish_stage(repo=self.flow.repo, artifact=self.artifact, results=self.results,
            worker_id=WORKER, run_id=123, run_attempt=1, rpc=self.flow.rpc,
            load_snapshot=kwargs.get('load_snapshot', self.snapshot), make_remote=self.remote)

    def test_real_bundle_reaches_final_gate_push_and_receipt_only(self):
        result = self.run_stage()
        self.assertEqual(result['stage'], 'published')
        self.assertFalse(result['preview_verifierad'])
        self.assertEqual(self.snapshots, [(TASK, WORKER, 123, 1)])
        self.assertEqual(len(self.flow.pushes), 1)
        self.assertNotIn('completed', str(result))

    def test_artifact_run_cannot_choose_another_workflow(self):
        for change in ({'run_id': 999}, {'run_attempt': True}, {'task_id': '../x'}):
            self.write(self.artifact / 'bygge.json', {**self.flow.m, **change})
            with self.assertRaises(PublicationRejected):
                self.run_stage()
        self.assertFalse(self.snapshots)
        self.assertFalse(self.remotes)

    def test_authoritative_snapshot_mismatch_prevents_remote_creation(self):
        for key, value in [('commit_sha', 'f'*40), ('projekt_slug', 'other'), ('run_attempt', 2)]:
            self.flow.trusted[key] = value
            with self.assertRaises(PublicationRejected):
                self.run_stage()
            self.flow.trusted = copy.deepcopy(self.original)
        self.assertFalse(self.remotes)

    def test_red_or_missing_quality_never_opens_git_transport(self):
        for checks in [{}, {'mutation': {'ok': True}}, {'unexpected': True}]:
            self.quality['checks'] = checks
            self.write_quality()
            with self.assertRaises(PublicationRejected):
                self.run_stage()
        self.assertFalse(self.remotes)

    def test_quality_for_other_commit_never_opens_git_transport(self):
        self.quality['commit'] = 'b'*40
        self.write_quality()
        with self.assertRaises(PublicationRejected):
            self.run_stage()
        self.assertFalse(self.remotes)

    def test_red_visual_or_incomplete_viewports_never_publishes(self):
        visual = self.quality['checks']['visuell']
        visual['vyer'] = ['desktop']
        self.write_quality()
        with self.assertRaises(PublicationRejected):
            self.run_stage()
        self.assertFalse(self.remotes)

    def test_port_error_is_sanitized_and_not_blindly_retried(self):
        calls = []
        def fail(*args):
            calls.append(args)
            raise TimeoutError('synthetic-private-value')
        with self.assertRaises(PublicationPending) as caught:
            self.run_stage(load_snapshot=fail)
        self.assertNotIn('synthetic-private-value', str(caught.exception))
        self.assertEqual(len(calls), 1)
        self.assertFalse(self.remotes)

    def test_database_denial_is_final(self):
        def fail(*args):
            raise DatabaseDenied('synthetic-private-value')
        with self.assertRaises(PublicationRejected) as caught:
            self.run_stage(load_snapshot=fail)
        self.assertNotIn('synthetic-private-value', str(caught.exception))

    def test_port_domain_errors_cannot_echo_private_values(self):
        for error_type in (PublicationRejected, PublicationPending):
            def fail(*args):
                raise error_type('synthetic-private-value')
            with self.assertRaises(error_type) as caught:
                self.run_stage(load_snapshot=fail)
            self.assertNotIn('synthetic-private-value', str(caught.exception))

    def test_symlink_or_oversized_json_never_reads_outside_artifact(self):
        path = self.artifact / 'bygge.json'
        path.unlink()
        path.symlink_to(self.results / 'test-resultat.json')
        with self.assertRaises(PublicationRejected):
            self.run_stage()
        path.unlink()
        path.write_text('x'*4097)
        with self.assertRaises(PublicationRejected):
            self.run_stage()
        self.assertFalse(self.snapshots)

    def test_duplicate_keys_are_rejected(self):
        path = self.artifact / 'bygge.json'
        path.write_text('{"task_id":"x","task_id":"y"}')
        with self.assertRaises(PublicationRejected):
            read_object(path, 4096)


class PreviewPipelineTests(unittest.TestCase):
    def test_mismatched_137_wrapper_never_observes_or_submits_evidence(self):
        row = {'preview_id': PREVIEW, 'task_id': TASK, 'commit_sha': COMMIT,
               'forsok': 1, 'url': URL}
        pin = {'task_id': TASK, 'commit': COMMIT, 'ref': 'zeus/p-demo-123',
               'team_id': 'team_demo', 'project_id': 'prj_demo', 'deployment_id': 'dpl_demo',
               'url': URL, 'allowed_hosts': [URL[8:]]}
        for field, value in [('preview_id', TASK), ('task_id', PREVIEW),
                             ('commit_sha', 'f'*40), ('url', 'https://other.vercel.app'),
                             ('forsok', 2), ('forsok', True), ('pin', {})]:
            calls = []
            def rpc(name, args):
                calls.append(name)
                return [row]
            def get(*args):
                self.fail('Invalid binding must never reach the network')
            def binding(*args):
                return {**row, 'pin': pin, field: value}
            with self.subTest(field=field, value=value), self.assertRaises(PublicationPending):
                preview_stage(worker_id=WORKER, run_id=901, rpc=rpc,
                    load_binding=binding, vercel_token='synthetic-only', get=get)
            self.assertEqual(calls, ['zeus_moln_preview_forsok'])

    def test_pin_from_lease_checked_port_drives_independent_observation(self):
        net = deployments.DeploymentTests()
        net.setUp()
        pin = {'task_id': TASK, 'commit': COMMIT, 'ref': 'zeus/p-demo-123',
               'team_id': 'team_demo', 'project_id': 'prj_demo', 'deployment_id': 'dpl_demo',
               'url': URL, 'allowed_hosts': [URL[8:]]}
        calls = []
        def binding(preview, task, worker, run):
            self.assertEqual((preview, task, worker, run), (PREVIEW, TASK, WORKER, 901))
            return {'preview_id': PREVIEW, 'task_id': TASK, 'commit_sha': COMMIT,
                    'url': URL, 'forsok': 1, 'pin': pin}
        def rpc(name, args):
            calls.append((name, args))
            if name.endswith('_forsok'):
                return [{'preview_id': PREVIEW, 'task_id': TASK, 'commit_sha': COMMIT,
                         'forsok': 1, 'url': URL}]
            self.assertTrue(args['p_ok'])
            return {'status': 'verifierad', 'ny': True}
        def get(host, path, headers, maximum):
            if host == 'api.vercel.com':
                # The observer has a smaller metadata bound than lookup.
                return 200, json.dumps(net.metadata).encode()
            self.assertEqual(host, URL[8:])
            self.assertNotIn('Authorization', headers)
            return 200, b'<html>OK</html>'
        result = preview_stage(worker_id=WORKER, run_id=901, rpc=rpc,
            load_binding=binding, vercel_token='synthetic-test-only', get=get)
        self.assertEqual(result, [{'preview_id': PREVIEW, 'status': 'verifierad'}])
        self.assertEqual(len(calls), 2)


class SyntheticJobProofTests(unittest.TestCase):
    def test_pack_and_publisher_replay_use_same_real_bundle_identity(self):
        from cloud.pipeline_proof import pack_fixture, publish_fixture
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            artifact, results, out = root/'package', root/'results', root/'proof'
            pack_fixture(artifact, 123, 1)
            manifest = read_object(artifact/'bygge.json', 4096)
            trusted = read_object(artifact/'synthetic-database.json', 4096)
            self.assertEqual({k: manifest[k] for k in trusted}, trusted)
            results.mkdir()
            PipelineTests.write(results/'test-resultat.json', {'schema': 1, 'ok': True,
                'commit': trusted['commit_sha'], 'kommando': 'python -m unittest discover -v -s zeus_tests/demo', 'katalog': 'zeus_tests/demo',
                'antal': 1, 'misslyckade': 0})
            PipelineTests.write(results/'quality-envelope.json', {'commit': trusted['commit_sha'],
                'checks': {'mutation': {'antal': 0, 'korda': 0, 'dodade': 0,
                            'overlevande': [], 'ej_korda': 0, 'mutanter': [], 'ok': True},
                'visuell': {'ok': True, 'fel': [], 'varningar': [], 'vyer': ['desktop', 'mobil'],
                            'sidor': 1, 'tillstand': {}, 'skarmbilder': []}}})
            publish_fixture(artifact, results, out, 123, 1)
            report = read_object(out/'proof.json', 16000)
            self.assertFalse(report['live_delivery'])
            self.assertEqual(report['commit'], trusted['commit_sha'])
            self.assertEqual(report['publication']['stage'], 'published')
            self.assertTrue(report['lost_ack_replayed'])
            self.assertEqual(report['pushes'], 1)

    def test_fixture_starts_without_tests_and_variants_differ_only_as_intended(self):
        from cloud.pipeline_proof import pack_fixture
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            artifact, repo = root/'package', root/'repo'
            pack_fixture(artifact, 123, 1)
            subprocess.run(['git', 'init', '-q', '--bare', str(repo)], check=True)
            # Like publish_validate._git: no automatic gc/maintenance. Git >= 2.47 detaches
            # it after fetch, and it can still write objects/ while the temp dir is removed.
            def git(*args):
                return subprocess.run(['git', '-c', 'gc.auto=0', '-c', 'maintenance.auto=false',
                                       '-C', str(repo), *args], check=True,
                                      capture_output=True, text=True).stdout
            git('fetch', '-q', str(artifact/'base.bundle'), 'main:base')
            filer = {}
            for namn, paket in [('gron', artifact), ('rod', artifact/'varianter/rod'),
                                ('utan_tester', artifact/'varianter/utan_tester')]:
                git('fetch', '-q', str(paket/'bygge.bundle'), f'HEAD:{namn}')
                filer[namn] = set(git('ls-tree', '-r', '--name-only', namn).split())
            self.assertEqual(set(git('ls-tree', '-r', '--name-only', 'base').split()),
                             {'README.md', 'demo/index.html'})
            self.assertIn('zeus_tests/demo/test_sida.py', filer['gron'])
            self.assertEqual(filer['rod'], filer['gron'])
            self.assertEqual(git('diff', '--name-only', 'gron', 'rod').split(), ['demo/index.html'])
            self.assertFalse(any(f.startswith('zeus_tests/') for f in filer['utan_tester']))


if __name__ == '__main__':
    unittest.main()
