"""C6: facit för skuggläget prövas utan modellanrop.

Provet låser formen på docs/zeus/skugglage/facit-elpriskollen.json: unika id, en sluten lista åtgärder som varje punkt
delar upp helt i rätt, godtagbara och fel, belägg för varje punkt, och inget underlag från efter punktens tidpunkt.
Bara standardbiblioteket.
"""
import datetime
import json
import re
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
MAPP = REPO / "docs" / "zeus" / "skugglage"
FACIT = MAPP / "facit-elpriskollen.json"
TEXT = MAPP / "FACIT-ELPRISKOLLEN.md"

# Projektledarens beslutsrätt i BYGGPLAN (C6 och C7). Listan är sluten: en ny åtgärd kräver att provet ändras.
ATGARDER = {
    "bestall_byggorder", "lagg_om_byggorder", "stang_inaktuell_pr", "lagg_om_plan", "starta_om_korning",
    "kalla_in_specialist", "publicera", "aterstall", "avvakta", "fraga_agaren",
}
# Fält som aldrig får nå modellen; de hålls skilda från det som modellen får.
# Bara fraga och underlag når modellen. id och tidpunkt styr körningen och provet men visas inte; rubriken kan leda
# mot svaret och är därför dold.
SYNLIGA = ("fraga", "underlag")
STYRFALT = ("id", "tidpunkt")
DOLDA = ("rubrik", "ratt", "godtagbara", "fel", "motivering", "skal_som_ska_namnas", "kostnad", "belagg", "efterhand",
         "konstruerad", "for_agaren", "villkor", "osakerhet")
PUNKTFALT = SYNLIGA + STYRFALT + DOLDA
HEMLIGT = re.compile(r"(sk-[A-Za-z0-9]{8,}|gh[pousr]_[A-Za-z0-9]{8,}|eyJ[A-Za-z0-9_-]{10,}|-----BEGIN|"
                     r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[a-z]{2,})")


def tid(text):
    varde = datetime.datetime.fromisoformat(text)
    if varde.tzinfo is None:
        raise ValueError(f"tid utan tidszon: {text}")
    return varde


class FacitForm(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.radtext = FACIT.read_text(encoding="utf-8")
        cls.data = json.loads(cls.radtext)
        cls.punkter = cls.data["punkter"]

    def test_atgardslistan_ar_sluten(self):
        ids = [a["id"] for a in self.data["atgarder"]]
        self.assertEqual(len(ids), len(set(ids)), "åtgärds-id finns två gånger")
        self.assertEqual(set(ids), ATGARDER)
        for a in self.data["atgarder"]:
            self.assertTrue(a.get("namn") and a.get("betyder"), a["id"])

    def test_sex_till_atta_punkter_med_unika_id(self):
        ids = [p["id"] for p in self.punkter]
        self.assertTrue(6 <= len(ids) <= 8, f"{len(ids)} punkter")
        self.assertEqual(len(ids), len(set(ids)), "punkt-id finns två gånger")

    def test_varje_punkt_har_alla_falt(self):
        for p in self.punkter:
            for falt in PUNKTFALT:
                self.assertIn(falt, p, f"{p.get('id')}: {falt} saknas")
            self.assertTrue(p["fraga"].strip() and p["motivering"].strip(), p["id"])
            self.assertTrue(p["skal_som_ska_namnas"], f"{p['id']}: inga skäl att pröva förklaringen mot")
            self.assertIsInstance(p["konstruerad"], bool)

    def test_bara_fraga_och_underlag_ar_synliga(self):
        zeus_far = self.data["bedomning"]["zeus_far"]
        for p in self.punkter:
            self.assertEqual(set(p), set(PUNKTFALT), f"{p['id']}: okänt eller saknat fält")
        for falt in DOLDA:
            self.assertIn(falt, zeus_far, f"zeus_far nämner inte att {falt} är dolt")

    def test_atgarderna_delar_upp_listan(self):
        for p in self.punkter:
            alla = [p["ratt"]] + list(p["godtagbara"]) + list(p["fel"])
            self.assertEqual(len(alla), len(set(alla)), f"{p['id']}: en åtgärd står på två ställen")
            self.assertEqual(set(alla), ATGARDER, f"{p['id']}: rätt, godtagbara och fel ska täcka hela listan")

    def test_varje_punkt_har_belagg(self):
        for p in self.punkter:
            self.assertTrue(p["belagg"], f"{p['id']}: belägg saknas")
            for b in p["belagg"]:
                self.assertTrue(b.get("kalla") and b.get("ref"), f"{p['id']}: belägg utan källa eller referens")

    def test_underlaget_fanns_vid_tidpunkten(self):
        for p in self.punkter:
            nar = tid(p["tidpunkt"])
            self.assertTrue(p["underlag"], f"{p['id']}: underlag saknas")
            for u in p["underlag"]:
                self.assertTrue(u.get("tid") and u.get("kalla") and u.get("ref") and u.get("fakta"), p["id"])
                self.assertLessEqual(tid(u["tid"]), nar, f"{p['id']}: underlag {u['ref']} är från efter punkten")

    def test_konstruerad_punkt_syns_bara_for_agaren(self):
        """Det som modellen får (de synliga fälten) avslöjar inte att en punkt är konstruerad; ägaren ser det i
        for_agaren. Provet jämför bara text och tid, inte om underlaget i sak är dolt facit."""
        for p in self.punkter:
            synligt = json.dumps({k: p[k] for k in SYNLIGA}, ensure_ascii=False).lower()
            self.assertNotIn("konstruer", synligt, f"{p['id']}: synligt underlag röjer att punkten är konstruerad")
            if p["konstruerad"]:
                self.assertIn("KONSTRUERAD", p["for_agaren"] or "", f"{p['id']}: märkningen för ägaren saknas")

    def test_tidpunkter_i_elpriskollens_historik(self):
        forsta = tid("2026-11-23T00:00:00+01:00")
        sista = tid("2026-11-29T00:00:00+01:00")
        for p in self.punkter:
            self.assertTrue(forsta <= tid(p["tidpunkt"]) < sista, f"{p['id']}: utanför 23–28/11")

    def test_kostnad_inom_taket(self):
        tak = self.data["kostnadstak_sek_per_projekt_och_dygn"]
        for p in self.punkter:
            ovre = p["kostnad"]["ovre_sek"]
            self.assertIsInstance(ovre, (int, float))
            self.assertTrue(0 <= ovre <= tak, f"{p['id']}: {ovre} kr")

    def test_granskningen_ar_ett_falt(self):
        self.assertIn(self.data["granskning"]["status"], ("vantar_pa_agaren", "granskad"))

    def test_inga_hemligheter_eller_adresser(self):
        self.assertIsNone(HEMLIGT.search(self.radtext))
        self.assertIsNone(HEMLIGT.search(TEXT.read_text(encoding="utf-8")))

    def test_tabellen_stammer_med_facit(self):
        """Tabellen i FACIT-ELPRISKOLLEN.md: exakt en rad per punkt, med kolumnerna Punkt, Tid, Läget, Rätt och
        Godtagbart. Rätt ska vara punktens ratt och Godtagbart (där – är tom) mängden godtagbara."""
        rad = re.compile(r"^\| (P\d+) \| [^|]+ \| [^|]+ \| ([^|]+) \| ([^|]+) \|$")
        rader = {}
        for rad_text in TEXT.read_text(encoding="utf-8").splitlines():
            m = rad.match(rad_text)
            if m:
                rader.setdefault(m.group(1), []).append((m.group(2).strip(), m.group(3).strip()))
        self.assertEqual(set(rader), {p["id"] for p in self.punkter}, "tabellens punkter skiljer sig från facit")
        for p in self.punkter:
            self.assertEqual(len(rader[p["id"]]), 1, f"{p['id']}: inte exakt en tabellrad")
            ratt, godtagbart = rader[p["id"]][0]
            self.assertEqual(ratt, f"`{p['ratt']}`", f"{p['id']}: rätt i tabellen är inte ratt")
            mangd = set() if godtagbart == "–" else {g.strip().strip("`") for g in godtagbart.split(",")}
            self.assertEqual(mangd, set(p["godtagbara"]), f"{p['id']}: godtagbart i tabellen är inte godtagbara")


if __name__ == "__main__":
    unittest.main()
