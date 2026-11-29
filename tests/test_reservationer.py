"""Reservationsfilen docs/zeus/RESERVATIONER.json (planen ända till ända 2026-11-17, K1).

Körs av kontrakt.yml ("Alla Python-tester", unittest discover -s tests); ingen workflow ändras.
Proven är byggda för att inte ge falskt rött:
- på main (push, även efter squash-merge) är GITHUB_HEAD_REF tom, och PR-provet hoppas över;
- på en PR läses bara det HEAD^1..HEAD lägger till (checkout har fetch-depth: 2); kan git inte läsa intervallet
  hoppas provet över med orsak;
- driftflödets grenar (zeus-drift-godkand/) prövas bara mot att numret är reserverat alls; alla andra grenar måste
  ha en reservation med just sin gren;
- lokalt utan GITHUB_HEAD_REF hoppas PR-provet över; filproven kräver ingen git-historik.
I GitHub Actions (GITHUB_ACTIONS=true) på en PR fäller provet om git inte kan läsa HEAD^1..HEAD, så att en framtida
grund klon inte gör provet tyst grönt. Det enda jobb som kör unittest discover -s tests på pull_request (kontrakt.yml,
jobbet python) har fetch-depth: 2.
"""
import copy
import importlib.util
import io
import json
import os
import subprocess
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
_spec = importlib.util.spec_from_file_location("reservationer", REPO / "scripts" / "reservationer.py")
res = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(res)


def syntetisk():
    """En minimal giltig fil, oberoende av den riktiga."""
    return {
        "version": 1,
        "samordnare": "claude",
        "agare": ["claude", "codex"],
        "regler": "Reservera innan filen skapas.",
        "migrationer": [
            {"nummer": 332, "agare": "codex", "gren": "codex/a", "pr": 884, "syfte": "a", "status": "oppen"},
            {"nummer": 333, "agare": "claude", "gren": "claude/b", "pr": None, "syfte": "b", "status": "reserverad"},
        ],
        "omraden": {
            "claude": ["scripts/**", "tests/db/**"],
            "codex": ["cloud/**"],
            "delade": ["tests/db/selftest.sh"],
        },
        "uppdrag": [
            {"id": "x", "vad": "x", "byggare": "claude", "granskare": "codex", "lage": "x", "gren": "claude/b",
             "pr": None},
        ],
    }


class DagensFil(unittest.TestCase):
    """Positiva prov: den incheckade filen och migrationerna på grenen."""

    @classmethod
    def setUpClass(cls):
        cls.data = res.ladda()

    def test_formen_ar_giltig(self):
        self.assertEqual(res.fel_i_form(self.data), [])

    def test_varje_migration_fran_332_ar_reserverad(self):
        self.assertEqual(res.fel_mot_filer(self.data, res.nummer_pa_disk()), [])

    def test_skrivomraden_overlappar_inte(self):
        self.assertEqual(res.fel_i_omraden(self.data), [])

    def test_radfilerna_ar_utan_kallfel(self):
        """Katalogens filer heter som sina rader, och inget id eller nummer står i båda källorna."""
        data, fel = res.ladda_med_fel()
        self.assertEqual(fel, [])
        self.assertEqual(data, self.data)
        # Varje radfil finns i vyn och inte i huvudfilen (gäller vilka rader som än ligger i katalogen).
        huvud = json.loads(res.FIL.read_text(encoding="utf-8"))
        i_huvudfilen = {u["id"] for u in huvud["uppdrag"]}
        for f in sorted((res.KATALOG / "uppdrag").glob("*.json")):
            rad = json.loads(f.read_text(encoding="utf-8"))
            self.assertIn(rad, data["uppdrag"])
            self.assertNotIn(rad["id"], i_huvudfilen)
        self.assertTrue(any("docs/zeus/reservationer/uppdrag/<id>.json" in r for r in huvud["regler"]),
                        "regeln om en fil per ny rad står i huvudfilen")

    def test_samordnaren_ar_codex(self):
        self.assertEqual(self.data["samordnare"], "codex")
        self.assertEqual(sorted(self.data["agare"]), ["claude", "codex", "cursor", "kimi"])

    def test_cursor_ar_en_egen_part(self):
        """Tobias 2026-11-18: en cursor/-gren får sina egna reservationer men inte någon annans."""
        d = syntetisk()
        d["agare"].append("cursor")
        d["migrationer"].append({"nummer": 334, "agare": "cursor", "gren": "cursor/k", "pr": None, "syfte": "k",
                                 "status": "reserverad"})
        self.assertEqual(res.fel_i_form(d), [])
        self.assertEqual(res.fel_i_pr(d, "cursor/k", [334]), [])
        self.assertIn("reserverad för codex/a", " ".join(res.fel_i_pr(d, "cursor/k", [332])))
        self.assertEqual(res.part_for_gren("cursor/x"), "cursor")
        self.assertEqual(res.fel_i_pr(d, "cursor/ny", {"M": [334]}, d), [])      # ägaren rättar från en annan gren
        self.assertIn("som codex äger", " ".join(res.fel_i_pr(d, "cursor/k", {"M": [332]}, d)))

    def test_kimigren_kraver_uppdragsrad(self):
        """Tobias 2026-11-21 ("Byggare nu, egen PR-gräns"): Kimi bygger Zeus-uppdrag på kimi/-grenar, som Cursor."""
        d = syntetisk()
        self.assertEqual(res.part_for_gren("kimi/x"), "kimi")
        self.assertIn("byggare kimi", " ".join(res.fel_i_uppdragspart(d, "kimi/k")))
        d["uppdrag"].append({"id": "k", "vad": "k", "byggare": "cursor", "granskare": "claude", "lage": "k",
                             "gren": "kimi/k", "pr": None})
        self.assertTrue(res.fel_i_uppdragspart(d, "kimi/k"))                    # fel byggare räcker inte
        d["uppdrag"][-1]["byggare"] = "kimi"
        self.assertEqual(res.fel_i_uppdragspart(d, "kimi/k"), [])
        self.assertIn("reserverad för codex/a", " ".join(res.fel_i_pr(d, "kimi/k", [332])))

    def test_cursorgren_kraver_uppdragsrad(self):
        d = syntetisk()
        self.assertIn("saknar en rad", " ".join(res.fel_i_uppdragspart(d, "cursor/k")))
        d["uppdrag"].append({"id": "c", "vad": "c", "byggare": "claude", "granskare": "codex", "lage": "c",
                             "gren": "cursor/k", "pr": None})
        self.assertTrue(res.fel_i_uppdragspart(d, "cursor/k"))                  # fel byggare räcker inte
        d["uppdrag"][-1]["byggare"] = "cursor"
        self.assertEqual(res.fel_i_uppdragspart(d, "cursor/k"), [])
        self.assertEqual(res.fel_i_uppdragspart(syntetisk(), "claude/b"), [])   # gäller bara cursor/

    def test_nasta_nummer_ar_ledigt(self):
        n = res.nasta_nummer(self.data, res.nummer_pa_disk())
        self.assertNotIn(n, {r["nummer"] for r in self.data["migrationer"]})
        self.assertGreater(n, max(res.nummer_pa_disk()))

    def test_migrationsfilernas_namn_godtas_av_driftflodet(self):
        self.assertEqual(res.fel_i_filnamn(res.migrationsfiler_pa_disk()), [])

    def test_pr_provet(self):
        gren = os.environ.get("GITHUB_HEAD_REF", "").strip()
        fel, hoppa = res.pr_prov(REPO, self.data, gren, os.environ.get("GITHUB_ACTIONS") == "true")
        if hoppa:
            self.skipTest(hoppa)
        self.assertEqual(fel, [])


class Negativa(unittest.TestCase):
    """Negativa prov med syntetiska data: varje regel nekar det den ska neka."""

    def test_syntetisk_ar_godkand(self):
        d = syntetisk()
        self.assertEqual(res.fel_i_form(d), [])
        self.assertEqual(res.fel_mot_filer(d, [331, 332, 333]), [])
        self.assertEqual(res.fel_i_omraden(d), [])

    def test_oreserverat_nummer_nekas(self):
        fel = res.fel_mot_filer(syntetisk(), [331, 332, 333, 334])
        self.assertEqual(len(fel), 1)
        self.assertIn("migration 334", fel[0])
        self.assertIn("inte reserverad", fel[0])

    def test_aldre_nummer_an_332_kravs_inte(self):
        self.assertEqual(res.fel_mot_filer(syntetisk(), [100, 286, 331]), [])

    def test_fil_for_struket_nummer_nekas(self):
        d = syntetisk()
        d["migrationer"][1]["status"] = "struken"
        self.assertIn("struket", " ".join(res.fel_mot_filer(d, [333])))

    def test_dubbla_nummer_nekas(self):
        d = syntetisk()
        d["migrationer"].append(dict(d["migrationer"][0], gren="claude/c", agare="claude"))
        self.assertIn("migration 332: numret är reserverat två gånger", res.fel_i_form(d))

    def test_okand_agare_status_och_falt_nekas(self):
        d = syntetisk()
        d["migrationer"][0]["agare"] = "kimi"
        d["migrationer"][1]["status"] = "klar"
        del d["migrationer"][1]["syfte"]
        d["migrationer"].append({"nummer": 331, "agare": "claude", "gren": "claude/x", "pr": "884", "syfte": "x",
                                 "status": "oppen"})
        fel = " | ".join(res.fel_i_form(d))
        for del_ in ("okänd ägare 'kimi'", "okänd status 'klar'", "fältet syfte saknas", "gäller från 332",
                     "pr ska vara ett PR-nummer"):
            self.assertIn(del_, fel)

    def test_saknade_toppfalt_nekas(self):
        d = syntetisk()
        del d["omraden"]
        self.assertEqual(res.fel_i_form(d), ["fältet omraden saknas"])
        self.assertEqual(res.fel_i_form([]), ["filen är inte ett JSON-objekt"])

    def test_samordnaren_maste_vara_agare(self):
        d = syntetisk()
        d["samordnare"] = "zeus"
        self.assertIn("samordnaren 'zeus' finns inte bland ägarna", res.fel_i_form(d))

    def test_uppdragens_textfalt_ska_vara_strangar(self):
        for falt, varde in (("lage", 5), ("vad", True), ("gren", None), ("id", ["x"])):
            d = syntetisk()
            d["uppdrag"][0][falt] = varde
            self.assertIn(f"uppdrag[0]: {falt} ska vara en sträng", res.fel_i_form(d), falt)

    def test_mergad_eller_i_drift_utan_fil_nekas(self):
        for status in ("mergad", "i_drift"):
            d = syntetisk()
            d["migrationer"][1]["status"] = status
            fel = res.fel_mot_filer(d, [331, 332])
            self.assertEqual(len(fel), 1, fel)
            self.assertIn(f"migration 333 står som {status} men saknas", fel[0])
            self.assertEqual(res.fel_mot_filer(d, [331, 332, 333]), [])
        self.assertEqual(res.fel_mot_filer(syntetisk(), [331]), [], "reserverad och oppen kräver ingen fil")

    def test_byggaren_granskar_inte_sitt_eget(self):
        d = syntetisk()
        d["uppdrag"][0]["granskare"] = "claude"
        self.assertIn("byggaren granskar aldrig sitt eget", " ".join(res.fel_i_form(d)))

    def test_reserv_godtas_och_kontrolleras(self):
        """Kanon 2026-11-23: valfri reserv som är en känd part och inte byggaren."""
        d = syntetisk()
        d["uppdrag"][0]["reserv"] = "codex"
        self.assertEqual(res.fel_i_form(d), [])
        d["uppdrag"][0]["reserv"] = None
        self.assertEqual(res.fel_i_form(d), [])
        d["uppdrag"][0]["reserv"] = "okand"
        self.assertIn("okänd reserv", " ".join(res.fel_i_form(d)))
        d["uppdrag"][0]["reserv"] = "claude"
        self.assertIn("reserven kan inte vara byggaren", " ".join(res.fel_i_form(d)))

    def test_fel_gren_nekas(self):
        d = syntetisk()
        fel = res.fel_i_pr(d, "claude/b", [332])
        self.assertIn("reserverad för codex/a", " ".join(fel))
        self.assertEqual(res.fel_i_pr(d, "codex/a", [332]), [])

    def test_ny_migration_med_annan_partens_agare_nekas(self):
        """Fynd 3: raden för en tillagd migration ska ha grenens part som agare."""
        d = syntetisk()
        d["migrationer"].append({"nummer": 334, "agare": "codex", "gren": "claude/k", "pr": None, "syfte": "k",
                                 "status": "reserverad"})
        fel = res.fel_i_pr(d, "claude/k", [334])
        self.assertEqual(len(fel), 1)
        self.assertIn("raden har agare 'codex'", fel[0])
        d["migrationer"][-1]["agare"] = "claude"
        self.assertEqual(res.fel_i_pr(d, "claude/k", [334]), [])

    def test_samordnaren_far_reservera_at_den_andra_parten(self):
        """Fynd 3: en rad utan fil, åt codex och med codex framtida gren, går igenom från en claude-gren."""
        fore = syntetisk()
        efter = copy.deepcopy(fore)
        efter["migrationer"].append({"nummer": 334, "agare": "codex", "gren": "codex/framtid", "pr": None,
                                     "syfte": "k", "status": "reserverad"})
        self.assertEqual(res.fel_i_pr(efter, "claude/k1", [], fore), [])
        self.assertEqual(res.fel_i_andrade_rader(fore, efter, "claude/k1"), [])
        self.assertEqual(res.fel_i_pr(efter, "codex/framtid", [334], fore), [])

    def test_andrad_migration_bara_av_agarens_part(self):
        """Fynd 2: en ändrad befintlig migration nekas för den andra parten och för grenar utan part."""
        d = syntetisk()
        andr = {"A": [], "M": [333], "D": []}
        self.assertEqual(res.fel_i_pr(d, "claude/uppfoljning", andr, d), [])          # ägaren, annan gren
        self.assertIn("som claude äger", " ".join(res.fel_i_pr(d, "codex/a", andr, d)))
        for gren in ("zeus-drift-godkand/kvitto-333-run-1", "zeus/x", "kvitto-333"):
            self.assertIn("bara ägarens grenar", " ".join(res.fel_i_pr(d, gren, andr, d)), gren)
        self.assertIn("inte är reserverad", " ".join(res.fel_i_pr(d, "claude/b", {"M": [340]}, d)))
        self.assertEqual(res.fel_i_pr(d, "codex/a", {"M": [331]}, d), [])               # före 332 prövas inte

    def test_borttagen_migration_kraver_struken(self):
        """Fynd 1: en borttagen fil nekas om inte raden står som struken; namnbyte inom samma nummer är en ändring."""
        d = syntetisk()
        self.assertIn("utan att raden står som struken", " ".join(res.fel_i_pr(d, "claude/b", {"D": [333]}, d)))
        d["migrationer"][1]["status"] = "struken"
        self.assertEqual(res.fel_i_pr(d, "claude/b", {"D": [333]}, d), [])
        d = syntetisk()
        self.assertEqual(res.fel_i_pr(d, "claude/b", {"A": [333], "D": [333]}, d), [])
        self.assertTrue(res.fel_i_pr(d, "codex/a", {"A": [333], "D": [333]}, d))

    def _stryk(self, status_fore="oppen", status_efter="struken"):
        fore = syntetisk()                                   # 333 ägs av claude, gren claude/b
        fore["migrationer"][1]["status"] = status_fore
        efter = copy.deepcopy(fore)
        efter["migrationer"][1]["status"] = status_efter
        return fore, efter

    def _pr(self, fore, efter, gren, borttagna=(333,)):
        return res.fel_i_pr(efter, gren, {"D": list(borttagna)}, fore) + res.fel_i_andrade_rader(fore, efter, gren)

    def test_annan_part_stryker_och_tar_bort_nekas(self):
        """DB1: codex stryker Claudes rad och tar bort filen."""
        fore, efter = self._stryk()
        fel = " | ".join(self._pr(fore, efter, "codex/x"))
        self.assertIn("tar bort migration 333, som claude äger", fel)
        self.assertIn("stryker migration 333, som claude äger", fel)
        self.assertIn("stryker migration 333", " ".join(res.fel_i_andrade_rader(fore, efter, "codex/x")))

    def test_gren_utan_part_och_botgren_stryker_nekas(self):
        """DB1: grenar utan part, driftflödets inräknade, varken stryker eller tar bort."""
        fore, efter = self._stryk()
        for gren in ("zeus/x", "zeus-drift-godkand/kvitto-1", "fix-x"):
            self.assertIn("bara ägarens part får sätta struken",
                          " ".join(res.fel_i_andrade_rader(fore, efter, gren)), gren)
            self.assertIn("bara ägarens part får ta bort", " ".join(self._pr(fore, efter, gren)), gren)

    def test_mergad_eller_i_drift_stryks_aldrig(self):
        """DB1: inte ens ägaren stryker en mergad rad eller en i drift, eller tar bort dess fil."""
        for status in ("mergad", "i_drift"):
            fore, efter = self._stryk(status)
            self.assertIn("stryks inte", " ".join(res.fel_i_andrade_rader(fore, efter, "claude/b")), status)
            self.assertIn("tas aldrig bort", " ".join(res.fel_i_pr(efter, "claude/b", {"D": [333]}, fore)), status)

    def test_otillatna_statusbyten_nekas(self):
        """DM1: mergad/i_drift/struken går inte bakåt, så att strykspärren och engångsnumren inte kan kringgås."""
        for fran, till in (("mergad", "oppen"), ("mergad", "reserverad"), ("i_drift", "mergad"),
                           ("i_drift", "oppen"), ("struken", "reserverad"), ("struken", "oppen"),
                           ("struken", "mergad"), ("i_drift", "struken"), ("mergad", "struken")):
            fore, efter = self._stryk(fran, till)
            for gren in ("claude/b", "codex/x", "zeus/x"):
                self.assertIn(f"från {fran} till {till}", " ".join(res.fel_i_andrade_rader(fore, efter, gren)),
                              (fran, till, gren))

    def test_tillatna_statusbyten_godkanns(self):
        """DM1: reserverad och oppen fritt, framåt till mergad/i_drift av vilken part som helst, mergad till i_drift,
        oförändrad alltid. struken från reserverad/oppen av ägaren."""
        for fran, till in (("reserverad", "oppen"), ("oppen", "reserverad"), ("reserverad", "mergad"),
                           ("reserverad", "i_drift"), ("oppen", "mergad"), ("oppen", "i_drift"),
                           ("mergad", "i_drift"), ("mergad", "mergad"), ("i_drift", "i_drift"),
                           ("struken", "struken")):
            fore, efter = self._stryk(fran, till)
            for gren in ("claude/b", "codex/x"):
                self.assertEqual(res.fel_i_andrade_rader(fore, efter, gren), [], (fran, till, gren))
        for fran in ("reserverad", "oppen"):
            fore, efter = self._stryk(fran, "struken")
            self.assertEqual(res.fel_i_andrade_rader(fore, efter, "claude/b"), [], fran)

    def test_borttagen_oreserverad_migration_nekas(self):
        """DL8: en borttagen fil från 332 utan rad i basen eller i PR:en."""
        d = syntetisk()
        self.assertIn("tar bort migration 340, som inte är reserverad",
                      " ".join(res.fel_i_pr(d, "claude/b", {"D": [340]}, d)))
        self.assertEqual(res.fel_i_pr(d, "claude/b", {"D": [331]}, d), [])

    def test_agaren_tar_bort_utan_struken_nekas(self):
        fore, efter = self._stryk(status_efter="oppen")
        self.assertIn("utan att raden står som struken", " ".join(self._pr(fore, efter, "claude/b")))

    def test_agaren_stryker_egen_rad_och_tar_bort_filen(self):
        """DB1, positivt: ägaren stryker sin reserverade eller öppna rad och tar bort filen i samma PR, även från en
        annan gren med samma part. Övriga statusbyten på den andra partens rad är tillåtna."""
        for status in ("reserverad", "oppen"):
            fore, efter = self._stryk(status)
            self.assertEqual(self._pr(fore, efter, "claude/b"), [], status)
            self.assertEqual(self._pr(fore, efter, "claude/uppfoljning"), [], status)
        fore = syntetisk()                                   # 332 ägs av codex
        efter = copy.deepcopy(fore)
        efter["migrationer"][0]["status"] = "mergad"
        self.assertEqual(res.fel_i_andrade_rader(fore, efter, "claude/samordning"), [])
        fore = copy.deepcopy(efter)
        efter["migrationer"][0]["status"] = "i_drift"
        self.assertEqual(res.fel_i_andrade_rader(fore, efter, "claude/samordning"), [])

    def test_ingen_rad_i_basen_far_tas_bort_ens_egen(self):
        """Fynd 1: en gren som tar bort sin egen rad nekas; numret står kvar som struken."""
        fore = syntetisk()
        efter = copy.deepcopy(fore)
        del efter["migrationer"][1]                                                     # 333 ägs av claude
        self.assertIn("tar bort raden för migration 333", " ".join(res.fel_i_andrade_rader(fore, efter, "claude/b")))
        efter = copy.deepcopy(fore)
        efter["migrationer"][1]["status"] = "struken"
        self.assertEqual(res.fel_i_andrade_rader(fore, efter, "claude/b"), [])

    def test_namn_som_driftflodet_inte_godtar_nekas(self):
        """Fynd 5: upptäckten är bred, men namnet måste godtas av driftflödet."""
        fel = res.fel_i_filnamn(["331_Gammal-namn.sql", "332_kort_startunderlag.sql", "337_kort-start.sql",
                                 "338_x.SQL", "0339_a.sql", "340_Stor.sql"])
        self.assertEqual([f.split("'")[1] for f in fel], ["0339_a.sql", "337_kort-start.sql", "338_x.SQL",
                                                         "340_Stor.sql"])

    def test_driftnamnet_ar_driftflodets_eget(self):
        """Fynd 5: mönstret är laddat ur scripts/zeus_drift_godkand.py, inte kopierat."""
        import re
        text = (REPO / "scripts" / "zeus_drift_godkand.py").read_text(encoding="utf-8")
        m = re.search(r'^FILNAMN = re\.compile\(r"([^"]+)"\)$', text, re.M)
        self.assertIsNotNone(m)
        self.assertEqual(res.DRIFTNAMN.pattern, m.group(1))

    def test_trasigt_nummer_ger_formfel_inte_undantag(self):
        """DL5: ett nummer som är lista, dict eller bool hoppas över i radkartan och rapporteras som formfel."""
        d = syntetisk()
        for trasig in ([333], {"n": 333}, True):
            d["migrationer"].append({"nummer": trasig, "agare": "claude", "gren": "claude/x", "pr": None,
                                     "syfte": "x", "status": "reserverad"})
        self.assertEqual(res.fel_mot_filer(d, [332, 333]), [])
        self.assertEqual(res.fel_i_pr(d, "claude/b", [333], d), [])
        self.assertEqual(res.fel_i_andrade_rader(d, d, "claude/b"), [])
        self.assertIn("nummer ska vara ett heltal", " ".join(res.fel_i_form(d)))

    def test_oreserverat_nummer_i_pr_nekas_for_alla_grenar(self):
        d = syntetisk()
        for gren in ("claude/b", "codex/a", "zeus-drift-godkand/kvitto-334-run-1", "kvitto-334"):
            self.assertTrue(res.fel_i_pr(d, gren, [334]), gren)

    def test_driftflodet_provas_bara_mot_reservationen(self):
        d = syntetisk()
        self.assertEqual(res.fel_i_pr(d, "zeus-drift-godkand/kvitto-332-run-1", [332, 333]), [])

    def test_gren_utan_agentprefix_maste_ha_sin_egen_reservation(self):
        """M1b: zeus/, äldre kvittogrenar och andra namn får inte ta ett nummer som är reserverat åt en annan gren."""
        d = syntetisk()
        for gren in ("kvitto-333", "zeus/bygge-1", "fix-x", "claude-x/b"):
            fel = res.fel_i_pr(d, gren, [333])
            self.assertEqual(len(fel), 1, gren)
            self.assertIn("reserverad för claude/b", fel[0])
        d["migrationer"].append({"nummer": 334, "agare": "claude", "gren": "zeus/bygge-1", "pr": None, "syfte": "z",
                                 "status": "reserverad"})
        self.assertEqual(res.fel_i_pr(d, "zeus/bygge-1", [334]), [])

    def test_samma_nummer_tva_ganger_pa_disk_nekas(self):
        """M1a: två filer med samma nummer från 332 fälls, även när numret är reserverat."""
        fel = res.fel_mot_filer(syntetisk(), [331, 331, 332, 333, 333])
        self.assertEqual(fel, ["migration 333 finns 2 gånger i supabase/migrations/ (ett nummer, en fil)"])

    def test_filnamnsmonstret_ar_lika_brett_som_supabase(self):
        """L4: bindestreck, å/ä/ö, mellanslag och .SQL räknas som migrationer."""
        for namn, n in (("337_kort-start.sql", 337), ("337_x.SQL", 337), ("338_städning av ö.sql", 338),
                        ("0339_a.sql", 339), ("332_kort_startunderlag.sql", 332)):
            self.assertEqual(res.migrationsnummer(namn), n, namn)
        for namn in ("README.md", "STATUS.json", "337.sql", "x_337.sql", "337_a.sql.bak"):
            self.assertIsNone(res.migrationsnummer(namn), namn)

    def test_andras_rader_far_inte_byta_agare_eller_gren(self):
        """L5: jämför basens fil med PR:ens. Egna rader och status, pr och syfte på andras rader får ändras."""
        fore = syntetisk()
        efter = copy.deepcopy(fore)
        efter["migrationer"][0]["gren"] = "claude/b"          # 332 ägs av codex
        fel = res.fel_i_andrade_rader(fore, efter, "claude/b")
        self.assertEqual(len(fel), 1)
        self.assertIn("ändrar gren på migration 332, som codex äger", fel[0])
        efter = copy.deepcopy(fore)
        efter["migrationer"][1]["agare"] = "codex"           # 333 ägs av claude
        self.assertIn("ändrar agare på migration 333", " ".join(res.fel_i_andrade_rader(fore, efter, "codex/a")))
        efter = copy.deepcopy(fore)
        del efter["migrationer"][0]
        self.assertIn("tar bort raden för migration 332", " ".join(res.fel_i_andrade_rader(fore, efter, "claude/b")))
        # Gren utan agentprefix äger inga rader.
        efter = copy.deepcopy(fore)
        efter["migrationer"][1]["gren"] = "zeus/x"
        self.assertTrue(res.fel_i_andrade_rader(fore, efter, "zeus/x"))
        # Tillåtet: status, pr och syfte på andras rader, allt på egna rader, och en fil som inte fanns i basen.
        efter = copy.deepcopy(fore)
        efter["migrationer"][0].update(status="mergad", pr=900, syfte="ny text")
        efter["migrationer"][1].update(gren="claude/c")
        self.assertEqual(res.fel_i_andrade_rader(fore, efter, "claude/c"), [])
        self.assertEqual(res.fel_i_andrade_rader(None, efter, "codex/a"), [])

    def test_pr_utan_migrationer_och_aldre_nummer_godkanns(self):
        self.assertEqual(res.fel_i_pr(syntetisk(), "claude/b", []), [])
        self.assertEqual(res.fel_i_pr(syntetisk(), "claude/b", [331]), [])

    def test_overlappande_omraden_nekas(self):
        d = syntetisk()
        d["omraden"]["codex"].append("tests/db/kort_*.sh")
        fel = res.fel_i_omraden(d)
        self.assertEqual(len(fel), 1)
        self.assertIn("'tests/db/**'", fel[0])
        self.assertIn("'tests/db/kort_*.sh'", fel[0])

    def test_delade_ar_exakta_sokvagar_utan_dubbletter(self):
        """Fynd 4: en jokerpost under delade och en ordagrann dubblett hos en ägare fälls."""
        d = syntetisk()
        d["omraden"]["delade"].append("cloud/**")
        self.assertIn("exakt filsökväg utan jokertecken", " ".join(res.fel_i_form(d)))
        d = syntetisk()
        d["omraden"]["claude"].append("tests/db/selftest.sh")
        self.assertIn("står också ordagrant under claude", " ".join(res.fel_i_form(d)))
        self.assertEqual(res.fel_i_form(syntetisk()), [])

    def test_vem_skriver_har_ett_svar(self):
        """Fynd 4: delade går före ägarmönstren."""
        d = res.ladda()
        for sokvag in ("tests/db/selftest.sh", "supabase/migrations/STATUS.json"):
            self.assertEqual(res.vem_skriver(d, sokvag), "delade", sokvag)
        self.assertEqual(res.vem_skriver(d, "tests/db/l_stadning_333.sh"), "claude")
        self.assertEqual(res.vem_skriver(d, "docs/zeus/AGARBESLUT.md"), "claude")
        self.assertEqual(res.vem_skriver(d, "cloud/sjalvbygge.py"), "codex")
        self.assertEqual(res.vem_skriver(d, "README.md"), "ingen")
        self.assertEqual(res.vem_skriver(syntetisk(), "tests/db/selftest.sh"), "delade")

    def test_monsteroverlapp(self):
        ja = [("cloud/**", "cloud/a.py"), ("cloud/**", "**"), ("a/*.py", "a/b*"), ("tests/db/**", "tests/*/x.sh"),
              ("docs/reviews/MIGRATION-*-DRIFT-*.md", "docs/reviews/MIGRATION-332-*"), ("x", "x")]
        nej = [("cloud/**", "cloudx/a"), ("cloud/**", "cloud"), ("a/*.py", "a/b/c.py"), ("scripts/**", "tests/**"),
               ("tests/test_baslinje_*.py", "tests/db/**"), ("a/*", "a/b/*"), ("x", "y")]
        for a, b in ja:
            self.assertTrue(res.monster_overlappar(a, b), (a, b))
            self.assertTrue(res.monster_overlappar(b, a), (b, a))
        for a, b in nej:
            self.assertFalse(res.monster_overlappar(a, b), (a, b))
            self.assertFalse(res.monster_overlappar(b, a), (b, a))

    def test_nasta_nummer_aterbrukar_inte_strukna(self):
        d = syntetisk()
        d["migrationer"].append({"nummer": 340, "agare": "claude", "gren": "claude/z", "pr": None, "syfte": "z",
                                 "status": "struken"})
        self.assertEqual(res.nasta_nummer(d, [331, 332]), 341)
        self.assertEqual(res.nasta_nummer({"migrationer": []}, [331]), 332)

    def test_dagens_fil_med_en_extra_oreserverad_migration_nekas(self):
        d = copy.deepcopy(res.ladda())
        n = res.nasta_nummer(d, res.nummer_pa_disk())
        self.assertTrue(res.fel_mot_filer(d, res.nummer_pa_disk() + [n]))


def kh_radfil_monster():
    spec = importlib.util.spec_from_file_location("kodhandelser_for_reservationer",
                                                  REPO / "scripts" / "kodhandelser.py")
    modul = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(modul)
    return modul.RADFIL.pattern


RAD_334 = {"nummer": 334, "agare": "claude", "gren": "claude/c", "pr": None, "syfte": "c", "status": "reserverad"}
UPPDRAG_NY = {"id": "ny", "vad": "ny", "byggare": "claude", "granskare": "codex", "lage": "x", "gren": "claude/c",
              "pr": None}


class EnFilPerRad(unittest.TestCase):
    """Nya rader som egen fil i docs/zeus/reservationer/ (Tobias 2026-11-29), med syntetiska kataloger."""

    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.zeus = Path(self._tmp.name) / "docs" / "zeus"
        self.kat = self.zeus / "reservationer"
        (self.kat / "uppdrag").mkdir(parents=True)
        (self.kat / "migrationer").mkdir()
        self.huvud = self.zeus / "RESERVATIONER.json"
        self.huvud.write_text(json.dumps(syntetisk(), ensure_ascii=False), encoding="utf-8")

    def tearDown(self):
        self._tmp.cleanup()

    def skriv(self, lista, namn, rad):
        (self.kat / lista / f"{namn}.json").write_text(json.dumps(rad, ensure_ascii=False), encoding="utf-8")

    def test_utan_katalog_ar_vyn_huvudfilen(self):
        (self.kat / "uppdrag").rmdir()
        (self.kat / "migrationer").rmdir()
        self.assertEqual(res.ladda_med_fel(self.huvud), (syntetisk(), []))

    def test_sammanslagning(self):
        self.skriv("uppdrag", "ny", UPPDRAG_NY)
        self.skriv("migrationer", "334", RAD_334)
        self.skriv("migrationer", "1000", {**RAD_334, "nummer": 1000})
        data, fel = res.ladda_med_fel(self.huvud)
        self.assertEqual(fel, [])
        self.assertEqual([u["id"] for u in data["uppdrag"]], ["x", "ny"])
        self.assertEqual([r["nummer"] for r in data["migrationer"]], [332, 333, 334, 1000], "nummerordning")
        self.assertEqual(res.fel_i_form(data), [])
        self.assertEqual(res.fel_mot_filer(data, [332, 333]), [])
        self.assertEqual(res.ladda(self.huvud), data)
        self.assertEqual(json.loads(self.huvud.read_text(encoding="utf-8")), syntetisk(), "huvudfilen ändras inte")

    def test_dubblett_mellan_kallorna_ar_fel(self):
        self.skriv("uppdrag", "x", {**UPPDRAG_NY, "id": "x"})
        self.skriv("migrationer", "333", {**RAD_334, "nummer": 333})
        data, fel = res.ladda_med_fel(self.huvud)
        text = " ".join(fel)
        self.assertIn("uppdrag: id x finns både i docs/zeus/RESERVATIONER.json och i", text)
        self.assertIn("migrationer: nummer 333 finns både i", text)
        # Formprovet ser också dubbletterna i den sammanslagna vyn.
        self.assertTrue(any("två gånger" in f for f in res.fel_i_form(data)))

    def test_filnamnet_ska_vara_radens_id_eller_nummer(self):
        self.skriv("uppdrag", "fel-namn", UPPDRAG_NY)
        self.skriv("migrationer", "335", RAD_334)
        self.skriv("migrationer", "0334", RAD_334)
        _, fel = res.ladda_med_fel(self.huvud)
        text = " ".join(fel)
        self.assertIn("uppdrag/fel-namn.json: filnamnet ska vara radens id ('ny'.json)", text)
        self.assertIn("migrationer/335.json: filnamnet ska vara radens nummer ('334'.json)", text)
        self.assertIn("migrationer/0334.json", text)

    def test_okanda_och_trasiga_filer_ar_fel(self):
        (self.kat / "uppdrag" / "ny.json").write_text("{ inte json", encoding="utf-8")
        (self.kat / "uppdrag" / "lista.json").write_text("[]", encoding="utf-8")
        (self.kat / "README.md").write_text("x", encoding="utf-8")
        (self.kat / "uppdrag" / "ny.txt").write_text("{}", encoding="utf-8")
        (self.kat / "ovrigt").mkdir()
        (self.kat / "ovrigt" / "a.json").write_text("{}", encoding="utf-8")
        data, fel = res.ladda_med_fel(self.huvud)
        text = " ".join(fel)
        for namn in ("uppdrag/ny.json: filen är inte ett JSON-objekt", "uppdrag/lista.json: filen är inte",
                     "reservationer/README.md: bara", "uppdrag/ny.txt: bara", "ovrigt/a.json: bara"):
            self.assertIn(namn, text)
        self.assertEqual(data, syntetisk(), "trasiga filer slås inte ihop")

    def test_symlankad_fil_och_katalog_ar_kallfel(self):
        """Granskningen av #1170: is_file() följer en länk, så en länkad fil eller katalog hade godtagits här men
        lagrats som länk i git. Ingen av dem följs."""
        utanfor = Path(self._tmp.name) / "utanfor"
        utanfor.mkdir()
        (utanfor / "ny.json").write_text(json.dumps(UPPDRAG_NY), encoding="utf-8")
        (self.kat / "uppdrag" / "ny.json").symlink_to(utanfor / "ny.json")
        (self.kat / "uppdrag" / "lankad").symlink_to(utanfor, target_is_directory=True)
        data, fel = res.ladda_med_fel(self.huvud)
        text = " ".join(fel)
        self.assertIn("uppdrag/ny.json: en symbolisk länk är ingen radfil", text)
        self.assertIn("uppdrag/lankad: en symbolisk länk är ingen radfil", text)
        self.assertEqual(data, syntetisk(), "länkarna följs inte")
        # Hela katalogen som länk.
        (self.kat / "uppdrag" / "ny.json").unlink()
        (self.kat / "uppdrag" / "lankad").unlink()
        kat2 = Path(self._tmp.name) / "annan"
        self.kat.rename(kat2)
        self.kat.symlink_to(kat2, target_is_directory=True)
        _, fel = res.ladda_med_fel(self.huvud)
        self.assertIn("katalogen är en symbolisk länk", " ".join(fel))

    def test_filnamnet_far_bara_ha_sakra_tecken(self):
        """Samma mönster som RADFIL i scripts/kodhandelser.py, så att ingen läsare tyst hoppar över filen."""
        self.skriv("uppdrag", "a b", {**UPPDRAG_NY, "id": "a b"})
        self.skriv("uppdrag", "åtgärd", {**UPPDRAG_NY, "id": "åtgärd"})
        data, fel = res.ladda_med_fel(self.huvud)
        text = " ".join(fel)
        self.assertIn("uppdrag/a b.json: filnamnet får bara ha", text)
        self.assertIn("uppdrag/åtgärd.json: filnamnet får bara ha", text)
        self.assertEqual(data, syntetisk())
        self.assertEqual(res.RADFILNAMN.pattern, kh_radfil_monster())
        # Varje befintligt id i huvudfilen hade kunnat bli ett giltigt filnamn.
        for u in res.ladda()["uppdrag"]:
            self.assertTrue(res.RADFILNAMN.match(u["id"] + ".json"), u["id"])

    def test_nasta_nummer_raknar_katalogen(self):
        self.assertEqual(res.nasta_nummer(res.ladda(self.huvud), [332]), 334)
        self.skriv("migrationer", "340", {**RAD_334, "nummer": 340, "status": "struken"})
        self.assertEqual(res.nasta_nummer(res.ladda(self.huvud), [332]), 341)

    def test_radfilens_migration_provas_mot_filer_och_pr(self):
        self.skriv("migrationer", "334", RAD_334)
        data = res.ladda(self.huvud)
        self.assertEqual(res.fel_i_pr(data, "claude/c", [334]), [])
        self.assertIn("reserverad för claude/c", " ".join(res.fel_i_pr(data, "codex/a", [334])))
        self.assertEqual(res.fel_mot_filer(data, [332, 333, 334]), [])

    def test_varning_for_ny_rad_i_huvudfilen(self):
        fore = syntetisk()
        efter = syntetisk()
        self.assertEqual(res.nya_rader_i_huvudfilen(fore, efter), [])
        efter["uppdrag"].append(UPPDRAG_NY)
        efter["migrationer"].append(RAD_334)
        varningar = res.nya_rader_i_huvudfilen(fore, efter)
        self.assertEqual(len(varningar), 2)
        self.assertTrue(all(v.startswith("VARNING:") for v in varningar))
        # Status på en befintlig rad i huvudfilen ändras: ingen varning.
        efter = syntetisk()
        efter["migrationer"][1]["status"] = "oppen"
        self.assertEqual(res.nya_rader_i_huvudfilen(fore, efter), [])
        self.assertEqual(len(res.nya_rader_i_huvudfilen(None, syntetisk())), 3)


def _git(rot, *args):
    env = dict(os.environ, GIT_AUTHOR_NAME="t", GIT_AUTHOR_EMAIL="t@example.invalid", GIT_COMMITTER_NAME="t",
               GIT_COMMITTER_EMAIL="t@example.invalid", GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_SYSTEM=os.devnull)
    subprocess.run(["git", "-C", str(rot), *args], check=True, capture_output=True, env=env)


class GitLasning(unittest.TestCase):
    """tillagda_migrationer mot ett tillfälligt git-repo, som kontrakt.yml ser det."""

    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.rot = Path(self._tmp.name)
        (self.rot / "supabase" / "migrations" / "strukna").mkdir(parents=True)
        _git(self.rot, "init", "-q")
        (self.rot / "supabase" / "migrations" / "331_a.sql").write_text("-- a\n")
        _git(self.rot, "add", "-A")
        _git(self.rot, "commit", "-q", "-m", "bas")

    def tearDown(self):
        self._tmp.cleanup()

    def test_utan_foralder_ger_none(self):
        self.assertIsNone(res.tillagda_migrationer(self.rot, "HEAD^1..HEAD"))

    def test_utan_git_ger_none(self):
        with tempfile.TemporaryDirectory() as tom:
            self.assertIsNone(res.tillagda_migrationer(Path(tom), "HEAD^1..HEAD"))

    def test_tillagda_och_omdopta_raknas_men_inte_andrade_och_strukna(self):
        m = self.rot / "supabase" / "migrations"
        (m / "331_a.sql").write_text("-- a ändrad\n")
        (m / "334_b.sql").write_text("-- b\n")
        (m / "STATUS.json").write_text("{}\n")
        (m / "strukna" / "335_c.sql").write_text("-- c\n")
        _git(self.rot, "add", "-A")
        _git(self.rot, "commit", "-q", "-m", "pr")
        self.assertEqual(res.tillagda_migrationer(self.rot, "HEAD^1..HEAD"), [334])
        # En omnumrering (git mv) räknas som en ny fil, inte som ett namnbyte.
        _git(self.rot, "mv", "supabase/migrations/334_b.sql", "supabase/migrations/336_b.sql")
        _git(self.rot, "commit", "-q", "-m", "omnumrering")
        self.assertEqual(res.tillagda_migrationer(self.rot, "HEAD^1..HEAD"), [336])

    def test_sokvagar_med_a_a_o_och_mellanslag_lases(self):
        """L4: utan -z citerar git sådana namn, och då missas de."""
        m = self.rot / "supabase" / "migrations"
        (m / "337_städning av ö.sql").write_text("-- x\n")
        (m / "338_kort-start.SQL").write_text("-- y\n")
        _git(self.rot, "add", "-A")
        _git(self.rot, "commit", "-q", "-m", "pr")
        self.assertEqual(res.tillagda_migrationer(self.rot, "HEAD^1..HEAD"), [337, 338])

    def _commit(self, meddelande):
        _git(self.rot, "add", "-A")
        _git(self.rot, "commit", "-q", "-m", meddelande)

    def _skriv_reservationer(self, data):
        fil = self.rot / "docs" / "zeus" / "RESERVATIONER.json"
        fil.parent.mkdir(parents=True, exist_ok=True)
        fil.write_text(json.dumps(data, ensure_ascii=False))

    def test_andrade_och_borttagna_lases(self):
        m = self.rot / "supabase" / "migrations"
        (m / "332_a.sql").write_text("-- a\n")
        (m / "333_b.sql").write_text("-- b\n")
        self._commit("bas2")
        (m / "332_a.sql").write_text("-- a ändrad\n")
        (m / "333_b.sql").unlink()
        (m / "334_c.sql").write_text("-- c\n")
        self._commit("pr")
        self.assertEqual(res.andrade_migrationer(self.rot, "HEAD^1..HEAD"), {"A": [334], "M": [332], "D": [333]})

    def test_pr_prov_faller_i_ci_utan_bas(self):
        """L3/DL1: utan förälder fäller PR-provet i CI och hoppas över utanför CI."""
        fel, hoppa = res.pr_prov(self.rot, syntetisk(), "claude/b", ci=True)
        self.assertIsNone(hoppa)
        self.assertIn("fetch-depth", " ".join(fel))
        fel, hoppa = res.pr_prov(self.rot, syntetisk(), "claude/b", ci=False)
        self.assertEqual(fel, [])
        self.assertIn("utanför CI", hoppa)
        self.assertEqual(res.pr_prov(self.rot, syntetisk(), "", ci=True)[0], [])

    def test_pr_prov_faller_i_ci_nar_basens_fil_inte_gar_att_lasa(self):
        """DL4/DL1: en oläsbar reservationsfil i basen fäller i CI; en fil som inte fanns i basen är inget fel."""
        self._skriv_reservationer(syntetisk())
        self._commit("forsta gangen")                       # basen saknar filen: inget fel
        self.assertEqual(res.pr_prov(self.rot, syntetisk(), "claude/b", ci=True), ([], None))
        (self.rot / "docs" / "zeus" / "RESERVATIONER.json").write_text("{ inte json")
        self._commit("trasig bas")
        self._skriv_reservationer(syntetisk())
        self._commit("pr")
        fel, hoppa = res.pr_prov(self.rot, syntetisk(), "claude/b", ci=True)
        self.assertIsNone(hoppa)
        self.assertIn("basens RESERVATIONER.json", " ".join(fel))

    def test_pr_prov_kor_agarregeln_och_migrationsregeln(self):
        """DL1: PR-provet är kopplat till både raderna (basen mot PR:en) och migrationsfilerna."""
        self._skriv_reservationer(syntetisk())
        self._commit("bas med fil")
        efter = syntetisk()
        efter["migrationer"][1]["gren"] = "codex/a"         # codex skriver om Claudes rad
        self._skriv_reservationer(efter)
        self._commit("pr rad")
        fel, _ = res.pr_prov(self.rot, efter, "codex/a", ci=True)
        self.assertIn("ändrar gren på migration 333", " ".join(fel))
        _git(self.rot, "reset", "-q", "--hard", "HEAD^")
        (self.rot / "supabase" / "migrations" / "333_b.sql").write_text("-- b\n")
        self._commit("pr fil")
        fel, _ = res.pr_prov(self.rot, syntetisk(), "codex/a", ci=True, miljo=self._handelse())
        self.assertIn("lägger till migration 333", " ".join(fel))
        self.assertEqual(res.pr_prov(self.rot, syntetisk(), "claude/b", ci=True, miljo=self._handelse()),
                         ([], None))

    def _handelse(self, huvud="Carneteg/Project-Zeus", bas="Carneteg/Project-Zeus", text=None):
        """En syntetisk pull_request-händelse som GitHub lägger i GITHUB_EVENT_PATH."""
        fil = Path(self._tmp.name) / f"handelse-{len(os.listdir(self._tmp.name))}.json"
        if text is None:
            text = json.dumps({"pull_request": {"head": {"repo": {"full_name": huvud}},
                                                "base": {"repo": {"full_name": bas}}}})
        fil.write_text(text, encoding="utf-8")
        return {"GITHUB_EVENT_PATH": str(fil), "GITHUB_REPOSITORY": "Carneteg/Project-Zeus"}

    def _bas_med_333(self, status="oppen"):
        d = syntetisk()
        d["migrationer"][1]["status"] = status                  # 333 ägs av claude, gren claude/b
        self._skriv_reservationer(d)
        (self.rot / "supabase" / "migrations" / "333_b.sql").write_text("-- b\n")
        self._commit("bas med 333")
        return d

    def test_fork_raknas_aldrig_som_part(self):
        """Fork med gren claude/b: lägger till, ändrar respektive stryker och tar bort. Allt rött; samma repo som förut."""
        fork = self._handelse(huvud="nagon/Project-Zeus")
        d = syntetisk()
        self._skriv_reservationer(d)
        self._commit("bas utan 333")
        (self.rot / "supabase" / "migrations" / "333_b.sql").write_text("-- b\n")
        self._commit("lägger till 333")
        fel, _ = res.pr_prov(self.rot, d, "claude/b", ci=True, miljo=fork)
        self.assertIn("fork", " ".join(fel))
        self.assertIn("lägger till migration 333; en PR utan part lägger inte till migrationer", " ".join(fel))
        self.assertEqual(res.pr_prov(self.rot, d, "claude/b", ci=True, miljo=self._handelse()), ([], None))
        # Ändrar Claudes befintliga migration.
        (self.rot / "supabase" / "migrations" / "333_b.sql").write_text("-- b ändrad\n")
        self._commit("ändrar 333")
        fel, _ = res.pr_prov(self.rot, d, "claude/b", ci=True, miljo=fork)
        self.assertIn("ändrar den befintliga migrationen 333", " ".join(fel))
        self.assertEqual(res.pr_prov(self.rot, d, "claude/b", ci=True, miljo=self._handelse()), ([], None))
        # Stryker och tar bort.
        efter = copy.deepcopy(d)
        efter["migrationer"][1]["status"] = "struken"
        self._skriv_reservationer(efter)
        (self.rot / "supabase" / "migrations" / "333_b.sql").unlink()
        self._commit("stryker 333")
        fel = " ".join(res.pr_prov(self.rot, efter, "claude/b", ci=True, miljo=fork)[0])
        self.assertIn("tar bort migration 333", fel)
        self.assertIn("stryker migration 333", fel)
        self.assertEqual(res.pr_prov(self.rot, efter, "claude/b", ci=True, miljo=self._handelse()), ([], None))

    def test_olasbar_handelse_i_ci_ar_stangt_lage(self):
        """Händelsen saknas, är trasig eller saknar fälten: ingen part, med tydligt meddelande, men bara när PR:en
        gör något som kräver part. Utanför CI läses ingen händelse."""
        d = self._bas_med_333()
        trasiga = [{"GITHUB_EVENT_PATH": str(Path(self._tmp.name) / "finns-inte.json")},
                   self._handelse(text="{ inte json"),
                   self._handelse(text=json.dumps({"pull_request": {"head": {"repo": None}}})),
                   self._handelse(text=json.dumps({"push": {}}))]
        # Bara annat än migrationer och rader: grönt.
        (self.rot / "README.md").write_text("x\n")
        self._commit("annat")
        for miljo in trasiga:
            self.assertEqual(res.pr_prov(self.rot, d, "claude/b", ci=True, miljo=miljo), ([], None))
        # Ändrar en migration: rött med orsaken.
        (self.rot / "supabase" / "migrations" / "333_b.sql").write_text("-- b ändrad\n")
        self._commit("ändrar 333")
        for miljo in trasiga:
            fel = " ".join(res.pr_prov(self.rot, d, "claude/b", ci=True, miljo=miljo)[0])
            self.assertIn("GITHUB_EVENT_PATH gick inte att läsa", fel)
        self.assertEqual(res.pr_prov(self.rot, d, "claude/b", ci=False, miljo=trasiga[0]), ([], None))

    def test_extern_orsak(self):
        self.assertIsNone(res.extern_orsak(False, {}))
        self.assertIsNone(res.extern_orsak(True, self._handelse()))
        self.assertIn("fork", res.extern_orsak(True, self._handelse(huvud="x/y")))
        self.assertIn("gick inte att läsa", res.extern_orsak(True, {}))
        # base saknas: GITHUB_REPOSITORY gäller.
        utan_bas = self._handelse(text=json.dumps({"pull_request": {"head": {"repo": {"full_name":
                                                                                       "Carneteg/Project-Zeus"}}}}))
        self.assertIsNone(res.extern_orsak(True, utan_bas))

    def test_reponamn_jamfors_utan_skiftlage(self):
        """DL10: GitHub skiljer inte på skiftläge i reponamn, så samma repo med annat skiftläge är ingen fork. En
        verklig fork med samma reponamn i annat skiftläge är fortfarande en fork."""
        self.assertIsNone(res.extern_orsak(True, self._handelse(huvud="carneteg/project-zeus")))
        self.assertIsNone(res.extern_orsak(True, self._handelse(bas="CARNETEG/PROJECT-ZEUS")))
        self.assertIn("fork", res.extern_orsak(True, self._handelse(huvud="Nagon/project-zeus")))
        utan_bas = self._handelse(text=json.dumps({"pull_request": {"head": {"repo": {"full_name":
                                                                                       "carneteg/project-zeus"}}}}))
        self.assertIsNone(res.extern_orsak(True, utan_bas))

    def _skriv_radfil(self, lista, namn, rad):
        fil = self.rot / "docs" / "zeus" / "reservationer" / lista / f"{namn}.json"
        fil.parent.mkdir(parents=True, exist_ok=True)
        fil.write_text(json.dumps(rad, ensure_ascii=False))
        return fil

    def test_basens_sammanslagna_vy_laser_radfilerna(self):
        self._skriv_reservationer(syntetisk())
        self._skriv_radfil("migrationer", "334", RAD_334)
        self._skriv_radfil("uppdrag", "ny", {**UPPDRAG_NY})
        self._commit("bas med radfiler")
        last, bas = res.reservationer_i_rev(self.rot, "HEAD")
        self.assertTrue(last)
        self.assertEqual([r["nummer"] for r in bas["migrationer"]], [332, 333, 334])
        self.assertEqual([u["id"] for u in bas["uppdrag"]], ["x", "ny"])
        self.assertEqual(bas, res.ladda(self.rot / res.RELFIL))
        # En radfil som inte är JSON i basen är ingen rad i basens vy; basen går ändå att läsa.
        (self.rot / "docs" / "zeus" / "reservationer" / "uppdrag" / "ny.json").write_text("{ inte json")
        self._commit("trasig radfil")
        last, bas = res.reservationer_i_rev(self.rot, "HEAD")
        self.assertTrue(last)
        self.assertEqual([u["id"] for u in bas["uppdrag"]], ["x"])

    def test_symlank_och_undermodul_i_basen_laser_inte_pr_provet(self):
        """Granskningen av #1170: en länk (mode 120000) eller undermodul (160000) i basens katalog är ingen rad.
        Basen går att läsa, och en PR som tar bort länken blir grön i stället för att fälla med "grund klon"."""
        self._skriv_reservationer(syntetisk())
        mal = self._skriv_radfil("uppdrag", "mal", {**UPPDRAG_NY, "id": "mal"})
        lank = mal.parent / "ny.json"
        lank.symlink_to("mal.json")
        self._commit("bas med länk")
        sha = subprocess.run(["git", "-C", str(self.rot), "rev-parse", "HEAD"], capture_output=True,
                             text=True, check=True).stdout.strip()
        _git(self.rot, "update-index", "--add", "--cacheinfo",
             f"160000,{sha},docs/zeus/reservationer/uppdrag/sub.json")
        _git(self.rot, "commit", "-q", "-m", "bas med undermodul")
        last, bas = res.reservationer_i_rev(self.rot, "HEAD")
        self.assertTrue(last)
        self.assertEqual([u["id"] for u in bas["uppdrag"]], ["x", "mal"], "länken och undermodulen är inga rader")
        # På grenen fäller --prova länken som källfel.
        _, fel = res.ladda_med_fel(self.rot / res.RELFIL)
        self.assertIn("uppdrag/ny.json: en symbolisk länk är ingen radfil", " ".join(fel))
        # En PR som tar bort länken och undermodulen är grön.
        lank.unlink()
        _git(self.rot, "rm", "-q", "--cached", "docs/zeus/reservationer/uppdrag/sub.json")
        self._commit("pr tar bort länken")
        data, fel = res.ladda_med_fel(self.rot / res.RELFIL)
        self.assertEqual(fel, [])
        self.assertEqual(res.pr_prov(self.rot, data, "claude/c", ci=True, miljo=self._handelse()), ([], None))

    def test_borttagen_radfil_ar_en_borttagen_rad(self):
        """PR-provet ser basens radfiler via git: en borttagen migrationsrad i katalogen fälls som i huvudfilen."""
        self._skriv_reservationer(syntetisk())
        fil = self._skriv_radfil("migrationer", "334", RAD_334)
        self._commit("bas med 334 som radfil")
        fil.unlink()
        self._commit("pr tar bort radfilen")
        efter = res.ladda(self.rot / res.RELFIL)
        self.assertNotIn(334, [r["nummer"] for r in efter["migrationer"]])
        fel, hoppa = res.pr_prov(self.rot, efter, "claude/c", ci=True, miljo=self._handelse())
        self.assertIsNone(hoppa)
        self.assertIn("tar bort raden för migration 334", " ".join(fel))
        # Statusreglerna gäller också radfilens rad: struken av en annan part nekas.
        self._skriv_radfil("migrationer", "334", {**RAD_334, "status": "struken"})
        self._commit("codex stryker 334")
        efter = res.ladda(self.rot / res.RELFIL)
        _git(self.rot, "reset", "-q", "--soft", "HEAD~2")  # basen är bas med 334, PR:en har struken
        self._commit("pr")
        fel, _ = res.pr_prov(self.rot, efter, "codex/a", ci=True, miljo=self._handelse())
        self.assertIn("stryker migration 334, som claude äger", " ".join(fel))
        self.assertEqual(res.pr_prov(self.rot, efter, "claude/c", ci=True, miljo=self._handelse()), ([], None))

    def test_ny_rad_i_huvudfilen_ger_varning_inte_fel(self):
        self._skriv_reservationer(syntetisk())
        self._commit("bas")
        efter = syntetisk()
        efter["uppdrag"].append({**UPPDRAG_NY})
        efter["migrationer"].append(RAD_334)
        self._skriv_reservationer(efter)
        self._commit("pr lägger raderna i huvudfilen")
        ut = io.StringIO()
        with redirect_stdout(ut):
            resultat = res.pr_prov(self.rot, efter, "claude/c", ci=True, miljo=self._handelse())
        self.assertEqual(resultat, ([], None), "en öppen PR med rad i huvudfilen fälls inte")
        text = ut.getvalue()
        self.assertIn("VARNING: uppdrag id ny", text)
        self.assertIn("docs/zeus/reservationer/uppdrag/ny.json", text)
        self.assertIn("VARNING: migrationer nummer 334", text)
        # Samma rader som egna filer: ingen varning.
        self._skriv_reservationer(syntetisk())
        self._skriv_radfil("uppdrag", "ny", {**UPPDRAG_NY})
        self._skriv_radfil("migrationer", "334", RAD_334)
        _git(self.rot, "reset", "-q", "--soft", "HEAD~1")
        self._commit("pr med radfiler")
        ut = io.StringIO()
        with redirect_stdout(ut):
            self.assertEqual(res.pr_prov(self.rot, res.ladda(self.rot / res.RELFIL), "claude/c", ci=True,
                                         miljo=self._handelse()), ([], None))
        self.assertNotIn("VARNING", ut.getvalue())

    def test_reservationsfilen_i_basen(self):
        self.assertEqual(res.reservationer_i_rev(self.rot, "HEAD^1"), (False, None))   # ingen förälder
        self.assertEqual(res.reservationer_i_rev(self.rot, "HEAD"), (True, None))       # finns inte i basen
        fil = self.rot / "docs" / "zeus" / "RESERVATIONER.json"
        fil.parent.mkdir(parents=True)
        fil.write_text('{"migrationer": []}\n')
        _git(self.rot, "add", "-A")
        _git(self.rot, "commit", "-q", "-m", "fil")
        self.assertEqual(res.reservationer_i_rev(self.rot, "HEAD"), (True, {"migrationer": []}))


if __name__ == "__main__":
    unittest.main()
