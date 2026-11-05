"""221: agentaktiviteten rapporterar byggagenternas PR:er (mappning, fönster, fel och workflowet)."""
import datetime as dt
import importlib.util
import io
import json
import re
import unittest
import urllib.error
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path
from unittest import mock

REPO = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("agent_aktivitet", REPO / "scripts" / "agent_aktivitet.py")
v = importlib.util.module_from_spec(spec)
spec.loader.exec_module(v)

NYCKEL = "hemlig-service-nyckel-221"
GH = "https://api.github.com/repos/Carneteg/Project-Zeus"
RPC = "https://zeus.example/rest/v1/rpc/zeus_agent_pr_rapportera"
NU = dt.datetime(2026, 11, 5, 12, 0, tzinfo=dt.timezone.utc)


def lista(sida=1):
    return GH + "/pulls?state=all&sort=updated&direction=desc&per_page=100&page=%d" % sida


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
    def __init__(self, svar):
        self.svar, self.anrop = svar, []

    def __call__(self, req, timeout=None):
        body = json.loads(req.data) if req.data else None
        self.anrop.append((req.get_method(), req.full_url, dict(req.header_items()), body))
        status, data = self.svar[(req.get_method(), req.full_url)]
        if status >= 400:
            raise urllib.error.HTTPError(req.full_url, status, "fel", {}, io.BytesIO(json.dumps(data).encode()))
        return Svar(status, data)


def pr(nr, gren, uppd="2026-11-05T11:00:00Z", state="open", draft=False, merged_at=None, sha=None):
    return {"number": nr, "title": "PR %d" % nr, "state": state, "draft": draft, "merged_at": merged_at,
            "created_at": "2026-11-04T10:00:00Z", "updated_at": uppd,
            "head": {"ref": gren, "sha": sha or ("%040x" % nr)}}


def kor(svar):
    http = FalskHttp(svar)
    ut, fel = io.StringIO(), io.StringIO()
    env = {"GITHUB_TOKEN": "gh-token", "SUPABASE_URL": "https://zeus.example", "SUPABASE_SERVICE_ROLE_KEY": NYCKEL}
    with mock.patch.dict("os.environ", env), mock.patch.object(v.urllib.request, "urlopen", http), \
            mock.patch.object(v.dt, "datetime", wraps=dt.datetime) as d, redirect_stdout(ut), redirect_stderr(fel):
        d.now.return_value = NU
        d.strptime = dt.datetime.strptime
        kod = v.main()
    return kod, http, ut.getvalue() + fel.getvalue()


class Mappning(unittest.TestCase):
    def test_tillstand(self):
        self.assertEqual(v.tillstand(pr(1, "codex/a", draft=True)), "utkast")
        self.assertEqual(v.tillstand(pr(1, "codex/a", state="closed", merged_at="2026-11-05T10:00:00Z")), "mergad")
        self.assertEqual(v.tillstand(pr(1, "codex/a", state="closed")), "stangd")
        self.assertEqual(v.tillstand(pr(1, "codex/a")), "oppen")
        # Ett mergat utkast finns inte, men merged_at vinner alltid.
        self.assertEqual(v.tillstand(pr(1, "codex/a", draft=True, merged_at="2026-11-05T10:00:00Z")), "mergad")

    def test_raden_skickar_ingen_agent_och_kapar_titeln(self):
        p = pr(7, "claude/x")
        p["title"] = "t" * 300
        r = v.rad(p, "2026-11-05T09:00:00Z")
        self.assertNotIn("agent", r)
        self.assertEqual(len(r["titel"]), 200)
        self.assertEqual(r["gren"], "claude/x")
        self.assertEqual(r["senaste_commit_at"], "2026-11-05T09:00:00Z")
        self.assertEqual(set(r), {"pr_nummer", "gren", "titel", "tillstand", "head_sha", "skapad_at",
                                  "uppdaterad_at", "mergad_at", "senaste_commit_at"})


class Korning(unittest.TestCase):
    def test_fonstret_commitdatum_och_rapporten(self):
        prs = [pr(10, "codex/a", sha="b" * 40),
               pr(11, "koordinator/b", state="closed", merged_at="2026-11-05T10:00:00Z"),
               pr(12, "zeus/c", uppd="2026-11-01T00:00:00Z")]
        kod, http, logg = kor({
            ("GET", lista()): (200, prs),
            ("GET", GH + "/commits/" + "b" * 40): (200, {"commit": {"committer": {"date": "2026-11-05T10:30:00Z"}}}),
            ("POST", RPC): (200, {"nya": 2, "uppdaterade": 0}),
        })
        self.assertEqual(kod, 0, logg)
        rader = [a for a in http.anrop if a[0] == "POST"][0][3]["p_rader"]
        self.assertEqual([r["pr_nummer"] for r in rader], [10, 11])
        self.assertEqual(rader[0]["senaste_commit_at"], "2026-11-05T10:30:00Z")
        self.assertEqual(rader[1]["tillstand"], "mergad")
        self.assertIsNone(rader[1]["senaste_commit_at"])
        self.assertIn("2 nya", logg)
        self.assertNotIn(NYCKEL, logg)

    def test_commituppslag_som_faller_ger_null(self):
        kod, http, logg = kor({
            ("GET", lista()): (200, [pr(20, "claude/a", sha="c" * 40)]),
            ("GET", GH + "/commits/" + "c" * 40): (404, {"message": "Not Found"}),
            ("POST", RPC): (200, {"nya": 1, "uppdaterade": 0}),
        })
        self.assertEqual(kod, 0, logg)
        self.assertIsNone([a for a in http.anrop if a[0] == "POST"][0][3]["p_rader"][0]["senaste_commit_at"])

    def test_omgangar_om_hogst_100(self):
        sida1 = [pr(1000 - i, "codex/x", state="closed") for i in range(100)]
        sida2 = [pr(800 - i, "codex/y", state="closed") for i in range(30)]
        kod, http, logg = kor({
            ("GET", lista(1)): (200, sida1),
            ("GET", lista(2)): (200, sida2),
            ("POST", RPC): (200, {"nya": 1, "uppdaterade": 1}),
        })
        self.assertEqual(kod, 0, logg)
        poster = [a[3]["p_rader"] for a in http.anrop if a[0] == "POST"]
        self.assertEqual([len(p) for p in poster], [100, 30])

    def test_github_fel_ger_rod_korning_utan_rapport(self):
        kod, http, logg = kor({("GET", lista()): (500, {"message": "fel"})})
        self.assertEqual(kod, 1)
        self.assertFalse([a for a in http.anrop if a[0] == "POST"])
        self.assertNotIn("gh-token", logg)

    def test_rpc_fel_ger_rod_korning_utan_nyckel_i_loggen(self):
        kod, http, logg = kor({
            ("GET", lista()): (200, [pr(30, "research/a", state="closed")]),
            ("POST", RPC): (400, {"message": "zeus_spärr: okänt tillstånd"}),
        })
        self.assertEqual(kod, 1)
        self.assertIn("HTTP 400", logg)
        self.assertNotIn(NYCKEL, logg)
        self.assertNotIn("gh-token", logg)


    def test_fore_drift_av_221_ar_korningen_gron_och_tyst(self):
        kod, http, logg = kor({
            ("GET", lista()): (200, [pr(31, "codex/a", state="closed")]),
            ("POST", RPC): (404, {"code": "PGRST202", "message": "Could not find the function"}),
        })
        self.assertEqual(kod, 0)
        self.assertIn("221 inte i drift", logg)
        self.assertNotIn(NYCKEL, logg)

class Arbetsflode(unittest.TestCase):
    text = (REPO / ".github" / "workflows" / "zeus-agentaktivitet.yml").read_text(encoding="utf-8")

    def test_schema_och_manuell_start_med_lasratt(self):
        on = re.search(r"^on:\n((?:  .*\n)+)", self.text, re.M).group(1)
        # Manuell start utan indata; jobbets villkor och utcheckningen håller den på main.
        self.assertEqual(on, "  schedule:\n    - cron: '*/10 * * * *'\n  workflow_dispatch:\n")
        self.assertIn("ref: main", self.text)
        perms = re.search(r"^permissions:\n((?:  .*\n)+)", self.text, re.M).group(1)
        self.assertEqual(perms, "  contents: read\n  pull-requests: read\n")
        self.assertIn("environment: zeus-cloud", self.text)
        kod = "\n".join(r for r in self.text.splitlines() if not r.lstrip().startswith("#"))
        self.assertNotRegex(kod, r"pull_request(_target)?\s*:")
        self.assertIn("if: github.ref == 'refs/heads/main'", self.text)

    def test_actions_ar_lasta_som_mergevaktens(self):
        vakt = (REPO / ".github" / "workflows" / "zeus-merge-vakt.yml").read_text(encoding="utf-8")
        uses = re.findall(r"uses: (\S+)", self.text)
        self.assertTrue(uses)
        for u in uses:
            self.assertRegex(u, r"@[0-9a-f]{40}$")
            self.assertIn("uses: " + u, vakt)

    def test_inte_obligatorisk_kontroll(self):
        kontrakt = (REPO / ".github" / "workflows" / "kontrakt.yml").read_text(encoding="utf-8")
        self.assertNotIn("agentaktivitet", kontrakt)
        self.assertIn("python3 scripts/agent_aktivitet.py", self.text)


if __name__ == "__main__":
    unittest.main()
