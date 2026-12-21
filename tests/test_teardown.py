"""Teardown-verktyget (scripts/teardown.py): gränser, form utan värden och uppdateringstakt.

Reglerna provas utan nät. Om Chromium finns körs dessutom en hel teardown mot en lokal
server: skärmbilder i båda vyerna, anrop utan frågevärden och en ändring mellan rundor.
"""
import functools
import http.server
import json
import tempfile
import threading
import time
import unittest
from pathlib import Path

from scripts import teardown as t


class Grans(unittest.TestCase):
    def test_bara_publik_https(self):
        self.assertEqual(t.validera_url("https://example.se/pris?x=1"), "https://example.se/pris?x=1")
        for fel in ("http://example.se", "https://user:pw@example.se", "https://localhost/",
                    "https://127.0.0.1/", "https://[::1]/", "https://10.0.0.5/", "https://intranat/",
                    "https://example.se:8443/", "ftp://example.se", "https://tjanst.internal/",
                    "javascript:alert(1)", "https://127.1/", "https://0x7f.0.0.1/", "https://2130706433/",
                    "https://10.0.0.5.nip.io/", "https://127.0.0.1./", "https://localhost./",
                    "https://foo.internal./", "https://1.2.3.4.nip.io./", "https://metadata.google.internal./"):
            with self.assertRaises(t.Avbrott, msg=fel) as ctx:
                t.validera_url(fel)
            self.assertEqual(ctx.exception.kod, 2)

    def test_hex_bokstaver_i_namn_ar_ok(self):
        self.assertEqual(t.validera_url("https://cafe.be/"), "https://cafe.be/")

    def test_robots_som_inte_gar_att_lasa(self):
        import urllib.error

        def svar(kod):
            def oppna(*a, **k):
                if kod is None:
                    raise urllib.error.URLError("nätet nere")
                raise urllib.error.HTTPError("u", kod, "x", {}, None)
            return oppna
        self.assertEqual(t.hamta_robots("https://example.se/", oppna=svar(404)), "")
        for kod in (401, 403, 500, 503, None):
            with self.assertRaises(t.Avbrott, msg=kod) as ctx:
                t.hamta_robots("https://example.se/", oppna=svar(kod))
            self.assertEqual(ctx.exception.kod, 3)

    def test_robots_omdirigering_provas(self):
        from urllib.request import Request
        h = t.SakerOmdirigering()
        req = Request("https://example.se/robots.txt")
        for mal in ("http://169.254.169.254/latest", "https://localhost/robots.txt", "https://10.0.0.1/"):
            with self.assertRaises(t.Avbrott, msg=mal) as ctx:
                h.redirect_request(req, None, 302, "Found", {}, mal)
            self.assertEqual(ctx.exception.kod, 3)
        self.assertEqual(h.redirect_request(req, None, 302, "Found", {}, "https://www.example.se/robots.txt").full_url,
                         "https://www.example.se/robots.txt")

    def test_standardvagen_anvander_saker_omdirigering(self):
        from unittest.mock import MagicMock, patch
        opener = MagicMock()
        opener.open.return_value.__enter__.return_value.read.return_value = b"User-agent: *"
        with patch.object(t, "build_opener", return_value=opener) as bygg:
            self.assertEqual(t.hamta_robots("https://example.se/"), "User-agent: *")
        self.assertEqual(len(bygg.call_args.args), 1)
        self.assertIsInstance(bygg.call_args.args[0], t.SakerOmdirigering)

    def test_robots(self):
        url = "https://example.se/elpris"
        self.assertTrue(t.robots_tillater(url, ""))
        self.assertTrue(t.robots_tillater(url, "User-agent: *\nDisallow: /konto"))
        self.assertFalse(t.robots_tillater(url, "User-agent: *\nDisallow: /"))
        self.assertFalse(t.robots_tillater(url, "User-agent: ZeusTeardown\nDisallow: /elpris"))

    def test_villkor_maste_intygas(self):
        self.assertEqual(t.main(["--url", "https://example.se", "--out", "x"]), 2)

    def test_rundor_och_takt_har_tak(self):
        bas = ["--url", "https://example.se", "--out", "x", "--villkor-granskade"]
        self.assertEqual(t.main(bas + ["--rundor", "5"]), 2)
        self.assertEqual(t.main(bas + ["--rundor", "2", "--mellan-min", "1"]), 2)
        self.assertEqual(t.main(bas + ["--rundor", "0"]), 2)


class Form(unittest.TestCase):
    def test_frageparametrar_utan_varden(self):
        self.assertEqual(t.anropsnyckel("https://API.example.se/v1/pris?zon=SE3&key=hemlig&dag="),
                         {"vard": "api.example.se", "sokvag": "/v1/pris", "parametrar": ["dag", "key", "zon"]})
        self.assertNotIn("hemlig", json.dumps(t.anropsnyckel("https://a.se/?key=hemlig")))

    def test_json_form_utan_varden(self):
        data = {"zon": "SE3", "priser": [{"tid": "2026-12-21T13:00", "ore": 87.5, "billig": True}],
                "meta": {"a": {"b": {"c": {"d": 1}}}}, "tom": [], "x": None}
        form = t.nyckelform(data)
        self.assertEqual(form["zon"], "text")
        self.assertEqual(form["priser"], [{"billig": "bool", "ore": "tal", "tid": "text"}, "antal:1"])
        self.assertEqual(form["meta"], {"a": {"b": "objekt"}})
        self.assertEqual((form["tom"], form["x"]), ([], "null"))
        self.assertNotIn("SE3", json.dumps(form))
        self.assertNotIn("87.5", json.dumps(form))

    def test_andringar_visar_takten(self):
        a = dict(vy="dator", vard="api.x.se", sokvag="/pris", parametrar=["zon"])
        rundor = [dict(tid="t1", anrop=[dict(a, innehall_sha256="1"), dict(a, vy="mobil", innehall_sha256="1")]),
                  dict(tid="t2", anrop=[dict(a, innehall_sha256="1")]),
                  dict(tid="t3", anrop=[dict(a, innehall_sha256="2"), dict(a, sokvag="/ny", innehall_sha256="9")])]
        self.assertEqual(t.andringar(rundor),
                         [{"runda": 3, "tid": "t3", "vy": "dator", "metod": "GET", "vard": "api.x.se", "sokvag": "/pris"}])

    def test_samma_nyckel_flera_svar_och_ny_ordning_ar_ingen_andring(self):
        a = dict(vy="dator", vard="api.x.se", sokvag="/pris", parametrar=["zon"])
        se1, se2 = dict(a, innehall_sha256="1"), dict(a, innehall_sha256="2")
        self.assertEqual(t.andringar([dict(tid="t1", anrop=[se1, se2])]), [])
        self.assertEqual(t.andringar([dict(tid="t1", anrop=[se1, se2]), dict(tid="t2", anrop=[se2, se1])]), [])
        post = dict(se1, metod="POST", innehall_sha256="3")
        self.assertEqual(t.andringar([dict(tid="t1", anrop=[se1, post]), dict(tid="t2", anrop=[se1, post])]), [])


def chromium():
    try:
        from playwright.sync_api import sync_playwright
        with sync_playwright() as pw:
            pw.chromium.launch(headless=True).close()
        return True
    except Exception:
        return False


SIDA = """<!doctype html><html lang="sv"><head><meta name="viewport" content="width=device-width">
<title>Referens</title><meta name="description" content="Elpris per timme">
<script type="application/ld+json">{"@type":"WebApplication"}</script></head>
<body><h1>Dagens elpris</h1><h2>Larm</h2><form method="post"><input type="email" name="epost" required>
<button>Starta larm</button></form><div id="p"></div>
<script>new EventSource('/strom');fetch('/api/pris?zon=SE3&nyckel=hemlig').then(r=>r.json()).then(d=>{document.getElementById('p').textContent=d.priser.length})</script>
</body></html>"""


@unittest.skipUnless(chromium(), "Chromium saknas")
class Hel(unittest.TestCase):
    def test_teardown_mot_lokal_sida(self):
        with tempfile.TemporaryDirectory() as tmp:
            rot = Path(tmp) / "sajt"
            (rot / "api").mkdir(parents=True)
            (rot / "index.html").write_text(SIDA, encoding="utf-8")
            pris = rot / "api" / "pris"
            pris.write_text(json.dumps({"zon": "SE3", "priser": [{"ore": 10}]}), encoding="utf-8")

            class Handler(http.server.SimpleHTTPRequestHandler):
                def do_GET(self):
                    if self.path.startswith("/strom"):  # strömmande data: sidan blir aldrig "network idle"
                        self.send_response(200)
                        self.send_header("Content-Type", "text/event-stream")
                        self.end_headers()
                        try:
                            for _ in range(60):
                                self.wfile.write(b"data: 1\n\n")
                                self.wfile.flush()
                                time.sleep(0.5)
                        except OSError:
                            pass
                        return
                    super().do_GET()

                def guess_type(self, path):
                    return "application/json" if path.endswith("pris") else super().guess_type(path)

                def log_message(self, *a):
                    pass

            server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(Handler, directory=str(rot)))
            threading.Thread(target=server.serve_forever, daemon=True).start()
            try:
                def byt(_sekunder):
                    pris.write_text(json.dumps({"zon": "SE3", "priser": [{"ore": 11}, {"ore": 12}]}), encoding="utf-8")
                ut = Path(tmp) / "ut"
                res = t.kor(f"http://127.0.0.1:{server.server_port}/", ut, 2, 5, sov=byt,
                            notering="  Larmet före pris  ")
            finally:
                server.shutdown()
            bilder = sorted(p.name for p in (ut / "skarmbilder").iterdir())
            self.assertEqual(bilder, ["runda1-dator.png", "runda1-mobil.png", "runda2-dator.png", "runda2-mobil.png"])
            self.assertEqual(res["adress"]["sokvag"], "/")
            self.assertEqual((res["kalla"], res["prioritet"], res["agarens_notering"]),
                             ("agaren", 1, "Larmet före pris"))
            sida = res["rundor"][0]["sidor"][0]
            self.assertEqual(sida["rubriker"][0], {"niva": "h1", "text": "Dagens elpris"})
            self.assertEqual(sida["formular"][0]["falt"][0], {"typ": "email", "namn": "epost", "kravs": True})
            self.assertEqual(sida["jsonld_typer"], ["WebApplication"])
            api = [a for a in res["rundor"][0]["anrop"] if a["sokvag"] == "/api/pris"]
            self.assertEqual(api[0]["parametrar"], ["nyckel", "zon"])
            self.assertEqual(api[0]["json_form"]["priser"], [{"ore": "tal"}, "antal:1"])
            self.assertEqual({(a["runda"], a["sokvag"]) for a in res["andringar"]}, {(2, "/api/pris")})
            text = (ut / "teardown.json").read_text(encoding="utf-8")
            self.assertNotIn("hemlig", text)
            self.assertNotIn("SE3", text)


if __name__ == "__main__":
    unittest.main()
