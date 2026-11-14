"""312: zeus_projekt_paus_slutfor låser projektets rad före pausraden (Qodo på #802)."""
import hashlib
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from scripts import zeus_drift_godkand as z  # noqa: E402

MIG = (ROOT / "supabase/migrations/312_paus_lasordning.sql").read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback/312_paus_lasordning.sql").read_text(encoding="utf-8")
M210 = (ROOT / "supabase/migrations/210_styrkontroller.sql").read_text(encoding="utf-8")
M307 = (ROOT / "supabase/migrations/307_aterstart_aterstaller_fas.sql").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/paus_lasordning_312.sh").read_text(encoding="utf-8")
SELFTEST = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
FORE_MD5 = "803feaaccdd5060e7895ff85ea20fefc"
NY_MD5 = "dadd07a1cf6940b5ff8e4e6f5cc0f75a"
LAS_PROJEKT = "perform 1 from board_projects where id = p_projekt for no key update;"
LAS_PAUS = "select * into z from zeus_projekt_paus where project_id = p_projekt for update;"


def funktion(sql, namn):
    m = re.search(r"^create or replace function %s\(.*?^end \$\$;" % re.escape(namn), sql, re.S | re.M)
    return m.group(0) if m else None


def kropp(f):
    return f[f.index("$$") + 2:f.rindex("$$")]


def ny_version():
    m = re.search(r"\$ny312\$(.*?)\$ny312\$", MIG, re.S)
    return m.group(1) if m else None


class Migration312(unittest.TestCase):
    def test_sjalvtestet_hittas(self):
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_paus_lasordning_312"])

    def test_migreringen_ar_inte_destruktiv(self):
        self.assertEqual(z.destruktiva_rader(MIG), [])
        self.assertEqual(z.transaktionskontroll(MIG), [])

    def test_ingen_senare_migration_ersatter_funktionen(self):
        """312 utgår från 210:s version; ingen annan migration definierar om zeus_projekt_paus_slutfor."""
        filer = [p.name for p in sorted((ROOT / "supabase/migrations").glob("[0-9][0-9][0-9]_*.sql"))
                 if re.search(r"(?i)create\s+(or\s+replace\s+)?function\s+(public\.)?zeus_projekt_paus_slutfor\b",
                              p.read_text(encoding="utf-8"))]
        self.assertEqual(filer, ["210_styrkontroller.sql", "312_paus_lasordning.sql"])

    def test_fore_versionen_ar_210_och_kontrolleras(self):
        self.assertEqual(hashlib.md5(kropp(funktion(M210, "zeus_projekt_paus_slutfor")).encode()).hexdigest(), FORE_MD5)
        self.assertIn("if v <> '%s' then" % FORE_MD5, MIG)
        self.assertIn("okänd källtext (md5 %). Ingenting ändrat.", MIG)

    def test_idempotent_med_kand_ny_version(self):
        ny = ny_version()
        self.assertIsNotNone(ny)
        self.assertEqual(hashlib.md5(kropp(ny).encode()).hexdigest(), NY_MD5)
        self.assertIn("if v = '%s' then" % NY_MD5, MIG)
        self.assertIn("Ingen ändring.', v;\n    return;", MIG)
        self.assertEqual(MIG.count("execute v_ny;"), 1)

    def test_projektets_rad_lases_fore_pausraden(self):
        ny = ny_version()
        self.assertEqual(ny.count(LAS_PROJEKT), 1)
        self.assertEqual(ny.count(LAS_PAUS), 1)
        self.assertLess(ny.index(LAS_PROJEKT), ny.index(LAS_PAUS))
        gammal = funktion(M210, "zeus_projekt_paus_slutfor")
        self.assertNotIn("from board_projects where id = p_projekt for", gammal)

    def test_annars_210_ordagrant(self):
        """Bara låsraden och dess kommentar är nya; signaturen, svaret och resten av kroppen är 210:s."""
        gammal = funktion(M210, "zeus_projekt_paus_slutfor").splitlines()
        ny = [r for r in ny_version().rstrip("\n").splitlines()
              if r != "  " + LAS_PROJEKT and not r.startswith("  -- 312 (Qodo på #802)")
              and not r.startswith("  -- zeus_projekt_pausa_checkpoint och zeus_projekt_ateruppta")]
        self.assertEqual(ny, gammal)
        self.assertTrue(ny[1].startswith("returns text language plpgsql security definer set search_path = public as $$"))

    def test_andra_vagar_laser_projektet_forst(self):
        """Mönstret 312 följer: pausa (307), pausa_checkpoint och ateruppta (210) låser board_projects före pausraden."""
        for sql, namn in ((M307, "zeus_projekt_pausa"), (M210, "zeus_projekt_pausa_checkpoint"), (M210, "zeus_projekt_ateruppta")):
            f = funktion(sql, namn)
            self.assertLess(f.index("from board_projects where id = p_projekt for update"),
                            f.index("from zeus_projekt_paus where project_id = p_projekt for update"), namn)

    def test_rattigheter(self):
        self.assertIn("revoke all on function zeus_projekt_paus_slutfor(uuid) from public, anon, authenticated, service_role;", MIG)
        self.assertIn("revoke all on function zeus_selftest_paus_lasordning_312() from public, anon, authenticated, service_role;", MIG)
        self.assertNotRegex(MIG, r"(?i)\bgrant\b")
        st = funktion(MIG, "zeus_selftest_paus_lasordning_312")
        self.assertIn("language plpgsql security definer set search_path = public as $$", st)
        self.assertIn("raise exception 'zeus_selftest_rollback';", st)

    def test_aterstallningen_ar_210_ordagrant(self):
        self.assertEqual(funktion(ATER, "zeus_projekt_paus_slutfor"), funktion(M210, "zeus_projekt_paus_slutfor"))
        self.assertIn("revoke all on function zeus_projekt_paus_slutfor(uuid) from public, anon, authenticated, service_role;", ATER)
        self.assertIn("<> '%s'" % FORE_MD5, ATER)
        rader = [r for _, r in z.destruktiva_rader(ATER)]
        self.assertEqual(rader, ["drop function if exists zeus_selftest_paus_lasordning_312();"])
        self.assertEqual(z.transaktionskontroll(ATER), [])

    def test_aterstallningen_kontrollerar_fore_ersattningen(self):
        """Codex på #811: källan kontrolleras innan något ersätts. 312:s ersätts, 210:s lämnas, annat stannar."""
        self.assertIn("v_gammal text := $gammal312$\ncreate or replace function zeus_projekt_paus_slutfor(", ATER)
        self.assertEqual(ATER.count("create or replace function"), 1)
        vakt = ATER.index("if v = '%s' then" % FORE_MD5)
        okand = ATER.index("if v is distinct from '%s' then" % NY_MD5)
        ersatt = ATER.index("execute v_gammal;")
        self.assertLess(vakt, okand)
        self.assertLess(okand, ersatt)
        self.assertIn("okänd källtext (md5 %). Ingenting ändrat.", ATER)
        self.assertIn("redan 210:s version", ATER)
        self.assertLess(ersatt, ATER.index("drop function if exists zeus_selftest_paus_lasordning_312();"))
        self.assertIn("efter_ater2:803feaaccdd5060e7895ff85ea20fefc", SELFTEST)
        self.assertIn('okand312="stannade"', SELFTEST)

    def test_samtidighetsprovet_oberoende_av_locale(self):
        """Gemini på #811: felmeddelandena läses på engelska, och en yttre PGOPTIONS behålls."""
        self.assertIn("export LC_ALL=C", PROV)
        self.assertIn('PGOPTIONS="${PGOPTIONS:-} -c lc_messages=C"', PROV)
        self.assertIn('PGAPPNAME=prov312_a PGOPTIONS="$PGOPTIONS -c statement_timeout=20000"', PROV)
        self.assertIn('PGAPPNAME=prov312_b PGOPTIONS="$PGOPTIONS -c statement_timeout=20000 -c deadlock_timeout=100ms"', PROV)
        self.assertLess(PROV.index("trap 'exit 1' INT TERM"), PROV.index("trap stada EXIT"))

    def test_samtidighetsprovet(self):
        self.assertIn("zeus_projekt_pausa('%s', true)", PROV)
        self.assertIn("for update nowait", PROV)
        self.assertIn("not l.granted", PROV)
        self.assertIn("deadlock detected", PROV)
        self.assertIn('sh "$DIR/paus_lasordning_312.sh" las', SELFTEST)
        self.assertIn('sh "$DIR/paus_lasordning_312.sh" ok', SELFTEST)
        self.assertIn("st312:7/7", SELFTEST)

    def test_status(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        # 312 står i exakt en av listorna; kvittot flyttar den till i_drift.
        self.assertNotEqual("312" in status["ej_i_drift"], "312" in status["i_drift"])
        ordning = status["driftordning"]["312"]
        for text in ("Kräver 210 och 307, som är i drift", "C-listad", "Advisors väntas bli 20/0/160/1 från 20/0/160/1"):
            self.assertIn(text, ordning)
        self.assertEqual(sorted(set(z.forutsattningar("312", MIG, status))), ["210", "307"])
        ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))
        if "312" in ja["migrationer"]:
            # Ett drift-ja är bundet till filens exakta bytes.
            fil = (ROOT / "supabase/migrations/312_paus_lasordning.sql").read_bytes()
            self.assertEqual(ja["migrationer"]["312"]["sql_sha256"], hashlib.sha256(fil).hexdigest())
        else:
            self.assertIn("Ej i drift; drift-ja saknas i DRIFT_JA.json.", ordning)


if __name__ == "__main__":
    unittest.main()
