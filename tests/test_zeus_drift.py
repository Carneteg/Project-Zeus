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
FIL = "supabase/migrations/119_mutationstest.sql"
NAMN = "119_mutationstest"
STOPPAD = "supabase/migrations/225_nya_leverantorer.sql"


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
                if self.applicerat and getattr(self, "migrationer_fel", False):
                    return 500, {"message": "ERROR: XX000: internt fel med 'hemligt-värde-1234567890abcdef'"}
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
            ok = re.search(r"raise exception '(zeus_drift_torr_ok_[0-9a-f]{32}):%'", sql).group(1)
            svar = self.torr_svar or (400, {"message": "ERROR: P0001: %s:rader: inga | zeus_selftest_mutationstest 2/2" % ok})
            return svar
        if sql.startswith("do $zeus_drift_kontroll$"):
            ok = re.search(r"raise exception '(zeus_drift_sjalvtest_ok_[0-9a-f]{32}):%'", sql).group(1)
            return self.test_svar or (400, {"message": "ERROR: P0001: %s: zeus_selftest_mutationstest 2/2" % ok})
        if "clock_timestamp()" in sql:
            return 201, [{"t": "2026-11-05 18:00:00+00"}]
        if "supabase_migrations.schema_migrations" in sql:
            return 201, [{"n": 1, "m": self.lagrad_md5}]
        if "from zeus_ddl_logg" in sql:
            return 201, [self.ddl]
        raise AssertionError("oväntad SQL: " + sql[:200])

    def sql(self):
        return [a[3]["query"] for a in self.anrop if a[0].endswith("/database/query")]


class FakeKlassare:
    """Klassaren som flödet laddar från föräldern till migrationens commit (klassa). Här: den riktiga klassaren i
    arbetsträdet, med ett undantag: 119 är BK-C sedan standardnej (drop constraint på befintliga tabeller) men är
    flödesprovens migration med ett självtest, så den släpps igenom här. Klassningen själv provas i
    tests/test_drift_klassa.py, laddningen från föräldern i KlassarenFranForaldern och ett helt flöde med en riktig
    BK-A-migration och ett självtest, utan den här attrappen, i RiktigtFlode."""

    def __init__(self):
        self.anrop = []

    def klassa_fil(self, path):
        from scripts import drift_klassa
        self.anrop.append(Path(path).name)
        r = drift_klassa.klassa_fil(path)
        if Path(path).name.startswith("119_"):
            r.orsaker = []
        return r


class Flode(unittest.TestCase):
    def setUp(self):
        self.head = z.git("rev-parse", "HEAD")
        self.klassare = FakeKlassare()
        self.inford = []
        patch = mock.patch.object(z, "klassa", lambda fil, sha: self.inford.append(sha) or self.klassare.klassa_fil(fil))
        patch.start()
        self.addCleanup(patch.stop)
        self.api = FakeApi(self.head)
        self.logg = []
        self.nu = datetime.datetime(2026, 11, 5, 18, 0, 0, tzinfo=datetime.timezone.utc)

    def drift(self, ej=("119",), prov=False):
        d = z.Drift(z.Supabase(TOKEN, http=self.api), z.GitHub("gh-prov", http=self.api), prov=prov,
                    logg=self.logg.append, nu=lambda: self.nu)
        status = copy.deepcopy(d.status)
        status["i_drift"] = [x for x in status["i_drift"] if x not in ej]
        status["ej_i_drift"] = list(ej)
        status["driftordning"].pop("119", None)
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
        forvantat = "select set_config('zeus.drift_ja','119 zeus-drift BK-A %s',true);\n%s" % (self.head, text[:-1])
        self.assertEqual(apply["query"], forvantat)
        sql = self.api.sql()
        torr = next(s for s in sql if s.startswith("begin;"))
        self.assertTrue(torr.startswith("begin;\n\n" + forvantat + "\n;\n" + z.RADER + "\ndo $zeus_drift_kontroll$"))
        self.assertIn("pg_stat_xact_user_tables", z.RADER)
        self.assertIn("current_setting('zeus.drift_rader', true)", torr)
        self.assertTrue(torr.endswith("rollback;"))
        self.assertIn("zeus_selftest_mutationstest()", torr)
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

    def test_klassaren_laddas_for_migrationens_commit(self):
        self.drift(prov=True).kor()
        inford = z.git("log", "-1", "--first-parent", "--format=%H", self.head, "--", FIL)
        self.assertTrue(self.inford)
        self.assertEqual(set(self.inford), {inford})
        self.assertIn("119_mutationstest.sql", self.klassare.anrop)

    def test_las_bara_med_read_only(self):
        self.drift().kor()
        for a in self.api.anrop:
            if a[0].endswith("/database/query"):
                q = a[3]["query"]
                skriver = q.startswith(("begin;", "do $zeus_drift_kontroll$")) or "zeus_agarbeslut_skapa_v2" in q
                self.assertEqual(bool(a[3].get("read_only")), not skriver, q[:80])

    def test_bkc_ger_fraga_och_blockerar_resten(self):
        d = self.drift(ej=("225", "119"))
        with self.assertRaises(z.Stopp) as e:
            d.kor()
        self.assertTrue(e.exception.bkc)
        self.assertEqual(self.api.applicerat, [])
        self.assertFalse(any(s.startswith("begin;") for s in self.api.sql()), "ingen torrkörning av en BK-C-fil")
        self.assertEqual(len(self.api.skapade), 1)
        p = self.api.skapade[0]
        self.assertEqual((p["typ"], p["migration"], p["fragat_av"]), ("drift_migration", "225", "zeus-drift"))
        self.assertIn("BK-C", p["rubrik"])
        self.assertIn(STOPPAD, p["forklaring"])
        self.assertIn("statisk klassning BK-C: skyddad tabell: alter table zeus_providers", p["forklaring"])
        self.assertLessEqual(len(p["forklaring"].split("\n")), 5)
        # Nästa körning: frågan väntar, ingen ny fråga och fortfarande ingen apply.
        with self.assertRaises(z.Stopp):
            self.drift(ej=("225", "119")).kor()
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
        d = self.drift(ej=("119",), prov=True)
        d.kor()
        self.assertEqual(self.api.applicerat, [])
        self.assertTrue(any(s.startswith("begin;") for s in self.api.sql()))
        self.assertEqual(self.api.skapade, [])
        self.assertEqual(d.kvitton, [])
        d = self.drift(ej=("225", "119"), prov=True)
        with self.assertRaises(z.Stopp):
            d.kor()
        self.assertEqual(self.api.skapade, [])
        self.assertTrue(any(l.startswith("prov: BK-C 225_") for l in self.logg))

    def test_torrkorning_som_fallerar_stoppar(self):
        self.api.torr_svar = (400, {"message": "ERROR: P0001: zeus_drift_torr_fel_x: x 1/2 | x: fel"})
        with self.assertRaisesRegex(z.Stopp, "torrkörningen"):
            self.drift().kor()
        self.assertEqual(self.api.applicerat, [])
        self.assertEqual(self.api.skapade[0]["migration"], "119")

    def test_torrkorningens_markor_kan_inte_forfalskas(self):
        # En migration som själv kastar ok-markören utan körningens nonce godtas inte.
        for falsk in ("ERROR: P0001: zeus_drift_torr_ok: allt gick bra",
                      "ERROR: P0001: zeus_drift_torr_ok_%s: allt gick bra" % ("0" * 32)):
            with self.subTest(falsk=falsk):
                self.setUp()
                self.api.torr_svar = (400, {"message": falsk})
                with self.assertRaisesRegex(z.Stopp, "torrkörningen"):
                    self.drift().kor()
                self.assertEqual(self.api.applicerat, [])

    def test_fel_efter_apply_skriver_aldrig_sql_feltexten(self):
        self.api.migrationer_fel = True
        d = self.drift()
        with self.assertRaises(z.Stopp) as e:
            d.kor()
        self.assertTrue(e.exception.bkc)
        self.assertEqual(len(self.api.skapade), 1, "felet efter apply ger en BK-C-fråga")
        text = e.exception.orsak + self.api.skapade[0]["forklaring"] + d.kvitton[0]["stopp"]
        self.assertNotIn("hemligt-värde", text)
        self.assertIn("SQLSTATE XX000", text)

    def test_torrkorning_utan_avslutande_raise_ar_fel(self):
        self.api.torr_svar = (201, [])
        with self.assertRaisesRegex(z.Stopp, "utan det avslutande raise"):
            self.drift().kor()
        self.assertEqual(self.api.applicerat, [])

    def test_kontroller_efter_apply(self):
        fall = {
            "självtesterna": lambda a: setattr(a, "test_svar", (400, {"message": "zeus_drift_sjalvtest_fel: x"})),
            "list_migrations": lambda a: setattr(a, "migrationer_fel", True),
            "lagrade texten": lambda a: setattr(a, "lagrad_md5", "0" * 32),
            "DDL-loggen": lambda a: setattr(a, "ddl", {"alla": 3, "utan": 1}),
            "advisor": lambda a: setattr(a, "advisors_efter", baslinje_lints() + [lint("x", "WARN", "ny")]),
        }
        for ord_, satt in fall.items():
            with self.subTest(ord_=ord_):
                self.setUp()
                satt(self.api)
                d = self.drift(ej=("119", "131"))
                with self.assertRaisesRegex(z.Stopp, ord_):
                    d.kor()
                self.assertEqual(len(self.api.applicerat), 1, "131 körs aldrig efter ett stopp")
                self.assertEqual(len(d.kvitton), 1)
                self.assertIn(ord_.split()[0][:5], d.kvitton[0]["stopp"])
                self.assertEqual(self.api.skapade[0]["migration"], "119")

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
        self.assertEqual(self.api.skapade[0]["migration"], "119")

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

    def test_ci_las_alla_sidor(self):
        sidor = {1: [{"name": "x%d" % i, "status": "completed", "conclusion": "success"} for i in range(100)],
                 2: [{"name": "Kontrakt", "status": "completed", "conclusion": "failure"}]}

        class Gh:
            def get(self, path):
                sida = int(re.search(r"&page=(\d+)", path).group(1))
                return 200, {"check_runs": sidor.get(sida, []), "total_count": 101}
        self.assertEqual(z.ci_lage(Gh(), "a" * 40)[0], "rod")

    def test_checkout_maste_vara_main(self):
        self.api.head = "0" * 40
        with self.assertRaisesRegex(z.Stopp, "inte main"):
            self.drift().kor()

    def test_nummer_maste_sta_forst(self):
        with self.assertRaisesRegex(z.Stopp, "inte först"):
            self.drift(ej=("225", "119")).kor("119")
        with self.assertRaisesRegex(z.Stopp, "ej_i_drift"):
            self.drift(ej=("119",)).kor("224")

    def test_tillsammans_med_kraver_att_den_andra_ar_i_drift(self):
        d = self.drift(ej=("119",))
        d.status["driftordning"]["119"] = "Kör tillsammans med 039, direkt efter. Inga data ändras."
        with self.assertRaisesRegex(z.Stopp, "efter 039"):
            d.kor()
        self.assertEqual(self.api.applicerat, [])
        self.setUp()
        d = self.drift(ej=("119",))
        d.status["driftordning"]["119"] = "Kör tillsammans med 039, direkt efter. Inga data ändras."
        d.status["i_drift"].append("039")
        d.kor()
        self.assertEqual(len(self.api.applicerat), 1)

    def test_kor_efter_kraver_tidigare_migration(self):
        d = self.drift(ej=("119",))
        d.status["driftordning"]["119"] = "Kör efter 118. Inga resultat ändras."
        d.status["i_drift"].remove("118")
        with self.assertRaisesRegex(z.Stopp, "efter 118"):
            d.kor()
        self.assertEqual(self.api.applicerat, [])

    def test_forbehall_i_driftordningen(self):
        status = {"driftordning": {"225": "Kör efter 224. Växeln måste driftsättas om efter migrationen.",
                                   "300": "Kör efter 299. Inga data ändras. Ej i drift; kräver eget ja.",
                                   "234": "Kör tillsammans med 039, direkt efter."}}
        self.assertIsNotNone(z.forbehall("225", status)[0])
        self.assertEqual(z.forbehall("300", status), (None, ["299"]))
        self.assertEqual(z.forbehall("234", status), (None, ["039"]), "tillsammans med 039 kräver 039 i drift")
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

    def test_dataandring_redovisas_i_kvittot(self):
        k = self.k()
        k["dataandringar"] = ["update av befintliga rader i zeus_workspaces"]
        k["torr"] = "rader: public.zeus_workspaces: 3 uppdaterade, 0 borttagna | zeus_selftest_x 2/2"
        md = z.kvitto_md(k)
        self.assertIn("## Data ändrad", md)
        self.assertIn("- update av befintliga rader i zeus_workspaces", md)
        self.assertIn("3 uppdaterade", md)
        self.assertIn("Data ändrad: update av befintliga rader i zeus_workspaces", z.status_rad(k))
        self.assertNotIn("Data ändrad", z.kvitto_md(self.k()))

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

    def test_sakert_fel_maskerar(self):
        fel = z.sakert_fel({"message": 'ERROR:  22P02: invalid input syntax for type integer: "sk_live_abc123SECRET"'})
        self.assertTrue(fel.startswith("SQLSTATE 22P02: "))
        self.assertNotIn("sk_live", fel)
        self.assertNotIn("SECRET", fel)
        self.assertLessEqual(len(fel), len("SQLSTATE 22P02: ") + 80)
        self.assertNotIn("abcdefghijklmnopqrstuvwxyz0123", z.sakert_fel({"message": "x abcdefghijklmnopqrstuvwxyz0123"}))

    def test_kvitton_mellan_jobben(self):
        k = self.k()
        k["advisors"] = {"rls_enabled_no_policy|INFO": 13, "<script>|X": 1}
        ut = z.kvitton_fran_json(z.kvitton_till_json([k]))[0]
        self.assertEqual(ut["installerad"], k["installerad"])
        self.assertEqual(ut["advisors"], {"rls_enabled_no_policy|INFO": 13})
        for falt, varde in (("nr", "1; x"), ("main", "main"), ("fil", "../x.sql"), ("marke", "fel")):
            with self.subTest(falt=falt):
                d = json.loads(z.kvitton_till_json([k]))
                d[0][falt] = varde
                with self.assertRaises(z.Stopp):
                    z.kvitton_fran_json(json.dumps(d))

    def test_kvittojobbet_vagrar_med_nyckeln(self):
        with mock.patch.dict("os.environ", {"SUPABASE_ACCESS_TOKEN": TOKEN, "ZEUS_DRIFT_KVITTON": "[]"}):
            self.assertEqual(z.main(["--kvitto-skriv"]), 1)
            self.assertEqual(z.main(["--kvitto-pr"]), 1)
        with mock.patch.dict("os.environ", {"GITHUB_TOKEN": "gh", "ZEUS_DRIFT_KVITTON": "[]"}):
            self.assertEqual(z.main(["--kvitto-skriv"]), 1, "byggsteget får inte ha GITHUB_TOKEN")

    def test_stopp_flyttar_inte_numret(self):
        import shutil
        import tempfile
        with tempfile.TemporaryDirectory() as tmp:
            tmp = Path(tmp)
            (tmp / "docs" / "reviews").mkdir(parents=True)
            for src in (z.STATUS, z.README, z.KARTA):
                (tmp / src.relative_to(ROOT)).parent.mkdir(parents=True, exist_ok=True)
                shutil.copy(src, tmp / src.relative_to(ROOT))
            with mock.patch.multiple(z, ROOT=tmp, STATUS=tmp / z.STATUS.relative_to(ROOT),
                                     README=tmp / z.README.relative_to(ROOT), KARTA=tmp / z.KARTA.relative_to(ROOT)):
                andrade = z.skriv_kvitton([self.k(nr="225", stopp="nya advisor-fynd")])
                self.assertEqual(andrade, ["docs/reviews/MIGRATION-225-DRIFT-STOPP-2026-11-05.md"])
                self.assertEqual((tmp / "supabase/migrations/STATUS.json").read_bytes(), z.STATUS.read_bytes())
                md = (tmp / andrade[0]).read_text(encoding="utf-8")
                self.assertTrue(md.startswith("# STOPP: migration 225"))
                self.assertIn("ska inte mergas som ett lyckat kvitto", md)
                self.assertIn("**inte godkänd**", md)

    def test_bygget_som_artefakt(self):
        import tempfile
        with tempfile.TemporaryDirectory() as tmp:
            tmp = Path(tmp)
            kalla, ut, mal = tmp / "kalla", tmp / "ut", tmp / "mal"
            for rot in (kalla, mal):
                (rot / "sites-admin" / "v3").mkdir(parents=True)
            (kalla / "sites-admin" / "v3" / "index.html").write_text("<p>v3</p>", encoding="utf-8")
            (kalla / "sites-admin" / "index.html").write_text("<p>admin</p>", encoding="utf-8")
            with mock.patch.object(z, "ROOT", kalla):
                z.spara_bygget(ut)
            self.assertEqual(sorted(p.name for p in ut.iterdir()), ["index.html", "v3-index.html"])
            with mock.patch.object(z, "ROOT", mal):
                self.assertEqual(z.las_bygget(ut), list(z.BYGGDA))
                self.assertEqual((mal / "sites-admin" / "v3" / "index.html").read_text(encoding="utf-8"), "<p>v3</p>")
                (ut / "extra.sh").write_text("x", encoding="utf-8")
                with self.assertRaisesRegex(z.Stopp, "fel filer"):
                    z.las_bygget(ut)
                (ut / "extra.sh").unlink()
                (ut / "index.html").unlink()
                (ut / "index.html").symlink_to(tmp / "kalla" / "sites-admin" / "index.html")
                with self.assertRaisesRegex(z.Stopp, "vanlig fil"):
                    z.las_bygget(ut)
                (ut / "index.html").unlink()
                (ut / "index.html").write_bytes(b"a\x00b")
                with self.assertRaisesRegex(z.Stopp, "NUL"):
                    z.las_bygget(ut)
                with self.assertRaisesRegex(z.Stopp, "saknas"):
                    z.las_bygget(tmp / "finns_inte")

    def test_sjalvtestens_text_lamnar_aldrig_databasen(self):
        # Granskningen av d847635 (P3-6): bara räkneverk, aldrig kolumnen test.
        sql = z.sjalvtest_block(["zeus_selftest_a"], "ok_x", "fel_x")
        self.assertNotIn("string_agg", sql)
        self.assertNotIn("test", sql.replace("zeus_selftest_a", ""))
        ok, text = z.tolka_raise(400, {"message": "ERROR: P0001: fel_x: | zeus_selftest_a: hemlig_projekt Kund AB 1 av 2 rader inte ok"},
                                 "ok_x", "fel_x")
        self.assertFalse(ok)
        self.assertNotIn("hemlig", text)
        self.assertNotIn("Kund", text)
        self.assertIn("zeus_selftest_a: *** *** *** 1 av 2 rader inte ok", text)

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

    def jobb(self, namn):
        return re.search(r"(?ms)^  %s:\n(.*?)(?=^  [a-z][a-z0-9-]*:\n|\Z)" % re.escape(namn), self.wf).group(1)

    def test_rattigheter_per_jobb(self):
        self.assertIn("\npermissions:\n  contents: read\n\nconcurrency:", self.wf)
        drift = self.jobb("zeus-drift")
        self.assertIn("    permissions:\n      contents: read\n      checks: read\n    outputs:", drift)
        kvitto = self.jobb("zeus-drift-kvitto")
        self.assertIn("    permissions:\n      contents: write\n      pull-requests: write\n", kvitto)
        self.assertNotIn("actions: write", self.wf)
        self.assertNotIn("id-token", self.wf)

    def test_nyckeln_och_byggkoden_ar_i_olika_jobb(self):
        drift, bygg, kvitto = self.jobb("zeus-drift"), self.jobb("zeus-drift-bygg"), self.jobb("zeus-drift-kvitto")
        self.assertIn("secrets.SUPABASE_ACCESS_TOKEN", drift)
        for jobb in (bygg, kvitto):
            self.assertNotIn("secrets", jobb)
            self.assertNotIn("environment", jobb)
            self.assertIn("persist-credentials: false", jobb)
        self.assertNotIn("node", drift)
        self.assertNotIn("build.mjs", drift)
        # Granskningen av 7c2aecf (P3-1): grinden med nyckeln körs isolerat.
        self.assertIn("\n          python3 -I scripts/zeus_drift.py\n", drift)
        # Granskningen av d847635 (P2-4): byggkoden körs i ett eget jobb utan skrivtoken; kvittojobbet med
        # GITHUB_TOKEN checkar ut grinden på nytt och läser bara artefakten.
        self.assertIn("    permissions:\n      contents: read\n    steps:", bygg)
        self.assertNotIn("GITHUB_TOKEN", bygg)
        self.assertNotIn("github.token", bygg)
        self.assertIn('run: python3 scripts/zeus_drift.py --kvitto-skriv --bygg "$RUNNER_TEMP/zeus-drift-bygg"\n', bygg)
        self.assertIn("actions/upload-artifact@", bygg)
        self.assertIn("path: ${{ runner.temp }}/zeus-drift-bygg/\n", bygg)
        self.assertNotIn("--kvitto-skriv", kvitto)
        self.assertNotIn("upload-artifact", kvitto)
        self.assertIn("actions/download-artifact@", kvitto)
        self.assertIn("path: ${{ runner.temp }}/zeus-drift-bygg\n", kvitto)
        self.assertIn('run: python3 -I scripts/zeus_drift.py --kvitto-pr --bygg "$RUNNER_TEMP/zeus-drift-bygg"\n',
                      kvitto)
        self.assertIn("GITHUB_TOKEN: ${{ github.token }}", kvitto)
        self.assertEqual(kvitto.count("run: "), 1, "kvittojobbet kör bara grinden")
        for jobb in (bygg, kvitto):
            self.assertEqual(jobb.count("ZEUS_DRIFT_KVITTON: ${{ needs.zeus-drift.outputs.kvitton }}\n"), 1)
            self.assertIn("if: always() && github.ref == 'refs/heads/main' &&", jobb)
        self.assertIn("needs: zeus-drift\n", bygg)
        self.assertIn("needs: [zeus-drift, zeus-drift-bygg]\n", kvitto)
        self.assertIn("needs.zeus-drift-bygg.result == 'success'", kvitto)
        # Bara grindkoden körs i jobbet med nyckeln: scripts/zeus_drift.py importerar bara scripts/drift_klassa.py.
        kod = (ROOT / "scripts" / "zeus_drift.py").read_text(encoding="utf-8")
        egna = set(re.findall(r"^from (scripts|cloud)[ .](\S+)", kod, re.M))
        self.assertEqual(egna, {("scripts", "import")})
        self.assertIn("from scripts import drift_klassa", kod)


class GitRepo:
    """Ett eget git-repo i en tempkatalog med klassaren och z.ROOT pekad dit."""

    def satt_upp(self):
        import shutil
        import subprocess
        import tempfile
        self.rot = Path(tempfile.mkdtemp(prefix="zeus-drift-prov-"))
        self.addCleanup(shutil.rmtree, self.rot, True)
        (self.rot / "scripts").mkdir()
        (self.rot / "supabase" / "migrations").mkdir(parents=True)
        self.kod = (ROOT / "scripts" / "drift_klassa.py").read_text(encoding="utf-8")

        def g(*args):
            return subprocess.run(["git", "-c", "user.name=prov", "-c", "user.email=prov@example.invalid",
                                   "-c", "commit.gpgsign=false", *args], cwd=self.rot, check=True,
                                  capture_output=True, text=True).stdout.strip()
        self.g = g
        g("init", "-q", "-b", "main")
        (self.rot / "scripts" / "drift_klassa.py").write_text(self.kod, encoding="utf-8")
        (self.rot / "supabase" / "migrations" / "100_bas.sql").write_text(
            "create table zeus_bas_100 (id int primary key);\nalter table zeus_bas_100 enable row level security;\n",
            encoding="utf-8")
        (self.rot / "supabase" / "migrations" / "STATUS.json").write_text("{}\n", encoding="utf-8")
        g("add", "-A")
        g("commit", "-q", "-m", "klassaren")
        patch = mock.patch.object(z, "ROOT", self.rot)
        patch.start()
        self.addCleanup(patch.stop)
        z._KLASSARE.clear()
        self.addCleanup(z._KLASSARE.clear)

    def commit(self, filer, meddelande):
        for namn, text in filer.items():
            if text is None:
                (self.rot / namn).unlink()
            else:
                (self.rot / namn).write_text(text, encoding="utf-8")
        self.g("add", "-A")
        self.g("commit", "-q", "-m", meddelande)
        return self.g("rev-parse", "HEAD")


NY = "create table zeus_prov_%s (id int primary key);\nalter table zeus_prov_%s enable row level security;\n"


class KlassarenFranForaldern(GitRepo, unittest.TestCase):
    """Granskningen av 7c2aecf (P2-1) och 98e8aeb (P1-1, P2): flödet klassar med klassaren och historiken från
    föräldern till commiten som förde in migrationen på main, och stannar (BK-C) om samma commit ändrar grindens
    filer eller en annan migration, eller om numret inte är högre än alla i föräldern."""

    def setUp(self):
        self.satt_upp()

    def stopp(self, mig, sha, ord_):
        with self.assertRaises(z.Stopp) as e:
            z.klassa(self.rot / mig, sha)
        self.assertTrue(e.exception.bkc)
        self.assertIn(ord_, e.exception.orsak)

    def test_klassaren_och_historiken_tas_fran_foraldern(self):
        mig = "supabase/migrations/240_prov.sql"
        sha = self.commit({mig: NY % (240, 240)}, "240")
        r = z.klassa(self.rot / mig, sha)
        self.assertEqual(r.klass, "BK-A", r.orsaker)
        self.assertEqual(r.nya_objekt["relationer"], ["zeus_prov_240"])
        modul = z._KLASSARE[self.g("rev-parse", sha + "^1")]
        self.assertNotEqual(Path(modul.__file__).parent, self.rot / "scripts")
        self.assertNotEqual(modul.MIGRATIONER, (self.rot / "supabase" / "migrations").resolve())
        self.assertEqual(sorted(p.name for p in modul.MIGRATIONER.glob("*.sql")), ["100_bas.sql"])

    def test_klassaren_andrad_i_samma_commit_ar_bk_c(self):
        mig = "supabase/migrations/241_prov.sql"
        slapp = self.kod.replace('return "BK-C" if self.orsaker else "BK-A"', 'return "BK-A"')
        self.assertNotEqual(slapp, self.kod)
        sha = self.commit({"scripts/drift_klassa.py": slapp, mig: "drop table board_projects;\n"}, "241")
        self.stopp(mig, sha, "grindens filer")

    def test_grindkoden_andrad_i_samma_commit_ar_bk_c(self):
        for n, fil in enumerate(("scripts/zeus_drift.py", ".github/workflows/zeus-drift.yml", ".github/CODEOWNERS")):
            with self.subTest(fil=fil):
                (self.rot / fil).parent.mkdir(parents=True, exist_ok=True)
                mig = "supabase/migrations/%d_prov.sql" % (250 + n)
                sha = self.commit({fil: "andrad %d\n" % n, mig: NY % (250 + n, 250 + n)}, fil)
                self.stopp(mig, sha, "grindens filer")

    def test_lagt_nummer_ar_bk_c(self):
        # h1/h2: ett ledigt nummer under det högsta i föräldern (som 131 när 234 finns).
        self.commit({"supabase/migrations/150_senare.sql": NY % (150, 150)}, "150")
        mig = "supabase/migrations/131_lagt.sql"
        sha = self.commit({mig: NY % (131, 131)}, "131")
        self.stopp(mig, sha, "ett nytt nummer ska vara högre")

    def test_andrad_befintlig_migration_i_samma_commit_ar_bk_c(self):
        # 147-fallet: commiten tar bort create table ur en redan körd migration och lägger till en ny.
        mig = "supabase/migrations/260_prov.sql"
        sha = self.commit({"supabase/migrations/100_bas.sql": "select 1;\n", mig: NY % (260, 260)}, "260")
        self.stopp(mig, sha, "befintliga migrationsfilen supabase/migrations/100_bas.sql")
        mig = "supabase/migrations/261_prov.sql"
        sha = self.commit({"supabase/migrations/100_bas.sql": None, mig: NY % (261, 261)}, "261")
        self.stopp(mig, sha, "100_bas.sql (D)")

    def test_status_far_andras_i_samma_commit(self):
        mig = "supabase/migrations/270_prov.sql"
        sha = self.commit({"supabase/migrations/STATUS.json": '{"x": 1}\n', mig: NY % (270, 270)}, "270")
        self.assertEqual(z.klassa(self.rot / mig, sha).klass, "BK-A")

    def test_migration_andrad_efter_main_ar_bk_c(self):
        mig = "supabase/migrations/280_prov.sql"
        self.commit({mig: NY % (280, 280)}, "280")
        sha = self.commit({mig: NY % (280, 280) + "select 1;\n"}, "280 igen")
        self.stopp(mig, sha, "ändrades efter att den fanns på main")

    def test_slapp_klassare_i_foraldern_galler_inte_senare_andring(self):
        mig = "supabase/migrations/242_prov.sql"
        sha = self.commit({mig: "drop table board_projects;\n"}, "242")
        slapp = self.kod.replace('return "BK-C" if self.orsaker else "BK-A"', 'return "BK-A"')
        main = self.commit({"scripts/drift_klassa.py": slapp}, "slapp klassare efteråt")
        self.assertEqual(z.inford_commit(main, mig), sha)
        self.assertEqual(z.klassa(self.rot / mig, z.inford_commit(main, mig)).klass, "BK-C")

    def test_utan_klassare_i_foraldern_ar_bk_c(self):
        self.g("rm", "-q", "scripts/drift_klassa.py")
        self.g("commit", "-q", "-m", "bort")
        mig = "supabase/migrations/243_prov.sql"
        sha = self.commit({mig: NY % (243, 243)}, "243")
        self.stopp(mig, sha, "klassaren finns inte")

    def test_finns_redan_block(self):
        mig = "supabase/migrations/244_prov.sql"
        sha = self.commit({mig: NY % (244, 244) + "create or replace function zeus_f_244() returns int language sql "
                                                  "set search_path = public, pg_temp as $$ select 1 $$;\n"
                                                  "revoke all on function zeus_f_244() from public, anon;\n"}, "244")
        r = z.klassa(self.rot / mig, sha)
        self.assertEqual(r.klass, "BK-A", r.orsaker)
        block = z.finns_redan_block(r)
        self.assertIn("to_regclass('public.zeus_prov_244') is not null", block)
        self.assertIn("p.proname = 'zeus_f_244'", block)
        self.assertIn("raise exception 'zeus_drift_finns_redan'", block)

    def test_flodet_anvander_klassaren_fran_foraldern(self):
        kod = (ROOT / "scripts" / "zeus_drift.py").read_text(encoding="utf-8")
        self.assertNotIn("drift_klassa.klassa_fil(", kod)
        self.assertEqual(kod.count("r = klassa(fil, "), 2)
        # P3: samma commit (--first-parent) för CI och klassning.
        self.assertIn("fil_commit = inford_commit(main, rel)", kod)
        self.assertNotIn('git("log", "-1", "--format=%H"', kod)


class RiktigtFlode(GitRepo, unittest.TestCase):
    """Granskningen av 98e8aeb (P3): hela flödet med en riktig BK-A-migration med självtest, klassad av klassaren från
    föräldern i ett eget git-repo, utan FakeKlassare."""

    MIG = ("create table zeus_riktig_300 (id int primary key, namn text not null);\n"
           "alter table zeus_riktig_300 enable row level security;\n"
           "create or replace function zeus_selftest_riktig_300()\n"
           "returns table (test text, ok boolean, detalj text)\n"
           "language plpgsql security definer set search_path = public, pg_temp as $$\n"
           "declare msg text;\nbegin\n  begin\n    insert into zeus_riktig_300 (id, namn) values (1, 'x');\n"
           "    raise exception 'zeus_selftest_rollback';\n  exception when others then\n"
           "    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;\n  end;\n"
           "  test := 'insert'; ok := msg is null; detalj := msg; return next;\nend $$;\n"
           "revoke all on function zeus_selftest_riktig_300() from public, anon, authenticated, service_role;\n")

    def setUp(self):
        self.satt_upp()
        self.rel = "supabase/migrations/300_riktig.sql"
        self.head = self.commit({self.rel: self.MIG}, "300")
        self.api = FakeApi(self.head)
        self.api.torr_svar = None

    def test_bk_a_med_sjalvtest_installeras(self):
        api = self.api
        orig = api.__call__

        def svar(url, method="GET", headers=None, body=None, timeout=0):
            sql = (body or {}).get("query", "") if isinstance(body, dict) else ""
            if url.endswith("/database/query") and sql.startswith("begin;"):
                api.anrop.append((url, method, headers, body))
                ok = re.search(r"raise exception '(zeus_drift_torr_ok_[0-9a-f]{32}):%'", sql).group(1)
                return 400, {"message": "ERROR: P0001: %s:rader: inga | zeus_selftest_riktig_300 1/1" % ok}
            if url.endswith("/database/query") and sql.startswith("do $zeus_drift_kontroll$"):
                api.anrop.append((url, method, headers, body))
                ok = re.search(r"raise exception '(zeus_drift_sjalvtest_ok_[0-9a-f]{32}):%'", sql).group(1)
                return 400, {"message": "ERROR: P0001: %s: zeus_selftest_riktig_300 1/1" % ok}
            return orig(url, method, headers, body, timeout)
        d = z.Drift(z.Supabase(TOKEN, http=svar), z.GitHub("gh-prov", http=svar), logg=lambda x: None,
                    nu=lambda: datetime.datetime(2026, 11, 6, 18, 0, 0, tzinfo=datetime.timezone.utc))
        d.status = {"i_drift": ["100"], "ej_i_drift": ["300"], "driftordning": {}}
        d.kor()
        self.assertEqual(len(api.applicerat), 1)
        self.assertEqual(api.applicerat[0]["name"], "300_riktig")
        torr = next(s for s in api.sql() if s.startswith("begin;"))
        self.assertIn("to_regclass('public.zeus_riktig_300') is not null", torr)
        self.assertLess(torr.index("zeus_drift_finns_redan"), torr.index("create table zeus_riktig_300"))
        self.assertIn("zeus_selftest_riktig_300()", torr)
        k = d.kvitton[0]
        self.assertIsNone(k["stopp"])
        self.assertEqual(k["fil_commit"], self.head)
        self.assertEqual(api.skapade, [])


if __name__ == "__main__":
    unittest.main()
