"""DB-kedjan i två parallella jobb (Tobias 2026-11-17, val B: bara delningen; main kör alltid hela den delade kedjan).

Provlistan (tests/db/delning.txt) mot tests/db/selftest.sh: varje prov står exakt en gång med del 1 eller 2, och varje
namn i listan används i skriptet. Workflowen: två delar med samma kedja, samlingsjobbet med den obligatoriska
kontrollens namn, de tre samtidighetsproven i exakt en del, bara läsrättigheter, pinnade actions, att varje pull request
och push till main kör båda delarna utan villkor och att natten kör hela den odelade kedjan.
"""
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
DEL1 = "DB-kedjan, del 1 av 2"
DEL2 = "DB-kedjan, del 2 av 2"
NATT = "(github.event_name == 'schedule' || github.event_name == 'workflow_dispatch')"
INTE_NATT = "github.event_name != 'schedule' && github.event_name != 'workflow_dispatch'"
SAMTIDIGHET = ("tests/db/samtidighet_099.sh", "tests/db/larande_kontroll.sh", "tests/db/budget_5000_parallel.sh")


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
        self.assertEqual(d1["name"], DEL1)
        self.assertEqual(d2["name"], DEL2)
        self.assertEqual(sam["name"], REQUIRED)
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
        for n, del_, villkor in (("1", "${{ %s && 'alla' || '1' }}" % NATT, None), ("2", "2", INTE_NATT)):
            j = self.jobb["databas-del" + n]
            self.assertLessEqual(j["timeout-minutes"], 60)
            kedja = [s for s in j["steps"] if s.get("run") == "sh tests/db/selftest.sh"]
            self.assertEqual(len(kedja), 1)
            self.assertEqual(kedja[0]["env"]["ZEUS_DB_DEL"], del_)
            self.assertEqual(kedja[0].get("if"), villkor)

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
                        # Del 1 kör samtidighetsproven alltid, också natten.
                        self.assertEqual(n, "1", skript)
                        self.assertNotIn("if", s)
            self.assertEqual(antal, 1, skript)
            self.assertEqual(self.text.count("sh " + skript), 1, skript)

    def test_bara_lasratt_och_inga_hemligheter(self):
        """Val B: inga egna behörigheter i DB-jobben; workflowens contents: read räcker för checkout."""
        self.assertEqual(yaml.safe_load(self.text)["permissions"], {"contents": "read"})
        for namn in ("databas-del1", "databas-del2", "databas"):
            self.assertNotIn("permissions", self.jobb[namn], namn)
        self.assertIsNone(re.search(r":\s*write\b|write-all", self.text))
        self.assertNotIn("actions: read", self.text)
        self.assertNotIn("secrets.", self.text)
        self.assertNotIn("github.token", self.text)
        # Qodo på #883: ingen checkout i DB-jobben sparar token i git config medan PR-koden körs.
        for namn in ("databas-del1", "databas-del2"):
            checkouts = [s for s in self.jobb[namn]["steps"] if "actions/checkout" in s.get("uses", "")]
            self.assertEqual(len(checkouts), 1, namn)
            self.assertIs((checkouts[0].get("with") or {}).get("persist-credentials"), False, namn)
        # Samlingsjobbet läser bara delarnas resultat: ingen checkout, ingen action.
        self.assertFalse([s for s in self.jobb["databas"]["steps"] if "uses" in s])

    def test_actions_i_db_jobben_ar_pinnade(self):
        for k in ("databas-del1", "databas-del2", "databas"):
            for s in self.jobb[k]["steps"]:
                if "uses" in s:
                    self.assertRegex(s["uses"], r"^actions/[a-z-]+@[0-9a-f]{40}$")

    def test_pr_och_main_kor_bada_delarna_utan_villkor(self):
        """Val B (Tobias 2026-11-17): bara delningen. Inget steg i DB-jobben beror på ett annat stegs utdata,
        en API-fråga eller continue-on-error; vid pull_request och push kör båda delarna hela sin del av kedjan."""
        for n in ("1", "2"):
            j = self.jobb["databas-del" + n]
            self.assertNotIn("if", j)
            self.assertNotIn("continue-on-error", j)
            for s in j["steps"]:
                with self.subTest(del_=n, steg=s.get("name") or s.get("uses")):
                    self.assertNotIn("id", s)
                    self.assertNotIn("continue-on-error", s)
                    self.assertNotIn("steps.", str(s.get("if", "")))
                    # Ett villkor finns bara för natten och den manuella körningen, aldrig för push eller pull_request.
                    self.assertIn(s.get("if"), (None, NATT, INTE_NATT))
                    self.assertNotIn("scripts/", s.get("run", "").replace("tests/db/", ""))
        self.assertNotIn("upload-artifact", self.text)

    def test_natten_kor_hela_kedjan(self):
        self.assertIn("schedule", self.on)
        self.assertTrue(self.on["schedule"][0]["cron"])
        self.assertEqual(self.on["push"], {"branches": ["main"]})
        self.assertIn("pull_request", self.on)

    def test_manuell_korning_som_natten(self):
        """Paus vid röd natt (Tobias 2026-11-17): workflow_dispatch finns och kör den odelade kedjan som natten."""
        self.assertIn("workflow_dispatch", self.on)
        self.assertIn("workflow_dispatch", NATT)


if __name__ == "__main__":
    unittest.main()
