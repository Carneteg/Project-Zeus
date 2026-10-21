"""Real interpreter loss/restart; JSON RPC and HTTP fixtures are NOT live DB proof."""
import copy
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from cloud.recover_preview import recover_one
from cloud.publish_flow import PublicationPending
from cloud import test_deployment_checkpoint as checkpoints
from cloud import test_deployment_lookup as deployments

PIN_EXIT = 73
REGISTER_EXIT = 74
CHILD_ENV = {'PATH': os.defpath, 'LC_ALL': 'C.UTF-8'}
PHASES = {'crash_after_pin', 'crash_after_registration', 'resume'}


def _write_state(path, state):
    # A completed, flushed and CLOSED file precedes every abrupt process exit.
    with path.open('w', encoding='utf-8') as stream:
        json.dump(state, stream, sort_keys=True)
        stream.flush()
        os.fsync(stream.fileno())


def _child(path, phase):
    if phase not in PHASES or dict(os.environ) != CHILD_ENV:
        raise AssertionError('Unexpected child phase or inherited environment')
    if (Path.cwd() / '.env').exists():
        raise AssertionError('Child working directory must not contain .env')
    state = json.loads(path.read_text(encoding='utf-8'))
    case = unittest.TestCase()
    fixture = checkpoints.CheckpointTests()
    fixture.setUp()
    network = deployments.DeploymentTests()
    network.setUp()
    pid = os.getpid()
    state['processes'].append({'pid': pid, 'phase': phase,
                               'environment_keys': sorted(os.environ)})
    _write_state(path, state)

    def rpc(name, args):
        state['events'].append({'pid': pid, 'rpc': name})
        if name == 'zeus_moln_deployment_aterhamta':
            case.assertEqual(args, {'p_worker': deployments.WORKER, 'p_antal': 1})
            return [copy.deepcopy(fixture.identity)]
        expected = {'p_bygge': fixture.identity['build_id'],
                    'p_task': deployments.TASK, 'p_worker': deployments.WORKER,
                    'p_run_id': 123, 'p_run_attempt': 1,
                    'p_owner_run_id': 901, 'p_owner_attempt': 2}
        if name in ('zeus_moln_deployment_hamta', 'zeus_moln_deployment_spara'):
            case.assertEqual({k: args[k] for k in expected}, expected)
            if name.endswith('_hamta'):
                case.assertEqual(set(args), set(expected))
                return copy.deepcopy(state['record'])
            case.assertEqual(set(args), set(expected) | {'p_fence', 'p_pin'})
            case.assertEqual(args['p_fence'], 7)
            case.assertIsNone(state['record']['pin'])
            state['record']['pin'] = copy.deepcopy(args['p_pin'])
            state['pin_saves'] += 1
            _write_state(path, state)
            if phase == 'crash_after_pin':
                os._exit(PIN_EXIT)  # No save ACK, reread or registration.
            return copy.deepcopy(state['record']['pin'])
        case.assertEqual(name, 'zeus_moln_preview_registrera')
        case.assertEqual(args, {'p_task': deployments.TASK,
            'p_worker': deployments.WORKER, 'p_run_id': 123,
            'p_run_attempt': 1, 'p_url': deployments.URL})
        state['registrations'] += 1
        new = not state['registered']
        state['registered'] = True
        state['registration_effects'] += int(new)
        _write_state(path, state)
        if phase == 'crash_after_registration':
            os._exit(REGISTER_EXIT)  # Durable fake registration, lost ACK.
        return {'id': deployments.PREVIEW, 'status': 'vantar', 'ny': new}

    def get(host, request_path, headers, maximum):
        state['events'].append({'pid': pid, 'host': host, 'path': request_path,
                                'authenticated': 'Authorization' in headers})
        if host == 'api.vercel.com':
            return network.get(host, request_path, headers, maximum)
        case.assertEqual(host, deployments.URL[8:])
        case.assertNotIn('Authorization', headers)
        return 200, b'<html>synthetic preview</html>'

    try:
        result = recover_one(worker_id=deployments.WORKER, owner_run_id=901,
            owner_attempt=2, rpc=rpc, vercel_token='synthetic-test-only', get=get)
    except PublicationPending as error:
        result = {'pending': str(error)}
    state['results'].append({'pid': pid, 'result': result})
    _write_state(path, state)
    print(json.dumps({'pid': pid, 'result': result}))


class RecoveryProcessRestartTests(unittest.TestCase):
    def _initial(self, path):
        fixture = checkpoints.CheckpointTests()
        fixture.setUp()
        state = {'record': fixture.record, 'pin_saves': 0, 'registrations': 0,
                 'registration_effects': 0, 'registered': False,
                 'processes': [], 'events': [], 'results': []}
        _write_state(path, state)
        return fixture

    def _run(self, path, phase, expected_exit):
        with patch.dict(os.environ, {'ZEUS_PARENT_ONLY_CANARY': 'must-not-escape'}):
            process = subprocess.run([sys.executable, '-I', '-B', str(Path(__file__).resolve()),
                '--recovery-child', str(path), phase], cwd=path.parent,
                env=CHILD_ENV.copy(), capture_output=True, text=True, timeout=20)
        self.assertEqual(process.returncode, expected_exit, process.stderr)
        self.assertEqual(process.stderr, '')
        if expected_exit:
            self.assertEqual(process.stdout, '')
        state = json.loads(path.read_text(encoding='utf-8'))
        child = state['processes'][-1]
        self.assertEqual(child['phase'], phase)
        self.assertEqual(child['environment_keys'], sorted(CHILD_ENV))
        self.assertNotIn('ZEUS_PARENT_ONLY_CANARY', child['environment_keys'])
        self.assertNotEqual(child['pid'], os.getpid())
        if not expected_exit:
            self.assertEqual(json.loads(process.stdout), state['results'][-1])
        return state

    def _assert_restart(self, before, after):
        self.assertNotEqual(before['processes'][-1]['pid'], after['processes'][-1]['pid'])
        self.assertEqual(after['record'], before['record'])
        self.assertEqual(after['pin_saves'], 1)
        self.assertEqual(sum('/v7/' in row.get('path', '') for row in after['events']), 1)
        later = after['events'][len(before['events']):]
        self.assertNotIn('zeus_moln_deployment_spara', [row.get('rpc') for row in later])
        self.assertEqual(sum('/v13/' in row.get('path', '') for row in later), 2)
        self.assertEqual([row['authenticated'] for row in later if 'host' in row],
                         [True, True, False])
        self.assertTrue(all(not row.get('rpc', '').endswith('_resultat')
                            for row in after['events']))
        self.assertNotIn('synthetic-test-only', json.dumps(after))
        self.assertNotIn('must-not-escape', json.dumps(after))

    def test_abrupt_pin_save_loss_resumes_in_new_interpreter_without_rediscovery(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / 'state.json'
            fixture = self._initial(path)
            crashed = self._run(path, 'crash_after_pin', PIN_EXIT)
            self.assertEqual(crashed['record']['pin'], fixture.pin)
            self.assertEqual(crashed['pin_saves'], 1)
            self.assertEqual(crashed['registrations'], 0)
            self.assertEqual(crashed['results'], [])
            self.assertEqual([row['rpc'] for row in crashed['events'] if 'rpc' in row],
                ['zeus_moln_deployment_aterhamta', 'zeus_moln_deployment_hamta',
                 'zeus_moln_deployment_spara'])
            self.assertEqual([row['path'].split('?')[0] for row in crashed['events'] if 'host' in row],
                ['/v7/deployments', '/v13/deployments/dpl_demo'])
            self.assertTrue(all(row['host'] == 'api.vercel.com'
                                for row in crashed['events'] if 'host' in row))
            self.assertEqual(crashed['events'][-1]['rpc'], 'zeus_moln_deployment_spara')
            resumed = self._run(path, 'resume', 0)
            self._assert_restart(crashed, resumed)
            self.assertEqual(resumed['registrations'], 1)
            self.assertEqual(resumed['registration_effects'], 1)
            self.assertEqual(resumed['results'][-1]['result'], {'stage': 'registered',
                'status': 'vantar', 'preview_id': deployments.PREVIEW, 'ny': True})

    def test_abrupt_registration_ack_loss_replays_same_pin_without_duplicate_effect(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / 'state.json'
            fixture = self._initial(path)
            crashed = self._run(path, 'crash_after_registration', REGISTER_EXIT)
            self.assertEqual(crashed['record']['pin'], fixture.pin)
            self.assertEqual(crashed['results'], [])
            self.assertEqual(crashed['registrations'], 1)
            self.assertEqual(crashed['registration_effects'], 1)
            self.assertEqual(crashed['events'][-1]['rpc'], 'zeus_moln_preview_registrera')
            resumed = self._run(path, 'resume', 0)
            self._assert_restart(crashed, resumed)
            self.assertEqual(resumed['registrations'], 2)
            self.assertEqual(resumed['registration_effects'], 1)
            self.assertEqual(resumed['results'][-1]['result'], {'stage': 'registered',
                'status': 'vantar', 'preview_id': deployments.PREVIEW, 'ny': False})

    def test_corrupt_saved_pin_or_original_identity_stops_before_provider_or_registration(self):
        for field in ('pin', 'identity'):
            with self.subTest(field=field), tempfile.TemporaryDirectory() as tmp:
                path = Path(tmp) / 'state.json'
                self._initial(path)
                crashed = self._run(path, 'crash_after_pin', PIN_EXIT)
                if field == 'pin':
                    crashed['record']['pin']['commit'] = 'b' * 40
                    message = 'Deployment checkpoint pin invalid'
                else:
                    crashed['record']['identity']['run_attempt'] = 2
                    message = 'Trusted deployment checkpoint record invalid'
                _write_state(path, crashed)
                stopped = self._run(path, 'resume', 0)
                self.assertNotEqual(crashed['processes'][-1]['pid'], stopped['processes'][-1]['pid'])
                self.assertEqual(stopped['record'], crashed['record'])
                self.assertEqual(stopped['pin_saves'], 1)
                self.assertEqual(stopped['registrations'], 0)
                self.assertEqual(stopped['registration_effects'], 0)
                self.assertEqual(stopped['results'][-1]['result'], {'pending': message})
                later = stopped['events'][len(crashed['events']):]
                self.assertTrue(all('rpc' in row for row in later))
                self.assertEqual([row['rpc'] for row in later],
                    ['zeus_moln_deployment_aterhamta', 'zeus_moln_deployment_hamta'])


if __name__ == '__main__':
    if len(sys.argv) == 4 and sys.argv[1] == '--recovery-child':
        _child(Path(sys.argv[2]), sys.argv[3])
    else:
        unittest.main()
