"""Isolated native beacon and independent receiver checks for K4."""
import importlib.util
import json
import os
from pathlib import Path
import shutil
import unittest
from types import SimpleNamespace
from unittest.mock import Mock
from uuid import uuid4

from cloud import elpriskollen_receipt as receipt


DEPLOY = "https://elpriskollen-fixed-release-123.vercel.app"
BROWSER = shutil.which("chromium") or shutil.which("google-chrome")


class Receiver(unittest.TestCase):
    def setUp(self):
        self.token = {"p_arende": str(uuid4()), "p_lease": str(uuid4())}
        self.id = str(uuid4())
        scope = {"deployment_url": DEPLOY, "deployment_id": "dpl_Release", "alias": "test.vercel.app",
                 "team_id": "team_Product", "project_id": "prj_Product", "repo_id": "1", "sha": "a" * 40}
        self.observed = SimpleNamespace(**scope)
        self.report = {"code": "mottagarkvitto_saknas", "bindning": {},
                       "release": scope | {"before_at": "2026-12-01T10:00:00Z",
                                           "after_at": "2026-12-01T10:01:00Z"},
                       "fynd": [{"id": f"K{i}", "status": "pass" if i != 4 else "unknown", "detail": "Prov"}
                                for i in range(1, 6)]}
        self.observer = Mock()
        self.observer.observe.return_value = self.observed
        self.observer.recheck.return_value = self.observed
        self.browser = Mock(return_value=True)
        self.now = lambda: "2026-12-01T10:01:10Z"

    def check(self, results):
        rpc = Mock(side_effect=results)
        result = receipt.verify_receiver(self.report, self.observed, self.token, rpc,
                                         self.browser, self.observer, self.now)
        return result, rpc

    def test_sent_native_event_and_separate_current_receipt(self):
        out, rpc = self.check([{"code": "armed", "kvitto_id": self.id},
                               {"code": "received", "kvitto_id": self.id}])
        self.assertEqual(out["code"], "produktprov_klart")
        self.assertEqual(out["kvitto_id"], self.id)
        self.assertEqual(out["fynd"][3]["status"], "pass")
        marker = self.browser.call_args.args[1]
        self.assertRegex(marker, receipt.MARKER)
        self.assertNotIn(marker, json.dumps(out))
        self.assertEqual(rpc.call_args_list[0].args[1]["p_markor"], marker)
        self.assertEqual(rpc.call_args_list[1].args[1]["p_release"]["after_at"], self.now())

    def test_sent_ack_missing_or_older_row_is_unknown(self):
        for result in ({"code": "inconclusive"}, {"code": "received", "kvitto_id": str(uuid4())}):
            with self.subTest(result=result):
                out, _ = self.check([{"code": "armed", "kvitto_id": self.id}, result])
                self.assertIs(out, self.report)

    def test_release_change_never_reaches_receiver_read(self):
        self.observer.recheck.return_value = object()
        out, rpc = self.check([{"code": "armed", "kvitto_id": self.id}])
        self.assertIs(out, self.report)
        self.assertEqual(rpc.call_count, 1)

    def test_wrong_release_before_probe_never_arms(self):
        self.observer.observe.return_value = object()
        out, rpc = self.check([])
        self.assertIs(out, self.report)
        rpc.assert_not_called()
        self.browser.assert_not_called()

    def test_lost_work_from_browser_is_not_reported(self):
        self.browser.return_value = None
        out, rpc = self.check([{"code": "armed", "kvitto_id": self.id}])
        self.assertIsNone(out)
        self.assertEqual(rpc.call_count, 1)


@unittest.skipUnless(
    os.environ.get("ZEUS_KRAV_WEBBLASARE") == "1" or (importlib.util.find_spec("playwright") and BROWSER),
    "Chromium and Playwright required",
)
class NativeBeacon(unittest.TestCase):
    def test_template_sends_generated_marker_without_passive_leak(self):
        self.assertIsNotNone(BROWSER, "Chromium krävs i det ordinarie klientprovet")
        self.assertIsNotNone(importlib.util.find_spec("playwright"))
        marker = receipt.new_marker(uuid4())
        tracker = (Path(__file__).resolve().parents[1] / "projektmall" / "zeus-besok.js").read_bytes()
        script = f'<script src="/zeus-besok.js" data-projekt="elpriskollen" data-url="{receipt.ENDPOINT}"></script>'
        asset = """<img id="spare"><script>
          const marker = new URLSearchParams(location.search).get("utm_content");
          document.getElementById("spare").src = "/samma-origin.png?hint=" + encodeURIComponent(marker);
        </script>"""
        for count, tracking_asset in ((1, ""), (2, ""), (1, asset)):
            with self.subTest(count=count, tracking_asset=bool(tracking_asset)):
                paths, received = [], []

                def get(_host, path, _headers, _limit):
                    paths.append(path)
                    if path == "/":
                        return 200, ("<html><body>" + script * count + tracking_asset + "</body></html>").encode(), {
                            "content-type": "text/html",
                        }, False
                    if path == "/zeus-besok.js":
                        return 200, tracker, {"content-type": "text/javascript"}, False
                    return 404, b"", {}, False

                def forward(current_origin, body):
                    received.append((current_origin, json.loads(body)))
                    return True

                def launch(pw):
                    # Only the repository's own fixture is rendered in this test.
                    return pw.chromium.launch(executable_path=BROWSER, chromium_sandbox=False,
                                              args=["--host-resolver-rules=MAP * ~NOTFOUND"])

                self.assertEqual(receipt.probe_native_beacon(DEPLOY, marker, get=get, forward=forward,
                                                            launch=launch), count == 1 and not tracking_asset)
                self.assertEqual(len(received), 1)
                self.assertEqual(received[0][0], DEPLOY)
                self.assertEqual(received[0][1]["utm"], {"source": receipt.SOURCE, "content": marker})
                self.assertNotIn(marker, "\n".join(paths))
