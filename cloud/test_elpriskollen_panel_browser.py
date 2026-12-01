"""Public-byte capture contract and synthetic, network-intercepted Chromium evidence."""
import json
from pathlib import Path
import shutil
import tempfile
import unittest
from unittest.mock import patch

from cloud import elpriskollen_panel_browser as panel
from cloud.test_elpriskollen_browser import HTML

try:
    from playwright.sync_api import sync_playwright
except ImportError:
    sync_playwright = None


def source(responses, calls):
    def get(host, path, headers, maximum):
        if host != panel.HOST or headers or maximum != panel.MAX_BODY:
            raise AssertionError("Unexpected capture request")
        calls.append(path)
        status, content, mime = responses[path]
        return status, content, {"content-type": mime}, False
    return get


def case(name="villa", **changes):
    return {"id": name, "area": "SE4", "mobile": False, "mode": "prices", "reload": False, **changes}


class CaptureTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)

    def test_reads_only_same_origin_static_gets_and_revalidates_bodies(self):
        html = (b'<link rel="stylesheet" href="/assets/site.css"><script src="/app.js"></script>'
                b'<a href="/logout">X</a><script src="https://elsewhere.invalid/ext.js"></script>'
                b'<img src="/private?account=someone"><img src="/.env.js">')
        responses = {
            "/": (200, html, "text/html;charset=utf-8"),
            "/app.js": (200, b'import "./helper.js";', "application/javascript"),
            "/helper.js": (200, b"export const n = 1", "application/javascript"),
            "/assets/site.css": (200, b"body{background:url(img.png)}", "text/css"),
            "/assets/img.png": (200, b"fixture", "image/png"),
        }
        calls = []
        first = panel.collect(self.root / "one", get=source(responses, calls))
        self.assertEqual(first["status"], "available")
        self.assertEqual(first["source_kind"], "synthetic_fixture")
        self.assertCountEqual(calls, list(responses) * 2)
        second = panel.collect(self.root / "two", get=source(responses, []))
        self.assertEqual(first["snapshot_sha256"], second["snapshot_sha256"])
        self.assertEqual(set(panel.load_snapshot(self.root / "one")[1]), set(responses))
        (self.root / "one" / "cas" / first["assets"]["/app.js"]["sha256"]).write_bytes(b"modified")
        with self.assertRaises(ValueError):
            panel.replay(self.root / "one", [case()], self.root / "output")

    def test_http_and_changed_content_record_incomplete_without_browser(self):
        missing = panel.collect(self.root / "404", get=source({"/": (404, b"missing", "text/html")}, []))
        self.assertEqual((missing["status"], missing["http_status"], missing["reason"]), ("unavailable", 404, "http_unavailable"))
        never = lambda _: self.fail("An unavailable capture must not launch Chromium")
        result = panel.replay(self.root / "404", [case()], self.root / "out", launch=never)
        self.assertEqual(result["status"], "incomplete")
        self.assertIsNone(result["participants"][0]["observation"])

        counter = iter((b"one", b"two"))
        changed = panel.collect(self.root / "unstable", get=lambda *_: (200, next(counter), {"content-type": "text/html"}, False))
        self.assertEqual(changed["reason"], "resources_changed_during_collection")

    def test_credentials_and_output_reuse_stay_closed(self):
        blocked = panel.collect(self.root / "cookie", get=lambda *_: (200, b"data", {"content-type": "text/html"}, True))
        self.assertEqual(blocked["reason"], "cookie_dependent_response")
        with self.assertRaisesRegex(ValueError, "empty"):
            panel.collect(self.root / "cookie", get=lambda *_: self.fail("No network call expected"))
        for cases in ([], [case(), case()], [case("../escape")], [case(area="ZZ")], [case(mobile="true")]):
            with self.subTest(cases=cases), self.assertRaises(ValueError):
                panel.validate_scenarios(cases)

    def test_namespace_and_fixture_launch_limits(self):
        directory = self.root / "capture"
        manifest = panel.collect(directory, get=source({"/": (200, HTML.encode(), "text/html")}, []))
        # Unit-test the public-runner boundary using authored bytes only.
        manifest["source_kind"] = "public_alias_http"
        manifest["snapshot_sha256"] = panel.snapshot_fingerprint(manifest)
        manifest.pop("manifest_sha256")
        manifest["manifest_sha256"] = panel.digest(panel.encode(manifest))
        panel.write_json(directory / "manifest.json", manifest)
        never = lambda _: self.fail("Should reject before launching")
        self.assertEqual(panel.replay(directory, [case()], self.root / "custom", launch=never)["reason"],
                         "custom_launch_for_fixture_only")
        with patch.object(panel.socket, "if_nameindex", return_value=[(1, "lo"), (2, "eth0")]):
            self.assertEqual(panel.replay(directory, [case()], self.root / "networked")["reason"],
                             "offline_network_namespace_required")


@unittest.skipUnless(sync_playwright and shutil.which("chromium"), "Chromium and Playwright required")
class PanelBrowserTest(unittest.TestCase):
    def run_fixture(self, directory, html, cases):
        capture = directory / "snapshot"
        output = directory / "evidence"
        calls = []
        panel.collect(capture, get=source({"/": (200, html.encode(), "text/html; charset=utf-8")}, calls))
        def local_browser(pw):
            return pw.chromium.launch(executable_path=shutil.which("chromium"), env={"LANG": "sv_SE.UTF-8"},
                                      args=["--host-resolver-rules=MAP * ~NOTFOUND"])
        result = panel.replay(capture, cases, output, launch=local_browser)
        self.assertEqual(calls, ["/", "/"])
        self.assertEqual(json.loads((output / "report.json").read_text(encoding="utf-8")), result)
        return result

    def test_independent_mobile_return_and_error_are_observed(self):
        with tempfile.TemporaryDirectory() as work:
            root = Path(work)
            result = self.run_fixture(root, HTML, [case("return", mobile=True, reload=True),
                                                   case("failure", area="SE1", mode="network")])
            self.assertEqual(result["source_kind"], "synthetic_fixture")
            self.assertEqual(result["status"], "observed", result["participants"])
            returning, failure = [item["observation"] for item in result["participants"]]
            self.assertEqual((returning["selected_area"], returning["area_after_reload"]), ("SE4", "SE4"))
            self.assertTrue(returning["reloaded"])
            table = returning["frames"][-1]["rendered"]
            self.assertIs(table["unit_visible"], True)
            self.assertEqual(table["window_evidence_method"], "table_row_markings")
            self.assertIs(table["window_marking_visible"], True)
            self.assertEqual(returning["network"]["beacons_blocked"], 2)
            self.assertEqual(failure["network"]["unexpected_blocked"], 0)
            self.assertIn("Kunde inte", failure["frames"][-1]["text"])
            self.assertEqual(len(failure["frames"]), 2)
            for frame in returning["frames"] + failure["frames"]:
                self.assertIn("combobox", frame["aria"])
                image = (root / "evidence" / frame["screenshot"]).read_bytes()
                self.assertTrue(image.startswith(b"\x89PNG"))
                self.assertEqual(panel.digest(image), frame["screenshot_sha256"])

    def test_published_list_reads_visible_own_day_and_explicit_three_hour_interval(self):
        html = """<section id="dagar"><section class="dag"><h2>I dag</h2>
        <p class="sammanfattning">Snitt 20 öre/kWh. Billigast tre timmar i rad: 17:00–20:00 (19 öre).</p>
        <ol class="timmar"><li><span class="kl">18:00</span><span class="ore">19 öre</span></li></ol></section>
        <section class="dag"><h2>I morgon</h2><p class="tom">Morgondagens priser kommer efter kl. 13.</p></section></section>"""
        with sync_playwright() as pw:
            browser = pw.chromium.launch(executable_path=shutil.which("chromium"))
            page = browser.new_page()
            page.set_content(html)
            view = panel.published_list(page)
            self.assertEqual(view["price_at_18"], 19.0)
            self.assertEqual(view["window_hours"], [17, 18, 19])
            self.assertEqual(view["window_evidence_method"], "visible_day_summary")
            self.assertIsNone(view["window_marking_visible"])
            self.assertEqual(view["tomorrow_hours"], 0)
            self.assertIn("13", view["tomorrow_notice"])
            page.locator(".sammanfattning").evaluate("e => e.style.opacity = '0'")
            self.assertEqual(panel.published_list(page)["window_hours"], [])
            page.locator(".ore").evaluate("e => e.style.visibility = 'hidden'")
            self.assertIsNone(panel.published_list(page))
            browser.close()

    def test_foreign_requests_and_writes_never_leave_the_fixture(self):
        html = HTML + """<script>fetch('https://foreign.invalid/visit',{method:'POST',body:'synthetic'}).catch(()=>{});
            const socket=new WebSocket('wss://foreign.invalid/events');socket.onerror=()=>{};</script>"""
        with tempfile.TemporaryDirectory() as work:
            result = self.run_fixture(Path(work), html, [case()])
            participant = result["participants"][0]
            self.assertEqual(participant["status"], "incomplete")
            self.assertGreaterEqual(participant["observation"]["network"]["unexpected_blocked"], 2)
            self.assertGreaterEqual(participant["observation"]["network"]["beacons_blocked"], 1)


if __name__ == "__main__":
    unittest.main()

