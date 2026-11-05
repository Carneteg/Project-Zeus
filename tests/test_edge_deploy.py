"""Prov för scripts/edge_deploy.py och .github/workflows/zeus-edge-deploy.yml (fas 2 steg 7).

Ändringsdetektering (även _shared och importer mellan funktioner), kraver.json, migrationer i drift,
nödstopp, deploy med rökprov, återställning med larm i beslutskön och kvitto. Inget nät: Supabase, CLI och
rökprovet är ersatta. Git körs i ett tillfälligt repo.
"""
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import edge_deploy as ed  # noqa: E402

WORKFLOW = ROOT / ".github" / "workflows" / "zeus-edge-deploy.yml"
KRAV_OK = {"migrationer": ["223"], "verify_jwt": False, "rokprov": {"metod": "OPTIONS", "status": 405}}


def _git(rot, *args):
    env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": str(rot), "GIT_CONFIG_NOSYSTEM": "1",
           "GIT_AUTHOR_NAME": "t", "GIT_AUTHOR_EMAIL": "t@x", "GIT_COMMITTER_NAME": "t", "GIT_COMMITTER_EMAIL": "t@x"}
    for k in ("GIT_AUTHOR_DATE", "GIT_COMMITTER_DATE"):
        if k in os.environ:
            env[k] = os.environ[k]
    return subprocess.run(["git", *args], cwd=str(rot), env=env, check=True, capture_output=True,
                          text=True).stdout.strip()


class Repo:
    """Ett litet repo med supabase/functions och supabase/migrations."""

    def __init__(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.rot = Path(self.tmp.name)
        _git(self.rot, "init", "-q", "-b", "main")
        self.skriv({
            "supabase/migrations/223_las_stor.sql": "select 1;\n",
            "supabase/migrations/225_nya_leverantorer.sql": "select 1;\n",
            "supabase/functions/_shared/vertex.ts": "export const V = 1;\n",
            "supabase/functions/_shared/ensam.ts": "export const E = 1;\n",
            "supabase/functions/vaxel/index.ts": 'import { V } from "../_shared/vertex.ts";\nimport { K } from "./core.ts";\n',
            "supabase/functions/vaxel/core.ts": "export const K = 1;\n",
            "supabase/functions/vaxel/kraver.json": json.dumps(KRAV_OK),
            "supabase/functions/nyckel/index.ts": 'import {\n  V,\n} from "../_shared/vertex.ts";\nexport { R } from "./kontroll.ts";\n',
            "supabase/functions/nyckel/kontroll.ts": "export const R = 1;\n",
            "supabase/functions/nyckel/kraver.json": json.dumps(dict(KRAV_OK, verify_jwt=True, migrationer=[],
                                                                       rokprov={"metod": "OPTIONS", "status": 200})),
            "supabase/functions/publicera/index.ts": "import { R } from '../nyckel/kontroll.ts';\n",
            "supabase/functions/publicera/kraver.json": json.dumps(dict(KRAV_OK, verify_jwt=True, migrationer=[])),
            "supabase/functions/ny/index.ts": "export {};\n",
        })
        self.forsta = self.commit("start", "2026-11-01T10:00:00Z")

    def skriv(self, filer):
        for namn, text in filer.items():
            p = self.rot / namn
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_text(text, encoding="utf-8")

    def commit(self, text, datum):
        _git(self.rot, "add", "-A")
        with mock.patch.dict(os.environ, {"GIT_AUTHOR_DATE": datum, "GIT_COMMITTER_DATE": datum}):
            _git(self.rot, "commit", "-q", "-m", text)
        return _git(self.rot, "rev-parse", "HEAD")

    def close(self):
        self.tmp.cleanup()


class ImporterOchAndringar(unittest.TestCase):
    def setUp(self):
        self.repo = Repo()
        self.addCleanup(self.repo.close)
        patcher = mock.patch.object(ed, "ROOT", self.repo.rot)
        patcher.start()
        self.addCleanup(patcher.stop)

    def test_importer_alla_former(self):
        text = ('import { a } from "./a.ts";\nimport type { B } from \'../_shared/b.ts\';\n'
                'export * from "./c.ts";\nimport "./d.ts";\nconst e = await import("./e.ts");\n'
                'import { f } from "jsr:@std/assert@1";\nimport x from "npm:y";\n')
        self.assertEqual(ed.importer(text), ["./a.ts", "../_shared/b.ts", "./c.ts", "./d.ts", "./e.ts"])

    def test_funktionsnamn_utan_shared(self):
        self.assertEqual(ed.funktionsnamn(self.repo.rot), ["ny", "nyckel", "publicera", "vaxel"])

    def test_stangningen_tar_med_shared_och_andra_funktioner(self):
        self.assertIn("supabase/functions/_shared/vertex.ts", ed.importstangning(self.repo.rot, "vaxel"))
        publicera = ed.importstangning(self.repo.rot, "publicera")
        self.assertIn("supabase/functions/nyckel/kontroll.ts", publicera)
        self.assertNotIn("supabase/functions/nyckel/index.ts", publicera)
        self.assertNotIn("supabase/functions/vaxel/kraver.json", ed.importstangning(self.repo.rot, "vaxel"))

    def test_shared_raknas_som_andring_i_alla_som_importerar(self):
        self.assertEqual(ed.berorda(self.repo.rot, {"supabase/functions/_shared/vertex.ts"}), ["nyckel", "vaxel"])
        self.assertEqual(ed.berorda(self.repo.rot, {"supabase/functions/_shared/ensam.ts"}), [])
        self.assertEqual(ed.berorda(self.repo.rot, {"supabase/functions/nyckel/kontroll.ts"}),
                         ["nyckel", "publicera"])
        # Bara det som deployas räknas: kraver.json och tester ändrar inget i drift.
        self.assertEqual(ed.berorda(self.repo.rot, {"supabase/functions/vaxel/kraver.json",
                                                    "supabase/functions/vaxel/vaxel_test.ts"}), [])
        self.assertEqual(ed.berorda(self.repo.rot, {"supabase/functions/vaxel/core.ts"}), ["vaxel"])

    def test_import_som_saknas_eller_lamnar_katalogen_ar_fel(self):
        self.repo.skriv({"supabase/functions/ny/index.ts": 'import "./finns-inte.ts";\n'})
        with self.assertRaisesRegex(ed.KravFel, "som inte finns"):
            ed.importstangning(self.repo.rot, "ny")
        self.repo.skriv({"supabase/functions/ny/index.ts": 'import "../../migrations/223_las_stor.sql";\n'})
        with self.assertRaisesRegex(ed.KravFel, "utanför"):
            ed.importstangning(self.repo.rot, "ny")

    def test_push_ger_funktionerna_som_andrats_mellan_fore_och_efter(self):
        self.repo.skriv({"supabase/functions/_shared/vertex.ts": "export const V = 2;\n"})
        efter = self.repo.commit("vertex", "2026-11-02T10:00:00Z")
        kand, lage = ed.valj("push", self.repo.forsta, efter, "", "")
        self.assertEqual(lage, "push")
        self.assertEqual(kand, [("nyckel", efter, False), ("vaxel", efter, False)])

    def test_push_utan_fore_faller_tillbaka_pa_vantande(self):
        efter = _git(self.repo.rot, "rev-parse", "HEAD")
        for fore in ("", ed.NOLL_SHA, "1" * 40):
            kand, lage = ed.valj("push", fore, efter, "", "")
            self.assertEqual(lage, "vantande")
            self.assertEqual([k[0] for k in kand], ["ny", "nyckel", "publicera", "vaxel"])

    def test_dispatch_med_funktion_och_commit(self):
        self.repo.skriv({"supabase/functions/vaxel/core.ts": "export const K = 2;\n"})
        efter = self.repo.commit("core", "2026-11-02T10:00:00Z")
        kand, lage = ed.valj("workflow_dispatch", "", efter, "vaxel", self.repo.forsta[:9])
        self.assertEqual((kand, lage), ([("vaxel", self.repo.forsta, True)], "dispatch"))
        kand, _ = ed.valj("workflow_dispatch", "", efter, "vaxel", "")
        self.assertEqual(kand, [("vaxel", efter, True)])
        for fel in (("okand", ""), ("../x", ""), ("vaxel", "zz"), ("vaxel", "1" * 40)):
            with self.assertRaises(ed.Stopp):
                ed.valj("workflow_dispatch", "", efter, *fel)

    def test_dispatch_commit_utanfor_main_nekas(self):
        _git(self.repo.rot, "checkout", "-q", "-b", "sido")
        self.repo.skriv({"supabase/functions/vaxel/core.ts": "export const K = 9;\n"})
        sido = self.repo.commit("sido", "2026-11-02T10:00:00Z")
        _git(self.repo.rot, "checkout", "-q", "main")
        with self.assertRaisesRegex(ed.Stopp, "mains historik"):
            ed.valj("workflow_dispatch", "", self.repo.forsta, "vaxel", sido)

    def test_vantar_pa_deploy_jamfor_committid_och_updated_at(self):
        self.assertTrue(ed.vantar_pa_deploy(1000, 999_999))
        self.assertFalse(ed.vantar_pa_deploy(1000, 1_000_000))
        self.assertFalse(ed.vantar_pa_deploy(0, 0))


class Krav(unittest.TestCase):
    def test_giltig_kravfil(self):
        self.assertEqual(ed.tolka_krav(json.dumps(dict(KRAV_OK, migrationer=["225", "223"], kommentar="x"))),
                         dict(KRAV_OK, migrationer=["223", "225"]))

    def test_ogiltiga_kravfiler(self):
        fel = [
            "inte json", "[]", json.dumps(dict(KRAV_OK, migrationer="223")),
            json.dumps(dict(KRAV_OK, migrationer=[223])), json.dumps(dict(KRAV_OK, migrationer=["22"])),
            json.dumps(dict(KRAV_OK, migrationer=["223", "223"])), json.dumps(dict(KRAV_OK, verify_jwt="false")),
            json.dumps({k: v for k, v in KRAV_OK.items() if k != "verify_jwt"}),
            json.dumps(dict(KRAV_OK, rokprov={"metod": "POST", "status": 200})),
            json.dumps(dict(KRAV_OK, rokprov={"metod": "OPTIONS", "status": 500})),
            json.dumps(dict(KRAV_OK, rokprov={"metod": "OPTIONS", "status": 401})),
            json.dumps(dict(KRAV_OK, rokprov={"metod": "OPTIONS", "status": 404})),
            json.dumps(dict(KRAV_OK, rokprov={"metod": "OPTIONS", "status": True})),
            json.dumps(dict(KRAV_OK, import_map="x.json")),
        ]
        for text in fel:
            with self.subTest(text=text), self.assertRaises(ed.KravFel):
                ed.tolka_krav(text)

    def test_repots_kravfiler(self):
        """Varje funktion i drift har en giltig kraver.json; jev-prova och marknadsdata har ingen."""
        bas = ROOT / "supabase" / "functions"
        med = {p.parent.name: ed.tolka_krav(p.read_text(encoding="utf-8")) for p in bas.glob("*/kraver.json")}
        self.assertEqual(set(ed.funktionsnamn(ROOT)) - set(med), {"jev-prova", "marknadsdata"})
        self.assertEqual({n for n, k in med.items() if not k["verify_jwt"]},
                         {"vaxel", "stripe-webhook", "utskick-svar", "avregistrera", "besok"})
        self.assertEqual(med["vaxel"]["migrationer"], ["167", "209", "223", "225"])
        self.assertIn("225", med["nyckelkontroll"]["migrationer"])
        filer = ed.migrationsfiler(ROOT)
        for namn, krav in med.items():
            for m in krav["migrationer"]:
                self.assertIn(m, filer, "%s kräver %s, som inte finns i supabase/migrations" % (namn, m))
        # Rökprovet är OPTIONS; funktioner som hanterar CORS svarar 200, övriga 405 (bara POST).
        for namn, krav in med.items():
            index = (bas / namn / "index.ts").read_text(encoding="utf-8")
            vantat = 200 if 'req.method === "OPTIONS"' in index else 405
            self.assertEqual(krav["rokprov"]["status"], vantat, namn)

    def test_kravfilen_foljer_inte_med_i_deployen(self):
        """CLI laddar bara upp importgrafen; kraver.json importeras aldrig."""
        for p in (ROOT / "supabase" / "functions").rglob("*.ts"):
            self.assertNotIn("kraver.json", p.read_text(encoding="utf-8"), str(p))

    def test_repots_importer(self):
        """_shared och nyckelkontroll/kontroll.ts räknas i alla funktioner som importerar dem."""
        self.assertEqual(ed.berorda(ROOT, {"supabase/functions/_shared/vertex.ts"}), ["nyckelkontroll", "vaxel"])
        self.assertEqual(ed.berorda(ROOT, {"supabase/functions/_shared/instantly.ts"}), ["avregistrera", "utskick"])
        self.assertEqual(ed.berorda(ROOT, {"supabase/functions/nyckelkontroll/kontroll.ts"}),
                         ["nyckelkontroll", "publicera", "stripe", "utskick"])
        # uppdrag.ts importeras inte av någon funktion (växeln nämner den bara i en kommentar).
        self.assertEqual(ed.berorda(ROOT, {"supabase/functions/_shared/uppdrag.ts"}), [])


class Migrationer(unittest.TestCase):
    FILER = {"039": "installning_angra", "079": "utskick_leverans", "080": "utskick_leverans_sjalvtest",
             "177": "budget_2500", "195": "styrning_fasgrind", "223": "las_stor", "225": "nya_leverantorer",
             "228": "nagot"}

    def test_namnen_i_drift(self):
        rader = [{"version": "20261105111552", "name": "223_las_stor"},
                 {"version": "20261030070503", "name": "budget_2500_177"},
                 {"version": "20261101192946", "name": "styrning_fasgrind"},
                 {"version": "20261017110904", "name": "utskick_leverans_sjalvtest_080"},
                 {"version": "20261013174533", "name": "065_installningar_sjalvtest_utan_039"}]
        self.assertEqual(ed.installerade(rader, self.FILER), {"079", "080", "177", "195", "223"})

    def test_saknad_migration_hindrar(self):
        i_drift = {"223"}
        self.assertEqual(ed.saknade_migrationer({"migrationer": ["223", "228"]}, i_drift), ["228"])
        self.assertEqual(ed.saknade_migrationer({"migrationer": ["223"]}, i_drift), [])

    def test_alla_migrationer_i_status_hittas_i_driftens_namn(self):
        """Mot en ögonblicksbild av schema_migrations 2026-11-05 (de namn som avviker från filnamnen)."""
        namn = ["agarbeslut_183", "budget_2500_177", "styrning_fasgrind", "arbetsrum_tradar", "forbedomning",
                "tak_golv", "utskick_leverans_sjalvtest_080", "nyckelkontroll", "223_las_stor",
                "065_installningar_sjalvtest_utan_039", "repair_vaxel_cache_columns_129"]
        inst = ed.installerade([{"name": n} for n in namn], ed.migrationsfiler(ROOT))
        self.assertTrue({"183", "177", "195", "196", "203", "205", "079", "080", "041", "223", "129"} <= inst)
        self.assertNotIn("039", inst)


class Nodstopp(unittest.TestCase):
    def test_bara_bevisat_av_slapper_igenom(self):
        self.assertTrue(ed.nodstopp_av([{"nodstopp": False}]))
        for rader in ([{"nodstopp": True}], [{"nodstopp": None}], [], None, [{}], "x",
                      [{"nodstopp": False}, {"nodstopp": False}], [{"nodstopp": "false"}]):
            self.assertFalse(ed.nodstopp_av(rader), rader)

    def test_olasbart_nodstopp_stoppar(self):
        sb = ed.Supabase.__new__(ed.Supabase)
        sb.sql = mock.Mock(side_effect=RuntimeError("HTTP 500"))
        with self.assertRaisesRegex(ed.Stopp, "nödstoppet"):
            sb.nodstopp_av()

    def test_nodstopp_ger_tom_plan(self):
        sb = FakeSb(nodstopp=False)
        plan, rader = ed.planera(sb, "schedule", "", "a" * 40)
        self.assertEqual(plan, [])
        self.assertIn("Nödstoppet", "\n".join(rader))
        self.assertEqual(sb.anrop, ["nodstopp"])

    def test_nodstopp_under_korningen_stoppar_fore_deploy(self):
        sb = FakeSb(nodstopp=False)
        d = ed.Driftsattare(sb, "sbp_x", deploy=mock.Mock(), prov=mock.Mock())
        with self.assertRaisesRegex(ed.Stopp, "nödstoppet"):
            d.kor({"namn": "vaxel", "commit": "a" * 40, "test": "gron"})
        d.deploy.assert_not_called()

    def test_workflowet_stoppar_vid_nodstopp_i_bada_jobben_med_nyckel(self):
        src = (ROOT / "scripts" / "edge_deploy.py").read_text(encoding="utf-8")
        self.assertIn("zeus_installning('nodstopp')", src)
        self.assertEqual(src.count("self.sb.nodstopp_av()"), 1)
        self.assertEqual(src.count("if not sb.nodstopp_av():"), 1)


class FakeSb:
    def __init__(self, nodstopp=True, funktioner=None, migrationer=("223",), kvitton=None, versioner=None,
                 senast=None):
        self._nodstopp = nodstopp
        self._funktioner = funktioner or {}
        self._migrationer = set(migrationer)
        self._kvitton = kvitton or {}
        self._versioner = list(versioner or [])
        self._senast = senast
        self.anrop, self.kvittorader, self.larmrader = [], [], []

    def nodstopp_av(self):
        self.anrop.append("nodstopp")
        return self._nodstopp

    def funktioner(self):
        return self._funktioner

    def migrationer(self):
        return self._migrationer

    def kvitton(self):
        return self._kvitton

    def funktion(self, namn):
        return self._versioner.pop(0)

    def senast_driftsatt(self, namn):
        return self._senast

    def kvitto(self, data):
        self.kvittorader.append(data)

    def larm(self, *args):
        self.larmrader.append(args)
        return "fraga-1"


def drift(version, updated_at, verify_jwt=False):
    return {"slug": "vaxel", "version": version, "updated_at": updated_at, "verify_jwt": verify_jwt,
            "import_map": False, "status": "ACTIVE"}


class Planera(unittest.TestCase):
    def setUp(self):
        self.repo = Repo()
        self.addCleanup(self.repo.close)
        patcher = mock.patch.object(ed, "ROOT", self.repo.rot)
        patcher.start()
        self.addCleanup(patcher.stop)
        self.head = _git(self.repo.rot, "rev-parse", "HEAD")
        # Committiden 2026-11-01 10:00 UTC; drift deployad före respektive efter.
        self.fore_ms, self.efter_ms = 1793527200000 - 86_400_000, 1793527200000 + 86_400_000

    def funktioner(self, **over):
        f = {"vaxel": drift(3, self.fore_ms), "nyckel": dict(drift(5, self.efter_ms, True), slug="nyckel"),
             "publicera": dict(drift(2, self.fore_ms, True), slug="publicera")}
        f.update(over)
        return {k: v for k, v in f.items() if v is not None}

    def test_vantande_lage_tar_funktioner_som_andrats_efter_driften(self):
        plan, rader = ed.planera(FakeSb(funktioner=self.funktioner()), "schedule", "", self.head)
        self.assertEqual([p["namn"] for p in plan], ["publicera", "vaxel"])
        text = "\n".join(rader)
        self.assertIn("`ny`: saknar kraver.json", text)

    def test_saknad_migration_ger_vantan(self):
        plan, rader = ed.planera(FakeSb(funktioner=self.funktioner(), migrationer=()), "schedule", "", self.head)
        self.assertEqual([p["namn"] for p in plan], ["publicera"])
        self.assertIn("`vaxel`: väntar på migration 223", "\n".join(rader))

    def test_verify_jwt_och_import_map_maste_stamma_med_driften(self):
        f = self.funktioner(vaxel=dict(drift(3, self.fore_ms), verify_jwt=True),
                            publicera=dict(drift(2, self.fore_ms, True), import_map=True))
        plan, rader = ed.planera(FakeSb(funktioner=f), "schedule", "", self.head)
        self.assertEqual(plan, [])
        text = "\n".join(rader)
        self.assertIn("verify_jwt är True i drift men False", text)
        self.assertIn("import map", text)

    def test_forsta_deploy_gors_inte(self):
        plan, rader = ed.planera(FakeSb(funktioner=self.funktioner(vaxel=None)), "workflow_dispatch", "",
                                 self.head, "vaxel")
        self.assertEqual(plan, [])
        self.assertIn("finns inte i drift", "\n".join(rader))

    def test_stoppande_kvitto_hindrar_omforsok_men_inte_dispatch(self):
        kv = {("vaxel", self.head): {"aterstalld": 1}, ("publicera", self.head): {"misslyckad": 3}}
        plan, rader = ed.planera(FakeSb(funktioner=self.funktioner(), kvitton=kv), "schedule", "", self.head)
        self.assertEqual(plan, [])
        self.assertIn("provas inte igen", "\n".join(rader))
        plan, _ = ed.planera(FakeSb(funktioner=self.funktioner(), kvitton=kv), "workflow_dispatch", "",
                             self.head, "vaxel")
        self.assertEqual([(p["namn"], p["commit"], p["lage"]) for p in plan], [("vaxel", self.head, "dispatch")])

    def test_provas_igen(self):
        self.assertIsNone(ed.provas_igen({}, "v", "c"))
        self.assertIsNone(ed.provas_igen({("v", "c"): {"misslyckad": 2}}, "v", "c"))
        self.assertIn("misslyckade", ed.provas_igen({("v", "c"): {"misslyckad": 3}}, "v", "c"))
        for s in ("test_rod", "aterstalld", "aterstallning_misslyckad", "driftsatt"):
            self.assertIsNotNone(ed.provas_igen({("v", "c"): {s: 1}}, "v", "c"), s)
        self.assertEqual(ed.kvittolage([{"funktion": "v", "commit": "c", "status": "misslyckad", "antal": 2}]),
                         {("v", "c"): {"misslyckad": 2}})

    def test_kravfil_fran_main_nar_aldre_commit_saknar_den(self):
        _git(self.repo.rot, "rm", "-q", "supabase/functions/vaxel/kraver.json")
        utan = self.repo.commit("utan", "2026-11-02T10:00:00Z")
        self.repo.skriv({"supabase/functions/vaxel/kraver.json": json.dumps(dict(KRAV_OK, migrationer=["225"]))})
        self.repo.commit("med", "2026-11-03T10:00:00Z")
        self.assertEqual(ed.krav_vid(utan, "vaxel")["migrationer"], ["225"])
        self.assertEqual(ed.krav_vid(self.repo.forsta, "vaxel")["migrationer"], ["223"])


class Driftsattning(unittest.TestCase):
    def setUp(self):
        self.repo = Repo()
        self.addCleanup(self.repo.close)
        patcher = mock.patch.object(ed, "ROOT", self.repo.rot)
        patcher.start()
        self.addCleanup(patcher.stop)
        self.gammal = self.repo.forsta
        self.repo.skriv({"supabase/functions/vaxel/core.ts": "export const K = 2;\n"})
        self.ny = self.repo.commit("ny", "2026-11-03T10:00:00Z")
        self.start = 1793700000000
        self.deployer = []

    def deploy(self, ok=True):
        def gor(katalog, namn, verify_jwt, token):
            core = (Path(katalog) / "supabase/functions/vaxel/core.ts").read_text(encoding="utf-8")
            self.deployer.append((namn, verify_jwt, token, core.strip()))
            return ok, "exit 0" if ok else "exit 1"
        return gor

    def kor(self, sb, prov_svar, deploy_ok=True, post=None):
        prov = mock.Mock(side_effect=list(prov_svar))
        d = ed.Driftsattare(sb, "sbp_hemlig", deploy=self.deploy(deploy_ok), prov=prov, klocka=lambda: self.start)
        return d.kor(post or {"namn": "vaxel", "commit": self.ny, "test": "gron", "lage": "push"}), prov

    def test_lyckad_deploy_ger_kvitto(self):
        sb = FakeSb(versioner=[drift(3, 1), drift(4, self.start + 5000)])
        (status, text), prov = self.kor(sb, [(True, 405)])
        self.assertEqual(status, "driftsatt")
        self.assertEqual(self.deployer, [("vaxel", False, "sbp_hemlig", "export const K = 2;")])
        prov.assert_called_once()
        rad = sb.kvittorader[0]
        self.assertEqual((rad["status"], rad["commit"], rad["version_fore"], rad["version_efter"]),
                         ("driftsatt", self.ny, 3, 4))
        self.assertNotIn("sbp_hemlig", json.dumps(sb.kvittorader))
        self.assertEqual(sb.larmrader, [])

    def test_rod_test_ger_ingen_deploy(self):
        sb = FakeSb()
        (status, _), _ = self.kor(sb, [], post={"namn": "vaxel", "commit": self.ny, "test": "rod"})
        self.assertEqual(status, "test_rod")
        self.assertEqual(self.deployer, [])
        self.assertEqual(sb.kvittorader[0]["status"], "test_rod")

    def test_saknad_migration_vid_deploy_ger_vantan(self):
        sb = FakeSb(migrationer=())
        (status, text), _ = self.kor(sb, [])
        self.assertEqual((status, self.deployer), ("vantar", []))
        self.assertIn("223", text)

    def test_misslyckat_rokprov_aterstaller_foregaende_och_larmar(self):
        sb = FakeSb(versioner=[drift(3, 1), drift(4, self.start + 5000), drift(4, self.start + 5000),
                               drift(5, self.start + 9000)], senast=self.gammal)
        (status, text), _ = self.kor(sb, [(False, 503), (True, 405)])
        self.assertEqual(status, "aterstalld")
        self.assertEqual([d[3] for d in self.deployer], ["export const K = 2;", "export const K = 1;"])
        rad = sb.kvittorader[-1]
        self.assertEqual((rad["status"], rad["aterstalld_till"], rad["version_aterstalld"]),
                         ("aterstalld", self.gammal, 5))
        self.assertEqual(len(sb.larmrader), 1)
        rubrik, forklaring = sb.larmrader[0][:2]
        self.assertIn("vaxel", rubrik)
        self.assertIn("503", forklaring)
        self.assertIn(self.gammal[:7], forklaring)

    def test_aterstallningsmal_utan_kvitto_ar_commiten_fore_driftens_tid(self):
        # Versionen i drift deployades 2026-11-02, alltså efter forsta (11-01) men före ny (11-03).
        fore_ms = 1793620800000
        sb = FakeSb(versioner=[drift(3, fore_ms), drift(4, self.start + 5000), drift(4, self.start + 5000),
                               drift(5, self.start + 9000)])
        (status, _), _ = self.kor(sb, [(False, 500), (True, 405)])
        self.assertEqual(status, "aterstalld")
        self.assertEqual(sb.kvittorader[-1]["aterstalld_till"], self.gammal)

    def test_misslyckad_aterstallning_larmar(self):
        sb = FakeSb(versioner=[drift(3, 1), drift(4, self.start + 5000), drift(4, self.start + 5000),
                               drift(5, self.start + 9000)], senast=self.gammal)
        (status, _), _ = self.kor(sb, [(False, 503), (False, 503)])
        self.assertEqual(status, "aterstallning_misslyckad")
        self.assertIn("lyckades inte", sb.larmrader[0][1])

    def test_ingen_tidigare_commit_larmar_utan_aterstallning(self):
        sb = FakeSb(versioner=[drift(3, 1), drift(4, self.start + 5000)])
        post = {"namn": "vaxel", "commit": self.gammal, "test": "gron"}
        (status, _), _ = self.kor(sb, [(False, 503)], post=post)
        self.assertEqual(status, "aterstallning_misslyckad")
        self.assertEqual(len(self.deployer), 1)
        self.assertEqual(len(sb.larmrader), 1)

    def test_misslyckad_deploy_utan_ny_version_aterstalls_inte(self):
        sb = FakeSb(versioner=[drift(3, 1)])
        (status, _), prov = self.kor(sb, [], deploy_ok=False)
        self.assertEqual(status, "misslyckad")
        prov.assert_not_called()
        self.assertEqual(sb.larmrader, [])
        sb = FakeSb(versioner=[drift(3, 1), drift(3, 1)])
        (status, text), _ = self.kor(sb, [])
        self.assertEqual(status, "misslyckad")
        self.assertIn("versionen ökade inte", text)

    def test_andrad_verify_jwt_efter_deploy_aterstalls(self):
        sb = FakeSb(versioner=[drift(3, 1), drift(4, self.start + 5000, True), drift(4, self.start + 5000, True),
                               drift(5, self.start + 9000)], senast=self.gammal)
        (status, text), prov = self.kor(sb, [(True, 405)])
        self.assertEqual(status, "aterstalld")
        self.assertIn("verify_jwt", text)

    def test_bedom_version(self):
        krav = KRAV_OK
        self.assertTrue(ed.bedom_version(drift(1, 0), drift(2, 10_000), 10_000, krav)[0])
        self.assertEqual(ed.bedom_version(drift(2, 0), drift(2, 10_000), 10_000, krav)[2], False)
        self.assertFalse(ed.bedom_version(drift(1, 0), drift(2, 0), 100_000, krav)[0])
        self.assertTrue(ed.bedom_version(drift(1, 0), dict(drift(2, 10_000), import_map=True), 10_000, krav)[2])
        self.assertFalse(ed.bedom_version(drift(1, 0), None, 0, krav)[0])


class SupabaseAnrop(unittest.TestCase):
    def setUp(self):
        self.anrop = []

        def http(url, method="GET", headers=None, body=None, timeout=60):
            self.anrop.append((url, method, headers, body))
            if url.endswith("/database/query"):
                return 201, b'[{"id": "f1"}]'
            return 200, b"[]"
        with mock.patch("builtins.print"):
            self.sb = ed.Supabase("sbp_" + "a" * 40, http=http)

    def test_nyckeln_maskeras_och_bara_i_authorization(self):
        with mock.patch("builtins.print") as p:
            ed.Supabase("sbp_" + "b" * 40, http=lambda *a, **k: (200, b"[]"))
        p.assert_called_once_with("::add-mask::sbp_" + "b" * 40, flush=True)
        self.sb.funktioner()
        url, _, headers, _ = self.anrop[-1]
        self.assertEqual(url, "https://api.supabase.com/v1/projects/zxxxmxrhvhxpvgqebqhb/functions")
        self.assertEqual(headers["Authorization"], "Bearer sbp_" + "a" * 40)
        with self.assertRaises(ed.Stopp):
            ed.Supabase("", http=None)

    def test_larmet_ar_en_ovrigt_fraga_i_beslutskon(self):
        self.assertEqual(self.sb.larm("Rubrik 'x'", "Förklaring som är lång nog.", "ja-text", "nej-text"), "f1")
        query = self.anrop[-1][3]["query"]
        self.assertTrue(query.startswith("select zeus_agarbeslut_skapa('ovrigt', 'Rubrik ''x''', "))
        self.assertIn("'edge-deploy'", query)

    def test_kvittot_ar_en_rad_i_handelseloggen(self):
        self.sb.kvitto({"funktion": "vaxel", "orsak": "it's"})
        query = self.anrop[-1][3]["query"]
        self.assertTrue(query.startswith("insert into agent_events (event_type, data) values ('edge_deploy', '"))
        self.assertIn("it''s", query)
        self.assertTrue(query.endswith("'::jsonb)"))

    def test_migrationer_lases_ur_schema_migrations(self):
        self.sb.migrationer({"223": "las_stor"})
        self.assertIn("supabase_migrations.schema_migrations", self.anrop[-1][3]["query"])

    def test_sql_text(self):
        self.assertEqual(ed.sql_text("a'b"), "'a''b'")
        with self.assertRaises(ed.Stopp):
            ed.sql_text("a\0b")

    def test_rokprov_ar_options_utan_nyckel(self):
        anrop = []

        def http(url, method, headers, body, timeout):
            anrop.append((url, method, headers))
            return 405, b""
        self.assertEqual(ed.rokprov("vaxel", KRAV_OK, http=http, forsok=1), (True, 405))
        url, method, headers = anrop[0]
        self.assertEqual((url, method), ("https://zxxxmxrhvhxpvgqebqhb.supabase.co/functions/v1/vaxel", "OPTIONS"))
        self.assertNotIn("Authorization", headers)
        self.assertEqual(ed.rokprov("vaxel", KRAV_OK, http=lambda *a: (503, b""), forsok=2, paus=0), (False, 503))

    def test_plan_valideras(self):
        self.assertEqual(ed.plan_fran_env(""), [])
        for text in ("x", "{}", '[{"namn": "../x", "commit": "%s"}]' % ("a" * 40), '[{"namn": "v", "commit": "a"}]'):
            with self.assertRaises(ed.Stopp):
                ed.plan_fran_env(text)

    def test_deno_far_aldrig_nyckeln(self):
        env = ed.deno_env({"PATH": "/bin", "SUPABASE_ACCESS_TOKEN": "sbp_x", "HTTPS_PROXY": "http://p"})
        self.assertNotIn("SUPABASE_ACCESS_TOKEN", env)
        self.assertEqual(env["HTTPS_PROXY"], "http://p")


class Workflowet(unittest.TestCase):
    def setUp(self):
        self.text = WORKFLOW.read_text(encoding="utf-8")

    def test_triggers(self):
        for rad in ("  push:\n    branches: [main]\n    paths:\n      - 'supabase/functions/**'\n",
                    "  workflow_run:\n    workflows: ['Zeus drift (mergade migrationer)']\n",
                    "    - cron: '7,37 * * * *'\n", "  workflow_dispatch:\n", "      funktion:\n", "      commit:\n"):
            self.assertIn(rad, self.text)

    def test_en_deploy_at_gangen_och_bara_main(self):
        self.assertIn("concurrency:\n  group: zeus-edge-deploy\n  cancel-in-progress: false\n", self.text)
        self.assertIn("    if: github.ref == 'refs/heads/main'\n", self.text)
        self.assertIn("permissions:\n  contents: read\n", self.text)

    def test_hemligheten_bara_i_zeus_drift_och_aldrig_i_testjobbet(self):
        self.assertEqual(self.text.count("${{ secrets.SUPABASE_ACCESS_TOKEN }}"), 2)
        self.assertEqual(self.text.count("    environment: zeus-drift\n"), 2)
        testjobb = self.text[self.text.index("  testa:\n"):self.text.index("  driftsatt:\n")]
        self.assertNotIn("secrets", testjobb)
        self.assertNotIn("environment", testjobb)
        self.assertNotIn("set -x", self.text)
        self.assertNotIn("zeus-cloud", self.text)

    def test_verktygen_ar_last_till_version_och_sha256(self):
        self.assertIn("/v2.121.0/supabase_linux_amd64.tar.gz", self.text)
        self.assertIn("4b481189efbdc57cf2d37bdee5f1a0d29574314398564b32a6dfb76c0fcf275f", self.text)
        self.assertIn("/v2.5.6/deno-x86_64-unknown-linux-gnu.zip", self.text)
        self.assertIn("fd4f6abc1b6a134fa9a4dba56519f1631f44c88e04e4e3e9a8ff5975dfa66e1a", self.text)
        self.assertEqual(ed.CLI_VERSION, "2.121.0")
        for rad in self.text.splitlines():
            if "uses:" in rad:
                self.assertRegex(rad, r"@[0-9a-f]{40}$")

    def test_inga_uttryck_i_skalkod(self):
        for rad in self.text.splitlines():
            if rad.strip().startswith("run:") or rad.startswith("          "):
                if "${{" in rad:
                    self.assertRegex(rad.strip(), r"^[A-Za-z_-]+: \$\{\{ [a-z_.]+(\.[A-Za-z_]+)* \}\}$", rad)


if __name__ == "__main__":
    unittest.main()
