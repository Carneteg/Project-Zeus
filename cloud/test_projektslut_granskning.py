import unittest
from unittest.mock import Mock, call

from cloud import projektslut_granskning as review
from cloud.production_release import ProductionObservation, ProductionReleaseError


SCOPE = {
    "alias": "zeus-elpriskollen.vercel.app",
    "team_id": "team_fixture",
    "project_id": "prj_fixture",
    "repo_id": "1234",
    "sha": "a" * 40,
}
RELEASE = SCOPE | {"deployment_id": "dpl_fixture123", "deployment_url": "https://fixture.vercel.app"}
ARGS = {"p_task": "task-fixture", "p_worker": "worker-fixture", "p_claimed_at": "2026-12-01T10:01:00Z"}
TASK = {"id": ARGS["p_task"], "claimed_at": ARGS["p_claimed_at"]}
READY = {"code": "ready", "release": RELEASE}
ENV = {review.TOKEN: "local-fixture"}


class TestReleaseReview(unittest.TestCase):
    def observer(self, release):
        observation = ProductionObservation(
            **release, alias_id="alias_fixture", alias_updated_at=413, rolling_release_revision=None,
        )
        return Mock(return_value=Mock(observe=Mock(return_value=observation)))

    def test_submits_a_fresh_provider_observation(self):
        actual = RELEASE | {"deployment_id": "dpl_newNotSame"}
        observer = self.observer(actual)
        rpc = Mock(side_effect=[READY, {"code": "reviewed", "utfall": "release_avviker"}])

        result = review.run_bound_task(rpc, TASK, ARGS["p_worker"], env=ENV, observer=observer)

        self.assertEqual(result["utfall"], "release_avviker")
        observer.assert_called_once_with(token=ENV[review.TOKEN], **SCOPE)
        observer.return_value.observe.assert_called_once_with()
        self.assertEqual(rpc.call_args_list, [
            call(review.READ, ARGS),
            call(review.SAVE, ARGS | {"p_observation": actual}),
        ])

    def test_replays_only_same_observation_if_save_response_lost(self):
        observer = self.observer(RELEASE)
        rpc = Mock(side_effect=[READY, TimeoutError, {"code": "already_reviewed"}])

        result = review.run_bound_task(rpc, TASK, ARGS["p_worker"], env=ENV, observer=observer)

        self.assertEqual(result["code"], "already_reviewed")
        self.assertEqual(rpc.call_args_list[1], rpc.call_args_list[2])
        observer.return_value.observe.assert_called_once_with()

    def test_denied_claim_never_reads_provider(self):
        for code in ("lost", "stale", "busy", "already_reviewed"):
            with self.subTest(code=code):
                observer = Mock()
                rpc = Mock(side_effect=[{"code": code}, {"code": "waiting"}])

                review.run_bound_task(rpc, TASK, ARGS["p_worker"], env=ENV, observer=observer)

                observer.assert_not_called()
                self.assertEqual(rpc.call_count, 2 if code in ("stale", "busy") else 1)

    def test_temporary_provider_error_requests_retry_without_attestation(self):
        observer = Mock(return_value=Mock(observe=Mock(side_effect=ProductionReleaseError("provider_failed"))))
        rpc = Mock(side_effect=[READY, {"code": "waiting"}])

        result = review.run_bound_task(rpc, TASK, ARGS["p_worker"], env=ENV, observer=observer)

        self.assertEqual(result["code"], "waiting")
        rpc.assert_called_with(
            review.WAIT, ARGS | {"p_reason": "release_tillfalligt_otillganglig"},
        )


if __name__ == "__main__":
    unittest.main()
