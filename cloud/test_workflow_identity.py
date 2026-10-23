"""Fail-closed tests for the common GitHub Actions invocation identity."""
from dataclasses import FrozenInstanceError
import unittest

from cloud.publish_validate import PublicationRejected
from cloud.workflow_identity import workflow_identity, workflow_invocation


SHA = 'a' * 40


def valid_env(workflow='zeus-build-live.yml'):
    return {
        'GITHUB_ACTIONS': 'true',
        'GITHUB_SERVER_URL': 'https://github.com',
        'GITHUB_EVENT_NAME': 'workflow_dispatch',
        'GITHUB_REPOSITORY': 'Carneteg/Project-Zeus',
        'GITHUB_REF': 'refs/heads/main',
        'GITHUB_WORKFLOW_REF':
            f'Carneteg/Project-Zeus/.github/workflows/{workflow}@refs/heads/main',
        'GITHUB_SHA': SHA,
        'GITHUB_RUN_ID': '4242',
        'GITHUB_RUN_ATTEMPT': '2',
    }


class WorkflowIdentityTests(unittest.TestCase):
    def test_exact_manual_main_invocation_is_immutable_and_complete(self):
        invocation = workflow_invocation(valid_env())
        self.assertEqual((invocation.run_id, invocation.run_attempt,
                          invocation.commit_sha), (4242, 2, SHA))
        with self.assertRaises(FrozenInstanceError):
            invocation.run_id = 7
        self.assertEqual(workflow_identity(valid_env()), (4242, 2))

    def test_both_reviewed_cloud_entry_workflows_are_allowed(self):
        for workflow in ('zeus-build-live.yml', 'zeus-cloud-run.yml'):
            with self.subTest(workflow=workflow):
                self.assertEqual(workflow_invocation(valid_env(workflow)).run_id, 4242)

    def test_every_trust_boundary_field_fails_closed(self):
        changes = {
            'GITHUB_ACTIONS': 'false',
            'GITHUB_SERVER_URL': 'https://example.invalid',
            'GITHUB_EVENT_NAME': 'push',
            'GITHUB_REPOSITORY': 'someone/fork',
            'GITHUB_REF': 'refs/pull/167/merge',
            'GITHUB_WORKFLOW_REF':
                'Carneteg/Project-Zeus/.github/workflows/other.yml@refs/heads/main',
            'GITHUB_SHA': 'not-a-commit',
            'GITHUB_RUN_ID': '0',
            'GITHUB_RUN_ATTEMPT': '101',
        }
        for key, value in changes.items():
            env = valid_env()
            env[key] = value
            with self.subTest(key=key), self.assertRaises(PublicationRejected):
                workflow_invocation(env)

    def test_missing_leading_zero_boolean_and_non_mapping_inputs_fail_closed(self):
        leading_zero = valid_env()
        leading_zero['GITHUB_RUN_ID'] = '04242'
        boolean_attempt = valid_env()
        boolean_attempt['GITHUB_RUN_ATTEMPT'] = True
        for env in ({}, leading_zero, boolean_attempt, None):
            with self.subTest(env=env), self.assertRaises(PublicationRejected):
                workflow_invocation(env)


if __name__ == '__main__':
    unittest.main()
