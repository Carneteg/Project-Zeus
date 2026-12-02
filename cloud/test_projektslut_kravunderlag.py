import unittest
from unittest.mock import Mock, call

from cloud import projekt_publiceringsbevis as git
from cloud import projektslut_kravunderlag as worker
from cloud.production_release import ProductionObservation, ProductionReleaseError
from cloud.test_projektslut_granskning import ARGS, RELEASE, TASK
from cloud import test_projekt_publiceringsbevis as fixture

ENV = {worker.TOKEN: "fixture", worker.APP_ID: "fixture", worker.APP_KEY: "fixture"}


class TestKravunderlag(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        fixture.TestCodeReviewInput.setUpClass()
        cls.addClassCleanup(fixture.TestCodeReviewInput.doClassCleanups)

    def setUp(self):
        local = fixture.TestCodeReviewInput()
        local.setUp()
        self.release = RELEASE | {"repo_id": str(fixture.REPO_ID), "sha": local.revisions}
        self.bound = {"code": "ready", "release": self.release, "byggproveniens_digest": "c" * 64, "underlag": {
            "repo": fixture.REPO, "repo_id": fixture.REPO_ID, "orderkvitton": local.orders,
            "slutlig_mergad_sha": local.revisions,
        }}
        self.observed = ProductionObservation(
            **self.release, alias_id="alias_fixture", alias_updated_at=413, rolling_release_revision=None,
        )
        self.observer = Mock(return_value=Mock(observe=Mock(return_value=self.observed)))
        self.local = local

    def run_work(self, rpc, read_git=None):
        def read_native(*args, **kwargs):
            assert all(kwargs[key] == "fixture" for key in ("app_id", "app_key"))
            return git.observe(*args, **kwargs, request=self.local.gh.get, token_factory=self.local.token_factory)

        return worker.run_bound_task(rpc, TASK, ARGS["p_worker"], env=ENV,
                                     observer=self.observer, read_git=read_git or read_native)

    def test_actual_git_material_rechecks_release_and_replays_same_write(self):
        rpc = Mock(side_effect=[self.bound, TimeoutError, {"code": "already_prepared"}])
        self.assertEqual(self.run_work(rpc), {"code": "already_prepared"})
        self.assertEqual(rpc.call_args_list[1], rpc.call_args_list[2])
        _, saved = rpc.call_args.args
        self.assertEqual(saved["p_claimed_at"], ARGS["p_claimed_at"])
        self.assertEqual(saved["p_release"], self.release)
        self.assertEqual(saved["p_byggproveniens_digest"], self.bound["byggproveniens_digest"])
        code = saved["p_git"]
        self.assertEqual(code["release_tree_sha"], self.local.tree_sha(self.local.revisions))
        self.assertIn("temp.bin", code["intermediate_only_paths"])
        self.assertEqual(len(code["order_merges"]), 2)
        self.assertNotIn("project_requirements_verified", saved)
        self.observer.return_value.recheck.assert_called_once_with(self.observed)

    def test_git_is_not_read_without_current_database_claim(self):
        read = Mock()
        rpc = Mock(side_effect=[{"code": "stale"}, {"code": "waiting"}])
        self.assertEqual(self.run_work(rpc, read), {"code": "waiting"})
        self.assertEqual(rpc.call_args_list, [call(worker.READ, ARGS), call(worker.WAIT, ARGS | {"p_reason": "stale"})])
        read.assert_not_called()
        self.observer.assert_not_called()

    def test_missing_builder_identity_never_requests_external_evidence(self):
        read = Mock()
        rpc = Mock(side_effect=[{"code": "byggproveniens_saknas"}, {"code": "waiting"}])
        self.assertEqual(self.run_work(rpc, read), {"code": "waiting"})
        rpc.assert_called_with(worker.WAIT, ARGS | {"p_reason": "byggproveniens_saknas"})
        self.observer.assert_not_called()
        read.assert_not_called()

    def test_changed_builder_identity_retries_the_bound_work(self):
        rpc = Mock(side_effect=[self.bound, {"code": "byggproveniens_andrad"}, {"code": "waiting"}])
        self.assertEqual(self.run_work(rpc), {"code": "waiting"})
        rpc.assert_called_with(worker.WAIT, ARGS | {"p_reason": "byggproveniens_andrad"})

    def test_changes_to_alias_or_incomplete_trees_do_not_save_review_material(self):
        for reason in ("release_changed", "invalid_git"):
            with self.subTest(reason=reason):
                checker = self.observer.return_value
                checker.recheck.side_effect = ProductionReleaseError("alias_changed") if reason == "release_changed" else None
                if reason == "invalid_git":
                    self.local.comparison["files"].pop()
                rpc = Mock(side_effect=[self.bound, {"code": "blocked"}])
                self.assertEqual(self.run_work(rpc), {"code": "blocked"})
                self.assertEqual(rpc.call_args_list, [call(worker.READ, ARGS), call(worker.WAIT, ARGS | {"p_reason": reason})])

    def test_provider_outage_requests_ordinary_retry(self):
        rpc = Mock(side_effect=[self.bound, {"code": "waiting"}])
        outcome = self.run_work(rpc, Mock(side_effect=git.PublicationError("github_read_inconclusive")))
        self.assertEqual(outcome, {"code": "waiting"})
        rpc.assert_called_with(worker.WAIT, ARGS | {"p_reason": "git_unavailable"})

    def test_no_capability_when_any_existing_read_credential_is_absent(self):
        self.assertTrue(worker.available(ENV))
        for key in ENV:
            self.assertFalse(worker.available(ENV | {key: " "}))


if __name__ == "__main__":
    unittest.main()
