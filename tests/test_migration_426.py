"""426: en plan som bara läggs om av tekniska skäl godkänns av Zeus själv, och tekniska utredningar går till
projektledaren (ägarens beslut 2026-12-07).

Beteendet prövas i databasen (tests/db/teknisk_omplanering_426.sh och .sql, slutprov 426 i tests/db/selftest.sh). Här
prövas att filerna gör det de säger: kontrollen överst med md5 för godkännandevägen och de ersatta funktionerna, att
jämförelsen har varje villkor (ursprung, tekniskt stopp, ägarens riktning, baslinje, gapsteg, budget, externa effekter,
sökvägar, kedjetak), att godkännandet går genom 189:s väg och rullas tillbaka när planen inte godkänns, att 269 lämnar
tekniska ärenden till projektledaren genom 390:s väg med reserv till ägaren, att inga nya rättigheter eller tabeller och
bara omprövningens cron-jobb läggs till och inget raderas, återställningen och listorna (STATUS, SLUTPROV, CI.md,
reservationen) med sha256. Rättningen efter granskningen av PR #1406 (kommentar 7488362136): 370:s väntan loggas som
vantar_syskon och prövas om av zeus_teknisk_plan_omprova_426 med 370:s villkor, och föregångaren loggas bara när raden
uppdaterades (foregaende_saknas för resten).
"""
import hashlib
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONER = ROOT / "supabase/migrations"
NAMN = "426_teknisk_omplanering_auto.sql"
SQL = (MIGRATIONER / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
STATUS = json.loads((MIGRATIONER / "STATUS.json").read_text(encoding="utf-8"))
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
CI = (ROOT / "docs/zeus/CI.md").read_text(encoding="utf-8")
PROV_SH = (ROOT / "tests/db/teknisk_omplanering_426.sh").read_text(encoding="utf-8")
PROV_SQL = (ROOT / "tests/db/teknisk_omplanering_426.sql").read_text(encoding="utf-8")
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/426.json").read_text(encoding="utf-8"))
# Ersatta funktioner: md5(pg_get_functiondef) före (lika med driften 2026-12-07) och efter.
MD5 = {
    "zeus_utredning_agarfraga_269": ("daa3b4aedbd3123049871d96806a4f6a", "15d1a358e62a9de8c1912ad8948185ab"),
    "zeus_selftest_kontrollprov_335": ("94fbcb27f64f5820f97debd544c5d468", "f5d8f587315c0935eaf0490ab53adf38"),
}
# Oförändrade: godkännandevägen (189), svarets lås (317), 408:s plankort och 377:s väckning.
OFORANDRADE = {
    "zeus_byggplan_fran_beslutsko()": "0d7d48fa129d2c6b98997deb57281a19",
    "zeus_byggplan_godkann_intern(uuid,text)": "98257c8f4980176dd3fdcfe942d92708",
    "zeus_agarbeslut_svar_spara()": "110bf9b54f729ece3683586bf96232b2",
    "zeus_agarbeslut_frys_317()": "34d91e1e5412342e3112371e8ea39d3a",
    "zeus_agarkort_plan_408()": "61f2857e9cb659cbac0337f261cafdef",
    "zeus_projektledare_vack(uuid,text,jsonb)": "8f0bc0b5a41bc9415b39889b1c76e01d",
}
NYA = ("zeus_teknisk_plan_vardar_426", "zeus_teknisk_plan_kanaler_426", "zeus_teknisk_plan_i_sjalvtest_426",
       "zeus_teknisk_plan_jamfor_426", "zeus_teknisk_plan_svara_426", "zeus_teknisk_plan_prova_426",
       "zeus_teknisk_plan_kort_426", "zeus_teknisk_plan_svep_426", "zeus_teknisk_plan_omprova_426",
       "zeus_utredning_till_projektledare_426", "zeus_selftest_teknisk_plan_426")
SECDEF = ("zeus_teknisk_plan_jamfor_426", "zeus_teknisk_plan_svara_426", "zeus_teknisk_plan_prova_426",
          "zeus_teknisk_plan_kort_426", "zeus_teknisk_plan_svep_426", "zeus_teknisk_plan_omprova_426",
          "zeus_utredning_till_projektledare_426", "zeus_selftest_teknisk_plan_426")
CRON = ("perform cron.schedule('zeus-teknisk-plan-omprov-426', '5,15,25,35,45,55 0,4-23 * * *',\n"
        "      'select public.zeus_teknisk_plan_omprova_426()');")


def utan_kommentarer(sql):
    return "\n".join(rad.split("--", 1)[0] for rad in sql.split("\n"))


def block(sql, namn):
    start = sql.index("do $%s$" % namn)
    return sql[start:sql.index("end $%s$;" % namn, start)]


def funktion(sql, namn):
    start = sql.index("create function public.%s(" % namn)
    return sql[start:sql.index("$$;", sql.index("$$", start) + 2) + 3]


class Migration426(unittest.TestCase):
    def test_kontrollen_overst_stoppar_innan_nagot_andras(self):
        slut = SQL.index("end $kontroll426$;")
        for forsta in ("create function public.", "create trigger", "do $utredning426$", "do $kontrollprov426$",
                       "do $engang426$"):
            self.assertLess(slut, SQL.index(forsta), forsta)
        kontroll = SQL[:slut]
        self.assertIn("426: redan installerad; ingenting ändrat.", kontroll)
        for fore, _ in MD5.values():
            self.assertIn(fore, kontroll)
        for fn, md5 in OFORANDRADE.items():
            self.assertIn("('public.%s', '%s')" % (fn, md5), kontroll)
        self.assertIn("zeus_byggplan_fran_beslutsko", kontroll)
        self.assertIn("zeus_projektledare_arbete_390", kontroll)

    def test_ersattningar_exakt_en_gang_med_md5_efter(self):
        for namn, fn in (("utredning426", "zeus_utredning_agarfraga_269"), ("kontrollprov426", "zeus_selftest_kontrollprov_335")):
            b = block(SQL, namn)
            self.assertIn("/ length(s_gammal) <> 1", b)
            self.assertIn("execute replace(fore, s_gammal, s_ny);", b)
            self.assertIn(MD5[fn][1], b)
        u = block(SQL, "utredning426")
        self.assertIn("if zeus_utredning_till_projektledare_426(a.id, v_kategori, v_orsak) then", u)
        # Överlämningen står direkt före kortet, efter att ett befintligt kort och kategorin är kända.
        self.assertIn("  v_id := zeus_agarbeslut_skapa_v2(jsonb_build_object($g$", u)

    def test_jamforelsen_har_varje_villkor(self):
        j = funktion(SQL, "zeus_teknisk_plan_jamfor_426")
        for villkor in (
                "b.status <> 'vantar' or b.svar is not null",
                "b.fragat_av <> 'zeus' or coalesce(b.kategori, 'riktning') <> 'riktning'",
                "b.kostnad_sek <> pl.total_sek",
                "zeus_installning('nodstopp')",
                "zeus_projekt_pausar(pl.project_id)",
                "x.event_type = 'stopp367_omplanering'",
                "position('ÄGARENS RIKTNING' in coalesce(v_mal, '')) > 0",
                "g.status <> 'godkand'",
                "'kostnadstak', 'tidstak', 'stegtak', 'budget', 'skyddsregel', 'forbedomning'",
                "'byggorder_tekniskt_stopp_424'",
                "y.status = 'avslagen'",
                "y.svar = 'nej'",
                "from zeus_overstyrningar y",
                "from zeus_projekt_tillagg y",
                "from zeus_projektmandat y",
                "'[BASELINE ' || m.analys_id || ']'",
                "a.status in ('vantar_svar', 'justeras')",
                "v_gap_ny is distinct from v_gap_kvar",
                "if cardinality(v_krav_borta) > 0 then",
                "lower(btrim(k2)) = lower(btrim(k))",
                "d2 ->> 'gap_steg' = d ->> 'gap_steg'",
                "o.status = 'godkand'",
                "if pl.total_sek > v_kvar_gammal then",
                "sum((d ->> 'uppskattad_sek')::numeric)",
                "zeus_budget_undantag_400(pl.project_id)",
                "zeus_projekt_budget_400(pl.project_id) - zeus_projekt_atagande_400(pl.project_id)",
                "zeus_byggplan_kvar(pl.project_id)",
                "if cardinality(v_vardar) > 0 then",
                "if cardinality(v_kanaler) > 0 then",
                "coalesce(d ->> 'klass', '') <> 'koda-liten'",
                "s ~ '^tests/[A-Za-z0-9._/-]+$' and s not like '%..%' and s = any(v_tillatna)",
                "inte (?:är )?en tillåten sökväg",
                "if v_kedja >= 2 then",
                "'en återstående del i den gamla planen saknar gap_steg; kraven kan inte jämföras'",
                "'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'"):
            self.assertIn(villkor, j, villkor)
        self.assertIn("stable security definer", j)
        # Jämförelsen läser bara.
        self.assertNotRegex(utan_kommentarer(j), r"(?i)\b(insert|update|delete)\b")

    def test_godkannandet_gar_genom_189_och_rullas_tillbaka(self):
        sv = funktion(SQL, "zeus_teknisk_plan_svara_426")
        self.assertIn("set status = 'ja', svar = 'ja', svar_av = left(p_svar_av, 200), besvarad_at = now()", sv)
        self.assertIn("where id = p_kort and status = 'vantar' and svar is null;", sv)
        self.assertIn("perform set_config('zeus.svar_backfill', '1', true);", sv)
        self.assertIn("perform set_config('request.jwt.claims', '', true);", sv)
        p = funktion(SQL, "zeus_teknisk_plan_prova_426")
        self.assertIn("'zeus_teknisk_omplanering_426: plan v'", p)
        self.assertIn("b.status = 'verkstalld' and p.status = 'godkand'", p)
        self.assertIn("raise exception 'zeus_spärr: planen godkändes inte (%)'", p)
        self.assertIn("'Godkänd av Zeus (426):", p)
        # Kedjetakets händelse skrivs i samma block som svaret (ett fel rullar tillbaka godkännandet).
        blk = p[p.index("perform zeus_teknisk_plan_svara_426("):p.index("v_utfall := 'godkand';")]
        self.assertIn("insert into agent_events", blk)
        self.assertIn("'plan_teknisk_omplanering_426'", p)
        # Föregångaren (kedjeprovet 2026-12-07): efter verkställningen, i samma block, bara när null, samma gap_steg,
        # med zeus.byggorder_fn; forsok rörs inte (ingen rättning); paren står i händelsen.
        fg = p
        upd = p[p.index("raise exception 'zeus_spärr: planen godkändes inte (%)'"):p.index("v_utfall := 'godkand';")]
        self.assertIn("update zeus_byggorder set foregaende = r.gammal where id = r.ny and foregaende is null returning id into v_id;", upd)
        # Rättningen efter PR #1406: paret loggas bara när raden uppdaterades; resten står i foregaende_saknas.
        lank = upd[upd.index("returning id into v_id;"):upd.index("end loop;")]
        self.assertIn("if v_id is not null then", lank)
        self.assertIn("v_fg := v_fg || jsonb_build_array(", lank)
        self.assertIn("v_id := null;", upd[:upd.index("returning id into v_id;")])
        self.assertIn("not exists (select 1 from jsonb_array_elements(v_fg) f where f ->> 'foregaende' = s.id::text)", upd)
        self.assertIn("'foregaende_saknas', v_saknas", upd)
        self.assertIn("perform set_config('zeus.byggorder_fn', '1', true);", upd)
        self.assertIn("and (nd ->> 'gap_steg')::numeric = (gd.gd ->> 'gap_steg')::numeric", upd)
        self.assertIn("join zeus_byggorder n on n.plan_id = pn.id and n.del_nr::text = nd ->> 'nr' and n.foregaende is null", upd)
        self.assertIn("where s.status = 'stoppad'", upd)
        self.assertNotRegex(upd, r"forsok\s*=")
        self.assertIn("'orsak', 'inom mål, krav och budget', 'foregaende', v_fg,", fg)
        # Godkännandet anropar aldrig zeus_byggplan_godkann_intern direkt: 189:s trigger gör det.
        self.assertNotRegex(utan_kommentarer(SQL), r"(perform|:=|select)\s+zeus_byggplan_godkann_intern\(")
        m = re.search(r"create trigger (\S+) after update of byggplan_id on public\.zeus_agarbeslut\s+for each row when \((.*?)\)\s+execute",
                      SQL, re.S)
        self.assertIsNotNone(m)
        self.assertEqual(m[1], "zeus_agarbeslut_agarkort_plan_z426")
        self.assertLess("zeus_agarbeslut_agarkort_plan_408", m[1])
        self.assertIn("old.byggplan_id is null and new.byggplan_id is not null and new.status = 'vantar'", m[2])
        k = funktion(SQL, "zeus_teknisk_plan_kort_426")
        self.assertIn("zeus_teknisk_plan_i_sjalvtest_426(v_kontext)", k)
        self.assertIn("exception when others then", k)

    def test_370_vantan_loggas_och_provas_om(self):
        p = funktion(SQL, "zeus_teknisk_plan_prova_426")
        fel = p[p.index("v_utfall := 'godkand';"):p.index("elsif j ? 'omplanering'")]
        # Tillbakarullningen står kvar: väntan fångas i samma undantag som felet, inget ja sparas.
        self.assertIn("exception when others then", fel)
        self.assertIn("if sqlerrm like '%370: väntar på pågående delar%' then", fel)
        self.assertIn("v_utfall := 'vantar_syskon';", fel)
        self.assertIn("v_utfall := 'fel';", fel)
        self.assertIn("if v_utfall in ('till_agaren', 'fel', 'vantar_syskon') then", p)
        o = funktion(SQL, "zeus_teknisk_plan_omprova_426")
        for villkor in ("b.status = 'vantar' and b.svar is null and p.status = 'forslag'",
                        "e.event_type = 'plan_teknisk_omplanering_426' and e.data ->> 'agarbeslut_id' = b.id::text",
                        "order by e.id desc limit 1",
                        "h.utfall = 'vantar_syskon' and h.created_at > now() - interval '7 days'",
                        "o.status in ('byggs', 'granskas')",
                        "k.byggorder_id = o.id and k.status in ('begard', 'startad')",
                        "zeus_teknisk_plan_prova_426(r.id, 'omprov')"):
            self.assertIn(villkor, o, villkor)
        # Samma villkor som 370:s väntan i zeus_byggplan_godkann_intern.
        m370 = (MIGRATIONER / "370_omplanering_utan_syskonlas.sql").read_text(encoding="utf-8")
        self.assertIn("o.status in ('byggs', 'granskas')", m370)
        self.assertIn("k.status in ('begard', 'startad')", m370)
        self.assertIn("'370: väntar på pågående delar. Planens SHA-256: '", m370)
        # Omprövningen skriver inget själv: allt går genom prova_426.
        self.assertNotRegex(utan_kommentarer(o), r"(?i)\b(insert|update|delete)\b")
        c = block(SQL, "cron426")
        self.assertIn("if exists (select 1 from pg_namespace where nspname = 'cron') then", c)
        self.assertIn(CRON, SQL)
        self.assertIn("'7. omprövningen'", funktion(SQL, "zeus_selftest_teknisk_plan_426"))

    def test_utredningen_till_projektledaren_med_reserv(self):
        u = funktion(SQL, "zeus_utredning_till_projektledare_426")
        for villkor in ("a.ansvarig = 'agaren'", "a.kalla not in ('stoppvakt', 'qa')",
                        "p_kategori is distinct from 'riktning'", "t.error like '%insufficient_balance%'",
                        "interval '48 hours'", "interval '24 hours'", "interval '1 hour'",
                        "a.ansvarig = 'claude'", "'utfall', 'claude'", "'Claude (426, teknisk reserv): ",
                        "when a.project_id is null then", "when w.project_id is null then",
                        "from zeus_projektledare_arbete_390", "zeus_projektledare_kvar(a.project_id)",
                        "w.fel_i_rad > 0", "w.lage not in ('redo', 'vantar_tid', 'vantar_order', 'vantar_arende')",
                        "w.orsak = 'tekniskt_arende_aktivt'",
                        "set lage = 'redo', vackt_av = 'hinder', nasta_at = now()",
                        "'utredning_till_projektledare_426'", "zeus_arende_uppdatera(a.id, 'oppen'"):
            self.assertIn(villkor, u, villkor)
        # 426 rör inte 425:s funktioner, stoppvakten eller 367:s dygnsspärr.
        ren = utan_kommentarer(SQL)
        for fn in ("zeus_projektledare_steg_390", "zeus_projektledare_svep_390", "zeus_projektledare_vackning_425",
                   "zeus_stoppvakt", "zeus_nasta_plan_hinder", "zeus_byggplan_planeringsmal"):
            self.assertNotIn(fn, ren, fn)

    def test_inga_nya_rattigheter_inget_raderas(self):
        ren = utan_kommentarer(SQL)
        self.assertNotRegex(ren, r"(?i)\bgrant\b")
        self.assertNotRegex(ren, r"(?i)\b(drop|delete|truncate|alter\s+table|create\s+table)\b")
        # Ett cron-jobb, omprövningen (rättningen efter PR #1406), och inget annat.
        self.assertEqual(len(re.findall(r"cron\.schedule\(", ren)), 1)
        self.assertIn(CRON, ren)
        for tabell in ("zeus_projektmandat", "zeus_projektbudget", "zeus_byggplaner", "zeus_installningar",
                       "zeus_rollmandat", "zeus_malprofil"):
            self.assertNotRegex(ren, r"(?i)(insert\s+into|update|delete\s+from)\s+(public\.)?%s\b" % tabell, tabell)
        # zeus_byggorder skrivs bara på ett ställe: föregångaren (kedjeprovet 2026-12-07), aldrig insert eller delete.
        self.assertNotRegex(ren, r"(?i)(insert\s+into|delete\s+from)\s+(public\.)?zeus_byggorder\b")
        self.assertEqual(re.findall(r"(?i)update\s+(?:public\.)?zeus_byggorder\b[^;]*;", ren),
                         ["update zeus_byggorder set foregaende = r.gammal where id = r.ny and foregaende is null returning id into v_id;"])
        # zeus_agarbeslut skrivs bara på två ställen: svaret och resultatets prefix.
        self.assertEqual(len(re.findall(r"(?i)update\s+zeus_agarbeslut\b", ren)), 2)
        namn = re.findall(r"(?i)create\s+function\s+public\.([a-z0-9_]+)\(", ren)
        self.assertEqual(sorted(namn), sorted(NYA))
        for n in NYA:
            self.assertRegex(ren, r"revoke all on function public\.%s\([^)]*\) from public, anon, authenticated, service_role;" % n)
        for n in SECDEF:
            self.assertIn("security definer set search_path = public, pg_temp", funktion(SQL, n), n)

    def test_engangsdelen_och_kontrollen_efterat(self):
        e = block(SQL, "engang426")
        self.assertIn("zeus_teknisk_plan_svep_426()", e)
        self.assertIn("'migration_426_installerad'", e)
        self.assertLess(SQL.index("do $engang426$"), SQL.index("do $efter426$"))
        self.assertIn("if st.alla <> 7 or st.gron <> 7 then", block(SQL, "efter426"))

    def test_aterstallningen(self):
        for fore, efter in MD5.values():
            self.assertIn(fore, ROLLBACK)
            self.assertIn(efter, ROLLBACK)
        self.assertIn("drop trigger if exists zeus_agarbeslut_agarkort_plan_z426 on public.zeus_agarbeslut;", ROLLBACK)
        # Cron-jobbet bort före funktionen det anropar.
        self.assertIn("perform cron.unschedule('zeus-teknisk-plan-omprov-426');", ROLLBACK)
        self.assertLess(ROLLBACK.index("cron.unschedule('zeus-teknisk-plan-omprov-426')"),
                        ROLLBACK.index("drop function if exists public.zeus_teknisk_plan_omprova_426("))
        for n in NYA:
            self.assertIn("drop function if exists public.%s(" % n, ROLLBACK)
        for namn in ("utredning426", "kontrollprov426"):
            b = block(SQL, namn)
            for g in re.findall(r"constant text := (\$[gn]\$.*?\$[gn]\$);", b, re.S):
                self.assertIn(g, ROLLBACK)
        # 269 återställs innan funktionen den anropar tas bort.
        self.assertLess(ROLLBACK.index("do $ater426$"), ROLLBACK.index("drop function if exists public.zeus_utredning_till_projektledare_426("))
        self.assertNotRegex(utan_kommentarer(ROLLBACK), r"(?i)\b(delete|truncate)\b")

    def test_provet_kor_mutationer_och_aterstallning(self):
        self.assertIn("teknisk_omplanering_426.sql", PROV_SH)
        self.assertIn("supabase/rollback/426_teknisk_omplanering_auto.sql", PROV_SH)
        self.assertIn("424_tekniskt_stopp_omplanering.sql", PROV_SH)
        self.assertEqual(len(re.findall(r"(?m)^mutera [mn][0-9] ", PROV_SH)), 18)
        self.assertIn("ANTAL=20", PROV_SH)
        self.assertEqual(len(re.findall(r"(?m)^select pg_temp\.ok426\(", PROV_SQL)), 20)
        # Rättningen efter PR #1406: syskonet som byggs (370) och två stoppade ordrar i samma gapsteg.
        self.assertIn("zeus_teknisk_plan_omprova_426()", PROV_SQL)
        self.assertIn("'vantar_syskon:%'", PROV_SQL)
        self.assertIn("foregaende_saknas", PROV_SQL)
        for mut in ("mutera n7 ", "mutera n8 ", "mutera n9 "):
            self.assertIn(mut, PROV_SH)
        self.assertIn("tests/skeleton.test.js", PROV_SQL)
        self.assertIn("rollback;", PROV_SQL)
        # Den tekniska reserven: tidspassering ger aldrig ett ägarkort; saldot (pengar) gör det.
        self.assertIn("teknisk reserv hos Claude, fortfarande inget ägarkort", PROV_SQL)
        self.assertIn("insufficient_balance", PROV_SQL)

    def test_listorna(self):
        self.assertNotIn("426", STATUS["ej_i_drift"])
        self.assertIn("426", STATUS["i_drift"])
        self.assertIn("Driftsatt 2026-12-08 10:14 UTC av zeus-drift-godkand", STATUS["driftordning"]["426"])
        self.assertIn("Självtest i drift: zeus_selftest_teknisk_plan_426 7/7", STATUS["driftordning"]["426"])
        self.assertRegex(KEDJA, r'(?m)^SLUTPROV="[^"]* 424:3 (?:\d{3}:\d )*426:4 (?:\d{3}:\d )*401:2"$')
        self.assertIn('= "426_teknisk_omplanering_auto.sql" ]; then continue; fi', KEDJA)
        self.assertIn('sh "$DIR/teknisk_omplanering_426.sh" "$DB"', KEDJA)
        self.assertRegex(CI, r"\b426, (?:\d{3}, )*388, 404 \|")
        self.assertEqual(RESERVATION["nummer"], 426)
        self.assertEqual(RESERVATION["agare"], "claude")
        self.assertEqual(RESERVATION["gren"], "claude/426-teknisk-plan-auto")

    def test_status_med_sha256_och_advisors(self):
        text = STATUS["driftordning"]["426"]
        sql = hashlib.sha256((MIGRATIONER / NAMN).read_bytes()).hexdigest()
        rb = hashlib.sha256((ROOT / "supabase/rollback" / NAMN).read_bytes()).hexdigest()
        self.assertFalse(text.startswith("Ej i drift."))
        self.assertIn("SQL sha256 " + sql, text)
        self.assertIn("återställningen " + rb, text)
        self.assertIn("zeus_selftest_teknisk_plan_426(); väntat 7/7", text)
        self.assertIn("zeus_teknisk_plan_omprova_426", text)
        self.assertIn("zeus-teknisk-plan-omprov-426", text)
        self.assertIn("Advisors väntas bli 26/0/169/1 från 26/0/169/1", text)
        self.assertIn("Driftordning: efter 424 och 425", text)


if __name__ == "__main__":
    unittest.main()
