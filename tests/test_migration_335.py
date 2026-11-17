"""335: kontrollprov för skriva i arbetsytan zeus (startvägen) och ingen ägarfråga om nyckel när en nyckel fungerar.
Statiska prov av migrationen, återställningen och listorna; databasprovet är tests/db/kontrollprov_335.sh."""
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
}
# md5 av pg_get_functiondef efter 335 (PG16, tests/db/kontrollprov_335.sh prövar dem mot databasen).
MD5_335 = {
    "MD5_STARTA_335": "9f5d9f7e8c87229e4e8db37d7cbccb78",
    "MD5_ST284_335": "4b8d89238e0e7918c7e8a4889b91d442",
    "MD5_KANDIDATER": "4c4234771cdf3c9155f8508ee6275a79",
    "MD5_STARTVAG": "b5b46c58f7b06291ababde01055c56b6",
    "MD5_FRAGA": "dde77cc0649588580844f09383e90e55",
    "MD5_BEHOVS": "a9588a3c47b45c88953fe361e5a1b2f5",
    "MD5_SJALVTEST": "95140224d32abf29101d7bf20408794b",
}
NYA = ("zeus_kvitto_startvag_kandidater_335(text)", "zeus_kvitto_startvag_skriva_335(text)",
       "zeus_utredning_kontrollprov_behovs_335(jsonb)", "zeus_utredning_kontrollprov_fraga_335(uuid, jsonb, integer)",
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
        """335:s starta är driftens med tre deklarationer och grenen före ägarens väg; inget tas bort."""
        fore = block(ATER, "zeus_utredning_starta").splitlines()
        efter = block(MIG, "zeus_utredning_starta").splitlines()
        borta = [r for r in difflib.ndiff(fore, efter) if r.startswith("- ")]
        tillagda = [r[2:] for r in difflib.ndiff(fore, efter) if r.startswith("+ ")]
        self.assertEqual(borta, [])
        self.assertEqual(tillagda[:4], ["  v_prov jsonb;", "  v_text text;", "  v_ansvarig text;", "  v_sedan timestamptz;"])
        self.assertTrue(tillagda[4].startswith("  v_timmar int := least(greatest(coalesce((zeus_installning('utredning.kontrollprov_timmar')"))
        gren = "\n".join(tillagda[5:])
        self.assertIn("v_prov := zeus_utredning_kontrollprov_behovs_335(v_inbl);", gren)
        self.assertIn("v_ansvarig := case when a.klass = 'incident' then 'claude' else a.ansvarig end;", gren)
        self.assertIn("where id = a.id and (nasta_atgard is distinct from v_text or ansvarig is distinct from v_ansvarig);", gren)
        self.assertIn("if found then", gren)
        self.assertNotIn("agarfraga_269", gren)
        claude = gren[gren.index("      v_text := left('Kontrollprov behövs (335): '"):]
        self.assertNotRegex(" ".join(re.findall(r"'([^']*)'", claude)), r"(?i)nyckel", "texten till Claude nämner inte nyckel")
        # Tidsgränsen: före Claude-grenen, från första loggraden, till ägaren utan "Lägg till en nyckel".
        tid = gren[:gren.index("      v_text := left('Kontrollprov behövs (335): '")]
        self.assertIn("select min(s.skapad_at) into v_sedan from zeus_sjalvandring s", tid)
        self.assertIn("if v_sedan is not null and v_sedan < now() - make_interval(hours => v_timmar) then", tid)
        self.assertIn("'Behöver ägaren (335, kontrollprov): kontrollprovet för '", tid)
        self.assertIn("perform zeus_utredning_kontrollprov_fraga_335(a.id, v_prov, v_timmar);", tid)
        self.assertNotRegex(tid, r"(?i)lägg till en nyckel")
        e = "\n".join(efter)
        self.assertLess(e.index("v_prov := zeus_utredning_kontrollprov_behovs_335"), e.index("perform zeus_utredning_agarfraga_269(a.id);"))
        self.assertEqual(e.count("if zeus_utredning_undantagen(a.kalla) then"), 1)
        self.assertIn("a.ansvarig = 'agaren'", e)

    def test_284_sjalvtest_en_rad(self):
        fore = block(ATER, "zeus_selftest_larm_utreds_inte_284").splitlines()
        efter = block(MIG, "zeus_selftest_larm_utreds_inte_284").splitlines()
        d = [r for r in difflib.ndiff(fore, efter) if r[:2] in ("- ", "+ ")]
        self.assertEqual(d, [
            "-     elsif v_utr is null and not (a.ansvarig = 'agaren' and a.nasta_atgard like 'Behöver ägaren (261, nyckel)%') then",
            "+     elsif v_utr is null and not (a.ansvarig = 'agaren' and a.nasta_atgard like 'Behöver ägaren (261, nyckel)%')",
            "+           and not (a.ansvarig = 'claude' and a.nasta_atgard like 'Kontrollprov behövs (335)%') then"])

    def test_villkoren_i_urvalet(self):
        k = re.search(r"create or replace function public\.zeus_kvitto_startvag_kandidater_335.*?\$\$;", MIG, re.S).group(0)
        self.assertIn("zeus_modell_ranking(p_workspace, 'skriva', true)", k)
        self.assertIn(") k on k.status = 'fungerar'", k)
        self.assertIn("order by s.nyckel_satt_den desc, s.id limit 1", k)
        self.assertIn("r.reason = 'fresh_role_receipt_missing' and (c.id is null or c.status = 'available')", k)
        self.assertIn("x.status in ('paused', 'reconcile') or x.status <> 'available' and x.reason in ('credits', 'quota')", k)
        self.assertIn("3 * (1000 * mp.sek_per_mtok_in + 1000 * mp.sek_per_mtok_out) / 1000000 <= 0.05", k)
        self.assertNotIn("30 days", k, "villkoret är nyckeln, inte trafik de senaste 30 dygnen")
        self.assertIn("and (l.klass = 'skriva' and l.created_at > now() - interval '24 hours' and l.status <> 'hoppad'\n"
                      "                             or l.status in ('reserverad', 'osaker')))", k, "trafik bara i skriva; hoppad är ingen trafik")
        self.assertIn("or r.reason = 'connection_unavailable' and c.status = 'unavailable' and c.reason in ('temporary', 'unknown')\n"
                      "             and c.next_probe_at is not null)", k, "B1: 273:s omförsök räknas som väntande")
        s = re.search(r"create or replace function public\.zeus_kvitto_startvag_skriva_335.*?end \$\$;", MIG, re.S).group(0)
        for t in ("zeus_installning('kvitto.startvag_335_per_dygn')", "exit when v_n >= v_tak;",
                  "continue when v_kr + r.varsta_kr > 0.05;", "pg_try_advisory_xact_lock(335, 335)",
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
        self.assertEqual(len(re.findall(r"(?m)^revoke all on function", MIG)), 5)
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
        self.assertEqual(len(re.findall(r"^  rubriker text\[\] := array\[|^    '[1-9][0-9]?\. ", MIG, re.M)), 13)

    def test_ordningen_och_listorna(self):
        u = ip.SELFTEST_UPPSKJUTNA
        self.assertIn(MIG_NAMN, u)
        for f in ("279_objektivt_modellval.sql", "287_startvag_for_kvitton.sql", "295_startvag_las.sql"):
            self.assertLess(u.index(f), u.index(MIG_NAMN))
        self.assertEqual(u[-2:], ("325_robusta_sjalvtester.sql", "326_fable_bort_koda_stor.sql"))
        self.assertIn('if [ "$(basename "$f")" = "335_kontrollprov_skriva.sql" ]; then m335="$f"; continue; fi', KEDJA)
        self.assertIn('elif ! sh "$DIR/kontrollprov_335.sh" "$DB"; then echo "prov 335 misslyckades" >&2; fail=1; fi', KEDJA)
        self.assertFalse(MIG.startswith("-- körs efter:"))
        bas = [f for f in ip.bas_ordning(str(ROOT), 999) if f]
        self.assertLess(bas.index("supabase/migrations/295_startvag_las.sql"), bas.index("supabase/migrations/" + MIG_NAMN))
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        self.assertIn("335", status["ej_i_drift"])
        self.assertNotIn("335", status["i_drift"])
        self.assertEqual(sorted(z.forutsattningar("335", MIG, status)), ["261", "269", "273", "279", "284", "295"])
        self.assertIn("0,15 kr per dygn", status["driftordning"]["335"], "L2b: kvotomförsöken och värsta fallet")
        self.assertIn("upp till tre gånger per dygn och kort", status["driftordning"]["335"])
        ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))["migrationer"]
        self.assertNotIn("335", ja, "ägarens ja binds senare till SQL-filens sha256")

    def test_dbprovet(self):
        for t in ('stopp "$(printf', '"zeus_utredning_starta har en okänd källtext"', '"zeus_selftest_larm_utreds_inte_284 har en okänd källtext"',
                  '"zeus_utredning_valj_modell(jsonb) har en okänd källtext"', '"fel ägare, search_path eller ACL"',
                  "mutant \"$(funktion zeus_kvitto_startvag_kandidater_335 | sed \"s/) k on k.status = 'fungerar'/) k on true/\")\" \"111011101111\"",
                  "mutant \"$(funktion zeus_kvitto_startvag_skriva_335 | sed '/^    exit when v_n >= v_tak;$/d')\" \"110111111111\"",
                  "mutant \"$STARTA\" \"011111010010\"", "gamla284:111011", 'echo "prov 335: ok"',
                  '"111111111011"', '"101111111111"', '"111111111101"', '"111111111110"'):
            self.assertIn(t, PROV)
        self.assertEqual(len(re.findall(r"^stopp ", PROV, re.M)), 4)
        self.assertEqual(len(re.findall(r"^mutant ", PROV, re.M)), 9)
        # Mutanterna träffar text som finns i migrationen.
        self.assertIn(") k on k.status = 'fungerar'", MIG)
        self.assertIn("\n    exit when v_n >= v_tak;\n", MIG)
        for t in ("= any(array(select jsonb_array_elements_text(coalesce(p_inblandade -> 'modeller', '[]'::jsonb))))",
                  " and l.status <> 'hoppad'\n", "or r.reason = 'connection_unavailable' and c.status = 'unavailable'",
                  "and (l.klass = 'skriva' and l.created_at", "\n     and coalesce((zeus_installning(",
                  "\n     and not coalesce((zeus_installning(", "      if v_sedan is not null and v_sedan < now()"):
            self.assertIn(t, MIG)


if __name__ == "__main__":
    unittest.main()
