"""Planeraren får verkliga byggkostnader ur zeus_byggorder och regeln för när en del byggs som koda-stor.
Underlaget är en hjälp: saknas det planerar uppdraget som förut. Alla belopp här är påhittade."""
import re
import sys
import unittest
from datetime import datetime, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_repo_lasning_250 as t250  # stubbar skrivbordsmodulerna och laddar workern

import planregler as p
from cloud import repo_las

worker, agent, DB, GOAL, OMPLAN = t250.worker, t250.agent, t250.DB, t250.GOAL, t250.OMPLAN
REPO = Path(__file__).resolve().parents[1]
RUBRIK = "VERKLIGA BYGGKOSTNADER"


def rad(klass, status, kr, titel="Del"):
    return {"klass": klass, "status": status, "kostnad_sek": kr, "titel": titel}


UNDERLAG = [rad("koda-stor", "godkand", 100), rad("koda-stor", "godkand", "200.0"), rad("koda-stor", "godkand", 300),
            rad("koda-stor", "underkand", 60), rad("koda-stor", "stoppad", 30), rad("koda-stor", "bygger", 999),
            rad("koda-liten", "godkand", 10), rad("koda-liten", "godkand", 10)]


class Snittet(unittest.TestCase):
    def test_misslyckade_forsok_ingar_i_priset_per_godkand_del(self):
        self.assertEqual(p.kostnad_snitt(UNDERLAG)["koda-stor"], (230.0, 300.0, 3))

    def test_for_fa_godkanda_delar_ger_inget_snitt(self):
        self.assertNotIn("koda-liten", p.kostnad_snitt(UNDERLAG))

    def test_rokprovet_sanker_inte_snittet(self):
        prov = [rad("koda-liten", "godkand", 1, p.ROKPROV + " 2999-01-01")] * 9
        self.assertEqual(p.kostnad_snitt(UNDERLAG + prov), p.kostnad_snitt(UNDERLAG))

    def test_utan_underlag_blir_det_ingen_text(self):
        for rader in ([], [rad("koda-stor", "godkand", None)] * 5, [{}]):
            self.assertEqual(p.kostnad_block(rader), "")

    def test_texten_bar_pris_och_storleksregel(self):
        text = p.kostnad_block(UNDERLAG)
        self.assertIn("koda-stor: i snitt 230 kr per godkänd del", text)
        self.assertNotIn("koda-liten: i snitt", text)

    def test_texten_foljer_databasens_storleksregel(self):
        """zeus_byggdel_stor avgör klassen; ändras gränserna där ska texten till planeraren ändras i samma PR."""
        kallor = [f for f in sorted((REPO / "supabase/migrations").glob("*.sql"))
                  if re.search(r"create or replace function (public\.)?zeus_byggdel_stor\(", f.read_text("utf-8"), re.I)]
        sql = kallor[-1].read_text("utf-8").split("function zeus_byggdel_stor(")[1].split("$$;")[0]
        self.assertRegex(sql, r"s like '%/' or s like '%\*%'\) >= 2\)::int\) >= 2\s*$", "två mappar, två av fyra villkor")
        granser = (re.search(r"'mal', ''\)\) > (\d+)", sql), re.search(r"'klart_nar' end\), 0\) >= (\d+)", sql),
                   re.search(r"'sokvagar' end\), 0\) >= (\d+)", sql))
        mal, klart, vagar = (g.group(1) for g in granser)
        text = p.kostnad_block(UNDERLAG)
        for bit in (f"längre än {mal} tecken", f"klart_nar har minst {klart} rader", f"minst {vagar} sökvägar",
                    "om minst två av detta gäller", "minst två sökvägar är mappar eller mönster"):
            self.assertIn(bit, text)

    def test_texten_laser_databasens_tva_summor_ratt(self):
        """Byggbudgeten är fast. Förslagets kostnad avgör bara om ägaren tillfrågas (433, 498)."""
        text = p.kostnad_block(UNDERLAG)
        for fil, rad_i_malet, i_texten in (
                ("363_kritisk_planering.sql", "Byggbudget kvar: ", "'Byggbudget kvar' är en fast gräns"),
                ("498_planram_text.sql", "Summan av delarna får inte vara högre än ", "'Summan av delarna får inte vara högre än"),
                ("498_planram_text.sql", "(förslagets kostnad ", "(förslagets kostnad ...)' anger när planen går till ägaren")):
            self.assertIn(rad_i_malet, (REPO / "supabase/migrations" / fil).read_text("utf-8"))
            self.assertIn(i_texten, text)

    def test_underlaget_skrivs_aldrig_ut(self):
        """Actions-loggarna är publika; run_agent och workern skriver ut målet genom _goal_for_stdout."""
        ut = agent._goal_for_stdout("[TEXTLÄGE] [BYGGPLAN x] Planera." + p.kostnad_block(UNDERLAG) + "\n\nMer text 230")
        self.assertIn("Planera.", ut)
        for hemligt in (RUBRIK, "230", "300"):
            self.assertNotIn(hemligt, ut)
        self.assertEqual(agent._goal_for_stdout("vanligt"), "vanligt")


class Fraga:
    """Tar emot vilken frågekedja som helst, minns stegen och svarar med raderna."""
    def __init__(self, rader=None):
        self.steg, self.rader = [], rader

    def __getattr__(self, namn):
        def f(*a, **k):
            self.steg.append((namn, a, k))
            return self
        return f

    def execute(self):
        return type("R", (), {"data": self.rader})()


class DBMedOrdrar(DB):
    def table(self, name):
        return Fraga(UNDERLAG) if name == "zeus_byggorder" else super().table(name)


class Hamtningen(unittest.TestCase):
    def test_bara_en_avgransad_lasning(self):
        q = Fraga()
        self.assertEqual(p.kostnad_hamta(q, datetime(2999, 1, 31, tzinfo=timezone.utc)), [])
        self.assertEqual([s[0] for s in q.steg], ["table", "select", "gte", "order", "limit"])
        self.assertEqual(q.steg[2][1], ("created_at", "2999-01-01T00:00:00+00:00"))


class Workern(unittest.TestCase):
    setUp, tearDown, kor = (t250.Planeringen.setUp, t250.Planeringen.tearDown, t250.Planeringen.kor)

    def mal(self, db, goal=GOAL):
        sett = []
        repo_las.oppna = lambda *a: t250.FakeLasare()
        rad = self.kor(db, lambda g, **k: (sett.append(g), {"status": "completed", "summary": "```json\n{}\n```"})[1], goal)
        self.assertEqual(rad["status"], "completed")
        return sett[0]

    def test_planeraren_far_underlaget(self):
        self.assertIn(RUBRIK, self.mal(DBMedOrdrar()))
        self.assertNotIn("plankostnad_fel", [a[1] for a, _ in self.loggat])

    def test_andra_uppdrag_far_det_inte(self):
        self.assertNotIn(RUBRIK, self.mal(DBMedOrdrar(), "[TEXTLÄGE] Skriv en rapport."))

    def test_omplaneringen_far_det_inte(self):
        """250 nekar en omplanerad del som kostar mer än förut, så verkliga priser skulle bara fälla svaret."""
        self.assertIn("får inte kosta mer än förut", (REPO / "supabase/migrations/250_kallatkomst.sql").read_text("utf-8"))
        self.assertNotIn(RUBRIK, self.mal(DBMedOrdrar(), OMPLAN))

    def test_lasfel_stoppar_inte_planeringen(self):
        class Trasig(DB):
            def table(self, name):
                if name == "zeus_byggorder":
                    raise RuntimeError("nere")
                return super().table(name)
        self.assertNotIn(RUBRIK, self.mal(Trasig()))
        self.assertIn("plankostnad_fel", [a[1] for a, _ in self.loggat])


if __name__ == "__main__":
    unittest.main()
