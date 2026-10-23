import contextlib
from datetime import datetime, timezone
import io
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from cloud import wake_admission as wake


class WakeAdmissionTests(unittest.TestCase):
    def setUp(self):
        self.now = datetime(2026, 10, 23, 10, 0, tzinfo=timezone.utc)
        self.env = {
            'GITHUB_SERVER_URL': 'https://github.com',
            'GITHUB_REPOSITORY': wake.REPOSITORY,
            'GITHUB_REF': wake.MAIN_REF,
            'GITHUB_WORKFLOW_REF': wake.WORKFLOW_REF,
            'GITHUB_EVENT_NAME': 'repository_dispatch',
            'GITHUB_RUN_ID': '123',
            'GITHUB_RUN_ATTEMPT': '1',
            'GITHUB_SHA': 'a' * 40,
            'GITHUB_ACTOR': 'Carneteg',
        }
        self.event = {
            'action': wake.EVENT_TYPE,
            'sender': {'login': 'Carneteg', 'type': 'User'},
            'repository': {'full_name': wake.REPOSITORY, 'private': True, 'default_branch': 'main'},
            'client_payload': {
                'schema': 1,
                'wake_id': '12345678-1234-4234-9234-123456789abc',
                'queue': wake.QUEUE,
                'not_before': '2026-10-23T09:59:30Z',
                'expires_at': '2026-10-23T10:05:00Z',
            },
        }

    def test_valid_dispatch_is_only_a_wake_hint(self):
        result = wake.admit(self.env, self.event, self.now)
        self.assertEqual(result, {'run': True, 'source': 'repository_dispatch',
                                  'wake_id': self.event['client_payload']['wake_id']})

    def test_manual_dispatch_remains_owner_only(self):
        env = {**self.env, 'GITHUB_EVENT_NAME': 'workflow_dispatch'}
        self.assertEqual(wake.admit(env, {}, self.now)['source'], 'manual')
        with self.assertRaisesRegex(wake.WakeRejected, 'sender'):
            wake.admit({**env, 'GITHUB_ACTOR': 'someone-else'}, {}, self.now)

    def test_identity_is_exact_and_closed(self):
        cases = {
            'GITHUB_SERVER_URL': 'https://example.invalid',
            'GITHUB_REPOSITORY': 'Carneteg/other',
            'GITHUB_REF': 'refs/heads/feature',
            'GITHUB_WORKFLOW_REF': wake.REPOSITORY + '/.github/workflows/other.yml@refs/heads/main',
            'GITHUB_EVENT_NAME': 'schedule',
            'GITHUB_RUN_ID': '0',
            'GITHUB_RUN_ATTEMPT': '101',
            'GITHUB_SHA': 'not-a-sha',
        }
        for key, value in cases.items():
            with self.subTest(key=key), self.assertRaises(wake.WakeRejected):
                wake.admit({**self.env, key: value}, self.event, self.now)

    def test_each_required_event_field_is_required_even_with_unrelated_key(self):
        for missing in ('action', 'client_payload', 'repository', 'sender'):
            event = {key: value for key, value in self.event.items() if key != missing}
            event['installation'] = {'id': 1}
            with self.subTest(missing=missing), self.assertRaisesRegex(wake.WakeRejected, 'event_shape'):
                wake.admit(self.env, event, self.now)

    def test_extra_provider_metadata_does_not_grant_authority(self):
        event = {**self.event, 'installation': {'id': 1}}
        result = wake.admit(self.env, event, self.now)
        self.assertEqual(result['wake_id'], self.event['client_payload']['wake_id'])

    def test_sender_action_and_repository_are_exact(self):
        mutations = [
            ('action', 'other'),
            ('sender', {'login': 'attacker', 'type': 'User'}),
            ('sender', {'login': 'Carneteg', 'type': 'Bot'}),
            ('repository', {'full_name': 'Carneteg/other', 'private': True, 'default_branch': 'main'}),
            ('repository', {'full_name': wake.REPOSITORY, 'private': False, 'default_branch': 'main'}),
        ]
        for key, value in mutations:
            with self.subTest(key=key), self.assertRaises(wake.WakeRejected):
                wake.admit(self.env, {**self.event, key: value}, self.now)
        with self.assertRaisesRegex(wake.WakeRejected, 'sender'):
            wake.admit({**self.env, 'GITHUB_ACTOR': 'attacker'}, self.event, self.now)

    def test_payload_has_no_extension_or_authority_fields(self):
        for change in (
            {'schema': 2}, {'queue': 'other'}, {'budget': 500},
            {'wake_id': 'not-a-uuid'}, {'wake_id': '12345678-1234-1234-9234-123456789abc'},
        ):
            payload = {**self.event['client_payload'], **change}
            with self.subTest(change=change), self.assertRaises(wake.WakeRejected):
                wake.admit(self.env, {**self.event, 'client_payload': payload}, self.now)

    def test_time_window_is_short_and_fresh(self):
        base = self.event['client_payload']
        cases = [
            {'expires_at': '2026-10-23T09:59:00Z'},
            {'not_before': '2026-10-23T10:02:00Z'},
            {'not_before': '2026-10-23T09:00:00Z', 'expires_at': '2026-10-23T10:05:00Z'},
            {'not_before': '2026-10-23 09:59:00+00:00'},
        ]
        for change in cases:
            with self.subTest(change=change), self.assertRaises(wake.WakeRejected):
                wake.admit(self.env, {**self.event, 'client_payload': {**base, **change}}, self.now)

    def test_event_file_is_bounded_regular_json(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            event = root / 'event.json'
            event.write_text(json.dumps(self.event))
            self.assertEqual(wake.read_event(event)['action'], wake.EVENT_TYPE)
            event.write_bytes(b'x' * (wake.MAX_EVENT_BYTES + 1))
            with self.assertRaisesRegex(wake.WakeRejected, 'event_file'):
                wake.read_event(event)
            target = root / 'target'; target.write_text('{}')
            event.unlink(); event.symlink_to(target)
            with self.assertRaisesRegex(wake.WakeRejected, 'event_file'):
                wake.read_event(event)

    def test_cli_output_is_sanitized_on_rejection(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp); event = root / 'event'; output = root / 'output'
            poisoned = {**self.event, 'sender': {'login': 'SECRET-VALUE', 'type': 'User'}}
            event.write_text(json.dumps(poisoned))
            with patch.dict(os.environ, self.env, clear=True), contextlib.redirect_stdout(io.StringIO()) as stdout:
                self.assertEqual(wake.main(['--event', str(event), '--output', str(output)]), 1)
            combined = stdout.getvalue() + output.read_text()
            self.assertNotIn('SECRET-VALUE', combined)
            self.assertIn('run=false', combined)


class WakeWorkflowTests(unittest.TestCase):
    def test_workflow_admits_before_environment_or_secret(self):
        text = (Path(__file__).resolve().parents[1] / '.github/workflows/zeus-cloud-run.yml').read_text()
        header, jobs = text.split('jobs:', 1)
        self.assertIn('repository_dispatch:', header)
        self.assertIn('types: [zeus-work-available]', header)
        self.assertNotIn('schedule:', header)
        admit = jobs.split('  run_once:', 1)[0]
        run_once = jobs.split('  run_once:', 1)[1]
        self.assertIn('python -m cloud.wake_admission', admit)
        self.assertNotIn('environment:', admit)
        self.assertNotIn('secrets.', admit)
        self.assertIn('needs: admit', run_once)
        self.assertIn("needs.admit.outputs.run == 'true'", run_once)
        self.assertIn('environment: zeus-cloud', run_once)
        self.assertIn('SUPABASE_SERVICE_ROLE_KEY', run_once)


if __name__ == '__main__':
    unittest.main()
