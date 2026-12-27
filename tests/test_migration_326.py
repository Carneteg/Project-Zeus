"""326: Fable 5.1 tas bort ur koda-stor (Tobias "3 ja" och "Ta bort för alla"). Bara routningsraden och självtester;
kortgrinden, priser, kort och Växeln rörs inte."""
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

MIG_FIL = ROOT / "supabase/migrations/326_fable_bort_koda_stor.sql"
ATER_FIL = ROOT / "supabase/rollback/326_fable_bort_koda_stor.sql"
MIG = MIG_FIL.read_text(encoding="utf-8")
ATER = ATER_FIL.read_text(encoding="utf-8")
M325 = (ROOT / "supabase/migrations/325_robusta_sjalvtester.sql").read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/fable_326.sh").read_text(encoding="utf-8")

MD5_325 = "1ef1b060efb1240328e3abadb282ef25"   # 325:s zeus_selftest_modellval_uppgift (325:s efterkontroll)
MD5_326 = "88ede4b694194c77024174db6efd86d0"   # 326:s, uppmätt med pg_get_functiondef på PG16


def definitioner(sql):
    ut = {}
    for m in re.finditer(r"^CREATE OR REPLACE FUNCTION public\.(\w+)\(.*?^AS \$function\$\n.*?\$function\$\n(?=;\n)", sql, re.S | re.M):
        ut[m.group(1)] = m.group(0)
    return ut


def md5(t):
    return hashlib.md5(t.encode("utf-8")).hexdigest()


def kod(sql):
    """SQL utan kommentarsrader och stränginnehåll."""
    return re.sub(r"'[^']*'", "''", re.sub(r"(?m)^\s*--.*$", "", sql))


class Migration326(unittest.TestCase):
    def test_modellval_uppgift_ar_325_utom_test_1(self):
        ny = definitioner(MIG)["zeus_selftest_modellval_uppgift"]
        gammal = definitioner(M325)["zeus_selftest_modellval_uppgift"]
        self.assertEqual(md5(ny), MD5_326)
        self.assertEqual(md5(gammal), MD5_325)
        self.assertEqual(definitioner(ATER)["zeus_selftest_modellval_uppgift"], gammal, "återställningen ger 325:s ordagrant")
        self.assertEqual(ny.split("AS $function$", 1)[0], gammal.split("AS $function$", 1)[0])
        # Bara test 1 skiljer: efter test 1 är allt ordagrant 325:s.
        snitt = "  msg := null;\n  begin\n"
        self.assertEqual(ny.split(snitt, 1)[1], gammal.split(snitt, 1)[1])
        self.assertIn("<> 'claude-opus-5-5,claude-sonnet-5-5' then", ny)
        self.assertIn("elsif exists (select 1 from zeus_routing where klass = 'koda-stor' and provider = 'anthropic' and model = 'claude-fable-5-1') then", ny)
        self.assertNotIn("claude-opus-5-5,claude-fable-5-1,claude-sonnet-5-5", ny)
        self.assertEqual(definitioner(MIG).keys(), {"zeus_selftest_modellval_uppgift"})

    def test_kallkontroll_fore_allt(self):
        fore = MIG[:MIG.index("create table if not exists zeus_fable_borttag_326")]
        self.assertTrue(fore.split("\ndo $kalla326$", 1)[0].lstrip().startswith("--"))
        self.assertIsNone(re.search(r"\b(delete|update|insert|create|alter|drop)\b", kod(fore.split("do $kalla326$", 1)[1]), re.I))
        for text in ("if d is distinct from '%s' and d is distinct from '%s' then" % (MD5_325, MD5_326),
                     "p.proacl::text = '{postgres=X/postgres,service_role=X/postgres}'",
                     "and not p.prosecdef and p.proconfig = array['search_path=public']",
                     "Fable 5.1 står i en annan klass än koda-stor", "Fable 5.1 saknar prisrad",
                     "326:s kopia saknas", "325 ska vara installerad"):
            self.assertIn(text, fore)
        for rad in re.findall(r"raise exception '([^']*)'", fore):
            self.assertTrue(rad.startswith("zeus_spärr: 326"), rad)
            self.assertTrue(rad.endswith("ingenting ändrat"), rad)
        efter = MIG.split("do $efter326$", 1)[1]
        self.assertIn("md5(pg_get_functiondef(p.oid)) = '%s'" % MD5_326, efter)
        for text in ("koda-stors övriga rader har inte kvar sin ordning", "en annan klass än koda-stor ändrades",
                     "koda-stor är inte tät", "Fable står kvar i koda-stor"):
            self.assertIn(text, efter)

    def test_bara_fable_raden_tas_bort_och_bara_koda_stor_tats(self):
        self.assertEqual([r.strip() for _, r in z.destruktiva_rader(MIG)], [
            "drop policy if exists zeus_fable_borttag_326_owner_read on zeus_fable_borttag_326;",
            "delete from zeus_routing where klass = 'koda-stor' and provider = 'anthropic' and model = 'claude-fable-5-1';"])
        toppniva = [s for s in re.findall(r"(?m)^(update|delete from|insert into) (\w+)", MIG)]
        self.assertEqual(toppniva, [("delete from", "zeus_routing"), ("update", "zeus_routing"), ("update", "zeus_routing")])
        self.assertIn("update zeus_routing set ordning = ordning + 10000\n where klass = 'koda-stor'", MIG)
        self.assertIn("update zeus_routing r set ordning = n.ny from n where r.id = n.id and r.ordning is distinct from n.ny;", MIG)
        self.assertEqual(MIG.count("from zeus_routing q where q.klass = 'koda-stor')\nupdate zeus_routing"), 1)
        # Skrivningar i kopian sker bara i kopieringsblocket.
        kopia = MIG.split("do $kopia326$", 1)[1].split("end $kopia326$;", 1)[0]
        self.assertEqual(set(re.findall(r"insert into (\w+)", kopia)), {"zeus_fable_borttag_326"})

    def test_inget_utanfor_beslutet(self):
        k = kod(MIG)
        self.assertIsNone(re.search(r"\bexecute\b", k, re.I))
        self.assertEqual(z.transaktionskontroll(MIG), [])
        self.assertEqual(z.transaktionskontroll(ATER), [])
        for namn in ("zeus_modellanslutning_gate_intern_279", "zeus_modellanslutning_gate(", "zeus_modellanslutning_atgard",
                     "zeus_modell_ranking(", "zeus_modell_valbar(", "zeus_modell_forslag("):
            self.assertNotRegex(MIG, r"(?i)create (or replace )?function (public\.)?%s" % re.escape(namn.rstrip("(")))
        # Utanför självtesterna (vars skrivningar rullas tillbaka) skrivs bara zeus_routing och kopian.
        topp = MIG.replace(definitioner(MIG)["zeus_selftest_modellval_uppgift"], "")
        topp = re.sub(r"(?s)create or replace function zeus_selftest_fable_koda_stor_326\(\).*?end \$\$;", "", topp)
        self.assertEqual(set(re.findall(r"(?i)(?<!do )\b(?:update|insert into|delete from)\s+(\w+)", kod(topp))),
                         {"zeus_routing", "zeus_fable_borttag_326"})
        self.assertNotRegex(MIG, r"(?i)\bgrant\b")
        self.assertEqual(re.findall(r"(?im)^revoke .*$", MIG), [
            "revoke all on zeus_fable_borttag_326 from public, anon, authenticated, service_role;",
            "revoke all on function zeus_selftest_fable_koda_stor_326() from public, anon, authenticated, service_role;"])
        # Inget modell-id för Fable i Edge-koden utom i kommentarer, prov och raden PLANERINGSMODELL (519, 2026-12-27).
        planering = 'export const PLANERINGSMODELL = { provider: "anthropic", model: "claude-fable-5-2" } as const;'
        for f in (ROOT / "supabase/functions").rglob("*.ts"):
            if f.name.endswith("_test.ts"):
                continue
            for rad in f.read_text(encoding="utf-8").splitlines():
                if "claude-fable" in rad.lower() and rad != planering:
                    self.assertTrue(rad.strip().startswith(("//", "*")), "%s: %s" % (f, rad))

    def test_sjalvtestet(self):
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_modellval_uppgift", "zeus_selftest_fable_koda_stor_326"])
        s = MIG.split("create or replace function zeus_selftest_fable_koda_stor_326()", 1)[1].split("end $$;", 1)[0]
        self.assertEqual(s.count("return next;"), 6)
        self.assertEqual(s.count("raise exception 'zeus_selftest_rollback';"), 1)
        for text in ("zeus_modell_ranking('projekt', 'koda-stor', true)", "zeus_modell_forslag('koda-stor')",
                     "zeus_provbank_kandidater('koda-stor')", "zeus_modell_valbar('koda-stor', 'anthropic', fable)",
                     "zeus_modellanslutning_prov_tillaten(c.id)", "set status = 'available'", "zeus_model_locks"):
            self.assertIn(text, s)
        # Skrivningarna (kortet och kontrollprovets inställning) står bara i den återrullade delen.
        rull = s.split("  begin\n", 1)[1].split("raise exception 'zeus_selftest_rollback';", 1)[0]
        utanfor = s.replace(rull, "")
        self.assertIsNone(re.search(r"\b(update|insert|delete)\b", kod(utanfor), re.I))
        self.assertNotIn("security definer", s.split("$$", 1)[0].lower())

    def test_aterstallningen(self):
        self.assertLess(ATER.index("do $ater326$"), ATER.index("update zeus_routing"))
        fore = ATER.split("do $ater326$", 1)[1].split("end $ater326$;", 1)[0]
        self.assertIn("if d is distinct from '%s' and d is distinct from '%s' then" % (MD5_326, MD5_325), fore)
        self.assertIsNone(re.search(r"\b(delete|update|insert|create|alter|drop)\b", kod(fore), re.I))
        self.assertIn("jsonb_populate_recordset(null::zeus_routing,\n    (select rader from zeus_fable_borttag_326 where tabell = 'zeus_routing'))\non conflict (id) do nothing;", ATER)
        self.assertIn("set ordning = (e.value ->> 'ordning')::int, updated_at = (e.value ->> 'updated_at')::timestamptz", ATER)
        self.assertIn("drop function if exists public.zeus_selftest_fable_koda_stor_326();", ATER)
        self.assertNotIn("drop table", ATER.lower())
        self.assertEqual([r.strip() for _, r in z.destruktiva_rader(ATER)],
                         ["drop function if exists public.zeus_selftest_fable_koda_stor_326();"])
        self.assertIn("md5(pg_get_functiondef(p.oid)) = '%s'" % MD5_325, ATER.split("do $efterater326$", 1)[1])

    def test_kedjan_och_provet(self):
        self.assertIn('if [ "$(basename "$f")" = "326_fable_bort_koda_stor.sql" ]; then m326="$f"; continue; fi', KEDJA)
        self.assertIn('elif ! sh "$DIR/fable_326.sh" "$DB" "$m303"; then', KEDJA)
        self.assertLess(KEDJA.index('sh "$DIR/robusta_sjalvtester_325.sh"'), KEDJA.index('sh "$DIR/fable_326.sh"'))
        start = ip.SELFTEST_UPPSKJUTNA.index("325_robusta_sjalvtester.sql")
        self.assertEqual(ip.SELFTEST_UPPSKJUTNA[start:start + 2], ("325_robusta_sjalvtester.sql", "326_fable_bort_koda_stor.sql"))
        bas = [f for f in ip.bas_ordning(str(ROOT), 326, "326_fable_bort_koda_stor.sql") if f]
        self.assertIn("supabase/migrations/325_robusta_sjalvtester.sql", bas)
        self.assertNotIn("supabase/migrations/326_fable_bort_koda_stor.sql", bas)
        for p in ("docs/reviews/nightly-isolation-2026-11-15/legacy_pass_probe.py",
                  "docs/reviews/nightly-isolation-2026-11-15/real_suite_probe.py"):
            text = (ROOT / p).read_text(encoding="utf-8")
            self.assertRegex(text, r"303, ?325, ?326(?:, ?3[3-9][0-9])*[)}]", p)
        for text in ("supabase/migrations/325_robusta_sjalvtester.sql", "supabase/migrations/326_fable_bort_koda_stor.sql",
                     "supabase/rollback/326_fable_bort_koda_stor.sql", "robusta_sjalvtester_325_driftlage.sql",
                     MD5_325, MD5_326, "test \"$r\" = 6/6", "test \"$m\" = 010011", "echo 'antal 7'",
                     "'okänd källa för zeus_selftest_modellval_uppgift() (md5 d75fe8b07c1b88820078f99e6728724d); 325 ska vara installerad'"):
            self.assertIn(text, PROV)
        self.assertEqual(len(re.findall(r"^stopp ", PROV, re.M)), 4)

    def test_status_och_drift_ja(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        self.assertNotEqual("326" in status["ej_i_drift"], "326" in status["i_drift"])
        ordning = status["driftordning"]["326"]
        self.assertTrue(ordning.startswith("Kräver 199, 273, 279, 287, 293 och 303, som är i drift, och 325"))
        for text in ("Återställning: supabase/rollback/326_fable_bort_koda_stor.sql", "3 ja", "Ta bort för alla",
                     "provbänken", "Växeln"):
            self.assertIn(text, ordning)
        krav = {"199", "273", "279", "287", "293", "303", "325"}
        self.assertEqual(set(z.forutsattningar("326", MIG, status)), krav)
        self.assertTrue(krav - {"325"} <= set(status["i_drift"]))
        ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))["migrationer"]["326"]
        self.assertEqual(ja["sql_sha256"], hashlib.sha256(MIG_FIL.read_bytes()).hexdigest())
        self.assertEqual(ja["citat"], "3 ja")
        self.assertIn("Ta bort för alla (Rekommenderas)", ja["kalla"])
        self.assertIn("326", z.las_drift_ja())


if __name__ == "__main__":
    unittest.main()
