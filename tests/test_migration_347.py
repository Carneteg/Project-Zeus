"""347: vaktärenden med belägg stängs av ett svep utan modell. Statiska prov av migrationen, återställningen och
listorna; databasprovet är tests/db/vaktarenden_347.sh (i tests/db/selftest.sh)."""
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import isolerat_prov as ip  # noqa: E402
import zeus_drift_godkand as z  # noqa: E402
import sys as _sys
from pathlib import Path as _Path
_sys.path.insert(0, str(_Path(__file__).resolve().parent))
import privat  # noqa: E402  ägarbesluten ligger i Carneteg/Zeus-private (Tobias 2026-12-10)

MIG_NAMN = "347_vaktarenden_belagg.sql"
MIG = (ROOT / "supabase/migrations" / MIG_NAMN).read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback" / MIG_NAMN).read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/vaktarenden_347.sh").read_text(encoding="utf-8")
EGNA = ["zeus_selftest_vaktarenden_347", "zeus_vaktarende_belagg_347", "zeus_vaktarende_svep"]
SIGNATURER = ["public.zeus_vaktarende_belagg_347(uuid)", "public.zeus_vaktarende_svep(int)",
              "public.zeus_selftest_vaktarenden_347()"]
# Vakterna, 284:s undantag, Cockpit och hälsan: 347 får inte röra dem.
ANDRAS_INTE = ("zeus_merge_vakt", "zeus_ddl_vakt", "zeus_ddl_drift_kvitto_314", "zeus_utredning_starta",
               "zeus_utredning_svep", "zeus_cockpit_rapportera_272", "zeus_halsa_kor", "zeus_halsa_fynd",
               "zeus_arende_uppdatera", "zeus_arende_oppna", "zeus_merge_identitet_277")


def kod(sql):
    """SQL utan kommentarer och strängar."""
    return re.sub(r"'[^']*'", "''", re.sub(r"(?m)--.*$", "", sql))


def skapade(sql, slag):
    return re.findall(r"(?im)^create (?:or replace )?%s (?:if not exists )?(?:public\.)?([a-z0-9_]+)" % slag, sql)


def kropp(namn):
    start = MIG.index("create or replace function public.%s(" % namn)
    return MIG[start:MIG.index("\nend $$;", start)]


DRIFT = MIG[:MIG.index("create or replace function public.zeus_selftest_vaktarenden_347()")]


class Migration347(unittest.TestCase):
    def test_kontrollen_overst_fore_allt(self):
        forsta = min(m.start() for m in re.finditer(r"(?im)^(create|insert|alter|drop|grant|revoke|update|delete) ", MIG))
        self.assertLess(MIG.index("do $ordning347$"), forsta)
        kontroll = MIG[MIG.index("do $ordning347$"):MIG.index("end $ordning347$;")]
        for krav in ("public.zeus_ddl_logg", "public.zeus_merge_rapport", "public.zeus_arende_uppdatera(uuid,text,text,text,text)",
                     "public.zeus_utredning", "public.zeus_utredning_hall", "public.zeus_merge_identitet_277(jsonb,integer,text)",
                     "public.zeus_ddl_drift_kvitto_314()", "public.zeus_installning(text)", "public.zeus_request_role()"):
            self.assertIn(krav, kontroll)
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        self.assertEqual(z.forutsattningar("347", MIG, status), ["217", "253", "261", "277", "314"])

    def test_bara_nya_funktioner_och_inga_tabeller(self):
        """347 skapar tre nya funktioner och en ny vy och inget annat: ingen befintlig funktion ersätts (ingen källkontroll
        behövs), ingen tabell, trigger, typ eller inställning."""
        self.assertEqual(sorted(skapade(MIG, "function")), EGNA)
        for f in sorted((ROOT / "supabase/migrations").glob("[0-9][0-9][0-9]_*.sql")):
            if f.name == MIG_NAMN:
                continue
            text = f.read_text(encoding="utf-8")
            for namn in EGNA:
                self.assertNotIn(namn, text, f.name)
        k = kod(DRIFT)
        for namn in ANDRAS_INTE:
            self.assertNotRegex(k, r"(?i)create or replace function (public\.)?%s\(" % namn)
        self.assertNotIn("pg_get_functiondef", MIG)
        self.assertEqual(skapade(MIG, "view"), ["zeus_vaktarende_stangda_vecka"])
        for slag in ("table", "trigger", "type", "index", "policy", "schema", "event trigger"):
            self.assertNotRegex(k, r"(?im)^\s*(create|alter|drop) (or replace )?%s\b" % slag, slag)
        self.assertNotRegex(k, r"(?i)\binsert into zeus_installningar\b")
        # Installationen ändrar inga rader: på toppnivå står bara funktionerna, vyn, do-blocken, revoke och vyns grant.
        self.assertNotRegex(k, r"(?im)^(insert|update|delete|truncate|alter|drop|perform)\b")

    def test_inga_modellanrop_agarfragor_eller_uppdrag(self):
        k = kod(DRIFT)
        for forbjudet in ("net.http", "http_post", "zeus_vaxel", "zeus_moln_", "zeus_workflow_dispatch", "zeus_utredning_starta",
                          "zeus_agarbeslut", "agent_tasks", "zeus_larm_fraga", "zeus_arende_oppna"):
            self.assertNotIn(forbjudet, k, forbjudet)
        # Det enda svepet skriver: ärendets stängning genom 253:s funktion, och loggraden.
        skriver = re.findall(r"(?i)\b(insert into|(?<!for )update|delete from)\s+([a-z_.]+)", k)
        self.assertEqual(sorted(set(skriver)), [("insert into", "agent_events")])
        self.assertEqual(DRIFT.count("perform zeus_arende_uppdatera("), 1)

    def test_belagget_for_merge(self):
        b = kropp("zeus_vaktarende_belagg_347")
        for rad in ("a.signatur is distinct from 'merge:pr:' || a.pr_nummer",
                    "where x.arende_id = a.id and x.sha = a.head_sha and x.pr_nummer = a.pr_nummer",
                    "where x.arende_id = a.id and (x.sha <> a.head_sha or x.pr_nummer is distinct from a.pr_nummer)) then",
                    "where x.kalla = 'cockpit_arbetslage' and x.signatur = 'pr:' || a.pr_nummer",
                    "order by x.uppdaterad_at desc, x.skapad_at desc, x.id limit 1;",
                    "if c.id is null or c.status <> 'lost'",
                    "or c.underlag -> 'resultat_verifierat' is distinct from 'true'::jsonb",
                    "or c.underlag -> 'kallor_ok' is distinct from 'true'::jsonb",
                    "or c.underlag ->> 'pr_lage' is distinct from 'mergad'",
                    "or c.underlag ->> 'merge_ci' is distinct from 'gron'",
                    "or c.underlag ->> 'merge_sha' is distinct from a.head_sha",
                    "or not coalesce(zeus_merge_identitet_277(c.underlag -> 'merge_identity', a.pr_nummer, a.head_sha), false) then",
                    "v_las := (c.underlag ->> 'kontrollerad_at')::timestamptz;",
                    "or v_las < (c.underlag #>> '{merge_identity,merged_at}')::timestamptz",
                    "or v_las > now() then"):
            self.assertIn(rad, b)
        # merge_ci är de obligatoriska kontrollerna på merge-commiten i Cockpits läsning (inte PR:ens head).
        cockpit = (ROOT / "scripts/cockpit_atgarder.py").read_text(encoding="utf-8")
        # Gränsen för ägarkortet (granskningen av 3190cab8, A1b): merge_ci läses på merge-commiten, bundet till rätt workflow.
        self.assertIn('out["merge_ci"] = ci_bunden(pages(f"{ROOT}/commits/{merge}/check-runs", token, get, "check_runs"), merge,', cockpit)
        self.assertIn('run.get("name") not in REQUIRED', cockpit)
        # Mergevaktens egen bedömning på PR:ens head (auto_bevis) är inte belägget.
        self.assertNotIn("auto_bevis", b)
        self.assertNotIn("auto_godkand", b)

    def test_belagget_for_ddl(self):
        b = kropp("zeus_vaktarende_belagg_347")
        for rad in ("a.signatur is distinct from 'ddl:migration:' || a.migration",
                    "or a.underlag ? 'kvitto_314' or to_regclass('supabase_migrations.schema_migrations') is null then",
                    "' Tobias ja i supabase/migrations/DRIFT_JA\\.json, zeus-drift-godkand run ([0-9]{1,20})$';",
                    "count(*) filter (where l.app = 'mgmt-api' and l.session_roll = 'postgres' and coalesce(l.drift_marke, '') ~ v_form),",
                    "if v_rader < 1 or v_ratt <> v_rader then",
                    "select case when count(*) = 1 and bool_and(coalesce(k.ok, false)) then jsonb_agg(k.post) end",
                    "s.idempotency_key = 'zeus-drift-godkand-' || $2 || '-' || substring(l.drift_marke from $3)",
                    "and s.version = to_char(l.tid at time zone 'UTC', 'YYYYMMDDHH24MISS')",
                    "where s.name like $2 || '\\_%' or s.idempotency_key like 'zeus-drift-godkand-' || $2 || '-%') k $q$"):
            self.assertIn(rad, b)
        # Markören och markörraden är driftflödets egna (scripts/zeus_drift_godkand.py) och 314:s.
        self.assertEqual(z.marke("312", "43599374521"),
                         "312 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 43599374521")
        self.assertEqual(z.MARKORRAD, "select set_config('zeus.drift_ja', '%s', true);")
        self.assertIn("format('select set_config(''zeus.drift_ja'', %L, true);', l.drift_marke) || E'\\n'", b)
        m314 = (ROOT / "supabase/migrations/314_larmvakt_driftflode.sql").read_text(encoding="utf-8")
        self.assertIn("'^([0-9]{3}) Tobias ja i supabase/migrations/DRIFT_JA\\.json, zeus-drift-godkand run [0-9]{1,20}$'", m314)
        self.assertIn("'kvitto_314', jsonb_build_object('ratt', v_ratt, 'poster', v_antal, 'fel', v_fel)", m314)

    def test_svepet(self):
        s = kropp("zeus_vaktarende_svep")
        for rad in ("if zeus_request_role() not in ('service_role', '') then",
                    "if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then",
                    "where x.status = 'oppen' and x.ansvarig = 'claude' and x.kalla in ('merge_vakt', 'ddl_vakt')",
                    "for update of x skip locked loop",
                    "if exists (select 1 from zeus_utredning u where u.arende_id = r.id and u.status = 'pagar')",
                    "or exists (select 1 from zeus_utredning_hall h where h.arende_id = r.id and h.slappt_at is null) then",
                    "perform zeus_arende_uppdatera(r.id, 'stangd', v_utfall, 'Ingen åtgärd: stängt med belägg av vaktärendesvepet (347).');",
                    "values ('vaktarende_stangt', jsonb_build_object('arende', r.id, 'kalla', r.kalla, 'signatur', r.signatur,",
                    "'orsak', 'belägg i databasen (347)', 'belagg', b, 'vakt', 347));",
                    "values ('vaktarende_fel', jsonb_build_object("):
            self.assertIn(rad, s)
        self.assertLess(s.index("zeus_installning('nodstopp')"), s.index("for r in select"))
        self.assertIn("perform cron.schedule('zeus-vaktarende-svep', '49 * * * *',", MIG)
        self.assertIn("$c$select set_config('request.jwt.claims', '', false); select zeus_vaktarende_svep()$c$);", MIG)
        # Hälsans felregel (341) ser ett fel i svepet men inte en stängning.
        m341 = (ROOT / "supabase/migrations/341_halsa_utan_modell.sql").read_text(encoding="utf-8")
        self.assertIn("create or replace function zeus_halsa_ar_fel(p_typ text)", m341)
        for ord_ in ("fel", "error", "failed", "failure", "misslyck", "deadlock"):
            self.assertNotIn(ord_, "vaktarende_stangt")
        self.assertIn("_fel", "vaktarende_fel")
        # Minut 49 är ledig bland jobben i migrationerna (hälsan går minut 53).
        for f in sorted((ROOT / "supabase/migrations").glob("[0-9][0-9][0-9]_*.sql")):
            if f.name != MIG_NAMN:
                self.assertNotRegex(f.read_text(encoding="utf-8"), r"cron\.schedule\('[a-z0-9-]+',\s*'49 \* \* \* \*'", f.name)

    def test_inga_rattigheter_till_api_roller(self):
        for sig in SIGNATURER:
            self.assertIn("revoke all on function %s from public, anon, authenticated, service_role;" % sig, MIG)
        # Den enda rättigheten som ges: service_role läser veckovyn, som 341:s zeus_halsa. Aldrig anon eller authenticated.
        self.assertEqual(re.findall(r"(?im)^\s*grant\b.*$", kod(MIG)),
                         ["grant select on public.zeus_vaktarende_stangda_vecka to service_role;"])
        self.assertIn("revoke all on public.zeus_vaktarende_stangda_vecka from public, anon, authenticated, service_role;", MIG)
        m341 = (ROOT / "supabase/migrations/341_halsa_utan_modell.sql").read_text(encoding="utf-8")
        self.assertIn("revoke all on zeus_halsa from public, anon, authenticated, service_role;\ngrant select on zeus_halsa to service_role;", m341)
        efter = MIG[MIG.index("do $efter347$"):]
        for roll in ("anon", "authenticated", "service_role", "public"):
            self.assertIn("has_function_privilege('%s', v, 'execute')" % roll, efter)
        for namn in ("zeus_vaktarende_belagg_347", "zeus_vaktarende_svep"):
            self.assertIn("security definer set search_path = public, pg_temp", kropp(namn).split(" as $$")[0])

    def test_veckovyn(self):
        """Tobias 2026-11-21: "Alla 85, med veckosummering (Rekommenderas)"."""
        v = MIG[MIG.index("create or replace view public.zeus_vaktarende_stangda_vecka as"):MIG.index("revoke all on public.zeus_vaktarende_stangda_vecka")]
        for rad in ("select a.pr_nummer as pr, a.kalla, a.signatur, a.stangd_at,",
                    "coalesce(e.data #> '{belagg,c_lista}' = 'true'::jsonb, false) as c_listad,",
                    "coalesce(e.data #>> '{belagg,granskning}' = 'fynd', false) as granskning_fynd,",
                    "e.data -> 'belagg' as belagg",
                    "where e.event_type = 'vaktarende_stangt' and e.created_at > now() - interval '7 days'"):
            self.assertIn(rad, v)
        self.assertIn("drop view if exists public.zeus_vaktarende_stangda_vecka;", ATER)
        self.assertLess(ATER.index("drop view if exists"), ATER.index("drop function if exists public.zeus_vaktarende_svep"))
        self.assertIn('"Alla 85, med veckosummering (Rekommenderas)"', MIG)
        self.assertIn("Mergad och grön räcker för att stänga.", MIG)
        # Sist: kräver Zeus-private (tests/privat.py); allt ovan prövas också i Kontrakt.
        beslut = privat.agarbeslut()
        self.assertIn("## 2026-11-21: 347", beslut)
        self.assertIn('"Alla 85, med veckosummering (Rekommenderas)"', beslut)
        # Frågan, alternativets beskrivning och de andra alternativen står ordagrant i protokollet.
        for ord_ in ("Vilka får stängas automatiskt?", "Mergad och grön räcker för att stänga.", '"Utan C-lista och fynd"', '"Utan C-lista"'):
            self.assertIn(ord_, beslut)

    def test_torrkorningen_inga_regprocedure_literaler(self):
        """Torrkörningen kör självtestet två gånger i samma transaktion: inga parse-tid-literaler på egna objekt, och
        inga regprocedure-kolumner (341:s advisor-fel)."""
        self.assertNotIn("::regprocedure", MIG)
        self.assertNotIn("::regproc", MIG)
        self.assertNotIn("::regclass", MIG)
        self.assertNotRegex(kod(MIG), r"(?i)\bregprocedure\b(?!\()")
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_vaktarenden_347"])

    def test_aterstallningen_tar_bort_allt(self):
        for namn in EGNA:
            self.assertRegex(ATER, r"drop function if exists public\.%s\(" % namn)
        self.assertEqual(len(re.findall(r"(?m)^drop function", ATER)), 3)
        self.assertIn("perform cron.unschedule('zeus-vaktarende-svep');", ATER)
        self.assertLess(ATER.index("cron.unschedule"), ATER.index("drop function"))
        # Återställningen öppnar inga ärenden och rör inga rader.
        self.assertNotRegex(kod(ATER), r"(?i)\b(update|delete from|insert into)\b")

    def test_sjalvtestet(self):
        st = MIG[MIG.index("create or replace function public.zeus_selftest_vaktarenden_347()"):MIG.index("do $efter347$")]
        self.assertEqual(len(re.findall(r"(?m)^    '[0-9]+\. ", st)), 9)
        self.assertIn("array_fill(null::text, array[9])", st)
        self.assertIn("returns table (test text, ok boolean, detalj text)", st)
        self.assertNotIn("security definer", st.split(" as $$")[0])
        # Varje del rullas tillbaka; del 1 skriver ingenting.
        self.assertEqual(st.count("raise exception '%', rulla;"), 4)
        self.assertEqual(st.count("exception when others then if sqlerrm <> rulla then"), 4)
        self.assertIn("for i in 4 .. 5 loop", st)
        self.assertIn("for i in 6 .. 9 loop", st)
        # Migrationen anropar aldrig självtestet själv.
        self.assertNotIn("from zeus_selftest_vaktarenden_347()", MIG)
        self.assertNotIn("from public.zeus_selftest_vaktarenden_347()", MIG)

    def test_listorna_347_sist(self):
        u = ip.SELFTEST_UPPSKJUTNA
        self.assertTrue(all(x[:3] > "347" for x in u[u.index(MIG_NAMN) + 1:]), u)
        self.assertLess(u.index("342_moln_lasordning.sql"), u.index(MIG_NAMN))
        self.assertIn('if [ "$(basename "$f")" = "347_vaktarenden_belagg.sql" ]; then m347="$f"; continue; fi', KEDJA)
        self.assertIn('elif ! sh "$DIR/vaktarenden_347.sh" "$DB" "$m299" "$m319" "$m320" "$m322"; then echo "prov 347 misslyckades" >&2; fail=1; fi', KEDJA)
        self.assertLess(KEDJA.index('sh "$DIR/moln_lasordning_342.sh" "$DB"'), KEDJA.index('sh "$DIR/vaktarenden_347.sh" "$DB"'))
        self.assertTrue(KEDJA.endswith("\nexit $fail\n"))
        legacy = (ROOT / "docs/reviews/nightly-isolation-2026-11-15/legacy_pass_probe.py").read_text(encoding="utf-8")
        real = (ROOT / "docs/reviews/nightly-isolation-2026-11-15/real_suite_probe.py").read_text(encoding="utf-8")
        self.assertRegex(legacy, r"deferred = \([0-9, ]*, 342(, 343)?(, 344)?(, 345)?(, 346)?, 347(, 34[89]|, 3[5-9][0-9])*\)")
        self.assertRegex(real, r"deferred=\{[0-9,]*,342(,343)?(,344)?(,345)?(,346)?,347(,34[89]|,3[5-9][0-9])*\}")
        self.assertRegex(real, r"for nr in \([0-9,]*,342(,343)?(,344)?(,345)?(,346)?,347(,34[89]|,3[5-9][0-9])*\):")
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        self.assertNotEqual("347" in status["ej_i_drift"], "347" in status["i_drift"])
        text = status["driftordning"]["347"]
        for ord_ in ("Kräver 217, 253, 261, 277 och 314", "tests/db/vaktarenden_347.sh", "supabase/rollback/347_vaktarenden_belagg.sql",
                     "Advisors väntas oförändrade", "zeus-vaktarende-svep", "C-lista", "zeus_vaktarende_stangda_vecka",
                     "Alla 85, med veckosummering (Rekommenderas)"):
            self.assertIn(ord_, text)
        # Ingen ändrad advisor-prognos: texten får inte bära ett väntat värde som driftflödet skulle läsa.
        self.assertIsNone(z.ADVISORS_VANTAS.search(text))
        res = json.loads((ROOT / "docs/zeus/RESERVATIONER.json").read_text(encoding="utf-8"))
        rad = [m for m in res["migrationer"] if m["nummer"] == 347]
        self.assertEqual(len(rad), 1)
        self.assertEqual((rad[0]["agare"], rad[0]["gren"]), ("claude", "claude/vaktarenden-347"))
        self.assertTrue([x for x in res["uppdrag"] if x["id"] == "mig-347" and x["gren"] == "claude/vaktarenden-347"])
        # 343 och 344 (Claudes) står kvar orörda; 345 och 346 är Codex nummer och reserveras inte här.
        # 343 är reserverad; 344 kan ha gått vidare på main (oppen eller i_drift) när main tas in.
        self.assertEqual([m["status"] for m in res["migrationer"] if m["nummer"] == 343], ["reserverad"])
        self.assertIn([m["status"] for m in res["migrationer"] if m["nummer"] == 344], (["reserverad"], ["oppen"], ["i_drift"]))
        for nr in (345, 346):
            self.assertEqual([m for m in res["migrationer"] if m["nummer"] == nr and m["agare"] != "codex"], [])

    def test_provets_mutationer_traffar_migrationen(self):
        """Varje mutation i vaktarenden_347.sh ska träffa exakt ett ställe i migrationen (annars prövar den ingenting)."""
        block = PROV[PROV.index("M = {"):PROV.index("\n}\n", PROV.index("M = {"))]
        par = re.findall(r'^ "([a-z_0-9]+)": \("(.*)", "(.*)"\),$', block, re.M)
        listor = re.findall(r'^ "([a-z_0-9]+)": \[', block, re.M)
        namn = re.search(r'^MUTATIONER="([^"]+)"$', PROV, re.M).group(1).split()
        self.assertEqual(sorted(namn), sorted([p[0] for p in par] + listor))
        self.assertGreaterEqual(len(namn), 38)
        fore_efterkontroll = MIG[:MIG.index("-- ================================================================ efterkontroll")]
        for p, gammal, ny in par:
            gammal = gammal.encode().decode("unicode_escape").encode("latin-1").decode("utf-8")
            self.assertEqual(fore_efterkontroll.count(gammal), 1, p)
            self.assertNotEqual(gammal, ny, p)
        for m in ("merge_utan_grona_kontroller", "merge_utan_verifierat", "merge_annan_sha", "merge_utan_identitet", "merge_lastid_ogiltig", "merge_lasning_fore_mergen", "merge_lasning_i_framtiden",
                  "ddl_en_rad_racker", "ddl_flera_poster", "ddl_utan_nyckel", "ddl_utan_version", "ddl_trots_314_nej",
                  "svep_stanger_utan_belagg", "svep_utan_nodstopp", "svep_tar_agarens", "svep_trots_utredning", "svep_utan_logg",
                  "svep_for_service_role", "vy_utan_sju_dygn", "vy_utan_c_listad", "vy_for_inloggade"):
            self.assertIn(m, namn)
        self.assertIn('[ "$fangade" = "$alla" ] || fel "alla mutationer fångades inte"', PROV)
        self.assertIn('[ "$t" = "torr:9/9 torr:9/9 " ] || fel "torrkörningens mönster', PROV)
        self.assertIn('echo "prov 347: ok"', PROV)


if __name__ == "__main__":
    unittest.main()
