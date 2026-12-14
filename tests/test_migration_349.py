"""349: molnets dispatch skickar körningens tidsgräns (timeout_min) till zeus-project-build.yml (uppföljning av #1002).
Statiska prov av migrationen, återställningen, listorna och driftspärren; databasprovet är
tests/db/moln_dispatch_timeout_349.sh.

Driftspärren: GitHub nekar en workflow_dispatch med en indata som workflowet inte har. 349 får därför inte gå i drift
förrän #1002 (indata timeout_min i .github/workflows/zeus-project-build.yml) är mergad. Workflowprovet hoppas över med
ett tydligt meddelande så länge indatan saknas på main, men provet av spärren fäller CI om 349 står i DRIFT_JA.json
eller under i_drift i STATUS.json utan indatan."""
import difflib
import json
import re
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(ROOT / "scripts"))
from scripts import zeus_drift_godkand as z  # noqa: E402
import isolerat_prov as ip  # noqa: E402

MIG_NAMN = "349_moln_dispatch_timeout.sql"
MIG = (ROOT / "supabase/migrations" / MIG_NAMN).read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback" / MIG_NAMN).read_text(encoding="utf-8")
M188 = (ROOT / "supabase/migrations/188_moln_projektbygge.sql").read_text(encoding="utf-8")
M207 = (ROOT / "supabase/migrations/207_tidsestimat.sql").read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/moln_dispatch_timeout_349.sh").read_text(encoding="utf-8")
WF_BYGGE = ROOT / ".github/workflows/zeus-project-build.yml"
WF_MOLN = ROOT / ".github/workflows/zeus-cloud-run.yml"

# md5 av pg_get_functiondef i en PG16-kedja (188 i drift; ingen senare migration ersätter dispatch).
MD5_188 = "f973ad441b380ff2f0cc3e457a1ec0c7"
MD5_349 = {"zeus_moln_dispatch": "623e293888efc99593bd14cf1681fdd0",
           "zeus_moln_dispatch_inputs": "aeef7853d5ae944c60efe3c239207aab",
           "zeus_selftest_moln_dispatch_timeout_349": "21032e1b7262d7f79bb3fdd987a2eeca"}
HUVUD = ("CREATE OR REPLACE FUNCTION public.zeus_moln_dispatch(p_korning uuid)\n RETURNS boolean\n LANGUAGE plpgsql\n"
         " SECURITY DEFINER\n SET search_path TO 'public'\nAS $function$\n")
SIG_188 = ("create or replace function zeus_moln_dispatch(p_korning uuid)\n"
           "returns boolean language plpgsql security definer set search_path = public as $$\n")
RAD_188 = "          jsonb_build_object('ref', 'main', 'inputs', jsonb_build_object('korning_id', p_korning::text)),"
RAD_349 = "          jsonb_build_object('ref', 'main', 'inputs', zeus_moln_dispatch_inputs(p_korning, v_flode)),"
SPARR = "349 kräver timeout_min i zeus-project-build.yml (#1002)"


def dispatch_inputs(path):
    """Namnen på workflow_dispatch.inputs i ett workflow, lästa rad för rad (utan YAML-bibliotek)."""
    if not path.is_file():
        return None
    rader = path.read_text(encoding="utf-8").splitlines()
    namn, i = [], 0
    while i < len(rader) and not re.match(r"^\s+workflow_dispatch:\s*$", rader[i]):
        i += 1
    if i == len(rader):
        return None
    bas = len(rader[i]) - len(rader[i].lstrip())
    i += 1
    while i < len(rader) and not re.match(r"^\s+inputs:\s*$", rader[i]):
        if rader[i].strip() and len(rader[i]) - len(rader[i].lstrip()) <= bas:
            return []
        i += 1
    if i == len(rader):
        return []
    indrag = None
    for rad in rader[i + 1:]:
        if not rad.strip() or rad.lstrip().startswith("#"):
            continue
        d = len(rad) - len(rad.lstrip())
        if d <= len(rader[i]) - len(rader[i].lstrip()):
            break
        if indrag is None:
            indrag = d
        if d == indrag:
            m = re.match(r"^\s+([A-Za-z0-9_-]+):\s*$", rad)
            if m:
                namn.append(m.group(1))
    return namn


def block(sql, namn):
    """CREATE OR REPLACE FUNCTION public.<namn>( ... $function$; som pg_get_functiondef skriver den."""
    m = re.search(r"^CREATE OR REPLACE FUNCTION public\.%s\(.*?\$function\$;\n" % namn, sql, re.S | re.M)
    return m.group(0)


def kod(sql):
    return re.sub(r"'[^']*'", "''", re.sub(r"(?m)--.*$", "", sql))


def utan_kroppar(sql):
    sql = re.sub(r"(?ms)^CREATE OR REPLACE FUNCTION .*?\$function\$;\n", "", sql)
    return re.sub(r"(?ms)^create or replace function .*? as \$\$\n.*?^(end )?\$\$;\n", "", sql)


class Driftsparr(unittest.TestCase):
    """349 skickar timeout_min; utan indatan i workflowet nekar GitHub varje projektbygge (HTTP 422)."""

    def test_workflowet_har_indatan_timeout_min(self):
        inputs = dispatch_inputs(WF_BYGGE)
        self.assertIsNotNone(inputs, "zeus-project-build.yml saknar workflow_dispatch")
        self.assertIn("korning_id", inputs)
        if "timeout_min" not in inputs:
            self.skipTest("DRIFTSPÄRR 349: .github/workflows/zeus-project-build.yml på den här grenen saknar indata "
                          "timeout_min (#1002 är inte mergad). 349 får inte driftsättas förrän #1002 är mergad; "
                          "GitHub nekar en workflow_dispatch med en okänd indata.")
        text = WF_BYGGE.read_text(encoding="utf-8")
        # #1002: default 215 och taket 1..215; 349 skickar Zeus egen tidsgräns, som enligt 207 är 30..215.
        self.assertRegex(text, r"(?m)^\s+default:\s*215\s*$")
        self.assertIn("inputs.timeout_min", text)

    def test_ingen_drift_utan_indatan(self):
        """Spärren: så länge indatan saknas får 349 inte stå i DRIFT_JA.json eller under i_drift. Hoppas aldrig över."""
        har = "timeout_min" in (dispatch_inputs(WF_BYGGE) or [])
        ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))["migrationer"]
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        if not har:
            self.assertFalse("349" in ja, SPARR)
            self.assertFalse("349" in status["i_drift"], SPARR)
        # Villkoret står i migrationens huvud och i driftordningen, så att den som för in drift-ja ser det.
        self.assertIn("DRIFTSPÄRR: 349 får INTE driftsättas förrän PR #1002 är mergad", MIG)
        self.assertIn("Driftsätts inte förrän PR #1002 är mergad", status["driftordning"]["349"])

    def test_molnkorningen_far_ingen_ny_indata(self):
        """zeus-cloud-run.yml har korning_id och den valfria projekt (byggare 4, default ''); 349 skickar timeout_min
        bara till projektbygget. En valfri indata som dispatchen inte skickar avvisas inte av GitHub."""
        self.assertEqual(dispatch_inputs(WF_MOLN), ["korning_id", "projekt"])
        self.assertRegex(WF_MOLN.read_text(encoding="utf-8"),
                         r"(?m)^      projekt:\n        description: .+\n        required: false\n        default: ''\n")
        f = MIG[MIG.index("create or replace function public.zeus_moln_dispatch_inputs("):]
        f = f[:f.index("\n$$;\n")]
        self.assertIn("case when p_flode = 'zeus-project-build.yml'", f)
        self.assertIn("else jsonb_build_object('korning_id', p_korning::text) end", f)
        self.assertEqual(f.count("'timeout_min'"), 1)
        self.assertIn("'timeout_min', zeus_moln_korning_timeout_min(p_korning)::text)", f)

    def test_parsern(self):
        self.assertEqual(dispatch_inputs(ROOT / "finns-inte.yml"), None)
        text = ("on:\n  workflow_dispatch:\n    inputs:\n      korning_id:\n        type: string\n"
                "      # kommentar\n      timeout_min:\n        default: 215\npermissions:\n  contents: read\n")
        with tempfile.TemporaryDirectory() as d:
            tmp = Path(d) / "wf.yml"
            tmp.write_text(text, encoding="utf-8")
            self.assertEqual(dispatch_inputs(tmp), ["korning_id", "timeout_min"])
            tmp.write_text(text.replace("      timeout_min:\n        default: 215\n", ""), encoding="utf-8")
            self.assertEqual(dispatch_inputs(tmp), ["korning_id"])


class Migration349(unittest.TestCase):
    def test_kallkontroll_fore_andring(self):
        forsta = min(MIG.index(x) for x in ("CREATE OR REPLACE FUNCTION", "create or replace function"))
        self.assertLess(MIG.index("do $kalla349$"), forsta)
        kalla = MIG[MIG.index("do $kalla349$"):MIG.index("end $kalla349$;")]
        self.assertIn("'%s'" % MD5_188, kalla)
        for d in MD5_349.values():
            self.assertIn("'%s'" % d, kalla)
            self.assertIn("'%s'" % d, ATER)
        self.assertIn("'%s'" % MD5_188, ATER)
        self.assertIn("p.proacl::text = '{postgres=X/postgres}' and p.prosecdef", kalla)
        self.assertIn("p.provolatile = 'v' and p.proconfig = array['search_path=public']", kalla)
        self.assertNotIn("@@", MIG + ATER)
        forsta_a = min(ATER.index(x) for x in ("CREATE OR REPLACE FUNCTION", "drop function"))
        self.assertLess(ATER.index("do $kalla349r$"), forsta_a)
        efter = MIG[MIG.index("do $efter349$"):]
        for d in MD5_349.values():
            self.assertIn("'%s'" % d, efter)
        self.assertIn("if st.alla <> 5 or st.gron <> 5 then", efter)
        for roll in ("anon", "authenticated", "service_role"):
            self.assertIn("has_function_privilege('%s', 'public.zeus_selftest_moln_dispatch_timeout_349()', 'execute')" % roll, efter)

    def test_dispatch_ar_188_med_en_rad_andrad(self):
        """Den senaste definitionen av dispatch är 188:s (172 ersattes av 188; ingen senare migration ersätter den)."""
        defs = [p.name for p in sorted((ROOT / "supabase/migrations").glob("[0-9][0-9][0-9]_*.sql"))
                if re.search(r"(?i)create\s+(or\s+replace\s+)?function\s+(public\.)?zeus_moln_dispatch\s*\(",
                             p.read_text(encoding="utf-8"))]
        self.assertEqual(defs, ["172_moln_kokopplad_start.sql", "188_moln_projektbygge.sql", MIG_NAMN])
        i = M188.index(SIG_188) + len(SIG_188)
        kropp188 = M188[i:M188.index("$$;", i)]
        fore, efter = block(ATER, "zeus_moln_dispatch"), block(MIG, "zeus_moln_dispatch")
        self.assertTrue(fore.startswith(HUVUD) and efter.startswith(HUVUD))
        self.assertEqual(fore[len(HUVUD):-len("$function$;\n")], kropp188)
        rader = list(difflib.ndiff(fore.splitlines(), efter.splitlines()))
        self.assertEqual([r[2:] for r in rader if r.startswith("- ")], [RAD_188])
        self.assertEqual([r[2:] for r in rader if r.startswith("+ ")], [RAD_349])
        # Samma rättigheter som 188.
        self.assertIn("revoke all on function zeus_moln_dispatch(uuid) from public, anon, authenticated, service_role;", M188)
        self.assertIn("revoke all on function public.zeus_moln_dispatch(uuid) from public, anon, authenticated, service_role;", MIG)
        self.assertIn("revoke all on function public.zeus_moln_dispatch(uuid) from public, anon, authenticated, service_role;", ATER)

    def test_tidsgransen_ar_207s(self):
        """timeout_min är zeus_moln_korning_timeout_min (207): max(30, tid_tak + 15), tid_tak högst 200, alltså 30..215."""
        self.assertIn("create or replace function zeus_moln_korning_timeout_min(p_korning uuid)", M207)
        self.assertIn("least(200, ceil(p_godkand * 1.2))", M207)
        self.assertIn("zeus_tid_tak_min(o.godkand_min)::int + 15", M207)
        self.assertIn("create or replace function zeus_moln_timeout_min() returns int language sql immutable as $$ select 30 $$;",
                      (ROOT / "supabase/migrations/172_moln_kokopplad_start.sql").read_text(encoding="utf-8"))

    def test_inget_utanfor_uppdraget(self):
        skapade = re.findall(r"(?im)^create or replace function (?:public\.)?([a-z0-9_]+)\(", MIG)
        self.assertEqual(sorted(skapade), sorted(MD5_349))
        k = kod(utan_kroppar(MIG)).lower()
        self.assertNotIn("create or replace function", k)
        for ord_ in ("create table", "alter table", "alter function", "create trigger", "drop ", "grant ", "delete from",
                     "truncate", "cron.", "insert into", "update ", "create index"):
            self.assertNotIn(ord_, k, ord_)
        self.assertEqual(re.findall(r"(?im)^revoke .*$", MIG), [
            "revoke all on function public.zeus_moln_dispatch_inputs(uuid, text) from public, anon, authenticated, service_role;",
            "revoke all on function public.zeus_moln_dispatch(uuid) from public, anon, authenticated, service_role;",
            "revoke all on function public.zeus_selftest_moln_dispatch_timeout_349() from public, anon, authenticated, service_role;"])
        hj = MIG[MIG.index("create or replace function public.zeus_moln_dispatch_inputs("):MIG.index("-- ====", MIG.index("2. dispatchens inputs") + 40)]
        self.assertIn("returns jsonb language sql stable set search_path = public as $$", hj)
        self.assertNotRegex(hj.lower(), r"security definer")
        st = MIG[MIG.index("create or replace function public.zeus_selftest_moln_dispatch_timeout_349()"):MIG.index("do $efter349$")]
        self.assertNotRegex(kod(st).lower(), r"security definer")
        for namn in ("zeus_moln_workflow", "zeus_moln_korning_timeout_min", "zeus_moln_order_timeout_min", "zeus_moln_begar_intern",
                     "zeus_moln_begar_bygge_intern", "zeus_moln_svep", "zeus_moln_klar"):
            self.assertNotRegex(MIG + ATER, r"(?i)create (or replace )?function (public\.)?%s\(" % namn)

    def test_aterstallningen(self):
        k = kod(utan_kroppar(ATER)).lower()
        self.assertNotIn("create or replace function", k)
        for ord_ in ("delete from", "truncate", "update ", "insert into", "drop table", "alter "):
            self.assertNotIn(ord_, k, ord_)
        self.assertEqual(re.findall(r"(?m)^drop function.*$", ATER),
                         ["drop function if exists public.zeus_selftest_moln_dispatch_timeout_349();",
                          "drop function if exists public.zeus_moln_dispatch_inputs(uuid, text);"])
        # Dispatch ersätts före borttagningen av hjälpfunktionen (filen tål körning utan -1).
        self.assertLess(ATER.index("CREATE OR REPLACE FUNCTION public.zeus_moln_dispatch"),
                        ATER.index("drop function if exists public.zeus_moln_dispatch_inputs"))
        self.assertNotIn("zeus_moln_dispatch_inputs(p_korning", block(ATER, "zeus_moln_dispatch"))

    def test_sjalvtestet(self):
        st = MIG[MIG.index("create or replace function public.zeus_selftest_moln_dispatch_timeout_349()"):MIG.index("do $efter349$")]
        self.assertIn("returns table (test text, ok boolean, detalj text)\nlanguage plpgsql set search_path = public as $$", st)
        self.assertEqual(len(re.findall(r"^    '[1-5]\. ", st, re.M)), 5)
        # Inget HTTP-anrop: dispatch anropas en gång, med zeus.moln_dispatch_av satt först i samma block.
        self.assertEqual(st.count("zeus_moln_dispatch(k)"), 1)
        self.assertLess(st.index("perform set_config('zeus.moln_dispatch_av', '1', true);"), st.index("zeus_moln_dispatch(k)"))
        self.assertNotIn("net.", st)
        self.assertNotIn("vault", st)
        self.assertIn("raise exception '%', rulla;", st)
        self.assertIn("rulla constant text := 'zeus_selftest_rollback';", st)
        self.assertIn("inp ->> 'timeout_min' <> zeus_moln_korning_timeout_min(k)::text", st)
        self.assertIn("(inp ->> 'timeout_min')::int not between 1 and 215", st)
        m322 = (ROOT / "supabase/migrations/322_natt_isolering.sql").read_text(encoding="utf-8")
        self.assertIn("p.proname like 'zeus\\_selftest\\_%'", m322)

    def test_ordningen_och_listorna(self):
        u = ip.SELFTEST_UPPSKJUTNA
        # 350 (#1010) kom till main före 349 och står sist; 349 ska stå närmast före, efter alla lägre nummer.
        self.assertIn(MIG_NAMN, u)
        i = u.index(MIG_NAMN)
        self.assertTrue(all(x[:3] < "349" for x in u[:i]), u)
        self.assertTrue(all(x[:3] > "349" for x in u[i + 1:]), u)
        self.assertIn('if [ "$(basename "$f")" = "349_moln_dispatch_timeout.sql" ]; then m349="$f"; continue; fi', KEDJA)
        self.assertIn('elif ! sh "$DIR/moln_dispatch_timeout_349.sh" "$DB"; then echo "prov 349 misslyckades" >&2; fail=1; fi', KEDJA)
        self.assertLess(KEDJA.index('sh "$DIR/nattprov_348.sh" "$DB"'), KEDJA.index('sh "$DIR/moln_dispatch_timeout_349.sh" "$DB"'))
        self.assertTrue(KEDJA.endswith("\nexit $fail\n"))
        self.assertFalse(MIG.startswith("-- körs efter:"))
        for f in ("legacy_pass_probe.py", "real_suite_probe.py"):
            t = (ROOT / "docs/reviews/nightly-isolation-2026-11-15" / f).read_text(encoding="utf-8")
            listor = re.findall(r"[({]276, ?279,[0-9, ]*[)}]", t)
            self.assertTrue(listor, f)
            for lista in listor:
                nr = re.findall(r"\d{3}", lista)
                self.assertIn("349", nr, (f, lista))
                self.assertTrue(all(x > "349" for x in nr[nr.index("349") + 1:]), (f, lista))
        bas = [f for f in ip.bas_ordning(str(ROOT), 999) if f]
        self.assertIn("supabase/migrations/" + MIG_NAMN, bas)
        self.assertTrue(all(x.rsplit("/", 1)[-1][:3] > "349" for x in bas[bas.index("supabase/migrations/" + MIG_NAMN) + 1:]), bas[-3:])

    def test_status_reservation_och_driftordning(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        self.assertNotEqual("349" in status["ej_i_drift"], "349" in status["i_drift"])
        text = status["driftordning"]["349"]
        for ord_ in ("#1002", "timeout_min", "tests/db/moln_dispatch_timeout_349.sh", "supabase/rollback/349_moln_dispatch_timeout.sql",
                     MD5_188[:8], MD5_349["zeus_moln_dispatch"][:8], "Advisors"):
            self.assertIn(ord_, text)
        self.assertEqual(z.forutsattningar("349", MIG, status), ["188", "207"])
        for nr in ("188", "207"):
            self.assertIn(nr, status["i_drift"])
        self.assertEqual(z.transaktionskontroll(MIG), [])
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_moln_dispatch_timeout_349"])
        res = json.loads((ROOT / "docs/zeus/RESERVATIONER.json").read_text(encoding="utf-8"))
        rad = [m for m in res["migrationer"] if m["nummer"] == 349]
        self.assertEqual(len(rad), 1)
        self.assertEqual((rad[0]["agare"], rad[0]["gren"]), ("claude", "claude/moln-dispatch-timeout"))
        self.assertIn(rad[0]["status"], ("reserverad", "oppen", "mergad", "i_drift"))
        upp = [x for x in res["uppdrag"] if x["id"] == "moln-dispatch-timeout-20261121"]
        self.assertEqual(len(upp), 1)
        self.assertEqual((upp[0]["byggare"], upp[0]["gren"]), ("claude", "claude/moln-dispatch-timeout"))

    def test_dbprovet(self):
        self.assertEqual(len(re.findall(r"^stopp ", PROV, re.M)), 3)
        self.assertEqual(len(re.findall(r"^mutera ", PROV, re.M)), 5)
        for t in ('MD5_188=\'%s\'' % MD5_188, 'MD5_349=\'%s\'' % MD5_349["zeus_moln_dispatch"], 'echo \'prov 349: ok\'',
                  '$Q -1 -d "$DB" -f "$A349"', '"timeout_min": "63"', 'test "$t" = " 5/5 5/5"'):
            self.assertIn(t, PROV)
        # Stubben av net.http_post finns bara i provets kopia, i en transaktion som rullas tillbaka.
        i = PROV.index("create function net.http_post(")
        self.assertLess(PROV.rindex("\nbegin;\n", 0, i), i)
        self.assertLess(i, PROV.index("\nrollback;\nSQL\n", i))


if __name__ == "__main__":
    unittest.main()
