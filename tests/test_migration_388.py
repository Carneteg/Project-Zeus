"""388: G0, intaget och statusen (B13, B15, B10; Codex G0-simulering 2026-12-01).

Beteendet prövas i tests/db/g0_388.sql (via tests/db/g0_388.sh, slutprov i tests/db/selftest.sh). Här prövas att filen
gör det den säger och inget mer: 385:s zeus_ide_underlag_skicka ordagrant utom de rader 388 anger, 357:s självtester
ordagrant utom de exakta textersättningarna (md5 räknad här ur 357:s text), en återställning som ger tillbaka allt
ordagrant, och att STATUS.json, reservationen och kontraktet bär samma värden som filerna.
"""
import hashlib
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIG = ROOT / "supabase/migrations/388_g0_intag_och_status.sql"
ATER = ROOT / "supabase/rollback/388_g0_intag_och_status.sql"
SQL = MIG.read_text(encoding="utf-8")
ROLLBACK = ATER.read_text(encoding="utf-8")
F385 = (ROOT / "supabase/migrations/385_agaruppdrag_utan_belagg.sql").read_text(encoding="utf-8")
F357 = (ROOT / "supabase/migrations/357_fasgrind_agaren_avgor.sql").read_text(encoding="utf-8")


def funktion(text, signatur):
    """Definitionen från create till $$; och kroppen mellan $$ (det pg_proc.prosrc bär)."""
    m = re.search(r"create or replace function (?:public\.)?" + re.escape(signatur), text)
    assert m, signatur
    slut = text.index("$$;", m.start()) + 3
    defn = text[m.start():slut]
    return defn, defn[defn.index("$$") + 2:defn.rindex("$$")]


def md5(s):
    return hashlib.md5(s.encode("utf-8")).hexdigest()


def kropp357(namn):
    """prosrc för en funktion som 357 skrev i pg_get_functiondef-form ($function$ ... $function$)."""
    a = F357.index("CREATE OR REPLACE FUNCTION public.%s()" % namn)
    b = F357.index("AS $function$", a) + len("AS $function$")
    return F357[b:F357.index("$function$", b)]


def ersattningar(text, block):
    """388:s par (gammal, ny) för en självtestfunktion, ur do-blocket $andra388$."""
    m = re.search(r"\('public\.%s\(\)', '([0-9a-f]{32})', '([0-9a-f]{32})',\s*array\[(.*?)\],\s*array\[(.*?)\]\)" % re.escape(block),
                  text, re.S)
    assert m, block
    del_ = lambda s, tag: re.findall(r"\$%s\$(.*?)\$%s\$" % (tag, tag), s, re.S)
    return m.group(1), m.group(2), del_(m.group(3), "g" if "$g$" in m.group(3) else "n"), del_(m.group(4), "n" if "$n$" in m.group(4) else "g")


SJALVTESTER = ("zeus_selftest_nasta_steg_230", "zeus_selftest_beteende_262", "zeus_selftest_fasgrind_357")


class Intaget(unittest.TestCase):
    def test_kontrollen_overst_bar_385_kalla(self):
        self.assertIn("'%s'" % md5(funktion(F385, "zeus_ide_underlag_skicka(")[1]), SQL)
        self.assertEqual(md5(funktion(F385, "zeus_ide_underlag_skicka(")[1]), "60a3ba269daef67e3a526dc185f64aee")
        self.assertLess(SQL.index("redan installerad"), SQL.index("alter table"))
        self.assertLess(SQL.index("385 saknas"), SQL.index("alter table"))

    def test_lasgrinden_for_leveransbedomningen(self):
        """388 läser 376:s leveransbedömning men ändrar den inte; CI bygger 387 före 388, så båda källorna godtas."""
        kontroll = SQL[SQL.index("$kontroll388$"):SQL.index("$kontroll388$;")]
        f376 = (ROOT / "supabase/migrations/376_leveranskvitto.sql")
        if not f376.exists():
            f376 = next((ROOT / "supabase/migrations").glob("376_*.sql"))
        kalla376 = md5(funktion(f376.read_text(encoding="utf-8"), "zeus_projekt_leveranskvitto_bedom(")[1])
        self.assertEqual(kalla376, "52987d6f147a6769d2c502300d2346e4")
        loop = kontroll[kontroll.index("for r in select"):kontroll.index("end loop")]
        self.assertNotIn("leveranskvitto_bedom", loop)
        self.assertIn("v_bedom is null or v_bedom not in ('52987d6f147a6769d2c502300d2346e4', "
                      "'daf6d9aa9fd58104c0829eba7e07dfa9')", kontroll)
        self.assertLess(SQL.index("v_bedom not in"), SQL.index("alter table"))
        self.assertNotIn("function public.zeus_projekt_leveranskvitto_bedom", SQL.lower().replace("or replace ", ""))

    def test_385_ordagrant_utom_388_raderna(self):
        fore = funktion(F385, "zeus_ide_underlag_skicka(")[1].splitlines()
        efter = funktion(SQL, "zeus_ide_underlag_skicka(p_sokvag text, p_anteckning text default null)")[1].splitlines()
        borta = [r for r in fore if r not in efter]
        tillagda = [r for r in efter if r not in fore]
        self.assertEqual([r.strip() for r in borta], [
            "insert into zeus_ide_underlag (workspace_id, sokvag, filnamn, typ, storlek, anteckning)",
            "values (v_ws, p_sokvag, v_filnamn, v_typ, v_storlek, nullif(btrim(p_anteckning), ''))"])
        tillagt = "\n".join(tillagda)
        # Bara läsningar, låset och samma svar; inget nytt uppdrag, inget annat tak eller annan kontroll.
        self.assertNotRegex(tillagt, r"(?i)insert into agent_tasks|update |delete |zeus_installning|raise exception")
        self.assertEqual(tillagt.count("'aterbrukad', true"), 2)
        self.assertIn("zeus_ide_underlag_lika_388(p_sokvag)", tillagt)
        self.assertIn("pg_advisory_xact_lock", tillagt)
        kropp = "\n".join(efter)
        # Begärande-ID efter ägarkravet och före nödstoppet; samma innehåll efter samma filväg och före taket.
        self.assertLess(kropp.index("if not public.is_admin() then"), kropp.index("begaran_id = v_begaran"))
        self.assertLess(kropp.index("begaran_id = v_begaran"), kropp.index("nödstoppet är på"))
        self.assertLess(kropp.index("filen är redan lämnad"), kropp.index("zeus_ide_underlag_lika_388(p_sokvag)"))
        self.assertLess(kropp.index("zeus_ide_underlag_lika_388(p_sokvag)"), kropp.index("dygnets tak för underlag"))

    def test_anropet_med_begarande_id(self):
        defn, kropp = funktion(SQL, "zeus_ide_underlag_skicka(p_sokvag text, p_anteckning text, p_begaran_id uuid)")
        self.assertIn("security invoker", defn)
        self.assertNotIn("default", defn.split("returns")[0])  # två argument är entydigt
        self.assertIn("public.zeus_ide_underlag_skicka(p_sokvag, p_anteckning)", kropp)
        self.assertIn("revoke all on function public.zeus_ide_underlag_skicka(text,text,uuid) from public, anon, authenticated, service_role;", SQL)
        self.assertIn("grant execute on function public.zeus_ide_underlag_skicka(text,text,uuid) to authenticated;", SQL)
        # Den sista definitionen i migrationerna är den med kontraktets parametrar (tests/test_contracts.py, Databasen).
        sista = list(re.finditer(r"create\s+or\s+replace\s+function\s+(?:public\.)?zeus_ide_underlag_skicka\s*\((.*?)\)\s*returns", SQL, re.S))[-1]
        params = {p.split()[0] for p in sista.group(1).split(",")}
        args = json.loads((ROOT / "contracts/rpc/zeus_ide_underlag_skicka.args.schema.json").read_text(encoding="utf-8"))
        self.assertEqual(params, set(args["properties"]))
        self.assertEqual(args["dependentRequired"], {"p_begaran_id": ["p_anteckning"]})
        svar = json.loads((ROOT / "contracts/rpc/zeus_ide_underlag_skicka.response.schema.json").read_text(encoding="utf-8"))
        self.assertEqual(svar["properties"]["status"]["enum"], ["vantar", "ide_skapad", "ofullstandigt"])
        self.assertEqual(svar["properties"]["aterbrukad"], {"type": "boolean"})
        self.assertEqual(svar["properties"]["sokvag"]["pattern"], args["properties"]["p_sokvag"]["pattern"].replace("\\.(txt|md|pdf|docx)$", "$"))

    def test_samma_innehall_samma_agare_och_fonstret(self):
        lika = SQL[SQL.index("create function public.zeus_ide_underlag_lika_388"):]
        lika = lika[:lika.index("$$;")]
        self.assertIn("o.owner is not distinct from n.owner", lika)
        self.assertIn("zeus_ide_underlag_innehall_388(o.metadata) = zeus_ide_underlag_innehall_388(n.metadata)", lika)
        self.assertIn("u.arkiverad_at is null", lika)
        self.assertIn("t.status not in ('completed', 'failed', 'cancelled', 'done_test')", lika)
        # Också inom fönstret krävs ett uppdrag som inte är avslutat (eller en idé som analyseras).
        self.assertIn("and (u.status = 'vantar' or u.created_at > now() - zeus_ide_underlag_fonster_388()))", lika)
        self.assertEqual(SQL.count("'aterbrukad', true, 'sokvag', v_samma.sokvag"), 2)
        self.assertIn("select interval '10 minutes'", SQL)


class Projektbygget(unittest.TestCase):
    def test_triggern_och_funktionen(self):
        self.assertIn("create trigger zeus_projektbygge_klar_388 after insert or update of status on public.zeus_projekt_leveranskvitton", SQL)
        f = SQL[SQL.index("create function public.zeus_projektbygge_klar_388(p_order uuid)"):]
        f = f[:f.index("end $$;")]
        self.assertIn("x.status in ('godkand', 'klar')", f)
        self.assertIn("order by x.version desc limit 1", f)
        self.assertIn("v_klara < v_delar", f)
        self.assertIn("set status = 'klar', senaste_commit = v_sha, klar_at = v_klar_at", f)
        self.assertIn("perform set_config('zeus.projekt_fn', v_flagga, true);", f)
        self.assertNotIn("levererad_kravbindning", f)  # 143:s slutgrind rörs inte
        t = SQL[SQL.index("create function public.zeus_projektbygge_klar_388_trigger()"):]
        t = t[:t.index("end $$;")]
        self.assertIn("exception when others then", t)  # ett fel stoppar aldrig kvittot
        self.assertIn("'projektbygge388_fel'", t)


class StegetTillBygge(unittest.TestCase):
    def test_max_2_och_tillbaka_1(self):
        self.assertIn("returns int language sql immutable set search_path = '' as $$ select 2 $$;", SQL)
        self.assertIn("returns int language sql immutable set search_path = '' as $$ select 1 $$;", ROLLBACK)
        self.assertNotIn("create or replace function zeus_steg_auto(", SQL)
        self.assertNotIn("create or replace function zeus_fasgrind_svep(", SQL)

    def test_sjalvtesternas_md5_raknas_ur_357(self):
        for namn in SJALVTESTER:
            fore, efter, gammal, ny = ersattningar(SQL, namn)
            kropp = kropp357(namn)
            self.assertEqual(md5(kropp), fore, namn)
            self.assertEqual(len(gammal), len(ny))
            for g, n in zip(gammal, ny):
                self.assertEqual(kropp.count(g), 1, (namn, g[:60]))
                kropp = kropp.replace(g, n)
                self.assertEqual(kropp.count(n), 1, (namn, n[:60]))
            self.assertEqual(md5(kropp), efter, namn)
            self.assertIn("'%s'" % efter, ROLLBACK)
            self.assertNotIn("inte 1 (Validering)", "\n".join(ny))
            # Återställningen byter tillbaka samma par.
            _, _, g2, n2 = ersattningar(ROLLBACK, namn)
            self.assertEqual((g2, n2), (ny, gammal), namn)

    def test_fas_fast_raknar_bara_grona_grindar_utan_oppen_begaran(self):
        f262 = (ROOT / "supabase/migrations/262_beteende.sql").read_text(encoding="utf-8")
        kropp = funktion(f262, "zeus_beteende_fas_fast(")[1]
        m = re.search(r"\('public\.zeus_beteende_fas_fast\(uuid\[\],timestamptz\)', '([0-9a-f]{32})', '([0-9a-f]{32})',"
                      r"\s*array\[\$g\$(.*?)\$g\$\],\s*array\[\$n\$(.*?)\$n\$\]\)", SQL, re.S)
        self.assertIsNotNone(m)
        fore, efter, g, n = m.groups()
        self.assertEqual(md5(kropp), fore)
        self.assertEqual(kropp.count(g), 1)
        self.assertEqual(md5(kropp.replace(g, n)), efter)
        self.assertIn("c.grind_gron and coalesce(c.begaran_status, '') not in ('vantar', 'ja')", n)
        self.assertIn("'%s'" % efter, ROLLBACK)
        self.assertIn("700843e1d327d25255a9e951d1a3dd7c", SQL)  # zeus_cell_styrning som 357 lämnade den

    def test_lansering_ar_fortfarande_en_fraga(self):
        _, _, _, ny = ersattningar(SQL, "zeus_selftest_beteende_262")
        self.assertIn("inte 2 (Bygge)", "\n".join(ny))
        self.assertIn("Lansering blir en fråga till ägaren", kropp357("zeus_selftest_beteende_262"))


class Aterstallning(unittest.TestCase):
    def test_385_ordagrant_och_md5(self):
        self.assertEqual(funktion(ROLLBACK, "zeus_ide_underlag_skicka(")[0], funktion(F385, "zeus_ide_underlag_skicka(")[0])
        efter = md5(funktion(SQL, "zeus_ide_underlag_skicka(p_sokvag text, p_anteckning text default null)")[1])
        self.assertIn("'%s'" % efter, ROLLBACK)
        self.assertIn(efter, SQL.split("\n\n")[0] + SQL[:4000])  # rubriken redovisar efter-md5
        for rad in ("drop trigger zeus_projektbygge_klar_388 on public.zeus_projekt_leveranskvitton;",
                    "drop function public.zeus_ide_underlag_skicka(text,text,uuid);",
                    "alter table public.zeus_ide_underlag drop column begaran_id;",
                    "drop function public.zeus_selftest_g0_388();"):
            self.assertIn(rad, ROLLBACK)
        self.assertNotRegex(ROLLBACK.lower(), r"\b(delete from|truncate|update public\.zeus_projektbyggen|update zeus_projektbyggen)\b")


class Sakerhet(unittest.TestCase):
    def test_installationen_skriver_inga_rader(self):
        kod = SQL
        for sig in ("zeus_ide_underlag_skicka(p_sokvag text, p_anteckning text default null)",
                    "zeus_ide_underlag_skicka(p_sokvag text, p_anteckning text, p_begaran_id uuid)"):
            kod = kod.replace(funktion(SQL, sig)[0], "")
        for start in ("create function public.zeus_projektbygge_klar_388(", "create function public.zeus_projektbygge_klar_388_trigger("):
            a = kod.index(start)
            kod = kod[:a] + kod[kod.index("end $$;", a) + 7:]
        # Självtestet (language sql stable) läser bara; dess like-mönster nämner insert-raden i intaget.
        a = kod.index("create function public.zeus_selftest_g0_388()")
        self.assertIn("language sql stable", kod[a:a + 200])
        kod = kod[:a] + kod[kod.index("$$;", a) + 3:]
        # Självtesternas text (strängarna $g$/$n$ som byts in i 357:s självtester) körs inte vid installationen.
        kod = re.sub(r"\$([gn])\$.*?\$\1\$", "''", kod, flags=re.S)
        low = "\n".join(r for r in kod.lower().splitlines() if not r.lstrip().startswith("--"))
        for ord_ in ("delete ", "truncate", "insert into"):
            self.assertNotIn(ord_, low, ord_)
        self.assertEqual(re.findall(r"(?<!or )\bupdate\s", low), [])  # bara triggerns "insert or update of status"
        self.assertEqual(re.findall(r"\bgrant\s[^;]*;", low),
                         ["grant execute on function public.zeus_ide_underlag_skicka(text,text,uuid) to authenticated;"])
        self.assertNotIn("zeus_agarbeslut", low.replace("zeus_agarbeslut where project_id", ""))

    def test_nya_funktioner_stangda_for_api_rollerna(self):
        for f in ("zeus_ide_underlag_fonster_388()", "zeus_ide_underlag_innehall_388(jsonb)", "zeus_ide_underlag_lika_388(text)",
                  "zeus_projektbygge_klar_388(uuid)", "zeus_projektbygge_klar_388_trigger()", "zeus_selftest_g0_388()"):
            self.assertIn("revoke all on function public.%s from public, anon, authenticated, service_role;" % f, SQL)


class Leveransen(unittest.TestCase):
    def test_status_reservation_och_selftest(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        self.assertIn("388", status["i_drift"])
        self.assertNotIn("388", status["ej_i_drift"])
        rad = status["driftordning"]["388"]
        self.assertIn(hashlib.sha256(MIG.read_bytes()).hexdigest(), rad)
        self.assertIn(hashlib.sha256(ATER.read_bytes()).hexdigest(), rad)
        self.assertIn("Advisors", rad)
        self.assertIn("zeus_selftest_g0_388", rad)
        res = json.loads((ROOT / "docs/zeus/reservationer/migrationer/388.json").read_text(encoding="utf-8"))
        self.assertEqual((res["nummer"], res["agare"], res["gren"]), (388, "claude", "claude/g0-intag-och-status"))
        st = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
        self.assertRegex(st, r'(?m)^SLUTPROV="(?:[^"\s]+ )*388:\d(?= |")')
        self.assertIn('if hoppa 388; then :; elif [ -z "$m388" ]; then echo "388 saknas i kedjan" >&2; fail=1\nelif ! sh "$DIR/g0_388.sh" "$DB"; then', st)
        self.assertTrue((ROOT / "docs/reviews/FELRAPPORT-388.md").exists())


if __name__ == "__main__":
    unittest.main()
