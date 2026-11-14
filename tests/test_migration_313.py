"""313: tre kantfall i 308:s zeus_projektens_lage() (Qodo på #797; Tobias: "Merga nu + uppföljning")."""
import hashlib
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from scripts import zeus_drift_godkand as z  # noqa: E402

MIG = (ROOT / "supabase/migrations/313_projektlage_kantfall.sql").read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback/313_projektlage_kantfall.sql").read_text(encoding="utf-8")
M308 = (ROOT / "supabase/migrations/308_projekt_lage.sql").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/projekt_lage_313.sql").read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
SCHEMA = json.loads((ROOT / "contracts/rpc/zeus_projektens_lage.response.schema.json").read_text(encoding="utf-8"))
FORE_MD5 = "b52fc1bc9b03a778164e63a5174f84f9"


def funktion(sql, namn):
    m = re.search(r"^create or replace function %s\(.*?^end \$\$;" % re.escape(namn), sql, re.S | re.M)
    return m.group(0) if m else None


class Migration313(unittest.TestCase):
    def test_sjalvtestet_hittas(self):
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_projekt_lage_313"])

    def test_laser_bara(self):
        self.assertEqual(z.destruktiva_rader(MIG), [])
        self.assertEqual(z.transaktionskontroll(MIG), [])
        fn = funktion(MIG, "zeus_projektens_lage")
        self.assertIsNotNone(fn)
        self.assertNotRegex(fn, r"(?i)\b(insert|update|delete)\b")

    def test_bara_308s_funktion_ersatts(self):
        skapade = re.findall(r"^create or replace function (\w+)\(", MIG, re.M)
        self.assertEqual(skapade, ["zeus_projektens_lage", "zeus_selftest_projekt_lage_313"])

    def test_fore_versionen_kontrolleras(self):
        self.assertIn("Ingenting ändrat.", MIG)
        # Qodo på #810: bara 308:s källa eller exakt 313:s egen källa godtas, aldrig en kommentar i källan.
        kropp = MIG.split("create or replace function zeus_projektens_lage()", 1)[1].split("$$", 2)[1]
        self.assertIn("if v not in ('%s', '%s') then" % (FORE_MD5, hashlib.md5(kropp.encode()).hexdigest()), MIG)
        self.assertNotIn("position('313 (Qodo på #797)'", MIG.split("create or replace function zeus_projektens_lage()", 1)[0])
        self.assertIn("313 (Qodo på #797)", funktion(MIG, "zeus_projektens_lage"))

    def test_samma_signatur_rattigheter_och_search_path(self):
        fn = funktion(MIG, "zeus_projektens_lage")
        self.assertTrue(fn.startswith("create or replace function zeus_projektens_lage()\n"
                                      "returns jsonb language plpgsql stable security definer set search_path = public as $$"))
        self.assertIn("if not (public.is_admin() or zeus_request_role() in ('service_role', '')) then", fn)
        self.assertIn("revoke all on function zeus_projektens_lage() from public, anon;", MIG)
        self.assertIn("grant execute on function zeus_projektens_lage() to authenticated, service_role;", MIG)
        self.assertIn("revoke all on function zeus_selftest_projekt_lage_313() from public, anon, authenticated, service_role;", MIG)

    def test_kontraktet_och_funktionen_har_samma_nycklar(self):
        nycklar = re.findall(r"'([a-z_]+)', ", MIG.split("v := v || jsonb_build_array(jsonb_build_object(", 1)[1].split("));", 1)[0])
        self.assertEqual(sorted(nycklar), sorted(SCHEMA["items"]["required"]))

    def test_de_tre_fallen(self):
        fn = funktion(MIG, "zeus_projektens_lage")
        # 1. Förplanen (237) med öppna delar går före baslinjen; baslinjen står kvar i varför.
        self.assertIn("pl.id = zeus_projekt_fore_plan(bp.id)", fn)
        self.assertIn("elsif v_bas_text is not null and not v_fore then", fn)
        self.assertIn("v_varfor := v_bas_text || ' Planen var godkänd före baslinjen'\n"
                      "                    || case when v_vem = 'tobias' then '. ' else ' och byggs vidare. ' end || v_varfor;", fn)
        self.assertIn("if v_bas_svar and v_vem <> 'tobias' then", fn)
        # 2. Urvalets väntan, med orsak; en annan del som kan gå vidare gör fortfarande projektet aktivt.
        self.assertIn("and zeus_byggorder_vantar(o.id) then", fn)
        self.assertIn("zeus_byggorder_kallhinder(o.id)", fn)
        self.assertIn("if v_arbete is null then v_arbete := v_text; v_sedan := o.uppdaterad_at; end if;", fn)
        # 3. Ägarens valda byggare (210/226), samma villkor som dispatchern (zeus_byggorder_byggare).
        self.assertIn("zeus_byggorder_agarval(o.id)", fn)
        self.assertIn("v_byggare := zeus_byggorder_byggare(o.id);", fn)
        self.assertIn("when v_byggare is null", fn)
        # Codex på #810: samma nivåpredikat som dispatchern (280), bara anropat när det finns.
        self.assertIn("v_niva_ok := zeus_byggorder_niva_ok_280(o.id, v_byggare ->> 'leverantor', v_byggare ->> 'modell');", fn)
        self.assertIn("to_regprocedure('zeus_byggorder_niva_ok_280(uuid,text,text)') is not null", fn)
        self.assertIn("or v_stopp like 'Ägarens valda byggarmodell%'", fn)

    def test_aterstallningen_ar_308_ordagrant(self):
        self.assertEqual(funktion(ATER, "zeus_projektens_lage"), funktion(M308, "zeus_projektens_lage"))
        self.assertIn("revoke all on function zeus_projektens_lage() from public, anon;", ATER)
        self.assertIn("grant execute on function zeus_projektens_lage() to authenticated, service_role;", ATER)
        self.assertIn("<> '%s'" % FORE_MD5, ATER)
        # Codex på #810: källan kontrolleras före ersättningen.
        fore = ATER.split("execute v_gammal;", 1)[0]
        self.assertIn("if v = '%s' then" % FORE_MD5, fore)
        kropp = MIG.split("create or replace function zeus_projektens_lage()", 1)[1].split("$$", 2)[1]
        self.assertIn("if v is distinct from '%s' then" % hashlib.md5(kropp.encode()).hexdigest(), fore)
        self.assertIn("okänd källtext", fore)
        rader = [r for _, r in z.destruktiva_rader(ATER)]
        self.assertEqual(rader, ["drop function if exists zeus_selftest_projekt_lage_313();"])
        self.assertEqual(z.transaktionskontroll(ATER), [])

    def test_mutationsprov_och_kedjan(self):
        self.assertEqual(len(re.findall(r"^select pg_temp\.mutera313\(", PROV, re.M)), 10)
        self.assertIn("projekt_lage_313.sql", KEDJA)
        self.assertIn("st313:5/5", KEDJA)
        self.assertIn("supabase/rollback/313_projektlage_kantfall.sql", KEDJA)

    def test_status(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        self.assertIn("313", status["ej_i_drift"] + status["i_drift"])
        ordning = status["driftordning"]["313"]
        self.assertIn("Kräver 308", ordning)
        self.assertIn("C-listad", ordning)
        self.assertIn("Advisors väntas bli 20/0/160/1 från 20/0/160/1", ordning)
        self.assertTrue({"308", "210", "226", "237", "250", "280"} <= set(z.forutsattningar("313", MIG, status)))
        drift_ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))
        if "313" in drift_ja["migrationer"]:
            fil = (ROOT / "supabase/migrations/313_projektlage_kantfall.sql").read_bytes()
            self.assertEqual(drift_ja["migrationer"]["313"]["sql_sha256"], hashlib.sha256(fil).hexdigest())
        else:
            self.assertIn("Ej i drift; drift-ja saknas i DRIFT_JA.json.", ordning)


if __name__ == "__main__":
    unittest.main()
