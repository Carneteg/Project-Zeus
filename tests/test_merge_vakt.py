"""217: mergevakten rapporterar varje push till main med PR-nummer och vem som mergade.

246: och bedömningen om mergen var en BK-A-merge (docs/zeus/AUTONOMI.md), som databasen prövar igen."""
import importlib.util
import io
import json
import os
import re
import time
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


def kor(svar, sha=SHA, argv=()):
    http = FalskHttp(svar)
    env = {"GITHUB_TOKEN": "gh-token", "SUPABASE_URL": "https://zeus.example/", "SUPABASE_SERVICE_ROLE_KEY": NYCKEL,
           "GITHUB_SHA": sha}
    ut, fel = io.StringIO(), io.StringIO()
    with mock.patch.dict(os.environ, env), mock.patch.object(v.urllib.request, "urlopen", http), \
            redirect_stdout(ut), redirect_stderr(fel):
        kod = v.main(list(argv))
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
        self.assertEqual({k: body[k] for k in ("p_sha", "p_pr", "p_merged_by")},
                         {"p_sha": SHA, "p_pr": 501, "p_merged_by": "github-actions[bot]"})
        # GitHub svarade inte på bedömningens anrop här: mergen rapporteras ändå, utan auto (frågan ställs).
        self.assertIs(body["p_auto"]["auto"], False)
        self.assertTrue(body["p_auto"]["skal"])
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
        # 246: läsrätt till check runs och commit-statusar för BK-A-bedömningen, ingen skrivrätt.
        self.assertEqual(perms, "  contents: read\n  pull-requests: read\n  checks: read\n  statuses: read\n")
        self.assertIn("environment: zeus-cloud", self.text)
        # 246 (granskningen av #578): skriptet körs från commiten före pushen, inte från den mergade koden.
        self.assertIn("ref: ${{ github.event.before }}", self.text)
        self.assertIn("GITHUB_SHA: ${{ github.sha }}", self.text)
        self.assertNotIn("pull_request_target", self.text)

    def steg(self):
        """Stegen i jobbet som text, ett per "- "-post."""
        steps = self.text[self.text.index("    steps:\n"):]
        return re.split(r"\n(?=      - )", steps)[1:]

    def test_varje_checkout_utan_kvarlamnade_credentials(self):
        """Qodo (#578): varje checkout har persist-credentials: false, så skriptet aldrig ser en git-token."""
        checkouts = [s for s in self.steg() if "uses: actions/checkout@" in s]
        self.assertEqual(len(checkouts), 2)
        for s in checkouts:
            self.assertRegex(s, r"\n          persist-credentials: false(\n|$)", s)
            self.assertNotRegex(s, r"persist-credentials:\s*(true|\$\{)")
        self.assertEqual(self.text.count("persist-credentials:"), 2)
        self.assertEqual(self.text.count("uses: actions/checkout@"), 2)

    def test_reserv_nar_commiten_fore_pushen_saknas(self):
        """Granskningen av #578: går github.event.before inte att hämta (force-push) rapporteras mergen utan auto
        i stället för att jobbet blir rött utan rapport."""
        fore, reserv = [s for s in self.steg() if "uses: actions/checkout@" in s]
        self.assertIn("id: fore", fore)
        self.assertIn("continue-on-error: true", fore)
        self.assertIn("ref: ${{ github.event.before }}", fore)
        self.assertIn("if: steps.fore.outcome != 'success'", reserv)
        self.assertIn("ref: ${{ github.sha }}", reserv)
        kor_steg = [s for s in self.steg() if "Rapportera pushen" in s][0]
        self.assertIn("FORE_HAMTAD: ${{ steps.fore.outcome }}", kor_steg)
        self.assertIn('if [ "$FORE_HAMTAD" = "success" ]; then\n            python3 scripts/merge_vakt.py\n          else', kor_steg)
        self.assertIn("python3 scripts/merge_vakt.py --utan-auto", kor_steg)
        self.assertNotIn("continue-on-error", kor_steg)
        # Bara det första checkout-steget och PyYAML-steget (#35 M2, utan PyYAML blir varje workflow C) får misslyckas.
        self.assertEqual(self.text.count("continue-on-error"), 2)
        self.assertEqual(len([s for s in self.steg() if "continue-on-error: true" in s and
                              ("id: fore" in s or "PyYAML (pinnad med hash)" in s)]), 2)

    def test_pyyaml_steget_far_inte_stoppa_rapporten(self):
        """M2: fallerar PyYAML-installationen körs rapporten ändå (C, PyYAML saknas); i zeus-quality.yml får steget
        vara rött."""
        steg = self.text[self.text.index("- name: PyYAML (pinnad med hash)"):self.text.index("- name: Rapportera pushen")]
        self.assertIn("continue-on-error: true", steg)
        self.assertIn("--require-hashes --only-binary :all: --no-deps", steg)
        self.assertNotIn("secrets", steg)
        self.assertNotIn("env:", steg)
        kvalitet_wf = (REPO / ".github" / "workflows" / "zeus-quality.yml").read_text(encoding="utf-8")
        q = kvalitet_wf[kvalitet_wf.index("- name: PyYAML (pinnad med hash)"):kvalitet_wf.index("- name: Kvalitetsklasser")]
        self.assertNotIn("continue-on-error", q)

    def test_actions_ar_lasta_som_verkstallarens(self):
        verk = (REPO / ".github" / "workflows" / "zeus-agarbeslut.yml").read_text(encoding="utf-8")
        uses = re.findall(r"^\s*-?\s*uses: (\S+)", self.text, re.M)  # 246: inte "statuses: read"
        self.assertTrue(uses)
        for u in uses:
            self.assertRegex(u, r"@[0-9a-f]{40}$")
            self.assertIn("uses: " + u, verk)

    def test_inte_obligatorisk_kontroll(self):
        kontrakt = (REPO / ".github" / "workflows" / "kontrakt.yml").read_text(encoding="utf-8")
        self.assertNotIn("merge-vakt", kontrakt)
        self.assertIn("python3 scripts/merge_vakt.py", self.text)


# ---------------------------------------------------------------- 246: BK-A-bedömningen

HEAD = "e" * 40
FORALDER = "f" * 40
ACK = "Granskat.\nOberoende granskning: ACK " + HEAD + "\n"


def bk_a_svar(andra=None):
    """GitHub-svaren för en BK-A-merge som håller alla villkor; andra ersätter enskilda svar."""
    svar = {
        ("GET", GH + "/commits/" + SHA + "/pulls"): (200, [pr(575)]),
        ("GET", GH + "/pulls/575"): (200, {"number": 575, "merged_by": {"login": "Carneteg"}, "merge_commit_sha": SHA,
                                          "head": {"sha": HEAD, "ref": "claude/x", "repo": {"full_name": v.REPO}}, "commits": 3, "changed_files": 2,
                                          "merged_at": "2026-11-06T15:00:00Z"}),
        ("GET", GH + "/commits/" + SHA): (200, {"sha": SHA, "parents": [{"sha": FORALDER}],
                                               "commit": {"message": "Cockpit: ny ruta (#575)\n\n* steg 1\n* steg 2"},
                                               "files": [
            {"filename": "sites-admin/v3/src/js/60-cockpit.js", "patch": "@@ -1 +1 @@\n-a\n+b"}]}),
        ("GET", GH + "/commits/" + FORALDER + "/pulls"): (200, [pr(574, sha=FORALDER)]),
        ("GET", GH + "/pulls/575/files?per_page=100&page=1"): (200, [
            {"filename": "sites-admin/v3/src/js/60-cockpit.js", "patch": "@@ -1 +1 @@\n-a\n+b"},
            {"filename": "sites-admin/test-v3-cockpit.cjs", "patch": "@@ -1 +1 @@\n-a\n+b"}]),
        ("GET", GH + "/commits/" + HEAD + "/check-runs?per_page=100&page=1"): (200, {"check_runs": [
            {"name": name, "id": i+1, "head_sha": HEAD, "app": {"id": 15368},
             "status": "completed", "conclusion": "success", "completed_at": "2026-11-06T14:20:00Z"}
            for i, name in enumerate((*v.kvalitet.REQUIRED, v.kvalitet.ANALYS))]}),
        ("GET", GH + "/commits/" + HEAD + "/check-suites?per_page=100&page=1"): (200, {"check_suites": [
            {"id": i, "head_branch": "claude/x"} for i in range(1, 30)]}),
        ("GET", GH + "/pulls?state=all&head=Carneteg%3Aclaude%2Fx&per_page=100&page=1"): (200, [
            {"number": 575, "head": {"sha": HEAD}}, {"number": 400, "head": {"sha": "c" * 40},
             "created_at": "2026-11-01T09:00:00Z", "closed_at": "2026-11-02T09:00:00Z"}]),
        ("GET", GH + "/commits/" + HEAD + "/statuses?per_page=100&page=1"): (200, [
            {"context": "vercel", "state": "success"}, {"context": "vercel", "state": "pending"}]),
        ("GET", GH + "/issues/575/comments?per_page=100&page=1"): (200, [
            {"body": ACK, "author_association": "OWNER", "user": {"login": "Carneteg"}, "html_url": "https://x/1",
             "created_at": "2026-11-06T14:00:00Z"}]),
        ("GET", GH + "/pulls/575/reviews?per_page=100&page=1"): (200, []),
        ('GET', GH + '/pulls/575/comments?per_page=100&page=1'): (200, []),
        ("POST", RPC): (200, 77),
    }
    svar.update(andra or {})
    svar[("GET", GH + "/pulls/575")][1]["changed_files"] = len(svar[("GET", GH + "/pulls/575/files?per_page=100&page=1")][1])
    return svar


def auto_av(http):
    return http.anrop[-1][3]["p_auto"]


class BkA(unittest.TestCase):
    def test_quality_passes_without_ai_ack_but_not_with_nack(self):
        no_ack = bk_a_svar({('GET', GH + '/issues/575/comments?per_page=100&page=1'): (200, [])})
        _, http, _ = kor(no_ack)
        result = auto_av(http)
        self.assertTrue(result['auto'], result['skal'])
        self.assertIsNone(result['ack_sha'])
        self.assertTrue(v.kvalitet.giltig(result['kvalitet'], HEAD))
        for severity in ('[P0] security flaw', '[P1] security flaw', 'severity: high', 'severity: critical'):
            self.assert_inte_auto(bk_a_svar({
                ('GET', GH + '/issues/575/comments?per_page=100&page=1'): (200, []),
                ('GET', GH + '/pulls/575/comments?per_page=100&page=1'):
                    (200, [{'commit_id': HEAD, 'body': severity}])}), 'Blockerande granskningsfynd')

    def test_head_change_does_not_clear_a_high_finding(self):
        self.assert_inte_auto(bk_a_svar({
            ('GET', GH + '/pulls/575/reviews?per_page=100&page=1'):
                (200, [{'id': 8, 'commit_id': 'c'*40, 'state': 'CHANGES_REQUESTED'}])}),
            'Blockerande granskningsfynd')
        self.assert_inte_auto(bk_a_svar({
            ('GET', GH + '/pulls/575/comments?per_page=100&page=1'):
                (200, [{'commit_id': 'c'*40, 'pull_request_review_id': 8, 'body': '[P1] security flaw'}])}),
            'Blockerande granskningsfynd')

    def test_bk_a_merge_ger_auto_med_bevis(self):
        kod, http, logg = kor(bk_a_svar())
        self.assertEqual(kod, 0, logg)
        a = auto_av(http)
        self.assertEqual(a["skal"], [])
        self.assertIs(a["auto"], True)
        self.assertEqual((a["pr"], a["sha"], a["head_sha"], a["ack_sha"]), (575, SHA, HEAD, HEAD))
        self.assertEqual((a["squash"], a["ci"], a["c_lista"], a["ack_av"]), (True, "gron", [], "Carneteg"))
        self.assertIn("BK-A (ingen fråga)", logg)
        self.assertEqual(http.anrop[-1][3]["p_pr"], 575)
        # Skriptet skriver aldrig till GitHub.
        self.assertEqual({m for m, u, *_ in http.anrop if u.startswith("https://api.github.com")}, {"GET"})

    def assert_inte_auto(self, svar, skal):
        kod, http, logg = kor(svar)
        self.assertEqual(kod, 0, logg)
        a = auto_av(http)
        self.assertIs(a["auto"], False)
        self.assertTrue(any(skal in x for x in a["skal"] + a.get("c_lista", [])), a)
        return a

    def test_c_listad_fil_ger_fraga(self):
        for namn in (".github/workflows/zeus-drift.yml", "scripts/merge_vakt.py", "cloud/github_app.py", "CLAUDE.md",
                     "docs/zeus/AUTONOMI.md", ".claude/settings.json", ".cursor/environment.json", "contracts/zeus/governance.v1.json",
                     "cloud/vercel_keys.py", "supabase/functions/nyckelkontroll/index.ts", "cloud/skydd.py",
                     "cloud/projektpr.py", "desktop_agent_v1_2.py", "docs/BESLUTSKO.md", "config/.env.prod",
                     "cloud/preview_http.py", "cloud/projektbygge.py", "cloud/forbedomning.py", "cloud/bevis.py",
                     "cloud/molnbygge.py", "sokvagar.py", "leverans.py"):
            with self.subTest(namn=namn):
                a = self.assert_inte_auto(bk_a_svar({("GET", GH + "/pulls/575/files?per_page=100&page=1"): (200, [
                    {"filename": namn, "patch": "@@ -1 +1 @@\n-a\n+b"}])}), "C-listan")
                self.assertTrue(a["c_lista"])

    def test_flytt_fran_c_listad_fil_ger_fraga(self):
        self.assert_inte_auto(bk_a_svar({("GET", GH + "/pulls/575/files?per_page=100&page=1"): (200, [
            {"filename": "docs/gammal.md", "previous_filename": ".github/workflows/zeus-drift-godkand.yml", "patch": ""}])}),
            "C-listan")

    def test_varje_migration_och_edge_function_ger_fraga(self):
        """Granskningen av #578 (P2-2): ingen radbedömning; varje ändring där är BK-C."""
        for namn, patch in (("supabase/migrations/250_x.sql", "+create or replace function zeus_x() returns int language sql as $$ select 1 $$;"),
                            ("supabase/migrations/250_x.sql", "+alter table public.\"x\"\n+  drop kol;"),
                            ("supabase/migrations/STATUS.json.sql", "+select 1;"),
                            ("supabase/migrations/status.json", "+{}"),
                            ("supabase/migrations/sub/STATUS.json", "+{}"),
                            ("supabase/functions/vaxel/core.ts", "+// kommentar")):
            with self.subTest(namn=namn):
                self.assert_inte_auto(bk_a_svar({("GET", GH + "/pulls/575/files?per_page=100&page=1"): (200, [
                    {"filename": namn, "patch": "@@ -0,0 +1 @@\n" + patch}])}), "C-listan: supabase/")

    def test_kvitto_med_status_json_ar_bk_a(self):
        """Beslut 2026-11-06 (#578): exakt supabase/migrations/STATUS.json är undantagen, så ett kvitto kan vara BK-A."""
        filer = "/pulls/575/files?per_page=100&page=1"
        status = {"filename": "supabase/migrations/STATUS.json", "status": "modified", "patch": "@@ -1 +1 @@\n-a\n+b"}
        kod, http, _ = kor(bk_a_svar({("GET", GH + filer): (200, [
            status, {"filename": "docs/reviews/MIGRATION-246-DRIFT-2026-11-07.md", "patch": "@@ -0,0 +1 @@\n+x"},
            {"filename": "sites-admin/v3/index.html", "patch": "@@ -1 +1 @@\n-a\n+b"}])}))
        self.assertIs(auto_av(http)["auto"], True, auto_av(http)["skal"])
        self.assertEqual(auto_av(http)["c_lista"], [])
        # Bara STATUS.json räcker också.
        kod, http, _ = kor(bk_a_svar({("GET", GH + filer): (200, [status])}))
        self.assertIs(auto_av(http)["auto"], True, auto_av(http)["skal"])
        # STATUS.json och en migration: C-listan (migrationen).
        a = self.assert_inte_auto(bk_a_svar({("GET", GH + filer): (200, [
            status, {"filename": "supabase/migrations/250_x.sql", "patch": "@@ -0,0 +1 @@\n+select 1;"}])}), "C-listan")
        self.assertEqual([x.split(":")[0] for x in a["c_lista"]], ["supabase/migrations/250_x.sql"])
        # Flytt till eller från STATUS.json: C-listan.
        for f in ({"filename": "supabase/migrations/STATUS.json", "previous_filename": "supabase/migrations/250_x.sql",
                   "status": "renamed", "patch": ""},
                  {"filename": "supabase/migrations/STATUS.json", "previous_filename": "docs/status.json",
                   "status": "renamed", "patch": ""},
                  {"filename": "docs/status.json", "previous_filename": "supabase/migrations/STATUS.json",
                   "status": "renamed", "patch": ""}):
            with self.subTest(f=f):
                self.assert_inte_auto(bk_a_svar({("GET", GH + filer): (200, [f])}), "C-listan: supabase/migrations/")
        # Undantaget gäller bara i C-listan, inte för mergevaktens egen kod eller i c_orsak.
        self.assertIsNotNone(v.c_orsak("supabase/migrations/STATUS.json"))
        self.assertEqual(v.STATUS_UNDANTAG, "supabase/migrations/STATUS.json")

    def test_mergevaktens_egen_kod_ger_aldrig_auto(self):
        """Granskningen av #578 (P2-1): oberoende av C-listan ger en ändring av mergevakten själv ingen auto."""
        with mock.patch.object(v, "C_MAPPAR", ()), mock.patch.object(v, "C_FILER", ()):
            for namn in ("scripts/merge_vakt.py", ".github/workflows/zeus-merge-vakt.yml",
                         "supabase/migrations/217_larm_utanfor_flodet.sql", "supabase/migrations/246_mergevakt_bk_a.sql"):
                with self.subTest(namn=namn):
                    a = self.assert_inte_auto(bk_a_svar({("GET", GH + "/pulls/575/files?per_page=100&page=1"): (200, [
                        {"filename": namn, "patch": "@@ -1 +1 @@\n-a\n+b"}])}), "mergevakten själv")
                    self.assertEqual(a["egen_kod"], [namn])

    def test_alla_filer_maste_lasas(self):
        svar = bk_a_svar()
        svar[("GET", GH + "/pulls/575")][1]["changed_files"] = 3
        self.assert_inte_auto(svar, "alla ändrade filer")

    def test_ci_rod_eller_vantar_ger_fraga(self):
        for runs, statusar, lage in (
                ([{"name": "k", "status": "completed", "conclusion": "failure"}], [], "rod"),
                ([{"name": "k", "status": "in_progress", "conclusion": None}], [], "vantar"),
                ([], [], "vantar"),
                ([{"name": "k", "status": "completed", "conclusion": "success"}], [{"context": "v", "state": "pending"}], "vantar"),
                ([{"name": "k", "status": "completed", "conclusion": "success"}], [{"context": "v", "state": "failure"}], "rod"),
                ([{"name": "k", "status": "completed", "conclusion": "action_required"}], [], "rod"),
                ([{"name": "k", "status": "completed", "conclusion": "skipped"},
                  {"name": "l", "status": "completed", "conclusion": "neutral"}], [], "vantar")):
            with self.subTest(lage=lage, runs=runs, statusar=statusar):
                a = self.assert_inte_auto(bk_a_svar({
                    ("GET", GH + "/commits/" + HEAD + "/check-runs?per_page=100&page=1"): (200, {"check_runs": runs}),
                    ("GET", GH + "/commits/" + HEAD + "/statuses?per_page=100&page=1"): (200, statusar)}), "CI på head")
                self.assertEqual(a["ci"], lage)

    @staticmethod
    def svit(sid, start, utfall=None, tid="2026-11-06T14:00:00Z", **andra):
        """En Kontrakt-svit; utfall ersätter success för enskilda namn, andra ersätter fält i varje körning."""
        namn = (*v.kvalitet.REQUIRED, "Databaskedjan, snabbspår", "Databaskedjan, grund")
        return [{"name": n, "id": start + i, "head_sha": HEAD, "app": {"id": 15368}, "check_suite": {"id": sid},
                 "status": "completed", "conclusion": (utfall or {}).get(n, "success"),
                 "started_at": tid, "completed_at": tid, **andra} for i, n in enumerate(namn)]

    ERSATTES = {"annotation_level": "failure", "message":
                "Canceling since a higher priority waiting request for kontrakt-pr-575 exists"}
    AVBROTS = {"annotation_level": "failure", "message": "The operation was canceled."}
    VARNING = {"annotation_level": "warning", "message": "Node.js 20 is deprecated."}
    VANTAR = {"annotation_level": "failure", "title": "Databaskedjan väntar på klar-for-merge", "message": "x"}
    EXIT = {"annotation_level": "failure", "message": "Process completed with exit code 1."}

    @classmethod
    def lage(cls, runs, annot=None, andra=None):
        """annot: {jobbnamn: annotationer} för den äldre sviten; annars GitHubs vanliga svar per utfall."""
        svar = {}
        for r in runs:
            if r["conclusion"] in ("cancelled", "failure", "timed_out"):
                vanlig = [cls.ERSATTES, cls.VARNING, cls.AVBROTS] if r["conclusion"] == "cancelled" else \
                    [cls.EXIT, cls.VANTAR] if r["name"] == v.kvalitet.REQUIRED[3] else [cls.EXIT]
                svar[("GET", GH + "/check-runs/%d/annotations?per_page=100&page=1" % r["id"])] = (
                    200, (annot or {}).get(r["name"], vanlig))
        analys = {"name": v.kvalitet.ANALYS, "id": 1, "head_sha": HEAD, "app": {"id": 15368}, "check_suite": {"id": 1},
                  "status": "completed", "conclusion": "success", "started_at": "2026-11-06T13:00:00Z"}
        svar[("GET", GH + "/commits/" + HEAD + "/check-runs?per_page=100&page=1")] = (
            200, {"check_runs": [analys, *runs]})
        _, http, _ = kor(bk_a_svar({**svar, **(andra or {})}))
        return auto_av(http)

    KONTRAKT, KLIENT, VAXEL, DATABAS = v.kvalitet.REQUIRED
    # Så såg #1705 ut: etiketten sattes medan den första körningen pågick, och samlingsjobbet blev rött.
    VANTADE = {KONTRAKT: "cancelled", KLIENT: "cancelled", DATABAS: "failure", "Databaskedjan, grund": "skipped"}

    def test_ersatt_avbrott_ar_inte_rod_ci(self):
        for namn, gammal in (("väntade på etiketten (#1705)", self.VANTADE),
                             ("avbröts", {self.KONTRAKT: "cancelled", self.KLIENT: "cancelled"}),
                             ("avbröts med kedjan", {self.DATABAS: "failure", "Databaskedjan, grund": "cancelled"})):
            with self.subTest(namn):
                a = self.lage(self.svit(10, 100, gammal) + self.svit(11, 200))
                self.assertTrue(a["auto"], a["skal"])
                self.assertEqual((a["ci"], a["ci_ra"]), ("gron", "rod"))
                self.assertEqual(a["ci_undantag"], {"ersatt": list(range(100, 106))})

    def test_verkligt_provfel_doljs_aldrig_av_en_senare_gron_korning(self):
        gron = self.svit(11, 200)
        fall = {
            "obligatoriskt prov föll": {**self.VANTADE, self.KONTRAKT: "failure"},
            "tidsgräns": {**self.VANTADE, self.VAXEL: "timed_out"},
            "grunden föll": {self.DATABAS: "failure", "Databaskedjan, grund": "failure"},
        }
        for namn, gammal in fall.items():
            with self.subTest(namn):
                a = self.lage(self.svit(10, 100, gammal) + gron)
                self.assertEqual(a["ci"], "rod")
                self.assertNotIn("ci_undantag", a)
        fallen_del = {**self.svit(10, 100)[0], "id": 110, "name": "Databaskedjan, del bas", "conclusion": "failure"}
        okand = {**fallen_del, "name": "Något annat jobb", "conclusion": "cancelled"}
        with self.subTest("samlingsjobbet föll av annat skäl"):
            rott = {**self.VANTAR, "title": "Databaskedjan"}
            a = self.lage(self.svit(10, 100, {self.DATABAS: "failure"}) + gron, {self.DATABAS: [self.EXIT, rott]})
            self.assertEqual(a["ci"], "rod")
        for extra in (fallen_del, okand):
            with self.subTest(extra["name"]):
                self.assertEqual(self.lage(self.svit(10, 100, self.VANTADE) + [extra] + gron)["ci"], "rod")

    def test_avbrottets_orsak_maste_vara_en_nyare_korning_pa_samma_pr(self):
        # GitHub skriver cancelled också vid tidsgräns (granskningen av #1802, riktiga fall i #1729, #1692 och #1760).
        grans = {"annotation_level": "failure", "message": "The job has exceeded the maximum execution time of 30m0s"}
        annan_pr = {**self.ERSATTES, "message": self.ERSATTES["message"].replace("575", "576")}
        gron = self.svit(11, 200)
        for namn, annot in (("tidsgräns", [grans, self.AVBROTS]), ("ersattes efter tidsgräns", [self.ERSATTES, grans]),
                            ("provet hann falla", [self.EXIT, self.ERSATTES, self.AVBROTS]),
                            ("avbröts för hand", [self.AVBROTS]), ("annan PR", [annan_pr, self.AVBROTS]),
                            ("utan annotation", [])):
            with self.subTest(namn):
                a = self.lage(self.svit(10, 100, {self.KLIENT: "cancelled"}) + gron, {self.KLIENT: annot})
                self.assertEqual(a["ci"], "rod")
        with self.subTest("ett jobb utan bevis bredvid ett ersatt"):
            a = self.lage(self.svit(10, 100, self.VANTADE) + gron, {self.KLIENT: [grans]})
            self.assertEqual(a["ci"], "rod")
        with self.subTest("jobb som aldrig startade saknar annotation"):
            a = self.lage(self.svit(10, 100, {self.KLIENT: "cancelled", "Databaskedjan, grund": "cancelled"}) + gron,
                          {"Databaskedjan, grund": []})
            self.assertTrue(a["auto"], a["skal"])

    def test_olasbar_annotation_ar_rod_ci(self):
        runs = self.svit(10, 100, {self.KLIENT: "cancelled"}) + self.svit(11, 200)
        self.assert_inte_auto(bk_a_svar({
            ("GET", GH + "/commits/" + HEAD + "/check-runs?per_page=100&page=1"): (200, {"check_runs": runs}),
            ("GET", GH + "/check-runs/101/annotations?per_page=100&page=1"): (403, {})}), "CI på head är rod")

    def test_ersatt_kedja_med_samlingsjobbet_avbrutet(self):
        avbruten = {**self.VANTAR, "title": "Databaskedjan avbruten"}
        gron = self.svit(11, 200)
        for namn, grund, ci in (("ersattes", [self.ERSATTES, self.AVBROTS], "gron"), ("okänd orsak", [], "rod")):
            with self.subTest(namn):
                a = self.lage(self.svit(10, 100, {self.DATABAS: "failure", "Databaskedjan, grund": "cancelled"}) + gron,
                              {self.DATABAS: [self.EXIT, avbruten], "Databaskedjan, grund": grund})
                self.assertEqual(a["ci"], ci)

    def test_helt_gron_aldre_korning_undantas_inte(self):
        self.assertNotIn("ci_undantag", self.lage(self.svit(10, 100) + self.svit(11, 200)))

    def test_avbrott_utan_full_gron_senare_korning_ar_rod_ci(self):
        gammal = self.svit(10, 100, self.VANTADE)
        ofullstandig = [r for r in self.svit(11, 200) if r["name"] != self.VAXEL]
        fall = {
            "ingen senare körning": [],
            "den senare är röd": self.svit(11, 200, {self.KLIENT: "failure"}),
            "den senare är avbruten": self.svit(11, 200, {self.KLIENT: "cancelled"}),
            "den senare saknar ett prov": ofullstandig,
            "den senare pågår": self.svit(11, 200, status="in_progress", conclusion=None),
            "den senare blev klar efter mergen": self.svit(11, 200, completed_at="2026-11-06T15:00:01Z"),
            "den senare gäller annan head": self.svit(11, 200, head_sha="c" * 40),
            "den senare kommer från annan app": self.svit(11, 200, app={"id": 1}),
            "den gröna är äldre": self.svit(11, 50),
        }
        for namn, senare in fall.items():
            with self.subTest(namn):
                self.assertEqual(self.lage(gammal + senare)["ci"], "rod")

    G0 = "G0 till X6 och planeringsclaim på PG16"
    G0_ERSATT = {"annotation_level": "failure", "message":
                 "Canceling since a higher priority waiting request for zeus-g0-repokvitto-575 exists"}

    @classmethod
    def g0(cls, sid, start, utfall="success", **andra):
        gemensamt = {"head_sha": HEAD, "app": {"id": 15368}, "check_suite": {"id": sid}, "status": "completed",
                     "started_at": "2026-11-06T14:00:00Z", "completed_at": "2026-11-06T14:01:00Z"}
        if utfall == "cancelled":  # ersättaren startar först när det avbrutna jobbet är slut
            gemensamt.update(started_at="2026-11-06T13:58:00Z", completed_at="2026-11-06T13:59:00Z")
        return [{**gemensamt, "id": start, "name": cls.G0, "conclusion": utfall, **andra},
                {**gemensamt, "id": start + 1, "name": "Vattensidans avläsning", "conclusion": "skipped"}]

    def test_ersatt_g0_svit_ar_inte_rod_ci(self):
        # #1850: G0-körningen avbröts av en nyare på samma head, som gick igenom.
        bas, avbruten = self.svit(11, 200), self.g0(20, 300, "cancelled")
        annot = {self.G0: [self.G0_ERSATT, self.VARNING, self.AVBROTS]}
        a = self.lage(bas + avbruten + self.g0(21, 400), annot)
        self.assertTrue(a["auto"], a["skal"])
        self.assertEqual((a["ci"], a["ci_undantag"]), ("gron", {"ersatt": [300, 301]}))
        grans = {"annotation_level": "failure", "message": "The job has exceeded the maximum execution time of 30m0s"}
        annan = {**self.G0_ERSATT, "message": self.G0_ERSATT["message"].replace("575", "576")}
        for namn, texter in (("tidsgräns", [grans, self.AVBROTS]), ("båda", [self.G0_ERSATT, grans]),
                             ("för hand", [self.AVBROTS]), ("annan PR", [annan]), ("utan", []),
                             ("provet föll", [self.G0_ERSATT, self.EXIT])):
            with self.subTest(namn):
                self.assertEqual(self.lage(bas + avbruten + self.g0(21, 400), {self.G0: texter})["ci"], "rod")
        for namn, senare in (("ingen senare", []), ("senare röd", self.g0(21, 400, "failure")),
                             ("senare överhoppad", self.g0(21, 400, "skipped")),
                             ("senare avbruten", self.g0(21, 400, "cancelled")),
                             ("klar efter mergen", self.g0(21, 400, completed_at="2026-11-06T15:00:01Z")),
                             ("klar samma sekund som mergen", self.g0(21, 400, completed_at="2026-11-06T15:00:00Z")),
                             ("klar före den avbrutna startade, högre id", self.g0(
                                 21, 400, started_at="2026-11-06T13:50:00Z", completed_at="2026-11-06T13:53:00Z")),
                             ("startade innan den avbrutna var slut", self.g0(21, 400, started_at="2026-11-06T13:58:30Z")),
                             ("saknar starttid", self.g0(21, 400, started_at=None)),
                             ("annan head", self.g0(21, 400, head_sha="c" * 40)),
                             ("den gröna är äldre", self.g0(19, 250))):
            with self.subTest(namn):
                self.assertEqual(self.lage(bas + avbruten + senare, annot)["ci"], "rod")
        with self.subTest("den avbrutna saknar sluttid"):
            self.assertEqual(self.lage(bas + self.g0(20, 300, "cancelled", completed_at=None) + self.g0(21, 400), annot)["ci"], "rod")
        with self.subTest("den avbrutna startade efter mergen"):
            sen = self.g0(20, 300, "cancelled", started_at="2026-11-06T15:30:00Z", completed_at="2026-11-06T15:31:00Z")
            self.assertEqual(self.lage(bas + sen + self.g0(21, 400), annot)["ci"], "rod")
        with self.subTest("ett verkligt fel döljs inte"):
            self.assertEqual(self.lage(bas + self.g0(20, 300, "failure") + self.g0(21, 400), annot)["ci"], "rod")

    def test_annan_pr_med_samma_head_ger_inget_undantag(self):
        # Codex 30/12: en grön körning för #576 får inte ersätta den avbrutna för #575 på samma head.
        # Granskningen av #1896: PR:er byter head, och en stängd PR på en annan gren syns inte via commiten (#1736/#1738).
        sviter = ("GET", GH + "/commits/" + HEAD + "/check-suites?per_page=100&page=1")
        per_gren = ("GET", GH + "/pulls?state=all&head=Carneteg%3Aclaude%2Fx&per_page=100&page=1")

        def pa_gren(skapad, stangd, sha=HEAD):
            return {per_gren: (200, [{"number": 575, "head": {"sha": HEAD}, "created_at": "2026-11-06T13:00:00Z"},
                                     {"number": 576, "head": {"sha": sha}, "created_at": skapad, "closed_at": stangd}])}

        def grenar(**andra):
            return {sviter: (200, {"check_suites": [{"id": i, "head_branch": andra.get("s%d" % i, "claude/x")}
                                                    for i in range(1, 30) if andra.get("s%d" % i, "x")]})}
        fork = json.loads(json.dumps(bk_a_svar()[("GET", GH + "/pulls/575")]))
        fork[1]["head"]["repo"]["full_name"] = "annan/Project-Zeus"
        g0 = self.svit(11, 200) + self.g0(20, 300, "cancelled") + self.g0(21, 400)
        kontrakt = self.svit(10, 100, self.VANTADE) + self.svit(11, 200)
        roda = (("ersättaren på annan gren", grenar(s21="claude/y", s11="claude/y")),
                ("den avbrutna på annan gren", grenar(s20="claude/y", s10="claude/y")),
                ("sviten saknas", grenar(s21=None, s11=None)),
                ("sviterna oläsbara", {sviter: (403, {})}),
                ("PR-listan oläsbar", {per_gren: (403, {})}),
                ("annan PR öppen på grenen", pa_gren("2026-11-06T13:30:00Z", None)),
                ("annan PR öppen, har bytt head", pa_gren("2026-11-06T13:30:00Z", None, "d" * 40)),
                ("annan PR stängd under körningarna", pa_gren("2026-11-06T13:30:00Z", "2026-11-06T14:00:00Z")),
                ("fork", {("GET", GH + "/pulls/575"): (200, fork[1])}))
        # #1790: en senare PR på samma gren rör inte de gamla körningarna, och pull_requests visar bara öppna PR:er.
        grona = (("ingen annan", {}), ("skapad efteråt", pa_gren("2026-11-07T08:00:00Z", None)),
                 ("stängd innan", pa_gren("2026-11-05T08:00:00Z", "2026-11-06T09:00:00Z")))
        for sort, runs, annot in (("G0", g0, {self.G0: [self.G0_ERSATT]}), ("Kontrakt", kontrakt, None)):
            runs = [{**r, "pull_requests": [{"number": 577, "head": {"sha": "d" * 40}}]} for r in runs]
            for ci, fall in (("rod", roda), ("gron", grona)):
                for namn, andra in fall:
                    with self.subTest(sort=sort, fall=namn):
                        a = self.lage(runs, annot, andra)
                        self.assertEqual((a["ci"], "ci_undantag" in a), (ci, ci == "gron"))

    def test_kontrakt_som_ersatts_kraver_ratt_tidsordning(self):
        gammal = self.svit(10, 100, self.VANTADE)
        for namn, tider in (("klar före den avbrutna startade", ("2026-11-06T13:40:00Z", "2026-11-06T13:50:00Z")),
                            ("startade innan den avbrutna var slut", ("2026-11-06T13:59:59Z", "2026-11-06T14:10:00Z")),
                            ("saknar starttid", (None, "2026-11-06T14:10:00Z")),
                            ("klar samma sekund som mergen", ("2026-11-06T14:01:00Z", "2026-11-06T15:00:00Z"))):
            with self.subTest(namn):
                ny = self.svit(11, 200, started_at=tider[0], completed_at=tider[1])
                self.assertNotIn("ersatt", self.lage(gammal + ny).get("ci_undantag", {}))

    def test_ersatta_jobbet_finns_i_ett_enda_workflow(self):
        # Jobbet känns igen på namnet. Ett namnbyte, eller samma namn i ett annat workflow, ska märkas här.
        texter = {f.name: f.read_text(encoding="utf-8") for f in (REPO / ".github" / "workflows").glob("*.y*ml")}
        for namn, grupp in v.ERSATTS_AV_SIG_SJALVA.items():
            filer = [f for f, t in texter.items() if re.search(r"name: *[\"']?" + re.escape(namn), t)]
            self.assertEqual(len(filer), 1, (namn, filer))
            self.assertIn("group: " + grupp.replace("%d", "${{ github.event.pull_request.number }}"), texter[filer[0]])

    def test_lagesrapport_som_mergen_startade_ar_inte_vantande_ci(self):
        efter = {"name": "vakt", "id": 300, "head_sha": HEAD, "app": {"id": 15368}, "check_suite": {"id": 12},
                 "status": "in_progress", "conclusion": None, "started_at": "2026-11-06T15:00:05Z"}
        a = self.lage(self.svit(11, 200) + [efter])
        self.assertTrue(a["auto"], a["skal"])
        self.assertEqual((a["ci"], a["ci_ra"], a["ci_undantag"]), ("gron", "vantar", {"efter merge": [300]}))
        for namn, andrat in (("startade före mergen", {"started_at": "2026-11-06T14:59:59Z"}),
                             ("saknar starttid", {"started_at": None}),
                             ("obligatoriskt prov", {"name": self.KONTRAKT}),
                             ("okänt jobb", {"name": "nytt prov"}),
                             ("annan app", {"app": {"id": 1}})):
            with self.subTest(namn):
                self.assertEqual(self.lage(self.svit(11, 200) + [{**efter, **andrat}])["ci"], "vantar")

    def test_checks_utan_lasratt_ger_fraga(self):
        self.assert_inte_auto(bk_a_svar({("GET", GH + "/commits/" + HEAD + "/check-runs?per_page=100&page=1"):
                                           (403, {"message": "Resource not accessible by integration"})}), "HTTP 403")

    def assert_ack_metadata_absent(self, svar, _old_reason):
        _, http, _ = kor(svar)
        result = auto_av(http)
        self.assertIsNone(result['ack_sha'])
        self.assertFalse(any('ingen rad' in x or 'före mergen' in x for x in result['skal']))
        return result

    def test_ack_kraver_exakt_head_betrodd_forfattare_och_inget_nack(self):
        kom = "/issues/575/comments?per_page=100&page=1"
        fall = [
            ("Oberoende granskning: ACK " + "d" * 40, "OWNER"),          # annan head
            ("Oberoende granskning: ACK " + HEAD[:7], "OWNER"),          # kort sha
            ("Jag säger Oberoende granskning: ACK " + HEAD, "OWNER"),    # inte en egen rad
            ("Oberoende granskning: ACK " + HEAD, "NONE"),               # inte betrodd
            ("Oberoende granskning: ACK " + HEAD, "CONTRIBUTOR"),
            ("Oberoende granskning: ACK " + HEAD.upper(), "OWNER"),      # versaler räknas inte
        ]
        fall += [
            ("```\n" + ACK + "```\n", "OWNER"),                          # i ett kodblock
            ("~~~text\n" + ACK + "~~~", "OWNER"),
        ]
        for body, assoc in fall:
            with self.subTest(body=body, assoc=assoc):
                self.assert_ack_metadata_absent(bk_a_svar({("GET", GH + kom): (200, [
                    {"body": body, "author_association": assoc, "user": {"login": "x"},
                     "created_at": "2026-11-06T14:00:00Z"}])}), "ingen rad")
        # Indraget kodblock (fyra blanksteg eller tabb) och HTML-kommentarer räknas inte.
        for body in ("Logg:\n\n    Oberoende granskning: ACK " + HEAD + "\n",
                     "\tOberoende granskning: ACK " + HEAD,
                     "<!--\nOberoende granskning: ACK " + HEAD + "\n-->",
                     "<!-- Oberoende granskning: ACK " + HEAD + " -->",
                     "Text\n<!--\nOberoende granskning: ACK " + HEAD + "\n"):
            with self.subTest(body=body):
                self.assert_ack_metadata_absent(bk_a_svar({("GET", GH + kom): (200, [
                    {"body": body, "author_association": "OWNER", "user": {"login": "x"},
                     "created_at": "2026-11-06T14:00:00Z"}])}), "ingen rad")
        # Upp till tre blanksteg och text efter en HTML-kommentar räknas.
        for body in ("   Oberoende granskning: ACK " + HEAD, "<!-- dold -->\nOberoende granskning: ACK " + HEAD):
            with self.subTest(body=body):
                kod, http, _ = kor(bk_a_svar({("GET", GH + kom): (200, [
                    {"body": body, "author_association": "OWNER", "user": {"login": "x"},
                     "created_at": "2026-11-06T14:00:00Z"}])}))
                self.assertIs(auto_av(http)["auto"], True, auto_av(http)["skal"])
        # En ACK-kommentar som redigerats efter mergen räknas inte (updated_at).
        for upd in ("2026-11-06T15:00:00Z", "2026-11-06T16:00:00Z"):
            with self.subTest(updated_at=upd):
                self.assert_ack_metadata_absent(bk_a_svar({("GET", GH + kom): (200, [
                    {"body": ACK, "author_association": "OWNER", "user": {"login": "x"},
                     "created_at": "2026-11-06T14:00:00Z", "updated_at": upd}])}), "före mergen")
        kod, http, _ = kor(bk_a_svar({("GET", GH + kom): (200, [
            {"body": ACK, "author_association": "OWNER", "user": {"login": "x"},
             "created_at": "2026-11-06T14:00:00Z", "updated_at": "2026-11-06T14:59:59Z"}])}))
        self.assertIs(auto_av(http)["auto"], True, auto_av(http)["skal"])
        # ACK efter mergen, eller utan tid, räknas inte.
        for tid in ("2026-11-06T15:00:01Z", "2026-11-06T15:00:00Z", None):
            with self.subTest(tid=tid):
                self.assert_ack_metadata_absent(bk_a_svar({("GET", GH + kom): (200, [
                    {"body": ACK, "author_association": "OWNER", "user": {"login": "x"}, "created_at": tid}])}), "före mergen")
        # En review med begärda ändringar eller som avfärdats är inget ACK.
        for state in ("CHANGES_REQUESTED", "DISMISSED"):
            with self.subTest(state=state):
                self.assert_ack_metadata_absent(bk_a_svar({("GET", GH + kom): (200, []), ("GET", GH + "/pulls/575/reviews?per_page=100&page=1"):
                    (200, [{"body": ACK, "state": state, "author_association": "OWNER", "user": {"login": "r"},
                            "submitted_at": "2026-11-06T14:00:00Z"}])}), "ingen rad")
        # Text före och efter kodblocket räknas.
        kod, http, _ = kor(bk_a_svar({("GET", GH + kom): (200, [
            {"body": "```\nlogg\n```\n" + ACK, "author_association": "OWNER", "user": {"login": "x"},
             "created_at": "2026-11-06T14:00:00Z"}])}))
        self.assertIs(auto_av(http)["auto"], True, auto_av(http)["skal"])
        # Ett NACK för samma head vinner, också efter ett ACK.
        self.assert_inte_auto(bk_a_svar({("GET", GH + kom): (200, [
            {"body": ACK, "author_association": "OWNER", "user": {"login": "a"}, "created_at": "2026-11-06T14:00:00Z"},
            {"body": "Oberoende granskning: NACK " + HEAD, "author_association": "MEMBER", "user": {"login": "b"}}])}), "NACK")
        # ACK i en review räcker.
        kod, http, _ = kor(bk_a_svar({("GET", GH + kom): (200, []), ("GET", GH + "/pulls/575/reviews?per_page=100&page=1"):
                                        (200, [{"body": ACK, "state": "APPROVED", "author_association": "COLLABORATOR",
                                                "user": {"login": "r"}, "submitted_at": "2026-11-06T14:00:00Z"}])}))
        self.assertIs(auto_av(http)["auto"], True, auto_av(http)["skal"])
        self.assertEqual(auto_av(http)["ack_av"], "r")

    def granskning(self, *kommentarer):
        """Bedömningens granskning med de givna kommentarerna."""
        kod, http, logg = kor(bk_a_svar({("GET", GH + "/issues/575/comments?per_page=100&page=1"): (200, list(kommentarer))}))
        self.assertEqual(kod, 0, logg)
        return auto_av(http).get("granskning")

    @staticmethod
    def kommentar(body, tid="2026-11-06T14:00:00Z", assoc="OWNER", forbehall="\n\nFörbehåll: inga", **mer):
        return {"body": body + forbehall, "author_association": assoc, "user": {"login": "x"}, "created_at": tid,
                "html_url": "https://github.com/Carneteg/Project-Zeus/pull/575#issuecomment-1", **mer}

    def test_fristaende_godkannande_pa_exakt_head_blir_bevis(self):
        for body in ("Fristående granskning: **GODKÄNN** på exakt head `%s` mot main `adf78462`." % HEAD,
                     "**GODKÄNN** på exakt head `%s`. Fristående, skrivskyddad granskare." % HEAD,
                     "GODKÄNN\n\nRunda 2/3 · Fristående underagent\nHead `%s` mot bas `%s`" % (HEAD, "c" * 40),
                     "## Granskningsrunda 3/3: GODKÄNN\n\n- **Sha:** `%s` (bas main `%s`)\n- Fristående läsare" % (HEAD, "c" * 40)):
            with self.subTest(body=body):
                self.assertEqual(self.granskning(self.kommentar(body)), {
                    "utfall": "godkand", "head_sha": HEAD, "skriven_at": "2026-11-06T14:00:00Z", "obligatoriska": True,
                    "url": "https://github.com/Carneteg/Project-Zeus/pull/575#issuecomment-1"})

    def test_utan_raden_om_forbehall_ar_det_inget_ja(self):
        ja = "Fristående granskning: GODKÄNN på exakt head " + HEAD
        for rad in ("", "\n\nVänta med merge tills kedjan är grön.", "\n\nStoppa mergen.", "\n\nMåste rättas före merge.",
                    "\n\nFörbehåll: rätta rad 3", "\n\nFörbehåll: inga utom rad 3", "\n\nFörbehåll: inga, men vänta",
                    "\n\nInga förbehåll nämnda", "\n\n> Förbehåll: inga", "\n\n```\nFörbehåll: inga\n```",
                    "\n\nSkriv raden Förbehåll: inga"):
            with self.subTest(rad=rad):
                self.assertIsNone(self.granskning(self.kommentar(ja, forbehall=rad)))
        for rad in ("\n\n**Förbehåll:** inga.", "\n- Förbehåll: inga\n\nMer text."):
            with self.subTest(rad=rad):
                self.assertIsNotNone(self.granskning(self.kommentar(ja, forbehall=rad)))

    def test_granskning_som_inte_ar_styrkt_ger_inget_bevis(self):
        ja = "Fristående granskning: GODKÄNN på exakt head " + HEAD
        fall = {
            "ingen kommentar": [],
            "annan head": [self.kommentar(ja.replace(HEAD, "d" * 40))],
            "annan head först": [self.kommentar("Fristående: GODKÄNN på %s, tidigare %s" % ("d" * 40, HEAD))],
            "kort sha": [self.kommentar(ja.replace(HEAD, HEAD[:8]))],
            "inte fristående": [self.kommentar("GODKÄNN på exakt head " + HEAD)],
            "obetrodd": [self.kommentar(ja, assoc="NONE")],
            "vid mergen": [self.kommentar(ja, tid="2026-11-06T15:00:00Z")],
            "ändrad efter mergen": [self.kommentar(ja, updated_at="2026-11-06T16:00:00Z")],
            "utan tid": [self.kommentar(ja, tid=None)],
            "efter rättning": [self.kommentar(ja.replace("GODKÄNN", "GODKÄNN EFTER RÄTTNING"))],
            "saknas": [self.kommentar(ja.replace("GODKÄNN", "GODKÄNN saknas"))],
            "inget godkännande": [self.kommentar(ja.replace("GODKÄNN", "inget GODKÄNN"))],
            "nej först": [self.kommentar("Fristående: UNDERKÄNN, blir GODKÄNN senare. " + HEAD)],
            "utan godkännande": [self.kommentar("Fristående granskning: runda 3/3 är slut utan GODKÄNN. Ny head " + HEAD)],
            "utan, som rubrik": [self.kommentar("Fristående runda 3/3 är slut utan GODKÄNN.\n\n" + HEAD)],
            "väntar": [self.kommentar("Väntar på fristående GODKÄNN på " + HEAD)],
            "kan inte": [self.kommentar("Fristående granskare: kan inte ge GODKÄNN på " + HEAD)],
            "uppräkning": [self.kommentar("Fristående: svara GODKÄNN, GODKÄNN EFTER RÄTTNING eller UNDERKÄNN på " + HEAD)],
            "begäran": [self.kommentar("Begär fristående GODKÄNN på exakt head " + HEAD)],
            "återstår": [self.kommentar("Fristående granskning återstår. Behövs: GODKÄNN på " + HEAD)],
            "återkallat": [self.kommentar("Återkallar fristående GODKÄNN på " + HEAD)],
            "gäller inte": [self.kommentar(ja + " gäller inte längre")],
            "villkorat": [self.kommentar(ja + ", under förutsättning att CI blir grön")],
            "förbehåll": [self.kommentar(ja + ", men merga inte än")],
            "väntar på kön": [self.kommentar(ja + "\n\nMergas inte förrän platsen i kön är klar.")],
            "villkor": [self.kommentar(ja + "\n\n**Villkor:** rätta X före merge")],
            "kvarstående fynd": [self.kommentar(ja + "\n\nEtt blockerande fynd kvarstår.")],
            "delat": [self.kommentar("Fristående: GODKÄNN på %s för skriptet, UNDERKÄNN för migrationen" % HEAD)],
            "rubrik för annan head": [self.kommentar("GODKÄNN\n\nFristående. Head %s mot %s" % ("d" * 40, HEAD))],
            "i kodblock": [self.kommentar("```\n" + ja + "\n```")],
            "i citat": [self.kommentar("> " + ja)],
            "dold": [self.kommentar("<!-- " + ja + " -->")],
        }
        for namn, kom in fall.items():
            with self.subTest(namn):
                self.assertIsNone(self.granskning(*kom))

    def test_ett_nej_upphaver_godkannandet(self):
        ja = self.kommentar("Fristående granskning: GODKÄNN på exakt head " + HEAD)
        for text in ("UNDERKÄNN " + HEAD, "ÄNDRA på " + HEAD[:8], "ÅTGÄRDA först", "GODKÄNN EFTER RÄTTNING " + HEAD, "Underkänd.",
                     "UNDERKÄNN. Felet finns mot main adf7846", "UNDERKÄNN. CI-körning 42469358676, 20261229", "UNDERKÄNN 20261229", "NACK", "UNDERKÄNN: 373769de tappar spärren",
                     "INTE GODKÄND på " + HEAD, "EJ GODKÄNT på 44718b9b", "**Inte godkänd.**", "**Ändra**", "Åtgärda", "underkänd",
                     "Granskningen gäller inte längre", "Jag återkallar godkännandet"):
            for tid in ("2026-11-06T14:00:00Z", "2026-11-06T14:30:00Z", "2026-11-06T18:00:00Z"):
                with self.subTest(text=text, tid=tid):
                    self.assertIsNone(self.granskning(ja, self.kommentar(text, tid=tid)))
        # En äldre kommentar som senare ändras till ett nej räknas från ändringen.
        self.assertIsNone(self.granskning(ja, self.kommentar("UNDERKÄNN", tid="2026-11-06T13:00:00Z", updated_at="2026-11-06T14:30:00Z")))
        self.assertIsNone(self.granskning(ja, self.kommentar("UNDERKÄNN", tid=None)))
        # Varje senare betrodd kommentar före mergen upphäver jaet, även utan ett känt nej (#1586, #1731). En utomståendes gör det inte.
        for text in ("Koden är ren, men jag mergar den inte nu.", "Utlåtande: inte klar för merge. Ett blockerande fynd.", "Klart.", ""):
            with self.subTest(text=text):
                self.assertIsNone(self.granskning(ja, self.kommentar(text, tid="2026-11-06T14:30:00Z")))
        self.assertIsNotNone(self.granskning(ja, self.kommentar("Förhandsvisning klar", tid="2026-11-06T14:30:00Z", assoc="NONE")))
        self.assertIsNotNone(self.granskning(ja, self.kommentar("Mergad.", tid="2026-11-06T15:30:00Z")))
        # Ett nej på samma version står kvar även när någon annan sedan säger ja.
        self.assertIsNone(self.granskning(self.kommentar("UNDERKÄNN " + HEAD[:8], tid="2026-11-06T13:00:00Z"), ja))
        nej = {"body": "Underkänd.", "state": "CHANGES_REQUESTED", "commit_id": HEAD, "author_association": "OWNER",
               "submitted_at": "2026-11-06T13:00:00Z"}
        self.assertIsNone(v.fristaende([nej, ja], HEAD, "2026-11-06T15:00:00Z"))
        # Ett äldre nej på en annan version hindrar inte ett senare ja. Vilken version ett nytt nej nämner spelar ingen roll.
        self.assertIsNotNone(self.granskning(self.kommentar("UNDERKÄNN " + "d" * 40, tid="2026-11-06T13:00:00Z"), ja))
        self.assertIsNone(self.granskning(ja, self.kommentar("ÄNDRA på " + "d" * 40, tid="2026-11-06T14:30:00Z")))

    def test_lang_kommentar_lases_snabbt(self):
        for text in ("\n" * 65000, "`" * 65000, "fristående" + " \n" * 32000, "Granskningsrunda 1/3 (" * 2900, "godkänn" + " " * 64000, "villkor" * 9000):
            start = time.monotonic()
            self.assertIsNone(v._utlatande({"body": text}, HEAD))
            self.assertLess(time.monotonic() - start, 2)

    def test_granskning_kraver_alla_filer_och_obligatoriska_prov(self):
        ja = self.kommentar("Fristående granskning: GODKÄNN på exakt head " + HEAD)
        runs = [{"name": n, "status": "completed", "conclusion": "success", "completed_at": "2026-11-06T14:20:00Z"}
                for n in v.kvalitet.REQUIRED]
        merged = "2026-11-06T15:00:00Z"
        self.assertTrue(v.obligatoriska_grona(runs, merged))
        for i in range(len(runs)):
            self.assertFalse(v.obligatoriska_grona(runs[:i] + runs[i + 1:], merged))
            for andring in ({"conclusion": "failure"}, {"conclusion": "skipped"}, {"status": "in_progress", "conclusion": None},
                            {"completed_at": "2026-11-06T15:00:01Z"}, {"completed_at": None}):
                self.assertFalse(v.obligatoriska_grona(runs[:i] + [dict(runs[i], **andring)] + runs[i + 1:], merged))
        svar = bk_a_svar({("GET", GH + "/issues/575/comments?per_page=100&page=1"): (200, [ja])})
        svar[("GET", GH + "/pulls/575")][1]["changed_files"] = 99
        self.assertIsNone(auto_av(kor(svar)[1])["granskning"])

    def test_inte_squash_ger_fraga(self):
        # Merge-commit med två föräldrar.
        self.assert_inte_auto(bk_a_svar({("GET", GH + "/commits/" + SHA): (200, {"parents": [{"sha": FORALDER}, {"sha": HEAD}]})}),
                              "inte en squash")
        # Rebase-merge: föräldern hör till samma PR.
        self.assert_inte_auto(bk_a_svar({("GET", GH + "/commits/" + FORALDER + "/pulls"): (200, [pr(575, sha=FORALDER)])}),
                              "rebase")
        # Pushen är inte PR:ens merge-commit.
        svar = bk_a_svar()
        svar[("GET", GH + "/pulls/575")][1]["merge_commit_sha"] = "1" * 40
        self.assert_inte_auto(svar, "inte PR:ens merge-commit")

    def test_squash_kraver_githubs_squashform(self):
        """Qodo (#578): squash kräver bevis; en merge-commit utan " (#N)" sist i rubriken eller lika med head ger ingen auto."""
        for medd in ("Cockpit: ny ruta", "Cockpit: ny ruta (#574)", "Cockpit (#575): ny ruta", "", "Cockpit: ny ruta(#575)"):
            with self.subTest(medd=medd):
                self.assert_inte_auto(bk_a_svar({("GET", GH + "/commits/" + SHA): (200, {
                    "sha": SHA, "parents": [{"sha": FORALDER}], "commit": {"message": medd}})}), "squashform")
        svar = bk_a_svar()
        svar[("GET", GH + "/pulls/575")][1]["head"]["sha"] = SHA
        for del_ in ("/check-runs?per_page=100&page=1", "/statuses?per_page=100&page=1"):
            svar[("GET", GH + "/commits/" + SHA + del_)] = svar[("GET", GH + "/commits/" + HEAD + del_)]
        self.assert_inte_auto(svar, "PR:ens head")
        # Antal commits saknas: inget bevis.
        svar = bk_a_svar()
        del svar[("GET", GH + "/pulls/575")][1]["commits"]
        self.assert_inte_auto(svar, "antal commits saknas")

    def en_commit(self, pr_medd, pr_sha="c" * 40, merge_medd="Cockpit: ny ruta (#575)"):
        svar = bk_a_svar({("GET", GH + "/commits/" + SHA): (200, {
            "sha": SHA, "parents": [{"sha": FORALDER}], "commit": {"message": merge_medd},
            "files": [{"filename": "sites-admin/v3/src/js/60-cockpit.js"}]}),
            ("GET", GH + "/pulls/575/commits?per_page=100&page=1"): (200, [
                {"sha": pr_sha, "commit": {"message": pr_medd}}])})
        svar[("GET", GH + "/pulls/575")][1]["commits"] = 1
        del svar[("GET", GH + "/commits/" + FORALDER + "/pulls")]
        return svar

    def test_en_commit_squash_ger_auto(self):
        """GitHubs squash av en PR med en commit lägger till " (#N)" i rubriken: meddelandet skiljer sig."""
        kod, http, _ = kor(self.en_commit("Cockpit: ny ruta"))
        self.assertIs(auto_av(http)["auto"], True, auto_av(http)["skal"])
        self.assertIs(auto_av(http)["squash"], True)
        kod, http, _ = kor(self.en_commit("Cockpit: ny ruta\n\nmer text", merge_medd="Ny rubrik (#575)\n\nmer text"))
        self.assertIs(auto_av(http)["auto"], True, auto_av(http)["skal"])

    def test_en_commit_rebase_ger_ingen_auto(self):
        """Qodo High (#578): en rebase-merge av en PR med en commit ser ut som en squash (en förälder, föräldern hör
        inte till PR:en). Rebase behåller meddelandet, så det räknas inte som squash."""
        a = self.assert_inte_auto(self.en_commit("Cockpit: ny ruta (#575)"), "kan vara en rebase-merge")
        self.assertIs(a["squash"], False)
        # CRLF eller blanktecken sist ändrar inget.
        self.assert_inte_auto(self.en_commit("Cockpit: ny ruta (#575)\r\n"), "kan vara en rebase-merge")
        # PR:ens commit är själva merge-commiten (snabbspolning), eller utan meddelande: ingen auto.
        self.assert_inte_auto(self.en_commit("Cockpit: ny ruta", pr_sha=SHA), "kan vara en rebase-merge")
        self.assert_inte_auto(self.en_commit(""), "kan vara en rebase-merge")
        # PR:ens commits går inte att läsa: ingen auto.
        svar = self.en_commit("Cockpit: ny ruta")
        svar[("GET", GH + "/pulls/575/commits?per_page=100&page=1")] = (502, {"message": "nere"})
        self.assert_inte_auto(svar, "kunde inte läsas")

    def test_utan_auto_flaggan_ger_aldrig_auto(self):
        """Reserven i workflowet: skriptet från den nya commiten (--utan-auto) rapporterar alltid utan auto."""
        kod, http, logg = kor(bk_a_svar(), argv=["--utan-auto"])
        self.assertEqual(kod, 0, logg)
        a = auto_av(http)
        self.assertIs(a["auto"], False)
        self.assertIn(v.UTAN_AUTO_SKAL, a["skal"])
        self.assertEqual(http.anrop[-1][3]["p_pr"], 575)
        self.assertEqual(kor(bk_a_svar(), argv=["--annat"])[0], 2)

    def test_bedomningsfel_stoppar_inte_rapporten(self):
        svar = bk_a_svar()
        del svar[("GET", GH + "/issues/575/comments?per_page=100&page=1")]  # FalskHttp kastar KeyError
        kod, http, logg = kor(svar)
        self.assertEqual(kod, 0, logg)
        self.assertIs(auto_av(http)["auto"], False)
        self.assertIn("bedömningen misslyckades", auto_av(http)["skal"][0])

    def test_utan_246_i_databasen_rapporteras_med_tre_argument(self):
        class TvaSvar(FalskHttp):
            def __call__(self, req, timeout=None):
                if req.full_url == RPC and b"p_auto" in (req.data or b""):
                    self.anrop.append(("POST", RPC, {}, json.loads(req.data)))
                    raise urllib.error.HTTPError(RPC, 404, "fel", {}, io.BytesIO(json.dumps(
                        {"code": "PGRST202", "message": "Could not find the function"}).encode()))
                return super().__call__(req, timeout)
        http = TvaSvar(bk_a_svar())
        env = {"GITHUB_TOKEN": "gh-token", "SUPABASE_URL": "https://zeus.example/", "SUPABASE_SERVICE_ROLE_KEY": NYCKEL,
               "GITHUB_SHA": SHA}
        with mock.patch.dict(os.environ, env), mock.patch.object(v.urllib.request, "urlopen", http), \
                redirect_stdout(io.StringIO()), redirect_stderr(io.StringIO()):
            self.assertEqual(v.main([]), 0)
        rpc = [a[3] for a in http.anrop if a[1] == RPC]
        self.assertEqual(len(rpc), 2)
        self.assertIn("p_auto", rpc[0])
        self.assertEqual(rpc[1], {"p_sha": SHA, "p_pr": 575, "p_merged_by": "Carneteg"})

    def test_annat_rpc_fel_faller_inte_tillbaka(self):
        kod, http, logg = kor(bk_a_svar({("POST", RPC): (401, {"code": "42501", "message": "bara mergevakten rapporterar"})}))
        self.assertEqual(kod, 1)
        self.assertEqual(len([a for a in http.anrop if a[1] == RPC]), 1)
        self.assertNotIn(NYCKEL, logg)

    def test_push_utan_pr_far_ingen_bedomning(self):
        kod, http, _ = kor({("GET", GH + "/commits/" + SHA + "/pulls"): (200, []), ("POST", RPC): (200, 1)})
        self.assertEqual(kod, 0)
        self.assertNotIn("p_auto", http.anrop[-1][3])

    def test_c_listan_foljer_autonomi(self):
        """Varje fil som C-listan i docs/zeus/AUTONOMI.md nämner med sökväg står i skriptets C-lista."""
        text = (REPO / "docs" / "zeus" / "AUTONOMI.md").read_text(encoding="utf-8")
        avsnitt = text[text.index("**C-listan.**"):text.index("### BK-B")]
        namn = set(re.findall(r"`([^`\s]+\.(?:md|py|yml|json)|[^`\s]+/)`", avsnitt))
        self.assertGreater(len(namn), 15)
        for n in sorted(namn):
            with self.subTest(namn=n):
                self.assertIsNotNone(v.c_orsak(n if not n.endswith("/") else n + "x.txt"), n)
        for ok in ("sites-admin/v3/src/js/60-cockpit.js", "docs/zeus/builds/O7b.md", "docs/reviews/MIGRATION-244-DRIFT.md",
                   "tests/test_contracts.py", "sites-admin/src/css/00-tokens.css", "cloud/pipeline.py"):
            self.assertIsNone(v.c_orsak(ok), ok)


# ---------------------------------------------------------------- #35: undantaget för workflows

PIN = "11d5960a326750d5838078e36cf38b85af677262"
VANLIG_WF = """name: Lint
on:
  pull_request:
  push:
    branches: [main]
permissions:
  contents: read
jobs:
  lint:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@%s
        with:
          persist-credentials: false
      - run: python3 -m pyflakes cloud/
""" % PIN
WF = ".github/workflows/zeus-lint.yml"
WF_PATCH = "@@ -1 +1 @@\n-# a\n+# b"
# En grind som lyssnar på namn (som zeus-agarbeslut.yml och zeus-github-settlement.yml).
LYSSNARE = """name: Grind
on:
  workflow_run:
    workflows: ['Kontrakt', 'Zeus project build']
    types: [completed]
permissions: {}
jobs:
  g:
    runs-on: ubuntu-latest
    steps:
      - run: echo
"""
ANNAN = """name: Annan workflow
on: push
permissions: {}
jobs:
  a:
    runs-on: ubuntu-latest
    steps:
      - run: echo
"""


def wf(namn=WF, status="modified", patch=WF_PATCH, **extra):
    return dict({"filename": namn, "status": status, "patch": patch}, **extra)


def alla(text=VANLIG_WF, namn=WF):
    """Alla workflows på samma sha: kandidaten, en grind som lyssnar och en annan workflow."""
    return {namn: text, ".github/workflows/zeus-agarbeslut.yml": LYSSNARE, ".github/workflows/annan.yml": ANNAN}


def orsak(text, patch=WF_PATCH, namn=WF):
    return v.workflow_orsak(wf(namn, patch=patch), text, alla(text, namn))


def innehall_svar(filer, ref=SHA):
    import base64
    svar = {("GET", GH + "/contents/.github/workflows?ref=%s" % ref): (200, [
        {"type": "file", "path": p, "name": p.rsplit("/", 1)[1]} for p in filer])}
    for namn, text in filer.items():
        svar[("GET", GH + "/contents/%s?ref=%s" % (namn, ref))] = (200, {
            "type": "file", "path": namn, "encoding": "base64", "content": base64.b64encode(text.encode()).decode()})
    return svar


INGEN = re.compile(r"(?!)")
# Utan PyYAML (som setup-python i zeus-quality.yml) är varje workflow C; proven för BK-A och strukturen kräver tolken.
KRAV_YAML = unittest.skipIf(v.yaml is None, "PyYAML saknas: varje workflow är C (test_utan_pyyaml_ar_varje_workflow_c)")
# Varje bypass i granskningen av 6ed23c93 (scratchpad/g35prov/prov.py) och #35:s M1, L1-L4.
BYPASS = {
    "secrets via \\x73-escape": VANLIG_WF + '        env:\n          K: "${{ \\x73ecrets.ZEUS_KEY }}"\n',
    "toJSON(secrets) via \\u0073": VANLIG_WF + '        env:\n          K: "${{ toJSON(\\u0073ecrets) }}"\n',
    "toJSON(secrets) klartext": VANLIG_WF + '        env:\n          K: "${{ toJSON(secrets) }}"\n',
    "secrets: inherit escapad nyckel": VANLIG_WF.replace(
        "jobs:\n  lint:\n", 'jobs:\n  ext:\n    uses: org/repo/.github/workflows/x.yml@main\n'
                            '    "\\x73ecrets": inherit\n  lint:\n'),
    "pull_request_target escapad": VANLIG_WF.replace("  pull_request:\n", '  "\\x70ull_request_target":\n'),
    "jobbnivå write escapad, citerad nyckel": VANLIG_WF.replace(
        "    runs-on:", '    "permissions": {"contents": "\\x77rite"}\n    runs-on:'),
    "jobbnivå \\x70ermissions": VANLIG_WF.replace(
        "    runs-on:", '    "\\x70ermissions": {"contents": "\\x77rite"}\n    runs-on:'),
    "top-permissions citerad nyckel": VANLIG_WF.replace(
        "  contents: read\n", '  contents: read\n  "pull-requests": "\\x77rite"\n'),
    "radfortsättning i dubbla citattecken": VANLIG_WF + '        env:\n          K: "${{ sec\\\n  rets.X }}"\n',
    "workflow_call (L4)": VANLIG_WF.replace("  pull_request:\n", "  workflow_call:\n"),
    "extern action flytande ref (L2)": VANLIG_WF + "      - uses: evil/act@main\n",
    "extern action kort sha (L2)": VANLIG_WF + "      - uses: evil/act@11d5960\n",
    "docker-action (L2)": VANLIG_WF + "      - uses: docker://alpine:3\n",
    "checkout utan persist-credentials (L3)": VANLIG_WF.replace(
        "        with:\n          persist-credentials: false\n", ""),
    "checkout persist-credentials 'false' som sträng (L3)": VANLIG_WF.replace(
        "persist-credentials: false", "persist-credentials: 'false'"),
    "jobbnamn = obligatorisk kontroll (M1)": VANLIG_WF.replace("  lint:\n", "  lint:\n    name: Kvalitetsverifiering (681)\n"),
    "jobb-id = lyssnat namn (M1)": VANLIG_WF.replace("  lint:\n", "  kontrakt:\n"),
    "workflownamn = lyssnat namn (M1)": VANLIG_WF.replace("name: Lint", "name: Kontrakt"),
    "workflownamn = lyssnat namn, annat skiftläge (M1)": VANLIG_WF.replace("name: Lint", "name: zeus  PROJECT build"),
    "workflownamn = annan workflows namn (M1)": VANLIG_WF.replace("name: Lint", "name: Annan workflow"),
    "workflownamn med uttryck": VANLIG_WF.replace("name: Lint", "name: ${{ github.ref }}"),
    "matrix kan bygga ett kontrollnamn": VANLIG_WF.replace("    runs-on:", "    strategy:\n      matrix:\n        a: [x]\n    runs-on:"),
    "github-kontexten indexerad": VANLIG_WF + "        env:\n          K: ${{ github[format('{0}{1}', 'to', 'ken')] }}\n",
    "hela github-kontexten i if": VANLIG_WF.replace("      - run: python3", "      - if: toJSON(github) != ''\n        run: python3"),
    "ankare och alias": VANLIG_WF.replace("permissions:\n  contents: read", "permissions: &p\n  contents: read") + "env: *p\n",
    "sammanslagning <<": VANLIG_WF.replace("  contents: read\n", "  contents: read\n  <<: {actions: read}\n"),
    "tagg": VANLIG_WF.replace("contents: read", "contents: !!str read"),
    "dubbel nyckel": VANLIG_WF.replace("permissions:\n  contents: read\n",
                                       "permissions:\n  contents: read\npermissions:\n  contents: read\n"),
    "okänd toppnyckel": VANLIG_WF + "x-extra: 1\n",
    "egen runner via grupp": VANLIG_WF.replace("runs-on: ubuntu-latest", "runs-on: {group: zeus}"),
    "container med inloggning": VANLIG_WF.replace("    runs-on:", "    container: alpine\n    runs-on:"),
    "environment": VANLIG_WF.replace("    runs-on:", "    environment: zeus-drift\n    runs-on:"),
    "permissions read-all": VANLIG_WF.replace("permissions:\n  contents: read", "permissions: read-all"),
    "utan permissions": VANLIG_WF.replace("permissions:\n  contents: read\n", ""),
    "ogiltig YAML": VANLIG_WF + "  : [\n",
    # B2 (deltagranskningen av 3cd00fa5): concurrency-grupper gäller hela repot och kan avbryta grindarna.
    "concurrency på workflownivå (B2)": VANLIG_WF.replace(
        "jobs:\n", "concurrency:\n  group: zeus-merge-vakt-${{ github.sha }}\n  cancel-in-progress: true\njobs:\n"),
    "concurrency på jobbnivå (B2)": VANLIG_WF.replace(
        "    runs-on:", "    concurrency:\n      group: zeus-merge-vakt-${{ github.sha }}\n      cancel-in-progress: true\n"
                       "    runs-on:"),
    "concurrency zeus-aterstall (B2)": VANLIG_WF.replace("jobs:\n", "concurrency: zeus-aterstall\njobs:\n"),
    # Qodo High på #869: bara GitHubs egna runner-etiketter.
    "runs-on ubuntu-custom (Qodo)": VANLIG_WF.replace("runs-on: ubuntu-latest", "runs-on: ubuntu-custom"),
    "runs-on ubuntu-24.04-large (Qodo)": VANLIG_WF.replace("runs-on: ubuntu-latest", "runs-on: ubuntu-24.04-large"),
    "runs-on som lista (Qodo)": VANLIG_WF.replace("runs-on: ubuntu-latest", "runs-on: [ubuntu-latest]"),
    "runs-on labels (Qodo)": VANLIG_WF.replace("runs-on: ubuntu-latest", "runs-on: {labels: [ubuntu-latest]}"),
    "runs-on uttryck (Qodo)": VANLIG_WF.replace("runs-on: ubuntu-latest", "runs-on: ${{ vars.RUNNER }}"),
    "runs-on macos-latest (Qodo)": VANLIG_WF.replace("runs-on: ubuntu-latest", "runs-on: macos-latest"),
    "runs-on windows-latest (Qodo)": VANLIG_WF.replace("runs-on: ubuntu-latest", "runs-on: windows-latest"),
    "oavslutat uttryck (L-dd-1)": VANLIG_WF + "      - run: echo ${{ github.head_ref\n",
    "oavslutat uttryck efter ett avslutat (L-dd-1)": VANLIG_WF + "      - run: echo ${{ github.sha }} ${{ github.actor\n",
    "nästlat uttryck (L-dd-1)": VANLIG_WF + "      - run: echo ${{ github.sha ${{ github.actor }}\n",
    # Qodo Medium på #869: skriptinjektion via kontexter som kan bära text från en angripare.
    "head_commit.message i run (Qodo)": VANLIG_WF + "      - run: echo \"${{ github.event.head_commit.message }}\"\n",
    "pull_request.title i run (Qodo)": VANLIG_WF + "      - run: echo '${{ github.event.pull_request.title }}'\n",
    "head_ref i run (Qodo)": VANLIG_WF + "      - run: git checkout ${{ github.head_ref }}\n",
    "head_ref i env (Qodo)": VANLIG_WF + "        env:\n          G: ${{ github.head_ref }}\n",
    "base_ref i with (Qodo)": VANLIG_WF.replace("          persist-credentials: false\n",
                                                "          persist-credentials: false\n          ref: ${{ github.base_ref }}\n"),
    "ref_name i run (Qodo)": VANLIG_WF + "      - run: echo ${{ github.ref_name }}\n",
    "ref i env (Qodo)": VANLIG_WF + "        env:\n          R: ${{ github.ref }}\n",
    "ref i if (Qodo)": VANLIG_WF.replace("      - run: python3", "      - if: github.ref == 'refs/heads/main'\n        run: python3"),
    "actor (Qodo)": VANLIG_WF + "      - run: echo ${{ github.actor }}\n",
    "triggering_actor (Qodo)": VANLIG_WF + "      - run: echo ${{ github.triggering_actor }}\n",
    "github.event i if (Qodo)": VANLIG_WF.replace("      - run: python3",
                                                  "      - if: github.event.pull_request.title != ''\n        run: python3"),
    "inputs (Qodo)": VANLIG_WF + "      - run: echo ${{ inputs.x }}\n",
    "env-kontexten (Qodo)": VANLIG_WF + "      - run: echo ${{ env.X }}\n",
    "steps outputs (Qodo)": VANLIG_WF + "      - run: echo ${{ steps.a.outputs.x }}\n",
    "needs outputs (Qodo)": VANLIG_WF + "      - run: echo ${{ needs.a.outputs.x }}\n",
    "matrix (Qodo)": VANLIG_WF + "      - run: echo ${{ matrix.x }}\n",
    "runner.name (Qodo)": VANLIG_WF + "      - run: echo ${{ runner.name }}\n",
    "github med mellanslag (Qodo)": VANLIG_WF + "      - run: echo ${{ github . event . x }}\n",
    # L-ny-1: permissions-värden som inte är strängar.
    "permissions-värde som lista": VANLIG_WF.replace("contents: read", "contents: [read]"),
    "permissions-värde som mappning på jobbnivå": VANLIG_WF.replace(
        "    runs-on:", "    permissions:\n      contents: {a: b}\n    runs-on:"),
    # L-städningen 2026-11-17, L-69-1: ett yttre ${{ … }} i if: skalas av, men bara ett enda par i ett jobb- eller
    # steg-if; allt annat prövas som förut.
    "if: ${{ github.event }} på steg (L-69-1)": VANLIG_WF.replace(
        "      - run: python3", "      - if: ${{ github.event.pull_request.title != '' }}\n        run: python3"),
    "if: ${{ github.head_ref }} på jobb (L-69-1)": VANLIG_WF.replace(
        "    runs-on:", "    if: ${{ github.head_ref == 'x' }}\n    runs-on:"),
    "if: ${{ toJSON(github) }} (L-69-1)": VANLIG_WF.replace(
        "      - run: python3", "      - if: ${{ toJSON(github) != '' }}\n        run: python3"),
    "if: två uttryck, det andra farligt (L-69-1)": VANLIG_WF.replace(
        "      - run: python3", "      - if: ${{ github.sha }} == ${{ github.event.x }}\n        run: python3"),
    "if: nästlat i det yttre (L-69-1)": VANLIG_WF.replace(
        "      - run: python3", "      - if: ${{ ${{ github.event.x }} }}\n        run: python3"),
    "if: }} i en sträng inuti (L-69-1)": VANLIG_WF.replace(
        "      - run: python3", "      - if: ${{ github.event.x == '}}' }}\n        run: python3"),
    "if: text efter det yttre (L-69-1)": VANLIG_WF.replace(
        "      - run: python3", "      - if: ${{ github.sha == 'a' }} || github.event.x\n        run: python3"),
    "if under with skalas inte (L-69-1)": VANLIG_WF.replace(
        "          persist-credentials: false\n", "          persist-credentials: false\n          if: ${{ github.sha }}\n"),
    # L-dd-2: en referens direkt efter en siffra, ett bindestreck eller en punkt.
    "1github.event i run (L-dd-2)": VANLIG_WF + "      - run: echo ${{ 1github.event.x }}\n",
    "1github.event i if (L-dd-2)": VANLIG_WF.replace(
        "      - run: python3", "      - if: 1github.event.x\n        run: python3"),
    "1 -github.event (L-dd-2)": VANLIG_WF + "      - run: echo ${{ 1 -github.event.x }}\n",
    "1.github.event (L-dd-2)": VANLIG_WF + "      - run: echo ${{ 1.github.event.x }}\n",
    "12github.head_ref i env (L-dd-2)": VANLIG_WF + "        env:\n          K: ${{ 12github.head_ref }}\n",
    "if: ${{ 1github.event }} (L-dd-2)": VANLIG_WF.replace(
        "      - run: python3", "      - if: ${{ 1github.event.x }}\n        run: python3"),
    # L-dd-3: vars.X bara i jobb- och steg-if och i env; en token med variables: write kan sätta värdet.
    "vars i run (L-dd-3)": VANLIG_WF + "      - run: echo ${{ vars.X }}\n",
    "VARS versalt i run (L-dd-3)": VANLIG_WF + "      - run: echo ${{ VARS.X }}\n",
    "vars i with (L-dd-3)": VANLIG_WF.replace(
        "          persist-credentials: false\n", "          persist-credentials: false\n          ref: ${{ vars.R }}\n"),
    "vars i with-skript (L-dd-3)": VANLIG_WF + "      - uses: actions/github-script@%s\n        with:\n"
                                              "          script: ${{ vars.X }}\n" % PIN,
    "vars i env under with (L-dd-3)": VANLIG_WF.replace(
        "          persist-credentials: false\n", "          persist-credentials: false\n          env:\n"
                                                   "            K: ${{ vars.R }}\n"),
    "vars i if under with (L-dd-3)": VANLIG_WF.replace(
        "          persist-credentials: false\n", "          persist-credentials: false\n          if: vars.R\n"),
    "vars i working-directory (L-dd-3)": VANLIG_WF + "        working-directory: ${{ vars.D }}\n",
    "vars i shell (L-dd-3)": VANLIG_WF + "        shell: ${{ vars.S }}\n",
    "vars i jobbets outputs (L-dd-3)": VANLIG_WF.replace(
        "    runs-on:", "    outputs:\n      o: ${{ vars.X }}\n    runs-on:"),
    "vars i defaults (L-dd-3)": VANLIG_WF.replace(
        "jobs:\n", "defaults:\n  run:\n    working-directory: ${{ vars.D }}\njobs:\n"),
    "vars som env-nyckel (L-dd-3)": VANLIG_WF + "        env:\n          ${{ vars.K }}: x\n",
}


class WorkflowUndantag(unittest.TestCase):
    """Tobias 2026-11-16 "workflows ingår också" (AUTONOMI.md C-listan, SAMARBETE.md Workflows): en vanlig workflow
    är BK-A, grindworkflowsen, hemligheter och rättigheter är C, och allt okänt är C."""

    @KRAV_YAML
    def test_vanlig_workflow_ar_a(self):
        self.assertIsNone(orsak(VANLIG_WF))
        self.assertIsNone(v.workflow_orsak(wf(status="added", patch="@@ -0,0 +1 @@\n+x"), VANLIG_WF, alla()))
        self.assertIsNone(v.c_orsak(WF, wf(), VANLIG_WF, alla()))
        self.assertEqual(v.c_traffar([wf()], alla()), [])
        self.assertEqual(v.egen_kod([wf()]), [])
        # env och vars är inga hemligheter, success() och contains() är tillåtna funktioner.
        self.assertIsNone(orsak(VANLIG_WF.replace("      - run: python3", "      - if: success() && contains(github.event_name, 'push')\n"
                                                  "        env:\n          K: ${{ vars.X }}\n        run: python3")))

    def test_varje_grindworkflow_ar_c(self):
        for stam in ("zeus-drift-godkand", "zeus-merge-vakt", "zeus-agarbeslut", "zeus-aterstall"):
            for ext in (".yml", ".yaml"):
                namn = ".github/workflows/" + stam + ext
                with self.subTest(namn=namn):
                    self.assertIn("grindworkflow", v.c_orsak(namn, wf(namn), VANLIG_WF, alla(namn=namn)))
                    self.assertTrue(v.c_traffar([wf(namn)], alla(namn=namn)))
                    self.assertEqual(v.egen_kod([wf(namn)]), [namn])
        # De som ger mergens obligatoriska kontroller och kvalitetsanalysen: C (strängare än listan).
        for namn in (".github/workflows/kontrakt.yml", ".github/workflows/zeus-quality.yml"):
            self.assertIsNotNone(v.c_orsak(namn, wf(namn), VANLIG_WF, alla(namn=namn)), namn)

    def test_hemligheter_och_rattigheter_ar_c(self):
        fall = {
            "secrets.": VANLIG_WF + "        env:\n          K: ${{ secrets.ZEUS_KEY }}\n",
            "pull_request_target": VANLIG_WF.replace("pull_request:", "pull_request_target:"),
            "workflow_run": VANLIG_WF.replace("pull_request:", "workflow_run:"),
            "GITHUB_TOKEN": VANLIG_WF + "        env:\n          T: ${{ github.token }}\n",
            "write": VANLIG_WF.replace("contents: read", "contents: write"),
            "write-all": VANLIG_WF.replace("permissions:\n  contents: read", "permissions: write-all"),
            "id-token": VANLIG_WF.replace("contents: read", "contents: read\n  id-token: write"),
            "persist-credentials true": VANLIG_WF.replace("persist-credentials: false", "persist-credentials: true"),
            "cache": VANLIG_WF + "      - uses: actions/cache@%s\n" % PIN,
            "lokal action": VANLIG_WF + "      - uses: ./.github/actions/x\n",
        }
        for vad, text in fall.items():
            with self.subTest(vad=vad):
                self.assertIsNotNone(orsak(text), vad)
        # Hindret i själva ändringen räcker, också när det tas bort (borttagen rad i patchen).
        for patch in ("@@ -1 +1 @@\n-  K: ${{ secrets.X }}\n+  K: x", "@@ -1 +1 @@\n-  contents: read\n+  contents: read",
                      "@@ -1 +1 @@\n-on: pull_request_target\n+on: pull_request",
                      '@@ -7,1 +7,2 @@\n   contents: read\n+  "pull-requests": "\\x77rite"'):
            with self.subTest(patch=patch):
                self.assertIsNotNone(orsak(VANLIG_WF, patch=patch))

    def test_varje_bypass_ar_c_ocksa_utan_raskydden(self):
        """B1, M1, L2-L4: varje indata i granskningens prov är C, och strukturen ensam (råtextskydden avstängda)
        fångar dem också."""
        for vad, text in BYPASS.items():
            with self.subTest(vad=vad):
                self.assertIsNotNone(orsak(text), vad)
                with mock.patch.object(v, "RA_ESCAPE", INGEN), mock.patch.object(v, "RA_CITERAD_NYCKEL", INGEN), \
                        mock.patch.object(v, "PATCH_RATTIGHET", INGEN):
                    self.assertIsNotNone(orsak(text), vad + " (bara strukturen)")

    @KRAV_YAML
    def test_escape_avkodas_och_provas_strukturellt(self):
        """B1: YAML avkodar \\x73ecrets till secrets; den avkodade strukturen prövas."""
        text = BYPASS["secrets via \\x73-escape"]
        self.assertIn("secrets", str(v._strikt_yaml(text)))
        with mock.patch.object(v, "RA_ESCAPE", INGEN):
            self.assertIn("hemligheter (avkodad", orsak(text))
        text = BYPASS["pull_request_target escapad"]
        with mock.patch.object(v, "RA_ESCAPE", INGEN), mock.patch.object(v, "RA_CITERAD_NYCKEL", INGEN):
            self.assertIn("utlösare", orsak(text))

    @KRAV_YAML
    def test_concurrency_ar_c_pa_bada_nivaerna(self):
        """B2: en concurrency-grupp (som zeus-merge-vakt-${{ github.sha }} med cancel-in-progress) ger C, också när
        patchen inte rör raden och råtextskydden är avstängda."""
        self.assertNotIn("concurrency", v.WF_TOPPNYCKLAR | v.WF_JOBBNYCKLAR)
        for vad in ("concurrency på workflownivå (B2)", "concurrency på jobbnivå (B2)"):
            with self.subTest(vad=vad), mock.patch.object(v, "RA_ESCAPE", INGEN), \
                    mock.patch.object(v, "RA_CITERAD_NYCKEL", INGEN), mock.patch.object(v, "PATCH_RATTIGHET", INGEN):
                self.assertIn("concurrency", orsak(BYPASS[vad]))

    @KRAV_YAML
    def test_permissions_som_inte_ar_strang_ger_orsak_inte_undantag(self):
        """L-ny-1: contents: [read] eller en mappning ger C med orsak, inget TypeError (c_lista går inte förlorad)."""
        for vad in ("permissions-värde som lista", "permissions-värde som mappning på jobbnivå"):
            with self.subTest(vad=vad), mock.patch.object(v, "PATCH_RATTIGHET", INGEN):
                self.assertIn("read/none", orsak(BYPASS[vad]))
                self.assertTrue(v.c_traffar([wf()], alla(BYPASS[vad])))
        self.assertIsNotNone(v._rattigheter_orsak({"contents": ["read"]}))
        self.assertIsNotNone(v._rattigheter_orsak({"contents": {"a": "b"}}))

    def test_ny_workflow_blir_aldrig_a(self):
        """L-ny-2: en helt ny workflow har alltid permissions: i patchen och blir därför C (en fråga till Tobias)."""
        patch = "@@ -0,0 +1,%d @@\n" % len(VANLIG_WF.splitlines()) + "".join("+" + r + "\n" for r in VANLIG_WF.splitlines())
        self.assertIn("permissions", v.workflow_orsak(wf(status="added", patch=patch), VANLIG_WF, alla()))

    @KRAV_YAML
    def test_runner_och_skriptinjektion_ar_c_strukturellt(self):
        """Qodo på #869 (04ed7a27): runs-on utanför GitHubs etiketter och kontexter som kan bära text från en
        angripare ger C av strukturen ensam (råtextskydden avstängda)."""
        for vad, text in BYPASS.items():
            if "(Qodo)" not in vad:
                continue
            with self.subTest(vad=vad), mock.patch.object(v, "RA_ESCAPE", INGEN), \
                    mock.patch.object(v, "RA_CITERAD_NYCKEL", INGEN), mock.patch.object(v, "PATCH_RATTIGHET", INGEN):
                o = orsak(text)
                self.assertIsNotNone(o, vad)
                self.assertTrue("runner" in o or "kontexten" in o or "uttryck" in o, o)
        self.assertNotIn("ubuntu-custom", v.WF_RUNNERS)
        self.assertEqual({r for r in v.WF_RUNNERS if not r.startswith("ubuntu-")}, set())
        self.assertIn("uttryck", v._uttryck_orsak("echo ${{ github.sha"))
        self.assertFalse({"ref", "ref_name", "head_ref", "base_ref", "actor", "triggering_actor"} & v.WF_GITHUB_FALT)

    @KRAV_YAML
    def test_l_stadningen_rena_former_ar_a(self):
        """L-städningen 2026-11-17: if: ${{ … }} (L-69-1), vars.X i if och env (L-dd-3) och siffror i id:n (L-dd-2) är
        fortfarande A, med råtextskydden påslagna och avstängda."""
        fall = {
            "steg-if med yttre ${{ }}": VANLIG_WF.replace(
                "      - run: python3", "      - if: ${{ github.sha == 'a' }}\n        run: python3"),
            "jobb-if med yttre ${{ }}": VANLIG_WF.replace("    runs-on:", "    if: ${{ !cancelled() }}\n    runs-on:"),
            "if med mellanrum runt": VANLIG_WF.replace(
                "      - run: python3", "      - if: '  ${{ success() && runner.os == ''Linux'' }}  '\n        run: python3"),
            "vars i steg-if": VANLIG_WF.replace("      - run: python3", "      - if: vars.X == 'a'\n        run: python3"),
            "vars i if med yttre ${{ }}": VANLIG_WF.replace(
                "    runs-on:", "    if: ${{ vars.X != '' }}\n    runs-on:"),
            "vars i stegets env": VANLIG_WF + "        env:\n          K: ${{ vars.X }}\n",
            "vars i jobbets env": VANLIG_WF.replace("    runs-on:", "    env:\n      K: ${{ vars.X }}\n    runs-on:"),
            "vars i workflowens env": VANLIG_WF.replace("jobs:\n", "env:\n  K: ${{ vars.X }}\njobs:\n"),
            "siffra inne i ett steg-id": VANLIG_WF + "      - run: echo ${{ steps.s3upload.outcome }} ${{ 1 == 2 }}\n",
        }
        for vad, text in fall.items():
            with self.subTest(vad=vad):
                self.assertIsNone(orsak(text), vad)
                with mock.patch.object(v, "RA_ESCAPE", INGEN), mock.patch.object(v, "RA_CITERAD_NYCKEL", INGEN), \
                        mock.patch.object(v, "PATCH_RATTIGHET", INGEN):
                    self.assertIsNone(orsak(text), vad + " (bara strukturen)")

    @KRAV_YAML
    def test_l_stadningen_bypass_ger_ratt_orsak(self):
        """Varje L-städningsbypass ger C av strukturen ensam, med den orsak som hör till fyndet."""
        vantat = {"(L-69-1)": ("kontexten", "nästlat", "funktionen"), "(L-dd-2)": ("avgränsas",),
                  "(L-dd-3)": ("kontexten vars", "kontexten VARS", "nästlat")}
        for vad, text in BYPASS.items():
            fynd = next((f for f in vantat if vad.endswith(f)), None)
            if fynd is None:
                continue
            with self.subTest(vad=vad), mock.patch.object(v, "RA_ESCAPE", INGEN), \
                    mock.patch.object(v, "RA_CITERAD_NYCKEL", INGEN), mock.patch.object(v, "PATCH_RATTIGHET", INGEN):
                o = orsak(text)
                self.assertIsNotNone(o, vad)
                self.assertTrue(any(x in o for x in vantat[fynd]), "%s: %s" % (vad, o))

    def test_l_stadningen_uttryck_utan_yaml(self):
        """Uttrycksprövningen ensam (gäller också utan PyYAML)."""
        u = v._uttryck_orsak
        self.assertIsNone(u("github.sha == 'a'", hela=True, skala=True))
        self.assertIsNone(u("${{ github.sha == 'a' }}", hela=True, skala=True))
        self.assertIn("nästlat", u("${{ github.sha == 'a' }}", hela=True))  # bara exakta if skalas
        self.assertIn("nästlat", u("${{ github.sha }} == ${{ github.sha }}", hela=True, skala=True))
        self.assertIn("nästlat", u("${{ github.sha == '}}' }}", hela=True, skala=True))
        self.assertIn("kontexten", u("${{ github.event.x }}", hela=True, skala=True))
        for t in ("echo ${{ 1github.event.x }}", "echo ${{ 1 -github.event.x }}", "echo ${{ 1.github.head_ref }}",
                  "echo ${{ 0x1F }}", "echo ${{ 1e3 }}"):
            with self.subTest(t=t):
                self.assertIn("avgränsas", u(t))
        self.assertIsNone(u("echo ${{ steps.s3upload.outcome }} ${{ 12 == 3 }}"))
        self.assertIn("kontexten vars", u("echo ${{ vars.X }}"))
        self.assertIsNone(u("echo ${{ vars.X }}", vars_ok=True))
        self.assertEqual(v._plats("värde", ("jobs", "j", "if")), "if")
        self.assertEqual(v._plats("värde", ("jobs", "j", "steps", "if")), "if")
        self.assertEqual(v._plats("värde", ("jobs", "j", "steps", "env", "K")), "env")
        self.assertEqual(v._plats("värde", ("env", "K")), "env")
        for vag in (("jobs", "j", "steps", "with", "if"), ("jobs", "j", "steps", "with", "env", "K"),
                    ("jobs", "j", "steps", "run"), ("if",), ("on", "if"), ("jobs", "if"), ("jobs", "j", "env")):
            with self.subTest(vag=vag):
                self.assertIsNone(v._plats("värde", vag))
        self.assertIsNone(v._plats("nyckel", ("jobs", "j", "if")))

    @KRAV_YAML
    def test_sakra_kontexter_och_runners_ar_a(self):
        for falt in sorted(v.WF_GITHUB_FALT):
            with self.subTest(falt=falt):
                self.assertIsNone(orsak(VANLIG_WF + "      - run: echo ${{ github.%s }}\n" % falt))
        for runner in sorted(v.WF_RUNNERS):
            with self.subTest(runner=runner):
                self.assertIsNone(orsak(VANLIG_WF.replace("runs-on: ubuntu-latest", "runs-on: " + runner)))
        self.assertIsNone(orsak(VANLIG_WF + "      - if: github.event_name == 'push' && runner.os == 'Linux'\n"
                                            "        run: echo ${{ steps.a.outcome }} ${{ 1 == 2 }}\n"))

    def test_utan_pyyaml_ar_varje_workflow_c(self):
        with mock.patch.object(v, "yaml", None):
            self.assertIn("PyYAML", orsak(VANLIG_WF))

    @KRAV_YAML
    def test_namnkrock_las_dynamiskt_fran_alla_workflows(self):
        """M1: listan över lyssnade namn kommer från filerna på samma sha, inte från en fast lista."""
        text = VANLIG_WF.replace("name: Lint", "name: Ny grindkälla")
        self.assertIsNone(orsak(text))
        a = alla(text)
        a[".github/workflows/zeus-ny.yml"] = LYSSNARE.replace("'Kontrakt'", "'Ny grindkälla'")
        self.assertIn("lyssnar", v.workflow_orsak(wf(), text, a))
        # En annan workflow som inte kan läsas eller tolkas: C.
        for trasig in (None, "on: [\n"):
            a = alla(text)
            a[".github/workflows/trasig.yml"] = trasig
            self.assertIsNotNone(v.workflow_orsak(wf(), text, a))
        # Utan karta, eller utan kandidaten i kartan: C.
        self.assertIsNotNone(v.workflow_orsak(wf(), VANLIG_WF, None))
        self.assertIsNotNone(v.workflow_orsak(wf(), VANLIG_WF, {".github/workflows/annan.yml": ANNAN}))

    def test_sokvagen_provas_med_fullmatch(self):
        """L1: en avslutande radbrytning eller annat efter .yml är inte en vanlig workflow."""
        for namn in (WF + "\n", WF + " ", WF + "/", "x/" + WF):
            with self.subTest(namn=namn):
                self.assertIsNotNone(v.workflow_namn_orsak(namn))
                self.assertIsNotNone(v.workflow_orsak(wf(namn), VANLIG_WF, alla(namn=namn)))

    def test_codeowners_och_resten_av_github_ar_c(self):
        for namn in (".github/CODEOWNERS", ".github/settings.yml", ".github/scripts/koordinator-puls.mjs",
                     ".github/actions/x/action.yml", ".github/dependabot.yml"):
            with self.subTest(namn=namn):
                self.assertIsNotNone(v.c_orsak(namn, wf(namn), VANLIG_WF, alla(namn=namn)))
                self.assertTrue(v.c_traffar([wf(namn)], alla(namn=namn)))
                self.assertEqual(v.egen_kod([wf(namn)]), [namn])

    def test_okant_fall_ar_c(self):
        fall = (
            ("utan innehåll", wf(), None),
            ("tomt innehåll", wf(), ""),
            ("utan patch", wf(patch=None), VANLIG_WF),
            ("borttagen", wf(status="removed"), VANLIG_WF),
            ("flyttad", wf(status="renamed", previous_filename="docs/x.yml"), VANLIG_WF),
            ("okänd status", wf(status="changed"), VANLIG_WF),
        )
        for vad, fil, text in fall:
            with self.subTest(vad=vad):
                self.assertIsNotNone(v.workflow_orsak(fil, text, alla()), vad)
        # Bara en sökväg (cockpit, intern verifiering) eller ingen innehållskarta: C.
        self.assertIsNotNone(v.c_orsak(WF))
        self.assertTrue(v.c_traffar([wf()]))
        self.assertTrue(v.c_traffar([wf()], {}))
        # Okända namn och platser under .github/workflows/: C.
        for okand in (".github/workflows/Zeus-Lint.yml", ".github/workflows/sub/x.yml", ".github/workflows/x.json",
                      ".github/workflows/.x.yml", ".github/workflows/zeus-secret-lint.yml",
                      ".github/workflows/x.yml.bak", ".github/workflows/README.md"):
            with self.subTest(okand=okand):
                self.assertIsNotNone(v.c_orsak(okand, wf(okand), VANLIG_WF, alla(namn=okand)))
                self.assertEqual(v.egen_kod([wf(okand)]), [okand])

    @KRAV_YAML
    def test_bedomningen_laser_alla_workflows_pa_main(self):
        filer = ("GET", GH + "/pulls/575/files?per_page=100&page=1")
        svar = bk_a_svar({filer: (200, [wf()])})
        svar.update(innehall_svar(alla()))
        kod, http, logg = kor(svar)
        a = auto_av(http)
        self.assertEqual((a["c_lista"], a["egen_kod"]), ([], []))
        self.assertFalse([x for x in a["skal"] if "C-listan" in x or "mergevakten själv" in x], a["skal"])
        # Kvalitetsmodellen (#681, scripts/kvalitet.riskklass) ger fortfarande en .yml-sökväg risken kritisk, och
        # kritisk risk blir aldrig auto. Det är ett eget beslut utanför C-listan (#35 ändrar bara C-listan).
        self.assertEqual(a["kvalitet"]["riskklass"], "kritisk")
        self.assertIs(a["auto"], False)
        anrop = [(m, u) for m, u, *_ in http.anrop]
        self.assertIn(("GET", GH + "/contents/.github/workflows?ref=%s" % SHA), anrop)
        self.assertIn(("GET", GH + "/contents/.github/workflows/annan.yml?ref=%s" % SHA), anrop)
        # Med hemligheter i filen, en namnkrock, eller när katalogen eller en annan fil inte kan läsas: fråga.
        for andra in (alla(VANLIG_WF + "        env:\n          K: ${{ secrets.X }}\n"),
                      alla(VANLIG_WF.replace("name: Lint", "name: Kontrakt"))):
            svar = bk_a_svar({filer: (200, [wf()])})
            svar.update(innehall_svar(andra))
            BkA.assert_inte_auto(self, svar, "C-listan")
        svar = bk_a_svar({filer: (200, [wf()])})
        svar.update(innehall_svar(alla()))
        svar[("GET", GH + "/contents/.github/workflows?ref=%s" % SHA)] = (404, {"message": "Not Found"})
        BkA.assert_inte_auto(self, svar, "C-listan")
        svar = bk_a_svar({filer: (200, [wf()])})
        svar.update(innehall_svar(alla()))
        svar[("GET", GH + "/contents/.github/workflows/annan.yml?ref=%s" % SHA)] = (404, {"message": "Not Found"})
        BkA.assert_inte_auto(self, svar, "C-listan")


if __name__ == "__main__":
    unittest.main()
