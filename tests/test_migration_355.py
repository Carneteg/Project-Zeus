"""355: självtesternas fixturer oberoende av driftens platstak. Statiska prov av migrationen, återställningen, listorna,
driftordningen och reservationen; databasprovet är tests/db/sjalvtest_platstak_355.sh.

I drift 2026-11-24 var 7 av 8 platser upptagna (två idéer godkändes på morgonen). Självtester som skapar två eller fler
aktiva fixturprojekt nekades av platstaket (350:s självtest 2/5, 330:s och 317:s), och 352:s installationsvakt, som kör
350:s självtest, stoppade 352. 355 släpper igenom ett självtests egna fixturer över taket, märker dem i transaktionen och
prövar dem igen vid commit, utan undantag. Riktiga projekt prövas som förut."""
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
import drift_klassa as klassa  # noqa: E402
import isolerat_prov as ip  # noqa: E402

MIG_NAMN = "355_sjalvtest_platstak.sql"
MIG = (ROOT / "supabase/migrations" / MIG_NAMN).read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback" / MIG_NAMN).read_text(encoding="utf-8")
M044 = (ROOT / "supabase/migrations/044_boardos_installningar.sql").read_text(encoding="utf-8")
M343 = (ROOT / "supabase/migrations/343_rokprov_natt.sql").read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/sjalvtest_platstak_355.sh").read_text(encoding="utf-8")
FRAS = "Platstaket är nått"

# md5 av pg_get_functiondef i en PG16-kedja i driftens ordning; före-värdena är också driftens (SELECT 2026-11-24).
FORE = {"enforce_active_project_cap": "7a439c9b6bb64e7c10722c10ede40105",
        "zeus_selftest_rokprov_343": "5ec413aa9f52677357e84d5606492f06"}
EFTER = {"enforce_active_project_cap": "5fb89d59736727deb3e8685fcf83e944",
         "zeus_selftest_rokprov_343": "feaff9fae55f71932c5901f63e1e96ce"}
NYA = {"zeus_platstak_sjalvtest_355": "7064ef193f0976b30718249a0450e470",
       "zeus_platstak_commit_355": "81e3a1e52185a5fa9ed698378736ef0b",
       "zeus_selftest_platstak_355": "28b260a83c8f4ac6266337a754491d5e"}


def block(sql, namn):
    """CREATE OR REPLACE FUNCTION public.<namn>( ... $function$; som pg_get_functiondef skriver den."""
    m = re.search(r"^CREATE OR REPLACE FUNCTION public\.%s\(.*?\$function\$;\n" % namn, sql, re.S | re.M)
    return m.group(0)


def kropp(sql, namn):
    """create or replace function public.<namn>( ... $$; som filen skriver den."""
    start = sql.index("create or replace function public.%s(" % namn)
    m = re.compile(r"\n(end )?\$\$;\n").search(sql, start)
    return sql[start:m.end()]


def senaste(namn):
    return [p.name for p in sorted((ROOT / "supabase/migrations").glob("[0-9][0-9][0-9]_*.sql"))
            if re.search(r"(?i)create\s+(or\s+replace\s+)?function\s+(public\.)?%s\s*\(" % namn, p.read_text(encoding="utf-8"))]


class Migration355(unittest.TestCase):
    def test_de_senaste_definitionerna(self):
        self.assertEqual(senaste("enforce_active_project_cap"), ["025_board_os_governance.sql", "028_board_revenue_ladder.sql", "044_boardos_installningar.sql", MIG_NAMN])
        # 356 ersätter 343:s självtest igen från 355:s källa, med bara hindrets och stoppvaktens md5 i källvakten
        # (tests/test_migration_356.py).
        self.assertEqual(senaste("zeus_selftest_rokprov_343"), ["343_rokprov_natt.sql", MIG_NAMN, "356_plan_omforsok.sql"])
        # Taket självt (platserna och formeln) ändras inte.
        for namn in ("board_slot_cap", "zeus_boardos_tal", "zeus_halsa_regel_rokprov"):
            self.assertNotIn(MIG_NAMN, senaste(namn), namn)
        # Utanför 343:s självtest (som ändrar inställningar inom sin rollback, som förut) skrivs inga inställningar.
        self.assertNotRegex(MIG.replace(block(MIG, "zeus_selftest_rokprov_343"), ""),
                            r"(?i)update\s+zeus_installningar|insert\s+into\s+zeus_installningar")

    def test_kallkontroll_fore_andring(self):
        forsta = min(MIG.index(x) for x in ("CREATE OR REPLACE FUNCTION", "create or replace function", "create constraint trigger",
                                             "drop trigger"))
        self.assertLess(MIG.index("do $kalla355$"), forsta)
        kalla = MIG[MIG.index("do $kalla355$"):MIG.index("end $kalla355$;")]
        for namn in FORE:
            for d in (FORE[namn], EFTER[namn]):
                self.assertIn("'%s'" % d, kalla, namn)
                self.assertIn("'%s'" % d, ATER, namn)
        for d in NYA.values():
            self.assertIn("'%s'" % d, kalla)
            self.assertIn("'%s'" % d, ATER)
        self.assertIn("'{postgres=X/postgres,service_role=X/postgres}', true)", kalla)
        self.assertIn("is distinct from 'board_projects_cap'", kalla)
        self.assertIn("en annan trigger heter zeus_platstak_355", kalla)
        self.assertNotRegex(MIG + ATER, r"@[A-Z_]+@")
        forsta_a = min(ATER.index(x) for x in ("CREATE OR REPLACE FUNCTION", "drop function", "drop trigger"))
        self.assertLess(ATER.index("do $kalla355r$"), forsta_a)
        efter = MIG[MIG.index("do $efter355$"):]
        for d in list(EFTER.values()) + list(NYA.values()):
            self.assertIn("'%s'" % d, efter)
        self.assertIn("if st.alla <> 5 or st.gron <> 5 then", efter)
        # Driftens md5 för de två ersatta står också i databasprovet.
        self.assertIn("FORE_K='%s'" % " ".join(FORE.values()), PROV)
        self.assertIn("EFTER_K='%s'" % " ".join(EFTER.values()), PROV)

    def test_grinden_med_en_andring(self):
        """Grinden är 044:s källa (återställningen, ordagrant ur kedjan) med bara undantaget och märkningen."""
        fore, efter = block(ATER, "enforce_active_project_cap"), block(MIG, "enforce_active_project_cap")
        self.assertEqual(fore.splitlines()[:6], efter.splitlines()[:6])
        rader = list(difflib.ndiff(fore.splitlines(), efter.splitlines()))
        borta = [r[2:] for r in rader if r.startswith("- ")]
        nya = [r[2:] for r in rader if r.startswith("+ ")]
        # Bara deklarationen (v_kontext) och raise-raden (ett steg djupare, inuti beslutet) är bytta.
        self.assertEqual(len(borta), 2, borta)
        self.assertEqual(borta[0], "declare active_count int; cap int; maxtak int := zeus_boardos_tal('boardos.platser_max')::int;")
        self.assertEqual("  " + borta[1], [r for r in nya if "raise exception" in r][0])
        self.assertEqual(len(nya), 8, nya)
        # 044:s grind ordagrant (före-läget i återställningen) och samma meddelande efter 355.
        raise_rad = ("      raise exception 'Platstaket är nått: % av % platser är öppna och alla är upptagna. En ny plats öppnas när ett "
                     "projekt får sin första verifierade intäkt. Pausa eller döda ett projekt först.', cap, maxtak;")
        self.assertIn(raise_rad.strip(), M044)
        self.assertIn(raise_rad + "\n", fore)
        self.assertIn("  " + raise_rad + "\n", efter)
        # Undantaget gäller bara över taket och bara när beslutet är sant; märkningen sätts lokalt i transaktionen.
        self.assertIn("    if active_count >= cap then\n"
                      "      -- 355:", efter)
        self.assertIn("      get diagnostics v_kontext = pg_context;\n"
                      "      if not public.zeus_platstak_sjalvtest_355(v_kontext) then\n", efter)
        self.assertIn("      perform set_config('zeus.platstak_355', coalesce(current_setting('zeus.platstak_355', true), '') || new.id::text || ',', true);\n", efter)
        self.assertLess(efter.index("raise exception 'Platstaket"), efter.index("perform set_config('zeus.platstak_355'"))
        self.assertIn("revoke all on function public.zeus_platstak_sjalvtest_355(text) from public, anon, authenticated, service_role;", MIG)

    def test_beslutet(self):
        b = kropp(MIG, "zeus_platstak_sjalvtest_355")
        self.assertIn("returns boolean language sql stable set search_path = public as $$", b)
        self.assertNotRegex(b.lower(), r"security\s+definer")
        # En ram börjar en rad; ett namn på samma rad i en SQL-text räknas inte (en radbrytning kan förfalska en ram:
        # beslutet är en grovsil, och kontrollen vid commit håller taket).
        self.assertIn(r"'(?:^|\n)(?:PL/pgSQL function (?:public\.)?([a-z0-9_]+)\(|SQL function " + '"([a-z0-9_]+)")\'', b)
        self.assertIn(r"where r.namn like 'zeus\_selftest\_%'", b)
        self.assertIn("strpos(p.prosrc, '%s') > 0" % FRAS, b)
        self.assertIn("r.namn not in ('enforce_active_project_cap', 'zeus_platstak_sjalvtest_355', 'zeus_platstak_commit_355')", b)
        self.assertIn("p.pronamespace = 'public'::regnamespace", b)
        # Driftens självtester av taket bär grindens text (237:s fore265, 141 och 142), och 350:s gör det inte.
        for mig, namn in (("141_moln_vercel_nyckel.sql", "zeus_selftest_moln_vercel_nyckel"),
                          ("142_produktkrav_sjalvtest_isolering.sql", "zeus_selftest_projekt_produktkrav")):
            self.assertIn("if sqlerrm not like '%s%%' then raise; end if;" % FRAS, (ROOT / "supabase/migrations" / mig).read_text(encoding="utf-8"), namn)
        m350 = (ROOT / "supabase/migrations/350_rokprov_baslinje.sql").read_text(encoding="utf-8")
        st350 = m350[m350.index("create or replace function public.zeus_selftest_rokprov_baslinje_350()"):]
        self.assertNotIn(FRAS, st350)

    def test_kontrollen_vid_commit(self):
        c = kropp(MIG, "zeus_platstak_commit_355")
        self.assertIn("returns trigger language plpgsql security definer set search_path = public, pg_temp as $$", c)
        # Triggerns villkor (prövat när händelsen köas) är den enda filtreringen: kontrollen läser inte märkningen igen,
        # så den som nollställer märkningen efter grinden kommer inte förbi taket.
        self.assertNotIn("current_setting", c)
        self.assertNotIn("zeus.platstak_355", c)
        self.assertIn("if not exists (select 1 from board_projects b where b.id = new.id and b.status = 'aktiv') then\n    return null;", c)
        self.assertIn("cap := public.board_slot_cap();", c)
        self.assertIn("raise exception '%s: %% av %% platser" % FRAS, c)
        self.assertNotIn("zeus_platstak_sjalvtest_355", c)
        self.assertIn("revoke all on function public.zeus_platstak_commit_355() from public, anon, authenticated, service_role;", MIG)
        self.assertIn("create constraint trigger zeus_platstak_355 after insert or update on public.board_projects\n"
                      "  deferrable initially deferred for each row\n"
                      "  when (strpos(coalesce(current_setting('zeus.platstak_355', true), ''), new.id::text || ',') > 0)\n"
                      "  execute function public.zeus_platstak_commit_355();\n", MIG)
        self.assertIn("drop trigger if exists zeus_platstak_355 on public.board_projects;", ATER)
        self.assertLess(ATER.index("drop trigger if exists zeus_platstak_355"), ATER.index("drop function if exists public.zeus_platstak_commit_355();"))

    def test_343_del_9(self):
        """343:s självtest: bara del 9:s första kontroll räknar från fixturens första natt (formeln ur hälsoregeln)."""
        fore, efter = block(ATER, "zeus_selftest_rokprov_343"), block(MIG, "zeus_selftest_rokprov_343")
        rader = list(difflib.ndiff(fore.splitlines(), efter.splitlines()))
        borta = [r[2:] for r in rader if r.startswith("- ")]
        nya = [r[2:] for r in rader if r.startswith("+ ")]
        self.assertEqual(len(borta), 3, borta)
        self.assertLessEqual(len(nya), 13, nya)
        self.assertTrue(all("zeus_halsa_fynd(t_ut)" in r for r in borta), borta)
        self.assertIn("  t_fore timestamptz;", nya)
        self.assertEqual(efter.count("zeus_halsa_fynd(t_fore)"), 3)
        self.assertIn("from board_projects b where b.id = pid)) - interval '1 minute';", efter)
        # Samma formel som hälsoregeln (343): den första starten 00:20 UTC efter att projektet skapades.
        self.assertIn("when v_skapad <= ((v_skapad at time zone 'UTC')::date::timestamp + interval '20 minutes') at time zone 'UTC'", M343)
        self.assertIn("case when b.created_at <= ((b.created_at at time zone 'UTC')::date::timestamp", efter)
        self.assertIn("+ interval '20 minutes') at time zone 'UTC'", efter)
        # Del 9:s andra kontroll (två dygn senare) och resten är oförändrade.
        self.assertIn("zeus_halsa_fynd(t_ut + interval '2 days')", efter)
        self.assertIn("revoke all on function public.zeus_selftest_rokprov_343() from public, anon, authenticated, service_role;", MIG)

    def test_sjalvtestet(self):
        st = kropp(MIG, "zeus_selftest_platstak_355")
        # Självtestet får inte bära grindens text: då vore det ett självtest av taket och fick inget undantag.
        self.assertNotIn(FRAS, st)
        self.assertIn("language plpgsql set search_path = public as $$", st)
        self.assertNotRegex(st.lower(), r"security\s+definer")
        self.assertEqual(st.count("raise exception '%', rulla;"), 3)
        # Förfalskad ram med en radbrytning: beslutet ger sant (del 2), kontrollen vid commit nekar med nollställd märkning (del 4).
        self.assertIn("|| 'SQL statement \"' || forfalskad || '\"' || chr(10) || riktig) then", st)
        self.assertIn("'aktiv'') /*' || chr(10) || 'PL/pgSQL function zeus_selftest_forfalskad_355() line 1' || chr(10) || '*/';", st)
        self.assertIn("      execute forfalskad;", st)
        self.assertIn("      perform set_config('zeus.platstak_355', '', true);\n      set constraints zeus_platstak_355 immediate;", st)
        for t in ("zeus_selftest_rokprov_baslinje_350()", "zeus_selftest_kallrepo_import_330()", "zeus_selftest_frys_agarbeslut_317()",
                  "'zeus_selftest_projektimport_237', 'zeus_selftest_moln_vercel_nyckel', 'zeus_selftest_projekt_produktkrav'",
                  "set constraints zeus_platstak_355 immediate;", "strpos(p.prosrc, 'Platstaket ' || 'är nått') > 0"):
            self.assertIn(t, st)
        self.assertNotRegex(st, r"(?i)update\s+zeus_installningar")
        self.assertNotIn("net.", st)
        self.assertNotIn("vault", st)
        self.assertIn("revoke all on function public.zeus_selftest_platstak_355() from public, anon, authenticated, service_role;", MIG)

    def test_bk_c(self):
        """355 ersätter platstakets grind och lägger en trigger på board_projects: klassaren säger BK-C (Tobias drift-ja)."""
        r = klassa.klassa_text(MIG, MIG_NAMN)
        self.assertEqual(r.klass, "BK-C")
        self.assertTrue(any("enforce_active_project_cap" in o for o in r.orsaker), r.orsaker)
        self.assertEqual(z.transaktionskontroll(MIG), [])
        self.assertEqual(z.transaktionskontroll(ATER), [])
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_rokprov_343", "zeus_selftest_platstak_355"])

    def test_ordningen_och_listorna(self):
        u = ip.SELFTEST_UPPSKJUTNA
        i = u.index(MIG_NAMN)
        self.assertTrue(all(x[:3] < "355" for x in u[:i]), u)
        self.assertTrue(all(x[:3] > "355" for x in u[i + 1:]), u)
        self.assertIn('if [ "$(basename "$f")" = "355_sjalvtest_platstak.sql" ]; then m355="$f"; continue; fi', KEDJA)
        self.assertIn('elif ! sh "$DIR/sjalvtest_platstak_355.sh" "$DB"; then echo "prov 355 misslyckades" >&2; fail=1; fi', KEDJA)
        self.assertLess(KEDJA.index('sh "$DIR/underlag_ide_352.sh" "$DB"'), KEDJA.index('sh "$DIR/sjalvtest_platstak_355.sh" "$DB"'))
        self.assertTrue(KEDJA.endswith("\nexit $fail\n"))
        self.assertFalse(MIG.startswith("-- körs efter:"))
        for f in ("legacy_pass_probe.py", "real_suite_probe.py"):
            t = (ROOT / "docs/reviews/nightly-isolation-2026-11-15" / f).read_text(encoding="utf-8")
            listor = re.findall(r"[({]276, ?279,[0-9, ]*[)}]", t)
            self.assertTrue(listor, f)
            for lista in listor:
                nr = re.findall(r"\d{3}", lista)
                self.assertEqual([n for n in nr if n <= "355"][-1], "355", (f, lista))
        legacy = (ROOT / "docs/reviews/nightly-isolation-2026-11-15/legacy_pass_probe.py").read_text(encoding="utf-8")
        self.assertIn("if number == 355:", legacy)
        # Provets bas är driftens ordning: allt till och med 350, utan 352 (355 körs före 352 i drift).
        bas352 = [f for f in ip.bas_ordning(str(ROOT), 352) if f]
        self.assertIn("supabase/migrations/350_rokprov_baslinje.sql", bas352)
        self.assertIn("supabase/migrations/343_rokprov_natt.sql", bas352)
        self.assertNotIn("supabase/migrations/" + MIG_NAMN, bas352)
        self.assertNotIn("supabase/migrations/352_underlag_godkand_ide.sql", bas352)
        self.assertIn("ip.bas_ordning('.', 352)", PROV)

    def test_dbprovet(self):
        self.assertEqual(len(re.findall(r"^stopp ", PROV, re.M)), 5)
        self.assertGreaterEqual(len(re.findall(r"^mutera ", PROV, re.M)), 14)
        self.assertGreaterEqual(len(re.findall(r"^mutera .* riktig '", PROV, re.M)), 6)
        # Den gamla kontrollen (märkningen läst igen vid commit) återinförd fångas av självtestet och av provet.
        for del_ in ("4", "riktig"):
            self.assertIn("mutera 'zeus_platstak_commit_355()' '  if not exists (select 1 from board_projects b where b.id = new.id' \"$GAMMAL\" %s " % del_, PROV)
        self.assertIn("riktig forfalskad ", PROV)
        self.assertIn("perform set_config('zeus.platstak_355', '', true);\nend $r$;", PROV)
        self.assertLess(PROV.index("riktig forfalskad "), PROV.index("select zeus_selftest_lacker_355();"))
        for t in ("echo 'prov 355: ok'", '$Q -1 -d "$DB" -f "$A355"', 'test "$t" = " 5/5 5/5"', "RIKTIG=6",
                  "r=$(svit \"$DB\" zeus_selftest_rokprov_baslinje_350); test \"$r\" = 2/5",
                  "*'352: 350:s självtest är 2/5 efter install'*", "test \"$r\" = 1111111101", "test \"$r\" = 1111111111",
                  "zeus_selftest_lacker_355", "zeus_selftest_underlag_ide_352", "r.funktion = 'zeus_selftest_platstak_355'"):
            self.assertIn(t, PROV)
        # Uppdraget: en mutation som tar bort isoleringen gör självtestet (och 350:s) rött med full portfölj, och ett
        # riktigt projekt nekas fortfarande av taket.
        self.assertIn("mutera 'enforce_active_project_cap()' \"$ISO\" '      if true then' 3 'grinden utan isoleringen (driftens fel)'", PROV)
        self.assertIn("mutera 'enforce_active_project_cap()' \"$ISO\" '      if true then' 350 'grinden utan isoleringen (driftens fel)'", PROV)
        self.assertIn("mutera 'enforce_active_project_cap()' \"$ISO\" '      if false then' riktig 'undantaget för alla'", PROV)
        self.assertIn("insert into utfall values ('direkt', sqlerrm like '%s:%%', sqlerrm)" % FRAS, PROV)
        self.assertIn("ISO='      if not public.zeus_platstak_sjalvtest_355(v_kontext) then'", PROV)
        self.assertIn("      if not public.zeus_platstak_sjalvtest_355(v_kontext) then\n", MIG)

    def test_status_reservation_och_driftordning(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        self.assertNotEqual("355" in status["ej_i_drift"], "355" in status["i_drift"])
        if "352" in status["ej_i_drift"] and "355" in status["ej_i_drift"]:
            self.assertLess(status["ej_i_drift"].index("355"), status["ej_i_drift"].index("352"))
        text = status["driftordning"]["355"]
        for ord_ in ("Kräver 044, 343 och 350", "före 352", "tests/db/sjalvtest_platstak_355.sh",
                     "supabase/rollback/355_sjalvtest_platstak.sql", "zeus_selftest_platstak_355 5/5",
                     "zeus_selftest_rokprov_baslinje_350 5/5", "Advisors", "BK-C", "Kontroll-SELECT"):
            self.assertIn(ord_, text)
        for d in list(FORE.values()) + list(EFTER.values()):
            self.assertIn(d, text)
        self.assertIn(hashlib.sha256((ROOT / "supabase/migrations" / MIG_NAMN).read_bytes()).hexdigest(), text)
        self.assertIn(hashlib.sha256((ROOT / "supabase/rollback" / MIG_NAMN).read_bytes()).hexdigest(), text)
        krav = z.forutsattningar("355", MIG, status)
        self.assertEqual(krav, ["044", "343", "350"])
        for nr in krav:
            self.assertIn(nr, status["i_drift"])
        # 352 körs efter 355 (driftflödet läser "Körs efter 355" i 352:s driftordning).
        self.assertIn("355", z.forutsattningar("352", (ROOT / "supabase/migrations/352_underlag_godkand_ide.sql").read_text(encoding="utf-8"), status))
        self.assertIn("Körs efter 355", status["driftordning"]["352"])
        ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))["migrationer"]
        if "355" in ja:
            self.assertEqual(ja["355"]["sql_sha256"], hashlib.sha256((ROOT / "supabase/migrations" / MIG_NAMN).read_bytes()).hexdigest())
            self.assertEqual(ja["355"]["rollback_sha256"], hashlib.sha256((ROOT / "supabase/rollback" / MIG_NAMN).read_bytes()).hexdigest())
        else:
            self.assertNotIn("355", status["i_drift"])
        res = json.loads((ROOT / "docs/zeus/RESERVATIONER.json").read_text(encoding="utf-8"))
        rad = [m for m in res["migrationer"] if m["nummer"] == 355]
        self.assertEqual(len(rad), 1)
        self.assertEqual((rad[0]["agare"], rad[0]["gren"]), ("claude", "claude/sjalvtest-platstak-355"))
        self.assertIn(rad[0]["status"], ("reserverad", "oppen", "mergad", "i_drift"))


if __name__ == "__main__":
    unittest.main()
