"""344: registret zeus_fraga_giltighet med text i stället för regprocedure. Statiska prov av migrationen,
återställningen och listorna; databasprovet är tests/db/giltighet_344.sh (i tests/db/selftest.sh)."""
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import isolerat_prov as ip  # noqa: E402
import zeus_drift_godkand as z  # noqa: E402

MIG_NAMN = "344_giltighet_text.sql"
MIG = (ROOT / "supabase/migrations" / MIG_NAMN).read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback" / MIG_NAMN).read_text(encoding="utf-8")
M341 = (ROOT / "supabase/migrations/341_halsa_utan_modell.sql").read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/giltighet_344.sh").read_text(encoding="utf-8")


def kod(sql):
    """SQL utan kommentarer och strängar."""
    return re.sub(r"'[^']*'", "''", re.sub(r"(?m)--.*$", "", sql))


def stycke(sql, start, slut):
    i = sql.index(start)
    return sql[i:sql.index(slut, i) + len(slut)]


TRIGGER_341 = stycke(M341, "-- Funktionen ska ta exakt en uuid och returnera text.\ncreate or replace function zeus_fraga_giltighet_kontroll_341()",
                     "revoke all on function zeus_fraga_giltighet_kontroll_341() from public, anon, authenticated, service_role;")
STADA_341 = stycke(M341, "-- Prövar varje väntande fråga utan svar mot registret",
                   "grant execute on function zeus_fraga_stada(int) to service_role;")


class Migration344(unittest.TestCase):
    def test_kontrollen_overst_fore_allt(self):
        forsta = min(m.start() for m in re.finditer(r"(?im)^(create|insert|alter|drop|grant|revoke|update|delete) ", MIG))
        self.assertLess(MIG.index("do $ordning344$"), forsta)
        kontroll = MIG[MIG.index("do $ordning344$"):MIG.index("end $ordning344$;")]
        for krav in ("to_regclass('zeus_fraga_giltighet')", "zeus_fraga_stada(integer)", "zeus_fraga_giltighet_kontroll_341()",
                     "zeus_selftest_halsa_341()"):
            self.assertIn(krav, kontroll)

    def test_kallkontrollen_fore_allt(self):
        """Granskningen av 3f4ac96a, M1: driftens (341:s) md5 och regprocedure, eller 344:s egna och text; annars stopp."""
        forsta = min(m.start() for m in re.finditer(r"(?im)^(create|insert|alter|drop|grant|revoke|update|delete) ", MIG))
        self.assertLess(MIG.index("do $kalla344$"), forsta)
        self.assertLess(MIG.index("end $ordning344$;"), MIG.index("do $kalla344$"))
        k = stycke(MIG, "do $kalla344$", "end $kalla344$;")
        self.assertIn("(k = 'da8dc7a09f10830470aa6969fb18bcae' and s = 'cc9ed2e3251b12b12058861f5b5953d9'\n"
                      "           and typer = 'efter:regprocedure,funktion:regprocedure')", k)
        self.assertIn("(k = 'd71187f705bf961f4a7060a57273e268' and s = 'fa233d5073d59558788b97729f469d6f'\n"
                      "              and typer = 'efter:text,funktion:text')", k)
        self.assertIn("to_regprocedure('public.zeus_fraga_giltighet_kontroll_341()')", k)
        self.assertIn("to_regprocedure('public.zeus_fraga_stada(integer)')", k)
        self.assertIn("'e97eb732d8c2ded0cfbc0ea485631401'", k)
        self.assertIn("'32773180258500dbe5318bffdcc1f813'", k)
        self.assertEqual(k.count("raise exception 'zeus_spärr: 344: okänd källa"), 3)
        self.assertNotRegex(kod(k), r"(?i)\b(create|alter|insert|update|delete|drop|grant|revoke|execute)\b")
        # Provet: handändringarna stoppar, och varje källmutation träffar exakt ett ställe i migrationen.
        self.assertIn('fel "källkontrollen, fallet $c: $u"', PROV)
        self.assertIn('[ "$kf" = "$ka" ] || fel "alla källmutationer fångades inte"', PROV)
        block = PROV[PROV.index("K = {"):PROV.index("\n}\n", PROV.index("K = {"))]
        par = re.findall(r'^ "([a-z_0-9]+)": \("(.*?)",\s*"(.*?)"\),$', block, re.M | re.S)
        namn = re.search(r'^KMUTATIONER="([^"]+)"$', PROV, re.M).group(1).split()
        self.assertEqual(sorted(namn), sorted([p[0] for p in par] + ["utan_kallkontroll"]))
        for p, gammal, _ in par:
            gammal = gammal.encode().decode("unicode_escape").encode("latin-1").decode("utf-8")
            self.assertEqual(MIG.count(gammal), 1, p)

    def test_kolumnerna_blir_text_med_postgresqls_form(self):
        self.assertIn("alter table zeus_fraga_giltighet\n  alter column funktion type text using funktion::regprocedure::text,\n"
                      "  alter column efter type text using efter::regprocedure::text;", MIG)
        # Inga nya reg*-kolumner, inga tabeller, inga nya rättigheter utöver 341:s grant för städningen.
        k = kod(MIG)
        self.assertNotRegex(k, r"(?i)\bcreate\s+(table|view|schema)\b")
        self.assertEqual(re.findall(r"(?i)\balter\s+table\s+([a-z_]+)", k), ["zeus_fraga_giltighet"])
        self.assertNotRegex(k, r"(?i)\btype\s+reg[a-z]+")
        self.assertEqual(re.findall(r"(?im)^grant .*$", MIG), ["grant execute on function zeus_fraga_stada(int) to service_role;"])
        self.assertEqual(k.count("security definer"), 1)
        self.assertIn("create or replace function zeus_fraga_stada(p_max int default null)\nreturns jsonb language plpgsql security definer", k)
        for namn in ("zeus_fraga_giltighet_upplos_344(text)", "zeus_fraga_giltighet_kontroll_341()", "zeus_selftest_giltighet_text_344()"):
            self.assertIn("revoke all on function %s from public, anon, authenticated, service_role;" % namn, MIG)

    def test_upplosningen_och_triggern(self):
        u = stycke(MIG, "create or replace function zeus_fraga_giltighet_upplos_344(p_text text)", "end $$;")
        self.assertIn("f := to_regprocedure(p_text);", u)
        self.assertIn("p.prorettype = 'text'::regtype and p.pronargs = 1 and p.proargtypes[0] = 'uuid'::regtype", u)
        self.assertIn("and p.prokind = 'f' and not p.proretset", u)
        t = stycke(MIG, "create or replace function zeus_fraga_giltighet_kontroll_341()", "end $$;")
        self.assertIn("f := zeus_fraga_giltighet_upplos_344(new.funktion);", t)
        self.assertIn("f := zeus_fraga_giltighet_upplos_344(new.efter);", t)
        self.assertIn("new.funktion := f::text;", t)
        self.assertIn("new.efter := f::text;", t)
        # Samma meddelanden som 341 (341:s självtest söker på dem).
        self.assertIn("raise exception 'zeus_spärr: giltighetsfunktionen % ska ta en uuid och returnera text (341)', new.funktion;", t)
        self.assertIn("raise exception 'zeus_spärr: efterfunktionen % ska ta en uuid och returnera text (341)', new.efter;", t)

    def test_stadningen_ar_341_utom_upplosningen(self):
        s = stycke(MIG, "-- Prövar varje väntande fråga utan svar mot registret", "grant execute on function zeus_fraga_stada(int) to service_role;")
        self.assertEqual(s.count("execute format('select %s($1)', f::regproc)"), 2)
        self.assertNotIn("::regproc::text ||", s)
        self.assertEqual(s.count("using errcode = '42883'"), 2)
        # Allt annat är 341:s text: ta bort 344:s rader och jämför.
        rensad = re.sub(r"(?s)\n        f := zeus_fraga_giltighet_upplos_344\(g\.funktion\);.*?execute format\('select %s\(\$1\)', f::regproc\) into v using q\.id;",
                        "\n        execute 'select ' || g.funktion::regproc::text || '($1)' into v using q.id;", s)
        rensad = re.sub(r"(?s)\n              f := zeus_fraga_giltighet_upplos_344\(g\.efter\);.*?execute format\('select %s\(\$1\)', f::regproc\) into e using q\.id;",
                        "\n              execute 'select ' || g.efter::regproc::text || '($1)' into e using q.id;", rensad)
        rensad = rensad.replace("  f regprocedure;\n", "", 1).replace(
            " En funktion som saknas eller har fel signatur räknas som ett fel (344).", "", 1)
        self.assertEqual(rensad, STADA_341)

    def test_aterstallningen_ar_341_ordagrant(self):
        self.assertIn(TRIGGER_341, ATER)
        self.assertIn(STADA_341, ATER)
        self.assertIn("  alter table zeus_fraga_giltighet\n    alter column funktion type regprocedure using funktion::regprocedure,\n"
                      "    alter column efter type regprocedure using efter::regprocedure;", ATER)
        # Texten tolkas med search_path = public, lokalt för transaktionen, före ::regprocedure (granskningen, L2).
        typ = stycke(ATER, "do $typ344$", "end $typ344$;")
        self.assertLess(typ.index("perform set_config('search_path', 'public', true);"), typ.index("::regprocedure"))
        self.assertEqual(kod(ATER).count("::regprocedure"), kod(typ).count("::regprocedure"))
        self.assertIn("drop function if exists zeus_selftest_giltighet_text_344();", ATER)
        self.assertIn("drop function if exists zeus_fraga_giltighet_upplos_344(text);", ATER)
        # Upplösningen tas bort sist, när ingen funktion längre anropar den.
        self.assertGreater(ATER.index("drop function if exists zeus_fraga_giltighet_upplos_344(text);"), ATER.index("grant execute on function zeus_fraga_stada"))
        self.assertNotRegex(kod(ATER), r"(?i)\b(delete|truncate|drop table)\b")

    def test_sjalvtestet_och_efterkontrollen(self):
        st = MIG[MIG.index("create or replace function zeus_selftest_giltighet_text_344()"):]
        self.assertEqual(len(re.findall(r"(?m)^    '[0-9]+\. ", st)), 5)
        self.assertIn("array_fill(null::text, array[5])", st)
        self.assertIn("from zeus_selftest_halsa_341() x", st)
        self.assertIn("if st.alla <> 5 or st.gron <> 5 then", MIG)
        self.assertLess(MIG.index("create or replace function zeus_selftest_giltighet_text_344()"), MIG.index("do $efter344$"))
        self.assertEqual(z.SJALVTEST.findall(MIG), ["zeus_selftest_giltighet_text_344"])

    def test_341_andras_inte(self):
        """341:s fil, självtest och övriga funktioner rörs inte; 344 ersätter bara triggerns funktion och städningen."""
        ersatta = set(re.findall(r"(?im)^create (?:or replace )?function (?:public\.)?([a-z0-9_]+)", MIG))
        self.assertEqual(ersatta, {"zeus_fraga_giltighet_upplos_344", "zeus_fraga_giltighet_kontroll_341", "zeus_fraga_stada",
                                   "zeus_selftest_giltighet_text_344"})

    def test_listorna(self):
        # 344 kommer efter alla lägre nummer; bara senare migrationer (347, 348 …) får ligga efter.
        u = ip.SELFTEST_UPPSKJUTNA
        self.assertTrue(all(x[:3] > "344" for x in u[u.index(MIG_NAMN) + 1:]), u)
        self.assertLess(u.index("341_halsa_utan_modell.sql"), u.index(MIG_NAMN))
        self.assertIn('if [ "$(basename "$f")" = "344_giltighet_text.sql" ]; then m344="$f"; continue; fi', KEDJA)
        sista = KEDJA[KEDJA.rindex("# 344: registret"):]
        self.assertIn('elif ! sh "$DIR/giltighet_344.sh" "$DB" "$m299" "$m319" "$m320" "$m322"; then echo "prov 344 misslyckades" >&2; fail=1; fi\n', sista)
        self.assertTrue(KEDJA.endswith("\nexit $fail\n"))
        legacy = (ROOT / "docs/reviews/nightly-isolation-2026-11-15/legacy_pass_probe.py").read_text(encoding="utf-8")
        real = (ROOT / "docs/reviews/nightly-isolation-2026-11-15/real_suite_probe.py").read_text(encoding="utf-8")
        self.assertRegex(legacy, r"deferred = \([0-9, ]*, 341(, 34[23])*, 344(, 34[5-9]|, 3[5-9][0-9])*\)")
        self.assertIn("if number in (341, 344):", legacy)
        self.assertRegex(real, r"deferred=\{[0-9,]*,341(,34[23])*,344(,34[5-9]|,3[5-9][0-9])*\}")
        self.assertRegex(real, r"for nr in \([0-9,]*,341(,34[23])*,344(,34[5-9]|,3[5-9][0-9])*\):")
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        self.assertNotEqual("344" in status["ej_i_drift"], "344" in status["i_drift"])
        ordning = status["driftordning"]["344"]
        self.assertIn("Kräver 341", ordning)
        self.assertIn("Advisors väntas bli 25/0/162/1 (+0 övriga) från 25/0/162/1 (+2 övriga).", ordning)
        self.assertEqual(z.forvantat_fore("344", status), (25, 0, 162, 1, 2))
        self.assertEqual(z.forvantat_efter("344", (25, 0, 162, 1, 2), status), (25, 0, 162, 1, 0))
        res = json.loads((ROOT / "docs/zeus/RESERVATIONER.json").read_text(encoding="utf-8"))
        m = [x for x in res["migrationer"] if x["nummer"] == 344]
        self.assertEqual(len(m), 1)
        self.assertEqual((m[0]["gren"], m[0]["agare"]), ("claude/giltighet-text-344", "claude"))

    def test_provets_mutationer_traffar_migrationen(self):
        """Varje mutation i giltighet_344.sh ska träffa exakt ett ställe i migrationen (annars prövar den ingenting)."""
        block = PROV[PROV.index("M = {"):PROV.index("\n}\n", PROV.index("M = {"))]
        par = re.findall(r'^ "([a-z_0-9]+)": \("(.*?)",\s*"(.*?)"\),$', block, re.M | re.S)
        namn = re.search(r'^MUTATIONER="([^"]+)"$', PROV, re.M).group(1).split()
        self.assertEqual(sorted(namn), sorted(p[0] for p in par))
        for p, gammal, _ in par:
            gammal = gammal.encode().decode("unicode_escape").encode("latin-1").decode("utf-8")
            self.assertEqual(MIG.count(gammal), 1, p)
        for m in ("utan_validering", "kvar_regprocedure", "efter_kvar_regprocedure", "svepet_utan_upplosning", "utan_signatur"):
            self.assertIn(m, namn)


if __name__ == "__main__":
    unittest.main()
