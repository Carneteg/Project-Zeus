import io
import json
from pathlib import Path
from types import SimpleNamespace
import unittest
from contextlib import redirect_stdout
from hashlib import sha256
from unittest.mock import Mock, patch

from cloud.production_release import ProductionReleaseError
from cloud.test_production_release import (
    DEPLOYMENT_HOST, PROJECT_ID, REPO_ID, SHA, TEAM_ID, TOKEN, UPDATED_AT,
    alias_response, observation_reads, response,
)
from scripts import elpriskollen_k1_releaseprov as k1


LIVE = {path: filename.encode() for filename, path in k1.ASSETS.items()}
BASELINE = {**LIVE, "/app.js": b"older responses may overwrite the last choice"}


def hashes(files):
    return {name: sha256(files[path]).hexdigest() for name, path in k1.ASSETS.items()}


class ReleaseEvidence(unittest.TestCase):
    def setUp(self):
        stub = patch.object(k1, "expected_assets", return_value=(hashes(BASELINE), hashes(LIVE)))
        self.addCleanup(stub.stop)
        stub.start()

    def observer(self, **alias_fields):
        alias = alias_response(alias=k1.ALIAS, **alias_fields)
        authority = Mock(side_effect=observation_reads(alias) * 2)
        return k1.ReleaseObserver(token=TOKEN, alias=k1.ALIAS, team_id=TEAM_ID, project_id=PROJECT_ID,
                                  repo_id=REPO_ID, sha=SHA, get=authority), authority

    def test_exact_patch_binds_static_bytes_from_the_alias_and_immutable_deploy(self):
        observer, authority = self.observer()
        get = Mock(side_effect=lambda host, path, headers, maximum: (200, LIVE[path]))
        result = k1.verify(observer=observer, get=get)
        self.assertEqual(result["status"], "verified_fixed_bytes")
        self.assertEqual(result["variant"], "fixed")
        self.assertEqual(result["asset_sha256"], hashes(LIVE))
        self.assertEqual(result["production_release"]["sha"], SHA)
        self.assertTrue(result["production_release_verified"])
        targets = [k1.ALIAS, DEPLOYMENT_HOST, k1.ALIAS, DEPLOYMENT_HOST]
        self.assertEqual([call.args[:2] for call in get.call_args_list],
                         [(host, path) for host in targets for path in k1.ASSETS.values()])
        for call in get.call_args_list:
            self.assertEqual(call.args[2:], ({"Cache-Control": "no-cache"}, 65_536))
        self.assertEqual(len(authority.call_args_list), 10)
        self.assertTrue(all(call.args[0] == "api.vercel.com" for call in authority.call_args_list))
        self.assertTrue(all(call.args[2]["Authorization"] == "Bearer " + TOKEN
                            for call in authority.call_args_list))
        self.assertNotIn(TOKEN, json.dumps(result))

    def test_public_fixed_bytes_have_no_release_identity(self):
        replay = Mock()
        result = k1.verify(get=lambda host, path, headers, maximum: (200, LIVE[path]), replay=replay)
        self.assertEqual((result["status"], result["variant"]), ("observed", "fixed"))
        self.assertFalse(result["production_release_verified"])
        self.assertIsNone(result["production_release"])
        replay.assert_not_called()

    def test_reviewed_combinations_still_require_a_stable_release_for_replay(self):
        files = {**LIVE, "/app.js": b"updated area display", "/elpris.js": b"complete price intervals"}
        manifest = "".join(f"{sha256(files[path]).hexdigest()}  {name}\n" for name, path in k1.ASSETS.items())
        def get(host, path, headers, maximum):
            return 200, files[path]

        fixture_digest = sha256(manifest.encode()).hexdigest()
        for variant in ("fixed_with_price_intervals", "fixed_with_open_day", "fixed_with_tomorrow_error_handling"):
            with self.subTest(variant=variant), patch.dict(k1.COMBINED_VARIANTS, {fixture_digest: variant}):
                replay = Mock(return_value={"status": "passed"})
                public = k1.verify(get=get, replay=replay)
                self.assertEqual((public["variant"], public["status"]), (variant, "observed"))
                replay.assert_not_called()
                observer, _ = self.observer()
                bound = k1.verify(observer=observer, get=get, replay=replay)
                self.assertEqual((bound["variant"], bound["status"]), (variant, "replayed_fixed_journey"))
                replay.assert_called_once_with({name: files[path] for name, path in k1.ASSETS.items()})

    def test_baseline_and_later_modified_reference_are_not_the_exact_patch(self):
        different_html = {**LIVE, "/": b"different script entry"}
        for files, variant in ((BASELINE, "baseline"), (different_html, "different")):
            with self.subTest(variant=variant):
                observer, _ = self.observer()
                replay = Mock()
                result = k1.verify(observer=observer, get=lambda _host, path, _headers, _max: (200, files[path]),
                                   replay=replay)
                self.assertEqual((result["status"], result["variant"]), ("observed", variant))
                self.assertTrue(result["production_release_verified"])
                replay.assert_not_called()

    def test_journey_uses_exact_fetched_bytes_between_release_observations(self):
        observer, authority = self.observer()
        get = Mock(side_effect=lambda host, path, headers, maximum: (200, LIVE[path]))
        evidence = {"status": "passed", "cases": list(k1.REPLAY_CASES)}

        def replay(assets):
            self.assertEqual(authority.call_count, 5)
            self.assertEqual(get.call_count, 10)
            self.assertEqual(assets, {name: LIVE[path] for name, path in k1.ASSETS.items()})
            return evidence

        result = k1.verify(observer=observer, get=get, replay=replay)
        self.assertEqual(authority.call_count, 10)
        self.assertEqual(get.call_count, 20)
        self.assertEqual(result["status"], "replayed_fixed_journey")
        self.assertEqual(result["synthetic_customer_journey"], evidence)

    def test_journey_failure_preserves_a_separately_verified_source_match(self):
        observer, authority = self.observer()
        replay = Mock(side_effect=k1.EvidenceError("journey_sandbox_unavailable"))
        get = Mock(side_effect=lambda host, path, headers, maximum: (200, LIVE[path]))
        result = k1.verify(observer=observer, get=get, replay=replay)
        self.assertEqual(result["status"], "journey_unverified")
        self.assertEqual(result["variant"], "fixed")
        self.assertTrue(result["production_release_verified"])
        self.assertEqual(authority.call_count, 10)
        self.assertEqual(result["synthetic_customer_journey"],
                         {"status": "inconclusive", "code": "journey_sandbox_unavailable"})

    def test_conflicting_alias_bytes_and_changes_during_the_probe_fail_closed(self):
        for index, code in ((5, "alias_and_deployment_assets_disagree"),
                            (10, "alias_assets_changed"), (15, "deployment_assets_changed")):
            with self.subTest(code=code):
                observer, _ = self.observer()
                assets = [(200, LIVE[path]) for path in k1.ASSETS.values()] * 4
                assets[index] = (200, b"other content")
                with self.assertRaisesRegex(k1.EvidenceError, code):
                    k1.verify(observer=observer, get=Mock(side_effect=assets))

    def test_reassignment_to_same_deployment_id_after_capture_does_not_pass(self):
        observer, authority = self.observer()
        original = alias_response(alias=k1.ALIAS)
        reassigned = {**original, "updatedAt": UPDATED_AT + 1}
        authority.side_effect = observation_reads(original) + [response(reassigned)]
        replay = Mock(return_value={"status": "passed"})
        with self.assertRaises(ProductionReleaseError) as error:
            k1.verify(observer=observer, get=lambda host, path, headers, maximum: (200, LIVE[path]), replay=replay)
        self.assertEqual(error.exception.code, "alias_changed")
        replay.assert_called_once()

    def test_creation_time_alone_cannot_bind_the_alias(self):
        observer, _ = self.observer(updatedAt=None)
        get = Mock()
        with self.assertRaisesRegex(k1.EvidenceError, "alias_updated_at_missing"):
            k1.verify(observer=observer, get=get)
        get.assert_not_called()

    def test_missing_redirected_and_overlong_assets_do_not_pass(self):
        for reply in ((302, b""), (404, b"not found"), (200, b""), (200, b"x" * 65_537)):
            with self.subTest(status=reply[0], size=len(reply[1])):
                get = Mock(return_value=reply)
                with self.assertRaisesRegex(k1.EvidenceError, "asset_unavailable"):
                    k1.verify(get=get)
                self.assertEqual(get.call_count, 1)


class ReferenceAndCLI(unittest.TestCase):
    def test_handoff_manifest_rejects_a_change_to_any_file(self):
        reference = k1.expected_assets()
        candidate = {**reference[0],
                     "app.js": "c1cbbed85e3aa2196e4ee7ef3d3a1902edc30f96d5dfc50d5c8694a74599006c",
                     "elpris.js": "d29376c8e798005add2c426b433e6d1ca11bb567fb095aae983b70bd62a92bcd",
                     "stil.css": "dcb5bf14078d77c6b74e44f6d4c15722f794ca31db27bfd7b0ae7bbb0c5f4e79"}
        open_day = {**candidate, "app.js": "556e68f4594038e924ddb6317d601ea1ccacc1c1d34acab8d3ff5080338f0229"}
        tomorrow_errors = {**open_day, "app.js": "ff1232fce719098814fc4aee95e4ade4a97eb90ca0fa99098111ed7da96b1626"}
        delivery_day = {**tomorrow_errors, "app.js": "c8353be056fd38be42ec7fe7f2bbcf8ad3b4b8504de9f3dd22f71d5d17e10c8e"}
        for variant, files in (("fixed_with_delivery_day", delivery_day),
                               ("fixed_with_price_intervals", candidate), ("fixed_with_open_day", open_day),
                               ("fixed_with_tomorrow_error_handling", tomorrow_errors)):
            with self.subTest(variant=variant):
                self.assertEqual(k1.asset_variant(files, reference), variant)
                for name in files:
                    with self.subTest(file=name):
                        self.assertEqual(k1.asset_variant({**files, name: "0" * 64}, reference), "different")
                self.assertEqual(k1.asset_variant({**files, "unexpected": "0" * 64}, reference), "different")
                incomplete = {name: digest for name, digest in files.items() if name != "app.js"}
                self.assertEqual(k1.asset_variant(incomplete, reference), "different")

    def test_exact_reference_changes_only_the_same_app_file_as_1253(self):
        before, after = k1.expected_assets()
        self.assertEqual(set(before), set(k1.ASSETS))
        self.assertEqual({name for name in before if before[name] != after[name]}, {"app.js"})
        self.assertEqual(after["app.js"], k1.FIXED_APP_SHA)

    def test_unavailable_token_is_an_explicit_unverified_receipt(self):
        target = ["release", "--team-id", TEAM_ID, "--project-id", k1.PROJECT_ID, "--repo-id", k1.REPO_ID,
                  "--git-sha", SHA]
        output = io.StringIO()
        with patch.dict("os.environ", {}, clear=True), redirect_stdout(output):
            self.assertEqual(k1.main(target), 1)
        result = json.loads(output.getvalue())
        self.assertEqual((result["status"], result["code"]), ("inconclusive", "missing_read_token"))
        self.assertFalse(result["production_release_verified"])
        self.assertFalse(result["project_requirements_verified"])

    def test_alternate_project_and_repo_are_rejected_before_provider_access(self):
        for project, repo in ((PROJECT_ID, k1.REPO_ID), (k1.PROJECT_ID, str(REPO_ID))):
            target = ["release", "--team-id", TEAM_ID, "--project-id", project, "--repo-id", repo, "--git-sha", SHA]
            output = io.StringIO()
            with patch.object(k1, "ReleaseObserver") as observer, redirect_stdout(output):
                self.assertEqual(k1.main(target), 1)
            observer.assert_not_called()
            self.assertEqual(json.loads(output.getvalue())["code"], "unregistered_product_scope")


class BrowserReplay(unittest.TestCase):
    def setUp(self):
        self.assets = {name: LIVE[path] for name, path in k1.ASSETS.items()}
        fixture = patch.object(k1, "expected_assets", return_value=(hashes(BASELINE), hashes(LIVE)))
        self.addCleanup(fixture.stop)
        fixture.start()
        uid = patch.object(k1.os, "getuid", return_value=1000)
        self.addCleanup(uid.stop)
        uid.start()

    def test_hash_matched_snapshot_and_pinned_probe_reach_token_free_sandbox(self):
        def child(command, *, cwd, env, **kwargs):
            self.assertTrue({"--net", "--pid", "--clear-groups", "-I"} <= set(command))
            self.assertEqual(Path(command[-3]), cwd)
            self.assertEqual({name: (cwd / name).read_bytes() for name in self.assets}, self.assets)
            self.assertEqual(sha256((cwd / "prova.py").read_bytes()).hexdigest(), k1.REPLAY_SHA)
            self.assertEqual(set(env), {"HOME", "LANG", "PATH", "PLAYWRIGHT_BROWSERS_PATH"})
            self.assertNotIn(TOKEN, " ".join(command) + str(env))
            return SimpleNamespace(returncode=0,
                                   stdout="\n".join(json.dumps({"case": case}) for case in k1.REPLAY_CASES).encode())

        with patch.dict("os.environ", {"VERCEL_READ_TOKEN": TOKEN, "SUPABASE_SERVICE_ROLE_KEY": TOKEN}), \
             patch.object(k1.subprocess, "run", side_effect=child) as run:
            result = k1.replay_journey(self.assets)
        self.assertEqual(result["status"], "passed")
        self.assertEqual(result["probe_sha256"], k1.REPLAY_SHA)
        self.assertFalse(run.call_args.kwargs["cwd"].exists())

    def test_changed_bytes_and_modified_probe_fail_before_chromium(self):
        with patch.object(k1.subprocess, "run") as run:
            with self.assertRaisesRegex(k1.EvidenceError, "journey_source_changed"):
                k1.replay_journey({**self.assets, "app.js": b"unreviewed"})
            with patch.object(k1, "REPLAY_SHA", "0" * 64):
                with self.assertRaisesRegex(k1.EvidenceError, "journey_source_changed"):
                    k1.replay_journey(self.assets)
        run.assert_not_called()

    def test_sandbox_denial_and_incomplete_probe_cannot_pass(self):
        with patch.object(k1.subprocess, "run", side_effect=FileNotFoundError):
            with self.assertRaisesRegex(k1.EvidenceError, "journey_sandbox_unavailable"):
                k1.replay_journey(self.assets)
        for exit_code, output in ((1, b""), (0, b'{"case":"older_success_last"}')):
            with patch.object(k1.subprocess, "run", return_value=SimpleNamespace(returncode=exit_code, stdout=output)):
                with self.assertRaisesRegex(k1.EvidenceError, "journey_replay_incomplete"):
                    k1.replay_journey(self.assets)


if __name__ == "__main__":
    unittest.main()
