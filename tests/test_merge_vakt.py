"""217: mergevakten rapporterar varje push till main med PR-nummer och vem som mergade."""
import importlib.util
import io
import json
import os
import re
import unittest
import urllib.error
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path
from unittest import mock

REPO = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("merge_vakt", REPO / "scripts" / "merge_vakt.py")
v = importlib.util.module_from_spec(spec)
spec.loader.exec_module(v)

SHA = "a" * 40
NYCKEL = "hemlig-service-nyckel-217"


class Svar:
    def __init__(self, status, body):
        self.status, self._raw = status, json.dumps(body).encode("utf-8")

    def read(self):
        return self._raw

    def __enter__(self):
        return self

    def __exit__(self, *a):
        return False


class FalskHttp:
    """Ersätter urllib.request.urlopen; svarar per (metod, url) och sparar anropen."""

    def __init__(self, svar):
        self.svar, self.anrop = svar, []

    def __call__(self, req, timeout=None):
        body = json.loads(req.data) if req.data else None
        self.anrop.append((req.get_method(), req.full_url, dict(req.header_items()), body))
        status, data = self.svar[(req.get_method(), req.full_url)]
        if status >= 400:
            raise urllib.error.HTTPError(req.full_url, status, "fel", {}, io.BytesIO(json.dumps(data).encode()))
        return Svar(status, data)


GH = "https://api.github.com/repos/Carneteg/Project-Zeus"
RPC = "https://zeus.example/rest/v1/rpc/zeus_merge_rapportera"


def pr(nr, sha=SHA, merged=True, base="main"):
    return {"number": nr, "merge_commit_sha": sha, "merged_at": "2026-11-03T10:00:00Z" if merged else None,
            "base": {"ref": base}}


def kor(svar, sha=SHA):
    http = FalskHttp(svar)
    env = {"GITHUB_TOKEN": "gh-token", "SUPABASE_URL": "https://zeus.example/", "SUPABASE_SERVICE_ROLE_KEY": NYCKEL,
           "GITHUB_SHA": sha}
    ut, fel = io.StringIO(), io.StringIO()
    with mock.patch.dict(os.environ, env), mock.patch.object(v.urllib.request, "urlopen", http), \
            redirect_stdout(ut), redirect_stderr(fel):
        kod = v.main()
    return kod, http, ut.getvalue() + fel.getvalue()


class MergeVakt(unittest.TestCase):
    def test_pr_mergad_rapporteras_med_login(self):
        kod, http, logg = kor({
            ("GET", GH + "/commits/" + SHA + "/pulls"): (200, [pr(500, sha="b" * 40), pr(501)]),
            ("GET", GH + "/pulls/501"): (200, {"number": 501, "merged_by": {"login": "github-actions[bot]"}}),
            ("POST", RPC): (200, 1),
        })
        self.assertEqual(kod, 0)
        metod, url, headers, body = http.anrop[-1]
        self.assertEqual((metod, url), ("POST", RPC))
        self.assertEqual(body, {"p_sha": SHA, "p_pr": 501, "p_merged_by": "github-actions[bot]"})
        self.assertEqual(headers.get("Apikey"), NYCKEL)
        self.assertIn("PR #501", logg)

    def test_push_utan_pr_rapporteras_utan_nummer(self):
        kod, http, _ = kor({
            ("GET", GH + "/commits/" + SHA + "/pulls"): (200, [pr(7, merged=False), pr(8, base="annan")]),
            ("POST", RPC): (200, 2),
        })
        self.assertEqual(kod, 0)
        self.assertEqual(http.anrop[-1][3], {"p_sha": SHA, "p_pr": None, "p_merged_by": None})
        self.assertNotIn(("GET", GH + "/pulls/7"), [(a[0], a[1]) for a in http.anrop])

    def test_github_fel_rapporterar_inget(self):
        kod, http, logg = kor({("GET", GH + "/commits/" + SHA + "/pulls"): (502, {"message": "nere"})})
        self.assertEqual(kod, 1)
        self.assertFalse([a for a in http.anrop if a[1] == RPC])
        self.assertIn("kunde inte slås upp", logg)

    def test_rpc_fel_ger_rod_korning_utan_nyckel_i_loggen(self):
        kod, _, logg = kor({
            ("GET", GH + "/commits/" + SHA + "/pulls"): (200, []),
            ("POST", RPC): (401, {"message": "bara mergevakten rapporterar"}),
        })
        self.assertEqual(kod, 1)
        self.assertIn("HTTP 401", logg)
        self.assertNotIn(NYCKEL, logg)
        self.assertNotIn("gh-token", logg)

    def test_ogiltig_sha_rapporteras_inte(self):
        kod, http, _ = kor({}, sha="inte-en-sha")
        self.assertEqual(kod, 1)
        self.assertEqual(http.anrop, [])


class Arbetsflode(unittest.TestCase):
    text = (REPO / ".github" / "workflows" / "zeus-merge-vakt.yml").read_text(encoding="utf-8")

    def test_bara_push_till_main_och_lasratt(self):
        on = re.search(r"^on:\n((?:  .*\n)+)", self.text, re.M).group(1)
        self.assertEqual(on, "  push:\n    branches: [main]\n")
        perms = re.search(r"^permissions:\n((?:  .*\n)+)", self.text, re.M).group(1)
        self.assertEqual(perms, "  contents: read\n  pull-requests: read\n")
        self.assertIn("environment: zeus-cloud", self.text)
        self.assertNotIn("pull_request_target", self.text)

    def test_actions_ar_lasta_som_verkstallarens(self):
        verk = (REPO / ".github" / "workflows" / "zeus-agarbeslut.yml").read_text(encoding="utf-8")
        uses = re.findall(r"uses: (\S+)", self.text)
        self.assertTrue(uses)
        for u in uses:
            self.assertRegex(u, r"@[0-9a-f]{40}$")
            self.assertIn("uses: " + u, verk)

    def test_inte_obligatorisk_kontroll(self):
        kontrakt = (REPO / ".github" / "workflows" / "kontrakt.yml").read_text(encoding="utf-8")
        self.assertNotIn("merge-vakt", kontrakt)
        self.assertIn("python3 scripts/merge_vakt.py", self.text)


if __name__ == "__main__":
    unittest.main()
