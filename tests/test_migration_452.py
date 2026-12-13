"""452: rolltexterna säger vad mekanismen gör (H5 i docs/zeus/HARNESS-PLAN.md).

Beteendet prövas i databasen av självtestet (zeus_selftest_rolltexter_452, 5/5 i kontrollen efteråt) och av slutprovet
tests/db/rolltexter_452.sh på 433:s driftlika bas. Här prövas filerna: källkontrollen överst, att bara de fyra källorna
byts och att resten av varje källa är ordagrant som förut, att återställningen ger de gamla källorna ordagrant, och
listorna.
"""
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import migrationsstatus  # noqa: E402

MIG = ROOT / "supabase/migrations"
SQL = (MIG / "452_rolltexter.sql").read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback/452_rolltexter.sql").read_text(encoding="utf-8")
SELFTEST_SH = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
STATUS = migrationsstatus.las()
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/452.json").read_text(encoding="utf-8"))
KALLOR = {
    "zeus_radslag_rollpaket_416": "416_radslag.sql",
    "zeus_produktforslag_underlag_433": "433_produktforslag_fore_plan.sql",
    "zeus_produktforslag_rollpaket_433": "433_produktforslag_fore_plan.sql",
    "zeus_qa_rollpaket_415": "415_qa_roll.sql",
}


def utan_kommentarer(sql):
    return "\n".join(rad.split("--", 1)[0] for rad in sql.split("\n"))


def definition(text, namn):
    m = re.search(r"create (or replace )?function public\." + namn + r"\(", text)
    start = text.index("as $$", m.start()) + len("as $$")
    return text[m.start():text.index("$$;", start) + 3].replace("create function", "create or replace function", 1)


KOD = utan_kommentarer(SQL)


class Migration452(unittest.TestCase):
    def test_kontroll_overst(self):
        kontroll = SQL[SQL.index("do $kontroll452$"):SQL.index("end $kontroll452$;")]
        self.assertIn("452: redan installerad", kontroll)
        for namn, md5 in (("zeus_radslag_rollpaket_416()", "b3768b1e380599533c45650c3ce49a6d"),
                          ("zeus_produktforslag_rollpaket_433()", "c2d35a7053540100a8c8e4e38fd951d4"),
                          ("zeus_qa_rollpaket_415()", "578b9ea0d4db5a68b8db5d26b59508c8"),
                          ("zeus_produktforslag_underlag_433(uuid)", "92d6b2946652dbe55cff4c72182b2436")):
            self.assertIn(f"('{namn}', '{md5}')", kontroll)
        self.assertLess(SQL.index("end $kontroll452$;"), SQL.index("create or replace function"))

    def test_md5_i_kontrollen_ar_kallornas(self):
        import hashlib
        for namn, fil in KALLOR.items():
            d = definition((MIG / fil).read_text(encoding="utf-8"), namn)
            kropp = d[d.index("as $$") + 5:d.rindex("$$;")]
            self.assertIn(hashlib.md5(kropp.encode()).hexdigest(), SQL, namn)

    def test_bara_de_fyra_kallorna_och_tva_nya(self):
        self.assertEqual(sorted(re.findall(r"create or replace function public\.(\w+)\(", KOD)), sorted(KALLOR))
        self.assertEqual(sorted(re.findall(r"create function public\.(\w+)\(", KOD)),
                         ["zeus_budget_text_452", "zeus_selftest_rolltexter_452"])
        kod = KOD.lower()
        for ord_ in ("drop ", "delete from", "truncate ", "update ", "insert into", "create table", "create trigger",
                     "create policy", "grant ", "cron.schedule"):
            self.assertNotIn(ord_, kod)

    def test_huvudet_ar_oforandrat_och_bara_texten_andras(self):
        for namn, fil in KALLOR.items():
            gammal = definition((MIG / fil).read_text(encoding="utf-8"), namn)
            ny = definition(SQL, namn)
            self.assertEqual(gammal[:gammal.index("as $$")], ny[:ny.index("as $$")], namn)
            self.assertNotEqual(gammal, ny, namn)

    def test_texterna(self):
        radslag = definition(SQL, "zeus_radslag_rollpaket_416")
        self.assertIn("avgör projektets projekt-vd", radslag)
        self.assertNotIn("frågar ägaren när rådgivarna är oeniga", radslag)
        qa = definition(SQL, "zeus_qa_rollpaket_415")
        self.assertNotIn("ett förslag som databasen prövar", qa)
        pf = definition(SQL, "zeus_produktforslag_rollpaket_433")
        self.assertIn("en ämnesnyckel '\n    || '(amne) som redan är besvarad", pf)
        # JSON-formatet är oförändrat.
        gammal = definition((MIG / KALLOR["zeus_produktforslag_rollpaket_433"]).read_text(encoding="utf-8"),
                            "zeus_produktforslag_rollpaket_433")
        self.assertEqual(gammal[gammal.index("'{\"forslag\""):], pf[pf.index("'{\"forslag\""):])
        und = definition(SQL, "zeus_produktforslag_underlag_433")
        self.assertIn("zeus_budget_text_452(zeus_byggplan_kvar(p_projekt))", und)
        self.assertIn("revoke all on function public.zeus_budget_text_452(numeric) from public, anon, authenticated, service_role;", KOD)

    def test_aterstallning_ger_kallorna_ordagrant(self):
        for namn, fil in KALLOR.items():
            self.assertIn(definition((MIG / fil).read_text(encoding="utf-8"), namn), ROLLBACK, namn)
        rb = utan_kommentarer(ROLLBACK)
        self.assertLess(rb.index("zeus_produktforslag_underlag_433"), rb.index("drop function if exists public.zeus_budget_text_452(numeric);"))
        self.assertIn("drop function if exists public.zeus_selftest_rolltexter_452();", rb)

    def test_sjalvtest_och_slutprov(self):
        st = KOD[KOD.index("create function public.zeus_selftest_rolltexter_452"):KOD.index("do $efter452$")]
        self.assertEqual(st.count("return next;"), 5)
        self.assertIn("if st.alla <> 5 or st.gron <> 5 then", SQL)
        self.assertIn(" 452:2 ", SELFTEST_SH)
        self.assertIn('if [ "$(basename "$f")" = "452_rolltexter.sql" ]; then continue; fi', SELFTEST_SH)
        self.assertIn('if hoppa 452; then :; elif ! sh "$DIR/rolltexter_452.sh" "$DB"; then', SELFTEST_SH)

    def test_listorna(self):
        self.assertNotIn("452", STATUS["ej_i_drift"])
        self.assertIn("452", STATUS["i_drift"])
        ordning = STATUS["driftordning"]["452"]
        self.assertIn("Driftsatt 2026-12-13 17:43 UTC av zeus-drift-godkand", ordning)
        self.assertIn("Självtest i drift: zeus_selftest_rolltexter_452 5/5", ordning)
        self.assertIn("Advisors 26/0/173/1", ordning)
        self.assertIn("Kräver 415, 416, 421 och 433", ordning)
        self.assertIn("väntat 5/5", ordning)
        self.assertIn("Inte C-listad", ordning)
        self.assertEqual((RESERVATION["nummer"], RESERVATION["agare"], RESERVATION["gren"]),
                         (452, "claude", "claude/harness-h5-rollpaket"))


if __name__ == "__main__":
    unittest.main()
