"""331: en baslinje som databasgrinden (319) nekar syns som underkänd i 292:s utfallsvy, inte som klar, utan ny status
och utan felkö. Statiska prov av migrationen, återställningen och listorna; databasprovet är
tests/db/baslinje_utfall_331.sh."""
import hashlib
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(ROOT / "scripts"))
from scripts import zeus_drift_godkand as z  # noqa: E402
import isolerat_prov as ip  # noqa: E402

MIG_FIL = ROOT / "supabase/migrations/331_baslinje_nekad_utfall.sql"
ATER_FIL = ROOT / "supabase/rollback/331_baslinje_nekad_utfall.sql"
MIG = MIG_FIL.read_text(encoding="utf-8")
ATER = ATER_FIL.read_text(encoding="utf-8")
M292 = (ROOT / "supabase/migrations/292_avslutat_ar_inte_godkant.sql").read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")

MD5_VY_292 = "e90150cc3bfbec6183349899b25fe80e"     # pg_get_viewdef, läst med SELECT i drift (PG17) 2026-11-17 = PG16
MD5_KLASS_292 = "21186395ca3b9cd01f06e80f2fa52477"  # zeus_uppdrag_utfall_klass, drift 2026-11-17
MD5_SUMMA_292 = "7129598027718dfe1b7a5908a0eb767a"  # zeus_leveranser_summering, drift 2026-11-17
MD5_SJALVTEST = "a5364af4cbaaed90def864d8c6b5af64"  # prosrc för zeus_selftest_baslinje_utfall_331


def kropp(sql, namn):
    m = re.search(r"create or replace function public\.%s\(\).*? as \$\$(.*?)\$\$;" % namn, sql, re.S)
    return m.group(1)


def vyblock(sql, prefix=""):
    m = re.search(r"^create or replace view %szeus_uppdrag_utfall .*?^grant select on %szeus_uppdrag_utfall to "
                  r"authenticated, service_role;\n" % (prefix, prefix), sql, re.S | re.M)
    return m.group(0)


def kod(sql):
    return re.sub(r"'[^']*'", "''", re.sub(r"(?m)^\s*--.*$", "", sql))


class Migration331(unittest.TestCase):
    def test_kallorna_och_md5(self):
        self.assertEqual(hashlib.md5(kropp(MIG, "zeus_selftest_baslinje_utfall_331").encode("utf-8")).hexdigest(),
                         MD5_SJALVTEST)
        for d in (MD5_VY_292, MD5_KLASS_292, MD5_SUMMA_292):
            self.assertIn("'%s'" % d, MIG)
        for d in (MD5_VY_292, MD5_SUMMA_292, MD5_SJALVTEST):
            self.assertIn("'%s'" % d, ATER)
        self.assertIn("'%s'" % MD5_SJALVTEST, MIG)

    def test_kallkontroll_fore_andring(self):
        for sql, kalla in ((MIG, "do $kalla331$"), (ATER, "do $kalla331r$")):
            forsta = min(sql.index(x) for x in ("create or replace view zeus_uppdrag_utfall", "create or replace view public.zeus_uppdrag_utfall",
                                                 "create index", "drop ") if x in sql)
            self.assertLess(sql.index(kalla), forsta)
            self.assertLess(sql.index("create or replace temp view zeus_ref_331"), sql.index(kalla))

    def test_referensvyn_ar_vyn(self):
        """Källkontrollens temporära referens är exakt den vy som installeras (och återställningen jämför med samma)."""
        ref = re.search(r"create or replace temp view zeus_ref_331 as\n(.*?);\n", MIG, re.S).group(1)
        self.assertEqual(ref, re.search(r"create or replace view public\.zeus_uppdrag_utfall with \(security_invoker = true\) as\n(.*?);\n",
                                        MIG, re.S).group(1))
        self.assertEqual(ref, re.search(r"create or replace temp view zeus_ref_331 as\n(.*?);\n", ATER, re.S).group(1))

    def test_bara_ett_fjarde_bevis(self):
        vy = vyblock(MIG, r"public\.")
        self.assertIn("with (security_invoker = true)", vy)
        self.assertIn("where t.goal like '[TEXTLÄGE] [PROJEKTANALYS %' and e.task_id = t.id", vy)
        self.assertIn("and e.event_type in ('projektanalys_nekad', 'projektanalys_sparad')", vy)
        self.assertIn("order by e.created_at desc, (e.event_type = 'projektanalys_nekad') desc limit 1) b on true", vy)
        self.assertIn("case when k.kalla is null and b.event_type = 'projektanalys_nekad' then 'underkand' else k.utfall end as utfall", vy)
        self.assertIn("case when k.kalla is null and b.event_type = 'projektanalys_nekad' then 'baslinjegrind' else k.kalla end as kalla", vy)
        self.assertNotIn("'godkand'", vy, "en sparad baslinje ger inget godkännande")
        self.assertIn("revoke all on public.zeus_uppdrag_utfall from public, anon, authenticated, service_role;", vy)

    def test_inget_utanfor_uppdraget(self):
        k = kod(MIG)
        self.assertNotRegex(k, r"(?i)\b(drop|delete|truncate|alter table|create table|create trigger|grant [a-z, ]+ to (anon|public))\b")
        self.assertNotRegex(k, r"(?i)agent_tasks_status_check|zeus_projektanalys_ur_uppdrag|zeus_leveranser_summering as")
        self.assertNotRegex(k, r"(?i)\bupdate agent_tasks set status = '(failed|nekad)")
        self.assertNotIn("create or replace function public.zeus_uppdrag_utfall_klass", MIG)
        self.assertEqual(len(re.findall(r"(?im)^grant ", MIG)), 2)
        self.assertIn("grant execute on function public.zeus_selftest_baslinje_utfall_331() to service_role;", MIG)
        self.assertIn("raise exception using errcode = 'ZK331'", MIG)

    def test_aterstallningen(self):
        self.assertEqual(vyblock(ATER), vyblock(M292), "292:s vy ordagrant")
        self.assertIn("drop function if exists public.zeus_selftest_baslinje_utfall_331();", ATER)
        self.assertIn("drop index if exists public.agent_events_baslinjegrind_331;", ATER)
        self.assertNotRegex(kod(ATER), r"(?i)\b(delete|truncate)\b")

    def test_ordningen_och_listorna(self):
        self.assertNotIn("331_baslinje_nekad_utfall.sql", ip.SELFTEST_UPPSKJUTNA)
        self.assertNotIn("331_baslinje_nekad_utfall.sql", KEDJA)
        self.assertIn('sh "$DIR/baslinje_utfall_331.sh" "$DB"', KEDJA)
        self.assertFalse(MIG.startswith("-- körs efter:"))
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        # Före drift under ej_i_drift, efter kvittot under i_drift; aldrig båda listorna.
        self.assertNotEqual("331" in status["ej_i_drift"], "331" in status["i_drift"])
        self.assertEqual(sorted(z.forutsattningar("331", MIG, status)), ["237", "292", "319"])

    def test_drift_ja_ar_bundet_till_filen(self):
        ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))["migrationer"]["331"]
        self.assertEqual(ja["citat"], "kör enligt ditt förslag")
        self.assertEqual(ja["datum"], "2026-11-17")
        self.assertEqual(ja["sql_sha256"], hashlib.sha256(MIG_FIL.read_bytes()).hexdigest())

    def test_kontraktet_tar_kallan(self):
        k = json.loads((ROOT / "contracts/views/zeus_uppdrag_utfall.row.schema.json").read_text(encoding="utf-8"))
        self.assertEqual(k["properties"]["kalla"]["enum"], ["byggorder", "granskning", "forsok", "baslinjegrind", None])
        self.assertEqual(k["properties"]["utfall"]["enum"], ["godkand", "underkand", "stoppad", "ej_bedomd"])


if __name__ == "__main__":
    unittest.main()
