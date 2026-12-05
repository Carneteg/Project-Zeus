"""418: ägaren spärrar en godkänd byggplan och häver spärren (Pant, Tobias 2026-12-05).

Beteendet prövas i databasen (tests/db/plan_sparr_418.sh och .sql, slutprov 418 i tests/db/selftest.sh). Här prövas att
filerna gör det de säger: kontrollen överst, den exakta textersättningen och dess md5 i migrationen, självtestet och
återställningen, ägarvakten, att inga befintliga rader skrivs, rättigheterna, provets isolering, listorna (STATUS,
SLUTPROV, CI.md, nattprovet, reservationen) och sha256.
"""
import hashlib
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONER = ROOT / "supabase/migrations"
NAMN = "418_plan_sparr.sql"
SQL = (MIGRATIONER / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
STATUS = json.loads((MIGRATIONER / "STATUS.json").read_text(encoding="utf-8"))
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
CI = (ROOT / "docs/zeus/CI.md").read_text(encoding="utf-8")
PROV_SH = (ROOT / "tests/db/plan_sparr_418.sh").read_text(encoding="utf-8")
PROV_SQL = (ROOT / "tests/db/plan_sparr_418.sql").read_text(encoding="utf-8")
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/418.json").read_text(encoding="utf-8"))

FORE = "d1086a11509e6359962df49545b30c12"
EFTER = "949cee94f13cce25e6a8dc758c59ae64"
MOLN_FORE = "d0ac55676134deb05a7a6b7f552ec208"
MOLN_EFTER = "8a813ae1d8cd4f7c0fb494b3e0b2d78e"
MOLN = SQL[SQL.index("do $moln418$"):SQL.index("$moln418$;")]
NYA = ["zeus_byggplan_sparra", "zeus_byggplan_hav_sparr", "zeus_selftest_plan_sparr_418"]
GAMMALT_VILLKOR = ("CHECK ((status = ANY (ARRAY['forslag'::text, 'godkand'::text, 'ersatt'::text, 'avslagen'::text, "
                   "'klar'::text])))")


def utan_kommentarer(sql):
    return "\n".join(rad.split("--", 1)[0] for rad in sql.split("\n"))


def kropp(namn):
    start = SQL.index("create function public.%s(" % namn)
    tagg = re.search(r"\bas (\$\w*\$)", SQL[start:])
    forsta = start + tagg.end()
    return SQL[forsta:SQL.index(tagg.group(1), forsta)]


def konstant(text, namn):
    m = re.search(r"  %s constant text := (\$[gn]\$)(.*?)\1;" % re.escape(namn), text, re.S)
    assert m, namn
    return m.group(2)


class Kallor(unittest.TestCase):
    def test_nya_funktioner_och_inget_annat_ersatt(self):
        self.assertEqual(sorted(re.findall(r"(?m)^create function public\.(\w+)\(", SQL)), sorted(NYA))
        ren = utan_kommentarer(SQL)
        self.assertNotRegex(ren, r"(?i)create\s+or\s+replace")
        self.assertNotRegex(ren, r"(?i)\b(drop)\s+(function|trigger|view|table)")
        self.assertNotRegex(ren, r"(?i)\bcreate\s+(table|trigger|view)\b")
        self.assertNotIn("cron.schedule", ren)
        # Bara check-villkoret ändras i tabellen.
        self.assertEqual(re.findall(r"(?i)alter table public\.(\w+) (drop|add) constraint (\w+)", ren),
                         [("zeus_byggplaner", "drop", "zeus_byggplaner_status_check"),
                          ("zeus_byggplaner", "add", "zeus_byggplaner_status_check")])
        self.assertIn("'klar'::text, 'sparrad'::text]", ren)

    def test_kontrollen_overst_stoppar_innan_nagot_andras(self):
        kontroll = SQL[SQL.index("do $kontroll418$"):SQL.index("$kontroll418$;")]
        self.assertLess(SQL.index("$kontroll418$;"), SQL.index("alter table"))
        self.assertIn("418: redan installerad; ingenting ändrat.", kontroll)
        self.assertIn("('public.zeus_byggorder_starta(uuid,uuid)', '%s', '{postgres=X/postgres,service_role=X/postgres}')"
                      % FORE, kontroll)
        self.assertIn("$c$%s$c$" % GAMMALT_VILLKOR, kontroll)
        self.assertIn("('public.zeus_moln_bygge_start(uuid,bigint)', '%s', '{postgres=X/postgres,service_role=X/postgres}')"
                      % MOLN_FORE, kontroll)
        for fn in ("zeus_byggplan_sparra(uuid,text)", "zeus_byggplan_hav_sparr(uuid)"):
            self.assertIn("('public.%s')" % fn, kontroll)

    def test_molnstarten_avbryter_rent_f2(self):
        self.assertLess(SQL.index("$ersatt418$;"), SQL.index("do $moln418$"))
        self.assertIn("/ length(s_gammal) <> 1", MOLN)
        gammal, ny = konstant(MOLN, "s_gammal"), konstant(MOLN, "s_ny")
        self.assertTrue(ny.endswith(gammal))
        self.assertIn("k.status = 'begard' and o.status = 'planerad'", ny)
        self.assertIn("pl.status = 'sparrad'", ny)
        self.assertIn("orsak = 'stoppad_fore_start:plan_sparrad'", ny)
        self.assertIn("'moln_stoppad_fore_start'", ny)
        self.assertIn("return null;", ny)
        self.assertIn("'%s'" % MOLN_EFTER, MOLN)
        self.assertIn("'%s'" % MOLN_EFTER, kropp("zeus_selftest_plan_sparr_418"))
        self.assertRegex(SQL, r"(?m)^--   zeus_moln_bygge_start\(uuid,bigint\)\s+%s -> %s$" % (MOLN_FORE, MOLN_EFTER))
        self.assertEqual(konstant(ROLLBACK, "m_gammal"), gammal)
        self.assertEqual(konstant(ROLLBACK, "m_ny"), ny)
        self.assertIn("replace(v, m_ny, m_gammal)", ROLLBACK)
        self.assertIn("not in ('%s', '%s')" % (MOLN_EFTER, MOLN_FORE), ROLLBACK)

    def test_ersattningen_ar_exakt_och_bara_ett_tillagg(self):
        ersatt = SQL[SQL.index("do $ersatt418$"):SQL.index("$ersatt418$;")]
        self.assertIn("/ length(s_gammal) <> 1", ersatt)
        self.assertIn(konstant(SQL, "s_gammal"), konstant(SQL, "s_ny"))
        self.assertIn("pl.status = 'sparrad'", konstant(SQL, "s_ny"))
        self.assertIn("'%s'" % EFTER, ersatt)
        self.assertIn("'%s'" % EFTER, kropp("zeus_selftest_plan_sparr_418"))
        self.assertRegex(SQL, r"(?m)^--   zeus_byggorder_starta\(uuid,uuid\)\s+%s -> %s$" % (FORE, EFTER))
        # Urvalets och köns funktioner ändras inte: den spärrade planen är inte godkand.
        for fn in ("zeus_moln_nasta_bygge", "zeus_byggorder_nasta", "zeus_byggorder_fyll_ko", "zeus_byggplan_planera",
                   "zeus_nasta_plan_hinder", "zeus_byggorder_vilar", "zeus_byggplan_godkann_intern"):
            self.assertNotIn("'public.%s(" % fn, utan_kommentarer(SQL), fn)

    def test_aterstallningen_ar_omvand_och_vagrar_med_sparrad_plan(self):
        for namn in ("s_gammal", "s_ny"):
            self.assertEqual(konstant(SQL, namn), konstant(ROLLBACK, namn), namn)
        self.assertIn("replace(v, s_ny, s_gammal)", ROLLBACK)
        self.assertIn("not in ('%s', '%s')" % (EFTER, FORE), ROLLBACK)
        for fn in NYA:
            self.assertIn("drop function if exists public.%s(" % fn, ROLLBACK)
        # F1: bara en spärrad plan med en senare godkänd version blir ersatt, med händelsen; inget annat skrivs.
        # Utom textkonstanterna (molnstartens källa, som återställningen tar bort).
        ren = utan_kommentarer(re.sub(r"(\$[gn]\$).*?\1", "", ROLLBACK, flags=re.S))
        self.assertNotRegex(ren, r"(?i)\b(delete|truncate)\b")
        self.assertEqual(re.findall(r"(?i)\b(update\s+\S+|insert\s+into\s+\S+)", ren),
                         ["update public.zeus_byggplaner", "insert into public.agent_events"])
        self.assertIn("update public.zeus_byggplaner pl set status = 'ersatt'\n     where pl.status = 'sparrad'", ROLLBACK)
        self.assertIn("and b.version > pl.version and b.status in ('godkand', 'klar', 'ersatt'))", ROLLBACK)
        self.assertIn("'byggplan_sparr_ersatt_418'", ROLLBACK)
        self.assertNotIn("set status = 'godkand'", ROLLBACK)
        self.assertLess(ROLLBACK.index("set status = 'ersatt'"), ROLLBACK.index("418 återställning: en plan är spärrad"))
        self.assertIn("'avslagen'::text, 'klar'::text]));", ROLLBACK)
        self.assertNotIn("'sparrad'::text", ROLLBACK)
        vagra = ROLLBACK.index("418 återställning: en plan är spärrad")
        self.assertLess(ROLLBACK.index("418 återställning: oväntad källa; ingenting ändrat"), ROLLBACK.index("execute replace("))
        self.assertLess(vagra, ROLLBACK.index("execute replace("))
        self.assertLess(vagra, ROLLBACK.index("alter table"))


class Beteende(unittest.TestCase):
    def test_bara_agaren(self):
        for fn in ("zeus_byggplan_sparra", "zeus_byggplan_hav_sparr"):
            k = kropp(fn)
            self.assertTrue(k.lstrip().split("begin", 1)[1].lstrip().startswith("if not public.is_admin() then"), fn)

    def test_sparren(self):
        k = kropp("zeus_byggplan_sparra")
        self.assertIn("if length(v_orsak) < 3 or length(v_orsak) > 500 then", k)
        self.assertIn("for update", k)
        self.assertIn("if pl.status not in ('godkand', 'sparrad') then", k)
        self.assertIn("update zeus_byggplaner set status = 'sparrad' where id = pl.id and status = 'godkand';", k)
        self.assertIn("'byggplan_sparrad_418'", k)
        self.assertIn("'orsak', v_orsak", k)
        # Ordrar ändras inte av spärren.
        self.assertNotRegex(k, r"(?i)update\s+zeus_byggorder\b")

    def test_havningen(self):
        k = kropp("zeus_byggplan_hav_sparr")
        self.assertIn("perform zeus_byggorder_budget_las_projekt(", k)
        self.assertLess(k.index("zeus_byggorder_budget_las_projekt"), k.index("for update"))
        self.assertIn("if pl.status <> 'sparrad' then", k)
        self.assertIn("and (b.version > pl.version or b.status in ('forslag', 'godkand'))) then", k)
        # F1: en senare godkänd version gör den spärrade planen ersatt, före vägran och aldrig godkänd.
        ersatt = k.index("and b.version > pl.version and b.status in ('godkand', 'klar', 'ersatt')) then")
        self.assertLess(k.index("if pl.status <> 'sparrad' then"), ersatt)
        self.assertLess(ersatt, k.index("update zeus_byggplaner set status = 'ersatt' where id = pl.id and status = 'sparrad';"))
        self.assertLess(ersatt, k.index("and (b.version > pl.version or b.status in ('forslag', 'godkand'))) then"))
        self.assertIn("'byggplan_sparr_ersatt_418'", k)
        self.assertIn("update zeus_byggplaner set status = 'godkand' where id = pl.id and status = 'sparrad';", k)
        self.assertIn("'byggplan_sparr_havd_418'", k)

    def test_inga_andra_rader_skrivs(self):
        ren = utan_kommentarer(SQL)
        for tabell in ("zeus_byggorder", "zeus_agarbeslut", "zeus_projektmandat", "zeus_installningar", "agent_tasks",
                       "zeus_arende", "board_projects"):
            self.assertNotRegex(ren, r"(?i)\b(insert\s+into|update|delete\s+from)\s+(public\.)?%s\b" % tabell, tabell)
        self.assertEqual(len(re.findall(r"(?i)\bupdate\s+zeus_byggplaner\b", ren)), 3)
        # F2: molnstarten skriver bara den egna körningen och händelsen, som sina andra kontroller.
        self.assertEqual(len(re.findall(r"(?i)\bupdate\s+zeus_moln_korningar\b", ren)), 1)

    def test_rattigheter_och_search_path(self):
        ratt = SQL[SQL.index("do $ratt418$"):SQL.index("$ratt418$;")]
        for fn in NYA:
            self.assertIn("revoke all on function public.%s(" % fn, ratt)
        self.assertIn("grant execute on function public.zeus_byggplan_sparra(uuid, text) to authenticated, service_role;", ratt)
        self.assertIn("grant execute on function public.zeus_byggplan_hav_sparr(uuid) to authenticated, service_role;", ratt)
        self.assertNotIn("zeus_selftest_plan_sparr_418() to", ratt)
        self.assertEqual(SQL.count("security definer set search_path = public, pg_temp"), len(NYA))

    def test_sjalvtestet_las_bara(self):
        s = kropp("zeus_selftest_plan_sparr_418")
        self.assertNotRegex(s, r"(?i)\b(insert|update|delete)\b")
        self.assertEqual(len(re.findall(r"return query select '\d\. ", s)), 5)


class Prov(unittest.TestCase):
    def test_beteendeprovet_ar_isolerat(self):
        self.assertTrue(PROV_SQL.split("\n\\set ON_ERROR_STOP 1", 1)[1].lstrip().startswith("set client_min_messages"))
        self.assertIn("\nbegin;\n", PROV_SQL)
        self.assertTrue(PROV_SQL.rstrip().endswith("rollback;\n\\endif"))
        self.assertIn("\\if :{?sparr418_commit}\ncommit;\n\\else\n", PROV_SQL)
        self.assertIn("\\i :rollback418", PROV_SQL)
        self.assertEqual(len(re.findall(r"pg_temp\.ok418\(", PROV_SQL)) - 1, 24)
        self.assertIn("savepoint f1_418;", PROV_SQL)
        self.assertIn("rollback to savepoint f2_418;", PROV_SQL)
        self.assertIn("'avbruten:stoppad_fore_start:plan_sparrad'", PROV_SQL)
        for fn in ("zeus_moln_nasta_bygge()", "zeus_byggorder_nasta(", "zeus_byggorder_fyll_ko()", "zeus_byggorder_starta(",
                   "zeus_byggplan_planera()", "zeus_nasta_plan_hinder(", "zeus_byggplan_godkann("):
            self.assertIn(fn, PROV_SQL)

    def test_slutprovet_kedjan_och_ci(self):
        self.assertRegex(KEDJA, r'SLUTPROV="[^"]* 386:4 418:4 389:3 ')
        self.assertIn('if [ "$(basename "$f")" = "418_plan_sparr.sql" ]; then continue; fi', KEDJA)
        self.assertIn('if hoppa 418; then :; elif ! sh "$DIR/plan_sparr_418.sh" "$DB"', KEDJA)
        self.assertIn("366, 418, 386, 415, 388, 404 |", CI)
        self.assertIn("= 24 ", PROV_SH)
        self.assertIn("-v sparr418_commit=1", PROV_SH)
        self.assertIn("= 23 ", PROV_SH)
        self.assertIn("= 5/5", PROV_SH)
        self.assertIn("410_projektledare_fore_plan", PROV_SH)
        self.assertIn("418 återställning: en plan är spärrad utan senare godkänd version", PROV_SH)
        self.assertEqual(len(re.findall(r"(?m)^mutera m\d ", PROV_SH)), 5)

    def test_nattprovet_hoppar_over_418(self):
        probe = (ROOT / "docs/reviews/nightly-isolation-2026-11-15/legacy_pass_probe.py").read_text(encoding="utf-8")
        start = probe.index("if number == 418:")
        self.assertIn("continue", probe[start:probe.index("\n            dependency = ", start)])

    def test_status(self):
        self.assertNotIn("418", STATUS["ej_i_drift"])
        self.assertIn("418", STATUS["i_drift"])
        text = STATUS["driftordning"]["418"]
        self.assertIn(hashlib.sha256(SQL.encode()).hexdigest(), text)
        self.assertIn(hashlib.sha256(ROLLBACK.encode()).hexdigest(), text)
        self.assertIn("supabase/rollback/418_plan_sparr.sql", text)
        self.assertIn("select count(*) filter (where ok is true), count(*) from public.zeus_selftest_plan_sparr_418()", text)
        self.assertIn("väntat 5/5", text)
        self.assertIn("Kräver 185, 226, 229 och 400 i drift", text)
        self.assertIn("ersatt", text)
        self.assertIn("stoppad_fore_start:plan_sparrad", text)
        self.assertEqual(text.count("Advisors väntas bli 26/0/168/1 från 26/0/166/1"), 1)

    def test_reservationen(self):
        self.assertEqual(RESERVATION["nummer"], 418)
        self.assertEqual(RESERVATION["agare"], "claude")
        self.assertEqual(RESERVATION["gren"], "claude/plan-sparr")
        self.assertEqual(RESERVATION["status"], "reserverad")


if __name__ == "__main__":
    unittest.main()
