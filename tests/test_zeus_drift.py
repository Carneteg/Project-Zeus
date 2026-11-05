"""Fas 2, steg 6: driftflödet zeus-drift (scripts/zeus_drift.py och .github/workflows/zeus-drift.yml).

Ingen SQL körs mot drift här. Management API och GitHub är attrapper; git läser det riktiga repot."""
import copy
import datetime
import json
import re
import sys
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from scripts import zeus_drift as z  # noqa: E402

WF = ROOT / ".github" / "workflows" / "zeus-drift.yml"
TOKEN = "sbp_hemlig_prov_0123456789abcdef"
FIL = "supabase/migrations/191_search_path_konstanter.sql"
NAMN = "191_search_path_konstanter"
STOPPAD = "supabase/migrations/039_installning_angra.sql"


def lint(namn, niva, nyckel):
    return {"name": namn, "level": niva, "cache_key": nyckel, "metadata": {"name": nyckel}}


def baslinje_lints():
    ut = [lint("rls_enabled_no_policy", "INFO", "rls_%d" % i) for i in range(13)]
    ut += [lint("authenticated_security_definer_function_executable", "WARN", "sd_%d" % i) for i in range(135)]
    ut.append(lint("auth_leaked_password_protection", "WARN", "lpp"))
    return ut


class FakeApi:
    """Management API och GitHub API i en: svarar på URL, metod och SQL-mönster och loggar varje anrop."""

    def __init__(self, head):
        self.head = head
        self.anrop = []
        self.nodstopp = False
        self.installerade = [{"version": "20261105154124", "name": "132_ide_auto_rond"}]
        self.fragor = []
        self.ci = [{"name": "Kontrakt, Sites, databas och worker", "status": "completed", "conclusion": "success"},
                   {"name": "zeus-drift", "status": "in_progress", "conclusion": None}]
        self.advisors_fore = baslinje_lints()
        self.advisors_efter = baslinje_lints()
        self.torr_svar = None
        self.test_svar = None
        self.lagrad_md5 = None
        self.ddl = {"alla": 3, "utan": 0}
        self.apply_kod = 200
        self.applicerat = []
        self.skapade = []

    def __call__(self, url, method="GET", headers=None, body=None, timeout=0):
        self.anrop.append((url, method, headers, body))
        if url.startswith("https://api.github.com/"):
            assert headers["Authorization"] == "Bearer gh-prov"
            if url.endswith("/branches/main"):
                return 200, {"commit": {"sha": self.head}}
            if "/check-runs" in url:
                return 200, {"check_runs": self.ci}
            if url.endswith("/pulls") and method == "POST":
                return 201, {"number": 999}
            return 404, {"message": "okänd"}
        assert url.startswith("https://api.supabase.com/v1/projects/zxxxmxrhvhxpvgqebqhb/"), url
        assert headers["Authorization"] == "Bearer " + TOKEN
        if url.endswith("/advisors/security"):
            return 200, {"lints": self.advisors_efter if self.applicerat else self.advisors_fore}
        if url.endswith("/database/migrations"):
            if method == "GET":
                return 200, self.installerade
            self.applicerat.append(body)
            assert headers.get("Idempotency-Key", "").startswith("zeus-drift-")
            if self.apply_kod == 200:
                self.installerade.append({"version": "20261105180000", "name": body["name"]})
                self.lagrad_md5 = self.lagrad_md5 or z.md5(body["query"])
            return self.apply_kod, {} if self.apply_kod == 200 else {"message": "syntax error"}
        assert url.endswith("/database/query")
        sql = body["query"]
        if "from zeus_installningar where nyckel = 'nodstopp'" in sql:
            return 201, [{"varde": self.nodstopp}]
        if sql.startswith("select id, status, fragat_av from zeus_agarbeslut"):
            nr = re.search(r"migration = '([0-9]{3})'", sql).group(1)
            return 201, [f for f in self.fragor if f["migration"] == nr]
        if "zeus_agarbeslut_skapa_v2" in sql:
            assert not body.get("read_only")
            p = json.loads(re.search(r"\('(.*)'::jsonb\)", sql, re.S).group(1).replace("''", "'"))
            self.skapade.append(p)
            self.fragor.append({"id": "f%d" % len(self.skapade), "migration": p["migration"], "status": "vantar"})
            return 201, [{"id": "f%d" % len(self.skapade)}]
        if sql.startswith("begin;"):
            return self.torr_svar or (400, {"message": "ERROR: P0001: zeus_drift_torr_ok: zeus_selftest_search_path_konstanter 2/2"})
        if sql.startswith("do $zeus_drift_kontroll$"):
            return self.test_svar or (400, {"message": "ERROR: P0001: zeus_drift_sjalvtest_ok: zeus_selftest_search_path_konstanter 2/2"})
        if "clock_timestamp()" in sql:
            return 201, [{"t": "2026-11-05 18:00:00+00"}]
        if "supabase_migrations.schema_migrations" in sql:
            return 201, [{"n": 1, "m": self.lagrad_md5}]
        if "from zeus_ddl_logg" in sql:
            return 201, [self.ddl]
        raise AssertionError("oväntad SQL: " + sql[:200])

    def sql(self):
        return [a[3]["query"] for a in self.anrop if a[0].endswith("/database/query")]


class Flode(unittest.TestCase):
    def setUp(self):
        self.head = z.git("rev-parse", "HEAD")
        self.api = FakeApi(self.head)
        self.logg = []
        self.nu = datetime.datetime(2026, 11, 5, 18, 0, 0, tzinfo=datetime.timezone.utc)

    def drift(self, ej=("191",), prov=False):
        d = z.Drift(z.Supabase(TOKEN, http=self.api), z.GitHub("gh-prov", http=self.api), prov=prov,
                    logg=self.logg.append, nu=lambda: self.nu)
        status = copy.deepcopy(d.status)
        status["i_drift"] = [x for x in status["i_drift"] if x not in ej]
        status["ej_i_drift"] = list(ej)
        status["driftordning"].pop("191", None)
        d.status = status
        return d

    def assert_ingen_token(self):
        text = json.dumps([str(a[:2]) for a in self.api.anrop]) + "\n".join(self.logg)
        self.assertNotIn(TOKEN, text)

    def test_hela_flodet_i_ordning(self):
        d = self.drift()
        d.kor()
        self.assertEqual(len(self.api.applicerat), 1)
        apply = self.api.applicerat[0]
        self.assertEqual(apply["name"], NAMN)
        text = (ROOT / FIL).read_text(encoding="utf-8")
        forvantat = "select set_config('zeus.drift_ja','191 zeus-drift BK-A %s',true);\n%s" % (self.head, text[:-1])
        self.assertEqual(apply["query"], forvantat)
        sql = self.api.sql()
        torr = next(s for s in sql if s.startswith("begin;"))
        self.assertTrue(torr.startswith("begin;\n" + forvantat + "\n;\ndo $zeus_drift_kontroll$"))
        self.assertTrue(torr.endswith("rollback;"))
        self.assertIn("zeus_selftest_search_path_konstanter()", torr)
        # Ordningen: nödstopp, torrkörning, nödstopp igen, apply, självtest, md5, DDL, advisors.
        url_ordning = [a[0].rsplit("/", 2)[-1] + ":" + a[1] for a in self.api.anrop if "supabase" in a[0]]
        self.assertLess(url_ordning.index("migrations:POST"), len(url_ordning) - 1)
        i_torr = sql.index(torr)
        self.assertTrue(any("nodstopp" in s for s in sql[i_torr:]))
        self.assertTrue(any("zeus_ddl_logg" in s for s in sql))
        k = d.kvitton[0]
        self.assertIsNone(k["stopp"])
        self.assertEqual(k["version"], "20261105180000")
        self.assertEqual(k["md5"], z.md5(forvantat))
        self.assertEqual(self.api.skapade, [])
        self.assert_ingen_token()

    def test_las_bara_med_read_only(self):
        self.drift().kor()
        for a in self.api.anrop:
            if a[0].endswith("/database/query"):
                q = a[3]["query"]
                skriver = q.startswith(("begin;", "do $zeus_drift_kontroll$")) or "zeus_agarbeslut_skapa_v2" in q
                self.assertEqual(bool(a[3].get("read_only")), not skriver, q[:80])

    def test_bkc_ger_fraga_och_blockerar_resten(self):
        d = self.drift(ej=("039", "191"))
        with self.assertRaises(z.Stopp) as e:
            d.kor()
        self.assertTrue(e.exception.bkc)
        self.assertEqual(self.api.applicerat, [])
        self.assertFalse(any(s.startswith("begin;") for s in self.api.sql()), "ingen torrkörning av en BK-C-fil")
        self.assertEqual(len(self.api.skapade), 1)
        p = self.api.skapade[0]
        self.assertEqual((p["typ"], p["migration"], p["fragat_av"]), ("drift_migration", "039", "zeus-drift"))
        self.assertIn("BK-C", p["rubrik"])
        self.assertIn(STOPPAD, p["forklaring"])
        self.assertIn("delete", p["forklaring"])
        self.assertLessEqual(len(p["forklaring"].split("\n")), 5)
        # Nästa körning: frågan väntar, ingen ny fråga och fortfarande ingen apply.
        with self.assertRaises(z.Stopp):
            self.drift(ej=("039", "191")).kor()
        self.assertEqual(len(self.api.skapade), 1)
        self.assertEqual(self.api.applicerat, [])

    def test_nodstopp_stoppar_fore_allt(self):
        self.api.nodstopp = True
        with self.assertRaisesRegex(z.Stopp, "nödstoppet"):
            self.drift().kor()
        self.assertEqual(self.api.applicerat, [])
        self.assertFalse(any(s.startswith("begin;") for s in self.api.sql()))

    def test_nodstopp_som_inte_kan_lasas_stoppar(self):
        self.api.nodstopp = None
        with self.assertRaisesRegex(z.Stopp, "fail-closed"):
            self.drift().kor()

    def test_prov_installerar_inte_och_fragar_inte(self):
        d = self.drift(ej=("191",), prov=True)
        d.kor()
        self.assertEqual(self.api.applicerat, [])
        self.assertTrue(any(s.startswith("begin;") for s in self.api.sql()))
        self.assertEqual(self.api.skapade, [])
        self.assertEqual(d.kvitton, [])
        d = self.drift(ej=("039", "191"), prov=True)
        with self.assertRaises(z.Stopp):
            d.kor()
        self.assertEqual(self.api.skapade, [])
        self.assertTrue(any(l.startswith("prov: BK-C 039_") for l in self.logg))

    def test_torrkorning_som_fallerar_stoppar(self):
        self.api.torr_svar = (400, {"message": "ERROR: P0001: zeus_drift_torr_fel: x 1/2 | x: fel"})
        with self.assertRaisesRegex(z.Stopp, "torrkörningen"):
            self.drift().kor()
        self.assertEqual(self.api.applicerat, [])
        self.assertEqual(self.api.skapade[0]["migration"], "191")

    def test_torrkorning_utan_avslutande_raise_ar_fel(self):
        self.api.torr_svar = (201, [])
        with self.assertRaisesRegex(z.Stopp, "utan det avslutande raise"):
            self.drift().kor()
        self.assertEqual(self.api.applicerat, [])

    def test_kontroller_efter_apply(self):
        fall = {
            "självtesterna": lambda a: setattr(a, "test_svar", (400, {"message": "zeus_drift_sjalvtest_fel: x"})),
            "lagrade texten": lambda a: setattr(a, "lagrad_md5", "0" * 32),
            "DDL-loggen": lambda a: setattr(a, "ddl", {"alla": 3, "utan": 1}),
            "advisor": lambda a: setattr(a, "advisors_efter", baslinje_lints() + [lint("x", "WARN", "ny")]),
        }
        for ord_, satt in fall.items():
            with self.subTest(ord_=ord_):
                self.setUp()
                satt(self.api)
                d = self.drift(ej=("191", "131"))
                with self.assertRaisesRegex(z.Stopp, ord_):
                    d.kor()
                self.assertEqual(len(self.api.applicerat), 1, "131 körs aldrig efter ett stopp")
                self.assertEqual(len(d.kvitton), 1)
                self.assertIn(ord_.split()[0][:5], d.kvitton[0]["stopp"])
                self.assertEqual(self.api.skapade[0]["migration"], "191")

    def test_samma_antal_men_nytt_fynd_stoppar(self):
        efter = baslinje_lints()
        efter[-2] = lint("authenticated_security_definer_function_executable", "WARN", "sd_ny")
        self.api.advisors_efter = efter
        with self.assertRaisesRegex(z.Stopp, "nya advisor-fynd"):
            self.drift().kor()

    def test_baslinjen_maste_stamma_fore(self):
        self.api.advisors_fore = baslinje_lints()[1:]
        with self.assertRaisesRegex(z.Stopp, "baslinjen"):
            self.drift().kor()
        self.assertEqual(self.api.applicerat, [])

    def test_apply_som_misslyckas(self):
        self.api.apply_kod = 400
        with self.assertRaisesRegex(z.Stopp, "apply"):
            self.drift().kor()
        self.assertEqual(self.api.skapade[0]["migration"], "191")

    def test_redan_i_drift_utan_kvitto_gor_ingenting(self):
        self.api.installerade.append({"version": "1", "name": NAMN})
        with self.assertRaisesRegex(z.Stopp, "kvitto"):
            self.drift().kor()
        self.assertEqual(self.api.applicerat, [])
        self.assertEqual(self.api.skapade, [])

    def test_ci_maste_vara_gron(self):
        self.api.ci = [{"name": "Kontrakt", "status": "in_progress", "conclusion": None}]
        with self.assertRaisesRegex(z.Stopp, "CI är inte klar"):
            self.drift().kor()
        self.assertEqual(self.api.skapade, [])
        self.setUp()
        self.api.ci = [{"name": "zeus-drift", "status": "in_progress", "conclusion": None}]
        with self.assertRaisesRegex(z.Stopp, "Kontrakt har inte körts"):
            self.drift().kor()
        self.setUp()
        self.api.ci = [{"name": "Kontrakt", "status": "completed", "conclusion": "failure"}]
        with self.assertRaisesRegex(z.Stopp, "röd"):
            self.drift().kor()
        self.assertEqual(self.api.applicerat, [])
        self.assertEqual(len(self.api.skapade), 1)

    def test_checkout_maste_vara_main(self):
        self.api.head = "0" * 40
        with self.assertRaisesRegex(z.Stopp, "inte main"):
            self.drift().kor()

    def test_nummer_maste_sta_forst(self):
        with self.assertRaisesRegex(z.Stopp, "inte först"):
            self.drift(ej=("039", "191")).kor("191")
        with self.assertRaisesRegex(z.Stopp, "ej_i_drift"):
            self.drift(ej=("191",)).kor("224")

    def test_kor_efter_kraver_tidigare_migration(self):
        d = self.drift(ej=("191",))
        d.status["driftordning"]["191"] = "Kör efter 190. Inga resultat ändras."
        d.status["i_drift"].remove("190")
        with self.assertRaisesRegex(z.Stopp, "efter 190"):
            d.kor()
        self.assertEqual(self.api.applicerat, [])

    def test_forbehall_i_driftordningen(self):
        status = {"driftordning": {"225": "Kör efter 224. Växeln måste driftsättas om efter migrationen.",
                                   "300": "Kör efter 299. Inga data ändras. Ej i drift; kräver eget ja.",
                                   "234": "Kör tillsammans med 039, direkt efter."}}
        self.assertIsNotNone(z.forbehall("225", status)[0])
        self.assertEqual(z.forbehall("300", status), (None, ["299"]))
        self.assertIsNotNone(z.forbehall("234", status)[0])
        self.assertEqual(z.forbehall("999", status), (None, []))


class Kvitto(unittest.TestCase):
    def k(self, nr="191", stopp=None):
        return {"nr": nr, "namn": "%s_prov" % nr, "fil": "supabase/migrations/%s_prov.sql" % nr, "main": "a" * 40,
                "fil_commit": "b" * 40, "blob": "c" * 40, "md5": "d" * 32, "sha256": "e" * 64,
                "marke": "%s zeus-drift BK-A %s" % (nr, "a" * 40), "torr": "zeus_selftest_x 2/2",
                "sjalvtest": "zeus_selftest_x 2/2", "version": "20261105180000", "ddl": {"alla": 2, "utan": 0},
                "advisors": {"rls_enabled_no_policy|INFO": 13}, "stopp": stopp,
                "installerad": datetime.datetime(2026, 11, 5, 18, 0, tzinfo=datetime.timezone.utc)}

    def test_status_flyttas_pa_plats_utan_omsortering(self):
        text = z.STATUS.read_text(encoding="utf-8")
        ny = json.loads(z.flytta_status(text, "039", "rad"))
        gammal = json.loads(text)
        self.assertEqual(ny["ej_i_drift"], [x for x in gammal["ej_i_drift"] if x != "039"])
        i = ny["i_drift"].index("039")
        self.assertEqual(ny["i_drift"][i - 1:i + 2], ["038", "039", "040"])
        self.assertEqual([x for x in ny["i_drift"] if x != "039"], gammal["i_drift"], "resten står kvar")
        self.assertEqual(ny["driftordning"]["039"], "rad")
        ny = json.loads(z.flytta_status(text, "225", "rad"))
        self.assertEqual(ny["i_drift"][-1], "225")
        self.assertEqual(ny["i_drift"][:-1], gammal["i_drift"])
        with self.assertRaises(ValueError):
            z.flytta_status(text, "224", "rad")
        self.assertTrue(z.flytta_status(text, "039", "rad").endswith("}\n"))

    def test_kvittofil_readme_och_karta(self):
        md = z.kvitto_md(self.k())
        self.assertIn("# Migration 191 i drift (2026-11-05)", md)
        self.assertIn("select set_config('zeus.drift_ja','191 zeus-drift BK-A %s',true);" % ("a" * 40), md)
        self.assertIn("`20261105180000`", md)
        self.assertIn("STOPP", z.kvitto_md(self.k(stopp="nya advisor-fynd")))
        readme = z.README.read_text(encoding="utf-8")
        ny = z.readme_rad(readme, self.k())
        rad = next(r for r in ny.split("\n") if "MIGRATION-191-DRIFT-2026-11-05.md" in r)
        rader = ny.split("\n")
        self.assertTrue(rader[rader.index(rad) - 1].startswith("- **"))
        self.assertEqual(len(rader), len(readme.split("\n")) + 1)
        karta = z.KARTA.read_text(encoding="utf-8")
        self.assertEqual(z.uppdatera_karta(karta, ["224", "191"], "2026-11-06"),
                         re.sub(r"datum:'[0-9-]+'", "datum:'2026-11-06'", karta, count=1))
        self.assertIn("migration:'225'", z.uppdatera_karta(karta, ["224", "225"], "2026-11-06"))
        self.assertIn("Driftsatt 2026-11-05 18:00:00 UTC av driftflödet zeus-drift", z.status_rad(self.k()))

    def test_korttext(self):
        self.assertEqual(z.korttext("select 1;\n", "191", "a" * 40),
                         "select set_config('zeus.drift_ja','191 zeus-drift BK-A %s',true);\nselect 1;" % ("a" * 40))
        self.assertEqual(z.korttext("select 1;", "191", "a" * 40).count("\n"), 1)
        with self.assertRaises(z.Stopp):
            z.korttext("select 1;", "191", "main")

    def test_lit(self):
        self.assertEqual(z.lit("it's"), "'it''s'")
        with self.assertRaises(ValueError):
            z.lit("a\x00b")


class Hemligheten(unittest.TestCase):
    def test_token_skrivs_aldrig_ut_vid_fel(self):
        def http(url, method="GET", headers=None, body=None, timeout=0):
            return 401, {"message": "Unauthorized"}
        sb = z.Supabase(TOKEN, http=http)
        with self.assertRaises(z.Stopp) as e:
            sb.rader("select 1")
        self.assertNotIn(TOKEN, e.exception.orsak)
        self.assertNotIn(TOKEN, repr(sb.__dict__.get("bas")))
        with self.assertRaisesRegex(z.Stopp, "saknas"):
            z.Supabase("")

    def test_fel_projekt_ref_kor_inte(self):
        with mock.patch.dict("os.environ", {"SUPABASE_PROJECT_REF": "annat", "SUPABASE_ACCESS_TOKEN": TOKEN}):
            self.assertEqual(z.main([]), 1)

    def test_nummer_valideras(self):
        with mock.patch.dict("os.environ", {"ZEUS_DRIFT_NUMMER": "1; rm", "SUPABASE_ACCESS_TOKEN": TOKEN}):
            self.assertEqual(z.main([]), 1)


class Arbetsflodet(unittest.TestCase):
    """Kontrakt för .github/workflows/zeus-drift.yml: bara main, bara miljön zeus-drift, en körning åt gången."""

    @classmethod
    def setUpClass(cls):
        cls.wf = WF.read_text(encoding="utf-8")

    def test_triggers(self):
        wf = self.wf
        self.assertIn("on:\n  push:\n    branches: [main]\n    paths:\n      - 'supabase/migrations/**'\n", wf)
        self.assertIn("  workflow_dispatch:\n    inputs:\n      nummer:", wf)
        self.assertIn("      prov:\n", wf)
        self.assertIn("  schedule:\n    - cron: '17,47 * * * *'\n", wf)
        self.assertNotIn("pull_request", wf)
        self.assertNotIn("workflow_run", wf)

    def test_bara_main_och_miljon_zeus_drift(self):
        wf = self.wf
        self.assertIn("    if: github.ref == 'refs/heads/main'\n", wf)
        self.assertEqual(re.findall(r"(?m)^\s*environment:\s*(\S+)\s*$", wf), ["zeus-drift"])
        self.assertEqual(re.findall(r"secrets\.([A-Za-z_]+)", wf), ["SUPABASE_ACCESS_TOKEN"])
        self.assertNotIn("SERVICE_ROLE", wf)
        self.assertIn("          ref: ${{ github.sha }}\n          persist-credentials: false\n", wf)

    def test_en_korning_at_gangen(self):
        self.assertIn("concurrency:\n  group: zeus-drift\n  cancel-in-progress: false\n", self.wf)

    def test_token_maskeras_och_loggas_inte(self):
        run = self.wf.split("        run: |\n", 1)[1]
        self.assertTrue(run.startswith('          echo "::add-mask::${SUPABASE_ACCESS_TOKEN}"\n'))
        self.assertNotRegex(self.wf, r"set -[a-z]*x|set -o xtrace|bash -x|ACTIONS_STEP_DEBUG")
        self.assertNotIn("${{ inputs", run, "valen går via miljön, aldrig in i skalet")
        self.assertEqual(self.wf.count("${{ secrets."), 1)
        self.assertIn("SUPABASE_PROJECT_REF: zxxxmxrhvhxpvgqebqhb\n", self.wf)

    def test_actions_ar_lasta_pa_sha(self):
        for uses in re.findall(r"uses:\s*(\S+)", self.wf):
            self.assertRegex(uses, r"@[0-9a-f]{40}$")

    def test_rattigheter(self):
        self.assertIn("permissions:\n  contents: write\n  pull-requests: write\n  checks: read\n", self.wf)
        self.assertNotIn("actions: write", self.wf)
        self.assertNotIn("id-token", self.wf)


if __name__ == "__main__":
    unittest.main()
