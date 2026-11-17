"""DB-kedjan i två parallella jobb och alternativ C (Tobias 2026-11-17).

Provlistan (tests/db/delning.txt) mot tests/db/selftest.sh: varje prov står exakt en gång med del 1 eller 2, och varje
namn i listan används i skriptet. Workflowen: två delar med samma kedja, samlingsjobbet med den obligatoriska
kontrollens namn, de tre samtidighetsproven i exakt en del, bara läsrättigheter, pinnade actions och natten utan
återanvändning. scripts/db_ateranvand.py: bara ett fullständigt bevis ger "ja"; allt annat ger hela kedjan.
"""
import contextlib
import importlib.util
import io
import json
import os
import re
import subprocess
import tempfile
import unittest
from pathlib import Path

import yaml

REPO = Path(__file__).resolve().parents[1]
SELFTEST = REPO / "tests" / "db" / "selftest.sh"
DELNING = REPO / "tests" / "db" / "delning.txt"
KONTRAKT = REPO / ".github" / "workflows" / "kontrakt.yml"
REQUIRED = "Migrationer och självtester (Postgres 16 med Supabase-stubbar)"
NATT = "(github.event_name == 'schedule' || github.event_name == 'workflow_dispatch')"
SAMTIDIGHET = ("tests/db/samtidighet_099.sh", "tests/db/larande_kontroll.sh", "tests/db/budget_5000_parallel.sh")

_spec = importlib.util.spec_from_file_location("db_ateranvand", REPO / "scripts" / "db_ateranvand.py")
dba = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(dba)


def provlistan():
    rader = []
    for rad in DELNING.read_text(encoding="utf-8").splitlines():
        rad = rad.split("#", 1)[0].strip()
        if rad:
            rader.append(rad.split())
    return rader


def namn_i_skriptet():
    return re.findall(r"(?:^|\bif|&&) prov ([a-z0-9-]+); then", SELFTEST.read_text(encoding="utf-8"), re.M)


def wf():
    d = yaml.safe_load(KONTRAKT.read_text(encoding="utf-8"))
    return d.get("on", d.get(True)), d["jobs"]


class Provlistan(unittest.TestCase):
    def test_varje_prov_exakt_en_gang_i_en_del(self):
        rader = provlistan()
        for r in rader:
            self.assertEqual(len(r), 3, r)
            self.assertIn(r[1], ("1", "2"), r)
            self.assertRegex(r[2], r"^\d+$", r)
        namn = [r[0] for r in rader]
        self.assertEqual(len(namn), len(set(namn)), "dubbletter i delning.txt")
        self.assertEqual(set(namn), set(namn_i_skriptet()))

    def test_skriptet_anvander_listan_och_stoppar_vid_okant_namn(self):
        sh = SELFTEST.read_text(encoding="utf-8")
        self.assertIn('"$DIR/delning.txt"', sh)
        self.assertIn("DEL=${ZEUS_DB_DEL:-alla}", sh)
        self.assertRegex(sh, r"saknas i tests/db/delning.txt[^\n]*exit 2")
        # Utan ZEUS_DB_DEL körs allt (hela kedjan, som natten och lokalt).
        self.assertIn('[ "$DEL" = alla ] || [ "$DEL" = "$del_prov" ]', sh)

    def _prov(self, delning, del_, namn):
        """Kör selftest.sh:s val av del (DEL och prov()) i sh, med en egen delning.txt."""
        sh = SELFTEST.read_text(encoding="utf-8")
        start = sh.index("DEL=${ZEUS_DB_DEL:-alla}")
        slut = sh.index("\n}\n", sh.index("prov() {")) + 3
        with tempfile.TemporaryDirectory() as d:
            Path(d, "delning.txt").write_text(delning, encoding="utf-8")
            skript = 'DIR="%s"\nset -eu\n%s\nif prov %s; then echo kor; else echo hoppa; fi\n' % (d, sh[start:slut], namn)
            env = dict(os.environ)
            env.pop("ZEUS_DB_DEL", None)
            if del_ is not None:
                env["ZEUS_DB_DEL"] = del_
            r = subprocess.run(["sh", "-c", skript], capture_output=True, text=True, env=env)
        return r.returncode, r.stdout.strip()

    def test_valet_av_del_i_skriptet(self):
        lista = "# kommentar\na 1 10\nb 2 20\n"
        self.assertEqual(self._prov(lista, None, "a"), (0, "kor"))
        self.assertEqual(self._prov(lista, None, "b"), (0, "kor"))
        self.assertEqual(self._prov(lista, "", "b"), (0, "kor"))
        self.assertEqual(self._prov(lista, "1", "a"), (0, "kor"))
        self.assertEqual(self._prov(lista, "1", "b"), (0, "hoppa"))
        self.assertEqual(self._prov(lista, "2", "a"), (0, "hoppa"))
        self.assertEqual(self._prov(lista, "2", "b"), (0, "kor"))
        # Fail-closed: okänd del, okänt namn, dubblett eller fel del stoppar skriptet.
        self.assertEqual(self._prov(lista, "3", "a")[0], 2)
        self.assertEqual(self._prov(lista, "1", "c")[0], 2)
        self.assertEqual(self._prov(lista + "a 2 5\n", None, "a")[0], 2)
        self.assertEqual(self._prov("a 3 10\n", None, "a")[0], 2)
        self.assertEqual(self._prov("a\n", "1", "a")[0], 2)

    def test_ingen_del_ar_tom_och_delarna_ar_jamna(self):
        """Delens tid: summan av blocken plus den längsta 4b-gruppen (de körs parallellt med varandra)."""
        summa, langst = {"1": 0, "2": 0}, {"1": 0, "2": 0}
        for n, d, s in provlistan():
            if n.startswith("4b-"):
                langst[d] = max(langst[d], int(s))
            else:
                summa[d] += int(s)
        tid = {d: summa[d] + langst[d] for d in summa}
        self.assertTrue(tid["1"] and tid["2"], tid)
        self.assertLessEqual(max(tid.values()), 0.6 * sum(tid.values()), tid)
        # Längsta delen under 20 minuter med marginal för en långsam löpare (uppmätt på två kärnor).
        self.assertLess(max(tid.values()), 15 * 60, tid)

    def test_de_uppskjutna_migrationerna_kors_i_bada_delarna(self):
        """applicera för 276–302 står direkt i "if [ -n "$mNNN" ]", aldrig på en rad som bara en del når."""
        sh = SELFTEST.read_text(encoding="utf-8")
        for m in ("m276", "m279", "m280", "m281", "m285", "m287", "m294", "m295", "m297", "m302"):
            rader = [r for r in sh.splitlines() if r.strip() == 'applicera "$%s"' % m]
            self.assertEqual(len(rader), 1, m)
            self.assertEqual(rader[0], '  applicera "$%s"' % m, m)
        # 299 appliceras aldrig i kedjan (provet rullar tillbaka), som förut.
        self.assertNotIn('applicera "$m299"', sh)


class Workflowen(unittest.TestCase):
    def setUp(self):
        self.on, self.jobb = wf()
        self.text = KONTRAKT.read_text(encoding="utf-8")

    def test_tva_delar_och_samlingsjobbet_med_det_obligatoriska_namnet(self):
        d1, d2, sam = self.jobb["databas-del1"], self.jobb["databas-del2"], self.jobb["databas"]
        self.assertEqual(d1["name"], dba.DEL1)
        self.assertEqual(d2["name"], dba.DEL2)
        self.assertEqual(sam["name"], REQUIRED)
        self.assertEqual(dba.SAMLING, REQUIRED)
        self.assertEqual(sam["needs"], ["databas-del1", "databas-del2"])
        # Aldrig "skipped", varken när en del faller eller när körningen avbryts: då räknas kontrollen som godkänd.
        self.assertEqual(sam["if"], "${{ always() }}")
        steg = sam["steps"][0]
        self.assertIn('test "$DEL1" = success && test "$DEL2" = success', steg["run"])
        self.assertEqual(steg["env"], {"DEL1": "${{ needs.databas-del1.result }}",
                                       "DEL2": "${{ needs.databas-del2.result }}"})
        self.assertNotIn("if", steg)

    def test_samlingsjobbet_kors_alltid_och_ar_gront_bara_nar_bada_delarna_ar_success(self):
        """B1: always(), inte !cancelled(): ett avbrutet lopp ska ge rött, inte skipped (som räknas som godkänt)."""
        sam = self.jobb["databas"]
        self.assertEqual(re.sub(r"\s+", "", sam["if"]), "${{always()}}")
        self.assertNotIn("cancelled", sam["if"])
        # Inget steg före grinden kan hoppas över, och grinden själv har inget villkor eller continue-on-error.
        steg = sam["steps"][0]
        self.assertNotIn("if", steg)
        self.assertNotIn("continue-on-error", steg)
        self.assertNotIn("continue-on-error", sam)
        # Kör grindens skript med varje kombination av delarnas resultat: grönt bara för success/success.
        skript = steg["run"]
        resultat = ("success", "failure", "cancelled", "skipped", "")
        for d1 in resultat:
            for d2 in resultat:
                with self.subTest(del1=d1, del2=d2):
                    kod = subprocess.run(["sh", "-ec", skript], env={"DEL1": d1, "DEL2": d2, "PATH": os.environ["PATH"]},
                                         capture_output=True).returncode
                    if d1 == d2 == "success":
                        self.assertEqual(kod, 0)
                    else:
                        self.assertNotEqual(kod, 0)

    def test_samma_kedja_i_bada_delarna(self):
        self.assertEqual(self.jobb["databas-del1"]["services"], self.jobb["databas-del2"]["services"])
        for n, del_, villkor in (
                ("1", "${{ %s && 'alla' || '1' }}" % NATT, "steps.c.outputs.ateranvand != 'ja'"),
                ("2", "2", "steps.c.outputs.ateranvand != 'ja' && github.event_name != 'schedule'"
                           " && github.event_name != 'workflow_dispatch'")):
            j = self.jobb["databas-del" + n]
            self.assertLessEqual(j["timeout-minutes"], 60)
            kedja = [s for s in j["steps"] if s.get("run") == "sh tests/db/selftest.sh"]
            self.assertEqual(len(kedja), 1)
            self.assertEqual(kedja[0]["env"]["ZEUS_DB_DEL"], del_)
            self.assertEqual(kedja[0]["if"], villkor)

    def test_natten_kor_den_odelade_kedjan_i_del_1(self):
        """schedule och workflow_dispatch: del 1 kör alla prov i en följd (ZEUS_DB_DEL=alla), del 2 hoppar över
        kedjan."""
        steg = self.jobb["databas-del2"]["steps"]
        natt = [s for s in steg if s.get("if") == NATT]
        self.assertEqual(len(natt), 1)
        self.assertNotIn("selftest", natt[0]["run"])

    def test_samtidighetsproven_i_exakt_en_del(self):
        for skript in SAMTIDIGHET:
            antal = 0
            for n in ("1", "2"):
                for s in self.jobb["databas-del" + n]["steps"]:
                    if s.get("run") == "sh " + skript:
                        antal += 1
                        self.assertEqual(s["if"], "steps.c.outputs.ateranvand != 'ja'")
            self.assertEqual(antal, 1, skript)
            self.assertEqual(self.text.count("sh " + skript), 1, skript)

    def test_bara_lasratt_och_inga_hemligheter(self):
        self.assertEqual(yaml.safe_load(self.text)["permissions"], {"contents": "read"})
        for n in ("1", "2"):
            self.assertEqual(self.jobb["databas-del" + n]["permissions"], {"contents": "read", "actions": "read"})
        self.assertNotIn("permissions", self.jobb["databas"])
        self.assertIsNone(re.search(r":\s*write\b|write-all", self.text))
        self.assertNotIn("secrets.", self.text)
        # Qodo på #883: ingen checkout i DB-jobben sparar token i git config medan PR-koden körs.
        for namn in ("databas-del1", "databas-del2", "databas"):
            checkouts = [s for s in self.jobb[namn]["steps"] if "actions/checkout" in s.get("uses", "")]
            self.assertTrue(checkouts, namn)
            for s in checkouts:
                self.assertIs((s.get("with") or {}).get("persist-credentials"), False, namn)

    def test_actions_i_db_jobben_ar_pinnade(self):
        for k in ("databas-del1", "databas-del2", "databas"):
            for s in self.jobb[k]["steps"]:
                if "uses" in s:
                    self.assertRegex(s["uses"], r"^actions/[a-z-]+@[0-9a-f]{40}$")

    def test_ateranvandning_bara_vid_push_och_fail_closed(self):
        for n in ("1", "2"):
            steg = self.jobb["databas-del" + n]["steps"]
            c = [s for s in steg if s.get("id") == "c"]
            self.assertEqual(len(c), 1)
            c = c[0]
            self.assertEqual(c["if"], "github.event_name == 'push'")
            self.assertIs(c["continue-on-error"], True)
            self.assertIn("scripts/db_ateranvand.py", c["run"])
            # Steget före kedjan: allt som provar något hoppas bara över på ett uttryckligt "ja".
            self.assertLess(steg.index(c), [i for i, s in enumerate(steg) if s.get("run") == "sh tests/db/selftest.sh"][0])
            for s in steg:
                if s is c or "uses" in s:
                    continue
                if s.get("name") == "Återanvänt resultat":
                    self.assertEqual(s["if"], "steps.c.outputs.ateranvand == 'ja'")
                elif s.get("if") != NATT:
                    self.assertTrue(s["if"].startswith("steps.c.outputs.ateranvand != 'ja'"), s.get("name"))

    def test_natten_kor_hela_kedjan(self):
        self.assertIn("schedule", self.on)
        self.assertTrue(self.on["schedule"][0]["cron"])
        self.assertEqual(self.on["push"], {"branches": ["main"]})
        self.assertIn("pull_request", self.on)

    def test_manuell_korning_som_natten_och_tidsgrans_for_ateranvandningen(self):
        """Paus vid röd natt (Tobias 2026-11-17): workflow_dispatch finns och kör den odelade kedjan som natten.
        L2 (deltagranskningen): steget som kör db_ateranvand.py har en tidsgräns på 5 minuter i båda delarna."""
        self.assertIn("workflow_dispatch", self.on)
        for n in ("1", "2"):
            c = [s for s in self.jobb["databas-del" + n]["steps"] if s.get("id") == "c"]
            self.assertEqual(len(c), 1)
            self.assertEqual(c[0]["timeout-minutes"], 5)
            self.assertIs(c[0]["continue-on-error"], True)
        self.assertEqual(dba.SIDOR, 10)

    def test_beviset_sparas_bara_fran_pr_med_samma_trad(self):
        steg = self.jobb["databas"]["steps"]
        upp = [s for s in steg if "upload-artifact" in s.get("uses", "")]
        self.assertEqual(len(upp), 1)
        self.assertEqual(upp[0]["with"]["name"], dba.ARTIFACT + "${{ steps.trad.outputs.trad }}")
        self.assertIn("github.event_name == 'pull_request'", upp[0]["if"])
        trad = [s for s in steg if s.get("id") == "trad"][0]
        self.assertIn("git rev-parse HEAD^2", trad["run"])
        self.assertIn("'HEAD^2^{tree}'", trad["run"])
        # Samlingsjobbets kontroll av delarna står först, så att beviset aldrig sparas för en röd körning.
        self.assertLess(steg.index(steg[0]), steg.index(trad))


RUN = 4242
TRAD = "a" * 40
HEAD = "b" * 40
SHA = "c" * 40
BAS = "d" * 40
JFR = "/repos/%s/compare/%s...%s" % ("Carneteg/Project-Zeus", BAS, HEAD)
R = "Carneteg/Project-Zeus"


def svar(**andra):
    s = {
        "/repos/%s/actions/artifacts?per_page=100&name=kontrakt-db-trad-%s" % (R, TRAD): {"artifacts": [
            {"name": "kontrakt-db-trad-" + TRAD, "expired": False, "workflow_run": {"id": RUN}}]},
        "/repos/%s/actions/runs/%d" % (R, RUN): {
            "id": RUN, "path": ".github/workflows/kontrakt.yml", "event": "pull_request", "status": "completed",
            "conclusion": "success", "head_sha": HEAD, "repository": {"full_name": R},
            "head_repository": {"full_name": R}, "html_url": "https://github.com/%s/actions/runs/%d" % (R, RUN)},
        "/repos/%s/git/commits/%s" % (R, HEAD): {"sha": HEAD, "tree": {"sha": TRAD}},
        "/repos/%s/actions/runs/%d/jobs?filter=latest&per_page=100" % (R, RUN): {"jobs": [
            {"name": n, "status": "completed", "conclusion": "success"} for n in (dba.DEL1, dba.DEL2, dba.SAMLING)]},
        # Main-commiten (squash) och ändringen mellan dess förälder och PR-headen.
        "/repos/%s/git/commits/%s" % (R, SHA): {"sha": SHA, "parents": [{"sha": BAS}]},
        "/repos/%s/compare/%s...%s" % (R, BAS, HEAD): {"status": "ahead", "files": [
            {"filename": "docs/plan/x.md", "status": "modified"}, {"filename": "sites-admin/v3/src/js/60-a.js"}]},
    }
    s.update(andra)
    return s


def kor(s, git_head=SHA, git_trad=TRAD):
    def get(path):
        if path not in s:
            raise RuntimeError("oväntat anrop " + path)
        v = s[path]
        if isinstance(v, Exception):
            raise v
        return json.loads(json.dumps(v))

    def git(*a):
        return git_head if a == ("rev-parse", "HEAD") else git_trad

    with tempfile.TemporaryDirectory() as d:
        ut = os.path.join(d, "ut")
        with contextlib.redirect_stdout(io.StringIO()):
            kod = dba.main(["--repo", R, "--sha", SHA, "--utfil", ut], get=get, git=git)
        rader = dict(l.split("=", 1) for l in Path(ut).read_text(encoding="utf-8").splitlines())
    return kod, rader


class Ateranvandning(unittest.TestCase):
    def test_fullstandigt_bevis_ger_ja_med_lank(self):
        kod, ut = kor(svar())
        self.assertEqual(kod, 0)
        self.assertEqual(ut, {"ateranvand": "ja", "korning": "https://github.com/%s/actions/runs/%d" % (R, RUN)})

    def nej(self, s, **k):
        kod, ut = kor(s, **k)
        self.assertEqual(kod, 0)
        self.assertEqual(ut, {"ateranvand": "nej", "korning": ""})

    def test_annan_utcheckning(self):
        self.nej(svar(), git_head="d" * 40)

    def test_ingen_artifact(self):
        s = svar()
        s["/repos/%s/actions/artifacts?per_page=100&name=kontrakt-db-trad-%s" % (R, TRAD)] = {"artifacts": []}
        self.nej(s)

    def test_api_fel_ger_hela_kedjan(self):
        for nyckel in svar():
            with self.subTest(nyckel=nyckel):
                s = svar()
                s[nyckel] = OSError("HTTP 502")
                self.nej(s)
                s[nyckel] = {"message": "Not Found"}
                self.nej(s)

    def test_korningen_maste_vara_gron_kontrakt_pa_pr_i_samma_repo(self):
        nyckel = "/repos/%s/actions/runs/%d" % (R, RUN)
        for falt, varde in (("path", ".github/workflows/annan.yml"), ("event", "push"), ("event", "schedule"),
                            ("status", "in_progress"), ("conclusion", "failure"), ("conclusion", None),
                            ("head_repository", {"full_name": "fork/Project-Zeus"}),
                            ("repository", {"full_name": "annan/repo"}), ("id", RUN + 1), ("head_sha", "x"),
                            ("html_url", "https://example.com/")):
            with self.subTest(falt=falt, varde=varde):
                s = svar()
                s[nyckel] = dict(s[nyckel], **{falt: varde})
                self.nej(s)

    def test_pr_headen_maste_ha_samma_trad(self):
        s = svar()
        s["/repos/%s/git/commits/%s" % (R, HEAD)] = {"sha": HEAD, "tree": {"sha": "e" * 40}}
        self.nej(s)

    def test_varje_db_jobb_maste_vara_gront(self):
        nyckel = "/repos/%s/actions/runs/%d/jobs?filter=latest&per_page=100" % (R, RUN)
        for namn in (dba.DEL1, dba.DEL2, dba.SAMLING):
            for andra in ({"conclusion": "failure"}, {"conclusion": "skipped"}, {"status": "in_progress"}, None):
                with self.subTest(namn=namn, andra=andra):
                    s = svar()
                    jobb = [j for j in s[nyckel]["jobs"] if j["name"] != namn]
                    if andra is not None:
                        jobb.append(dict({"name": namn, "status": "completed", "conclusion": "success"}, **andra))
                    s[nyckel] = {"jobs": jobb}
                    self.nej(s)
        # Två jobb med samma namn räknas inte.
        s = svar()
        s[nyckel] = {"jobs": s[nyckel]["jobs"] + [{"name": dba.DEL1, "status": "completed", "conclusion": "failure"}]}
        self.nej(s)

    def test_utgangen_eller_fel_namn_pa_artifacten(self):
        nyckel = "/repos/%s/actions/artifacts?per_page=100&name=kontrakt-db-trad-%s" % (R, TRAD)
        for a in ({"expired": True}, {"name": "kontrakt-db-trad-" + "f" * 40}, {"workflow_run": {}}):
            with self.subTest(a=a):
                s = svar()
                s[nyckel] = {"artifacts": [dict(s[nyckel]["artifacts"][0], **a)]}
                self.nej(s)

    def test_en_falsk_artifact_hindrar_inte_en_akta(self):
        nyckel = "/repos/%s/actions/artifacts?per_page=100&name=kontrakt-db-trad-%s" % (R, TRAD)
        s = svar()
        falsk = {"name": "kontrakt-db-trad-" + TRAD, "expired": False, "workflow_run": {"id": 99}}
        s[nyckel] = {"artifacts": [falsk] + s[nyckel]["artifacts"]}
        s["/repos/%s/actions/runs/99" % R] = dict(s["/repos/%s/actions/runs/%d" % (R, RUN)], id=99,
                                                  head_sha="9" * 40, html_url="https://github.com/%s/actions/runs/99" % R)
        s["/repos/%s/git/commits/%s" % (R, "9" * 40)] = {"sha": "9" * 40, "tree": {"sha": "e" * 40}}
        kod, ut = kor(s)
        self.assertEqual(ut["ateranvand"], "ja")
        self.assertTrue(ut["korning"].endswith("/runs/%d" % RUN))

    def test_skyddad_fil_ger_hela_kedjan(self):
        """Qodo på #883 (High): en PR som rör det som styr DB-proven får aldrig återanvändning."""
        for namn in (".github/workflows/kontrakt.yml", ".github/actions/x/action.yml", "tests/db/selftest.sh",
                     "tests/db/delning.txt", "tests/db/ny.sql", "tests/fixtures/skyddade_sokvagar_237.json",
                     "scripts/db_ateranvand.py", "scripts/isolerat_prov.py", "scripts/driftpaket/baslinjehinder_270.sql",
                     "supabase/migrations/340_ny.sql", "supabase/rollback/340_ny.sql", "supabase/functions/x/index.ts",
                     "worker_v1_2.py", "safety_v2.py", "cloud/repo_las.py", "tests/test_board_os.py",
                     "tests/granskning.py", "docs/x/skript.sh", "docs/reviews/a/b.sql", "TESTS/DB/selftest.sh",
                     "Worker.PY", "", " docs/a.md", "docs\\a.md"):
            with self.subTest(namn=namn):
                s = svar()
                s[JFR] = {"status": "ahead", "files": [{"filename": "docs/a.md"}, {"filename": namn}]}
                self.nej(s)
        # Också det gamla namnet vid en flytt.
        s = svar()
        s[JFR] = {"status": "ahead", "files": [{"filename": "docs/selftest.txt", "previous_filename": "tests/db/selftest.sh",
                                                "status": "renamed"}]}
        self.nej(s)

    def test_ingen_skyddad_fil_ger_ateranvandning(self):
        """Dokumentation, Kommandobryggan, kontrakt-JSON och vanliga tester utanför tests/db (ej .py) återanvänds."""
        for filer in ([{"filename": "docs/plan/x.md"}], [{"filename": "README.md"}, {"filename": "sites-admin/index.html"}],
                      [{"filename": "contracts/zeus/governance.v1.json"}, {"filename": "sites-admin/test-v3-nav.cjs"}],
                      [{"filename": "docs/b.md", "previous_filename": "docs/a.md", "status": "renamed"}], []):
            with self.subTest(filer=filer):
                s = svar()
                s[JFR] = {"status": "ahead" if filer else "identical", "files": filer}
                kod, ut = kor(s)
                self.assertEqual(ut["ateranvand"], "ja")

    def test_migration_ar_skyddad(self):
        """Valet: en vanlig migration ger hela kedjan. psql kör den på runnern, och psql-metakommandon kan läsa
        miljön (\\getenv GITHUB_EVENT_NAME) och bete sig olika vid pull_request och push."""
        s = svar()
        s[JFR] = {"status": "ahead", "files": [{"filename": "supabase/migrations/340_vanlig.sql"},
                                               {"filename": "docs/plan/340.md"}]}
        self.nej(s)

    def test_fillistan_maste_lasas_helt(self):
        import urllib.error
        doc = [{"filename": "docs/a.md"}]
        for andra in ({"status": "behind", "files": doc}, {"status": "diverged", "files": doc}, {"files": doc},
                      {"status": None, "files": doc}, {"status": "ahead"}, {"status": "ahead", "files": None},
                      {"status": "ahead", "files": [None]}, {"status": "ahead", "files": [{"status": "added"}]},
                      {"status": "ahead", "files": [{"filename": "docs/a%d.md" % i} for i in range(300)]},
                      OSError("nätet"), urllib.error.HTTPError("u", 500, "x", {}, None), [], None):
            with self.subTest(andra=str(andra)[:60]):
                s = svar()
                s[JFR] = andra
                self.nej(s)
        # 299 filer räcker (inte avkortad).
        s = svar()
        s[JFR] = {"status": "ahead", "files": [{"filename": "docs/a%d.md" % i} for i in range(299)]}
        self.assertEqual(kor(s)[1]["ateranvand"], "ja")

    def test_main_commiten_maste_ha_exakt_en_foralder(self):
        nyckel = "/repos/%s/git/commits/%s" % (R, SHA)
        for andra in ({"sha": SHA, "parents": []}, {"sha": SHA, "parents": [{"sha": BAS}, {"sha": HEAD}]},
                      {"sha": SHA, "parents": [{"sha": "x"}]}, {"sha": "e" * 40, "parents": [{"sha": BAS}]},
                      {"sha": SHA}, OSError("nätet")):
            with self.subTest(andra=str(andra)[:60]):
                s = svar()
                s[nyckel] = andra
                self.nej(s)

    def test_ogiltig_indata(self):
        self.nej(svar(), git_trad="inte-ett-trad")

    def test_lanken_maste_vara_exakt(self):
        """L1: exakt likhet, ingen svans, radbrytning eller annat skiftläge."""
        nyckel = "/repos/%s/actions/runs/%d" % (R, RUN)
        bas = "https://github.com/%s/actions/runs/%d" % (R, RUN)
        for url in (bas + "/", bas + "0", bas + "\nateranvand=ja", bas + "?x=1", bas + " ", " " + bas,
                    bas.replace("Project-Zeus", "project-zeus"), bas.replace("https", "http"), None, 7):
            with self.subTest(url=url):
                s = svar()
                s[nyckel] = dict(s[nyckel], html_url=url)
                self.nej(s)

    def test_repo_jamfors_skiftlageskansligt(self):
        """Geminis :105: strikt jämförelse. Annat skiftläge ger nej (utebliven besparing, aldrig hopp)."""
        nyckel = "/repos/%s/actions/runs/%d" % (R, RUN)
        for falt in ("repository", "head_repository"):
            with self.subTest(falt=falt):
                s = svar()
                s[nyckel] = dict(s[nyckel], **{falt: {"full_name": R.lower()}})
                self.nej(s)

    def _tva_artifacts(self, fel_pa):
        """Två artifacts; den första (körning 99) ger felet fel_pa, den andra är äkta."""
        nyckel = "/repos/%s/actions/artifacts?per_page=100&name=kontrakt-db-trad-%s" % (R, TRAD)
        s = svar()
        forsta = {"name": "kontrakt-db-trad-" + TRAD, "expired": False, "workflow_run": {"id": 99}}
        s[nyckel] = {"artifacts": [forsta] + s[nyckel]["artifacts"]}
        s["/repos/%s/actions/runs/99" % R] = fel_pa
        return s

    def test_http_fel_for_en_artifact_provar_nasta(self):
        """Gemini :56: HTTPError/URLError för en enskild artifact ger nej för den, och nästa prövas."""
        import urllib.error
        for fel in (urllib.error.HTTPError("u", 404, "Not Found", {}, None), urllib.error.HTTPError("u", 502, "x", {}, None),
                    urllib.error.URLError("timeout")):
            with self.subTest(fel=type(fel).__name__):
                kod, ut = kor(self._tva_artifacts(fel))
                self.assertEqual(ut, {"ateranvand": "ja", "korning": "https://github.com/%s/actions/runs/%d" % (R, RUN)})
        # Bara felet för en artifact: utan någon äkta artifact blir det nej.
        s = self._tva_artifacts(urllib.error.HTTPError("u", 404, "Not Found", {}, None))
        s["/repos/%s/actions/runs/%d" % (R, RUN)] = urllib.error.URLError("nere")
        self.nej(s)

    def test_annat_fel_for_en_artifact_ger_hela_kedjan(self):
        """Allt annat än HTTPError/URLError avbryter genomgången: hela kedjan, också med en äkta artifact efter."""
        for fel in (OSError("x"), RuntimeError("x"), ValueError("x"), TimeoutError("x"), KeyError("x")):
            with self.subTest(fel=type(fel).__name__):
                self.nej(self._tva_artifacts(fel))

    def test_http_fel_pa_listan_ger_hela_kedjan(self):
        import urllib.error
        nyckel = "/repos/%s/actions/artifacts?per_page=100&name=kontrakt-db-trad-%s" % (R, TRAD)
        for fel in (urllib.error.HTTPError("u", 404, "Not Found", {}, None), urllib.error.URLError("nere")):
            with self.subTest(fel=type(fel).__name__):
                s = svar()
                s[nyckel] = fel
                self.nej(s)

    def test_alla_sidor_av_artifacts_las(self):
        """L2: den äkta artifacten på sidan 2 hittas; ett fel på en senare sida ger hela kedjan."""
        nyckel = "/repos/%s/actions/artifacts?per_page=100&name=kontrakt-db-trad-%s" % (R, TRAD)
        falsk = {"name": "kontrakt-db-trad-" + TRAD, "expired": True, "workflow_run": {"id": 99}}
        s = svar()
        akta = s[nyckel]["artifacts"]
        s[nyckel] = {"artifacts": [falsk] * 100}
        s[nyckel + "&page=2"] = {"artifacts": akta}
        kod, ut = kor(s)
        self.assertEqual(ut["ateranvand"], "ja")
        # En kort sida är den sista: sidan 2 läses inte när sidan 1 har färre än 100.
        s2 = dict(s)
        s2[nyckel] = {"artifacts": [falsk] * 99}
        self.nej(s2)
        for fel in (OSError("x"), {"message": "Not Found"}, {"artifacts": None}):
            with self.subTest(fel=fel):
                s3 = dict(s)
                s3[nyckel + "&page=2"] = fel
                self.nej(s3)
        # Tom sida 2 efter en full sida 1: inget bevis.
        s4 = dict(s)
        s4[nyckel + "&page=2"] = {"artifacts": []}
        self.nej(s4)
        # Högst SIDOR sidor; därefter nej, aldrig fler anrop.
        s5 = svar()
        s5[nyckel] = {"artifacts": [falsk] * 100}
        for n in range(2, dba.SIDOR + 2):
            s5[nyckel + "&page=%d" % n] = {"artifacts": [falsk] * 100}
        s5[nyckel + "&page=%d" % (dba.SIDOR + 1)] = {"artifacts": akta}
        self.nej(s5)


if __name__ == "__main__":
    unittest.main()
