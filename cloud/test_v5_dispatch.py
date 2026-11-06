"""V5 CAS/nonce dispatch tests: no real database, token or network."""
import json
from pathlib import Path
import unittest
from unittest.mock import Mock

from cloud.publish_validate import PublicationRejected
from cloud.v5_dispatch import (DispatchRejected, DispatchUnknown, REF, REPOSITORY,
                               WORKFLOW, app_token_provider, bind_environment, main,
                               reserve_and_dispatch)
from cloud import github_app, v5_dispatch
from cloud.rpc_http import METHODS


TASK = '11111111-1111-4111-8111-111111111111'
NONCE = '22222222-2222-4222-8222-222222222222'
SHA = 'a' * 40
MARKER = 'ZEUS_CLOUD_AUTH_V5_20261026'


def receipt(new):
    return {'pilot_id': '33333333-3333-4333-8333-333333333333',
            'task_id': TASK, 'dispatch_nonce': NONCE,
            'github_repository': REPOSITORY, 'github_workflow': WORKFLOW,
            'github_ref': REF, 'github_sha': SHA, 'ny': new,
            'lage': 'dispatch_reserverad'}


class DispatchTests(unittest.TestCase):
    def values(self):
        return dict(marker=MARKER, task_id=TASK, sha=SHA,
            price_sek_per_minute=0.078, max_minutes=100,
            price_source='https://docs.github.com/billing', price_sha256='b'*64,
            price_checked_at='2026-10-26T12:00:00Z')

    def test_only_new_reservation_reads_token_and_dispatches_once(self):
        rpc = Mock(return_value=receipt(True))
        token = Mock(return_value='synthetic-token')
        request = Mock(return_value=(204, b''))
        self.assertEqual(reserve_and_dispatch(rpc, token, request=request,
                                              **self.values()), {'dispatched': True})
        token.assert_called_once_with()
        request.assert_called_once()
        host, path, headers, maximum = request.call_args.args
        body = json.loads(request.call_args.kwargs['body'])
        self.assertEqual(host, 'api.github.com')
        self.assertEqual(path, '/repos/Carneteg/Project-Zeus/actions/workflows/zeus-build-live.yml/dispatches')
        self.assertEqual(maximum, 4096)
        self.assertEqual(body, {'ref': 'main', 'inputs': {'task_id': TASK,
            'v5_marker': MARKER, 'v5_dispatch_nonce': NONCE, 'v5_sha': SHA}})
        self.assertNotIn('synthetic-token', json.dumps(body))
        self.assertEqual(headers['Authorization'], 'Bearer synthetic-token')

    def test_duplicate_reservation_never_reads_token_or_contacts_github(self):
        token, request = Mock(), Mock()
        result = reserve_and_dispatch(Mock(return_value=receipt(False)), token,
                                      request=request, **self.values())
        self.assertEqual(result['reason'], 'existing_reservation')
        token.assert_not_called()
        request.assert_not_called()

    def test_timeout_lost_ack_and_server_error_are_never_retried(self):
        outcomes = [TimeoutError('private'), (500, b'private'), (429, b'private'),
                    (302, b'private')]
        for outcome in outcomes:
            with self.subTest(outcome=outcome):
                request = Mock(side_effect=outcome if isinstance(outcome, Exception) else None,
                               return_value=None if isinstance(outcome, Exception) else outcome)
                with self.assertRaises(DispatchUnknown) as error:
                    reserve_and_dispatch(Mock(return_value=receipt(True)),
                        lambda: 'synthetic-token', request=request, **self.values())
                self.assertEqual(request.call_count, 1)
                self.assertNotIn('private', str(error.exception))

    def test_terminal_rejection_is_not_retried(self):
        request = Mock(return_value=(422, b'private'))
        with self.assertRaises(DispatchRejected):
            reserve_and_dispatch(Mock(return_value=receipt(True)),
                lambda: 'synthetic-token', request=request, **self.values())
        request.assert_called_once()

    def test_bad_database_identity_stops_before_token_or_github(self):
        bad = {**receipt(True), 'github_sha': 'c' * 40}
        token, request = Mock(), Mock()
        with self.assertRaises(PublicationRejected):
            reserve_and_dispatch(Mock(return_value=bad), token, request=request,
                                 **self.values())
        token.assert_not_called()
        request.assert_not_called()

    def test_two_competing_callers_dispatch_only_the_database_winner(self):
        rpc = Mock(side_effect=[receipt(True), receipt(False)])
        request = Mock(return_value=(204, b''))
        for _ in range(2):
            reserve_and_dispatch(rpc, lambda: 'synthetic-token', request=request,
                                 **self.values())
        self.assertEqual(request.call_count, 1)


class AppTokenTests(unittest.TestCase):
    """242: starten görs av appen Zeus byggare, aldrig med en personlig token."""

    def test_provider_asks_the_app_only_when_called(self):
        issued = []
        provider = app_token_provider({'ZEUS_BYGGARE_APP_ID': '12345', 'ZEUS_BYGGARE_APP_KEY': 'pem',
                                       'ZEUS_GITHUB_DISPATCH_TOKEN': 'personal-token'},
                                      issue=lambda app_id, key: issued.append((app_id, key)) or 'ghs_app')
        self.assertEqual(issued, [])
        self.assertEqual(provider(), 'ghs_app')
        self.assertEqual(issued, [('12345', 'pem')])

    def test_default_provider_is_the_dispatch_token(self):
        orig = github_app.installation_token_dispatch
        try:
            github_app.installation_token_dispatch = lambda app_id, key: 'ghs_' + app_id
            self.assertEqual(app_token_provider({'ZEUS_BYGGARE_APP_ID': '9'})(), 'ghs_9')
        finally:
            github_app.installation_token_dispatch = orig

    def test_dispatch_with_the_app_token_and_never_the_personal_one(self):
        rpc = Mock(return_value=receipt(True))
        request = Mock(return_value=(204, b''))
        provider = app_token_provider({'ZEUS_GITHUB_DISPATCH_TOKEN': 'personal-token'},
                                      issue=lambda app_id, key: 'ghs_app_token_1234567890')
        self.assertEqual(reserve_and_dispatch(rpc, provider, request=request, **DispatchTests.values(None)),
                         {'dispatched': True})
        dispatch, revoke = request.call_args_list
        self.assertEqual(dispatch.args[1], '/repos/Carneteg/Project-Zeus/actions/workflows/zeus-build-live.yml/dispatches')
        self.assertEqual(dispatch.args[2]['Authorization'], 'Bearer ghs_app_token_1234567890')
        self.assertEqual((revoke.args[0], revoke.args[1], revoke.kwargs['method']),
                         ('api.github.com', '/installation/token', 'DELETE'))
        self.assertEqual(revoke.args[2]['Authorization'], 'Bearer ghs_app_token_1234567890')

    def test_app_token_is_revoked_also_when_dispatch_fails(self):
        provider = app_token_provider({}, issue=lambda app_id, key: 'ghs_app_token_1234567890')
        for outcome, error in (((422, b'private'), DispatchRejected), ((500, b'private'), DispatchUnknown),
                               (TimeoutError('private'), DispatchUnknown)):
            with self.subTest(outcome=outcome):
                calls = []

                def request(host, path, headers, maximum, *, method='GET', body=None, outcome=outcome):
                    calls.append((path, method))
                    if path == '/installation/token':
                        raise ConnectionError('revoke failed ' + headers['Authorization'])
                    if isinstance(outcome, Exception):
                        raise outcome
                    return outcome
                with self.assertRaises(error) as e:
                    reserve_and_dispatch(Mock(return_value=receipt(True)), provider, request=request,
                                         **DispatchTests.values(None))
                self.assertEqual(calls[-1], ('/installation/token', 'DELETE'))
                self.assertEqual(sum(1 for c in calls if c[0].endswith('/dispatches')), 1)
                self.assertNotIn('ghs_', str(e.exception))

    def test_plain_token_provider_is_not_revoked(self):
        request = Mock(return_value=(204, b''))
        reserve_and_dispatch(Mock(return_value=receipt(True)), lambda: 'synthetic-token', request=request,
                             **DispatchTests.values(None))
        request.assert_called_once()

    def test_app_refusal_after_reservation_blocks_without_dispatch(self):
        def refuse(app_id, key):
            raise github_app.AppTokenError('installation')
        request = Mock()
        with self.assertRaises(github_app.AppTokenError):
            reserve_and_dispatch(Mock(return_value=receipt(True)), app_token_provider({}, issue=refuse),
                                 request=request, **DispatchTests.values(None))
        request.assert_not_called()

    def test_main_no_longer_reads_the_personal_token(self):
        src = Path(v5_dispatch.__file__).read_text()
        self.assertNotIn('ZEUS_GITHUB_DISPATCH_TOKEN', src)
        self.assertIn('app_token_provider(os.environ)', src)
        self.assertTrue(callable(main))


class BindTests(unittest.TestCase):
    def env(self, attempt='1'):
        return dict(GITHUB_ACTIONS='true', GITHUB_EVENT_NAME='workflow_dispatch',
            GITHUB_REPOSITORY=REPOSITORY, GITHUB_REF=REF,
            GITHUB_WORKFLOW_REF=f'{REPOSITORY}/{WORKFLOW}@{REF}', GITHUB_SHA=SHA,
            GITHUB_RUN_ID='987', GITHUB_RUN_ATTEMPT=attempt,
            ZEUS_TARGET_TASK_ID=TASK, ZEUS_V5_MARKER=MARKER,
            ZEUS_V5_DISPATCH_NONCE=NONCE, ZEUS_V5_SHA=SHA)

    def result(self):
        return {'task_id': TASK, 'github_repository': REPOSITORY,
                'github_workflow': WORKFLOW, 'github_ref': REF, 'github_sha': SHA,
                'run_id': 987, 'run_attempt': 1, 'duplicate': False}

    def test_first_attempt_binds_exact_runtime_identity(self):
        rpc = Mock(return_value=self.result())
        self.assertEqual(bind_environment(rpc, self.env()), self.result())
        rpc.assert_called_once_with('zeus_v5_dispatch_bind', {
            'p_markor': MARKER, 'p_dispatch_nonce': NONCE, 'p_bygg_task_id': TASK,
            'p_github_repository': REPOSITORY, 'p_github_workflow': WORKFLOW,
            'p_github_ref': REF, 'p_github_sha': SHA,
            'p_run_id': 987, 'p_run_attempt': 1})

    def test_attempt_two_or_changed_identity_stops_before_database(self):
        cases = [('GITHUB_RUN_ATTEMPT', '2'), ('GITHUB_SHA', 'b'*40),
                 ('GITHUB_REF', 'refs/heads/other'),
                 ('GITHUB_WORKFLOW_REF', f'{REPOSITORY}/other.yml@{REF}')]
        for key, value in cases:
            with self.subTest(key=key):
                env, rpc = self.env(), Mock()
                env[key] = value
                with self.assertRaises(PublicationRejected):
                    bind_environment(rpc, env)
                rpc.assert_not_called()

    def test_mismatched_bind_receipt_is_failure_not_false_green(self):
        rpc = Mock(return_value={**self.result(), 'github_sha': 'b'*40})
        with self.assertRaises(PublicationRejected):
            bind_environment(rpc, self.env())


class DatabaseContractTests(unittest.TestCase):
    def test_adapter_allowlist_matches_migration_167_signatures(self):
        sql = (Path(__file__).resolve().parents[1] / 'supabase/migrations'
               / '167_v5_budget_idempotens.sql').read_text()
        self.assertIn('public.zeus_v5_dispatch_reservera(\n  p_markor text, p_bygg_task_id uuid,', sql)
        self.assertIn('public.zeus_v5_dispatch_bind(\n  p_markor text, p_dispatch_nonce uuid, p_bygg_task_id uuid,', sql)
        self.assertEqual(METHODS['zeus_v5_dispatch_reservera'][0], {
            'p_markor', 'p_bygg_task_id', 'p_github_repository',
            'p_github_workflow', 'p_github_ref', 'p_github_sha',
            'p_pris_sek_per_minut', 'p_max_minuter', 'p_pris_kalla',
            'p_pris_sha256', 'p_pris_kontrollerad_at'})
        self.assertEqual(METHODS['zeus_v5_dispatch_bind'][0], {
            'p_markor', 'p_dispatch_nonce', 'p_bygg_task_id',
            'p_github_repository', 'p_github_workflow', 'p_github_ref',
            'p_github_sha', 'p_run_id', 'p_run_attempt'})


if __name__ == '__main__':
    unittest.main()
