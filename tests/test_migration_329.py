"""329: GitHub-avräkningen över en prisgräns och 323:s dubbelkontroll (Qodo på #860). Ett jobb som pågår över gränsen
mellan två prisrader blev pris_saknas för alltid; v_dubbel i 323:s självtest räknade overifierade rader."""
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

MIG_FIL = ROOT / "supabase/migrations/329_github_avrakning_grans.sql"
ATER_FIL = ROOT / "supabase/rollback/329_github_avrakning_grans.sql"
MIG = MIG_FIL.read_text(encoding="utf-8")
ATER = ATER_FIL.read_text(encoding="utf-8")
M315 = (ROOT / "supabase/migrations/315_github_slutavrakning.sql").read_text(encoding="utf-8")
M323 = (ROOT / "supabase/migrations/323_github_prisrad.sql").read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/github_avrakning_grans_329.sh").read_text(encoding="utf-8")
AVR = "zeus_github_slutavrakna_315"
UPP = "zeus_github_jobbpris_329"
ST323 = "zeus_selftest_github_prisrad_323"
ST329 = "zeus_selftest_github_avrakning_329"
# Driftens källor 2026-11-17 (select md5(prosrc) i drift).
AVRAKNING_315 = "e36f7bf382c543b82a45ddc69af39093"
SJALVTEST_323 = "834603cad747982993305bb70e2bcada"


def funktion(sql, namn):
    m = re.search(r"^create or replace function (?:public\.)?%s\(.*?^end \$\$;" % re.escape(namn), sql, re.S | re.M)
    return m.group(0) if m else None


def md5(fn):
    return hashlib.md5(fn[fn.index(" as $$") + 6:fn.rindex("$$")].encode("utf-8")).hexdigest()


class Migration329(unittest.TestCase):
    def test_driftens_kallor(self):
        self.assertEqual(md5(funktion(M315, AVR)), AVRAKNING_315)
        self.assertEqual(md5(funktion(M323, ST323)), SJALVTEST_323)

    def test_funktionerna_och_sjalvtesterna(self):
        self.assertEqual(re.findall(r"^create or replace function public\.(\w+)\(", MIG, re.M), [UPP, AVR, ST323, ST329])
        self.assertEqual(z.sjalvtester(MIG), [ST323, ST329])

    def test_inga_destruktiva_satser_ingen_dynamisk_sql_inga_rattigheter(self):
        self.assertEqual(z.destruktiva_rader(MIG), [])
        self.assertEqual(z.transaktionskontroll(MIG), [])
        self.assertEqual(z.transaktionskontroll(ATER), [])
        for sql in (MIG, ATER):
            kod = z.utan_kommentarer(sql)
            self.assertIsNone(re.search(r"\bexecute\b", kod, re.I))
            self.assertIsNone(re.search(r"\bgrant\b", kod, re.I))
            self.assertEqual(ip.klassa(sql)[1], [])
        for namn, sig in ((UPP, "text, timestamptz, timestamptz"), (ST323, ""), (ST329, "")):
            self.assertIn("revoke all on function public.%s(%s) from public, anon, authenticated, service_role;" % (namn, sig), MIG)

    def test_avrakningen_byter_bara_uppslaget(self):
        gammal, ny = funktion(M315, AVR), funktion(MIG, AVR)
        bort = [r for r in gammal.splitlines() if r not in ny.splitlines()]
        till = [r for r in ny.splitlines() if r not in gammal.splitlines()]
        self.assertEqual(len(bort), 8)
        self.assertTrue(all("price" in r or "priser_315" in r or "pris_saknas" in r or "giltig_till>=ended" in r for r in bort), bort)
        self.assertEqual(len(till), 6)
        self.assertIn("    pris:=public.zeus_github_jobbpris_329(j->>'runner_label',started,ended);", till)
        self.assertIn("    if pris is null then return jsonb_build_object('status','pris_saknas'); end if;", till)
        self.assertIn("    snapshots:=snapshots||(pris->'priser');", till)
        # Kostnadsformeln och avrundningen är desamma.
        self.assertIn("total:=total+ceil(extract(epoch from ended-started)/60)*(pris->>'ore_per_minut')::numeric/100;", ny)
        self.assertIn("total:=round(total,2);", ny)

    def test_prisuppslaget(self):
        f = funktion(MIG, UPP)
        self.assertIn("returns jsonb language plpgsql stable set search_path=public, pg_temp as $$", f)
        self.assertNotIn("security definer", f)
        # 315:s uppslag först, oförändrat.
        self.assertEqual(f.count("giltig_fran <= p_start and giltig_till >= p_slut and verifierad_at <= now()"), 2)
        self.assertIn("if n = 1 then", f)
        # Kedjan: halvöppna fönster, bara verifierade rader, täckning, inget överlapp, högsta priset.
        self.assertIn("tstzrange(p_start, p_start, '[]')", f)
        self.assertIn("range_agg(tstzrange(p.giltig_fran, p.giltig_till, '[)')) @> jobb", f)
        self.assertIn("max(p.ore_per_minut)", f)
        self.assertIn("a.verifierad_at <= now() and b.verifierad_at <= now()", f)
        self.assertIn("jsonb_agg(to_jsonb(p) order by p.giltig_fran)", f)
        # Granskningen 4295a28d: ordningen prövas först (L2), och överlapp av verifierade rader inom jobbet ger
        # pris_saknas före 315:s gren (L1).
        ordning = f.index("if p_start is null or p_slut is null or p_slut < p_start then")
        overlapp = f.index("a.verifierad_at <= now() and b.verifierad_at <= now()")
        gren315 = f.index("select count(*) into n from public.zeus_github_priser_315")
        self.assertLess(ordning, overlapp)
        self.assertLess(overlapp, gren315)
        self.assertEqual(f.count("a.verifierad_at <= now() and b.verifierad_at <= now()"), 1)

    def test_323_bara_v_dubbel(self):
        gammal, ny = funktion(M323, ST323), funktion(MIG, ST323)
        self.assertEqual(ny.replace("\n     and a.verifierad_at <= now() and b.verifierad_at <= now()", "")
                         .replace("  -- 329 (Qodo på #860): bara verifierade rader räknas som dubbla, som i täckningen ovan och i avräkningen.\n", ""),
                         gammal)

    def test_kallkontroll_och_efterkontroll(self):
        fore = MIG[:MIG.index("create or replace function")]
        self.assertTrue(fore.split("\ndo $kalla329$", 1)[0].lstrip().startswith("--"))
        n315, n323, nh, ns = (md5(funktion(MIG, n)) for n in (AVR, ST323, UPP, ST329))
        self.assertIn("if v not in ('%s', '%s') then" % (AVRAKNING_315, n315), fore)
        self.assertIn("if v not in ('%s', '%s') then" % (SJALVTEST_323, n323), fore)
        self.assertIn("if v is distinct from '%s' and to_regprocedure" % nh, fore)
        self.assertIn("if v is distinct from '%s' and to_regprocedure" % ns, fore)
        self.assertIn("f.proacl::text = '{postgres=X/postgres,service_role=X/postgres}'", fore)
        efter = MIG.split("do $efter329$", 1)[1]
        for v in (n315, n323, nh, ns):
            self.assertIn("is distinct from '%s'" % v, efter)
        self.assertIn("from public.zeus_selftest_github_avrakning_329() t where not t.ok", efter)
        st = funktion(MIG, ST329)
        for v in (n315, n323, nh):
            self.assertIn("md5(f.prosrc) = '%s'" % v, st)
        self.assertEqual(st.count("raise exception 'zeus_selftest_rollback';"), 2)
        self.assertEqual(len(re.findall(r"^  test := '329 \d\. ", st, re.M)), 3)

    def test_aterstallningen(self):
        self.assertEqual(funktion(ATER, AVR), funktion(M315, AVR))
        self.assertEqual(funktion(ATER, ST323), funktion(M323, ST323))
        n315, n323, nh, ns = (md5(funktion(MIG, n)) for n in (AVR, ST323, UPP, ST329))
        fore = ATER[:ATER.index("create or replace function")]
        self.assertIn("if v not in ('%s', '%s') then" % (AVRAKNING_315, n315), fore)
        self.assertIn("if v not in ('%s', '%s') then" % (SJALVTEST_323, n323), fore)
        self.assertIn(nh, fore)
        self.assertIn(ns, fore)
        self.assertIn("drop function if exists public.%s();" % ST329, ATER)
        self.assertIn("drop function if exists public.%s(text, timestamptz, timestamptz);" % UPP, ATER)
        # Ingen DML utanför de två ordagranna funktionerna: kvitton, körningar och prisrader rörs inte.
        utan = ATER.replace(funktion(M315, AVR), "").replace(funktion(M323, ST323), "")
        self.assertNotRegex(z.utan_kommentarer(utan), r"(?i)\b(delete|truncate|update|insert)\b")
        efter = ATER.split("do $efter_ater329$", 1)[1]
        self.assertIn(AVRAKNING_315, efter)
        self.assertIn(SJALVTEST_323, efter)

    def test_kedjan_och_provet(self):
        self.assertIn('if [ "$(basename "$f")" = "329_github_avrakning_grans.sql" ]; then continue; fi', KEDJA)
        self.assertLess(KEDJA.index('sh "$DIR/github_prisrad_323.sh"'), KEDJA.index('sh "$DIR/github_avrakning_grans_329.sh"'))
        for text in ("329 kräver 315 och 323 i drift", "jobb över gränsen: $r", "'pris_saknas||||'", "bokford|0.77|2|",
                     "bokford|0.00|1|", "bokford|1.43|3|", "test \"$(lage)\" = \"$FORE\"", "test \"$(kvitton)\" = \"$KV\"",
                     "prov329-a,https://docs.github.com/prov329-b", "zeus.prov_nu_323", "prov329-dyr", "$A329", "$M315", "$M323"):
            self.assertIn(text, PROV)
        self.assertEqual(len(re.findall(r"^sparr \w+ ", PROV, re.M)), 4)
        self.assertEqual(len(re.findall(r"^mutera \w+ ", PROV, re.M)), 4)

    def test_isolerat_prov(self):
        # 329 kräver 315 och 323, som inte står i listan: den hoppas över i selftest.sh-loopen utan m329.
        self.assertNotIn("329_github_avrakning_grans.sql", ip.SELFTEST_UPPSKJUTNA)
        bas = [f for f in ip.bas_ordning(str(ROOT), 329, "329_github_avrakning_grans.sql") if f]
        self.assertIn("supabase/migrations/315_github_slutavrakning.sql", bas)
        self.assertIn("supabase/migrations/323_github_prisrad.sql", bas)
        self.assertNotIn("supabase/migrations/329_github_avrakning_grans.sql", bas)

    def test_status_och_drift_ja(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        # Före drift under ej_i_drift, efter kvittot under i_drift; aldrig båda listorna.
        self.assertNotEqual("329" in status["ej_i_drift"], "329" in status["i_drift"])
        rad = status["driftordning"]["329"]
        for text in ("Kräver 315 och 323", "Ej i drift", "Advisors väntas oförändrade"):
            self.assertIn(text, rad)
        ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))["migrationer"]["329"]
        self.assertEqual(ja["citat"], "det ingår i ditt mandat")
        self.assertEqual(ja["sql_sha256"], hashlib.sha256(MIG_FIL.read_bytes()).hexdigest())
        for text in ("kör enligt ditt förslag", "bra, fortsätt", "2026-11-17", "pengafynd rättas alltid"):
            self.assertIn(text, ja["kalla"])


if __name__ == "__main__":
    unittest.main()
