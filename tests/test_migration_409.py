"""409: ett tekniskt planstopp stannar hos Zeus, och ett kvotstopp är inget nekat planförslag (#1334 punkt 1–2).

Beteendet prövas i databasen (tests/db/planstopp_409.sh och .sql, slutprov 409 i tests/db/selftest.sh). Här prövas att
filerna gör det de säger: kontrollen överst, de exakta textersättningarna och deras md5-värden i migrationen,
självtestet och återställningen, att inget ägarreserverat skrivs (godkännanden, budget, frågor), att ärendet för ett
tekniskt stopp läggs hos zeus, rättigheterna, provets isolering, listorna (STATUS, SLUTPROV, CI.md, reservationen) och
sha256.
"""
import hashlib
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONER = ROOT / "supabase/migrations"
NAMN = "409_planstopp_reserv.sql"
SQL = (MIGRATIONER / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
STATUS = json.loads((MIGRATIONER / "STATUS.json").read_text(encoding="utf-8"))
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
CI = (ROOT / "docs/zeus/CI.md").read_text(encoding="utf-8")
PROV_SH = (ROOT / "tests/db/planstopp_409.sh").read_text(encoding="utf-8")
PROV_SQL = (ROOT / "tests/db/planstopp_409.sql").read_text(encoding="utf-8")
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/409.json").read_text(encoding="utf-8"))

# Ersatta funktioner: före (driftens 2026-12-04) och efter.
ERSATTA = {
    "zeus_plan_omforsok_356(uuid)": ("0530a48b2a83a0a4dffb9762ceb924f3", "aa78a356371fe2c50a39de2ef61488de"),
    "zeus_nasta_plan_lagg(uuid,text)": ("9146c01989a2a2ff639d33c24a365c74", "f8440cef727c817ee97527c84208e5de"),
    "zeus_byggplan_planera()": ("2c54584a06859209526e56fe1aa4f5ed", "53b6561d56b6155df1ec24c6b43f94dd"),
    "zeus_selftest_g0_kedja_400()": ("1a203a7acaf419da89be14648f3fc4a5", "b604d8a0f4eeadd46faddfe5462aa2dd"),
}
NYA = ["zeus_plan_stopp_409", "zeus_plan_tekniskt_stopp_409", "zeus_plan_vantelage_409", "zeus_plan_arenden_409",
       "zeus_selftest_planstopp_409"]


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
    def test_nya_funktioner_och_inga_andra_ersatta(self):
        self.assertEqual(sorted(re.findall(r"(?m)^create function public\.(\w+)\(", SQL)), sorted(NYA))
        ren = utan_kommentarer(SQL)
        self.assertNotRegex(ren, r"(?i)create\s+or\s+replace")
        self.assertNotRegex(ren, r"(?i)\b(drop|alter)\s+(function|trigger|view|table)")
        self.assertNotRegex(ren, r"(?i)\bcreate\s+(table|trigger)\b")
        self.assertNotIn("cron.schedule", ren)

    def test_kontrollen_overst_stoppar_innan_nagot_andras(self):
        kontroll = SQL[SQL.index("do $kontroll409$"):SQL.index("$kontroll409$;")]
        self.assertLess(SQL.index("$kontroll409$;"), SQL.index("create function public."))
        self.assertIn("409: redan installerad; ingenting ändrat.", kontroll)
        for fn, (fore, _) in ERSATTA.items():
            self.assertIn("('public.%s', '%s', true)" % (fn, fore), kontroll)
        for fn in ("zeus_plan_stopp_409(uuid)", "zeus_plan_tekniskt_stopp_409(uuid)", "zeus_plan_vantelage_409(uuid,uuid)",
                   "zeus_plan_arenden_409()"):
            self.assertIn("('public.%s')" % fn, kontroll)

    def test_efter_md5_ar_samma_i_migrationen_sjalvtestet_och_aterstallningen(self):
        ersatt = SQL[SQL.index("do $ersatt409$"):SQL.index("$ersatt409$;")]
        sjalvtest = kropp("zeus_selftest_planstopp_409")
        for fn, (fore, efter) in ERSATTA.items():
            self.assertIn("'%s'" % efter, ersatt, fn)
            self.assertIn("'%s'" % efter, sjalvtest, fn)
            self.assertIn("'%s'" % fore, ROLLBACK, fn)
            self.assertIn("'%s'" % efter, ROLLBACK, fn)
            self.assertRegex(SQL, r"(?m)^--   %s\s+%s -> %s$" % (re.escape(fn), fore, efter))
        # 400:s självtest får de nya värdena för exakt de två funktioner det vaktar och som 409 ersätter.
        self.assertIn("'0530a48b2a83a0a4dffb9762ceb924f3', ''))) / 32 <> 2", ersatt)
        self.assertIn("'2c54584a06859209526e56fe1aa4f5ed', ''))) / 32 <> 2", ersatt)

    def test_ersattningarna_ar_exakta_och_raknade(self):
        ersatt = SQL[SQL.index("do $ersatt409$"):SQL.index("$ersatt409$;")]
        self.assertIn("/ length(o_gammal1) <> 1", ersatt)
        self.assertIn("/ length(o_gammal2) <> 2", ersatt)
        self.assertIn("/ length(o_gammal3) <> 1", ersatt)
        self.assertIn("/ length(l_gammal) <> 1", ersatt)
        self.assertIn("/ length(p_gammal) <> 1", ersatt)
        # Varje ny text innehåller den gamla (bara tillägg), utom omförsöksstycket som behåller den gamla i else-grenen.
        for gammal, ny in (("o_gammal1", "o_ny1"), ("o_gammal2", "o_ny2"), ("p_gammal", "p_ny"), ("l_gammal", "l_ny")):
            self.assertIn(konstant(SQL, gammal), konstant(SQL, ny))
        self.assertIn("'val_belagt', v_belagt", konstant(SQL, "o_ny3"))
        # 367 kräver att stycket efter 363:s svarsformat börjar med "Omförsök (356): ".
        for gren in konstant(SQL, "l_ny").split("else"):
            self.assertIn(r"E'\n\nOmförsök (356): ", gren)

    def test_aterstallningen_har_samma_texter_omvant(self):
        for namn in ("o_gammal1", "o_ny1", "o_gammal2", "o_ny2", "o_gammal3", "o_ny3", "l_gammal", "l_ny", "p_gammal", "p_ny"):
            self.assertEqual(konstant(SQL, namn), konstant(ROLLBACK, namn), namn)
        self.assertIn("replace(replace(replace(v, o_ny3, o_gammal3), o_ny2, o_gammal2), o_ny1, o_gammal1)", ROLLBACK)
        self.assertIn("replace(v, l_ny, l_gammal)", ROLLBACK)
        self.assertIn("replace(v, p_ny, p_gammal)", ROLLBACK)
        for fn in NYA:
            self.assertIn("drop function if exists public.%s(" % fn, ROLLBACK)
        self.assertNotRegex(utan_kommentarer(ROLLBACK), r"(?i)\b(update|delete|insert|truncate)\b")
        # Kontrollen före ändringen: en okänd källa ändrar ingenting.
        self.assertLess(ROLLBACK.index("409 återställning: oväntad källa; ingenting ändrat"),
                        ROLLBACK.index("execute replace("))


class Beteende(unittest.TestCase):
    def test_klassningen(self):
        k = kropp("zeus_plan_stopp_409")
        self.assertLess(k.index("'nekat'"), k.index("'verifierare'"))
        self.assertLess(k.index("'verifierare'"), k.index("'kvot'"))
        self.assertIn("zeus_plan_formatfel_356(p_task)", k)
        self.assertIn("'^växeln HTTP 429'", k)
        self.assertIn("'^växeln HTTP 409'", k)
        self.assertIn("l.status <> 'hoppad'", k)  # hoppen efter uppdragets sista anrop
        self.assertIn("return 'otillganglig';", k)
        self.assertIn("in ('kvot', 'otillganglig', 'policy')", kropp("zeus_plan_tekniskt_stopp_409"))

    def test_laget_ar_projekt_och_uppgiftsbundet(self):
        v = kropp("zeus_plan_vantelage_409")
        # Ingen rankning från arbetsytan: läget läser bara uppdragets egna modellval.
        self.assertNotIn("'ranking'", v)
        self.assertIn("e.task_id = p_task and e.event_type = 'modellval'", v)
        self.assertIn("t.goal not like v_mal", v)
        # 273:s kandidatvillkor för en behörig reserv.
        for villkor in ("zeus_modell_godkannande g on g.klass = 'skriva'", "g.godkand", "zeus_model_prices_idag mp",
                        "p.aktiv", "w.vaxel_pa", "r.provider = any (w.tillatna_leverantorer)",
                        "zeus_vaxel_implementerade()", "l.status = 'klar' and l.kostnad_sek is not null and l.tokens_out > 0",
                        "not (r.provider = any (v_nekfam))"):
            self.assertIn(villkor, v)
        # Taket och tiden: ingen blind loop.
        self.assertIn("v_tillats := v_omf < v_max and (v_reserv is not null or (v_nasta is not null and now() >= v_nasta));", v)
        self.assertIn("'Europe/Stockholm') + interval '1 day'", v)
        self.assertIn("v_forsta + interval '24 hours'", v)

    def test_arendet_ligger_hos_zeus_och_inget_agarreserverat_skrivs(self):
        a = kropp("zeus_plan_arenden_409")
        self.assertIn("v_ansvarig := 'zeus';", a)
        self.assertIn("set ansvarig = v_ansvarig", a)
        # claude bara i grenen för ett faktiskt nekat förslag (356:s ärende tillbaka).
        self.assertEqual(utan_kommentarer(SQL).count("'claude'"), 1)
        self.assertIn("a.status = 'oppen'", a)
        self.assertIn("' Ingen fråga till ägaren och ingen överlämning till Claude eller Codex.'", a)
        self.assertIn("in ('kvot', 'otillganglig', 'policy', 'verifierare')", a)
        ren = utan_kommentarer(SQL)
        for tabell in ("zeus_modell_godkannande", "zeus_agarbeslut", "zeus_projekt_budgethojningar", "zeus_projektmandat",
                       "zeus_installningar", "zeus_byggorder", "zeus_vaxel_log"):
            self.assertNotRegex(ren, r"(?i)\b(insert\s+into|update|delete\s+from)\s+(public\.)?%s\b" % tabell, tabell)
        self.assertNotIn("'ansvarig', 'claude'", ren)
        self.assertNotIn("ansvarig = 'claude'", ren)
        self.assertNotIn("'agaren'", ren)

    def test_nekat_efter_tekniskt_stopp_ger_356s_arende(self):
        a = kropp("zeus_plan_arenden_409")
        nekat = a[a.index("if v_stopp = 'nekat' then"):a.index("continue when v_stopp not in")]
        # 409:s kännetecken är händelsen för ärendet, inte rubriken.
        self.assertIn("e.event_type = 'byggplan_tekniskt_stopp_409' and e.data ->> 'arende' = r.id::text", nekat)
        self.assertNotIn("r.rubrik", nekat)
        self.assertIn("v_ansvarig := 'claude';", nekat)
        self.assertIn("v_klass := 'arbete';", nekat)
        self.assertIn("' står still: planförslaget nekades', 200)", nekat)
        # Samma åtgärdstext som 356:s zeus_plan_arende_356, ordagrant.
        m356 = (MIGRATIONER / "356_plan_omforsok.sql").read_text(encoding="utf-8")
        text356 = re.search(r"'nasta_atgard', ('Ge planeringen.*?'Ingen fråga till ägaren\.')", m356, re.S).group(1)
        text409 = re.search(r"v_atgard := ('Ge planeringen.*?'Ingen fråga till ägaren\.');", nekat, re.S).group(1)
        delar = lambda t: "".join(re.findall(r"'((?:[^']|'')*)'", t))
        self.assertEqual(delar(text356), delar(text409))

    def test_upprepat_kvotstopp_och_inaktiva_projekt(self):
        v = kropp("zeus_plan_vantelage_409")
        # Upprepat: alltid en omprövningstid (kvot nästa dygn, otillgänglig sex timmar), och "i rad" nollställs av
        # allt som inte är ett kvot- eller otillgänglighetsstopp.
        self.assertNotIn("then null", v[v.index("v_nasta := case"):v.index("  end;", v.index("v_nasta := case"))])
        self.assertIn("when v_stopp in ('kvot', 'otillganglig') and v_upprepade >= 2 then v_slut + interval '6 hours'", v)
        self.assertIn("coalesce(zeus_plan_stopp_409(y.id), '-') not in ('kvot', 'otillganglig')", v)
        self.assertIn("zeus_plan_stopp_409(x.id) in ('kvot', 'otillganglig')", v)
        self.assertIn("Zeus utreder; nästa omprövning ' || v_tid", v)
        self.assertIn("'tekniskt stopp (upprepat): '", v)
        a = kropp("zeus_plan_arenden_409")
        self.assertIn("and bp.status = 'aktiv' and bp.phase not in ('Pausat', 'Avvecklat') and not zeus_projekt_pausar(bp.id)", a)
        # Underlaget hålls aktuellt utan händelse när det synliga läget är oförändrat.
        self.assertIn("update zeus_arende set underlag = v\n       where id = r.id and status = 'oppen' and underlag is distinct from v;", a)

    def test_nattprovet_hoppar_over_409(self):
        probe = (ROOT / "docs/reviews/nightly-isolation-2026-11-15/legacy_pass_probe.py").read_text(encoding="utf-8")
        start = probe.index("if number == 409:")
        self.assertIn("continue", probe[start:probe.index("\n            dependency = ", start)])

    def test_rattigheter_och_search_path(self):
        ratt = SQL[SQL.index("do $ratt409$"):SQL.index("$ratt409$;")]
        for fn in NYA:
            self.assertIn(fn, ratt)
        self.assertEqual(SQL.count("security definer set search_path = public, pg_temp"), len(NYA))
        self.assertIn("revoke all on function public.%s from public, anon, authenticated, service_role", ratt)
        self.assertNotRegex(utan_kommentarer(SQL), r"(?i)\bgrant\b")

    def test_sjalvtestet_las_bara(self):
        s = kropp("zeus_selftest_planstopp_409")
        self.assertNotRegex(s, r"(?i)\b(insert|update|delete)\b")
        self.assertEqual(len(re.findall(r"return query select '\d\. ", s)), 4)


class Prov(unittest.TestCase):
    def test_beteendeprovet_ar_isolerat(self):
        self.assertTrue(PROV_SQL.split("\n\\set ON_ERROR_STOP 1", 1)[1].lstrip().startswith("set client_min_messages"))
        self.assertIn("\nbegin;\n", PROV_SQL)
        self.assertTrue(PROV_SQL.rstrip().endswith("rollback;"))
        self.assertEqual(len(re.findall(r"raise notice '409 OK: ", PROV_SQL)), 13)
        # Godkännandet i del 4 finns bara i provets transaktion och tas bort före nästa del.
        self.assertEqual(PROV_SQL.count("insert into zeus_modell_godkannande"), 1)
        self.assertEqual(PROV_SQL.count("delete from zeus_modell_godkannande where klass = 'skriva';"), 1)
        # Vattenstoppets hopp som i drift: ett kvothopp för Opus och sex policyhopp.
        self.assertIn("'växeln HTTP 409 ingen_modell: 1x kvot, 6x okänd. Se Växelns logg.'", PROV_SQL)
        self.assertEqual(PROV_SQL.count(":policy'", PROV_SQL.index("insert into vatten"), PROV_SQL.index("-- ---", PROV_SQL.index("insert into vatten"))), 6)

    def test_slutprovet_kedjan_och_ci(self):
        self.assertRegex(KEDJA, r'SLUTPROV="[^"]*\b409:2 (?:\d{3}:\d )*401:2"')
        self.assertIn('if [ "$(basename "$f")" = "409_planstopp_reserv.sql" ]; then continue; fi', KEDJA)
        self.assertIn('if hoppa 409; then :; elif ! sh "$DIR/planstopp_409.sh" "$DB"', KEDJA)
        self.assertRegex(CI, r"385, 409, (?:\d{3}, )*384, 401 \|")
        for lasta in ("395, 403 |", "384, 401 |", "388, 404 |", "399, 400 |"):
            self.assertIn(lasta, CI)
        self.assertIn("planstopp_409.sql", PROV_SH)
        self.assertIn("= 13 ", PROV_SH)
        self.assertIn("= 4/4", PROV_SH)
        self.assertIn("405_infra_start", PROV_SH)

    def test_status(self):
        self.assertIn("409", STATUS["ej_i_drift"])
        self.assertNotIn("409", STATUS["i_drift"])
        text = STATUS["driftordning"]["409"]
        self.assertIn(hashlib.sha256(SQL.encode()).hexdigest(), text)
        self.assertIn(hashlib.sha256(ROLLBACK.encode()).hexdigest(), text)
        self.assertIn("supabase/rollback/409_planstopp_reserv.sql", text)
        self.assertIn("select count(*) filter (where ok is true), count(*) from public.zeus_selftest_planstopp_409()", text)
        self.assertIn("väntat 4/4", text)
        self.assertIn("Kräver 253, 261, 273, 356, 363, 367 och 400 i drift", text)
        ordning = list(STATUS["driftordning"])
        self.assertLess(ordning.index("405"), ordning.index("409"))

    def test_reservationen(self):
        self.assertEqual(RESERVATION["nummer"], 409)
        self.assertEqual(RESERVATION["agare"], "claude")
        self.assertEqual(RESERVATION["gren"], "claude/1334-planstopp-reserv")


if __name__ == "__main__":
    unittest.main()
