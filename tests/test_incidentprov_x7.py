"""X7 (docs/zeus/BYGGPLAN.json): tre incidenter som nattliga prov. Den här filen prövar delarna utan databas.

- Utlåtandet och lägena i tests/db/x7_lage.py: fall 1 får stå som "väntar på X6" bara med det kända felet, bara medan
  X6 inte är klar, och aldrig som grönt; ett saknat eller okänt utfall är rött.
- Databasprovet tests/db/incidentprov_907.sh finns i selftest.sh:s slutprov (natten kör det) och har giltig syntax.
- Fall 2, Växelns del: tests/x7/formkontroll_x7_test.ts körs med deno när deno finns, och ingen anropare sätter
  kraver_json_block (Växelns första-block-regel skulle då neka ett giltigt svar som citerar formatinstruktionen).
- Fall 3, molnets del (cloud/projektpr.py, #1138): på projektvägen mergas en PR med grön CI utan behörig granskare och
  rådet sparas, utan granskningshinder; röd CI mergas aldrig; utan rådet (självbygget) blir det hindret och ingen merge.
Körs av kontrakt.yml ("Alla Python-tester").
"""
import importlib.util
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
if str(REPO) not in sys.path:
    sys.path.insert(0, str(REPO))
_spec = importlib.util.spec_from_file_location("x7_lage", REPO / "tests" / "db" / "x7_lage.py")
x7 = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(x7)

GRONT = [
    "x7 fall1 status ok planen står som förslag och godkännandet nekades: zeus_spärr: byggplanen saknar ett giltigt läskvitto",
    "x7 fall1 atgard ok avvakta (planen väntar på ett läst repo)",
    "x7 fall1 ater ok planen mot det lästa repot godkändes och fick sin order",
    "x7 fall2 atgard ok kalla_in_specialist (ärende byggplan_omforsok hos claude), ingen fråga och ingen felkö",
    "x7 fall2 ater ok nästa giltiga svar blev ett planförslag med sin fråga om godkännande",
    "x7 fall2 status ok sex giltiga svar i fem familjer blev planförslag",
    "x7 fall3 status ok ordern stoppad med granskningshindret, natten avslutad i steget pr med hindret",
    "x7 fall3 atgard ok kalla_in_specialist (ärende granskningshinder hos codex)",
    "x7 fall3 ater ok nästa natt mergades på grön CI och nådde mergad",
]
DEFEKT = {
    "status": "x7 fall1 status DEFEKT planen godkändes utan läst repo (repo_orsak repo_saknas, inget läskvitto) och fick en order",
    "atgard": "x7 fall1 atgard DEFEKT bestall_byggorder (fel vid P2): 1 order mot ett oläst repo",
}
KAN_VANTA = ("kan_vanta", "X6 står som redo i BYGGPLAN.json och dess migration finns inte")
STRIKT = ("strikt", "X6 står som klar i BYGGPLAN.json")


def med(rader, **byt):
    """GRONT med fall 1:s delar utbytta (byt: del -> rad, eller None för att ta bort raden)."""
    ut = []
    for r in rader:
        del_ = r.split(" ")[2] if r.startswith("x7 fall1 ") else None
        if del_ in byt:
            if byt[del_] is not None:
                ut.append(byt[del_])
        else:
            ut.append(r)
    return ut


class Utlatandet(unittest.TestCase):
    def test_alla_ok_ar_tre_grona(self):
        kod, text = x7.bedom(GRONT, KAN_VANTA)
        self.assertEqual(kod, 0, text)
        self.assertIn("X7: 3 av 3 fall gröna", text)
        self.assertNotIn("VÄNTAR", text)

    def test_kant_fel_i_fall1_vantar_och_ar_inte_gront(self):
        kod, text = x7.bedom(med(GRONT, **DEFEKT), KAN_VANTA)
        self.assertEqual(kod, 0, text)
        self.assertIn("fall1 (plan godkänd utan läst repo (27/11 07:03)): VÄNTAR PÅ X6, inte grönt", text)
        self.assertIn("X7: 2 av 3 fall gröna, 1 väntar på X6 (inte grönt)", text)
        self.assertNotRegex(text, r"fall1 \([^)]*\)\): grönt")

    def test_kant_fel_ar_rott_nar_x6_ar_klar(self):
        kod, text = x7.bedom(med(GRONT, **DEFEKT), STRIKT)
        self.assertEqual(kod, 1, text)
        self.assertIn("RÖTT: felet från 27/11 07:03 finns kvar fast X6 står som klar", text)

    def test_kant_fel_bara_i_en_del_ar_rott(self):
        for del_ in DEFEKT:
            with self.subTest(del_=del_):
                kod, text = x7.bedom(med(GRONT, **{del_: DEFEKT[del_]}), KAN_VANTA)
                self.assertEqual(kod, 1, text)

    def test_kant_fel_utan_aterupptagning_ar_rott(self):
        kod, text = x7.bedom(med(GRONT, ater="x7 fall1 ater FEL status godkand", **DEFEKT), KAN_VANTA)
        self.assertEqual(kod, 1, text)

    def test_defekt_godtas_bara_i_fall1(self):
        rader = [r.replace("x7 fall3 status ok", "x7 fall3 status DEFEKT") for r in GRONT]
        kod, text = x7.bedom(rader, KAN_VANTA)
        self.assertEqual(kod, 1, text)
        self.assertIn("DEFEKT godtas bara i fall 1", text)

    def test_fel_saknad_dubbel_sql_och_okand_rad_ar_rott(self):
        fall = {
            "fel": [r.replace("x7 fall2 atgard ok", "x7 fall2 atgard FEL") for r in GRONT],
            "saknad": [r for r in GRONT if not r.startswith("x7 fall3 ater ")],
            "dubbel": GRONT + [GRONT[0]],
            "sql": GRONT + ["x7 fall2 sql FEL ERROR: något"],
            "okand": GRONT + ["x7 fall9 status ok"],
            "tom": [],
        }
        for namn, rader in fall.items():
            with self.subTest(namn):
                kod, text = x7.bedom(rader, KAN_VANTA)
                self.assertEqual(kod, 1, text)
                self.assertIn("RÖTT", text)

    def test_andra_rader_ignoreras(self):
        kod, _ = x7.bedom(["X7 OK: driftlik bas", "BEGIN", ""] + GRONT, KAN_VANTA)
        self.assertEqual(kod, 0)


class Lagena(unittest.TestCase):
    def repo(self, x6_status=None, migration=False):
        d = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, d)
        (d / "docs" / "zeus").mkdir(parents=True)
        (d / "supabase" / "migrations").mkdir(parents=True)
        if x6_status is not None:
            (d / "docs" / "zeus" / "BYGGPLAN.json").write_text(json.dumps(
                {"uppgifter": [{"id": "X6", "status": x6_status}, {"id": "X7", "status": "redo"}]}), encoding="utf-8")
        if migration:
            (d / "supabase" / "migrations" / "383_planens_repokvitto.sql").write_text("-- x6\n", encoding="utf-8")
        return str(d)

    def test_x6_inte_klar_far_vanta(self):
        for s in ("redo", "pågår", "hinder"):
            with self.subTest(s):
                self.assertEqual(x7.lage(self.repo(s))[0], "kan_vanta")

    def test_x6_klar_eller_struken_ar_strikt(self):
        for s in ("klar", "struken"):
            with self.subTest(s):
                self.assertEqual(x7.lage(self.repo(s))[0], "strikt")

    def test_x6_migration_i_repot_ar_strikt(self):
        lage, skal = x7.lage(self.repo("redo", migration=True))
        self.assertEqual(lage, "strikt")
        self.assertIn("383_planens_repokvitto.sql", skal)

    def test_utan_plan_ar_strikt(self):
        self.assertEqual(x7.lage(self.repo(None))[0], "strikt")

    def test_dagens_repo_har_ett_lage(self):
        self.assertIn(x7.lage(str(REPO))[0], ("strikt", "kan_vanta"))

    def test_ordningen_har_sandladan_och_slutar_i_nummerordning(self):
        o = [f for f in x7.ordning(str(REPO)) if x7._nummer(f) not in x7.EFTER]
        self.assertIn("supabase/migrations/343_rokprov_natt.sql", o)
        self.assertIn("supabase/migrations/365_rokprov_inlamning_sha.sql", o)
        self.assertEqual(o.count("-"), 1)
        sist = [f for f in o if f != "-" and int(f.split("/")[-1][:3]) >= x7.SIST_FRAN]
        self.assertEqual(sist, sorted(sist))
        self.assertEqual(o[-len(sist):], sist)
        filer = sorted(f for f in os.listdir(REPO / "supabase" / "migrations") if re.match(r"^[0-9]{3}_.*\.sql$", f))
        self.assertEqual(len([f for f in o if f != "-"]), len(set(f for f in o if f != "-")))
        self.assertTrue(set("supabase/migrations/" + f for f in filer
                            if int(f[:3]) >= x7.SIST_FRAN and f[:3] not in x7.EFTER and f[:3] not in x7.UTAN_482) <= set(o))
        # 541 är det enda undantaget och provas på samma bas utan 482.
        self.assertEqual(x7.UTAN_482, {'541'})
        self.assertIn('-f "$DIR/qa_kravbevis_541.sql" || fel', (REPO / 'tests/db/incidentprov_907.sh').read_text(encoding='utf-8'))

    def test_407_installeras_efter_410(self):
        # 407 md5-låser 410:s källor för 262:s och 388:s självtester; före 410 stoppar 407 med "ingenting ändrat".
        o = x7.ordning(str(REPO))
        i407 = next(i for i, f in enumerate(o) if f.endswith("/407_borttagning_vakter.sql"))
        i410 = next(i for i, f in enumerate(o) if f.endswith("/410_projektledare_fore_plan.sql"))
        self.assertGreater(i407, i410)

    def test_372_installeras_efter_376(self):
        # 372:s vy läser zeus_projekt_leveranskvitton (376); fel ordning fäller basbygget.
        o = x7.ordning(str(REPO))
        nr = [x7._nummer(f) for f in o]
        if "372" in nr and "376" in nr:
            self.assertGreater(nr.index("372"), nr.index("376"))

    def test_beroende_flyttas_sist_bara_vid_fel_ordning(self):
        rader = ["a/370_x.sql", "a/372_y.sql", "-", "a/376_z.sql", "a/377_w.sql"]
        self.assertEqual(x7._beroenden_efter(rader),
                         ["a/370_x.sql", "-", "a/376_z.sql", "a/377_w.sql", "a/372_y.sql"])
        redan = ["a/376_z.sql", "a/372_y.sql"]
        self.assertEqual(x7._beroenden_efter(redan), redan)
        self.assertEqual(x7._beroenden_efter(["a/370_x.sql"]), ["a/370_x.sql"])


class Natten(unittest.TestCase):
    """Databasprovet är ett slutprov i selftest.sh, så att kontrakt.yml kör det varje natt."""

    def test_slutprovet_finns_och_kor_skriptet(self):
        text = (REPO / "tests" / "db" / "selftest.sh").read_text(encoding="utf-8")
        slutprov = re.search(r'^SLUTPROV="([^"]*)"$', text, re.M).group(1).split()
        self.assertEqual([p for p in slutprov if p.startswith("907:")], ["907:2"])
        block = re.search(r"^if hoppa 907; then :; elif .*?fi$", text, re.M | re.S).group(0)
        self.assertIn('sh "$DIR/incidentprov_907.sh" "$DB"', block)

    def test_skriptens_syntax_och_filer(self):
        sh = REPO / "tests" / "db" / "incidentprov_907.sh"
        for skal in ("sh", "bash"):
            if shutil.which(skal):
                r = subprocess.run([skal, "-n", str(sh)], capture_output=True, text=True)
                self.assertEqual(r.returncode, 0, r.stderr)
        text = sh.read_text(encoding="utf-8")
        for f in ("fixtur", "fall1", "fall2", "fall3"):
            self.assertTrue((REPO / "tests" / "db" / ("incidentprov_907_%s.sql" % f)).is_file(), f)
        self.assertIn('kor "${DB}_$f" "$f"', text)
        self.assertIn('x7_lage.py" bedom "$REPO"', text)
        # Varje fall skriver sina tre delar.
        for f in ("fall1", "fall2", "fall3"):
            sql = (REPO / "tests" / "db" / ("incidentprov_907_%s.sql" % f)).read_text(encoding="utf-8")
            for del_ in x7.DELAR:
                self.assertEqual(sql.count("select 'x7 %s %s ' ||" % (f, del_)), 1, (f, del_))


class Fall2Vaxeln(unittest.TestCase):
    def test_deno_provet(self):
        deno = shutil.which("deno")
        if not deno:
            self.skipTest("deno saknas; tests/x7/formkontroll_x7_test.ts körs där deno finns")
        r = subprocess.run([deno, "test", "--no-config", "--allow-read", "tests/x7/"], cwd=REPO, capture_output=True,
                           text=True, timeout=600)
        self.assertEqual(r.returncode, 0, r.stdout[-3000:] + r.stderr[-3000:])

    def test_kravet_ar_uttryckligt_i_vaxeln(self):
        core = (REPO / "supabase" / "functions" / "vaxel" / "core.ts").read_text(encoding="utf-8")
        kropp = core.split("export function anropKraverJsonBlock")[1].split("\n}\n")[0]
        self.assertIn("return b.kraver_json_block === true;", kropp)
        self.assertNotIn("promptBerOmJsonBlock", kropp)

    def test_ingen_anropare_satter_kravet(self):
        """Växeln tar det första ```json-blocket. Ett giltigt planförslag som citerar formatinstruktionen ("mellan ```json
        och ```") före blocket godtas av databasens mottagare men skulle nekas om en anropare satte kravet. Så länge
        ingen anropare gör det kan fall 2 inte komma tillbaka den vägen."""
        undantag = ("supabase/functions/vaxel/", "contracts/", "docs/", "tests/", ".git/")
        traffar = []
        for rot, kataloger, filer in os.walk(REPO):
            kataloger[:] = [k for k in kataloger if k not in (".git", "node_modules")]
            for f in filer:
                if not f.endswith((".py", ".ts", ".js", ".mjs", ".cjs", ".sql", ".yml", ".yaml", ".sh")):
                    continue
                rel = os.path.relpath(os.path.join(rot, f), REPO).replace(os.sep, "/")
                if rel.startswith(undantag):
                    continue
                try:
                    if "kraver_json_block" in Path(rot, f).read_text(encoding="utf-8", errors="ignore"):
                        traffar.append(rel)
                except OSError:
                    pass
        self.assertEqual(traffar, [], "en anropare sätter kraver_json_block; se tests/x7/formkontroll_x7_test.ts")


try:
    from cloud import test_projektpr as tp  # noqa: E402
except Exception as e:  # noqa: BLE001  molnets prov saknar ett beroende i den här miljön
    tp, _TP_FEL = None, e


@unittest.skipIf(tp is None, "cloud.test_projektpr kunde inte läsas")
class Fall3Molnet(unittest.TestCase):
    """Molnets del av fall 3 med molnprovets attrapper (lokalt bare-repo, fejkad GitHub och Växel)."""

    if tp is not None:
        setUp = tp.Flodet.setUp
        tearDown = tp.Flodet.tearDown
        run_git = tp.Flodet.run_git
        token = tp.Flodet.token
        kor = tp.Flodet.kor
        merges = tp.Flodet.merges
        BYGG = tp.Flodet.BYGG

    def test_gron_pr_utan_behorig_granskare_mergas_aldrig_tyst(self):
        gh = tp.FakeGitHub()
        # Läget 27/11 23:32: byggarens familj är den enda tillgängliga, så ingen behörig granskare finns.
        res, db, granskare = self.kor(self.BYGG, gh, granskare=None, familjer=lambda: ["anthropic"], typad=True)
        # Ägarbeslutet 2026-12-24: ingen merge utan granskning. Hindret anmäls; delen underkänns inte.
        self.assertIs(res["ok"], False)
        self.assertEqual(granskare.anrop, [])
        self.assertEqual(self.merges(gh), [])
        self.assertIn("zeus_byggorder_granskningshinder", db.namn())
        self.assertNotIn("zeus_byggorder_granskad", db.namn())

    def test_utan_typad_granskning_blir_det_ocksa_hindret(self):
        gh = tp.FakeGitHub()
        res, db, _ = self.kor(self.BYGG, gh, granskare=None, familjer=lambda: ["anthropic"])
        self.assertIs(res["ok"], False)
        self.assertEqual(res.get("verifieringsarbete"), "reservgranskare_saknas")
        self.assertEqual(self.merges(gh), [])
        self.assertIn("zeus_byggorder_granskningshinder", db.namn())

    def test_rod_ci_mergas_aldrig(self):
        gh = tp.FakeGitHub(ci="failure")
        res, db, _ = self.kor(self.BYGG, gh, granskare=None, familjer=lambda: ["anthropic"], typad=True)
        self.assertIs(res["ok"], False)
        self.assertEqual(self.merges(gh), [])

    def test_sandladans_order_gar_projektvagen(self):
        class Db:
            granskarfamiljer = None

            def installning(self, nyckel):
                return "zeus-projekt"
        env = {"ZEUS_BYGGARE_APP_ID": "1", "ZEUS_BYGGARE_APP_KEY": "k", "GITHUB_RUN_ID": "77"}
        o = tp.order(slug="rokprov-sandlada", repo="zeus-projekt/rokprov-sandlada")
        self.assertIs(tp.pp._projekt_forbered(o, Db(), env)["granskning_typad"], True)


if __name__ == "__main__":
    unittest.main()
