"""BO-ZEUS-00: styrdokumenten ska ge en sann nulägesbild.

Testet fångar trasiga relativa länkar i styrdokumenten, kapaciteter utan bevis,
nivåer som påstår drift för migrationer som inte är körda, orimliga
nivåövergångar och byggordningar som saknar obligatoriska rubriker."""
import json
import re
import unittest
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import privat  # noqa: E402  affärsdokumenten ligger i Carneteg/Zeus-private (Tobias 2026-12-10)

REPO = Path(__file__).resolve().parents[1]
DOCS = REPO / "docs"
KAP_NIVAER = ["BESKRIVET", "KODAT", "TESTAT LOKALT", "I DRIFT", "VERIFIERAT I DRIFT"]
BO_NIVAER = ["EJ STARTAD", "PÅGÅR", "KOD KLAR", "TESTAD LOKALT", "I DRIFT", "VERIFIERAD I DRIFT"]
BO_RUBRIKER = ["Mål", "Omfattning", "Beroenden", "Data- och API-kontrakt", "Säkerhetsgrindar", "Tester",
               "Exitkriterier", "Rollback", "Ägaråtgärder", "Demonstrationsscenario", "Leveranskvitto",
               "Nuläge"]


def tabell(text, rubrik):
    """Raderna i den första Markdown-tabellen efter rubriken, som listor av celler."""
    del_ = text.split(rubrik, 1)[1]
    rader = []
    for rad in del_.splitlines():
        rad = rad.strip()
        if rad.startswith("|"):
            celler = [c.strip() for c in rad.strip("|").split("|")]
            if not all(set(c) <= set("-: ") for c in celler):
                rader.append(celler)
        elif rader:
            break
    return rader[1:]  # utan rubrikraden


def lankar(fil):
    text = fil.read_text(encoding="utf-8")
    text = re.sub(r"```.*?```", "", text, flags=re.S)
    for mal in re.findall(r"\]\(([^)\s]+)\)", text):
        if re.match(r"^[a-z]+:", mal) or mal.startswith("#"):
            continue
        yield mal.split("#", 1)[0]


def trasiga_lankar(filer):
    fel = []
    for fil in filer:
        for mal in lankar(fil):
            if mal and not (fil.parent / mal).resolve().exists():
                fel.append(f"{fil.relative_to(REPO)} -> {mal}")
    return fel


def kapacitetsfel(text, i_drift):
    fel = []
    rader = tabell(text, "## Register")
    if len(rader) != 17:
        fel.append(f"registret ska ha 17 kapaciteter, har {len(rader)}")
    niva_per_nr = {}
    for nr, namn, galler, niva, bevis, datum, blockerare in rader:
        if niva not in KAP_NIVAER:
            fel.append(f"{namn}: okänd nivå {niva!r}")
            continue
        niva_per_nr[nr] = niva
        if not re.fullmatch(r"\d{4}-\d{2}-\d{2}", datum):
            fel.append(f"{namn}: senast kontrollerad saknar datum")
        if not blockerare or not galler:
            fel.append(f"{namn}: blockerare och vad nivån gäller måste stå")
        refs = re.findall(r"`([^`]+)`", bevis)
        if not refs:
            fel.append(f"{namn}: inget bevis")
        for ref in refs:
            if ref.startswith("mig:"):
                nummer = ref[4:]
                if not list((REPO / "supabase" / "migrations").glob(nummer + "_*.sql")):
                    fel.append(f"{namn}: migration {nummer} finns inte")
                if KAP_NIVAER.index(niva) >= KAP_NIVAER.index("I DRIFT") and nummer not in i_drift:
                    fel.append(f"{namn}: {niva} men migration {nummer} är inte i drift")
            elif ref.startswith("privat:"):
                # Prövas där det privata repot finns (zeus-privat-prov); i Kontrakt räcker att formen stämmer.
                if privat.tillganglig() and not (privat.rot() / ref[len("privat:"):]).exists():
                    fel.append(f"{namn}: bevisfilen {ref} finns inte i {privat.REPO}")
            elif not (REPO / ref).exists():
                fel.append(f"{namn}: bevisfilen {ref} finns inte")
        if niva == "VERIFIERAT I DRIFT" and "Verifierat:" not in bevis:
            fel.append(f"{namn}: verifierat i drift kräver 'Verifierat:' med dokumenterat resultat")
    senast = {}
    for datum, nr, fran, till, motivering in tabell(text, "## Ändringslogg"):
        if till not in KAP_NIVAER or (fran != "–" and fran not in KAP_NIVAER):
            fel.append(f"logg {nr}: okänd nivå")
            continue
        if fran == "–":
            if nr in senast:
                fel.append(f"logg {nr}: registrerad två gånger")
        else:
            if senast.get(nr) != fran:
                fel.append(f"logg {nr}: övergången börjar på {fran} men nivån var {senast.get(nr)}")
            steg = KAP_NIVAER.index(till) - KAP_NIVAER.index(fran)
            if steg > 1:
                fel.append(f"logg {nr}: {fran} till {till} hoppar över en nivå")
            if steg <= 0 and not motivering.startswith("Nedgradering:"):
                fel.append(f"logg {nr}: nedgradering utan motivering")
        senast[nr] = till
    for nr, niva in niva_per_nr.items():
        if senast.get(nr) != niva:
            fel.append(f"kapacitet {nr}: nivån {niva} stämmer inte med loggen ({senast.get(nr)})")
    return fel


def indexfel(text, mapp):
    fel = []
    rader = tabell(text, "## Status")
    status = {r[0]: r[2] for r in rader}
    if sorted(status) != [f"BO-ZEUS-0{i}" for i in range(9)]:
        fel.append("indexet ska ha BO-ZEUS-00 till BO-ZEUS-08")
    for rad in rader:
        bo, _, niva, beroenden = rad[0], rad[1], rad[2], rad[3]
        if niva not in BO_NIVAER:
            fel.append(f"{bo}: okänd status {niva!r} (aldrig 'klar' utan nivå)")
            continue
        if BO_NIVAER.index(niva) >= BO_NIVAER.index("I DRIFT"):
            for dep in re.findall(r"BO-ZEUS-\d\d", beroenden):
                if status.get(dep) != "VERIFIERAD I DRIFT":
                    fel.append(f"{bo}: {niva} men beroendet {dep} är inte verifierat i drift")
        fil = mapp / f"{bo}.md"
        if not fil.exists():
            fel.append(f"{bo}: byggordningen saknas")
            continue
        bo_text = fil.read_text(encoding="utf-8")
        for rubrik in BO_RUBRIKER:
            if not re.search(r"^## " + re.escape(rubrik), bo_text, flags=re.M):
                fel.append(f"{bo}: rubriken {rubrik} saknas")
        m = re.search(r"\*\*Status:\*\* ([A-ZÅÄÖ ]+)\.", bo_text)
        if not m or m.group(1).strip() != niva:
            fel.append(f"{bo}: statusraden stämmer inte med indexet ({niva})")
    return fel


class Styrdokument(unittest.TestCase):
    def setUp(self):
        self.i_drift = set(json.loads((REPO / "supabase" / "migrations" / "STATUS.json")
                                      .read_text(encoding="utf-8"))["i_drift"])
        self.kap = (DOCS / "KAPACITETSREGISTER.md").read_text(encoding="utf-8")
        self.index = (DOCS / "build-orders" / "INDEX.md").read_text(encoding="utf-8")

    def test_governing_documents_have_no_broken_relative_links(self):
        filer = [REPO / "README.md", REPO / "cloud" / "README.md", *DOCS.glob("*.md"),
                 *(DOCS / "build-orders").glob("*.md")]
        self.assertEqual(trasiga_lankar(filer), [])

    def test_the_readme_points_to_existing_status_sources(self):
        readme = (REPO / "README.md").read_text(encoding="utf-8")
        self.assertNotIn("docs/STATUS.md", readme)
        for mal in ("docs/KAPACITETSREGISTER.md", "docs/build-orders/INDEX.md", "supabase/migrations/STATUS.json"):
            self.assertIn(mal, readme)

    def test_the_capability_register_is_consistent_with_code_and_deployment(self):
        self.assertEqual(kapacitetsfel(self.kap, self.i_drift), [])

    def test_the_build_order_index_is_consistent(self):
        self.assertEqual(indexfel(self.index, DOCS / "build-orders"), [])

    def test_outdated_instructions_are_marked_as_history(self):
        todo = (DOCS / "TODO.md").read_text(encoding="utf-8")
        self.assertIn("Historik", todo.split("##", 1)[0])
        moln = (REPO / "cloud" / "README.md").read_text(encoding="utf-8")
        self.assertIn("Gällande läge", moln.split("## ", 1)[0])

    # Testerna ovan fångar fel: samma kontroller mot avsiktligt trasiga underlag.
    def test_the_checks_catch_deliberate_errors(self):
        hopp = self.kap.replace("| 2026-10-19 | 7 | – | TESTAT LOKALT |",
                                "| 2026-10-19 | 7 | – | BESKRIVET |") + \
            "| 2026-10-20 | 7 | BESKRIVET | I DRIFT | hopp |\n"
        self.assertTrue(any("hoppar över" in f for f in kapacitetsfel(hopp, self.i_drift)))
        ej_drift = self.kap.replace("`mig:116` | 2026-10-19", "`mig:131` | 2026-10-19")
        self.assertTrue(any("inte i drift" in f for f in kapacitetsfel(ej_drift, self.i_drift)))
        utan_bevis = self.kap.replace("`privat:docs/ZEUS-UPPDRAG.md` | 2026-10-19 | Bara en typ", "– | 2026-10-19 | Bara en typ")
        self.assertTrue(any("inget bevis" in f for f in kapacitetsfel(utan_bevis, self.i_drift)))
        klar = self.index.replace("| BO-ZEUS-04 | Automatisk och återhämtningsbar molnexekvering | EJ STARTAD |",
                                  "| BO-ZEUS-04 | Automatisk och återhämtningsbar molnexekvering | klar |")
        self.assertTrue(any("aldrig 'klar'" in f for f in indexfel(klar, DOCS / "build-orders")))
        for_tidigt = self.index.replace("| BO-ZEUS-01 | Gemensam processmodell och manuellt arbete | TESTAD LOKALT |",
                                        "| BO-ZEUS-01 | Gemensam processmodell och manuellt arbete | I DRIFT |")
        self.assertTrue(any("inte verifierat i drift" in f for f in indexfel(for_tidigt, DOCS / "build-orders")))
        tmp = REPO / "docs" / "_lanktest.md"
        try:
            tmp.write_text("[saknas](finns-inte.md)", encoding="utf-8")
            self.assertEqual(len(trasiga_lankar([tmp])), 1)
        finally:
            tmp.unlink()


if __name__ == "__main__":
    unittest.main()
