"""Prov för scripts/edge_deploy.py och .github/workflows/zeus-edge-deploy.yml (fas 2 steg 7).

Ändringsdetektering (även _shared och importer mellan funktioner), kraver.json, migrationer i drift,
nödstopp, deploy med rökprov, återställning med larm i beslutskön och kvitto. Inget nät: Supabase, CLI och
rökprovet är ersatta. Git körs i ett tillfälligt repo.
"""
import json
import os
import re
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
        self.assertEqual(ed.importer(text), ["./a.ts", "../_shared/b.ts", "./c.ts", "./d.ts", "./e.ts",
                                             "jsr:@std/assert@1", "npm:y"])

    def test_dynamisk_import_utan_fast_sokvag_kraver_manniska(self):
        for text in ("const m = await import(`./${namn}.ts`);", "await import(sokvag);",
                     "await import('./a' + b);"):
            with self.subTest(text=text), self.assertRaisesRegex(ed.KravFel, "människa"):
                ed.importer(text)
        self.assertEqual(ed.importer("await import( './a.ts' );"), ["./a.ts"])

    def test_fjarrimport_i_deployad_kod_kraver_manniska(self):
        for spec in ("jsr:@std/assert@1", "npm:x@1", "https://deno.land/x.ts", "node:fs", "x"):
            with self.subTest(spec=spec):
                self.repo.skriv({"supabase/functions/ny/index.ts": 'import "%s";\n' % spec})
                with self.assertRaisesRegex(ed.KravFel, "människa"):
                    ed.importstangning(self.repo.rot, "ny")

    def test_trasig_funktion_stoppar_inte_planen_for_de_andra(self):
        self.repo.skriv({"supabase/functions/ny/index.ts": "await import(`./${x}`);\n",
                         "supabase/functions/_shared/vertex.ts": "export const V = 5;\n"})
        efter = self.repo.commit("trasig", "2026-11-02T10:00:00Z")
        self.assertEqual(ed.berorda(self.repo.rot, {"supabase/functions/_shared/vertex.ts"}),
                         ["ny", "nyckel", "vaxel"])
        kand, _ = ed.valj("push", self.repo.forsta, efter, "", "")
        self.assertEqual([k[0] for k in kand], ["ny", "nyckel", "vaxel"])
        drift_ = {"vaxel": drift(3, 0), "ny": dict(drift(1, 0), slug="ny")}
        plan, rader = ed.planera(FakeSb(funktioner=drift_), "push", self.repo.forsta, efter)
        self.assertEqual([p["namn"] for p in plan], ["vaxel"])
        self.assertIn("`ny`: import() utan fast sökväg", "\n".join(rader))

    def test_symlank_i_funktionen_godtas_inte(self):
        os.symlink("/etc/passwd", self.repo.rot / "supabase/functions/vaxel/core.ts.lank")
        self.repo.skriv({"supabase/functions/vaxel/index.ts": 'import "./core.ts.lank";\n'})
        c = self.repo.commit("lank", "2026-11-02T10:00:00Z")
        with self.assertRaises(ed.KravFel):
            ed.importstangning(self.repo.rot, "vaxel", ed.las_commit(c))
        with self.assertRaises(ed.KravFel):
            ed.importstangning(self.repo.rot, "vaxel")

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
                         dict(KRAV_OK, migrationer=["223", "225"], manniska=False))
        self.assertTrue(ed.tolka_krav(json.dumps(dict(KRAV_OK, manniska=True)))["manniska"])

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
            json.dumps(dict(KRAV_OK, manniska="true")), json.dumps(dict(KRAV_OK, manniska=1)),
        ]
        for text in fel:
            with self.subTest(text=text), self.assertRaises(ed.KravFel):
                ed.tolka_krav(text)

    def test_repots_kravfiler(self):
        """Varje funktion i drift har en giltig kraver.json; jev-prova, marknadsdata, drift-lasare och pr-granskare har
        ingen och deployas därför aldrig automatiskt (de två senare kom på main efter #557, #653/#678)."""
        bas = ROOT / "supabase" / "functions"
        med = {p.parent.name: ed.tolka_krav(p.read_text(encoding="utf-8")) for p in bas.glob("*/kraver.json")}
        self.assertEqual(set(ed.funktionsnamn(ROOT)) - set(med), {"jev-prova", "marknadsdata", "drift-lasare", "pr-granskare"})
        self.assertEqual({n for n, k in med.items() if not k["verify_jwt"]},
                         {"vaxel", "stripe-webhook", "utskick-svar", "avregistrera", "besok"})
        self.assertEqual(med["vaxel"]["migrationer"], ["167", "209", "223", "225", "273", "279"])
        # Golvet i koden och märkningen i kraver.json är samma lista (Tobias 2026-11-05).
        self.assertEqual({n for n, k in med.items() if k["manniska"]}, ed.MANNISKA)
        self.assertEqual(ed.MANNISKA, {"utskick", "utskick-svar", "avregistrera", "publicera", "stripe",
                                       "stripe-webhook", "besok"})
        self.assertEqual(ed.NYCKLAR, {"nyckelkontroll"})
        self.assertEqual(ed.MANNISKA_MODULER, {"supabase/functions/_shared/instantly.ts",
                                               "supabase/functions/_shared/stripe.ts",
                                               "supabase/functions/_shared/vercel.ts"})
        # Klassen per funktion i repot, med importslutningen.
        klasser = {n: ed.klass(n, k, ed.importstangning(ROOT, n)) for n, k in med.items()}
        self.assertEqual({n for n, k in klasser.items() if k == "A"}, {"vaxel", "zeus-dialog"})
        self.assertEqual({n for n, k in klasser.items() if k == "C"}, {"nyckelkontroll"})
        self.assertIn("225", med["nyckelkontroll"]["migrationer"])
        filer = ed.migrationsfiler()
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
        self.assertEqual(ed.berorda(ROOT, {"supabase/functions/_shared/vertex.ts"}),
                         ["drift-lasare", "nyckelkontroll", "pr-granskare", "vaxel"])
        # drift-lasare och pr-granskare har npm-importer som inte kan följas; de räknas därför som berörda av varje
        # ändring (försiktigt), men saknar kraver.json och deployas aldrig automatiskt.
        self.assertEqual(ed.berorda(ROOT, {"supabase/functions/_shared/instantly.ts"}),
                         ["avregistrera", "drift-lasare", "pr-granskare", "utskick"])
        self.assertEqual(ed.berorda(ROOT, {"supabase/functions/nyckelkontroll/kontroll.ts"}),
                         ["drift-lasare", "nyckelkontroll", "pr-granskare", "publicera", "stripe", "utskick"])
        # uppdrag.ts importeras inte av någon funktion (växeln nämner den bara i en kommentar); bara de två med
        # npm-importer räknas, försiktigt.
        self.assertEqual(ed.berorda(ROOT, {"supabase/functions/_shared/uppdrag.ts"}), ["drift-lasare", "pr-granskare"])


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

    def test_namn_utan_nummer_bara_for_de_kanda(self):
        """P3-2: ett namn utan nummer räknas bara för 041 och 195-205; hela filnamnet räknas alltid."""
        filer = {"195": "styrning_fasgrind", "239": "edge_deploy_skydd", "240": "las_stor"}
        self.assertEqual(ed.installerade([{"name": "edge_deploy_skydd"}, {"name": "las_stor"}], filer), set())
        self.assertEqual(ed.installerade([{"name": "239_edge_deploy_skydd"}], filer), {"239"})
        self.assertEqual(ed.installerade([{"name": "styrning_fasgrind"}], filer), {"195"})

    def test_saknad_migration_hindrar(self):
        i_drift = {"223"}
        self.assertEqual(ed.saknade_migrationer({"migrationer": ["223", "228"]}, i_drift), ["228"])
        self.assertEqual(ed.saknade_migrationer({"migrationer": ["223"]}, i_drift), [])

    def test_alla_migrationer_i_status_hittas_i_driftens_namn(self):
        """Mot en ögonblicksbild av schema_migrations 2026-11-05 (de namn som avviker från filnamnen)."""
        namn = ["agarbeslut_183", "budget_2500_177", "styrning_fasgrind", "arbetsrum_tradar", "forbedomning",
                "tak_golv", "utskick_leverans_sjalvtest_080", "nyckelkontroll", "223_las_stor",
                "065_installningar_sjalvtest_utan_039", "repair_vaxel_cache_columns_129"]
        inst = ed.installerade([{"name": n} for n in namn], ed.migrationsfiler())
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
    def __init__(self, nodstopp=True, funktioner=None, migrationer=("223", "239"), kvitton=None, versioner=None,
                 senast=None, fragor=None):
        self._fragor = list(fragor or [])
        self.fragerader, self.verkstallda = [], []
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
        return self._senast, None

    def kvitto(self, data):
        self.kvittorader.append(data)

    def larm(self, *args):
        self.larmrader.append(args)
        return "fraga-1"

    def fragor(self, namn, commit=None):
        if commit:
            return [dict(f) for f in self._fragor if f.get("bindning") == ed.bindning(namn, commit)]
        return [dict(f) for f in self._fragor if (f.get("bindning") or "").startswith("edge-deploy:%s@" % namn)]

    def fraga_skapa(self, namn, commit, k, forklaring, vid_ja, vid_nej):
        rubrik = ed.rubriker(namn)[k]
        ny = {"id": "f%d" % (len(self._fragor) + 1), "status": "vantar", "rubrik": rubrik,
              "bindning": ed.bindning(namn, commit), "besvarad_at": None, "besvarad_via": None}
        self._fragor.append(ny)
        self.fragerader.append((rubrik, forklaring, vid_ja, vid_nej))
        return ny["id"]

    def verkstall(self, fraga_id, status, resultat):
        self.verkstallda.append((fraga_id, status, resultat))
        for f in self._fragor:
            if f["id"] == fraga_id:
                f["status"] = status


def fraga(namn, commit, status, id_="f9", k="B", via="svara", rubrik=None):
    """En rad i beslutskön med exakt bindning. Ett ja eller nej är ägarens svar om inget annat anges."""
    besvarad = status in ("ja", "nej", "verkstalld", "misslyckad")
    return {"id": id_, "status": status, "rubrik": rubrik or ed.rubriker(namn)[k],
            "bindning": ed.bindning(namn, commit), "besvarad_at": "2026-11-05T12:00:00Z" if besvarad else None,
            "besvarad_via": via if besvarad else None}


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
        self.assertEqual([(p["namn"], p["fraga"]) for p in plan], [("publicera", "skapa"), ("vaxel", None)])
        text = "\n".join(rader)
        self.assertIn("`ny`: saknar kraver.json", text)

    def test_saknad_migration_ger_vantan(self):
        plan, rader = ed.planera(FakeSb(funktioner=self.funktioner(), migrationer=("239",)), "schedule", "", self.head)
        self.assertEqual([p["namn"] for p in plan], ["publicera"])
        self.assertIn("`vaxel`: väntar på migration 223", "\n".join(rader))

    def test_inget_deployas_forran_239_ar_i_drift(self):
        sb = FakeSb(funktioner=self.funktioner(), migrationer=("223",))
        plan, rader = ed.planera(sb, "workflow_dispatch", "", self.head, "vaxel")
        self.assertEqual(plan, [])
        self.assertIn("Migration 239", "\n".join(rader))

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
        self.kataloger = []

    def deploy(self, ok=True, fel=None):
        def gor(katalog, namn, verify_jwt, token):
            if fel:
                raise fel
            filer = sorted(p.relative_to(katalog).as_posix() for p in Path(katalog).rglob("*") if p.is_file())
            self.kataloger.append((filer, (Path(katalog) / "supabase/config.toml").read_text(encoding="utf-8")))
            core = (Path(katalog) / "supabase/functions/vaxel/core.ts").read_text(encoding="utf-8")
            self.deployer.append((namn, verify_jwt, token, core.strip()))
            return ok, "exit 0" if ok else "exit 1"
        return gor

    def kor(self, sb, prov_svar, deploy_ok=True, post=None, fel=None):
        prov = mock.Mock(side_effect=list(prov_svar))
        d = ed.Driftsattare(sb, "sbp_hemlig", deploy=self.deploy(deploy_ok, fel), prov=prov,
                            klocka=lambda: self.start)
        return d.kor(post or {"namn": "vaxel", "commit": self.ny, "test": "gron", "lage": "push"}), prov

    def test_lyckad_deploy_ger_kvitto(self):
        sb = FakeSb(versioner=[drift(3, 1), dict(drift(4, self.start + 5000), ezbr_sha256="e4")])
        (status, text), prov = self.kor(sb, [(True, 405)])
        self.assertEqual(status, "driftsatt")
        self.assertEqual(self.deployer, [("vaxel", False, "sbp_hemlig", "export const K = 2;")])
        prov.assert_called_once()
        rad = sb.kvittorader[0]
        self.assertEqual((rad["status"], rad["commit"], rad["version_fore"], rad["version_efter"], rad["test"],
                          rad["ezbr_sha256"]), ("driftsatt", self.ny, 3, 4, "gron", "e4"))
        self.assertNotIn("sbp_hemlig", json.dumps(sb.kvittorader))
        self.assertEqual(sb.larmrader, [])

    def test_deployen_gors_fran_en_ren_katalog_med_genererad_config(self):
        sb = FakeSb(versioner=[drift(3, 1), drift(4, self.start + 5000)])
        self.kor(sb, [(True, 405)])
        filer, config = self.kataloger[0]
        self.assertEqual(filer, ["supabase/config.toml", "supabase/functions/_shared/vertex.ts",
                                 "supabase/functions/vaxel/core.ts", "supabase/functions/vaxel/index.ts"])
        self.assertEqual(config, 'project_id = "zxxxmxrhvhxpvgqebqhb"\n\n[functions.vaxel]\nverify_jwt = false\n')

    def test_verify_jwt_tas_fran_driften_fore_deployen(self):
        sb = FakeSb(versioner=[drift(3, 1, True)])
        (status, text), _ = self.kor(sb, [])
        self.assertEqual((status, self.deployer), ("nekad", []))
        self.assertIn("verify_jwt", text)

    def test_styrfiler_i_repot_stoppar_deployen(self):
        for fil in ("supabase/config.toml", "supabase/.env", "supabase/functions/deno.json", "deno.json"):
            with self.subTest(fil=fil):
                self.repo.skriv({fil: "x"})
                c = self.repo.commit("styr", "2026-11-04T10:00:00Z")
                self.assertEqual(ed.styrfiler_vid(c), [fil])
                with self.assertRaises(ed.KravFel):
                    with ed.Ren(c, "vaxel", False):
                        pass
                with self.assertRaisesRegex(ed.Stopp, "styrfiler"):
                    ed.planera(FakeSb(), "schedule", "", c)
                _git(self.repo.rot, "rm", "-q", fil)
                self.repo.commit("bort", "2026-11-04T11:00:00Z")
        self.assertEqual(ed.styrfiler(["supabase/functions/deno.lock", "supabase/migrations/STATUS.json",
                                       "sites-admin/package.json"]), [])

    def test_styrfiler_per_funktion_galler_bara_funktionen(self):
        # #557 (2026-11-11): en funktions egen deno.json eller import map, och en config.toml med bara
        # [functions.<namn>] och verify_jwt, utesluter bara den funktionen. Planen stoppar inte.
        for filer, namn in (({"supabase/functions/vaxel/import_map.json": "{}"}, "vaxel"),
                            ({"supabase/functions/vaxel/deno.json": "{}"}, "vaxel"),
                            ({"supabase/config.toml": "# x\n[functions.vaxel]\nverify_jwt = false\n"}, "vaxel")):
            with self.subTest(filer=filer):
                self.repo.skriv(filer)
                c = self.repo.commit("styr", "2026-11-04T10:00:00Z")
                globala, per = ed.styrfiler_delade(c)
                self.assertEqual((globala, per), ([], {namn}))
                with self.assertRaisesRegex(ed.KravFel, "egna styrfiler"):
                    with ed.Ren(c, namn, False):
                        pass
                plan, rader = ed.planera(FakeSb(), "schedule", "", c)
                self.assertNotIn(namn, {p["namn"] for p in plan})
                self.assertTrue(any("egna styrfiler" in r for r in rader), rader)
                for fil in filer:
                    _git(self.repo.rot, "rm", "-q", fil)
                self.repo.commit("bort", "2026-11-04T11:00:00Z")

    def test_config_toml_med_annat_an_verify_jwt_stoppar_allt(self):
        for text in ("[functions.vaxel]\nverify_jwt = false\nimport_map = './x.json'\n",
                     "[api]\nport = 1\n", "verify_jwt = false\n",
                     "[functions.vaxel]\nentrypoint = 'ond.ts'\n", "[functions.Ond_Namn]\nverify_jwt = true\n"):
            with self.subTest(text=text):
                self.assertIsNone(ed.config_funktioner(text))
        self.assertEqual(ed.config_funktioner("[functions.a]\nverify_jwt = true\n\n[functions.b-c]\n"
                                              "verify_jwt = false\n"), {"a", "b-c"})

    def test_cli_far_bara_ren_miljo(self):
        with mock.patch.dict(os.environ, {"SUPABASE_API_URL": "https://ond.example", "PATH": "/bin"}):
            env = ed.cli_env("sbp_x", "/tmp/hem")
        self.assertEqual(set(env), {"PATH", "HOME", "XDG_CONFIG_HOME", "LC_ALL", "SUPABASE_ACCESS_TOKEN", "DO_NOT_TRACK"})
        self.assertEqual(env["HOME"], "/tmp/hem")

    def test_rod_test_ger_ingen_deploy(self):
        sb = FakeSb()
        (status, _), _ = self.kor(sb, [], post={"namn": "vaxel", "commit": self.ny, "test": "rod"})
        self.assertEqual(status, "test_rod")
        self.assertEqual(self.deployer, [])
        self.assertEqual(sb.kvittorader[0]["status"], "test_rod")

    def test_saknad_migration_vid_deploy_ger_vantan(self):
        sb = FakeSb(migrationer=("239",))
        (status, text), _ = self.kor(sb, [])
        self.assertEqual((status, self.deployer), ("vantar", []))
        self.assertIn("223", text)
        sb = FakeSb(migrationer=("223",))
        (status, text), _ = self.kor(sb, [])
        self.assertEqual((status, self.deployer), ("vantar", []))
        self.assertIn("239", text)

    def test_misslyckat_rokprov_aterstaller_verifierad_version_och_larmar_fore_kvittot(self):
        sb = FakeSb(versioner=[drift(3, 1), drift(4, self.start + 5000), drift(5, self.start + 9000)],
                    senast=self.gammal)
        ordning = []
        sb.larm = lambda *a: ordning.append("larm") or sb.larmrader.append(a) or "fraga-1"
        sb.kvitto = lambda d: ordning.append("kvitto") or sb.kvittorader.append(d)
        (status, text), _ = self.kor(sb, [(False, 503), (True, 405)])
        self.assertEqual(status, "aterstalld")
        self.assertEqual([d[3] for d in self.deployer], ["export const K = 2;", "export const K = 1;"])
        self.assertEqual([d[1] for d in self.deployer], [False, False])
        rad = sb.kvittorader[-1]
        self.assertEqual((rad["status"], rad["aterstalld_till"], rad["version_aterstalld"]),
                         ("aterstalld", self.gammal, 5))
        self.assertEqual(ordning, ["larm", "kvitto"])
        rubrik, forklaring = sb.larmrader[0][:2]
        self.assertIn("vaxel", rubrik)
        self.assertIn("503", forklaring)

    def test_utan_verifierat_kvitto_ingen_aterstallning_men_larm(self):
        sb = FakeSb(versioner=[drift(3, 1), drift(4, self.start + 5000)])
        (status, text), _ = self.kor(sb, [(False, 500)])
        self.assertEqual(status, "aterstallning_misslyckad")
        self.assertEqual(len(self.deployer), 1)
        self.assertEqual(len(sb.larmrader), 1)
        self.assertIn("ingen verifierad tidigare version", text)

    def test_aterstallningsmal_utanfor_main_godtas_inte(self):
        _git(self.repo.rot, "checkout", "-q", "-b", "sido")
        self.repo.skriv({"supabase/functions/vaxel/core.ts": "export const K = 9;\n"})
        sido = self.repo.commit("sido", "2026-11-02T10:00:00Z")
        _git(self.repo.rot, "checkout", "-q", "main")
        sb = FakeSb(versioner=[drift(3, 1), drift(4, self.start + 5000)], senast=sido)
        (status, _), _ = self.kor(sb, [(False, 500)])
        self.assertEqual((status, len(self.deployer)), ("aterstallning_misslyckad", 1))

    def test_misslyckad_aterstallning_larmar(self):
        sb = FakeSb(versioner=[drift(3, 1), drift(4, self.start + 5000), drift(5, self.start + 9000)],
                    senast=self.gammal)
        (status, _), _ = self.kor(sb, [(False, 503), (False, 503)])
        self.assertEqual(status, "aterstallning_misslyckad")
        self.assertIn("Ingen återställning", sb.larmrader[0][1])

    def test_cli_fel_utan_ny_version_larmar(self):
        sb = FakeSb(versioner=[drift(3, 1), drift(3, 1)])
        (status, _), prov = self.kor(sb, [], deploy_ok=False)
        self.assertEqual(status, "misslyckad")
        prov.assert_not_called()
        self.assertEqual(len(sb.larmrader), 1)
        self.assertEqual(sb.kvittorader[0]["status"], "misslyckad")

    def test_cli_fel_men_ny_version_kontrolleras_och_larmar(self):
        sb = FakeSb(versioner=[drift(3, 1), drift(4, self.start + 5000)])
        (status, _), prov = self.kor(sb, [(True, 405)], deploy_ok=False)
        self.assertEqual(status, "driftsatt")
        prov.assert_called_once()
        self.assertEqual(len(sb.larmrader), 1)
        self.assertIn("CLI gav fel", sb.larmrader[0][0])

    def test_tredje_misslyckade_forsoket_larmar_en_gang(self):
        for tidigare, larm in ((0, 0), (1, 0), (2, 1)):
            with self.subTest(tidigare=tidigare):
                kv = {("vaxel", self.ny): {"misslyckad": tidigare}} if tidigare else {}
                sb = FakeSb(versioner=[drift(3, 1), drift(3, 1)], kvitton=kv)
                (status, text), _ = self.kor(sb, [])
                self.assertEqual(status, "misslyckad")
                self.assertIn("versionen ökade inte", text)
                self.assertEqual(len(sb.larmrader), larm)

    def test_ovantat_fel_efter_att_deployen_startat_larmar(self):
        sb = FakeSb(versioner=[drift(3, 1)])
        (status, text), _ = self.kor(sb, [], fel=RuntimeError("nätet föll"))
        self.assertEqual(status, "larm")
        self.assertEqual(len(sb.larmrader), 1)
        self.assertEqual(sb.kvittorader[0]["status"], "larm")
        # Larmet läggs även om kvittot inte kan skrivas, och kvittot även om larmet inte kan läggas.
        sb = FakeSb(versioner=[drift(3, 1)])
        sb.kvitto = mock.Mock(side_effect=RuntimeError("HTTP 500"))
        (status, _), _ = self.kor(sb, [], fel=RuntimeError("x"))
        self.assertEqual((status, len(sb.larmrader)), ("larm", 1))
        sb = FakeSb(versioner=[drift(3, 1)])
        sb.larm = mock.Mock(side_effect=RuntimeError("HTTP 500"))
        (status, _), _ = self.kor(sb, [], fel=RuntimeError("x"))
        self.assertEqual((status, sb.kvittorader[0]["status"]), ("larm", "larm"))

    def test_andrad_verify_jwt_efter_deploy_aterstalls(self):
        sb = FakeSb(versioner=[drift(3, 1), drift(4, self.start + 5000, True), drift(5, self.start + 9000)],
                    senast=self.gammal)
        (status, text), _ = self.kor(sb, [(True, 405)])
        self.assertEqual(status, "aterstalld")
        self.assertIn("verify_jwt", text)

    def test_bedom_version(self):
        self.assertTrue(ed.bedom_version(drift(1, 0), drift(2, 10_000), 10_000, False)[0])
        self.assertEqual(ed.bedom_version(drift(2, 0), drift(2, 10_000), 10_000, False)[2], False)
        self.assertEqual(ed.bedom_version(drift(1, 0), drift(2, 0), 100_000, False)[:3:2], (False, True))
        self.assertEqual(ed.bedom_version(drift(1, 0), dict(drift(2, 10_000), import_map=True), 10_000, False)[2],
                         True)
        self.assertFalse(ed.bedom_version(drift(1, 0), None, 0, False)[0])


class Manniska(unittest.TestCase):
    """Funktioner som når andra människor deployas bara efter Tobias ja för exakt funktion och commit."""

    def setUp(self):
        self.repo = Repo()
        self.addCleanup(self.repo.close)
        patcher = mock.patch.object(ed, "ROOT", self.repo.rot)
        patcher.start()
        self.addCleanup(patcher.stop)
        self.repo.skriv({"supabase/functions/nyckel/kontroll.ts": "export const R = 2;\n"})
        self.a = self.repo.commit("a", "2026-11-03T10:00:00Z")
        self.repo.skriv({"supabase/functions/nyckel/kontroll.ts": "export const R = 3;\n"})
        self.b = self.repo.commit("b", "2026-11-04T10:00:00Z")
        self.deployer = []

    def deploy(self, katalog, namn, verify_jwt, token):
        self.deployer.append((namn, (Path(katalog) / "supabase/functions/nyckel/kontroll.ts").read_text().strip()))
        return True, "exit 0"

    def driftsattare(self, sb):
        return ed.Driftsattare(sb, "sbp_x", deploy=self.deploy, prov=mock.Mock(return_value=(True, 405)),
                               klocka=lambda: 1793900000000)

    def post(self, commit, fraga="skapa"):
        return {"namn": "publicera", "commit": commit, "test": "gron", "lage": "vantande", "fraga": fraga,
                "version_i_drift": 2, "deployad_updated_at": 1793440000000}

    def test_golvet_galler_aven_utan_markning(self):
        self.assertTrue(ed.kraver_manniska("utskick", {"manniska": False}))
        self.assertTrue(ed.kraver_manniska("utskick", None))
        self.assertTrue(ed.kraver_manniska("ny", {"manniska": True}))
        self.assertFalse(ed.kraver_manniska("vaxel", {"manniska": False}))

    def test_ingen_automatisk_deploy_och_en_fraga_laggs(self):
        sb = FakeSb()
        status, text = self.driftsattare(sb).kor(self.post(self.b))
        self.assertEqual(status, "vantar_ja")
        self.assertEqual(self.deployer, [])
        self.assertEqual(len(sb.fragerader), 1)
        rubrik, forklaring, vid_ja, vid_nej = sb.fragerader[0]
        self.assertEqual(rubrik, "BK-B: deploy av publicera väntar på ditt ja")
        self.assertIn("Commit: %s" % self.b, forklaring)
        self.assertIn("- supabase/functions/nyckel/kontroll.ts", forklaring)
        self.assertIn("Skäl:", forklaring)
        self.assertIn("Bindning: edge-deploy:publicera@%s" % self.b, forklaring)
        self.assertNotIn("export const", forklaring)  # bara filnamn, inget innehåll
        self.assertEqual(sb.kvittorader, [])

    def test_aven_en_plan_utan_fraga_deployar_inte(self):
        sb = FakeSb()
        status, _ = self.driftsattare(sb).kor(self.post(self.b, fraga=None))
        self.assertEqual((status, self.deployer, len(sb.fragerader)), ("vantar_ja", [], 1))

    def test_samma_commit_ger_bara_en_fraga(self):
        sb = FakeSb(fragor=[fraga("publicera", self.b, "vantar")])
        status, _ = self.driftsattare(sb).kor(self.post(self.b))
        self.assertEqual((status, sb.fragerader, self.deployer), ("vantar_ja", [], []))

    def test_ja_for_en_commit_galler_inte_en_annan(self):
        sb = FakeSb(fragor=[fraga("publicera", self.a, "ja", "fa")])
        status, _ = self.driftsattare(sb).kor(self.post(self.b, fraga="fa"))
        self.assertEqual((status, self.deployer), ("vantar_ja", []))
        self.assertEqual(len(sb.fragerader), 1)
        self.assertIn(self.b, sb.fragerader[0][1])
        # Ja för en annan funktion vid samma commit gäller inte heller.
        sb = FakeSb(fragor=[fraga("utskick", self.b, "ja", "fu")])
        status, _ = self.driftsattare(sb).kor(self.post(self.b, fraga="fu"))
        self.assertEqual((status, self.deployer), ("vantar_ja", []))

    def test_ja_for_exakt_commiten_deployar_och_verkstaller(self):
        sb = FakeSb(fragor=[fraga("publicera", self.a, "ja", "fa")],
                    versioner=[drift(2, 1, True), drift(3, 1793900005000, True)])
        status, _ = self.driftsattare(sb).kor(self.post(self.a, fraga="fa"))
        self.assertEqual(status, "driftsatt")
        self.assertEqual(self.deployer, [("publicera", "export const R = 2;")])
        self.assertEqual(sb.verkstallda[0][:2], ("fa", "verkstalld"))

    def test_misslyckad_deploy_efter_ja_verkstalls_som_misslyckad(self):
        sb = FakeSb(fragor=[fraga("publicera", self.a, "ja", "fa")], versioner=[drift(2, 1, True), drift(2, 1, True)])
        status, _ = self.driftsattare(sb).kor(self.post(self.a, fraga="fa"))
        self.assertEqual(status, "misslyckad")
        self.assertEqual(sb.verkstallda[0][:2], ("fa", "misslyckad"))

    def test_nej_stoppar(self):
        sb = FakeSb(fragor=[fraga("publicera", self.b, "nej", "fn")])
        status, text = self.driftsattare(sb).kor(self.post(self.b, fraga="fn"))
        self.assertEqual((status, self.deployer, sb.fragerader), ("vantar_ja", [], []))
        self.assertIn("nej", text)
        drift_ = {"publicera": dict(drift(2, 0, True), slug="publicera")}
        plan, rader = ed.planera(FakeSb(funktioner=drift_, fragor=[fraga("publicera", self.b, "nej")]),
                                 "schedule", "", self.b)
        self.assertEqual(plan, [])
        self.assertIn("Tobias sa nej", "\n".join(rader))

    def test_ny_commit_ger_ny_fraga_och_den_gamla_blir_inaktuell(self):
        sb = FakeSb(fragor=[fraga("publicera", self.a, "vantar", "fa")])
        self.driftsattare(sb).kor(self.post(self.b))
        self.assertEqual(sb.verkstallda[0][:2], ("fa", "inaktuell"))
        self.assertEqual(len(sb.fragerader), 1)

    def test_planen_binder_till_funktionens_senaste_andring(self):
        """En orelaterad commit på main ändrar inte commiten som frågan gäller."""
        self.repo.skriv({"supabase/functions/vaxel/core.ts": "export const K = 7;\n"})
        c = self.repo.commit("orelaterad", "2026-11-05T10:00:00Z")
        drift_ = {"publicera": dict(drift(2, 0, True), slug="publicera")}
        plan, _ = ed.planera(FakeSb(funktioner=drift_), "schedule", "", c)
        self.assertEqual([(p["namn"], p["commit"], p["fraga"]) for p in plan], [("publicera", self.b, "skapa")])
        plan, rader = ed.planera(FakeSb(funktioner=drift_, fragor=[fraga("publicera", self.b, "vantar")]),
                                 "schedule", "", c)
        self.assertEqual(plan, [])
        self.assertIn("väntar på Tobias ja", "\n".join(rader))
        plan, _ = ed.planera(FakeSb(funktioner=drift_, fragor=[fraga("publicera", self.b, "ja", "fb")]),
                             "schedule", "", c)
        self.assertEqual([(p["commit"], p["fraga"]) for p in plan], [(self.b, "fb")])

    def test_import_av_utskicks_eller_betalmoduler_ger_bk_b(self):
        self.repo.skriv({"supabase/functions/_shared/stripe.ts": "export const S = 1;\n",
                         "supabase/functions/vaxel/index.ts": 'import { S } from "../_shared/stripe.ts";\n'})
        c = self.repo.commit("stripe", "2026-11-05T10:00:00Z")
        filer = ed.importstangning(self.repo.rot, "vaxel", ed.las_commit(c))
        self.assertEqual(ed.klass("vaxel", KRAV_OK, filer), "B")
        drift_ = {"vaxel": drift(3, 0)}
        plan, _ = ed.planera(FakeSb(funktioner=drift_), "schedule", "", c)
        self.assertEqual([(p["namn"], p["klass"], p["fraga"]) for p in plan], [("vaxel", "B", "skapa")])

    def test_bk_c_deployas_aldrig_inte_ens_efter_ja(self):
        with mock.patch.object(ed, "NYCKLAR", frozenset({"publicera"})):
            sb = FakeSb()
            status, _ = self.driftsattare(sb).kor(self.post(self.b))
            self.assertEqual((status, self.deployer), ("vantar_ja", []))
            self.assertEqual(sb.fragerader[0][0], "BK-C: deploy av publicera kräver en människa")
            self.assertIn("aldrig", sb.fragerader[0][2])
            sb = FakeSb(fragor=[fraga("publicera", self.b, "ja", "fb", k="C")])
            status, _ = self.driftsattare(sb).kor(self.post(self.b, fraga="fb"))
            self.assertEqual((status, self.deployer, sb.verkstallda), ("vantar_ja", [], []))
            drift_ = {"publicera": dict(drift(2, 0, True), slug="publicera")}
            plan, rader = ed.planera(FakeSb(funktioner=drift_, fragor=[fraga("publicera", self.b, "ja", k="C")]),
                                     "schedule", "", self.b)
            self.assertEqual(plan, [])
            self.assertIn("BK-C", "\n".join(rader))

    def test_bara_agarens_ja_galler(self):
        """P1-A: ett ja utan besvarad_at eller utan besvarad_via 'svara', ett nej, flera rader, fel rubrik eller
        fel bindning stoppar."""
        b = self.b
        fall = {
            "ja utan svara": [fraga("publicera", b, "ja", "f1", via=None)],
            "ja utan besvarad_at": [dict(fraga("publicera", b, "ja", "f1"), besvarad_at=None)],
            "nej och ja": [fraga("publicera", b, "ja", "f1"), fraga("publicera", b, "nej", "f2")],
            "två ja": [fraga("publicera", b, "ja", "f1"), fraga("publicera", b, "ja", "f2")],
            "fel rubrik": [fraga("publicera", b, "ja", "f1", rubrik="BK-B: deploy av publicera")],
            "fel bindning": [dict(fraga("publicera", b, "ja", "f1"), bindning=ed.bindning("publicera", b) + "x")],
        }
        for namn, rader in fall.items():
            with self.subTest(fall=namn):
                lage, _ = ed.fragelage(rader, "publicera", b, "B")
                self.assertIn(lage, ("ogiltig", "nej"))
                if namn == "fel bindning":
                    continue  # databasens fråga är exakt på bindningen, så en sådan rad kommer aldrig tillbaka
                sb = FakeSb(fragor=rader, versioner=[drift(2, 1, True), drift(3, 1793900005000, True)])
                status, _ = self.driftsattare(sb).kor(self.post(b, fraga="f1"))
                self.assertEqual((status, self.deployer, sb.fragerader), ("vantar_ja", [], []))
                drift_ = {"publicera": dict(drift(2, 0, True), slug="publicera")}
                plan, rader_ = ed.planera(FakeSb(funktioner=drift_, fragor=rader), "schedule", "", b)
                self.assertEqual(plan, [])
        self.assertEqual(ed.fragelage([fraga("publicera", b, "ja", "f1")], "publicera", b, "B"), ("ja", "f1"))
        self.assertEqual(ed.fragelage([fraga("publicera", b, "nej", "f2"), fraga("publicera", b, "nej", "f3")],
                                      "publicera", b, "B")[0], "nej")

    def test_funktion_som_nar_manniskor_aterstalls_aldrig_automatiskt(self):
        sb = FakeSb(fragor=[fraga("publicera", self.a, "ja", "fa")], senast=self.repo.forsta,
                    versioner=[drift(2, 1, True), drift(3, 1793900005000, True)])
        d = ed.Driftsattare(sb, "sbp_x", deploy=self.deploy, prov=mock.Mock(return_value=(False, 503)),
                            klocka=lambda: 1793900000000)
        status, text = d.kor(self.post(self.a, fraga="fa"))
        self.assertEqual(status, "aterstallning_misslyckad")
        self.assertEqual(len(self.deployer), 1)
        self.assertIn("BK-B", text)
        self.assertEqual(len(sb.larmrader), 1)
        self.assertEqual(sb.verkstallda[0][:2], ("fa", "misslyckad"))

    def test_fragan_har_diffsammanfattning_och_ett_fel_i_verkstall_stoppar_den_inte(self):
        sb = FakeSb(senast=self.a, fragor=[fraga("publicera", self.a, "vantar", "fa")])
        sb.verkstall = mock.Mock(side_effect=RuntimeError("HTTP 500"))
        status, _ = self.driftsattare(sb).kor(self.post(self.b))
        self.assertEqual(status, "vantar_ja")
        forklaring = sb.fragerader[0][1]
        self.assertIn("1 file changed", forklaring)
        self.assertIn("- supabase/functions/nyckel/kontroll.ts", forklaring)
        sb.verkstall.assert_called_once()

    def test_dispatch_kraver_ocksa_ja(self):
        drift_ = {"publicera": dict(drift(2, 0, True), slug="publicera")}
        plan, _ = ed.planera(FakeSb(funktioner=drift_), "workflow_dispatch", "", self.b, "publicera", self.a)
        self.assertEqual([(p["commit"], p["fraga"]) for p in plan], [(self.a, "skapa")])


class ForstaKorningen(unittest.TestCase):
    """Mot driften 2026-11-05: första schemakörningen efter merge deployar inget som når andra människor."""

    UPDATED = {"nyckelkontroll": 1792940282089, "vaxel": 1793519133575, "avregistrera": 1792235849216,
               "utskick-svar": 1792235878314, "utskick": 1792236049990, "publicera": 1792255634761,
               "stripe-webhook": 1792243696438, "stripe": 1792248117447, "besok": 1792248123719,
               "zeus-dialog": 1793639157075}
    JWT = {"nyckelkontroll": True, "vaxel": False, "avregistrera": False, "utskick-svar": False, "utskick": True,
           "publicera": True, "stripe-webhook": False, "stripe": True, "besok": False, "zeus-dialog": True}

    def test_inget_ur_listan_deployas(self):
        if not ed.commit_finns("de25dd2c2a02848294584ed59fbef92ee17b3c8f"):
            self.skipTest("historiken till 225 saknas i utcheckningen")
        head = ed.git("rev-parse", "HEAD").stdout.strip()
        funk = {n: {"slug": n, "version": 1, "updated_at": u, "verify_jwt": self.JWT[n], "import_map": False}
                for n, u in self.UPDATED.items()}
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        sb = FakeSb(funktioner=funk, migrationer=status["i_drift"] + ["239"])
        plan, _ = ed.planera(sb, "schedule", "", head)
        for post in plan:
            if post["namn"] in ed.MANNISKA:
                self.assertEqual(post["fraga"], "skapa", post["namn"])
        self.assertTrue({"publicera", "utskick"} <= {p["namn"] for p in plan})
        # 225 är i drift sedan #557 skrevs: växeln (BK-A) planeras utan fråga, nyckelkontroll bara som BK-C-fråga.
        per_namn = {p["namn"]: p for p in plan}
        if "vaxel" in per_namn:
            self.assertIsNone(per_namn["vaxel"]["fraga"])
        if "nyckelkontroll" in per_namn:
            self.assertEqual(per_namn["nyckelkontroll"]["fraga"], "skapa")
        deploy = mock.Mock()
        d = ed.Driftsattare(sb, "sbp_x", deploy=deploy, prov=mock.Mock())
        for post in plan:
            if post["namn"] in ed.MANNISKA:
                status_, _ = d.kor(dict(post, test="gron"))
                self.assertEqual(status_, "vantar_ja")
        deploy.assert_not_called()
        self.assertEqual({r[0] for r in sb.fragerader},
                         {"BK-B: deploy av %s väntar på ditt ja" % p["namn"] for p in plan
                          if p["namn"] in ed.MANNISKA})


class StatiskSparr(unittest.TestCase):
    """P2-C: det som deployas automatiskt får inte läsa andra nycklar, skicka mejl, ta betalt eller publicera."""

    def test_repots_bk_a_funktioner_klarar_sparren(self):
        for namn in ("vaxel", "zeus-dialog"):
            filer = ed.importstangning(ROOT, namn)
            texter = {f: (ROOT / f).read_text(encoding="utf-8") for f in filer}
            self.assertEqual(ed.statisk_klass(texter), ("A", []), namn)

    def test_bunden_nyckellasning_bara_med_modellslag(self):
        # #557 (2026-11-11): zeus_edge_read_secret_bunden (279) godtas som zeus_edge_read_secret, bara med ett
        # modellslag. Ett annat slag eller en annan nyckelfunktion ger BK-C.
        ok = 'await db("rpc/zeus_edge_read_secret_bunden", { p_workspace: "zeus", p_kind: "anthropic" });\n'
        self.assertEqual(ed.statisk_klass({"supabase/functions/x/index.ts": ok}), ("A", []))
        for text in ('await db("rpc/zeus_edge_read_secret_bunden", { p_workspace: "zeus", p_kind: "stripe" });\n',
                     'await db("rpc/zeus_edge_read_secret_alla", { p_workspace: "zeus", p_kind: "anthropic" });\n'):
            self.assertEqual(ed.statisk_klass({"supabase/functions/x/index.ts": text})[0], "C", text)

    def test_traffar(self):
        v = ed.FUNKTIONER + "/vaxel/index.ts"
        x = ed.FUNKTIONER + "/x/index.ts"
        fall = [
            ({x: 'rpc("zeus_edge_read_secret", { p_workspace: "zeus", p_kind: "anthropic" });'}, "A"),
            ({x: 'rpc("zeus_edge_read_secret", { p_workspace: "zeus", p_kind: "glasser" });'}, "C"),
            ({x: 'rpc("zeus_edge_read_secret", { p_kind: route.provider });'}, "C"),
            ({v: 'db("rpc/zeus_edge_read_secret", { body: JSON.stringify({ p_kind: route.provider }) });'}, "A"),
            ({v: 'db("rpc/zeus_edge_read_secret", { body: JSON.stringify({ p_kind: annat }) });'}, "C"),
            ({x: 'rpc("zeus_edge_read_secret_for_check", { p_kind: "openai" });'}, "C"),
            ({x: 'const k = await rpc("zeus_edge_read_secret", args);'}, "C"),
            ({x: 'await fetch("https://api.stripe.com/v1/prices");'}, "B"),
            ({x: 'await fetch("https://api.instantly.ai/api/v2/x");'}, "B"),
            ({x: 'await fetch("https://api.resend.com/emails");'}, "B"),
            ({x: 'await fetch("https://api.vercel.com/v10/projects");'}, "B"),
            ({x: 'await db("rpc/zeus_utskick_skickad", {});'}, "B"),
            ({x: '// läser zeus_edge_read_secret och stripe.com i en kommentar\nexport {};'}, "A"),
            ({x: 'const o = "https://project-zeus-sites-admin.vercel.app";'}, "A"),
            # P2-B (granskningen av b3cd5fe): sammansatta strängar, värd ur databasen, okänd leverantör, '*'.
            ({x: 'await fetch("https://api.str" + "ipe.com/v1/prices");'}, "B"),
            ({x: 'const rad = await db("x"); await fetch(rad.host + "/send");'}, "B"),
            ({x: 'await fetch(`https://${host}/v1/email`, {});'}, "B"),
            ({x: 'await fetch(url, {});'}, "B"),
            ({x: 'await fetch(new URL(p, bas));'}, "B"),
            ({x: 'await fetch("https://api.mailersend.com/v1/email");'}, "B"),
            ({x: 'const U = "https://api.mailersend.com/v1/email";\nawait fetch(U);'}, "B"),
            ({x: 'await fetch("https://hooks.slack.com/services/x");'}, "B"),
            ({x: 'const x = 1\n * Number(await fetch("https://api.stripe.com/v1/prices"));'}, "B"),
            ({x: 'const a = "/*"; await fetch("https://api.stripe.com"); const b = "*/";'}, "B"),
            ({x: 'await sb.rpc(namn, {});'}, "B"),
            ({x: 'await db("rpc/" + namn, {});'}, "B"),
            ({x: 'await db(`rpc/${namn}`, {});'}, "B"),
            ({x: 'const s = new WebSocket("wss://exempel.se");'}, "B"),
            ({x: 'const c = await Deno.connect({ hostname: h, port: 25 });'}, "B"),
            ({x: 'await fetch(SUPABASE_URL + "/functions/v1/utskick", {});'}, "B"),
            # Fortfarande BK-A: kommentarer, Supabase egen URL, en konstant med en literal, en rpc med literal.
            ({x: '/**\n * stripe.com och fetch(url) i en dokumentkommentar\n */\nexport {};'}, "A"),
            ({x: 'await fetch(`${SUPABASE_URL}/rest/v1/${path}`, {});'}, "A"),
            ({x: 'await fetch(SUPABASE_URL + "/rest/v1/" + path, {});'}, "A"),
            ({x: 'const API = "https://api.anthropic.com/v1/messages";\nawait fetch(API, {});'}, "A"),
            ({x: 'await sb.rpc("zeus_dialog_las", {});\nasync function rpc(name: string) {}'}, "A"),
            ({v: 'const res = await fetch(url, {});'}, "A"),
        ]
        for texter, vantad in fall:
            with self.subTest(texter=texter):
                self.assertEqual(ed.statisk_klass(texter)[0], vantad)

    def test_sparren_ar_dokumenterad_som_stod(self):
        """P2-B: spärren är ett stöd för granskaren, inte en säkerhetsgräns, och det står i koden."""
        text = (ROOT / "scripts" / "edge_deploy.py").read_text(encoding="utf-8")
        self.assertIn("SPÄRREN ÄR ETT STÖD FÖR GRANSKAREN, INTE EN SÄKERHETSGRÄNS", text)

    def test_kommentarer(self):
        t = 'a // b\n"//" /* c\n * d */ e'
        self.assertEqual([t[a:b] for a, b in ed.kommentarer(t)], ["// b", "/* c\n * d */"])
        self.assertTrue(ed.kodrad(t, t.index("e")))
        self.assertFalse(ed.kodrad(t, t.index("d")))

    def test_klassen_skarps_av_sparren(self):
        self.assertEqual(ed.klass("vaxel", KRAV_OK, (), {"x": 'fetch("https://api.stripe.com")'}), "B")
        self.assertEqual(ed.klass("vaxel", KRAV_OK, (), {"x": 'rpc("zeus_edge_read_secret", {p_kind: "x"})'}), "C")
        # En funktion som redan är BK-B förblir BK-B med tjänstens egen nyckel.
        self.assertEqual(ed.klass("stripe", KRAV_OK, (), {"x": 'rpc("zeus_edge_read_secret", {p_kind: "stripe"})'}),
                         "B")


class MigrationerIDrift(unittest.TestCase):
    def test_bade_schema_migrations_och_status_maste_saga_i_drift(self):
        anrop = []

        def http(url, method="GET", headers=None, body=None, timeout=60):
            anrop.append(body)
            return 201, json.dumps([{"name": "223_las_stor"}, {"name": "225_nya_leverantorer"}]).encode()
        with mock.patch("builtins.print"):
            sb = ed.Supabase("sbp_" + "a" * 40, http=http)
        filer = {"223": "las_stor", "225": "nya_leverantorer", "239": "edge_deploy_skydd"}
        self.assertEqual(sb.migrationer(filer, status={"223", "239"}), {"223"})

    def test_svarsgrindens_objekt_maste_finnas(self):
        """P3-2: 239 räknas bara när triggern och funktionerna finns i drift."""
        def sb_med(ok):
            def http(url, method="GET", headers=None, body=None, timeout=60):
                if "pg_trigger" in body["query"]:
                    return 201, json.dumps([{"ok": ok}]).encode()
                return 201, json.dumps([{"name": "223_las_stor"}, {"name": "239_edge_deploy_skydd"}]).encode()
            with mock.patch("builtins.print"):
                return ed.Supabase("sbp_" + "a" * 40, http=http)
        filer = {"223": "las_stor", "239": "edge_deploy_skydd"}
        with mock.patch("builtins.print"):
            self.assertEqual(sb_med(True).migrationer(filer, status={"223", "239"}), {"223", "239"})
            for ok in (False, None, "true"):
                self.assertEqual(sb_med(ok).migrationer(filer, status={"223", "239"}), {"223"}, ok)
        for namn in ed.SVARSGRIND_FUNKTIONER:
            self.assertIn("'%s'" % namn, ed.SVARSGRIND_SQL)
        self.assertIn("zeus_agarens_session()", ed.SVARSGRIND_SQL)

    def test_dubbla_migrationsnummer_stoppar(self):
        """P3-2: en påhittad fil med samma nummer ersätter aldrig en annan."""
        repo = Repo()
        self.addCleanup(repo.close)
        repo.skriv({"supabase/migrations/223_styrning_fasgrind.sql": "select 1;\n"})
        repo.commit("dubbel", "2026-11-02T10:00:00Z")
        with mock.patch.object(ed, "ROOT", repo.rot):
            with self.assertRaises(ed.Stopp):
                ed.migrationsfiler()

    def test_migrationsfilerna_lases_ur_git(self):
        repo = Repo()
        self.addCleanup(repo.close)
        with mock.patch.object(ed, "ROOT", repo.rot):
            (repo.rot / "supabase/migrations/240_inte_incheckad.sql").write_text("select 1;\n", encoding="utf-8")
            self.assertEqual(ed.migrationsfiler(), {"223": "las_stor", "225": "nya_leverantorer"})


class MellanJobben(unittest.TestCase):
    def setUp(self):
        self.repo = Repo()
        self.addCleanup(self.repo.close)
        patcher = mock.patch.object(ed, "ROOT", self.repo.rot)
        patcher.start()
        self.addCleanup(patcher.stop)

    def test_testjobbet_ger_bara_gront_eller_rott(self):
        head = _git(self.repo.rot, "rev-parse", "HEAD")
        plan = [{"namn": "vaxel", "commit": head, "fraga": None, "extra": "x"},
                {"namn": "nyckel", "commit": head}]
        utfall = iter([True, False])
        resultat, _ = ed.testa(plan, kor=lambda katalog, namn: next(utfall))
        self.assertEqual(resultat, [{"namn": "vaxel", "commit": head, "test": "gron"},
                                    {"namn": "nyckel", "commit": head, "test": "rod"}])

    def test_testresultat_lases_bara_som_gront_eller_rott(self):
        a = "a" * 40
        text = json.dumps([{"namn": "vaxel", "commit": a, "test": "gron", "fraga": "f1", "klass": "A"},
                           {"namn": "besok", "commit": a, "test": "kanske"}])
        self.assertEqual(ed.testresultat(text), {("vaxel", a): "gron"})

    def test_driftsatt_anvander_sin_egen_plan(self):
        a, b = "a" * 40, "b" * 40
        kor = []

        class D:
            def __init__(self, *args, **kw):
                pass

            def kor(self, post):
                kor.append((post["namn"], post["commit"], post["test"], post.get("fraga")))
                return "driftsatt", "ok"
        with mock.patch.object(ed, "Driftsattare", D):
            fel, rader = ed.driftsatt(None, "sbp_x", [{"namn": "vaxel", "commit": a, "fraga": None},
                                                      {"namn": "besok", "commit": b, "fraga": "skapa"}],
                                      {("vaxel", a): "gron", ("zeus-dialog", a): "gron", ("besok", a): "gron"})
        self.assertEqual(kor, [("vaxel", a, "gron", None)])
        self.assertFalse(fel)
        self.assertIn("inte testad", "\n".join(rader))

    def test_utskrift_kan_inte_ge_workflowkommandon(self):
        with mock.patch("sys.stdout") as ut:
            ed.utan_kommandon("::set-output name=plan::[]\n::add-mask::x")
        skrivet = "".join(c.args[0] for c in ut.write.call_args_list)
        rader = skrivet.splitlines()
        self.assertTrue(rader[0].startswith("::stop-commands::"))
        nyckel = rader[0].split("::")[2]
        self.assertEqual(rader[-1], "::%s::" % nyckel)
        self.assertEqual(len(nyckel), 32)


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
        self.sb.kvitto({"funktion": "vaxel", "orsak": "it's", "ezbr_sha256": "inte hex"})
        query = self.anrop[-1][3]["query"]
        self.assertTrue(query.startswith("select zeus_edge_kvittera('"))
        self.assertIn("it''s", query)
        self.assertNotIn("ezbr_sha256", query)
        self.assertTrue(query.endswith("'::jsonb)"))
        self.sb.kvitton()
        self.assertIn("from zeus_edge_kvitto", self.anrop[-1][3]["query"])
        self.sb.senast_driftsatt("vaxel")
        q = self.anrop[-1][3]["query"]
        self.assertIn("from zeus_edge_kvitto where funktion = 'vaxel' and status = 'driftsatt' and test = 'gron'", q)
        self.assertNotIn("agent_events", (ROOT / "scripts" / "edge_deploy.py").read_text(encoding="utf-8"))

    def test_fragor_och_verkstallning(self):
        self.sb.fragor("utskick", "a" * 40)
        q = self.anrop[-1][3]["query"]
        self.assertIn("from zeus_agarbeslut where bindning = 'edge-deploy:utskick@%s'" % ("a" * 40), q)
        self.assertNotIn("like", q)
        self.assertNotIn("position(", q)
        self.sb.fragor("utskick")
        q = self.anrop[-1][3]["query"]
        self.assertIn("substring(bindning from '^edge-deploy:([a-z0-9-]+)@') = 'utskick'", q)
        self.sb.fraga_skapa("utskick", "a" * 40, "B", "Förklaring som är lång nog.", "ja", "nej")
        self.assertTrue(self.anrop[-1][3]["query"].startswith(
            "select zeus_edge_fraga_skapa('utskick', '%s', 'B', " % ("a" * 40)))
        self.sb.fraga("Edge function vaxel: larm", "Förklaring som är lång nog.", "ja", "nej")
        self.assertTrue(self.anrop[-1][3]["query"].startswith(
            "select zeus_agarbeslut_skapa('ovrigt', 'Edge function vaxel: larm', "))
        self.sb.verkstall("f1", "verkstalld", "klart")
        self.assertEqual(self.anrop[-1][3]["query"],
                         "select zeus_agarbeslut_verkstall('f1'::uuid, 'verkstalld', 'klart')")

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
                    "  workflow_run:\n    workflows: ['Zeus drift efter godkännande']\n",
                    "    - cron: '7,37 * * * *'\n", "  workflow_dispatch:\n", "      funktion:\n", "      commit:\n"):
            self.assertIn(rad, self.text)

    def test_en_deploy_at_gangen_och_bara_main(self):
        self.assertIn("concurrency:\n  group: zeus-edge-deploy\n  cancel-in-progress: false\n", self.text)
        self.assertIn("    if: github.ref == 'refs/heads/main' && vars.ZEUS_EDGE_DEPLOY == 'pa'\n", self.text)
        self.assertIn("permissions:\n  contents: read\n", self.text)

    def test_hemligheten_bara_i_zeus_edge_deploy_och_aldrig_i_testjobbet(self):
        # #557 (2026-11-11): egen nyckel och egen miljö, skild från migrationsdriften (zeus-drift).
        self.assertEqual(self.text.count("${{ secrets.SUPABASE_EDGE_DEPLOY_TOKEN }}"), 2)
        self.assertEqual(self.text.count("secrets."), 2)
        self.assertEqual(self.text.count("    environment: zeus-edge-deploy\n"), 2)
        self.assertNotIn("environment: zeus-drift\n", self.text)
        self.assertNotIn("secrets.SUPABASE_ACCESS_TOKEN", self.text)
        testjobb = self.text[self.text.index("  testa:\n"):self.text.index("  driftsatt:\n")]
        self.assertNotIn("secrets", testjobb)
        self.assertNotIn("environment", testjobb)
        self.assertNotIn("set -x", self.text)
        self.assertNotIn("zeus-cloud", self.text)

    def test_styrd_aktivering(self):
        # Utan repo-variabeln ZEUS_EDGE_DEPLOY = pa hoppas planera och driftsatt över (Tobias slår på).
        for jobb in ("  planera:\n", "  driftsatt:\n"):
            del_ = self.text[self.text.index(jobb):]
            villkor = del_[:del_.index("runs-on:")]
            self.assertIn("vars.ZEUS_EDGE_DEPLOY == 'pa'", villkor)
            self.assertIn("github.ref == 'refs/heads/main'", villkor)
        self.assertEqual(self.text.count("vars."), 2)

    def test_ingen_pr_kod_med_nyckeln(self):
        on = self.text[self.text.index("on:\n"):self.text.index("permissions:")]
        self.assertNotIn("pull_request", on)
        self.assertEqual(self.text.count("uses: actions/checkout@"), 3)
        self.assertEqual(self.text.count("          ref: ${{ github.sha }}\n"), 3)
        self.assertEqual(self.text.count("          persist-credentials: false\n"), 3)

    def test_verktygen_ar_last_till_version_och_sha256(self):
        self.assertIn("/v2.121.0/supabase_linux_amd64.tar.gz", self.text)
        self.assertIn("4b481189efbdc57cf2d37bdee5f1a0d29574314398564b32a6dfb76c0fcf275f", self.text)
        self.assertIn("/v2.5.6/deno-x86_64-unknown-linux-gnu.zip", self.text)
        self.assertIn("fd4f6abc1b6a134fa9a4dba56519f1631f44c88e04e4e3e9a8ff5975dfa66e1a", self.text)
        self.assertEqual(ed.CLI_VERSION, "2.121.0")
        for rad in self.text.splitlines():
            if "uses:" in rad:
                self.assertRegex(rad, r"@[0-9a-f]{40}$")

    def test_skriptet_kors_isolerat_med_systemets_python(self):
        self.assertEqual(self.text.count("run: /usr/bin/python3 -I scripts/edge_deploy.py "), 3)
        self.assertNotIn("setup-python", self.text)
        src = (ROOT / "scripts" / "edge_deploy.py").read_text(encoding="utf-8")
        importer = set(re.findall(r"^(?:import|from) ([a-z_.]+)", src, re.MULTILINE))
        self.assertTrue(importer <= {"json", "os", "posixpath", "re", "secrets", "shutil", "subprocess", "sys",
                                     "tempfile", "time", "urllib.error", "urllib.request", "pathlib"}, importer)
        self.assertIn('"--lock=" + str(ROOT / LASFIL), "--frozen"', src)
        self.assertTrue((ROOT / ed.LASFIL).is_file())

    def test_driftsatt_raknar_om_planen(self):
        jobb = self.text[self.text.index("  driftsatt:\n"):]
        for rad in ("EDGE_HANDELSE", "EDGE_FORE", "EDGE_EFTER", "EDGE_FUNKTION", "EDGE_COMMIT", "EDGE_RESULTAT"):
            self.assertIn("          %s: ${{ " % rad, jobb)

    def test_inga_uttryck_i_skalkod(self):
        for rad in self.text.splitlines():
            if rad.strip().startswith("run:") or rad.startswith("          "):
                if "${{" in rad:
                    self.assertRegex(rad.strip(), r"^[A-Za-z_-]+: \$\{\{ [a-z_.]+(\.[A-Za-z_]+)* \}\}$", rad)


if __name__ == "__main__":
    unittest.main()
