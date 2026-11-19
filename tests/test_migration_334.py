"""334: mandattillägg (K3). Statiska prov av migrationen, återställningen och listorna;
databasprovet är tests/db/mandat_tillagg_334.sh."""
import hashlib
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from scripts import zeus_drift_godkand as z  # noqa: E402

MIG_FIL = ROOT / "supabase/migrations/334_mandat_tillagg.sql"
ATER_FIL = ROOT / "supabase/rollback/334_mandat_tillagg.sql"
MIG = MIG_FIL.read_text(encoding="utf-8")
ATER = ATER_FIL.read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/mandat_tillagg_334.sh").read_text(encoding="utf-8")

MD5_TILLATER_073 = "247292fd253b5a30caa72033d2a55659"
MD5_TILLATER_334 = "0f43f497cf11adbd699c7eb7c62714d0"


class Migration334(unittest.TestCase):
    def test_sjalvtestet_hittas(self):
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_mandat_tillagg_334"])

    def test_md5_i_kalla_och_efter(self):
        self.assertIn("'%s'" % MD5_TILLATER_073, MIG)
        self.assertIn("'%s'" % MD5_TILLATER_334, MIG)
        self.assertIn("'%s'" % MD5_TILLATER_073, ATER)
        self.assertIn("'%s'" % MD5_TILLATER_334, ATER)
        self.assertIn("do $kalla334$", MIG)
        self.assertLess(MIG.index("do $kalla334$"), MIG.index("create table if not exists public.zeus_projektmandat_tillagg"))
        self.assertIn("do $efter334$", MIG)
        self.assertGreater(MIG.index("do $efter334$"), MIG.index("zeus_selftest_mandat_tillagg_334"))

    def test_mekanismen(self):
        self.assertIn("create table if not exists public.zeus_projektmandat_tillagg", MIG)
        self.assertIn("zeus_projektmandat_tillagg_lagg", MIG)
        self.assertIn("zeus_projektmandat_tillagg_guard", MIG)
        self.assertIn("or exists (select 1 from zeus_projektmandat_tillagg t", MIG)
        self.assertIn("if not public.is_admin() then", MIG)
        self.assertIn("zeus.mandat_tillagg_fn", MIG)
        self.assertIn("array_position(p_mandat, null) is not null", MIG)
        self.assertIn("array_position(mandat, null) is null", MIG)
        # Mekanism bara: ingen Mingles mandat-INSERT.
        self.assertNotRegex(MIG, r"(?i)insert into public\.zeus_projektmandat_tillagg[^;]*mingle")
        self.assertIn("inte i den här PR", MIG)

    def test_acl(self):
        self.assertIn(
            "grant execute on function public.zeus_projektmandat_tillagg_lagg(uuid, text[], text)\n  to authenticated;",
            MIG,
        )
        self.assertIn(
            "revoke all on function public.zeus_projektmandat_tillagg_lagg(uuid, text[], text)\n  from public, anon, service_role;",
            MIG,
        )
        self.assertIn("grant execute on function public.zeus_projekt_mandat_tillater(uuid, text) to authenticated, service_role;", MIG)
        self.assertIn("grant select on public.zeus_projektmandat_tillagg to authenticated, service_role;", MIG)
        self.assertIn("revoke all on function public.zeus_selftest_mandat_tillagg_334()\n  from public, anon, authenticated, service_role;", MIG)
        # Handling-only: create table har inga budgetkolumner (133 höjer budget); drop städar ev. kandidat.
        create = MIG.split("create table if not exists public.zeus_projektmandat_tillagg", 1)[1]
        create = create.split(");", 1)[0]
        self.assertNotIn("budget_", create)
        self.assertIn("drop column if exists budget_bygge_sek", MIG)

    def test_aterstallningen(self):
        self.assertIn("drop table if exists public.zeus_projektmandat_tillagg;", ATER)
        self.assertIn("drop function if exists public.zeus_selftest_mandat_tillagg_334();", ATER)
        self.assertIn("drop function if exists public.zeus_projektmandat_tillagg_lagg(uuid, text[], text);", ATER)
        self.assertIn("drop function if exists public.zeus_projektmandat_tillagg_lagg(uuid, text[], numeric, numeric, numeric, text);", ATER)
        # 073:s kropp ordagrant.
        self.assertIn(
            "select exists (select 1 from zeus_projektmandat m join board_projects p on p.id = m.project_id\n"
            "                 where m.project_id = p_projekt and p.status = 'aktiv' and p_handling = any(m.mandat))",
            ATER,
        )
        self.assertNotRegex(re.sub(r"(?m)^\s*--.*$", "", ATER), r"(?i)\b(delete from|truncate)\b")

    def test_ordningen_och_listorna(self):
        self.assertIn('sh "$DIR/mandat_tillagg_334.sh" "$DB"', KEDJA)
        self.assertIn("334_mandat_tillagg.sql", PROV)
        self.assertFalse(MIG.startswith("-- körs efter:"))
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        self.assertIn("334", status["ej_i_drift"] + status["i_drift"])
        self.assertNotEqual("334" in status["ej_i_drift"], "334" in status["i_drift"])
        self.assertIn("K3", status["driftordning"]["334"])
        self.assertIn("073", status["driftordning"]["334"])
        self.assertIn("122", status["driftordning"]["334"])

    def test_drift_ja_ar_bundet_till_filen(self):
        ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))["migrationer"]["334"]
        self.assertEqual(ja["sql_sha256"], hashlib.sha256(MIG_FIL.read_bytes()).hexdigest())
        self.assertEqual(ja["rollback_sha256"], hashlib.sha256(ATER_FIL.read_bytes()).hexdigest())
        self.assertIn("mergar och driftar dem", ja["citat"])

    def test_reservationen(self):
        r = json.loads((ROOT / "docs/zeus/RESERVATIONER.json").read_text(encoding="utf-8"))
        rad = next(m for m in r["migrationer"] if m["nummer"] == 334)
        self.assertEqual(rad["agare"], "claude")
        self.assertEqual(rad["gren"], "claude/mandat-tillagg-334")
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        if "334" in status["i_drift"]:
            self.assertEqual(rad["status"], "i_drift")
        else:
            self.assertIn(rad["status"], ("reserverad", "oppen", "mergad"))


if __name__ == "__main__":
    unittest.main()
