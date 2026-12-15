"""Read-only production observations using the documented Vercel REST response shapes."""

import io
import json
import os
import tempfile
import traceback
import unittest
from contextlib import redirect_stdout
from dataclasses import FrozenInstanceError, asdict, replace
from pathlib import Path
from unittest.mock import Mock, patch
from urllib.parse import parse_qs, urlsplit

from cloud.production_release import ProductionReleaseError, ProductionReleaseObserver


API = "api.vercel.com"
ALIAS = "product.example.test"
DEPLOYMENT_ID = "dpl_89qyp1cskzkLrVicDaZoDbjyHuDJ"
DEPLOYMENT_HOST = "product-release-42-example.vercel.app"
TEAM_ID = "team_Example123"
PROJECT_ID = "prj_Example123"
REPO_ID = 123456789
SHA = "bc12" * 10
ALIAS_ID = "alias_Example321"
UPDATED_AT = 1796100000000
TOKEN = "synthetic-vercel-read-token"
ALIAS_PATH = f"/v4/aliases/{ALIAS}"
DEPLOYMENT_PATH = f"/v13/deployments/{DEPLOYMENT_ID}"
ROLLING_PATH = f"/v1/projects/{PROJECT_ID}/rolling-release"
OBSERVATION_PATHS = [ALIAS_PATH, ROLLING_PATH, DEPLOYMENT_PATH, ROLLING_PATH, ALIAS_PATH]


def alias_response(deployment_id=DEPLOYMENT_ID, **changes):
    # https://vercel.com/docs/rest-api/aliases/get-an-alias
    result = {
        "alias": ALIAS,
        "uid": ALIAS_ID,
        "projectId": PROJECT_ID,
        "deploymentId": deployment_id,
        "deployment": {"id": deployment_id, "url": DEPLOYMENT_HOST},
        "createdAt": UPDATED_AT - 1000,
        "updatedAt": UPDATED_AT,
    }
    return {**result, **changes}


def deployment_response(deployment_id=DEPLOYMENT_ID, **changes):
    # https://vercel.com/docs/rest-api/deployments/get-a-deployment-by-id-or-url
    result = {
        "id": deployment_id,
        "url": DEPLOYMENT_HOST,
        "projectId": PROJECT_ID,
        "ownerId": TEAM_ID,
        "target": "production",
        "readyState": "READY",
        "gitSource": {"type": "github", "repoId": REPO_ID, "ref": "main", "sha": SHA},
        "meta": {"githubCommitSha": SHA, "githubRepoId": str(REPO_ID)},
    }
    return {**result, **changes}


def response(payload, status=200):
    return status, json.dumps(payload).encode("utf-8")


def observation_reads(alias=None, deployment=None):
    alias = alias_response() if alias is None else alias
    deployment = deployment_response() if deployment is None else deployment
    no_rolling = response({"rollingRelease": None})
    return [response(alias), no_rolling, response(deployment), no_rolling, response(alias)]


def rolling_response(state, **changes):
    # https://vercel.com/docs/rest-api/rolling-release/get-the-active-rolling-release-information-for-a-project
    rollout = {"state": state, "startedAt": UPDATED_AT, "updatedAt": UPDATED_AT + 1,
               "canaryDeployment": {"id": "dpl_Canary"}}
    return response({"rollingRelease": {**rollout, **changes}})


class ProductionReleaseTests(unittest.TestCase):
    def observer(self, **changes):
        args = {"token": TOKEN, "alias": ALIAS, "team_id": TEAM_ID, "project_id": PROJECT_ID,
                "repo_id": REPO_ID, "sha": SHA}
        return ProductionReleaseObserver(**{**args, **changes})

    def assert_api_reads(self, transport, paths):
        self.assertEqual(len(transport.call_args_list), len(paths))
        for called, expected_path in zip(transport.call_args_list, paths):
            host, path, headers, maximum = called.args
            endpoint = urlsplit(path)
            self.assertEqual(host, API)
            self.assertEqual((endpoint.scheme, endpoint.netloc, endpoint.fragment), ("", "", ""))
            self.assertEqual(endpoint.path, expected_path)
            expected_query = {"teamId": [TEAM_ID]}
            if expected_path.startswith("/v13/deployments/"):
                expected_query["withGitRepoInfo"] = ["true"]
            elif expected_path.startswith("/v4/aliases/"):
                expected_query["projectId"] = [PROJECT_ID]
            self.assertEqual(parse_qs(endpoint.query), expected_query)
            self.assertEqual(headers.get("Authorization"), "Bearer " + TOKEN)
            self.assertEqual(headers.get("Cache-Control"), "no-cache")
            self.assertNotIn(TOKEN, path)
            self.assertGreater(maximum, 0)
            self.assertLessEqual(maximum, 512_000)
            self.assertFalse(called.kwargs)

    def test_fristående_grind_kräver_klass_och_skuggläge(self):
        from scripts.projekt_releaseobservation import publik_grind
        for krav in ({}, {"skugglage": False}, {"projektklass": "prov"},
                     {"projektklass": "intakt", "skugglage": True}):
            with patch.dict(os.environ, {"ZEUS_K1_KRAV": json.dumps(krav)}, clear=True):
                with self.assertRaises(ValueError):
                    publik_grind(ALIAS)

    def test_publik_grind_stoppar_utan_playwright(self):
        from scripts.projekt_releaseobservation import publik_grind
        krav = {"projektklass": "prov", "skugglage": False}
        with tempfile.TemporaryDirectory() as katalog, patch.dict(
                os.environ, {"ZEUS_K1_KRAV": json.dumps(krav), "ZEUS_KVITTON": katalog}, clear=True
        ), patch.dict("sys.modules", {"playwright.sync_api": None}):
            resultat = publik_grind(ALIAS)
            self.assertIs(resultat["godkand"], False)
            self.assertEqual(resultat["fel"], ["Playwright kunde inte importeras"])
            self.assertFalse(resultat["byggd"])

    def test_documented_alias_and_git_source_bind_the_production_release(self):
        transport = Mock(side_effect=observation_reads())
        observer = self.observer(get=transport)
        release = observer.observe()
        self.assertEqual(release.alias, ALIAS)
        self.assertEqual(release.deployment_id, DEPLOYMENT_ID)
        self.assertEqual(release.deployment_url, "https://" + DEPLOYMENT_HOST)
        self.assertEqual((release.team_id, release.project_id, release.repo_id, release.sha),
                         (TEAM_ID, PROJECT_ID, str(REPO_ID), SHA))
        self.assertEqual((release.alias_id, release.alias_updated_at), (ALIAS_ID, UPDATED_AT))
        self.assertNotIn(TOKEN, repr(observer))
        self.assertNotIn(TOKEN, json.dumps(asdict(release)))
        with self.assertRaises(FrozenInstanceError):
            release.sha = "a" * 40
        self.assertIsNone(release.rolling_release_revision)
        self.assert_api_reads(transport, OBSERVATION_PATHS)

    def test_optional_alias_deployment_and_older_creation_timestamps_follow_documented_format(self):
        legacy = alias_response()
        legacy.pop("deployment")
        legacy.pop("updatedAt")
        iso_alias = {**legacy, "created": "2017-04-26T23:00:34.232Z"}
        iso_alias.pop("createdAt")
        git_source = {**deployment_response()["gitSource"], "repoId": str(REPO_ID)}
        for alias, expected_time in ((legacy, UPDATED_AT - 1000), (iso_alias, 1493247634232)):
            with self.subTest(alias=alias):
                deploy = deployment_response(gitSource=git_source, gitRepo={"type": "github", "repoId": REPO_ID},
                                             team={"id": TEAM_ID}, readySubstate="PROMOTED")
                observation = self.observer(get=Mock(side_effect=observation_reads(alias, deploy))).observe()
                self.assertEqual(observation.repo_id, str(REPO_ID))
                self.assertEqual(observation.alias_updated_at, expected_time)

    def test_alias_or_deployment_with_wrong_identity_or_state_is_rejected(self):
        good_source = deployment_response()["gitSource"]
        cases = {
            "alias names another host": (alias_response(alias="another.example.test"), deployment_response()),
            "alias belongs to another project": (alias_response(projectId="prj_Other"), deployment_response()),
            "alias forwards to a different host": (alias_response(redirect="https://another.example.test"), deployment_response()),
            "alias is deleted": (alias_response(deletedAt=UPDATED_AT), deployment_response()),
            "alias routes to multiple deployments": (alias_response(microfrontends={"defaultApp": {"projectId": PROJECT_ID}}),
                                                     deployment_response()),
            "nested deployment contradicts the alias": (alias_response(deployment={"id": "dpl_Other", "url": DEPLOYMENT_HOST}),
                                                          deployment_response()),
            "deployment lookup returns another id": (alias_response(), deployment_response(id="dpl_Other")),
            "deployment belongs to another project": (alias_response(), deployment_response(projectId="prj_Other")),
            "deployment belongs to another team": (alias_response(), deployment_response(ownerId="team_Other")),
            "deployment includes another team": (alias_response(), deployment_response(team={"id": "team_Other"})),
            "deployment is still building": (alias_response(), deployment_response(readyState="BUILDING")),
            "ready deployment is only staged": (alias_response(), deployment_response(readySubstate="STAGED")),
            "deployment is a preview": (alias_response(), deployment_response(target=None)),
            "deployment has the wrong git SHA": (alias_response(), deployment_response(gitSource={**good_source, "sha": "a" * 40})),
            "deployment came from another repository": (alias_response(), deployment_response(gitSource={**good_source, "repoId": REPO_ID + 1})),
            "deployment came from another provider": (alias_response(), deployment_response(gitSource={**good_source, "type": "gitlab"})),
            "deployment includes another repository": (alias_response(), deployment_response(gitRepo={"type": "github", "repoId": REPO_ID + 1})),
            "deployment only has caller metadata": (alias_response(), deployment_response(gitSource=None)),
            "deployment URL does not match the nested alias URL": (alias_response(), deployment_response(url="different-deploy.vercel.app")),
        }
        for case, (alias, deployment) in cases.items():
            with self.subTest(case=case):
                transport = Mock(side_effect=observation_reads(alias, deployment))
                with self.assertRaises(ProductionReleaseError) as rejected:
                    self.observer(get=transport).observe()
                self.assertTrue(rejected.exception.code)
                self.assertNotIn(TOKEN, str(rejected.exception))
                self.assertTrue(all(call.args[0] == API for call in transport.call_args_list))

    def test_each_inspection_is_bracketed_by_alias_reads(self):
        for later_alias in (alias_response("dpl_Other"), alias_response(updatedAt=UPDATED_AT + 1),
                            alias_response(uid="alias_New")):
            reads = observation_reads()
            reads[-1] = response(later_alias)
            transport = Mock(side_effect=reads)
            with self.subTest(later_alias=later_alias), self.assertRaises(ProductionReleaseError):
                self.observer(get=transport).observe()
            self.assert_api_reads(transport, OBSERVATION_PATHS)

    def test_same_release_is_read_afresh_after_the_product_test(self):
        aliases = iter(observation_reads() + observation_reads())
        sequence = []

        def get(host, path, headers, maximum):
            sequence.append(urlsplit(path).path)
            return next(aliases)

        def product_test(url):
            sequence.append(url)
            return True

        before = self.observer(get=get).observe()
        self.assertTrue(product_test(before.deployment_url))
        after = self.observer(get=get).recheck(before)
        self.assertEqual(after, before)
        self.assertEqual(sequence, OBSERVATION_PATHS + ["https://" + DEPLOYMENT_HOST] + OBSERVATION_PATHS)

    def test_cli_writes_before_observation_to_stdout_and_rechecks_it_from_file(self):
        from scripts import projekt_releaseobservation as cli

        transport = Mock(side_effect=observation_reads() + observation_reads())
        scope = ["--alias", ALIAS, "--team-id", TEAM_ID, "--project-id", PROJECT_ID,
                 "--repo-id", str(REPO_ID), "--git-sha", SHA]

        def observer(**args):
            return ProductionReleaseObserver(**args, get=transport)

        def invoke(*args):
            stdout = io.StringIO()
            with redirect_stdout(stdout):
                result = cli.main(list(args))
            self.assertEqual(result, 0, stdout.getvalue())
            self.assertNotIn(TOKEN, stdout.getvalue())
            return stdout.getvalue()

        with tempfile.TemporaryDirectory() as directory, patch.dict(os.environ, {"VERCEL_READ_TOKEN": TOKEN}, clear=True), \
                patch.object(cli, "ProductionReleaseObserver", side_effect=observer) as factories:
            stdout = invoke("before", *scope)
            saved = Path(directory) / "observation.json"
            saved.write_text(stdout, encoding="utf-8")
            before = json.loads(stdout)
            self.assertEqual(before["status"], "observed")
            product_test = Mock(return_value=True)
            self.assertEqual(transport.call_count, len(OBSERVATION_PATHS))
            self.assertTrue(product_test(before["observation"]["deployment_url"]))
            with patch.object(cli, "publik_grind", return_value={"godkand": True}) as grind:
                after = json.loads(invoke("after", *scope, "--before-file", str(saved)))
            grind.assert_called_once_with(ALIAS)
        product_test.assert_called_once_with("https://" + DEPLOYMENT_HOST)
        self.assertEqual(after["status"], "same_release")
        self.assertEqual(after["observation"], before["observation"])
        self.assertEqual(after["before_observed_at"], before["observed_at"])
        for output in (before, after):
            self.assertEqual(output["schema_version"], 1)
            self.assertIs(output["project_requirements_verified"], False)
            self.assertRegex(output["observed_at"], r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{6}Z$")
        self.assertEqual(factories.call_count, 2)
        self.assert_api_reads(transport, OBSERVATION_PATHS * 2)

    def test_cli_refuses_a_before_observation_with_a_future_time(self):
        from scripts import projekt_releaseobservation as cli

        before = self.observer(get=Mock(side_effect=observation_reads())).observe()
        transport = Mock(side_effect=observation_reads())
        document = {"schema_version": 1, "status": "observed", "project_requirements_verified": False,
                    "observation": asdict(before), "observed_at": "9999-12-31T23:59:59.999999Z"}
        scope = ["--alias", ALIAS, "--team-id", TEAM_ID, "--project-id", PROJECT_ID,
                 "--repo-id", str(REPO_ID), "--git-sha", SHA]
        stdout = io.StringIO()
        with tempfile.TemporaryDirectory() as directory, patch.dict(os.environ, {"VERCEL_READ_TOKEN": TOKEN}, clear=True), \
                patch.object(cli, "ProductionReleaseObserver", side_effect=lambda **args: ProductionReleaseObserver(**args, get=transport)), \
                redirect_stdout(stdout):
            saved = Path(directory) / "observation.json"
            saved.write_text(json.dumps(document), encoding="utf-8")
            result = cli.main(["after", *scope, "--before-file", str(saved)])
        self.assertEqual(result, 1, stdout.getvalue())
        outcome = json.loads(stdout.getvalue())
        self.assertEqual((outcome["status"], outcome["code"]), ("inconclusive", "invalid_observation_order"))
        self.assertIs(outcome["project_requirements_verified"], False)
        self.assertNotIn(TOKEN, stdout.getvalue())

    def test_redeployment_of_even_the_same_commit_during_the_product_test_is_rejected(self):
        before = self.observer(get=Mock(side_effect=observation_reads())).observe()
        other_id = "dpl_Redeployed"
        other_host = "product-release-43-example.vercel.app"
        after_alias = alias_response(other_id, deployment={"id": other_id, "url": other_host}, updatedAt=UPDATED_AT + 1)
        transport = Mock(side_effect=[response(after_alias)])
        with self.assertRaises(ProductionReleaseError) as rejected:
            self.observer(get=transport).recheck(before)
        self.assertEqual(rejected.exception.code, "alias_changed")
        self.assert_api_reads(transport, [ALIAS_PATH])

    def test_api_identifiers_cannot_select_another_endpoint(self):
        transport = Mock(side_effect=[response(alias_response(deploymentId="dpl_Elsewhere/../../v10/projects"))])
        with self.assertRaises(ProductionReleaseError) as rejected:
            self.observer(get=transport).observe()
        self.assertEqual(rejected.exception.code, "invalid_alias")
        self.assert_api_reads(transport, [ALIAS_PATH])

    def test_recheck_refuses_observation_from_another_scope_before_using_token(self):
        before = self.observer(get=Mock(side_effect=observation_reads())).observe()
        transport = Mock()
        observer = self.observer(get=transport)
        for field in ("alias", "team_id", "project_id", "repo_id", "sha"):
            with self.subTest(field=field), self.assertRaises(ProductionReleaseError) as rejected:
                observer.recheck(replace(before, **{field: "foreign-value"}))
            self.assertEqual(rejected.exception.code, "invalid_observation")
        transport.assert_not_called()

    def test_active_rolling_release_overrides_a_valid_alias_and_promoted_deployment(self):
        for index in (1, 3):
            with self.subTest(index=index):
                reads = observation_reads(deployment=deployment_response(readySubstate="PROMOTED"))
                reads[index] = rolling_response("ACTIVE", updatedAt=UPDATED_AT + 100)
                transport = Mock(side_effect=reads)
                with self.assertRaises(ProductionReleaseError) as rejected:
                    self.observer(get=transport).observe()
                self.assertEqual(rejected.exception.code, "rolling_release_active")
                self.assert_api_reads(transport, OBSERVATION_PATHS[:index + 1])

    def test_no_active_rolling_release_accepts_documented_terminal_states(self):
        for state in ("ABORTED", "COMPLETE"):
            with self.subTest(state=state):
                reads = observation_reads()
                reads[1] = reads[3] = rolling_response(state)
                transport = Mock(side_effect=reads)
                observed = self.observer(get=transport).observe()
                self.assertEqual(observed.rolling_release_revision, f"{state}:{UPDATED_AT}:{UPDATED_AT + 1}")
                self.assert_api_reads(transport, OBSERVATION_PATHS)

    def test_rolling_release_change_invalidates_the_observation_even_without_active_state(self):
        reads = observation_reads()
        reads[3] = rolling_response("COMPLETE")
        transport = Mock(side_effect=reads)
        with self.assertRaises(ProductionReleaseError) as rejected:
            self.observer(get=transport).observe()
        self.assertEqual(rejected.exception.code, "rolling_release_changed")

        before = self.observer(get=Mock(side_effect=observation_reads())).observe()
        reads[1] = reads[3]
        transport = Mock(side_effect=reads)
        with self.assertRaises(ProductionReleaseError) as rejected_after:
            self.observer(get=transport).recheck(before)
        self.assertEqual(rejected_after.exception.code, "rolling_release_changed")

    def test_missing_denied_or_malformed_rolling_release_lookup_fails_closed(self):
        cases = (
            (response({"error": {"code": "not_found"}}, 404), "rolling_release_unavailable"),
            (response({"error": {"code": "forbidden"}}, 403), "provider_denied"),
            (response({"error": {"code": "ratelimited"}}, 429), "provider_failed"),
            (response({}), "invalid_rolling_release"),
            (rolling_response("UNRECOGNIZED"), "invalid_rolling_release"),
            (rolling_response("ABORTED", startedAt="unusable"), "invalid_rolling_release"),
        )
        for reply, code in cases:
            with self.subTest(code=code, reply=reply):
                transport = Mock(side_effect=[response(alias_response()), reply])
                with self.assertRaises(ProductionReleaseError) as rejected:
                    self.observer(get=transport).observe()
                self.assertEqual(rejected.exception.code, code)
                self.assert_api_reads(transport, [ALIAS_PATH, ROLLING_PATH])

    def test_permission_denied_at_any_read_is_inconclusive_and_error_is_sanitized(self):
        marker = "untrusted-response-private-marker"
        for status in (401, 403, 404):
            reads = observation_reads()
            for index in range(len(reads)):
                prefix = reads[:index]
                with self.subTest(status=status, endpoint=len(prefix)):
                    transport = Mock(side_effect=prefix + [response({"error": {"message": marker + TOKEN}}, status)])
                    with self.assertRaises(ProductionReleaseError) as denied:
                        self.observer(get=transport).observe()
                    self.assertEqual(transport.call_count, len(prefix) + 1)
                    error_text = "".join(traceback.format_exception(denied.exception))
                    self.assertNotIn(marker, error_text)
                    self.assertNotIn(TOKEN, error_text)

    def test_transport_exception_is_sanitized_without_retry(self):
        transport = Mock(side_effect=RuntimeError("untrusted-transport-marker " + TOKEN))
        with self.assertRaises(ProductionReleaseError) as rejected:
            self.observer(get=transport).observe()
        self.assertEqual(rejected.exception.code, "provider_failed")
        self.assertNotIn("untrusted-transport-marker", "".join(traceback.format_exception(rejected.exception)))
        transport.assert_called_once()

    def test_successful_default_transport_makes_only_get_requests_to_vercel(self):
        connection = Mock()
        replies = []
        for status, body in observation_reads():
            reply = Mock(status=status)
            reply.getheader.side_effect = lambda name, default=None: default
            reply.read1.side_effect = [body, b""]
            replies.append(reply)
        connection.getresponse.side_effect = replies
        with patch("cloud.preview_http.public_addresses", return_value=["1.1.1.1"]) as dns, \
                patch("cloud.preview_http._PinnedTLS", return_value=connection) as tls:
            self.observer().observe()
        count = len(OBSERVATION_PATHS)
        self.assertEqual([call.args for call in dns.call_args_list], [(API,)] * count)
        self.assertEqual([call.args for call in tls.call_args_list], [(API, "1.1.1.1")] * count)
        self.assertEqual([call.args[0] for call in connection.request.call_args_list], ["GET"] * count)
        for call in connection.request.call_args_list:
            self.assertIsNone(call.kwargs["body"])
            self.assertEqual(call.kwargs["headers"]["Authorization"], "Bearer " + TOKEN)
        self.assertEqual(connection.close.call_count, count)

    def test_noncanonical_authority_and_path_input_is_rejected_without_transport(self):
        transport = Mock()
        for alias in ("https://product.example.test", "product.example.test:443", "evil@product.example.test",
                      "product.example.test/other", "product.example.test?query", "127.0.0.1", "prøduct.example.test"):
            with self.subTest(alias=alias), self.assertRaises(ProductionReleaseError) as rejected:
                self.observer(alias=alias, get=transport)
            self.assertEqual(rejected.exception.code, "invalid_config")
        transport.assert_not_called()

    def test_default_transport_uses_get_on_vercel_and_never_follows_a_redirect(self):
        response_mock = Mock(status=302)
        response_mock.getheader.side_effect = lambda name, default=None: {
            "Location": "https://credential-receiver.invalid/",
        }.get(name, default)
        response_mock.read1.return_value = b""
        connection = Mock()
        connection.getresponse.return_value = response_mock
        with patch("cloud.preview_http.public_addresses", return_value=["1.1.1.1"]) as dns, \
                patch("cloud.preview_http._PinnedTLS", return_value=connection) as tls:
            with self.assertRaises(ProductionReleaseError):
                self.observer().observe()
        dns.assert_called_once_with(API)
        tls.assert_called_once_with(API, "1.1.1.1")
        connection.request.assert_called_once()
        method, path = connection.request.call_args.args
        self.assertEqual((method, urlsplit(path).path), ("GET", ALIAS_PATH))
        self.assertIsNone(connection.request.call_args.kwargs["body"])
        self.assertEqual(connection.request.call_args.kwargs["headers"]["Authorization"], "Bearer " + TOKEN)
        connection.close.assert_called_once()


if __name__ == "__main__":
    unittest.main()
