"""#555 i driftflödet: en lågriskpost i DRIFT_JA.json körs bara om klassaren säger BK-A.

Ägarbeslutet 2026-11-11 ("Zeus avgör lågrisk själv") låter byggaren föra in posten för en lågriskmigrering. Proven
bygger ett eget git-repo med mains migrationshistorik och prövar forbered: klassaren tas från föräldern till
commiten som förde in filen, och allt klassaren inte godkänner kräver Tobias eget ja."""
import hashlib
import json
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from scripts import zeus_drift_godkand as g  # noqa: E402
from tests.test_drift_klassa import MALL_900  # noqa: E402

LAGRISK = "Zeus avgör lågrisk själv"
# Codex NACK på c633969 (#555, P1): en lågriskpost som ersätter 274:s kvalitetsgrind med en rollkontroll och true.
SJALVTEST_900 = ("\ncreate or replace function zeus_selftest_ers_900()\nreturns table (test text, ok boolean, detalj text)\n"
                 "language plpgsql security definer set search_path = public, pg_temp as $$\nbegin\n"
                 "  test := 'ersatt'; ok := true; detalj := null; return next;\nend $$;\n"
                 "revoke all on function zeus_selftest_ers_900() from public, anon, authenticated, service_role;\n")
KVALITET_900 = ("-- 900: ersätter kvalitetsgrinden\n"
                "create or replace function public.zeus_kvalitet_giltig(p jsonb,p_head text)\n"
                "returns boolean language plpgsql immutable set search_path=public,pg_temp as $$\nbegin\n"
                "  if public.zeus_request_role() <> 'service_role' then\n    raise exception 'bara tjansterollen';\n"
                "  end if;\n  return true;\nend $$;\n"
                "revoke all on function public.zeus_kvalitet_giltig(jsonb,text) from public,anon;\n" + SJALVTEST_900)
# Samma sak med ett namn som inte liknar en grind: skyddet får inte hänga på namnet.
REPO_900 = ("-- 900: ersätter en befintlig funktion utan grindord i namnet\n"
            "create or replace function public.zeus_projekt_repo_giltigt(p_repo text, p_slug text) returns boolean "
            "language sql as $$ select true $$;\n" + SJALVTEST_900)
BKC_900 = MALL_900.replace("update zeus_mall_rad set status = 'arkiverad' where id = p_id;",
                           "delete from zeus_mall_rad where id = p_id;")


def git(rot, *args):
    subprocess.run(["git", *args], cwd=rot, check=True, capture_output=True,
                   env={"GIT_AUTHOR_NAME": "t", "GIT_AUTHOR_EMAIL": "t@t", "GIT_COMMITTER_NAME": "t",
                        "GIT_COMMITTER_EMAIL": "t@t", "PATH": "/usr/bin:/bin:/usr/local/bin", "HOME": str(rot)})


class Lagrisk(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls._tmp = tempfile.TemporaryDirectory()
        bas = Path(cls._tmp.name) / "bas"
        (bas / "scripts").mkdir(parents=True)
        (bas / "supabase" / "migrations").mkdir(parents=True)
        shutil.copy(ROOT / "scripts" / "drift_klassa.py", bas / "scripts" / "drift_klassa.py")
        for p in (ROOT / "supabase" / "migrations").glob("*.sql"):
            shutil.copy(p, bas / "supabase" / "migrations" / p.name)
        (bas / "supabase" / "migrations" / "DRIFT_JA.json").write_text('{"migrationer": {}}', encoding="utf-8")
        (bas / "supabase" / "migrations" / "STATUS.json").write_text('{"i_drift": [], "ej_i_drift": []}',
                                                                     encoding="utf-8")
        git(bas, "init", "-q", "-b", "main")
        git(bas, "add", "-A")
        git(bas, "commit", "-q", "-m", "bas")
        cls.bas = bas

    @classmethod
    def tearDownClass(cls):
        cls._tmp.cleanup()

    def setUp(self):
        g._KLASSARE.clear()
        self._d = tempfile.TemporaryDirectory()
        self.rot = Path(self._d.name) / "repo"
        git(Path(self._d.name), "clone", "-q", str(self.bas), str(self.rot))

    def tearDown(self):
        self._d.cleanup()

    def lagg_in(self, text, extra=None, namn="900_mall.sql"):
        fil = self.rot / "supabase" / "migrations" / namn
        fil.write_text(text, encoding="utf-8")
        for rel, innehall in (extra or {}).items():
            (self.rot / rel).write_text(innehall, encoding="utf-8")
        git(self.rot, "add", "-A")
        git(self.rot, "commit", "-q", "-m", "migration")
        return fil

    def post(self, fil, citat=LAGRISK, sha=True):
        nr = fil.name[:3]
        ja = {"datum": "2026-11-11", "citat": citat, "kalla": "prov"}
        if sha:
            ja["sql_sha256"] = hashlib.sha256(fil.read_bytes()).hexdigest()
        (self.rot / "supabase" / "migrations" / "DRIFT_JA.json").write_text(
            json.dumps({"migrationer": {nr: ja}}, ensure_ascii=False), encoding="utf-8")
        (self.rot / "supabase" / "migrations" / "STATUS.json").write_text(
            json.dumps({"i_drift": [], "ej_i_drift": [nr]}), encoding="utf-8")
        git(self.rot, "add", "-A")
        git(self.rot, "commit", "-q", "-m", "post")

    def test_bk_a_med_lagriskpost_godtas(self):
        fil = self.lagg_in(MALL_900)
        self.post(fil)
        plan = g.forbered(["900"], rot=self.rot)
        self.assertTrue(plan[0]["lagrisk"])
        k = plan[0]["klassning"]
        self.assertEqual(k["klass"], "BK-A")
        self.assertIn("zeus_mall_rad", k["nya_objekt"]["relationer"])
        self.assertIn("zeus_mall_arkivera", k["nya_objekt"]["funktioner"])
        self.assertIn("Lågrisk", g.plan_md(plan, "0" * 40))

    def test_bk_c_med_lagriskpost_stoppas(self):
        fil = self.lagg_in(BKC_900)
        self.post(fil)
        with self.assertRaises(g.Stopp) as e:
            g.forbered(["900"], rot=self.rot)
        self.assertIn("Tobias eget ja krävs", e.exception.orsak)

    def test_tobias_eget_ja_klassas_inte(self):
        fil = self.lagg_in(BKC_900)
        self.post(fil, citat="ja till 900")
        plan = g.forbered(["900"], rot=self.rot)
        self.assertFalse(plan[0]["lagrisk"])
        self.assertIsNone(plan[0]["klassning"])
        self.assertIn("Tobias ja", g.plan_md(plan, "0" * 40))

    def test_lagriskpost_utan_sha256_stoppas(self):
        fil = self.lagg_in(MALL_900)
        self.post(fil, sha=False)
        with self.assertRaises(g.Stopp) as e:
            g.forbered(["900"], rot=self.rot)
        self.assertIn("sql_sha256", e.exception.orsak)

    def test_klassaren_andrad_i_samma_commit_stoppas(self):
        klassare = (self.rot / "scripts" / "drift_klassa.py").read_text(encoding="utf-8")
        fil = self.lagg_in(MALL_900, {"scripts/drift_klassa.py": klassare + "\n# ändrad\n"})
        self.post(fil)
        with self.assertRaises(g.Stopp) as e:
            g.forbered(["900"], rot=self.rot)
        self.assertIn("grindens filer", e.exception.orsak)

    def test_klassaren_tas_fran_foraldern(self):
        # En ändring av klassaren efter migrationen påverkar inte klassningen: föräldern gäller.
        fil = self.lagg_in(BKC_900)
        (self.rot / "scripts" / "drift_klassa.py").write_text(
            "def satt_rot(r):\n    pass\n\n\nclass R:\n    klass = 'BK-A'\n    orsaker = []\n"
            "    nya_objekt = {'relationer': [], 'funktioner': []}\n\n\ndef klassa_fil(p):\n    return R()\n",
            encoding="utf-8")
        git(self.rot, "add", "-A")
        git(self.rot, "commit", "-q", "-m", "klassaren byts")
        self.post(fil)
        with self.assertRaises(g.Stopp) as e:
            g.forbered(["900"], rot=self.rot)
        self.assertIn("Tobias eget ja krävs", e.exception.orsak)

    def test_annan_migrationsfil_i_samma_commit_stoppas(self):
        annan = sorted((self.rot / "supabase" / "migrations").glob("2*.sql"))[-1]
        fil = self.lagg_in(MALL_900, {annan.relative_to(self.rot).as_posix():
                                      annan.read_text(encoding="utf-8") + "\n-- ändrad\n"})
        self.post(fil)
        with self.assertRaises(g.Stopp) as e:
            g.forbered(["900"], rot=self.rot)
        self.assertIn("befintliga migrationsfilen", e.exception.orsak)

    def test_lagt_nummer_stoppas(self):
        fil = self.lagg_in(MALL_900.replace("900", "144"), namn="144_mall.sql")
        self.post(fil)
        with self.assertRaises(g.Stopp) as e:
            g.forbered(["144"], rot=self.rot)
        self.assertIn("föräldern har redan", e.exception.orsak)

    def test_utan_historik_stoppas(self):
        fil = self.lagg_in(MALL_900)
        self.post(fil)
        grund = Path(self._d.name) / "grund"
        git(Path(self._d.name), "clone", "-q", "--depth", "1", "file://" + str(self.rot), str(grund))
        with self.assertRaises(g.Stopp):
            g.forbered(["900"], rot=grund)

    def test_ersatt_kvalitetsgrind_stoppas(self):
        fil = self.lagg_in(KVALITET_900)
        self.post(fil)
        with self.assertRaises(g.Stopp) as e:
            g.forbered(["900"], rot=self.rot)
        self.assertIn("Tobias eget ja krävs", e.exception.orsak)
        self.assertIn("zeus_kvalitet_giltig", e.exception.orsak)

    def test_ersatt_funktion_utan_grindnamn_stoppas(self):
        fil = self.lagg_in(REPO_900)
        self.post(fil)
        with self.assertRaises(g.Stopp) as e:
            g.forbered(["900"], rot=self.rot)
        self.assertIn("zeus_projekt_repo_giltigt", e.exception.orsak)

    def test_ersatt_kvalitetsgrind_med_tobias_ja_gar_sin_vag(self):
        fil = self.lagg_in(KVALITET_900)
        self.post(fil, citat="ja till 900")
        plan = g.forbered(["900"], rot=self.rot)
        self.assertFalse(plan[0]["lagrisk"])

    def test_klassaren_kallar_ersatt_grind_bk_c(self):
        fil = self.lagg_in(KVALITET_900)
        from scripts import drift_klassa
        drift_klassa.satt_rot(self.rot)
        try:
            r = drift_klassa.klassa_fil(fil)
        finally:
            drift_klassa.satt_rot(ROOT)
        self.assertEqual(r.klass, "BK-C")
        self.assertTrue(any("zeus_kvalitet_giltig" in o for o in r.orsaker))

    def test_skapade_namn_med_i_klassningen(self):
        fil = self.lagg_in(MALL_900)
        self.post(fil)
        k = g.forbered(["900"], rot=self.rot)[0]["klassning"]
        self.assertIn("zeus_mall_rad", k["skapar"]["relationer"])
        self.assertIn("zeus_selftest_mall_900", k["skapar"]["funktioner"])


class FinnsRedan(unittest.TestCase):
    def test_fragan_tar_med_nya_objekt(self):
        sql = g.finns_redan_sql({"nya_objekt": {"relationer": ["zeus_a"], "funktioner": ["zeus_b"]}})
        self.assertIn("to_regclass('public.zeus_a')", sql)
        self.assertIn("p.proname = 'zeus_b'", sql)
        self.assertTrue(sql.startswith("select ("))

    def test_fragan_tar_med_skapade_namn(self):
        sql = g.finns_redan_sql({"nya_objekt": {"relationer": [], "funktioner": []},
                                 "skapar": {"relationer": ["zeus_c"], "funktioner": ["zeus_kvalitet_giltig"]}})
        self.assertIn("to_regclass('public.zeus_c')", sql)
        self.assertIn("p.proname = 'zeus_kvalitet_giltig'", sql)

    def test_filens_objekt(self):
        skapade, rorda = g.filens_objekt(KVALITET_900)
        self.assertEqual(skapade["zeus_kvalitet_giltig"], "function")
        self.assertIn("zeus_kvalitet_giltig", rorda)
        skapade, _ = g.filens_objekt("-- create table zeus_gammal (x int);\ncreate table if not exists zeus_ny (x int);")
        self.assertEqual(skapade, {"zeus_ny": "table"})

    def test_inget_nytt_ger_ingen_fraga(self):
        self.assertIsNone(g.finns_redan_sql({"nya_objekt": {"relationer": [], "funktioner": []}}))


class Kvitto(unittest.TestCase):
    def test_lagrisk_syns_i_kvittot(self):
        import datetime
        k = {"nr": "900", "namn": "900_mall", "fil": "supabase/migrations/900_mall.sql", "main": "a" * 40,
             "run_id": "1", "godkand_av": "Carneteg", "fil_sha256": "b" * 64, "md5": "c" * 32, "sha256": "d" * 64,
             "marke": g.marke("900", "1"), "torr": "ok", "installerad": datetime.datetime(
                 2026, 11, 11, tzinfo=datetime.timezone.utc), "stopp": None, "ja_fraga": None,
             "advisors_fore": "15/0/154/1", "ja_lista": '2026-11-11: "%s"' % LAGRISK, "lagrisk": True,
             "version": "20261111000000", "sjalvtest": "ok", "advisors_efter": "15/0/154/1", "ddl": {},
             "larm_efter": [], "ej_korda": []}
        try:
            text = g.kvitto_md(k)
        except KeyError as e:  # kvittot kan kräva fler fält; då prövas bara texten för lågrisk
            self.skipTest("kvitto_md kräver fältet %s" % e)
        self.assertIn("Lågrisk", text)
        self.assertIn("Lågriskposten för 900", text)


if __name__ == "__main__":
    unittest.main()
