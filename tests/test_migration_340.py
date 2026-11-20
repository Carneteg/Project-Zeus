"""340: utredningens mål citerar ärendet utan hakparentesmärkningar, och ett ärende som felar stoppar inte svepet.
Statiska prov av migrationen, återställningen och listorna; databasprovet är tests/db/utredning_markering_340.sh."""
import difflib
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

MIG_NAMN = "340_utredning_markering.sql"
MIG = (ROOT / "supabase/migrations" / MIG_NAMN).read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback" / MIG_NAMN).read_text(encoding="utf-8")
M261 = (ROOT / "supabase/migrations/261_incidenter_utreds.sql").read_text(encoding="utf-8")
M269 = (ROOT / "supabase/migrations/269_utredning_till_beslut.sql").read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/utredning_markering_340.sh").read_text(encoding="utf-8")

# md5 av pg_get_functiondef, lästa med SELECT i drift 2026-11-20 (lika i en PG16-kedja).
MD5_DRIFT = {"zeus_utredning_mal": "93878d7d73d7c92f59ebec56dbb7f72a", "zeus_utredning_svep": "183d3ed3cbe5e9449327f82766df9643"}
# Efter 340 (PG16; databasprovet prövar dem mot databasen).
MD5_340 = {"zeus_utredning_mal": "b24725c284e773c21b70aae38fe04db3", "zeus_utredning_svep": "d311b7fdba3d120df45b9ca3f47df821",
           "zeus_selftest_utredning_markering_340": "b48c5d01cbe761279658598699e8af09"}


def block(sql, namn):
    """CREATE OR REPLACE FUNCTION public.<namn>( ... $function$; som pg_get_functiondef skriver den."""
    m = re.search(r"^CREATE OR REPLACE FUNCTION public\.%s\(.*?\$function\$;\n" % namn, sql, re.S | re.M)
    return m.group(0)


def kod(sql):
    return re.sub(r"'[^']*'", "''", re.sub(r"(?m)--.*$", "", sql))


def utan_kroppar(sql):
    """Filen utan funktionskropparna (de ersatta funktionernas egna satser räknas inte som migrationens)."""
    sql = re.sub(r"(?ms)^CREATE OR REPLACE FUNCTION .*?\$function\$;\n", "", sql)
    return re.sub(r"(?ms)^create or replace function .*? as \$\$\n.*?^end \$\$;\n", "", sql)


def andrade(fore, efter):
    rader = list(difflib.ndiff(fore.splitlines(), efter.splitlines()))
    return [r[2:] for r in rader if r.startswith("- ")], [r[2:] for r in rader if r.startswith("+ ")]


class Migration340(unittest.TestCase):
    def test_kallkontroll_fore_andring(self):
        forsta = min(MIG.index(x) for x in ("CREATE OR REPLACE FUNCTION", "create or replace function"))
        self.assertLess(MIG.index("do $kalla340$"), forsta)
        kalla = MIG[MIG.index("do $kalla340$"):MIG.index("end $kalla340$;")]
        for namn in MD5_DRIFT:
            self.assertIn("'%s'" % MD5_DRIFT[namn], kalla, namn)
            self.assertIn("'%s'" % MD5_340[namn], kalla, namn)
            self.assertIn("'%s'" % MD5_340[namn], ATER, namn)
            self.assertIn("'%s'" % MD5_DRIFT[namn], ATER, namn)
        self.assertIn("'%s'" % MD5_340["zeus_selftest_utredning_markering_340"], kalla)
        self.assertIn("'%s'" % MD5_340["zeus_selftest_utredning_markering_340"], ATER)
        self.assertIn("p.proacl::text = f.acl and p.prosecdef = f.secdef", kalla)
        self.assertIn("p.proconfig = array['search_path=public']", kalla)
        self.assertNotIn("@@", MIG + ATER)
        forsta_a = min(ATER.index(x) for x in ("CREATE OR REPLACE FUNCTION", "drop function"))
        self.assertLess(ATER.index("do $kalla340r$"), forsta_a)
        # Efterkontrollen: 340:s källor, ACL och ett grönt självtest.
        efter = MIG[MIG.index("do $efter340$"):]
        for d in MD5_340.values():
            self.assertIn("'%s'" % d, efter)
        self.assertIn("if st.alla <> 6 or st.gron <> 6 then", efter)

    def test_aterstallningen_ar_driftens_text(self):
        """Återställningens mål är 261:s kropp och dess svep 269:s funktion, ordagrant."""
        k261 = re.search(r"create or replace function zeus_utredning_mal\(a zeus_arende, p_forsok int, p_max int\)\n"
                         r"returns text language sql stable set search_path = public as \$\$\n(.*?)\$\$;", M261, re.S).group(1)
        mal = block(ATER, "zeus_utredning_mal")
        self.assertTrue(mal.startswith("CREATE OR REPLACE FUNCTION public.zeus_utredning_mal(a zeus_arende, p_forsok integer, p_max integer)\n"
                                       " RETURNS text\n LANGUAGE sql\n STABLE\n SET search_path TO 'public'\nAS $function$\n"), mal[:200])
        self.assertEqual(mal[mal.index("AS $function$\n") + len("AS $function$\n"):-len("$function$;\n")], k261)
        s269 = re.search(r"^CREATE OR REPLACE FUNCTION public\.zeus_utredning_svep\(.*?^end \$function\$;\n", M269, re.S | re.M).group(0)
        self.assertEqual(block(ATER, "zeus_utredning_svep"), s269)

    def test_malet_bara_citatet(self):
        """Bara den citerade delen går genom translate; huvudet och svarsformatet är rad för rad driftens."""
        borta, tillagda = andrade(block(ATER, "zeus_utredning_mal"), block(MIG, "zeus_utredning_mal"))
        self.assertEqual(borta, [
            "    || zeus_miljo_underlag('Ärende ' || a.id || ' (' || a.klass || ', ' || a.kalla || ', ' || a.signatur || '): ' || a.rubrik",
            "                           || coalesce(' Order: ' || a.order_id, '') || coalesce(' Uppdrag: ' || a.task_id, ''))"])
        koden = [r for r in tillagda if not r.lstrip().startswith("--")]
        self.assertEqual(koden, [
            "    || zeus_miljo_underlag(translate('Ärende ' || a.id || ' (' || a.klass || ', ' || a.kalla || ', ' || a.signatur || '): ' || a.rubrik",
            "                           || coalesce(' Order: ' || a.order_id, '') || coalesce(' Uppdrag: ' || a.task_id, ''), '[]', '［］'))"])
        self.assertEqual(len(tillagda) - len(koden), 3)
        m = block(MIG, "zeus_utredning_mal")
        self.assertEqual(m.count("translate("), 1)
        self.assertIn("select left('[TEXTLÄGE] [KLASS:skriva] [UTREDNING ' || a.id || '] Utred ett tekniskt ärende i Zeus (261), försök '", m)
        self.assertEqual("'［］'".encode("utf-8"), b"'\xef\xbc\xbb\xef\xbc\xbd'")  # U+FF3B och U+FF3D

    def test_svepet_bara_del_d(self):
        """Delarna a), b), c) och e) är driftens; d) startar varje ärende i en egen subtransaktion och loggar med gräns."""
        fore, efter = block(ATER, "zeus_utredning_svep"), block(MIG, "zeus_utredning_svep")
        d0, e0 = "  -- d) Nya utredningar", "  -- e) En sammanfattning om dagen"
        self.assertEqual(fore[fore.index("begin\n"):fore.index(d0)], efter[efter.index("begin\n"):efter.index(d0)])
        retur = "  return jsonb_build_object("
        self.assertEqual(fore[fore.index(e0):fore.index(retur)], efter[efter.index(e0):efter.index(retur)])
        borta, tillagda = andrade(fore, efter)
        self.assertEqual(borta, [
            "     order by a.skapad_at limit 10",
            "    if zeus_utredning_starta(r.id, 'svep') is not null then",
            "      v_startade := v_startade + 1;",
            "    end if;",
            "                            'sammanfattning', v_sammanf);"])
        d = efter[efter.index(d0):efter.index(e0)]
        self.assertIn("     order by a.id::text = any(v_felade_fore), a.skapad_at limit 10\n", d)
        # Gemini #920: en loggrad utan ärende-id får inte ge null i listan (då slutar loggningen och sorteringen vänds).
        self.assertIn("                            and e.data ->> 'arende' is not null\n", d)
        self.assertIn("    begin\n      if zeus_utredning_starta(r.id, 'svep') is not null then\n", d)
        self.assertIn("    exception when others then\n      v_felade := v_felade + 1;\n      if not r.id::text = any(v_felade_fore) then\n", d)
        self.assertIn("values ('utredning_261_fel', jsonb_build_object('del', 'svep_arende', 'arende', r.id, 'felkod', sqlstate,", d)
        self.assertIn("'fel', left(sqlerrm, 300)));", d)
        self.assertIn("where e.event_type = 'utredning_261_fel' and e.data ->> 'del' = 'svep_arende'\n"
                      "                            and e.data ->> 'arende' is not null\n"
                      "                            and e.created_at > now() - interval '24 hours');", d)
        # Urvalet är oförändrat utom ordningen.
        u_fore = fore[fore.index(d0):fore.index("     order by a.skapad_at limit 10")]
        self.assertIn(u_fore[u_fore.index("  for r in\n"):], d)
        self.assertIn("'felade', v_felade, 'sammanfattning', v_sammanf);", efter)
        self.assertNotIn("v_felade_fore", fore)

    def test_inget_utanfor_uppdraget(self):
        skapade = re.findall(r"(?im)^create or replace function (?:public\.)?([a-z0-9_]+)\(", MIG)
        self.assertEqual(sorted(skapade), ["zeus_selftest_utredning_markering_340", "zeus_utredning_mal", "zeus_utredning_svep"])
        k = kod(utan_kroppar(MIG)).lower()
        self.assertNotIn("create or replace function", k)
        for ord_ in ("create table", "alter table", "alter function", "create trigger", "drop trigger", "grant ", "delete from",
                     "truncate", "cron.", "insert into", "update ", "create index", "drop function"):
            self.assertNotIn(ord_, k, ord_)
        self.assertNotRegex(kod(MIG).lower(), r"\bexecute\b")
        st = MIG[MIG.index("create or replace function public.zeus_selftest_utredning_markering_340()"):MIG.index("do $efter340$")]
        self.assertNotRegex(st.lower(), r"security definer")
        # 049:s spärr, starten (335) och stoppvakten (339) rörs inte.
        for namn in ("zeus_uppdrag_rad_guard", "zeus_utredning_starta", "zeus_stoppvakt", "zeus_miljo_underlag"):
            self.assertNotRegex(MIG, r"(?i)create or replace function (public\.)?%s\(" % namn)
        self.assertNotRegex(ATER, r"(?i)create or replace function (public\.)?(zeus_utredning_starta|zeus_stoppvakt)\(")

    def test_aterstallningen_raderar_inga_data(self):
        k = kod(utan_kroppar(ATER)).lower()
        self.assertNotIn("create or replace function", k)
        for ord_ in ("delete from", "truncate", "update ", "insert into", "drop table", "alter "):
            self.assertNotIn(ord_, k, ord_)
        self.assertEqual(re.findall(r"(?m)^drop function.*$", ATER),
                         ["drop function if exists public.zeus_selftest_utredning_markering_340();"])

    def test_sjalvtestet(self):
        st = MIG[MIG.index("create or replace function public.zeus_selftest_utredning_markering_340()"):MIG.index("do $efter340$")]
        self.assertIn("returns table (test text, ok boolean, detalj text)\nlanguage plpgsql set search_path = public as $$", st)
        self.assertIn("revoke all on function public.zeus_selftest_utredning_markering_340() from public, anon, authenticated, service_role;", st)
        self.assertEqual(len(re.findall(r"^    '[1-6]\. ", st, re.M)), 6)
        self.assertEqual(st.count("raise exception using errcode = 'ZK340'"), 2)
        for del_ in ("del = 2", "del = 3", "del = 4", "del = 5", "del = 6"):
            self.assertIn(del_, st)
        self.assertIn("from zeus_selftest_underlagshinder_306() s;", st)
        self.assertIn("perform zeus_stoppvakt();", st)
        self.assertIn("'Zeus har stannat: [RÅD-DOMARE] IDÉ ATT BEDÖMA: självtest 340'", st)
        self.assertIn("'Zeus har stannat: [TEXTLÄGE] [SYSTEMKARTA] IDE självtest 340'", st)
        # Nattpasset (322) tar alla public.zeus_selftest_% utan argument.
        m322 = (ROOT / "supabase/migrations/322_natt_isolering.sql").read_text(encoding="utf-8")
        self.assertIn("p.proname like 'zeus\\_selftest\\_%'", m322)

    def test_ordningen_och_listorna(self):
        u = ip.SELFTEST_UPPSKJUTNA
        # 340 kommer efter alla lägre nummer; bara senare migrationer (341 …) får ligga efter.
        self.assertTrue(all(x[:3] > "340" for x in u[u.index(MIG_NAMN) + 1:]), u)
        self.assertLess(u.index("335_kontrollprov_skriva.sql"), u.index(MIG_NAMN))
        self.assertIn('if [ "$(basename "$f")" = "340_utredning_markering.sql" ]; then m340="$f"; continue; fi', KEDJA)
        self.assertIn('elif ! sh "$DIR/utredning_markering_340.sh" "$DB"; then echo "prov 340 misslyckades" >&2; fail=1; fi', KEDJA)
        self.assertLess(KEDJA.index('sh "$DIR/kort_startunderlag_332.sh" "$DB"'), KEDJA.index('sh "$DIR/utredning_markering_340.sh" "$DB"'))
        self.assertFalse(MIG.startswith("-- körs efter:"))
        for f in ("legacy_pass_probe.py", "real_suite_probe.py"):
            t = (ROOT / "docs/reviews/nightly-isolation-2026-11-15" / f).read_text(encoding="utf-8")
            listor = re.findall(r"[({]276, ?279,[0-9, ]*[)}]", t)
            self.assertTrue(listor, f)
            for lista in listor:
                nr = re.findall(r"\d{3}", lista)
                self.assertEqual([n for n in nr if n <= "340"][-1], "340", (f, lista))
                self.assertTrue(all(n > "340" for n in nr[nr.index("340") + 1:]), (f, lista))
        bas = [f for f in ip.bas_ordning(str(ROOT), 999) if f]
        i340 = bas.index("supabase/migrations/" + MIG_NAMN)
        self.assertTrue(all(b.split("/")[-1][:3] > "340" for b in bas[i340 + 1:]), bas[i340:])
        self.assertLess(bas.index("supabase/migrations/306_underlagshinder_larm.sql"), bas.index("supabase/migrations/" + MIG_NAMN))

    def test_status_reservation_och_driftordning(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        self.assertNotEqual("340" in status["ej_i_drift"], "340" in status["i_drift"])
        self.assertIn("340", status["driftordning"])
        text = status["driftordning"]["340"]
        for ord_ in ("Rött i drift (R1-undantag)", "tests/db/utredning_markering_340.sh", "supabase/rollback/340_utredning_markering.sql",
                     "Advisors väntas"):
            self.assertIn(ord_, text)
        self.assertEqual(z.forutsattningar("340", MIG, status), ["049", "249", "261", "269", "284", "306"])
        res = json.loads((ROOT / "docs/zeus/RESERVATIONER.json").read_text(encoding="utf-8"))
        rad = [m for m in res["migrationer"] if m["nummer"] == 340]
        self.assertEqual(len(rad), 1)
        self.assertEqual((rad[0]["agare"], rad[0]["gren"]), ("claude", "claude/utredning-markering-340"))
        self.assertTrue([u for u in res["uppdrag"] if u["id"] == "mig-340" and u["gren"] == "claude/utredning-markering-340"])

    def test_dbprovet(self):
        self.assertEqual(len(re.findall(r"^stopp ", PROV, re.M)), 3)
        self.assertEqual(len(re.findall(r"^mutant ", PROV, re.M)), 7)
        for t in ("st306:1/10:avbröts: zeus_spärr: märkningen \\[RÅD används bara av rådets uppdrag",
                  "karta:fel: zeus_spärr: märkningen \\[SYSTEMKARTA\\] används bara av kartuppdrag",
                  "svep:ok\\nutredning:1:true\\nst306:10/10:\\nkarta:ok", 'ORDNING340="svep:ok friska:10 svep2:ok nya:1 "',
                  '$Q -1 -d "$DB" -f "$A340"', 'echo "prov 340: ok"', "zeus_selftest_kontrollprov_335", "zeus_selftest_stopp_339"):
            self.assertIn(t, PROV)
        for d in ("93878d7d73d7c92f59ebec56dbb7f72a", "183d3ed3cbe5e9449327f82766df9643",
                  "b24725c284e773c21b70aae38fe04db3", "d311b7fdba3d120df45b9ca3f47df821"):
            self.assertIn(d, PROV)


if __name__ == "__main__":
    unittest.main()
