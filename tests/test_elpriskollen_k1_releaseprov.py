import io
import json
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
        result = k1.verify(get=lambda host, path, headers, maximum: (200, LIVE[path]))
        self.assertEqual((result["status"], result["variant"]), ("observed", "fixed"))
        self.assertFalse(result["production_release_verified"])
        self.assertIsNone(result["production_release"])

    def test_baseline_and_later_modified_reference_are_not_the_exact_patch(self):
        different_html = {**LIVE, "/": b"different script entry"}
        for files, variant in ((BASELINE, "baseline"), (different_html, "different")):
            with self.subTest(variant=variant):
                observer, _ = self.observer()
                result = k1.verify(observer=observer, get=lambda _host, path, _headers, _max: (200, files[path]))
                self.assertEqual((result["status"], result["variant"]), ("observed", variant))
                self.assertTrue(result["production_release_verified"])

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
        with self.assertRaises(ProductionReleaseError) as error:
            k1.verify(observer=observer, get=lambda host, path, headers, maximum: (200, LIVE[path]))
        self.assertEqual(error.exception.code, "alias_changed")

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
    def test_exact_reference_changes_only_the_same_app_file_as_1253(self):
        before, after = k1.expected_assets()
        self.assertEqual(set(before), set(k1.ASSETS))
        self.assertEqual({name for name in before if before[name] != after[name]}, {"app.js"})
        self.assertEqual(after["app.js"], k1.FIXED_APP_SHA)

    def test_unavailable_token_is_an_explicit_unverified_receipt(self):
        target = ["release", "--team-id", TEAM_ID, "--project-id", PROJECT_ID, "--repo-id", str(REPO_ID),
                  "--git-sha", SHA]
        output = io.StringIO()
        with patch.dict("os.environ", {}, clear=True), redirect_stdout(output):
            self.assertEqual(k1.main(target), 1)
        result = json.loads(output.getvalue())
        self.assertEqual((result["status"], result["code"]), ("inconclusive", "missing_read_token"))
        self.assertFalse(result["production_release_verified"])
        self.assertFalse(result["project_requirements_verified"])


if __name__ == "__main__":
    unittest.main()
