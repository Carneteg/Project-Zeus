"""325: robusta självtester. Elva sköra självtester och testhjälparen zeus_gr_test_anrop görs oberoende av data i drift
(kort, nycklar, mandat, månadens förbrukning, riktiga PR:er och ägarfrågor), utan att ändra produktionslogik."""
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

MIG_FIL = ROOT / "supabase/migrations/325_robusta_sjalvtester.sql"
ATER_FIL = ROOT / "supabase/rollback/325_robusta_sjalvtester.sql"
MIG = MIG_FIL.read_text(encoding="utf-8")
ATER = ATER_FIL.read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/robusta_sjalvtester_325.sh").read_text(encoding="utf-8")
LAGE = (ROOT / "tests/db/robusta_sjalvtester_325_driftlage.sql").read_text(encoding="utf-8")

# Signatur, md5(pg_get_functiondef) i drift (SELECT i zxxxmxrhvhxpvgqebqhb 2026-11-16), security definer, ACL.
DRIFT = {
    "zeus_gr_test_anrop(uuid,text,integer)": ("2a548d55e298a451bff99adbc350627b", True, "{postgres=X/postgres}"),
    "zeus_selftest_inga_smatak_252()": ("0b7336c51a12fcdaa5cd7e3f7075f761", False, "{postgres=X/postgres}"),
    "zeus_selftest_budget()": ("b469af3bc5b82426dbf6cf1abc2b17cf", True, "{postgres=X/postgres,service_role=X/postgres}"),
    "zeus_selftest_modellval_uppgift()": ("d75fe8b07c1b88820078f99e6728724d", False, "{postgres=X/postgres,service_role=X/postgres}"),
    "zeus_selftest_modellval_anropbar()": ("7e379cacb99dc61989135e8dca496e7e", True, "{postgres=X/postgres}"),
    "zeus_selftest_agentaktivitet_221()": ("652bd3922b78b7148c2807473823a9b6", False, "{postgres=X/postgres}"),
    "zeus_fore261_selftest_beslutsrouting_253()": ("1d8825c7d694a60cc5780e37cc2dae35", False, "{postgres=X/postgres}"),
    "zeus_selftest_incidenter_261()": ("6dc475ce5c8661bfa6d9230b65573aba", False, "{postgres=X/postgres,service_role=X/postgres}"),
    # Nattpasset 377b8caa (2026-11-17).
    "zeus_selftest_beteende_262()": ("3dbb4bec18daf5a33cbdbac1d536bb04", False, "{postgres=X/postgres}"),
    "zeus_selftest_reservation_264()": ("f4e6156d2226a482a0541b206eefa708", False, "{postgres=X/postgres}"),
    "zeus_selftest_styrkontrakt()": ("a373ccb4c1c0b61027ed06ad7441882f", True, "{postgres=X/postgres}"),
    "zeus_selftest_mistral()": ("0a484f660183c11e850f90b5c45c2ed7", True, "{postgres=X/postgres,service_role=X/postgres}"),
}
GATE = "coalesce((zeus_modellanslutning_gate_intern_279(ws, %s.provider, %s.model) ->> 'allowed')::boolean, false)"


def definitioner(sql):
    """Varje CREATE OR REPLACE FUNCTION ... $function$ i filen, ordagrant som pg_get_functiondef skriver dem (med den
    avslutande radbrytningen; semikolonet står på egen rad): namn -> text."""
    ut = {}
    for m in re.finditer(r"^CREATE OR REPLACE FUNCTION public\.(\w+)\(.*?^AS \$function\$\n.*?\$function\$\n(?=;\n)", sql, re.S | re.M):
        ut[m.group(1)] = m.group(0)
    return ut


def md5(t):
    return hashlib.md5(t.encode("utf-8")).hexdigest()


NYA = definitioner(MIG)
GAMLA = definitioner(ATER)


def tabell(sql, tag):
    """(sig, kand, egen, secdef, acl) ur kontrollblocket."""
    blk = sql.split("do $%s$" % tag, 1)[1].split("end $%s$;" % tag, 1)[0]
    return re.findall(r"\('([^']+)', '([0-9a-f]{32})', '([0-9a-f]{32})', (true|false), '([^']+)'\)", blk)


class Migration325(unittest.TestCase):
    def test_tolv_funktioner_samma_signatur_och_huvud(self):
        namn = [s.split("(")[0] for s in DRIFT]
        self.assertEqual(sorted(NYA), sorted(namn))
        self.assertEqual(sorted(GAMLA), sorted(namn))
        for sig, (_, secdef, _) in DRIFT.items():
            n = sig.split("(")[0]
            for d in (NYA[n], GAMLA[n]):
                huvud = d.split("AS $function$", 1)[0]
                self.assertEqual(" SECURITY DEFINER\n" in huvud, secdef, sig)
                self.assertIn(" SET search_path TO 'public'\n", huvud)
            # Samma huvud (signatur, returtyp, språk, security, search_path) före och efter.
            self.assertEqual(NYA[n].split("AS $function$", 1)[0], GAMLA[n].split("AS $function$", 1)[0])
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_inga_smatak_252", "zeus_selftest_budget",
                                              "zeus_selftest_modellval_uppgift", "zeus_selftest_modellval_anropbar",
                                              "zeus_selftest_agentaktivitet_221", "zeus_selftest_incidenter_261",
                                              "zeus_selftest_beteende_262", "zeus_selftest_reservation_264",
                                              "zeus_selftest_styrkontrakt", "zeus_selftest_mistral"])

    def test_aterstallningen_ar_exakt_driftens_kallor(self):
        for sig, (drift, _, _) in DRIFT.items():
            self.assertEqual(md5(GAMLA[sig.split("(")[0]]), drift, sig)

    def test_kallkontrollen_fore_allt(self):
        fore = MIG[:MIG.index("CREATE OR REPLACE FUNCTION")]
        self.assertTrue(fore.split("\ndo $kalla325$", 1)[0].lstrip().startswith("--"))
        rader = tabell(MIG, "kalla325")
        self.assertEqual(len(rader), 12)
        for sig, kand, egen, secdef, acl in rader:
            drift, sd, a = DRIFT[sig]
            self.assertEqual((kand, secdef, acl), (drift, "true" if sd else "false", a))
            self.assertEqual(egen, md5(NYA[sig.split("(")[0]]))
        for text in ("md5(pg_get_functiondef(p.oid))", "if d is distinct from f.kand and d is distinct from f.egen then",
                     "pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = f.acl and p.prosecdef = f.secdef",
                     "p.proconfig = array['search_path=public']", "okänd källa för %", "; ingenting ändrat"):
            self.assertIn(text, fore)
        for rad in re.findall(r"raise exception '([^']*)'", fore):
            self.assertTrue(rad.startswith("zeus_spärr: 325: "), rad)
        efter = MIG.split("do $efter325$", 1)[1]
        self.assertEqual(len(tabell(MIG, "efter325")), 12)
        self.assertIn("md5(pg_get_functiondef(p.oid)) = f.egen", efter)
        # Återställningen: samma kontroll åt andra hållet.
        for sig, kand, egen, _, _ in tabell(ATER, "ater325"):
            self.assertEqual((kand, egen), (md5(NYA[sig.split("(")[0]]), DRIFT[sig][0]))
        self.assertLess(ATER.index("do $ater325$"), ATER.index("CREATE OR REPLACE FUNCTION"))

    def test_inga_destruktiva_ord_ingen_transaktionskontroll_ingen_dynamisk_sql(self):
        self.assertEqual(z.destruktiva_rader(MIG), [])
        self.assertEqual(z.transaktionskontroll(MIG), [])
        self.assertEqual(z.transaktionskontroll(ATER), [])
        # Ingen ny EXECUTE: varje EXECUTE-sats står redan i driftens definitioner (253:s test kör två fasta satser).
        kod = lambda s: re.sub(r"'[^']*'", "''", s)
        self.assertEqual(len(re.findall(r"\bexecute\b", kod(MIG), re.I)), len(re.findall(r"\bexecute\b", kod(ATER), re.I)))
        self.assertIsNone(re.search(r"\bexecute\b", kod(MIG[:MIG.index("CREATE OR REPLACE FUNCTION")]), re.I))
        self.assertIsNone(re.search(r"^\s*(grant|revoke|alter|create (table|policy|trigger|view))\b", MIG, re.I | re.M))
        self.assertEqual(ip.klassa(MIG)[1], [])
        self.assertEqual(ip.klassa(ATER)[1], [])
        # Återställningen återger driftens tömning av takt-larmen (252) och rättighetsnamnen i 253:s test 16 ordagrant.
        self.assertEqual([r.strip() for _, r in z.destruktiva_rader(ATER)], [
            "delete from zeus_agarbeslut where fragat_av = 'takt_larm';  -- återrullas; provet börjar utan larm",
            "delete from zeus_agarbeslut where fragat_av = 'takt_larm';",
            "or has_table_privilege(k, detalj, 'delete') or has_table_privilege(k, detalj, 'truncate') then"])

    def test_andringarna(self):
        g = NYA["zeus_gr_test_anrop"]
        self.assertIn("and " + GATE % ("q", "q"), g)
        self.assertIn("and " + GATE % ("p", "p"), g)
        s252 = NYA["zeus_selftest_inga_smatak_252"]
        self.assertIn("and " + GATE % ("x", "x"), s252)
        self.assertEqual(s252.count("update zeus_agarbeslut set fragat_av = 'takt_larm_undanlagd' where fragat_av = 'takt_larm';"), 2)
        b = NYA["zeus_selftest_budget"]
        self.assertIn("update zeus_installningar set varde = '100000' where nyckel in ('boardos.manadstak_sek', 'budget.manadstak_totalt_sek');", b)
        self.assertLess(b.index("'boardos.manadstak_sek'"), b.index("insert into board_ledger"))
        self.assertIn("and " + GATE % ("p", "p"), b)
        undan = "update zeus_modellanslutningar set access_path = 'selftest325:' || access_path"
        u = NYA["zeus_selftest_modellval_uppgift"]
        self.assertIn("values ('anthropic', 'selftest-325-dyr', 'topp', 2000, 10000, true, 'selftest 325');", u)
        self.assertLess(u.index(undan), u.index("perform zeus_testhjalp_projekt_nycklar();"))
        self.assertLess(u.index("'selftest-325-dyr'"), u.index("perform zeus_testhjalp_projekt_nycklar();"))
        a = NYA["zeus_selftest_modellval_anropbar"]
        self.assertLess(a.index("update zeus_secrets set aktiv = false where workspace_id = ws and aktiv;"), a.index(undan))
        # 303 kan köras om ovanpå 325 (dess ankare står kvar).
        self.assertIn("'instantly', 'selftest 190'", a)
        self.assertIn("t0 timestamptz := now() + interval '1 year';", NYA["zeus_selftest_agentaktivitet_221"])
        r = NYA["zeus_fore261_selftest_beslutsrouting_253"]
        self.assertNotIn("zeus_mandat_aktivt('merge')", r)
        self.assertIn("and bka.beslut_ref like 'docs/zeus/AUTONOMI.md BK-A%' order by bka.id desc limit 1);", r)
        self.assertIn("where d.privilege_type not in ('SELECT', 'INSERT', 'UPDATE', 'REFERENCES', 'TRIGGER', 'MAINTAIN')", r)
        i = NYA["zeus_selftest_incidenter_261"]
        self.assertEqual(i.count("and not (id = any(v_fore325)) and not coalesce(project_id = any(v_riktiga325), false))"), 13)
        self.assertLess(i.index("v_riktiga325 := array(select bp.id from board_projects bp);"), i.index("zeus_ide_skapa("))
        # Nattpasset 377b8caa: klassa-modellen genom kortgrinden (262 och 264), styrkontraktets reserverade rad likaså,
        # och mistral-provet lägger arbetsytans kort undan.
        self.assertEqual(NYA["zeus_selftest_beteende_262"].count("and " + GATE.replace("(ws,", "(v_ws,") % ("z", "z")), 1)
        self.assertEqual(NYA["zeus_selftest_reservation_264"].count("and " + GATE.replace("(ws,", "(v_ws,") % ("z", "z")), 8)
        self.assertNotIn("where z.klass = 'klassa' order by z.ordning limit 1;", NYA["zeus_selftest_reservation_264"])
        sk = NYA["zeus_selftest_styrkontrakt"]
        self.assertEqual(sk.count("and " + GATE % ("p", "p")), 1)
        self.assertLess(sk.index("and " + GATE % ("p", "p")), sk.index("returning id into lid;"))
        mi = NYA["zeus_selftest_mistral"]
        self.assertLess(mi.index("array_remove(tillatna_leverantorer, 'mistral')"), mi.index(undan))
        self.assertIn("or secret_group in (select s.grupp_id from zeus_secrets s where s.workspace_id = ws and s.aktiv));", mi)
        self.assertLess(mi.index(undan), mi.index("'selftest-mistral'"))
        # 269:s återställning ersätter fortfarande sin text i 261 (resten blir giltig SQL).
        self.assertEqual(i.count("from zeus_agarbeslut where status = 'vantar' and coalesce(bunt, '') not like 'utredning269:%'"), 13)
        # Allt annat är ordagrant driftens: bara de uppräknade raderna skiljer.
        for n in NYA:
            self.assertNotEqual(NYA[n], GAMLA[n])

    def test_las_stor_223_rors_inte(self):
        self.assertNotIn("las_stor_223", re.sub(r"(?m)^--.*$", "", MIG))

    def test_kedjan_och_provet(self):
        self.assertIn('if [ "$(basename "$f")" = "325_robusta_sjalvtester.sql" ]; then m325="$f"; continue; fi', KEDJA)
        self.assertIn('elif ! sh "$DIR/robusta_sjalvtester_325.sh" "$DB" "$m303"; then', KEDJA)
        self.assertLess(KEDJA.index('sh "$DIR/natt_isolering_322.sh"'), KEDJA.index('sh "$DIR/robusta_sjalvtester_325.sh"'))
        # 325 skjuts upp efter 303 (326 kommer efter 325, se test_migration_326).
        self.assertLess(ip.SELFTEST_UPPSKJUTNA.index("303_leverantorsborttag_516.sql"),
                        ip.SELFTEST_UPPSKJUTNA.index("325_robusta_sjalvtester.sql"))
        bas = [f for f in ip.bas_ordning(str(ROOT), 325, "325_robusta_sjalvtester.sql") if f]
        self.assertIn("supabase/migrations/303_leverantorsborttag_516.sql", bas)
        self.assertNotIn("supabase/migrations/325_robusta_sjalvtester.sql", bas)
        for sig, (drift, _, _) in DRIFT.items():
            self.assertIn("%s:%s" % (sig.split("(")[0], drift), PROV)
            self.assertIn("%s:%s" % (sig.split("(")[0], md5(NYA[sig.split("(")[0]])), PROV)
        for text in ("supabase/migrations/325_robusta_sjalvtester.sql", "supabase/rollback/325_robusta_sjalvtester.sql",
                     "robusta_sjalvtester_325_driftlage.sql", "grant delete on zeus_mandat to anon",
                     "grant truncate on zeus_arende to authenticated", "echo 'antal 7'",
                     "granskning inga_smatak_252 projekt_tillagg projektbygge budget modellval_uppgift modellval_anropbar agentaktivitet_221 beslutsrouting_253 incidenter_261 utredning_till_beslut_269 beteende_262 reservation_264 styrkontrakt mistral "):
            self.assertIn(text, PROV)
        self.assertEqual(len(re.findall(r"^okand ", PROV, re.M)), 4)
        for text in ("'claude-fable-5-1', 'koda-stor', 'unavailable'", "'gemini-3.8-flash', 'koda-liten', 'reconcile'",
                     "nyckel = 'boardos.manadstak_sek'", "'drift 325: månadens förbrukning', wz, 'cancelled', 1115",
                     "values (822, 'kimi'", "'Automerge inom kvalitetsgränsen'", "'Drift 325 baslinje'",
                     "(wz, 'mistral', 'mistral-small-2603', 'skriva', 'reconcile')",
                     "update zeus_routing set provider = 'mistral', model = 'mistral-small-2603' where klass = 'klassa' and ordning = 1;"):
            self.assertIn(text, LAGE)

    def test_status(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        self.assertNotEqual("325" in status["ej_i_drift"], "325" in status["i_drift"])
        ordning = status["driftordning"]["325"]
        self.assertTrue(ordning.startswith("Kräver 046, 052, 143, 145, 157, 163, 199, 200, 221, 252, 253, 261, 262, 264, 269, 271, 273, 279 och 303, som är i drift."))
        for text in ("Advisors väntas bli 23/0/160/1 från 23/0/160/1", "Återställning: supabase/rollback/325_robusta_sjalvtester.sql",
                     "las_stor_223 ändras inte"):
            self.assertIn(text, ordning)
        krav = {"046", "052", "143", "145", "157", "163", "199", "200", "221", "252", "253", "261", "262", "264", "269", "271",
                "273", "279", "303"}
        self.assertEqual(set(z.forutsattningar("325", MIG, status)), krav)
        self.assertTrue(krav <= set(status["i_drift"]))
        drift_ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))
        if "325" in drift_ja["migrationer"]:
            self.assertEqual(drift_ja["migrationer"]["325"]["sql_sha256"], hashlib.sha256(MIG_FIL.read_bytes()).hexdigest())
        else:
            self.assertIn("325", status["ej_i_drift"])
            self.assertTrue(ordning.endswith("Ej i drift; drift-ja saknas i DRIFT_JA.json."))


if __name__ == "__main__":
    unittest.main()
