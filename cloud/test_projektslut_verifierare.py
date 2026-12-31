"""Worker behavior at the lease, subprocess and save boundaries."""
import json
from pathlib import Path
import subprocess
from unittest import TestCase
from unittest.mock import Mock, patch

from scripts import projektslut_verifierare as worker


class WorkerTests(TestCase):
    def setUp(self):
        self.project = worker.projektslut_prov.PROJECT_ID
        self.case = {
            "code": "claimed", "project_id": self.project,
            "arende_id": "00000000-0000-4000-8000-000000000001",
            "lease": "00000000-0000-4000-8000-000000000002",
            "signatur": "case-signature", "team_id": "team_fixture", "underlag": {"projekt_id": self.project},
        }
        self.token = {"p_arende": self.case["arende_id"], "p_lease": self.case["lease"]}
        self.report = {"code": "release_fore_okand", "fynd": [], "release": None,
                       "bindning": None, "nasta": "Läs aktuell release igen."}

    def test_projektslutet_provar_med_projektets_egna_erbjudanden(self):
        import sys
        client = Mock()
        client.rpc.return_value.execute.return_value.data = {"projekt": self.project, "projektklass": "intakt"}
        urval = client.table.return_value.select.return_value.eq
        urval.return_value.execute.return_value.data = [{"betallank": "https://buy.stripe.com/egen", "pris_sek": 7.0}]
        with patch.dict(sys.modules, {"supabase": Mock(create_client=Mock(return_value=client))}), \
                patch.dict("os.environ", {"SUPABASE_URL": "x", "SUPABASE_SERVICE_ROLE_KEY": "x"}), \
                patch.object(worker, "once") as once, patch.object(worker, "execute") as execute, patch("builtins.print"):
            once.side_effect = lambda *a, probe: (probe(self.case, a[1], "t", lambda: True), {"code": "idle"})[1]
            self.assertEqual(worker.main(["--projekt", self.project, "--checkout", "/checkout"]), 0)
        client.table.assert_called_once_with("zeus_projekt_erbjudanden")
        urval.assert_called_once_with("project_id", self.project)
        self.assertEqual(execute.call_args.kwargs["projektkrav"]["egna_betallankar"], ["https://buy.stripe.com/egen"])
        self.assertEqual(execute.call_args.kwargs["projektkrav"]["egna_priser"], ["7.0"])

    def run_once(self, rpc, probe):
        return worker.once(self.project, Path("/checkout"), "team_fixture", rpc, probe=probe)

    def test_idle_busy_and_unsupported_do_not_start_probe(self):
        probe = Mock()
        rpc = Mock()
        for code in ("idle", "busy"):
            rpc.return_value = {"code": code}
            self.assertEqual(self.run_once(rpc, probe), {"code": code})
            last_rpc = worker.WAKE_RECEIVER if code == "busy" else worker.GET
            rpc.assert_called_with(last_rpc, {"p_projekt": self.project})
        rpc.reset_mock()
        result = worker.once("other", Path("/unused"), "team_fixture", rpc, probe=probe)
        self.assertEqual(result["code"], "projektadapter_saknas")
        rpc.assert_not_called()
        probe.assert_not_called()

    def test_receiver_retry_uses_the_existing_claim_after_the_bound_wake(self):
        rpc = Mock(side_effect=[{"code": "busy"}, {"code": "reopened"}, self.case,
                                {"code": "renewed"}, {"code": "recorded"}])
        result = self.run_once(rpc, Mock(return_value=self.report))
        self.assertEqual(result["code"], "recorded")
        self.assertEqual([x.args[0] for x in rpc.call_args_list],
                         [worker.GET, worker.WAKE_RECEIVER, worker.GET, worker.RENEW, worker.REPORT])

    def test_team_comes_from_registration_and_operator_mismatch_is_actionable(self):
        for requested_team, expected in ((None, "release_fore_okand"), ("team_other", "vercel_team_saknas")):
            rpc = Mock(side_effect=[self.case, {"code": "renewed"}, {"code": "recorded"}])
            probe = Mock(return_value=self.report)
            result = worker.once(self.project, Path("/checkout"), requested_team, rpc, probe=probe)
            self.assertEqual(result["utfall"], expected)
            if requested_team is None:
                self.assertEqual(probe.call_args.args[2], self.case["team_id"])
            else:
                probe.assert_not_called()

    def test_foreign_claim_never_reaches_probe_or_renew(self):
        probe = Mock()
        rpc = Mock(return_value=self.case | {"project_id": "other"})
        with self.assertRaises(ValueError):
            self.run_once(rpc, probe)
        self.assertEqual(rpc.call_count, 1)
        probe.assert_not_called()

    def test_lost_lease_before_and_during_probe_drops_output(self):
        probe = Mock()
        rpc = Mock(side_effect=[self.case, {"code": "lost"}])
        self.assertEqual(self.run_once(rpc, probe), {"code": "lost"})
        probe.assert_not_called()
        def lose_during_probe(case, checkout, team, renew):
            self.assertFalse(renew())
            return None
        rpc = Mock(side_effect=[self.case, {"code": "renewed"}, {"code": "lost"}])
        self.assertEqual(self.run_once(rpc, lose_during_probe), {"code": "lost"})
        self.assertEqual([x.args[0] for x in rpc.call_args_list], [worker.GET, worker.RENEW, worker.RENEW])

    def test_lost_transport_reply_retries_the_identical_report(self):
        rpc = Mock(side_effect=[self.case, {"code": "renewed"}, ConnectionError(), {"code": "already_recorded"}])
        result = self.run_once(rpc, Mock(return_value=self.report))
        self.assertEqual(result["code"], "already_recorded")
        self.assertEqual(result["utfall"], "release_fore_okand")
        self.assertEqual(rpc.call_args_list[-1], rpc.call_args_list[-2])
        self.assertEqual(rpc.call_args.args, (worker.REPORT, self.token | {"p_rapport": self.report}))

    def test_failed_probe_is_a_technical_outcome_and_never_approved(self):
        rpc = Mock(side_effect=[self.case, {"code": "renewed"}, {"code": "recorded"}])
        result = self.run_once(rpc, Mock(side_effect=ValueError("incomplete result")))
        saved = rpc.call_args.args[1]["p_rapport"]
        self.assertEqual(result["utfall"], "provkorning_ofullstandig")
        self.assertEqual(saved["fynd"], [])
        self.assertIsNone(saved["release"])

    def test_subtree_has_no_database_key_and_is_terminated_after_losing_lease(self):
        process = Mock(pid=1234)
        process.wait.side_effect = subprocess.TimeoutExpired("probe", 45)
        process.poll.return_value = None
        containers = []
        def launch(*args, **kwargs):
            self.assertNotIn("SUPABASE_SERVICE_ROLE_KEY", kwargs["env"])
            self.assertNotIn("GITHUB_TOKEN", kwargs["env"])
            containers.append(kwargs["env"][worker.PROBE_CONTAINER])
            self.assertTrue(kwargs["start_new_session"])
            self.assertEqual(json.load(kwargs["stdin"])["signatur"], self.case["signatur"])
            return process
        with patch.dict("os.environ", {"SUPABASE_SERVICE_ROLE_KEY": "fixture",
                                       "GITHUB_TOKEN": "fixture", "VERCEL_READ_TOKEN": "fixture"}, clear=True):
            with patch.object(worker.subprocess, "Popen", side_effect=launch):
                with patch.object(worker, "_stop") as stop, patch.object(worker, "remove_container") as cleanup:
                    self.assertIsNone(worker.execute(self.case, Path("checkout"), "team_fixture", lambda: False))
                    stop.assert_called_once_with(process)
                    cleanup.assert_called_once()
                    self.assertEqual(cleanup.call_args.args, (containers[0],))
                    cleanup_env = cleanup.call_args.kwargs["run"].keywords["env"]
                    self.assertNotIn("SUPABASE_SERVICE_ROLE_KEY", cleanup_env)
                    self.assertNotIn("VERCEL_READ_TOKEN", cleanup_env)
