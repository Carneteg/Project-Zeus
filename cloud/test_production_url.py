import json
import unittest
from unittest.mock import Mock

from cloud.provision import reconcile_production_url


class ProductionURLTest(unittest.TestCase):
    def setUp(self):
        self.project = '00000000-0000-4000-8000-000000000001'
        self.lease = '00000000-0000-4000-8000-000000000002'
        self.job = {'project_id': self.project, 'lease': self.lease, 'slug': 'elpriskollen',
                    'team_id': 'team_xyz', 'vercel_project': 'prj_xyz', 'repo_id': '321',
                    'token': 'fake-token', 'repo': 'zeus-projekt/elpriskollen',
                    'pr_nummer': 17, 'head_sha': 'b' * 40}
        self.pull = {'number': 17, 'merged': True, 'merge_commit_sha': 'a' * 40,
                     'base': {'ref': 'main', 'repo': {'id': 321}}, 'head': {'sha': 'b' * 40}}
        self.hostname = 'zeus-elpriskollen.vercel.app'
        self.alias = {'alias': self.hostname, 'deploymentId': 'dpl_xyz',
                      'projectId': 'prj_xyz', 'redirect': None}
        self.deployment = {'id': 'dpl_xyz', 'projectId': 'prj_xyz', 'target': 'production',
                           'readyState': 'READY', 'projectSettings': {'rootDirectory': None},
                           'gitSource': {'type': 'github', 'ref': 'main', 'repoId': 321,
                                         'sha': 'a' * 40}}

    def run_worker(self, *, expected_url, responses=None, expected='vantar', pull=None):
        if responses is None:
            responses = [(200, self.alias), (200, self.deployment)]
        request = Mock(side_effect=[(status, json.dumps(body).encode()) for status, body in [(200, self.pull if pull is None else pull), *responses]])
        rpc = Mock(side_effect=[self.job, expected_url is not None])
        self.assertEqual(reconcile_production_url(run_id=123, rpc=rpc, github_token=lambda _: 'github-token', request=request), expected)
        rpc.assert_called_with('zeus_produktionsurl_kvitto', {
            'p_project': self.project, 'p_lease': self.lease, 'p_run_id': 123, 'p_url': expected_url})
        return request

    def test_ready_production_main_at_expected_alias_is_saved(self):
        request = self.run_worker(expected_url='https://' + self.hostname, expected='klar')
        self.assertEqual([c.args[:2] for c in request.call_args_list], [
            ('api.github.com', '/repos/zeus-projekt/elpriskollen/pulls/17'),
            ('api.vercel.com', '/v4/aliases/' + self.hostname + '?teamId=team_xyz'),
            ('api.vercel.com', '/v13/deployments/dpl_xyz?teamId=team_xyz&withGitRepoInfo=true')])

    def test_root_directory_can_be_omitted(self):
        deployment = {**self.deployment, 'projectSettings': {}}
        self.run_worker(expected_url='https://' + self.hostname, expected='klar',
                        responses=[(200, self.alias), (200, deployment)])

    def test_missing_alias_waits_and_later_ready_can_be_saved(self):
        self.run_worker(expected_url=None, responses=[(404, {})])
        self.run_worker(expected_url='https://' + self.hostname, expected='klar')

    def test_unverified_deployments_never_save_a_url(self):
        for field, value in [('readyState', 'BUILDING'), ('readyState', 'ERROR'),
                             ('target', None), ('projectId', 'prj_other'), ('deleted', True),
                             ('projectSettings', {'rootDirectory': 'other'})]:
            with self.subTest(field=field, value=value):
                deployment = {**self.deployment, field: value}
                self.run_worker(expected_url=None, responses=[(200, self.alias), (200, deployment)])

        for field, value in [('ref', 'preview'), ('repoId', 999), ('sha', 'b' * 40)]:
            with self.subTest(field=field):
                source = {**self.deployment['gitSource'], field: value}
                deployment = {**self.deployment, 'gitSource': source}
                self.run_worker(expected_url=None, responses=[(200, self.alias), (200, deployment)])

    def test_unmerged_or_different_reviewed_head_never_queries_vercel(self):
        for changes in ({'merged': False}, {'head': {'sha': 'c' * 40}}):
            with self.subTest(changes=changes):
                request = self.run_worker(expected_url=None, responses=[], pull={**self.pull, **changes})
                self.assertEqual(request.call_count, 1)

    def test_unauthorized_provider_releases_lease_without_a_url(self):
        self.run_worker(expected_url=None, expected='blockerad', responses=[(403, {})])
