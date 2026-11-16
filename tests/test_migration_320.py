"""320: uppföljningen av 316 (Qodos fynd på #827 och #828): Cockpits ägarfråga visar aldrig fel rekommendation och
skapas aldrig dold. blockerande_fynd kräver uttryckligen false överallt (redan i 316; regressionsprov här)."""
import difflib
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
import cockpit_atgarder as ca  # noqa: E402
import kvalitet  # noqa: E402

MIG = (ROOT / "supabase/migrations/320_cockpit_fraga_uppfoljning.sql").read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback/320_cockpit_fraga_uppfoljning.sql").read_text(encoding="utf-8")
M316 = (ROOT / "supabase/migrations/316_mergevakt_cockpit_ja.sql").read_text(encoding="utf-8")
M274 = (ROOT / "supabase/migrations/274_riskbaserad_kvalitet.sql").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/cockpit_fraga_320.sql").read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
VY = (ROOT / "sites-admin/v3/src/js/60b-cockpit-atgarder.js").read_text(encoding="utf-8")
RAPPORT, ST316, ST320 = "zeus_cockpit_rapportera_272", "zeus_selftest_mergevakt_cockpit_ja_316", "zeus_selftest_cockpit_fraga_320"
RAPPORT_316, ST316_316 = "ec16b816d863d0c880bd8ee116a9e63c", "7fe0565892f30002815faf0c1e3b16db"


def funktion(sql, namn):
    m = re.search(r"^create or replace function %s\(.*?^end \$\$;" % re.escape(namn), sql, re.S | re.M)
    return m.group(0) if m else None


def md5(fn):
    return hashlib.md5(fn[fn.index(" as $$") + 6:fn.rindex("$$")].encode("utf-8")).hexdigest()


def tillagda_block(gammal, ny):
    """De tillagda raderna som sammanhängande block, och de borttagna raderna."""
    block, borta, cur = [], [], []
    for r in difflib.ndiff(gammal.split("\n"), ny.split("\n")):
        if r.startswith("+ "):
            cur.append(r[2:])
            continue
        if cur:
            block.append(cur)
            cur = []
        if r.startswith("- "):
            borta.append(r[2:])
    if cur:
        block.append(cur)
    return block, borta


class Migration320(unittest.TestCase):
    def test_sjalvtesterna_hittas(self):
        self.assertEqual(z.sjalvtester(MIG), [ST316, ST320])

    def test_inga_destruktiva_satser_ingen_transaktionskontroll_ingen_execute(self):
        self.assertEqual(z.destruktiva_rader(MIG), [])
        self.assertEqual(z.transaktionskontroll(MIG), [])
        self.assertEqual(z.transaktionskontroll(ATER), [])
        # Dynamisk SQL nekas av scripts/isolerat_prov.py: ingen EXECUTE alls i migrationen eller återställningen.
        for sql in (MIG, ATER):
            self.assertIsNone(re.search(r"^\s*execute\b", sql, re.M | re.I))
            self.assertNotIn(" execute v_", sql)

    def test_skapade_funktioner(self):
        self.assertEqual(re.findall(r"^create or replace function (\w+)\(", MIG, re.M), [RAPPORT, ST316, ST320])
        self.assertEqual(re.findall(r"^create or replace function (\w+)\(", ATER, re.M), [RAPPORT, ST316])

    def test_kallkontrollen_fore_all_ddl(self):
        fore = MIG[:MIG.index("create or replace function")]
        self.assertIn("do $kalla320$", fore)
        self.assertIn("('zeus_cockpit_rapportera_272(jsonb)', '%s', '%s')" % (RAPPORT_316, md5(funktion(MIG, RAPPORT))), fore)
        self.assertIn("('zeus_selftest_mergevakt_cockpit_ja_316()', '%s', '%s')" % (ST316_316, md5(funktion(MIG, ST316))), fore)
        self.assertIn("v is distinct from '%s' then  -- egen320:sjalvtest" % md5(funktion(MIG, ST320)), fore)
        for sig, m in (("zeus_merge_vakt()", "f766d5de6f6984acbdcd848ae7e52f29"),
                       ("zeus_cockpit_agarja_316(integer,text,jsonb)", "c205dbbaaf73f66565885cd6f6f62967"),
                       ("zeus_selftest_cockpit_atgarder_272()", "943027b2413229c07efc5729a4b8fd8b"),
                       ("zeus_kvalitet_giltig(jsonb,text)", "1bb9fec4194da7ae95447a8aef8e0652")):
            self.assertIn("('%s', '%s')" % (sig, m), fore)
        self.assertIn("'zeus_agarbeslut_frys_317'", fore)
        self.assertIn("Ingenting ändrat.", fore)
        # 316:s källor i 316-filen är de som kontrolleras.
        self.assertEqual(md5(funktion(M316, RAPPORT)), RAPPORT_316)
        self.assertEqual(md5(funktion(M316, ST316)), ST316_316)
        efter = MIG.split("do $efter320$", 1)[1]
        for namn in (RAPPORT, ST316, ST320):
            self.assertIn("<> '%s'" % md5(funktion(MIG, namn)), efter)

    def test_rapporten_ar_316s_utom_320(self):
        block, borta = tillagda_block(funktion(M316, RAPPORT), funktion(MIG, RAPPORT))
        # Varje tillagt block börjar med en rad märkt 320.
        for b in block:
            self.assertIn("320", b[0], b)
        # Bara de två textuttrycken i frågan byts mot variablerna.
        self.assertEqual(len(borta), 4, borta)
        self.assertTrue(all(r.lstrip().startswith(("'rekommendation',case when kval_ok", "'vid_ja',case when kval_ok", "else '"))
                            for r in borta), borta)

    def test_fynd_a_inaktuell_text_ersatts(self):
        r = funktion(MIG, RAPPORT)
        self.assertIn("if q.id is not null and q.bunt=v_bunt and q.status='vantar' and q.svar is null", r)
        self.assertIn("and (q.rekommendation is distinct from v_rek or q.vid_ja is distinct from v_vidja) then", r)
        self.assertIn("where id=q.id and status='vantar' and svar is null;", r)
        self.assertIn("'rekommendation',v_rek,  -- 320", r)
        self.assertIn("'vid_ja',v_vidja,  -- 320", r)
        # Ersättningen före skapandet, efter 316:s ersättning för en äldre head.
        self.assertLess(r.index("frågan gällde en äldre head"), r.index("frågan ersattes (320)"))
        self.assertLess(r.index("frågan ersattes (320)"), r.index("behov:=q.id is null;"))

    def test_fynd_b_okand_ger_ingen_dold_fraga(self):
        r = funktion(MIG, RAPPORT)
        gren = "elsif coalesce(p->>'granskning','') not in ('klar','saknas') then"
        self.assertIn(gren, r)
        self.assertLess(r.index(gren), r.index("zeus_agarbeslut_skapa_v2("))
        self.assertLess(r.index("elsif not (p->>'agare_kravs')::boolean"), r.index(gren))
        # Vyn visar en fråga bara för klar eller saknas: samma mängd som SQL:en.
        self.assertIn("(m.granskning==='klar'||m.granskning==='saknas')", VY)

    def test_fynd_c_blockerande_fynd_kraver_false_overallt(self):
        # Redan rättat i 316: rapporten, vakten och 274 kräver uttryckligen false.
        r = funktion(MIG, RAPPORT)
        self.assertIn("p#>'{kvalitet,blockerande_fynd}' is not distinct from 'false'::jsonb) then  -- aldrig null: fail-closed", r)
        self.assertIn("r.auto_bevis#>'{kvalitet,blockerande_fynd}'='false'::jsonb", M316)
        self.assertIn("or p->'blockerande_fynd' is distinct from 'false'::jsonb then return false;", M274)
        # Python-motsvarigheten: bara False ger en fråga utan giltig kvalitet.
        bas = {"agare_kravs": True, "kvalitet": {"blockerande_fynd": False}}
        self.assertTrue(ca.agarfraga_utan_kvalitet_ok(bas, False))
        for varde in (None, True, "false", 0):
            self.assertFalse(ca.agarfraga_utan_kvalitet_ok({"agare_kravs": True, "kvalitet": {"blockerande_fynd": varde}}, False), varde)
        self.assertFalse(ca.agarfraga_utan_kvalitet_ok({"agare_kravs": True, "kvalitet": {}}, False))
        self.assertFalse(ca.agarfraga_utan_kvalitet_ok({"agare_kravs": True}, False))
        self.assertFalse(kvalitet.giltig({"blockerande_fynd": None}, "a" * 40))

    def test_316s_sjalvtest_godtar_320s_rapport(self):
        block, borta = tillagda_block(funktion(M316, ST316), funktion(MIG, ST316))
        self.assertEqual(len(borta), 2, borta)
        for b in block:
            self.assertTrue(any("320" in r for r in b), b)
        self.assertIn("not in ('%s', '%s')  -- 320" % (RAPPORT_316, md5(funktion(MIG, RAPPORT))), "\n".join(sum(block, [])))

    def test_sjalvtestet(self):
        st = funktion(MIG, ST320)
        self.assertIn("security definer", st.split("$$", 1)[0])
        self.assertIn("<> '%s'" % md5(funktion(MIG, RAPPORT)), st)
        self.assertIn("<> '%s'" % md5(funktion(MIG, ST316)), st)
        self.assertEqual(len(re.findall(r"^    '\d+\. ", st, re.M)), 9)
        self.assertIn("raise exception 'zeus_selftest_rollback';", st)
        self.assertIn("revoke all on function zeus_selftest_cockpit_fraga_320() from public, anon, authenticated, service_role;", MIG)

    def test_rattigheter(self):
        self.assertEqual(re.findall(r"^grant .*$", MIG, re.M), ["grant execute on function zeus_cockpit_rapportera_272(jsonb) to service_role;"])
        self.assertEqual(re.findall(r"^grant .*$", ATER, re.M), ["grant execute on function zeus_cockpit_rapportera_272(jsonb) to service_role;"])
        for namn in ("zeus_cockpit_rapportera_272(jsonb)", "zeus_selftest_mergevakt_cockpit_ja_316()"):
            self.assertIn("revoke all on function %s from public, anon, authenticated, service_role;" % namn, MIG)
            self.assertIn("revoke all on function %s from public, anon, authenticated, service_role;" % namn, ATER)

    def test_aterstallningen(self):
        for namn in (RAPPORT, ST316):
            self.assertEqual(funktion(ATER, namn), funktion(M316, namn), namn)
        fore = ATER[:ATER.index("create or replace function")]
        self.assertIn("('zeus_cockpit_rapportera_272(jsonb)', '%s', '%s')" % (RAPPORT_316, md5(funktion(MIG, RAPPORT))), fore)
        self.assertIn("('zeus_selftest_mergevakt_cockpit_ja_316()', '%s', '%s')" % (ST316_316, md5(funktion(MIG, ST316))), fore)
        self.assertIn("v is distinct from '%s' then  -- egen320:sjalvtest" % md5(funktion(MIG, ST320)), fore)
        self.assertIn("okänd källtext", fore)
        self.assertEqual([r for _, r in z.destruktiva_rader(ATER)], ["drop function if exists zeus_selftest_cockpit_fraga_320();"])
        efter = ATER.split("do $efter_ater320$", 1)[1]
        self.assertIn("<> '%s'" % RAPPORT_316, efter)
        self.assertIn("<> '%s'" % ST316_316, efter)

    def test_mutationsprov_och_kedjan(self):
        self.assertEqual(len(re.findall(r"^select pg_temp\.(mutera320|rott)\(", PROV, re.M)), 11)
        self.assertIn('if [ "$(basename "$f")" = "320_cockpit_fraga_uppfoljning.sql" ]; then m320="$f"; continue; fi', KEDJA)
        self.assertIn("cockpit_fraga_320.sql", KEDJA)
        self.assertIn("st320:9/9", KEDJA)
        self.assertIn("st316:25/25", KEDJA)
        self.assertIn("supabase/rollback/320_cockpit_fraga_uppfoljning.sql", KEDJA)
        self.assertIn('[ "$k320" = "stannade|stannade|stannade|stannade|gick igenom|gick igenom" ]', KEDJA)
        # De md5 som kedjan väntar efter 320 är migrationens.
        self.assertIn("/:%s:/" % md5(funktion(MIG, ST316)), KEDJA)
        self.assertIn("/^%s:/%s:/" % (RAPPORT_316, md5(funktion(MIG, RAPPORT))), KEDJA)
        # 320 prövas sist, efter 316:s och 319:s prov.
        self.assertLess(KEDJA.index("db316="), KEDJA.index("db320="))
        self.assertLess(KEDJA.index("db319="), KEDJA.index("db320="))

    def test_status(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        # Före drift under ej_i_drift, efter kvittot under i_drift; aldrig båda listorna.
        self.assertNotEqual("320" in status["ej_i_drift"], "320" in status["i_drift"])
        ordning = status["driftordning"]["320"]
        self.assertTrue(ordning.startswith("Kräver 316 och 317, som är i drift."))
        self.assertIn("316", status["i_drift"])
        self.assertIn("317", status["i_drift"])
        self.assertIn("C-listad", ordning)
        self.assertEqual(set(z.forutsattningar("320", MIG, status)), {"316", "317"})
        drift_ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))
        if "320" in drift_ja["migrationer"]:
            self.assertEqual(drift_ja["migrationer"]["320"]["sql_sha256"],
                             hashlib.sha256((ROOT / "supabase/migrations/320_cockpit_fraga_uppfoljning.sql").read_bytes()).hexdigest())
        else:
            self.assertIn("320", status["ej_i_drift"])
            self.assertTrue(ordning.endswith("Ej i drift; drift-ja saknas i DRIFT_JA.json."))


if __name__ == "__main__":
    unittest.main()
