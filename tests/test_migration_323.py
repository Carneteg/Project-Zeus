"""323: prisraden för GitHub Actions (6,6 öre per minut för ubuntu-latest och ubuntu-24.04) som 315:s slutavräkning
behöver. Utan raden blir varje avräkning pris_saknas."""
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

MIG_FIL = ROOT / "supabase/migrations/323_github_prisrad.sql"
ATER_FIL = ROOT / "supabase/rollback/323_github_prisrad.sql"
MIG = MIG_FIL.read_text(encoding="utf-8")
ATER = ATER_FIL.read_text(encoding="utf-8")
M315 = (ROOT / "supabase/migrations/315_github_slutavrakning.sql").read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/github_prisrad_323.sh").read_text(encoding="utf-8")
ST323 = "zeus_selftest_github_prisrad_323"
AVRAKNING_315 = "e36f7bf382c543b82a45ddc69af39093"
KALLA = "https://docs.github.com/en/billing/reference/actions-runner-pricing"
RAD = ("'2026-11-16 00:00:00+00'::timestamptz", "'2027-02-16 00:00:00+00'::timestamptz",
       "'2026-11-16 14:20:00+00'::timestamptz")


def funktion(sql, namn):
    m = re.search(r"^create or replace function (?:public\.)?%s\(.*?^end \$\$;" % re.escape(namn), sql, re.S | re.M)
    return m.group(0) if m else None


def md5(fn):
    return hashlib.md5(fn[fn.index(" as $$") + 6:fn.rindex("$$")].encode("utf-8")).hexdigest()


class Migration323(unittest.TestCase):
    def test_sjalvtestet_hittas(self):
        self.assertEqual(z.sjalvtester(MIG), [ST323])
        self.assertEqual(re.findall(r"^create or replace function (?:public\.)?(\w+)\(", MIG, re.M), [ST323])
        self.assertEqual(re.findall(r"^create or replace function", ATER, re.M), [])

    def test_inga_destruktiva_satser_ingen_transaktionskontroll_ingen_dynamisk_sql(self):
        self.assertEqual(z.destruktiva_rader(MIG), [])
        self.assertEqual(z.transaktionskontroll(MIG), [])
        self.assertEqual(z.transaktionskontroll(ATER), [])
        # isolerat_prov nekar dynamisk SQL: ingen EXECUTE alls (bara revoke av rättigheter).
        for sql in (MIG, ATER):
            kod = z.utan_kommentarer(sql)
            self.assertIsNone(re.search(r"\bexecute\b", kod, re.I))
            self.assertEqual(ip.klassa(sql)[1], [])

    def test_kallkontrollen_fore_all_dml(self):
        fore = MIG[:MIG.index("insert into")]
        self.assertTrue(fore.split("\ndo $kalla323$", 1)[0].lstrip().startswith("--"))
        self.assertIn("to_regclass('public.zeus_github_priser_315') is null", fore)
        self.assertIn("to_regclass('public.zeus_github_kvitton_315') is null", fore)
        self.assertIn("to_regprocedure('public.zeus_github_slutavrakna_315(jsonb)') is null", fore)
        self.assertIn("v is distinct from '%s' then" % AVRAKNING_315, fore)
        self.assertIn("v is distinct from '%s' then  -- egen323:sjalvtest" % md5(funktion(MIG, ST323)), fore)
        self.assertIn("en annan prisrad", fore)
        self.assertIn("mer än en gång", fore)
        for rad in re.findall(r"raise exception '([^']*)'", fore):
            self.assertTrue(rad.startswith("zeus_spärr: "), rad)
        # 315:s källa i filen är den som kontrolleras (och den som lästes i drift).
        self.assertIn("md5(p.prosrc) not in ('%s')" % AVRAKNING_315, M315)
        # Ett lås på prisbevisen innan kontrollen av befintliga rader och inskrivningen.
        self.assertLess(fore.index("lock table public.zeus_github_priser_315"), fore.index("if exists (select 1 from public.zeus_github_priser_315"))
        efter = MIG.split("do $efter323$", 1)[1]
        self.assertIn("is distinct from '%s'" % md5(funktion(MIG, ST323)), efter)

    def test_raderna(self):
        ins = MIG[MIG.index("insert into public.zeus_github_priser_315"):MIG.index("end $kalla323$;")]
        self.assertIn("(values ('ubuntu-latest'), ('ubuntu-24.04')) r(etikett)", ins)
        self.assertIn("%s, %s, 6.6,\n         %s, '%s'" % (RAD[0], RAD[1], RAD[2], KALLA), ins)
        # Idempotent: bara om exakt samma rad saknas.
        self.assertIn("where not exists (select 1 from public.zeus_github_priser_315 p", ins)
        for villkor in ("p.runner_label = r.etikett", "p.giltig_fran = %s" % RAD[0], "p.giltig_till = %s" % RAD[1],
                        "p.ore_per_minut = 6.6", "p.verifierad_at = %s" % RAD[2], "p.kalla = '%s'" % KALLA):
            self.assertIn(villkor, ins)
        # 315:s tabell godtar raderna: etiketterna, https-källan och priset inom 0..100.
        tabell = M315[M315.index("create table if not exists public.zeus_github_priser_315"):]
        self.assertIn("runner_label in ('ubuntu-latest','ubuntu-24.04','ubuntu-22.04')", tabell)
        self.assertIn("kalla like 'https://%'", tabell)
        # 0,006 USD × 11 kr/USD × 100 öre.
        self.assertAlmostEqual(0.006 * 11 * 100, 6.6)
        for wf in (".github/workflows/zeus-cloud-run.yml", ".github/workflows/zeus-project-build.yml"):
            self.assertIn("runs-on: ubuntu-latest", (ROOT / wf).read_text(encoding="utf-8"))

    def test_sjalvtestet(self):
        st = funktion(MIG, ST323)
        huvud = st.split("$$", 1)[0]
        self.assertIn("security definer", huvud)
        self.assertIn("returns table(test text, ok boolean, detalj text)", huvud)
        self.assertEqual(len(re.findall(r"^  test := '323 \d\. ", st, re.M)), 5)
        # Bara läsning.
        kod = z.utan_kommentarer(st)
        self.assertIsNone(re.search(r"\b(insert|update|grant|revoke|create|alter)\b", re.sub(r"'[^']*'", "''", kod.split("$$", 1)[1]), re.I))
        self.assertIn("ore_per_minut = 6.6", st)
        self.assertIn("p.kalla like 'https://docs.github.com/%'", st)
        for roll in ("'anon'", "'authenticated'", "'service_role'"):
            self.assertIn(roll, st)
        # Rättigheter på tabellen (alla sju) och på varje kolumn.
        self.assertIn("'SELECT,INSERT,UPDATE,REFERENCES,TRIGGER'", st)
        # Varje tabellrättighet ägaren har som standard (också radering och tömning) utan destruktiva ord i filen.
        self.assertIn("aclexplode(acldefault('r', c.relowner)) d", st)
        self.assertIn("has_table_privilege(r.roll, c.oid, d.privilege_type)", st)
        self.assertIn("has_any_column_privilege(r.roll, 'public.zeus_github_priser_315', 'SELECT,INSERT,UPDATE,REFERENCES')", st)
        self.assertIn("from pg_attribute t cross join aclexplode(t.attacl) a", st)
        # Halvöppna fönster: en efterföljande rad från 2027-02-16 00:00 överlappar inte 323:s.
        self.assertIn("p.giltig_fran < v_till and p.giltig_till > v_fran", st)
        fore = MIG[:MIG.index("insert into")]
        self.assertIn("p.giltig_fran < '2027-02-16 00:00:00+00'::timestamptz", fore)
        self.assertIn("p.giltig_till > '2026-11-16 00:00:00+00'::timestamptz", fore)
        self.assertNotIn("p.giltig_fran <= '2027-02-16", MIG)
        self.assertNotIn("p.giltig_till >= '2026-11-16", MIG)
        # Utgångsvarningen: täckning från now() och 14 dagar framåt; simulerad tid bara framåt.
        self.assertIn("v_krav := v_nu + interval '14 days';", st)
        self.assertIn("v_nu := greatest(now(), current_setting('zeus.prov_nu_323', true)::timestamptz);", st)
        self.assertIn("where r @> now()), now()))", st)
        self.assertIn("'GitHub-priset går ut: verifierad prisrad täcker bara till '", st)
        self.assertEqual(ip.klassa(MIG), ([], []))
        self.assertEqual(ip.klassa(ATER), ([], []))
        self.assertIn("revoke all on function public.%s() from public, anon, authenticated, service_role;" % ST323, MIG)

    def test_rattigheter(self):
        self.assertEqual(re.findall(r"^grant .*$", MIG, re.M), [])
        self.assertEqual(re.findall(r"^grant .*$", ATER, re.M), [])

    def test_aterstallningen(self):
        self.assertEqual([r for _, r in z.destruktiva_rader(ATER)], [
            "  delete from public.zeus_github_priser_315 p",
            "drop function if exists public.%s();" % ST323])
        fore = ATER[:ATER.index("delete from")]
        self.assertIn("v is distinct from '%s' then  -- egen323:sjalvtest" % md5(funktion(MIG, ST323)), fore)
        # Vägrar efter trafik: ett kvitto vars prisunderlag har någon av raderna.
        self.assertIn("from public.zeus_github_kvitton_315 k", fore)
        self.assertIn("jsonb_array_elements(", fore)
        self.assertIn("x->>'kalla' = '%s'" % KALLA, fore)
        self.assertIn("zeus_spärr: återställning 323: slutkvitton bygger på 323:s prisrad", fore)
        # Tar bort just 323:s rader.
        bort = ATER[ATER.index("delete from"):ATER.index("end $ater323$;")]
        for villkor in ("p.runner_label in ('ubuntu-latest', 'ubuntu-24.04')", "p.giltig_fran = %s" % RAD[0],
                        "p.giltig_till = %s" % RAD[1], "p.ore_per_minut = 6.6", "p.verifierad_at = %s" % RAD[2],
                        "p.kalla = '%s'" % KALLA):
            self.assertIn(villkor, bort)
        # En andra körning gör ingenting: bara villkorade satser.
        self.assertIn("drop function if exists", ATER)

    def test_kedjan_och_provet(self):
        self.assertIn('if [ "$(basename "$f")" = "323_github_prisrad.sql" ]; then continue; fi', KEDJA)
        self.assertIn('sh "$DIR/github_prisrad_323.sh"', KEDJA)
        self.assertLess(KEDJA.index('sh "$DIR/github_slutavrakning_315.sh"'), KEDJA.index('sh "$DIR/github_prisrad_323.sh"'))
        for text in ('test "$(st)" = "$FULLT"', "FULLT=5/5", "zeus.prov_nu_323", "'2027-02-16 00:00:00+00','2027-05-17", "323 kräver 315 i drift", 'test "$(rader)" = 2',
                     "supabase/rollback/323_github_prisrad.sql", "supabase/migrations/315_github_slutavrakning.sql",
                     "= 0.66", "slutkvitton bygger på", "'0:1:true'"):
            self.assertIn(text, PROV)
        self.assertEqual(len(re.findall(r"^sparr \w+ ", PROV, re.M)), 4)
        self.assertEqual(len(re.findall(r"^mutera \w+ ", PROV, re.M)), 16)
        for namn in ("kolumn_anon", "kolumn_authenticated", "kolumn_service_role", "kolumn_public", "delete", "truncate",
                     "utgang", "efterfoljare_gransen", "efterfoljare_lucka", "efterfoljare_overlapp", "tid_bakat"):
            self.assertIn("\nmutera %s " % namn, PROV)

    def test_isolerat_prov(self):
        # 323 följer 315:s mönster: den hoppas över i selftest.sh-loopen utan m323 och står inte i listan.
        self.assertNotIn("323_github_prisrad.sql", ip.SELFTEST_UPPSKJUTNA)
        self.assertNotIn("315_github_slutavrakning.sql", ip.SELFTEST_UPPSKJUTNA)
        bas = [f for f in ip.bas_ordning(str(ROOT), 323, "323_github_prisrad.sql") if f]
        self.assertIn("supabase/migrations/315_github_slutavrakning.sql", bas)
        self.assertNotIn("supabase/migrations/323_github_prisrad.sql", bas)

    def test_status(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        self.assertNotEqual("323" in status["ej_i_drift"], "323" in status["i_drift"])
        ordning = status["driftordning"]["323"]
        self.assertTrue(ordning.startswith("Kräver 315, som är i drift."))
        for text in ("C-listad (kostnad/prisbevis för molnet)", "Advisors väntas bli 23/0/160/1 från 23/0/160/1",
                     "Tobias beslut 2026-11-16: \"det ingår i ditt mandat\"", KALLA, "kr_per_usd = 11",
                     "6,6 öre per minut", "Återställning: supabase/rollback/323_github_prisrad.sql"):
            self.assertIn(text, ordning)
        self.assertEqual(set(z.forutsattningar("323", MIG, status)), {"315"})
        drift_ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))
        self.assertIn("315", drift_ja["migrationer"])
        if "323" in drift_ja["migrationer"]:
            self.assertEqual(drift_ja["migrationer"]["323"]["sql_sha256"], hashlib.sha256(MIG_FIL.read_bytes()).hexdigest())
        else:
            self.assertIn("323", status["ej_i_drift"])
            self.assertTrue(ordning.endswith("Ej i drift; drift-ja saknas i DRIFT_JA.json."))


if __name__ == "__main__":
    unittest.main()
