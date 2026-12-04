"""K8 (Tobias 2026-11-29): uppdragsraderna bäddas in vid deploy, inte i den incheckade sidan.

Före K8 bäddade build.mjs in hela docs/zeus/RESERVATIONER.json i sites-admin/v3/index.html som en enda
rad på 105 829 tecken (108 006 byte). Varje part som tar ett uppdrag skriver i reservationsfilen, så varannan PR
krockade två gånger: en gång i källan, där konflikten går att lösa rad för rad, och en gång i den
genererade sidan, där den bara går att bygga om. Konflikten slog till fyra gånger på ett dygn 28/11.

Nu bygger `node sites-admin/build.mjs` sidan med `const OF_RESERV=null;`, och deployen
(sites-admin/vercel.json buildCommand) kör `node build.mjs --reservationer` så att den publicerade
sidan har raderna. Proven nedan håller tre saker: den incheckade sidan bär aldrig datan, `--check` är
oberoende av reservationsfilen, och deploybygget är både komplett och sanerat.
"""
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
SIDA = "sites-admin/v3/index.html"
RESERVATIONER = "docs/zeus/RESERVATIONER.json"
BYGGPLAN = "docs/zeus/BYGGPLAN.json"
BYGG = ["node", "sites-admin/build.mjs"]


def kor(rot, *flaggor):
    return subprocess.run(BYGG + list(flaggor), cwd=rot, capture_output=True, text=True, timeout=180)


class IncheckadSida(unittest.TestCase):
    def test_sidan_har_platshallaren_och_ingen_uppdragsdata(self):
        html = (ROOT / SIDA).read_text(encoding="utf-8")
        self.assertIn("const OF_RESERV=null;", html)
        fil = json.loads((ROOT / RESERVATIONER).read_text(encoding="utf-8"))
        uppdrag = fil["uppdrag"]
        self.assertGreater(len(uppdrag), 20, "reservationsfilen ska ha uppdrag att hålla utanför sidan")
        for u in uppdrag:
            self.assertTrue(u["id"] not in html,
                            "uppdragets id ligger i den incheckade sidan: " + u["id"])
        self.assertTrue('"uppdrag":[{' not in html, "uppdragsdata i den incheckade sidan")

    def test_bygget_utan_flagga_ar_det_incheckade(self):
        r = kor(ROOT, "--check")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_check_och_reservationer_gar_inte_ihop(self):
        r = kor(ROOT, "--check", "--reservationer")
        self.assertEqual(r.returncode, 2, r.stdout + r.stderr)
        self.assertIn("går inte ihop", r.stderr)


class Deploybygget(unittest.TestCase):
    """Kopian är hela bygget läst ur repot; bara reservationsfilen byts ut per prov."""

    @classmethod
    def setUpClass(cls):
        cls.temp = tempfile.TemporaryDirectory()
        cls.rot = Path(cls.temp.name) / "repo"
        for d in ("sites-admin", "contracts", "docs/projekt/import"):
            shutil.copytree(ROOT / d, cls.rot / d)
        (cls.rot / "docs/zeus").mkdir(parents=True)
        shutil.copy2(ROOT / RESERVATIONER, cls.rot / RESERVATIONER)
        shutil.copy2(ROOT / BYGGPLAN, cls.rot / BYGGPLAN)

    @classmethod
    def tearDownClass(cls):
        cls.temp.cleanup()

    def skriv_reservationer(self, uppdrag):
        fil = json.loads((ROOT / RESERVATIONER).read_text(encoding="utf-8"))
        fil["uppdrag"] = uppdrag
        (self.rot / RESERVATIONER).write_text(json.dumps(fil, ensure_ascii=False, indent=2), encoding="utf-8")

    def test_check_ar_oberoende_av_reservationsfilen(self):
        self.skriv_reservationer([{"id": "prov-k8", "vad": "en rad som inte finns i repots fil"}])
        r = kor(self.rot, "--check")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_flaggan_baddar_in_uppdragen_och_check_faller_da(self):
        self.skriv_reservationer([{"id": "prov-k8", "vad": "en rad som ska nå den publicerade sidan"}])
        r = kor(self.rot, "--reservationer")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        html = (self.rot / SIDA).read_text(encoding="utf-8")
        self.assertIn('"aktiva_byggare":["claude","codex"]', html)
        self.assertIn("prov-k8", html)
        self.assertIn("en rad som ska nå den publicerade sidan", html)
        # Deploybygget får aldrig checkas in oupptäckt.
        self.assertEqual(kor(self.rot, "--check").returncode, 1)
        kor(self.rot)

    def test_radfilerna_nar_deploybygget_och_saneras(self):
        """En fil per ny uppdragsrad (docs/zeus/reservationer/uppdrag/<id>.json): build.mjs --reservationer slår
        ihop dem efter huvudfilens rader, med samma sanering; --check förblir oberoende av dem."""
        self.skriv_reservationer([{"id": "prov-huvudfil", "vad": "rad i huvudfilen"}])
        kat = self.rot / "docs/zeus/reservationer/uppdrag"
        kat.mkdir(parents=True, exist_ok=True)
        try:
            (kat / "prov-radfil.json").write_text(json.dumps(
                {"id": "prov-radfil", "vad": "rad som egen fil", "lage": "kräver SUPABASE_SERVICE_ROLE_KEY",
                 "hemligt_falt": "syns inte"}, ensure_ascii=False), encoding="utf-8")
            self.assertEqual(kor(self.rot, "--check").returncode, 0)
            r = kor(self.rot, "--reservationer")
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            html = (self.rot / SIDA).read_text(encoding="utf-8")
            self.assertIn("rad som egen fil", html)
            self.assertLess(html.index("prov-huvudfil"), html.index("prov-radfil"), "huvudfilens rader först")
            self.assertIn("kräver [env]", html)
            self.assertNotIn("hemligt_falt", html)
            # En trasig radfil stoppar deploybygget med filens namn; --check bryr sig inte.
            (kat / "trasig.json").write_text("{ inte json", encoding="utf-8")
            r = kor(self.rot, "--reservationer")
            self.assertNotEqual(r.returncode, 0)
            self.assertIn("docs/zeus/reservationer/uppdrag/trasig.json är inte giltig JSON", r.stderr)
            (kat / "trasig.json").write_text("[]", encoding="utf-8")
            r = kor(self.rot, "--reservationer")
            self.assertIn("trasig.json är inte ett JSON-objekt", r.stderr)
            kor(self.rot)
            self.assertEqual(kor(self.rot, "--check").returncode, 0, "--check läser inte radfilerna")
        finally:
            shutil.rmtree(self.rot / "docs/zeus/reservationer", ignore_errors=True)
            kor(self.rot)

    def test_deploybygget_saneras(self):
        self.skriv_reservationer([{"id": "prov-k8-sanering",
                                   "vad": "rör docs/IMPLEMENTATION_STATUS.md",
                                   "lage": "kräver SUPABASE_SERVICE_ROLE_KEY"}])
        r = kor(self.rot, "--reservationer")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        html = (self.rot / SIDA).read_text(encoding="utf-8")
        self.assertIn("prov-k8-sanering", html)
        self.assertNotIn("docs/IMPLEMENTATION_STATUS.md", html)
        self.assertNotIn("SUPABASE_SERVICE_ROLE_KEY", html)
        self.assertIn("rör [fil]", html)
        self.assertIn("kräver [env]", html)
        kor(self.rot)


class Deploybygget_med_riktig_data(unittest.TestCase):
    """Granskningens M2: efter K8 läser test-v3-installningar.cjs, test-v3-paritet-a.cjs och
    test-v3-projektimport.cjs en sida där OF_RESERV är null, alltså noll uppdragsrader. Det
    staketet ska stå kvar någonstans, och det enda bygget som når drift är deploybygget med
    repots riktiga reservationsfil. Provet bygger det och gör samma uttömmande påståenden."""

    UT = "dist"

    @classmethod
    def setUpClass(cls):
        # Bygget sker i arbetsträdet, för det är repots riktiga reservationsfil som ska prövas.
        # Katalogen är gitignorerad och städas i tearDownClass.
        r = subprocess.run(BYGG + ["--reservationer", "--ut", cls.UT],
                           cwd=ROOT, capture_output=True, text=True, timeout=300)
        if r.returncode != 0:  # pragma: no cover
            raise AssertionError(r.stdout + r.stderr)
        cls.dist = ROOT / "sites-admin" / cls.UT
        cls.html = (cls.dist / "v3/index.html").read_text(encoding="utf-8")
        cls.html2 = (cls.dist / "index.html").read_text(encoding="utf-8")

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.dist, ignore_errors=True)

    def forbjudna(self):
        """Samma mängd som sites-admin/test-v3-projektimport.cjs räknar fram: varje sträng ur
        mingle och aurefold (mandat, las_forst, bkb_kategorier) minus undantagen."""
        undantag = {"README.md", "docs/"}
        kat = json.loads((ROOT / "contracts/rpc/zeus_projekt_importera.args.schema.json")
                         .read_text(encoding="utf-8"))
        for x in (kat.get("properties", {}).get("p", {}).get("properties", {})
                  .get("bkb_kategorier", {}).get("items", {}).get("enum", [])):
            undantag.add(x)
        filer = [json.loads((ROOT / "docs/projekt/import" / (namn + ".import.json"))
                            .read_text(encoding="utf-8")) for namn in ("mingle", "aurefold")]
        # Skydden ur BÅDA filerna först: en sträng kan vara läs-först i den ena och skyddad
        # sökväg i den andra (CLAUDE.md), och då finns den i sidan som skydd. Samma mängd som
        # SKYDD i sites-admin/test-v3-projektimport.cjs.
        for f in filer:
            undantag.update(f.get("skyddade_sokvagar", []))
        forb = []
        for f in filer:
            for t in [f.get("mandat"), *f.get("las_forst", []), *f.get("bkb_kategorier", [])]:
                if t and t not in undantag:
                    forb.append(t)
        return sorted(set(forb))

    def test_uppdragsraderna_finns_i_deploybygget(self):
        fil = json.loads((ROOT / RESERVATIONER).read_text(encoding="utf-8"))
        self.assertIn('"uppdrag":[{', self.html)
        self.assertIn(fil["uppdrag"][0]["id"], self.html)
        # Och raderna som egen fil i docs/zeus/reservationer/uppdrag/.
        for f in sorted((ROOT / "docs/zeus/reservationer/uppdrag").glob("*.json")):
            self.assertIn(json.loads(f.read_text(encoding="utf-8"))["id"], self.html)

    def test_inga_nyckelformer_i_deploybygget(self):
        # Samma mängd som RESERVATIONER_NYCKELFORMER i build.mjs och som
        # test-v3-installningar.cjs och test-v3-paritet-a.cjs kräver av v3-sidan. Bara v3 prövas:
        # den gamla sidan (index.html) bär "service_role" i kontraktens egen prosa sedan tidigare,
        # och den har ingen @reservationer() — dess bygge är byte-identiskt med main.
        for form in ("SUPABASE_SERVICE_ROLE_KEY", "SERVICE_ROLE", "service_role",
                     "sb_secret_", "infrastruktur_env"):
            self.assertTrue(form not in self.html, "nyckelformen %s finns i v3-sidan" % form)

    def test_inga_skyddade_strangar_i_deploybygget(self):
        forb = self.forbjudna()
        self.assertGreater(len(forb), 5, "undantagen ska inte äta upp hela listan")
        for t in forb:
            self.assertTrue(t not in self.html, "skyddad sträng i deploybygget: " + t)
            # Samma andra form som test-v3-projektimport.cjs prövar: reservationerPublic()
            # JSON-kodar texten och skriver dessutom om "<" till \u003c, så ett citattecken,
            # ett snedstreck eller ett "<" i en framtida importfil ska inte glida förbi.
            eskapad = json.dumps(t, ensure_ascii=False)[1:-1].replace("<", "\\u003c")
            self.assertTrue(eskapad not in self.html,
                            "skyddad sträng (eskapad) i deploybygget: " + t)

    def test_deployens_filyta_ar_den_som_serverades_fore_k8(self):
        """Granskningens M1: med outputDirectory "." hade vercel.json och README.md börjat
        publiceras — den nollkonfigurerade statiska deployen hoppade över dem (404)."""
        self.assertFalse((self.dist / "vercel.json").exists())
        self.assertFalse((self.dist / "README.md").exists())
        self.assertFalse((self.dist / "api").exists(), "Funktionskod får inte publiceras som statiska filer")
        # Granskningens N11: .gitignore hör till samma klass, och filen fanns inte före K8.
        self.assertFalse((self.dist / ".gitignore").exists())
        for kvar in ("KEYS_CONTRACT.md", "version.json", "src/layout.html", "v3/index.html",
                     "index.html", "dashboard-contracts.js"):
            self.assertTrue((self.dist / kvar).exists(), kvar)
        # UTE_UR_DEPLOY ur build.mjs, plus utkatalogen själv: en utvecklares egen
        # sites-admin/node_modules/ ska inte göra provet falskt rött.
        utanfor = {self.UT, "vercel.json", "README.md", ".gitignore", "node_modules", ".vercel", "api"}
        i_repot = {rel.as_posix()
                   for rel in (p.relative_to(ROOT / "sites-admin")
                               for p in (ROOT / "sites-admin").rglob("*") if p.is_file())
                   if not (set(rel.parts) & utanfor)}
        i_dist = {p.relative_to(self.dist).as_posix() for p in self.dist.rglob("*") if p.is_file()}
        self.assertEqual(i_repot - i_dist, set(), "filer som serverades före K8 saknas i deployen")
        self.assertEqual(i_dist - i_repot, set(), "deployen bär filer som inte serverades före K8")
        self.assertGreater(len(i_dist), 200)


class Saneringen(unittest.TestCase):
    """Granskningens L1: scrubReservationerText sanerade bara strängar. kedjesteg är det enda
    fält som scripts/reservationer.py inte typkräver, och före K8 hade den incheckade sidan
    fällt en förbjuden sträng där i CI."""

    def test_falt_som_inte_ar_strang_saneras_ocksa(self):
        with tempfile.TemporaryDirectory() as katalog:
            rot = Path(katalog) / "repo"
            for d in ("sites-admin", "contracts", "docs/projekt/import"):
                shutil.copytree(ROOT / d, rot / d)
            (rot / "docs/zeus").mkdir(parents=True)
            shutil.copy2(ROOT / BYGGPLAN, rot / BYGGPLAN)
            fil = json.loads((ROOT / RESERVATIONER).read_text(encoding="utf-8"))
            fil["uppdrag"] = [{"id": "prov-l1", "vad": "ok",
                               "kedjesteg": ["docs/IMPLEMENTATION_STATUS.md",
                                             {"x": "SUPABASE_SERVICE_ROLE_KEY"}]}]
            (rot / RESERVATIONER).write_text(json.dumps(fil, ensure_ascii=False), encoding="utf-8")
            r = kor(rot, "--reservationer")
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            html = (rot / SIDA).read_text(encoding="utf-8")
            self.assertIn("prov-l1", html)
            self.assertTrue("docs/IMPLEMENTATION_STATUS.md" not in html, "sökvägen sanerades inte")
            self.assertTrue("SUPABASE_SERVICE_ROLE_KEY" not in html, "nyckelformen sanerades inte")
            self.assertIn("[fil]", html)
            self.assertIn("[env]", html)


class Deploykonfigurationen(unittest.TestCase):
    def test_vercel_bygger_sidan_med_uppdragsraderna(self):
        conf = json.loads((ROOT / "sites-admin/vercel.json").read_text(encoding="utf-8"))
        self.assertEqual(conf["buildCommand"], "node build.mjs --reservationer --ut dist")
        self.assertEqual(conf["outputDirectory"], "dist")
        self.assertEqual(conf["ignoreCommand"], "sh ignore-build.sh")
        self.assertIn(RESERVATIONER, (ROOT / "sites-admin/ignore-build.sh").read_text(encoding="utf-8"))

    def test_utkatalogen_ar_ignorerad_i_git(self):
        # Regeln ligger i sites-admin/.gitignore, inte i repots. En ändring av en okänd rotfil
        # kör hela databaskedjan i CI (scripts/ci_databas_behovs.py, regel 5), medan
        # sites-admin/ är ett känt område kedjan inte läser.
        self.assertIn("dist/", (ROOT / "sites-admin/.gitignore").read_text(encoding="utf-8"))
        self.assertNotIn("dist", (ROOT / ".gitignore").read_text(encoding="utf-8"))
        # En fil under katalogen, inte katalogen själv: mönstret "dist/" matchar bara en sökväg
        # som git vet är en katalog, och sites-admin/dist finns inte mellan körningarna.
        r = subprocess.run(["git", "check-ignore", "-q", "sites-admin/dist/v3/index.html"],
                           cwd=ROOT, capture_output=True, text=True, timeout=60)
        self.assertEqual(r.returncode, 0, "git ignorerar inte sites-admin/dist/")

    def test_ut_tar_bara_dist_och_rader_inget_annat(self):
        """Granskningens N1: raden efter namnkontrollen är rmSync med force. Med vilket ettledat
        namn som helst raderade `--ut src` hela sites-admin/src/ utan en varning."""
        kvar = sorted(p.name for p in (ROOT / "sites-admin/src").iterdir())
        for namn in ("src", "v3", "contracts", "..", ".", "../utanfor", "dist/sub", "dist;rm"):
            r = kor(ROOT, "--reservationer", "--ut", namn)
            self.assertEqual(r.returncode, 2, "--ut %s nekades inte: %s" % (namn, r.stdout))
        self.assertEqual(sorted(p.name for p in (ROOT / "sites-admin/src").iterdir()), kvar)
        self.assertTrue((ROOT / "sites-admin/v3/src/js/62-omradesflikar.js").exists())

    def test_funktionsvakten_i_skrivdeploy_haller_ocksa(self):
        """Granskningens N7: CLI-provet ovan går bara via kommandoraden, så en framtida
        importerande anropare skyddas bara av vakten i funktionen. Den prövas här.

        Granskningens N10: anropet går förbi CLI-vakten, så om funktionsvakten någon gång
        tas bort skriver och raderar det på riktigt. Därför en kopia, aldrig arbetsträdet:
        annars sopar sviten rent i checkouten den dag koden går sönder.
        """
        with tempfile.TemporaryDirectory() as katalog:
            rot = Path(katalog) / "repo"
            for d in ("sites-admin", "contracts", "docs/projekt/import"):
                shutil.copytree(ROOT / d, rot / d)
            (rot / "docs/zeus").mkdir(parents=True)
            shutil.copy2(ROOT / RESERVATIONER, rot / RESERVATIONER)
            kod = ("import('./sites-admin/build.mjs').then(m=>{"
                   "for (const n of ['src','v3','../utanfor']) {"
                   "try { m.skrivDeploy(n, []); console.log('SLAPPTE IGENOM ' + n); }"
                   "catch (e) { console.log('nekat ' + n); } }"
                   "console.log('DEPLOYKATALOG=' + m.DEPLOYKATALOG); })")
            r = subprocess.run(["node", "-e", kod], cwd=rot, capture_output=True, text=True,
                               timeout=120)
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            self.assertNotIn("SLAPPTE IGENOM", r.stdout)
            self.assertEqual(r.stdout.count("nekat"), 3, r.stdout)
            self.assertIn("DEPLOYKATALOG=dist", r.stdout)
            # Kopian, inte arbetsträdet: hade vakten släppt igenom hade de här varit borta.
            self.assertTrue((rot / "sites-admin/src/layout.html").exists())
            self.assertTrue((rot / "sites-admin/v3/src/js/62-omradesflikar.js").exists())
            self.assertFalse((Path(katalog) / "utanfor").exists())

    def test_ut_och_check_gar_inte_ihop(self):
        r = kor(ROOT, "--check", "--ut", "dist")
        self.assertEqual(r.returncode, 2, r.stdout + r.stderr)
        r = kor(ROOT, "--reservationer", "--ut")
        self.assertEqual(r.returncode, 2, r.stdout + r.stderr)


if __name__ == "__main__":
    unittest.main()

