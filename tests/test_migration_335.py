"""335: kontrollprov för skriva i arbetsytan zeus (startvägen) och ingen ägarfråga om nyckel när en nyckel fungerar.
Statiska prov av migrationen, återställningen och listorna; databasprovet är tests/db/kontrollprov_335.sh."""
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
import isolerat_prov as ip  # noqa: E402

MIG_NAMN = "335_kontrollprov_skriva.sql"
MIG = (ROOT / "supabase/migrations" / MIG_NAMN).read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback" / MIG_NAMN).read_text(encoding="utf-8")
M269 = (ROOT / "supabase/migrations/269_utredning_till_beslut.sql").read_text(encoding="utf-8")
M284 = (ROOT / "supabase/migrations/284_larm_utreds_inte_automatiskt.sql").read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/kontrollprov_335.sh").read_text(encoding="utf-8")

# md5 av pg_get_functiondef, lästa med SELECT i drift 2026-11-17 (lika i CI-kedjan på PG16).
MD5_DRIFT = {
    "zeus_utredning_starta": "e10e2b7752cbddf84d3b710592005303",
    "zeus_selftest_larm_utreds_inte_284": "1f218bf221dd035181d749c389d17556",
    "zeus_utredning_valj_modell": "2002c322a7577c6372dd71b0d6f410a5",
    "zeus_utredning_agarfraga_269": "daa3b4aedbd3123049871d96806a4f6a",
    "zeus_utredning_agarfraga_svep_269": "45ecd1b4c4ade248f83d5e953da84037",
    "zeus_utredning_inblandade": "2c3df1bf647b8664f0862480c961c757",
    "zeus_modell_ranking": "70bccef08723660809fa065b1875c662",
    "zeus_modellanslutning_gate": "dc4f1aaec226747a9b84e5cb1f73269e",
    "zeus_agarbeslut_skapa_v2": "ed9ff2a9a4d23d95e61772786b4ff9c2",
}
# md5 av pg_get_functiondef efter 335 (PG16, tests/db/kontrollprov_335.sh prövar dem mot databasen).
MD5_335 = {
    "MD5_STARTA_335": "9197f245971f91070d4fba52c0f1a884",
    "MD5_ST284_335": "6f873f0e32a5d39cf9b3c4b42b97b140",
    "MD5_KANDIDATER": "d4df3f2a2105385a74b9c3369fbfe79c",
    "MD5_STARTVAG": "8c267b62e7eb8c80936852d1848b1770",
    "MD5_HINDER": "676f13a02ec591f453559281286b1573",
    "MD5_FRAGA": "34edbcc7a4d7676f9347d6ded7d36897",
    "MD5_BEHOVS": "a9588a3c47b45c88953fe361e5a1b2f5",
    "MD5_SJALVTEST": "964ce76f9d3cbbdfbb069a908cf9c1ff",
}
NYA = ("zeus_kvitto_startvag_kandidater_335(text)", "zeus_kvitto_startvag_skriva_335(text)",
       "zeus_utredning_kontrollprov_behovs_335(jsonb)", "zeus_utredning_kontrollprov_hinder_335(jsonb)",
       "zeus_utredning_kontrollprov_fraga_335(uuid, text, text)",
       "zeus_selftest_kontrollprov_335()")


def block(sql, namn):
    """CREATE OR REPLACE FUNCTION public.<namn>( ... end $function$; som pg_get_functiondef skriver den."""
    m = re.search(r"^CREATE OR REPLACE FUNCTION public\.%s\(.*?^end \$function\$;\n" % namn, sql, re.S | re.M)
    return m.group(0)


def kropp(definition):
    return re.search(r"AS \$function\$\n(.*)\$function\$;", definition, re.S).group(1)


def kod(sql):
    return re.sub(r"'[^']*'", "''", re.sub(r"(?m)--.*$", "", sql))


class Migration335(unittest.TestCase):
    def test_kallkontroll_fore_andring(self):
        forsta = min(MIG.index(x) for x in ("insert into zeus_installningar", "create or replace function",
                                             "CREATE OR REPLACE FUNCTION", "cron.schedule"))
        self.assertLess(MIG.index("do $kalla335$"), forsta)
        for namn, d in MD5_DRIFT.items():
            self.assertIn("'%s'" % d, MIG, namn)
        for d in MD5_335.values():
            self.assertIn("'%s'" % d, MIG)
            self.assertIn("'%s'" % d, ATER)
        self.assertNotIn("@@", MIG + ATER)
        forsta_a = min(ATER.index(x) for x in ("CREATE OR REPLACE FUNCTION", "drop function", "delete from", "cron.unschedule"))
        self.assertLess(ATER.index("do $kalla335r$"), forsta_a)
        self.assertIn("'%s'" % MD5_DRIFT["zeus_utredning_starta"], ATER)
        self.assertIn("'%s'" % MD5_DRIFT["zeus_selftest_larm_utreds_inte_284"], ATER)

    def test_aterstallningen_ar_driftens_text(self):
        """Återställningens starta är 269:s funktion med 284:s tillägg, och dess 284-självtest är 284:s, ordagrant."""
        ankare = re.search(r"v_ankare text := \$ankare\$(.*?)\$ankare\$;", M269, re.S).group(1)
        tillagg = re.search(r"v_tillagg text := \$tillagg\$(.*?)\$tillagg\$;", M269, re.S).group(1)
        s269 = re.search(r"^CREATE OR REPLACE FUNCTION public\.zeus_utredning_starta\(.*?^end \$function\$;\n", M269, re.S | re.M).group(0)
        self.assertEqual(s269.count(ankare), 1)
        self.assertEqual(block(ATER, "zeus_utredning_starta"), s269.replace(ankare, ankare + tillagg))
        k284 = re.search(r"create or replace function zeus_selftest_larm_utreds_inte_284\(\).*? as \$\$\n(.*?)\$\$;", M284, re.S).group(1)
        self.assertEqual(kropp(block(ATER, "zeus_selftest_larm_utreds_inte_284")), k284)

    def test_starta_bara_grenen_335(self):
        """335:s starta är driftens med nya deklarationer och grenen före nyckelvägen; inget tas bort."""
        fore = block(ATER, "zeus_utredning_starta").splitlines()
        efter = block(MIG, "zeus_utredning_starta").splitlines()
        borta = [r for r in difflib.ndiff(fore, efter) if r.startswith("- ")]
        tillagda = [r[2:] for r in difflib.ndiff(fore, efter) if r.startswith("+ ")]
        # Bara nyckelvägens textrad byts (L4: en precis text när bara inblandade modeller har en fungerande nyckel).
        self.assertEqual(borta, ["-            nasta_atgard = 'Behöver ägaren (261, nyckel): ingen modell kan anropas för utredningen i arbetsytan zeus. Lägg till en nyckel.',"])
        e0 = "\n".join(efter)
        self.assertIn("             then 'Behöver ägaren (261, nyckel): ingen modell kan anropas för utredningen i arbetsytan zeus. Lägg till en nyckel.'", e0)
        self.assertIn("' Utredningen behöver en fungerande nyckel hos en annan leverantör.'", e0)
        self.assertEqual(tillagda[:10], ["  v_prov jsonb;", "  v_hinder jsonb;", "  v_text text;", "  v_orsak text;",
                                        "  v_atgard text;", "  v_ansvarig text;", "  v_nyckelbrist text;", "  v_inbl_fungerar text;",
                                        "  v_sedan timestamptz;",
                                        "  v_timmar int := least(greatest(coalesce((zeus_installning('utredning.kontrollprov_timmar') #>> '{}')::int, 48), 1), 336);"])
        gren = "\n".join(tillagda[10:])
        self.assertNotIn("agarfraga_269", gren)
        # a) Claude-grenen: en rad per tillstånd, och en ny rad när ett nytt väntande börjar.
        c0 = gren.index("        v_text := left('Kontrollprov behövs (335): '")
        claude = gren[c0:gren.index("        return null;", c0)]
        self.assertIn("v_ansvarig := case when a.klass = 'incident' then 'claude' else a.ansvarig end;", claude)
        self.assertIn("where id = a.id and (nasta_atgard is distinct from v_text or ansvarig is distinct from v_ansvarig);", claude)
        self.assertIn("if found or v_sedan is null then", claude)
        self.assertNotRegex(" ".join(re.findall(r"'([^']*)'", claude)), r"(?i)nyckel", "texten till Claude nämner inte nyckel")
        # L1: klockan från senaste utredningen.
        self.assertIn("and s.skapad_at > coalesce((select max(greatest(u.skapad_at, coalesce(u.avslutad_at, u.skapad_at)))", gren)
        self.assertIn("from zeus_utredning u where u.arende_id = a.id), '-infinity'::timestamptz);", gren)
        self.assertIn("if v_sedan is not null and v_sedan < now() - make_interval(hours => v_timmar) then", gren)
        # M1: hindren ger konto-vägen; nyckelvägen bara utan fungerande nyckel.
        self.assertIn("v_hinder := zeus_utredning_kontrollprov_hinder_335(v_inbl);", gren)
        self.assertIn("      if jsonb_array_length(v_hinder) > 0 then", gren)
        self.assertIn("v_text := left('Behöver ägaren (335, konto): ' || v_orsak || '. ' || v_atgard, 1000);", gren)
        # L4: frågan läggs först, ett fel fäller inte svepet.
        self.assertIn("perform zeus_utredning_kontrollprov_fraga_335(a.id, v_orsak, v_atgard);\n      exception when others then", gren)
        self.assertIn("'Behöver Claude (335): ägarfrågan kunde inte läggas (felkod '", gren)
        self.assertIn("'fel', left(sqlerrm, 300)", gren, "C: felmeddelandet i loggens jsonb, inte i ärendets text")
        self.assertLess(gren.index("perform zeus_utredning_kontrollprov_fraga_335("), gren.index("set ansvarig = 'agaren'"))
        konto = gren[:gren.index("    v_inbl_fungerar :=")]
        self.assertNotRegex(" ".join(re.findall(r"'([^']*)'", konto)), r"(?i)lägg till en nyckel")
        self.assertIn("case when v_nyckelbrist is null then ' Nyckeln behöver inte bytas.'", konto)
        for slag in ("'krediter'", "'kvot'", "'paus'", "'avstamning'", "'startvag'", "'prov'", "'manuellt'"):
            self.assertIn(slag, konto)
        e = "\n".join(efter)
        self.assertLess(e.index("v_hinder := zeus_utredning_kontrollprov_hinder_335"), e.index("perform zeus_utredning_agarfraga_269(a.id);"))
        self.assertEqual(e.count("if zeus_utredning_undantagen(a.kalla) then"), 1)
        self.assertIn("a.ansvarig = 'agaren'", e)

    def test_hindren_och_fragan(self):
        h = re.search(r"create or replace function public\.zeus_utredning_kontrollprov_hinder_335.*?\$\$;", MIG, re.S).group(0)
        self.assertIn(") k on k.status = 'fungerar'", h)
        self.assertIn("zeus_utredning_kontrollprov_behovs_335(p_inblandade)", h)
        for t in ("'krediterna hos leverantören är slut'", "'kvoten hos leverantören är slut'", "' till ' || to_char(",
                  "'kontrollprovet har misslyckats '", "'saknar ett färskt skriva-kvitto, och startvägen för kontrollprov är avstängd'"):
            self.assertIn(t, h)
        self.assertNotIn("provider_reason", h, "ingen rå leverantörstext")
        self.assertIn("and r.reason in ('fresh_role_receipt_missing', 'connection_unavailable')", h, "B1: bara hinder som kan hävas")
        self.assertNotIn("tools_incompatible", h)
        f = re.search(r"create or replace function public\.zeus_utredning_kontrollprov_fraga_335.*?end \$\$;", MIG, re.S).group(0)
        for t in ("'kategori', 'konto'", "'bunt', 'utredning269:' || a.id", "beslutsklass in ('affar', 'agaratgard')"):
            self.assertIn(t, f)
        self.assertNotRegex(" ".join(re.findall(r"'([^']*)'", f)), r"(?i)lägg till en nyckel")

    def test_284_sjalvtest_en_rad(self):
        fore = block(ATER, "zeus_selftest_larm_utreds_inte_284").splitlines()
        efter = block(MIG, "zeus_selftest_larm_utreds_inte_284").splitlines()
        d = [r for r in difflib.ndiff(fore, efter) if r[:2] in ("- ", "+ ")]
        self.assertEqual(d, [
            "-     elsif v_utr is null and not (a.ansvarig = 'agaren' and a.nasta_atgard like 'Behöver ägaren (261, nyckel)%') then",
            "+     elsif v_utr is null and not (a.ansvarig = 'agaren' and a.nasta_atgard like 'Behöver ägaren (261, nyckel)%')",
            "+           and not (a.ansvarig = 'claude' and a.nasta_atgard like 'Kontrollprov behövs (335)%')",
            "+           and not (a.ansvarig = 'agaren' and a.nasta_atgard like 'Behöver ägaren (335, konto)%') then"])

    def test_villkoren_i_urvalet(self):
        k = re.search(r"create or replace function public\.zeus_kvitto_startvag_kandidater_335.*?\$\$;", MIG, re.S).group(0)
        self.assertIn("zeus_modell_ranking(p_workspace, 'skriva', true)", k)
        self.assertIn(") k on k.status = 'fungerar'", k)
        self.assertIn("order by s.nyckel_satt_den desc, s.id limit 1", k)
        self.assertIn("r.reason = 'fresh_role_receipt_missing' and (c.id is null or c.status = 'available')", k)
        self.assertIn("x.status in ('paused', 'reconcile') or x.status <> 'available' and x.reason = 'credits'", k)
        self.assertIn("and not (x.id = c.id and x.provider_reset_at > now() - interval '1 hour'", k, "L2: bara kortets egen kvot med känd tid väntar")
        self.assertIn("3 * (1000 * mp.sek_per_mtok_in + 1000 * mp.sek_per_mtok_out) / 1000000 <= 0.05", k)
        self.assertNotIn("30 days", k, "villkoret är nyckeln, inte trafik de senaste 30 dygnen")
        self.assertIn("and (l.klass = 'skriva' and l.created_at > now() - interval '24 hours' and l.status <> 'hoppad'\n"
                      "                             or l.status in ('reserverad', 'osaker')))", k, "trafik bara i skriva; hoppad är ingen trafik")
        self.assertIn("or r.reason = 'connection_unavailable' and c.status = 'unavailable' and c.reason in ('temporary', 'unknown')\n"
                      "             and c.next_probe_at is not null\n", k, "B1: 273:s omförsök räknas som väntande")
        s = re.search(r"create or replace function public\.zeus_kvitto_startvag_skriva_335.*?end \$\$;", MIG, re.S).group(0)
        for t in ("zeus_installning('kvitto.startvag_335_per_dygn')", "exit when v_n >= v_tak;",
                  "continue when v_kr + r.varsta_kr > 0.05;", "pg_try_advisory_xact_lock(335, 335)",
                  "if not coalesce((zeus_installning('exekverare.molnet') #>> '{}')::boolean, false) or v_tak = 0 then",
                  "pg_advisory_xact_lock(zeus_modellanslutning_parlas_295(w.id, r.provider, r.model))",
                  "zeus_installning('exekverare.molnet')", "zeus_installning('nodstopp')",
                  "zeus_installning('vaxel.connection_recovery.v1')", "'ready_to_probe', 'temporary'", "'skriva', 'tools'",
                  "v_prefix || r.provider || '/' || r.model"):
            self.assertIn(t, s)
        b = re.search(r"create or replace function public\.zeus_utredning_kontrollprov_behovs_335.*?\$\$;", MIG, re.S).group(0)
        self.assertIn("zeus_kvitto_startvag_kandidater_335('zeus')", b)
        self.assertIn("p_inblandade -> 'modeller'", b)
        self.assertIn("where (k.behov = 'vantar' or k.tyst)", b, "samma villkor som startvägen")
        for t in ("zeus_installning('vaxel.connection_recovery.v1')", "zeus_installning('exekverare.molnet')",
                  "not coalesce((zeus_installning('nodstopp')", "zeus_installning('kvitto.startvag_335_per_dygn') #>> '{}')::int, 2) > 0"):
            self.assertIn(t, b, "startvägen ska vara påslagen")
        f = re.search(r"create or replace function public\.zeus_utredning_kontrollprov_fraga_335.*?end \$\$;", MIG, re.S).group(0)
        for t in ("'kategori', 'konto'", "'bunt', 'utredning269:' || a.id", "select id into v_id from zeus_agarbeslut where bunt = 'utredning269:' || a.id",
                  "beslutsklass in ('affar', 'agaratgard')"):
            self.assertIn(t, f)
        self.assertNotRegex(" ".join(re.findall(r"'([^']*)'", f)), r"(?i)lägg till en nyckel")

    def test_installningen(self):
        self.assertIn("('kvitto.startvag_335_per_dygn', '2', '2', 'heltal', 0, 6, null, 'prov',", MIG)
        self.assertIn("('utredning.kontrollprov_timmar', '48', '48', 'heltal', 1, 336, null, 'timmar',", MIG)
        self.assertEqual(MIG.count("on conflict (nyckel) do nothing;"), 2)
        self.assertIn("delete from zeus_installningar where nyckel in ('kvitto.startvag_335_per_dygn', 'utredning.kontrollprov_timmar') and varde = standard;", ATER)

    def test_inget_utanfor_uppdraget(self):
        k = kod(MIG)
        self.assertNotRegex(k, r"(?i)\bgrant\b")
        self.assertNotRegex(k, r"(?i)\b(drop|truncate|alter table|create table|create trigger|create policy)\b")
        self.assertNotRegex(k, r"(?i)(insert into|update|delete from)\s+(public\.)?(zeus_routing|zeus_model_prices|zeus_beslut_regel)\b")
        self.assertNotRegex(k, r"(?i)function (public\.)?(zeus_modellanslutning_gate|zeus_modellanslutning_koa|zeus_utredning_valj_modell|"
                               r"zeus_utredning_agarfraga_269|zeus_modell_ranking|zeus_kvitto_startvag_287|zeus_kvitto_startvag_schemalagd_295)\(")
        self.assertNotRegex(k, r"(?i)\bexecute\b")
        self.assertNotRegex(k, r"(?i)budget\.manadstak|zeus_budget")
        for fn in NYA:
            namn = fn.split("(")[0]
            self.assertRegex(MIG, r"revoke all on function public\.%s\(" % re.escape(namn))
        self.assertEqual(len(re.findall(r"(?m)^revoke all on function", MIG)), 6)
        efter = MIG[MIG.index("do $efter335$"):]
        for st in ("zeus_selftest_kontrollprov_335()", "zeus_selftest_utredning_till_beslut_269()", "zeus_selftest_larm_utreds_inte_284()"):
            self.assertIn("from public.%s where not ok" % st, efter, "L1: efterkontrollen kör " + st)
        self.assertIn("raise exception using errcode = 'ZK335'", MIG)
        self.assertIn("perform cron.schedule('zeus-kvitto-startvag-skriva-335', '41 * * * *', 'select public.zeus_kvitto_startvag_skriva_335()');", MIG)

    def test_ingen_dynamisk_sql(self):
        for text in (MIG, ATER):
            ytor, farligt = ip.klassa(text)
            self.assertEqual(farligt, [])
            self.assertNotIn("dynamisk_sql", " ".join(map(str, farligt)))

    def test_aterstallningen_raderar_inga_data(self):
        """Utanför de återställda funktionskropparna: bara inställningen (på standardvärdet) tas bort."""
        k = kod(re.sub(r"(?s)AS \$function\$.*?\$function\$;", "", ATER))
        self.assertEqual(re.findall(r"(?i)\bdelete from\s+(\w+)", k), ["zeus_installningar"])
        self.assertNotRegex(k, r"(?i)\b(truncate|drop table|drop schema|update)\b")
        for fn in NYA:
            self.assertIn("drop function if exists public.%s;" % fn, ATER)
        self.assertIn("perform cron.unschedule('zeus-kvitto-startvag-skriva-335');", ATER)

    def test_sjalvtestet_katalogfors(self):
        """322:s nattpass tar varje public.zeus_selftest_% utan argument; sviten har det namnet och ingen API-roll."""
        self.assertIn("create or replace function public.zeus_selftest_kontrollprov_335()\nreturns table (test text, ok boolean, detalj text)", MIG)
        self.assertIn("revoke all on function public.zeus_selftest_kontrollprov_335() from public, anon, authenticated, service_role;", MIG)
        m322 = (ROOT / "supabase/migrations/322_natt_isolering.sql").read_text(encoding="utf-8")
        self.assertIn("p.proname like 'zeus\\_selftest\\_%'", m322)
        self.assertEqual(len(re.findall(r"^  rubriker text\[\] := array\[|^    '[1-9][0-9]?\. ", MIG, re.M)), 19)

    def test_ordningen_och_listorna(self):
        u = ip.SELFTEST_UPPSKJUTNA
        self.assertIn(MIG_NAMN, u)
        for f in ("279_objektivt_modellval.sql", "287_startvag_for_kvitton.sql", "295_startvag_las.sql"):
            self.assertLess(u.index(f), u.index(MIG_NAMN))
        # 333 (main, #886) före 335; efter 335 bara senare nummer.
        self.assertLess(u.index("333_l_stadning.sql"), u.index(MIG_NAMN))
        self.assertTrue(all(int(f[:3]) > 335 for f in u[u.index(MIG_NAMN) + 1:]))
        # Nattproberna installerar uppskjutna migrationer sist, i listans ordning. 335 källkontrollerar funktioner ur
        # 279, 287 och 295, som är uppskjutna där, så 335 måste stå i samma listor, efter 333 (CI på #888:
        # "zeus_utredning_valj_modell(jsonb) har en okänd källtext" när 335 kördes i nummerordning före 279).
        for f in ("legacy_pass_probe.py", "real_suite_probe.py"):
            t = (ROOT / "docs/reviews/nightly-isolation-2026-11-15" / f).read_text(encoding="utf-8")
            listor = re.findall(r"[({]276, ?279,[0-9, ]*[)}]", t)
            self.assertTrue(listor, f)
            for lista in listor:
                nr = [int(x) for x in re.findall(r"\d{3}", lista)]
                self.assertIn(335, nr, (f, lista))
                self.assertLess(nr.index(333), nr.index(335), (f, lista))
                for krav in (279, 287, 295):
                    self.assertLess(nr.index(krav), nr.index(335), (f, lista))
        self.assertIn('if [ "$(basename "$f")" = "335_kontrollprov_skriva.sql" ]; then m335="$f"; continue; fi', KEDJA)
        self.assertIn('elif ! sh "$DIR/kontrollprov_335.sh" "$DB"; then echo "prov 335 misslyckades" >&2; fail=1; fi', KEDJA)
        self.assertFalse(MIG.startswith("-- körs efter:"))
        bas = [f for f in ip.bas_ordning(str(ROOT), 999) if f]
        self.assertLess(bas.index("supabase/migrations/295_startvag_las.sql"), bas.index("supabase/migrations/" + MIG_NAMN))
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        # Före drift under ej_i_drift, efter kvittot under i_drift; aldrig båda listorna (som 333).
        self.assertNotEqual("335" in status["ej_i_drift"], "335" in status["i_drift"])
        self.assertEqual(sorted(z.forutsattningar("335", MIG, status)), ["261", "269", "273", "279", "284", "295"])
        self.assertIn("0,15 kr per dygn", status["driftordning"]["335"], "L2b: kvotomförsöken och värsta fallet")
        self.assertIn("Driftnot: ett sådant fel prövas om var tionde minut", status["driftordning"]["335"])
        self.assertIn("upp till tre gånger per dygn och kort", status["driftordning"]["335"])
        # Ägarens drift-ja (2026-11-20, efter rättningen av fall 8; ersätter ja:t 2026-11-18) är bundet till filernas
        # sha256: ändras en fil gäller ja:t inte den nya.
        ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))["migrationer"]["335"]
        self.assertEqual(ja["citat"], "ja 335")
        self.assertEqual(ja["ersatter_sql_sha256"], "8b4bd9c8276b09f8043e42440e2a0dfe00995a4ffab41fea1ae2df18d40e3197")
        self.assertEqual(ja["sql_sha256"], hashlib.sha256((ROOT / "supabase/migrations" / MIG_NAMN).read_bytes()).hexdigest())
        self.assertEqual(ja["rollback_sha256"], hashlib.sha256((ROOT / "supabase/rollback" / MIG_NAMN).read_bytes()).hexdigest())

    def test_dbprovet(self):
        for t in ('stopp "$(printf', '"zeus_utredning_starta har en okänd källtext"', '"zeus_selftest_larm_utreds_inte_284 har en okänd källtext"',
                  '"zeus_utredning_valj_modell(jsonb) har en okänd källtext"', '"fel ägare, search_path eller ACL"',
                  "mutant \"$(funktion zeus_kvitto_startvag_kandidater_335 | sed \"s/) k on k.status = 'fungerar'/) k on true/\")\" \"111011101111111111\"",
                  "mutant \"$(funktion zeus_kvitto_startvag_skriva_335 | sed '/^    exit when v_n >= v_tak;$/d')\" \"110111111111111111\"",
                  "mutant \"$STARTA\" \"011111010000000001\"", "gamla284:111011", 'echo "prov 335: ok"',
                  '"111111111011111111"', '"101111111111111111"', '"111111111101111111"', '"111111111110111111"',
                  '"111111111101001001"', '"111111111111110111"', '"111111111111111011"', '"111111111111111101"',
                  '"111111111111101111"'):
            self.assertIn(t, PROV)
        self.assertEqual(len(re.findall(r"^stopp ", PROV, re.M)), 4)
        self.assertEqual(len(re.findall(r"^mutant ", PROV, re.M)), 16)
        self.assertIn('"111110111111111110"', PROV, "B: taket 0 tar bort köade orörda kort")
        # Mutanterna träffar text som finns i migrationen.
        self.assertIn(") k on k.status = 'fungerar'", MIG)
        self.assertIn("\n    exit when v_n >= v_tak;\n", MIG)
        for t in ("= any(array(select jsonb_array_elements_text(coalesce(p_inblandade -> 'modeller', '[]'::jsonb))))",
                  " and l.status <> 'hoppad'\n", "or r.reason = 'connection_unavailable' and c.status = 'unavailable'",
                  "and (l.klass = 'skriva' and l.created_at", "\n     and coalesce((zeus_installning(",
                  "\n     and not coalesce((zeus_installning(", "      if v_sedan is not null and v_sedan < now()"):
            self.assertIn(t, MIG)
        for t in ("\n      if jsonb_array_length(v_hinder) > 0 then\n", "from zeus_utredning u where u.arende_id = a.id), '-infinity'",
                  "\n      exception when others then\n", "\n       and r.reason in ('fresh_role_receipt_missing', 'connection_unavailable')\n",
                  "or r.reason = 'connection_unavailable' and c.status in ('unavailable', 'ready_to_probe') and c.reason = 'quota'",
                  "case when v_nyckelbrist is null then ' Nyckeln behöver inte bytas.'"):
            self.assertIn(t, MIG)


if __name__ == "__main__":
    unittest.main()
