"""363: planering och beslut går till den starkaste modellen (Tobias 2026-11-25 cirka 19:45 CET, "ja enig, kör på detta
men glöm inte det andra du skall göra"). Statiska prov av migrationen, återställningen, listorna, reservationen och
ägarbeslutet; databasprovet är tests/db/kritisk_planering_363.sh och arbetarens prov tests/test_kritisk_planering_363.py.

Byggplanens, omplaneringens och utredningarnas mål märks [KRITISK] direkt efter huvudet (byggplanen också
[KLASS:skriva]), Opus får en rad i skriva (plats 3), zeus_kritisk_kvar och kritisk.kr_per_dygn läggs till, och
utredningarnas val föredrar Opus inom taken. Växelns kod och molnet (cloud/) rörs inte."""
import difflib
import hashlib
import json
import os
import re
import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(ROOT / "scripts"))
from scripts import zeus_drift_godkand as z  # noqa: E402

MIG_NAMN = "363_kritisk_planering.sql"
MIG = (ROOT / "supabase/migrations" / MIG_NAMN).read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback" / MIG_NAMN).read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/kritisk_planering_363.sh").read_text(encoding="utf-8")
STATUS = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
ST = "zeus_selftest_kritisk_planering_363"

# md5 av pg_get_functiondef i en PG16-kedja i driftens ordning (scripts/isolerat_prov.bas_ordning, med 353).
FORE = {"zeus_byggplan_planeringsmal": "7d58d41e5f233302ccb7b3a6e96cdef2",
        "zeus_byggdel_omplaneringsmal": "64cff4a4e6d8a8e122af5372e1476765",
        "zeus_utredning_mal": "b24725c284e773c21b70aae38fe04db3",
        "zeus_utredning_valj_modell": "40edda47aa8c62bde1ebf27d6b9f80d1",
        "zeus_byggplan_kalla_327": "1f23e78aa56b73a3451fa2b8bef48c35",
        "zeus_selftest_byggplan_repo_327": "66f3229e3e5dad575803c970a32ad208",
        "zeus_selftest_kallrepo_import_330": "1834889a395aa0e3b6bd01e4c96f9983",
        "zeus_selftest_utredning_markering_340": "b48c5d01cbe761279658598699e8af09",
        "zeus_selftest_kontrollprov_335": "f2360777e7e864c24a3df4f3a4d88d5c",
        "zeus_kvitto_startvag_skriva_335": "2751a54cfc286a9d91fbc9bcd0551f9d",
        "zeus_kvitto_startvag_kandidater_335": "f2eb120a49d7db56046993c70e3fb841",
        "zeus_utredning_kontrollprov_hinder_335": "eb61004a2594eeeab8d9897b57439da5",
        "zeus_selftest_routning_skriva_353": "85bbd96d90d5552487cb621f93203705",
        "zeus_modellanslutning_reserv": "3b32825e09652570ba4f1ca666ccc193"}
EFTER = {"zeus_byggplan_planeringsmal": "c6cdb782b7b3cb1fb257071a4a6baeed",
         "zeus_byggdel_omplaneringsmal": "66d9e416aeffb3d9370e845ea5a758dd",
         "zeus_utredning_mal": "748baafb8ea642d2a008f256e86d9b3b",
         "zeus_utredning_valj_modell": "72cf3a6a6bf917c8dc274ca19e49615b",
         "zeus_byggplan_kalla_327": "293098611e9dcbee8b59138dc074cb4c",
         "zeus_selftest_byggplan_repo_327": "460d0528e408f8035ca11a79e97c56d9",
         "zeus_selftest_kallrepo_import_330": "a0e7c42dc732af613e8e132200460e73",
         "zeus_selftest_utredning_markering_340": "182c9b7b407fcbf2dae29d7410c7f55a",
         "zeus_selftest_kontrollprov_335": "5880217d7a8cc198c6830ccb1e38d874",
         "zeus_kvitto_startvag_skriva_335": "a3bace39d1b136c36daf6abcad4f7cfc",
         "zeus_kvitto_startvag_kandidater_335": "182a7f2c0ea7f4d0f6c42e4d5b7a7692",
         "zeus_utredning_kontrollprov_hinder_335": "d3d0441394f4cf92aa4f323331433b79",
         "zeus_selftest_routning_skriva_353": "e2db7d99eade49b13d1fb49e2dd56e15",
         "zeus_modellanslutning_reserv": "ff20347929279ab601579df11677e3c0"}
# Raderna som tas bort ur varje källa (allt annat i den är ordagrant kvar).
BORTA = {
    "zeus_byggplan_planeringsmal": ["  return left('[TEXTLÄGE] [BYGGPLAN ' || p.id || '] '"],
    "zeus_byggdel_omplaneringsmal": ["  select left('[TEXTLÄGE] [OMPLANERA ' || pl.id || '] Planera om de delar i byggplanen för projektet \"' || p.name"],
    "zeus_utredning_mal": ["  select left('[TEXTLÄGE] [KLASS:skriva] [UTREDNING ' || a.id || '] Utred ett tekniskt ärende i Zeus (261), försök '"],
    "zeus_utredning_valj_modell": [
        # B3: Opus är kandidat bara när den får gå först; villkoret står före 353:s felvillkor.
        "     where not exists (select 1 from (select v.status,v.fel from zeus_vaxel_log v",
        "          and f.acceptance_probability>=first_value(f.acceptance_probability) over w as fordelning",
        "  select coalesce(jsonb_agg(to_jsonb(g) - 'avgorare' order by g.relaxed,not g.fordelning,",
        "    'excluded_families',to_jsonb(v_lev),'excluded_models',to_jsonb(v_mod),'fordelning','353'));"],
    "zeus_byggplan_kalla_327": [],
    "zeus_selftest_byggplan_repo_327": [
        "    when md5(pg_get_functiondef('zeus_byggplan_planeringsmal(uuid)'::regprocedure)) <> '7d58d41e5f233302ccb7b3a6e96cdef2'",
        "      then 'planeringsmålet är inte 327:s'"],
    "zeus_selftest_kallrepo_import_330": ["      then 'zeus_byggplan_kalla_327 är inte 330:s eller 333:s'"],
    "zeus_selftest_utredning_markering_340": [
        "          v_huvud := '[TEXTLÄGE] [KLASS:skriva] [UTREDNING ' || a.id || '] Utred ett tekniskt ärende i Zeus (261), försök 1 av 2. '",
        "          elsif length(g) - length(replace(g, '[', '')) <> 3 or length(g) - length(replace(g, ']', '')) <> 3",
        "          if g is distinct from '[TEXTLÄGE] [KLASS:skriva] [UTREDNING ' || a.id || '] Utred ett tekniskt ärende i Zeus (261), försök 2 av 3. '",
        "          for u in select x.id, x.n, '[TEXTLÄGE] [KLASS:skriva] [UTREDNING ' || x.id || ']' as huvud, t.goal,"],
    # 363, Tobias 2026-11-26: 335:s tak 1,00 -> 2,00 kr (353:s källor, bara talet, hindertexten och kommentaren).
    "zeus_selftest_kontrollprov_335": [
        "    '5. kostnadstaket: högst 1,00 kr i värsta fall per arbetsyta och dygn; dyra vägar provas inte',",
        "        -- Urvalet: varje kandidat står i skriva, har fungerande nyckel, saknar kvitto och kostar högst 1,00 kr (353).",
        "                       or k.varsta_kr > 1.00",
        "        -- Dyra vägar är aldrig kandidater, och summan av startade provs värsta fall är högst 1,00 kr per dygn (353).",
        "                    where r.klass = 'skriva' and 3 * (1000 * mp.sek_per_mtok_in + 1000 * mp.sek_per_mtok_out) / 1000000 > 1.00",
        "          raise exception 'en väg med värsta fall över 1,00 kr är kandidat';",
        "        if (v ->> 'lagda')::int < 1 or (v ->> 'dygn_kr')::numeric > 1.00 or (v2 ->> 'dygn_kr')::numeric > 1.00",
        "                    where k.behov = 'prov' and k.tyst and (v2 ->> 'dygn_kr')::numeric + k.varsta_kr <= 1.00) then",
        "      -- ryms i taket 1,00 kr), som kostar mer än taket och aldrig provas (en tredje leverantör, vars nyckel saknas i del 17)."],
    "zeus_kvitto_startvag_skriva_335": [
        "    -- 353 (Tobias 2026-11-25): kostnadstaket 1,00 kr i värsta fall per arbetsyta och rullande dygn (335: 0,05 kr).",
        "    continue when v_kr + r.varsta_kr > 1.00;"],
    "zeus_kvitto_startvag_kandidater_335": [
        "     -- 353 (Tobias 2026-11-25): en väg vars värsta fall ensamt är över 1,00 kr provas inte (335: 0,05 kr).",
        "     and 3 * (1000 * mp.sek_per_mtok_in + 1000 * mp.sek_per_mtok_out) / 1000000 <= 1.00"],
    "zeus_utredning_kontrollprov_hinder_335": [
        "        when m.reason = 'fresh_role_receipt_missing' and m.varsta > 1.00",
        "          then 'saknar ett färskt skriva-kvitto, och ett kontrollprov kan kosta mer än taket 1,00 kr per dygn'",
        "        when m.reason = 'fresh_role_receipt_missing' and m.varsta > 1.00 then 'manuellt'"],
    # L6: bara en ny villkorsrad.
    "zeus_modellanslutning_reserv": [],
}


def block(sql, namn):
    """CREATE OR REPLACE FUNCTION public.<namn>( ... $function$ ; som pg_get_functiondef skriver den."""
    m = re.search(r"^CREATE OR REPLACE FUNCTION public\.%s\(.*?\$function\$\n;\n" % namn, sql, re.S | re.M)
    assert m, namn
    return m.group(0)


def diff(namn):
    rader = list(difflib.ndiff(block(ATER, namn).splitlines(), block(MIG, namn).splitlines()))
    return [r[2:] for r in rader if r.startswith("- ")], [r[2:] for r in rader if r.startswith("+ ")]


class Migration363(unittest.TestCase):
    def test_kallkontroll_fore_andring(self):
        forsta = min(MIG.index(x) for x in ("CREATE OR REPLACE FUNCTION", "insert into zeus_routing", "insert into zeus_installningar"))
        self.assertLess(MIG.index("do $kalla363$"), forsta)
        kalla = MIG[MIG.index("do $kalla363$"):MIG.index("end $kalla363$;")]
        for namn in FORE:
            self.assertIn("array['%s', '%s']" % (FORE[namn], EFTER[namn]), kalla)
            self.assertIn("array['%s', '%s']" % (EFTER[namn], FORE[namn]), ATER)
        for t in ("p.proacl::text = f.acl and p.prosecdef = f.definer", "and p.provolatile = f.vol",
                  "skriva är varken 353:s eller 363:s", "Opus står inte först i topp",
                  "kritisk.kr_per_dygn finns med en annan standard"):
            self.assertIn(t, kalla)
        efter = MIG[MIG.index("do $efter363$"):]
        for d in EFTER.values():
            self.assertIn("'%s'" % d, efter)
        efter_a = ATER[ATER.index("do $efter363a$"):]
        for d in FORE.values():
            self.assertIn("'%s'" % d, efter_a)

    def test_varje_ersatt_funktion_har_bara_sin_andring(self):
        for namn, borta in BORTA.items():
            self.assertEqual(diff(namn)[0], borta, namn)
        nya = diff("zeus_byggplan_planeringsmal")[1]
        self.assertIn("  return left('[TEXTLÄGE] [BYGGPLAN ' || p.id || '] [KLASS:skriva] [KRITISK] '", nya)
        self.assertIn("  select left('[TEXTLÄGE] [OMPLANERA ' || pl.id || '] [KRITISK] Planera om de delar i byggplanen för projektet \"' || p.name",
                      diff("zeus_byggdel_omplaneringsmal")[1])
        self.assertIn("  select left('[TEXTLÄGE] [KLASS:skriva] [UTREDNING ' || a.id || '] [KRITISK] Utred ett tekniskt ärende i Zeus (261), försök '",
                      diff("zeus_utredning_mal")[1])
        nya = "\n".join(diff("zeus_utredning_valj_modell")[1])
        for t in (# B1: hela utredningens tak ska rymmas i det som återstår av dygnets tak; L1: ett fel ger kvar 0.
                  "  begin\n    v_kvar:=coalesce((zeus_kritisk_kvar('zeus')->>'kvar')::numeric,0);\n"
                  "  exception when others then\n    v_kvar:=0;\n  end;\n"
                  "  v_forst:=coalesce(zeus_modell_prognos_sek('anthropic','claude-opus-5-5','skriva')<=v_utr_tak and v_utr_tak<=v_kvar,false);",
                  # B3: Opus är kandidat bara när den får gå först (och inte är inblandad).
                  "     where (not(c.provider='anthropic' and c.model='claude-opus-5-5') or (v_forst and not c.relaxed))\n"
                  "       and not exists (select 1 from (select v.status,v.fel from zeus_vaxel_log v",
                  "        f.provider='anthropic' and f.model='claude-opus-5-5' as kritisk_forst",
                  "order by g.relaxed,not g.kritisk_forst,not g.fordelning,", "'kritisk','363'",
                  # B2: bara när Opus skulle väljas ett eget lås som aldrig väntar, sedan kvar på nytt; ett upptaget lås
                  # stoppar Opus.
                  "  exit when v_varv=2 or not v_forst or chosen is null\n"
                  "    or (chosen->>'provider')||'/'||(chosen->>'model') is distinct from 'anthropic/claude-opus-5-5';\n"
                  "  -- Opus skulle väljas: låset (väntar aldrig), sedan kvar på nytt. Utan låset eller utan plats: ett varv till utan Opus.\n"
                  "  v_las:=pg_try_advisory_xact_lock(hashtext('zeus_kritisk_utredning_363'));",
                  "  v_forst:=v_las and v_utr_tak<=v_kvar;\n  exit when v_forst;\n  end loop;"):
            self.assertIn(t, nya)
        # B2: valet tar inte budgetlåset (omvänd ordning mot molnets begäranslås, 342) och inget lås som någon väntar på.
        valj = block(MIG, "zeus_utredning_valj_modell")
        self.assertNotIn("zeus_budget_globalt_lasa", valj)
        self.assertNotIn("pg_advisory_xact_lock(", valj)
        # Ingen tar valets lås med väntan (bara pg_try_advisory_xact_lock), och spärren vid reservationen tar det inte.
        self.assertNotRegex(MIG, r"(?<!try)_advisory_xact_lock(_shared)?\(hashtext\('+zeus_kritisk_utredning_363")
        self.assertNotIn("zeus_kritisk_utredning_363", MIG[MIG.index("create or replace function zeus_vaxel_kritisk_tak_guard_363()"):
                                                           MIG.index("create trigger zeus_vaxel_zzz_kritisk_tak_363")])
        # 333:s listor står kvar ordagrant (333:s självtest söker dem).
        for t in ("not in ('5fd4c8e9997537df45d8f2e9fa06b3f5', '1f23e78aa56b73a3451fa2b8bef48c35')  -- 333",):
            self.assertIn(t, block(MIG, "zeus_selftest_kallrepo_import_330"))
        self.assertIn("not in ('20ebcdae546f1f882ed4d678313f0d92', 'd3c0ca28ba7010196efa768c446760d8')  -- 279, 353",
                      block(MIG, "zeus_selftest_kontrollprov_335"))

    def test_opus_i_skriva_och_aterstallningen(self):
        r = MIG[MIG.index("do $routning363$"):MIG.index("end $routning363$;")]
        self.assertEqual(re.findall(r"(?m)^\s*(?:insert into|update|delete from) zeus_routing.*$", r), [
            "    update zeus_routing set ordning = 6 where klass = 'skriva' and provider = 'openai' and model = 'gpt-6-luna';",
            "    update zeus_routing set ordning = 5 where klass = 'skriva' and provider = 'xiaomi_mimo' and model = 'mimo-v2.6-pro';",
            "    update zeus_routing set ordning = 4 where klass = 'skriva' and provider = 'deepseek' and model = 'deepseek-flash';",
            "    insert into zeus_routing (klass, ordning, provider, model) values ('skriva', 3, 'anthropic', 'claude-opus-5-5');"])
        a = ATER[ATER.index("do $routning363a$"):ATER.index("end $routning363a$;")]
        self.assertIn("delete from zeus_routing where klass = 'skriva' and provider = 'anthropic' and model = 'claude-opus-5-5';", a)
        for t in ("drop function if exists zeus_selftest_kritisk_planering_363();", "drop function if exists zeus_kritisk_kvar(text);",
                  "delete from zeus_installningar where nyckel = 'kritisk.kr_per_dygn';",
                  "drop trigger if exists zeus_vaxel_zzz_kritisk_tak_363 on zeus_vaxel_log;\ndrop function if exists zeus_vaxel_kritisk_tak_guard_363();"):
            self.assertIn(t, ATER)
        # Spärren tas bort före zeus_kritisk_kvar, som den läser.
        self.assertLess(ATER.index("drop trigger if exists zeus_vaxel_zzz_kritisk_tak_363"), ATER.index("drop function if exists zeus_kritisk_kvar(text);"))
        # L2: återställningens huvud säger att arbetarens ändring också ska återställas.
        huvud = ATER[:ATER.index("do $kalla363a$")]
        self.assertIn("Arbetaren ska också återställas: worker_v1_2.py", huvud)
        # Inga andra tabeller skrivs.
        for sql in (MIG, ATER):
            yttre = re.sub(r"(?ms)^CREATE OR REPLACE FUNCTION .*?\$function\$\n;\n", "", sql)
            yttre = re.sub(r"(?ms)^create or replace function .*?^end \$\$;\n", "", yttre)
            tabeller = set(re.findall(r"(?:insert into|update|delete from) (\w+)", yttre))
            self.assertLessEqual(tabeller, {"zeus_routing", "zeus_installningar"}, tabeller)

    def test_taket_och_rattigheterna(self):
        # Tobias 2026-11-26: "Ja höj till 25kr"; intervallet 0-100 står kvar.
        self.assertIn("('kritisk.kr_per_dygn', '25', '25', 'heltal', 0, 100, null, 'kr',", MIG)
        self.assertIn("and (standard <> '25'::jsonb or typ <> 'heltal' or min <> 0 or max <> 100)) then", MIG)
        self.assertIn("on conflict (nyckel) do nothing;", MIG)
        self.assertIn("revoke all on function zeus_kritisk_kvar(text) from public, anon, authenticated, service_role;\n"
                      "grant execute on function zeus_kritisk_kvar(text) to service_role;", MIG)
        self.assertIn("revoke all on function zeus_selftest_kritisk_planering_363() from public, anon, authenticated, service_role;", MIG)
        kvar = MIG[MIG.index("create or replace function zeus_kritisk_kvar(p_workspace text default 'zeus')"):]
        kvar = kvar[:kvar.index("$$;\n") + 4]
        for t in (# M1: all Opus i skriva, kritisk eller inte, under Stockholmsdygnet (som 049, 081 och 247:s dygnstak).
                  "where l.workspace_id = v_ws and l.klass = 'skriva' and l.provider = 'anthropic' and l.model = 'claude-opus-5-5'\n"
                  "       and l.status in ('reserverad', 'klar', 'fel', 'osaker') and l.created_at >= v_fran;",
                  "v_fran timestamptz := date_trunc('day', now() at time zone 'Europe/Stockholm') at time zone 'Europe/Stockholm';",
                  # B1: pågående utredningar låsta till Opus binder sitt tak minus det de har använt.
                  "where u.status = 'pagar' and u.leverantor = 'anthropic' and u.modell = 'claude-opus-5-5'",
                  "greatest(u.tak_sek - coalesce((select sum(x.kostnad_sek) from zeus_vaxel_log x",
                  # L5: bundet drar av samma rader som använt räknar (Opus i skriva).
                  "where x.task_id = u.task_id and x.klass = 'skriva'\n"
                  "                                                           and x.provider = 'anthropic' and x.model = 'claude-opus-5-5'",
                  # L1: oläslig eller ogiltig inställning ger taket 0.
                  "    if v_tak is null or not (v_tak >= 0 and v_tak <= 100) then\n      v_tak := 0;\n    end if;\n"
                  "  exception when others then\n    v_tak := 0;\n  end;",
                  "'tillat', v_ws is not null and v_anvant + v_bundet < v_tak"):
            self.assertIn(t, kvar)
        self.assertNotIn("l.kritisk", kvar)
        self.assertNotIn("alter table", MIG.lower())

    def test_sparren_vid_reservationen(self):
        """M4: en toppreservation för Opus i skriva över dygnets tak nekas med budget_spärr, så att Växeln hoppar över den
        (budgetSkip gäller bara toppvägar); vanliga vägar, utredningar och modellås nekas inte (det skulle stoppa anropet)."""
        g = MIG[MIG.index("create or replace function zeus_vaxel_kritisk_tak_guard_363()"):]
        g = g[:g.index("end $$;\n") + 8]
        for t in ("or new.model is distinct from 'claude-opus-5-5' or new.topp is not true then",
                  "new.task_id is not null and exists (select 1 from zeus_utredning u where u.task_id = new.task_id and u.status = 'pagar')",
                  "(k.klass = new.klass or k.klass is null)", "raise exception 'budget_spärr: Opus i skriva har dygnets tak",
                  "+ coalesce(new.kostnad_sek, 0) > coalesce((v ->> 'tak')::numeric, 0)"):
            self.assertIn(t, g)
        self.assertIn("create trigger zeus_vaxel_zzz_kritisk_tak_363 before insert on zeus_vaxel_log\n"
                      "  for each row execute function zeus_vaxel_kritisk_tak_guard_363();", MIG)
        self.assertIn("revoke all on function zeus_vaxel_kritisk_tak_guard_363() from public, anon, authenticated, service_role;", MIG)
        # Triggern går efter budgetlåset och före rökprovets tak (343 och 355 kräver att det går sist).
        self.assertTrue("zeus_vaxel_z_modelbudget_guard" < "zeus_vaxel_zzz_kritisk_tak_363" < "zeus_vaxel_zzz_rokprov_tak")
        # Växelns kontrakt som spärren bygger på (koden ändras inte): budget_spärr blir budget_sparr, och en toppväg hoppas
        # över i stället för att anropet faller.
        core = (ROOT / "supabase/functions/vaxel/core.ts").read_text(encoding="utf-8")
        self.assertIn('return fel === "budget_sparr" && route.topp ? "budgeten räcker inte för toppmodellen" : null;', core)
        self.assertIn('if (/budget_spärr/.test(message)) return "budget_sparr";', core)
        index = (ROOT / "supabase/functions/vaxel/index.ts").read_text(encoding="utf-8")
        # P1 får varken välja en toppväg för panelsökning eller kringgå en
        # paus genom att prova nästa modell. Övriga toppvägar behåller M4.
        self.assertIn('const research = r.klass === "research";', index)
        self.assertIn('const panel = claim;', index)
        self.assertIn('const topp = !research && !panel && !lasStor && !typat && useTopp(', index)
        self.assertIn(
            'if (receipt && typeof receipt === "object" && "panel_stop" in receipt && receipt.panel_stop === true) {\n'
            '        throw new DbError("budget_spärr: panelen är pausad");\n'
            '      }', index)
        reservation = index[index.index("const rad = await insertLogRow({"):]
        self.assertIn(
            '} catch (e) {\n'
            '        const fel = mapDbError(String((e as Error).message));\n'
            '        const orsak = research || panel || (e instanceof DbError && e.message === "budget_spärr: panelen är pausad")\n'
            '          ? null : budgetSkip(fel, route);\n'
            '        if (orsak) { await skip(route, steg, orsak); continue; }', reservation)
        self.assertIn("[...toppRoutes.map(x => ({...x, topp:true})), ...routes.filter(x =>", index)
        self.assertIn("const base = { workspace_id: wsId, task_id: r.task_id ?? null, klass: r.klass, kritisk: r.kritisk ?? false, topp,", index)

    def test_kontrollprovets_tak_2_kr(self):
        """Tobias 2026-11-26: "Vi höjer till 2kr så att det inte är ett problem". Bara talet 1,00 -> 2,00 i 353:s tre
        källor och inställningens beskrivning; återställningen ger 353:s ordagrant."""
        for namn in ("zeus_kvitto_startvag_skriva_335", "zeus_kvitto_startvag_kandidater_335", "zeus_utredning_kontrollprov_hinder_335"):
            borta, nya = diff(namn)
            self.assertEqual([r.replace("1.00", "2.00").replace("1,00", "2,00").replace("353 (Tobias 2026-11-25)", "363 (Tobias 2026-11-26)")
                              for r in borta], nya, namn)
            kalla353 = (ROOT / "supabase/migrations/353_routning_skriva_fordelning.sql").read_text(encoding="utf-8")
            m = re.search(r"^CREATE OR REPLACE FUNCTION public\.%s\(.*?\$function\$;\n" % namn, kalla353, re.S | re.M)
            self.assertEqual(block(ATER, namn), m.group(0)[:-2] + "\n;\n", namn)
        self.assertIn("continue when v_kr + r.varsta_kr > 2.00;", block(MIG, "zeus_kvitto_startvag_skriva_335"))
        self.assertIn("1000000 <= 2.00", block(MIG, "zeus_kvitto_startvag_kandidater_335"))
        # Urvalet är som förut bara vägar i skriva (rankningen för klassen skriva).
        self.assertIn("cross join lateral zeus_modell_ranking(p_workspace, 'skriva', true) r", block(MIG, "zeus_kvitto_startvag_kandidater_335"))
        ny = ("Oberoende av talet högst 2,00 kr i värsta fall per arbetsyta och dygn (363, Tobias 2026-11-26).")
        gammal = ("Oberoende av talet högst 1,00 kr i värsta fall per arbetsyta och dygn (353, Tobias 2026-11-25).")
        self.assertIn("   set beskrivning = 'Startvägen 335: högst så många kontrollprov för skriva per arbetsyta och rullande dygn (0 stänger av). %s'" % ny, MIG)
        self.assertIn("   set beskrivning = 'Startvägen 335: högst så många kontrollprov för skriva per arbetsyta och rullande dygn (0 stänger av). %s'" % gammal, ATER)
        self.assertIn("kontrollprovet ryms inte i 335:s tak 2,00 kr; ingenting ändrat", MIG)
        # 353:s självtest: bara del 2, 3 och 8 ändras (taket 2,00 kr, fables pris höjt i provet).
        st = MIG[MIG.index("create or replace function zeus_selftest_routning_skriva_353()"):]
        st = st[:st.index("end $$;\n")]
        self.assertNotRegex(st, r"1\.00 - kr|<> 1\.00|> 1\.00 then|taket 1,00 kr per dygn")
        self.assertEqual(st.count("update zeus_model_prices set sek_per_mtok_out = 600 where provider = 'anthropic' and model = 'claude-fable-5-1';"), 2)
        kontrakt = json.loads((ROOT / "contracts/installningar.json").read_text(encoding="utf-8"))
        rad = [i for i in kontrakt["installningar"] if i["id"] == "kvitto.startvag_335_per_dygn"][0]
        self.assertIn("högst 2,00 kr i värsta fall per arbetsyta och dygn (363, Tobias 2026-11-26", rad["anmarkning"])

    def test_reservbytet_l6(self):
        """L6 i granskningen av cbf5dd1e: reservbytet ger en utredning Opus bara när utredningens tak ryms i dygnets tak."""
        self.assertEqual(diff("zeus_modellanslutning_reserv")[1], [
            "    -- 363 (L6): Opus är reserv för en utredning bara när hela utredningens tak ryms i dygnets tak (zeus_kritisk_kvar), som i valet.",
            "    and (u.id is null or (q.provider,q.model) is distinct from('anthropic','claude-opus-5-5')",
            "      or coalesce((zeus_kritisk_kvar((select slug from zeus_workspaces where id=l.workspace_id))->>'kvar')::numeric,0)>=u.tak_sek)"])
        # Återställningen lägger tillbaka 279:s källa före zeus_kritisk_kvar tas bort.
        self.assertLess(ATER.index("CREATE OR REPLACE FUNCTION public.zeus_modellanslutning_reserv("),
                        ATER.index("drop function if exists zeus_kritisk_kvar(text);"))

    def test_transaktion_och_sjalvtester(self):
        self.assertEqual(z.transaktionskontroll(MIG), [])
        self.assertEqual(z.transaktionskontroll(ATER), [])
        self.assertIn(ST, z.sjalvtester(MIG))
        self.assertIn("353", z.forutsattningar("363", MIG, STATUS))

    def test_vaxeln_och_molnet_rors_inte(self):
        # Kontrollera ändringen som införde 363 (#1112). Senare arbete i molnet
        # hör inte till den historiska migrationens skrivområde.
        mig_commit = "1789be6a0ed157bdaa7d939614498858493caf7e"
        ut = subprocess.run(["git", "diff", "--name-only", f"{mig_commit}^", mig_commit,
                             "--", "supabase/functions", "cloud", "cloud_runtime.py"],
                            cwd=ROOT, capture_output=True, text=True)
        if ut.returncode == 0:
            self.assertEqual(ut.stdout.strip(), "")


class Listor363(unittest.TestCase):
    def test_kedjan_och_provet(self):
        self.assertIn('if [ "$(basename "$f")" = "363_kritisk_planering.sql" ]; then m363="$f"; continue; fi', KEDJA)
        self.assertIn('elif ! sh "$DIR/kritisk_planering_363.sh" "$DB"; then echo "prov 363 misslyckades" >&2; fail=1; fi', KEDJA)
        self.assertIn("bas_ordning('.', 363)", PROV)
        for namn in FORE:
            self.assertIn(FORE[namn], PROV)
            self.assertIn(EFTER[namn], PROV)

    def test_status(self):
        # Tåligt mot driften: 363 står i exakt en av listorna (ej_i_drift nu, i_drift med kvittot).
        self.assertNotEqual("363" in STATUS["ej_i_drift"], "363" in STATUS["i_drift"])
        text = STATUS["driftordning"]["363"]
        self.assertTrue(text.startswith("Kräver 353"), text[:40])
        for f in ("supabase/migrations/" + MIG_NAMN, "supabase/rollback/" + MIG_NAMN):
            self.assertIn(hashlib.sha256((ROOT / f).read_bytes()).hexdigest(), text)
        self.assertIn("Växelns kod ändras inte", text)
        for t in ("zeus_vaxel_zzz_kritisk_tak_363", "17/17",
                  # B2, L4 och standardvärdena (granskningen av 87a9f9c7).
                  "pg_try_advisory_xact_lock(hashtext('zeus_kritisk_utredning_363'))", "L4 i granskningen av 87a9f9c7",
                  "Utredningar får Opus först när kritisk.kr_per_dygn är minst lika stort som utredning.tak_sek",
                  # Tobias 2026-11-26: de tre besluten om taken, ordagrant.
                  '"Ja höj till 25kr"', '"Godtaget"', '"Vi höjer till 2kr så att det inte är ett problem"',
                  "standard 25 kr", "högst 2,00 kr per arbetsyta och rullande dygn",
                  # Beslut 2: den dagliga avläsningen första veckan.
                  "select (l.created_at at time zone 'Europe/Stockholm')::date as dygn, l.kritisk, count(*) as anrop, sum(l.kostnad_sek) as kr"
                  " from zeus_vaxel_log l where l.klass = 'skriva' and l.provider = 'anthropic' and l.model = 'claude-opus-5-5'",
                  "L6 i granskningen av cbf5dd1e", "L8 i granskningen av cbf5dd1e"):
            self.assertIn(t, text)
        # L8: driftskriptet läser bara krav som är sanna; 356 är inget krav (363 beror inte på 356).
        krav = z.forutsattningar("363", MIG, STATUS)
        self.assertNotIn("356", krav)
        self.assertEqual(krav, ["210", "250", "279", "327", "333", "335", "338", "340", "353", "358"])
        if "363" in STATUS["ej_i_drift"]:
            self.assertEqual([k for k in krav if k not in STATUS["i_drift"]], [])

    def test_ordningen_mot_364_ar_fri(self):
        """363 och 364 är byggda var för sig och ingen av dem är i drift: ingen får kräva den andra, och provet kör
        båda ordningarna (steg 10)."""
        self.assertNotIn("364", z.forutsattningar("363", MIG, STATUS))
        self.assertIn("Ordningen mot 364 (arbetsfördelaren, inte heller i drift) är fri", STATUS["driftordning"]["363"])
        m364 = ROOT / "supabase/migrations/364_arbetsfordelare.sql"
        if m364.exists():
            self.assertNotIn("363", z.forutsattningar("364", m364.read_text(encoding="utf-8"), STATUS))
            # 364 ersätter ingen av de fjorton funktioner som 363 ersätter och källkontrollerar.
            ersatts = re.findall(r"create or replace function public\.([a-z0-9_]+)\(", m364.read_text(encoding="utf-8"))
            self.assertEqual([f for f in ersatts + ["zeus_parallelbygge_fyll", "zeus_uppdrag_forsok_guard"] if f in FORE], [])
            self.assertGreater(len(ersatts), 5)
        for t in ("# ---------------------------------------------------------------- 10. ordningen mot 364 är fri",
                  'mig "${DB}_a" "$M364"', 'mig "${DB}_b" "$M364"', 'mig "${DB}_b" "$M363"',
                  "grona \"${DB}_a\" 'ordning A (363, 364)'", "grona \"${DB}_b\" 'ordning B (364, 363)'",
                  'test "$(avtryck_u "${DB}_b")" = "$VA"', 'test "$(avtryck "${DB}_$o")" = "$VB0"',
                  'allgron "$1" "$ST364"', 'test "$(monster "$1")" = 11111111111111111'):
            self.assertIn(t, PROV)
        # L15 (granskningen av 8bbe5be4): 364:s självtest ska vara helt grönt; antalet delar är 364:s sak.
        steg10 = PROV[PROV.index("10. ordningen mot 364 är fri"):]
        self.assertNotIn('"$ST364")" = 8/8', steg10)
        self.assertNotIn("364 8/8", STATUS["driftordning"]["363"])

    def test_sjalvtesterna_tal_driftens_tillstand(self):
        """Granskningen av 8bbe5be4 (B4, M5, M6, L14, L16): den lokala basen saknar driftdata. Självtesterna flyttar
        inga loggrader, räknar taket ovanpå driftens använt och bundet, sätter Opus prognos själva och håller
        driftens nycklar, kort och modellås undan; provet har ett driftlikt steg före installationen."""
        def kropp(namn):
            m = re.search(r"(?im)^create or replace function (?:public\.)?%s\(\)" % namn, MIG)
            return MIG[m.start():MIG.index("\nend $", m.start())]
        s363, s353 = kropp("zeus_selftest_kritisk_planering_363"), kropp("zeus_selftest_routning_skriva_353")
        s335, s340 = kropp("zeus_selftest_kontrollprov_335"), kropp("zeus_selftest_utredning_markering_340")
        for s in (s363, s353, s335, s340):
            # B4: zeus_vaxel_update_guard nekar att en loggrad flyttas mellan arbetsytor.
            self.assertIsNone(re.search(r"update zeus_vaxel_log\s+set workspace_id", s))
            self.assertIn("update zeus_model_locks set workspace_id = ", s)
        self.assertEqual(s363.count("bas := ceil((v ->> 'anvant')::numeric + bb);"), 2)
        self.assertEqual(s363.count("if bas is null or bas > 60 then"), 2)
        for t in ("to_jsonb(40 + bas)", "to_jsonb(30 + bas)", "to_jsonb(10 + bas)", "to_jsonb(25 + bas)", "to_jsonb(15 + bas)",
                  "to_jsonb(case del when 1 then 40 when 2 then 15 else 20 end + bas)", "<> bb + 20", "<> bb + 17",
                  "delete from zeus_model_price_schedule where provider = 'anthropic' and model = opus;",
                  "to_jsonb(greatest(floor(pr - 1), 1))", "if pr is null or pr < 5 or pr > 15 then"):
            self.assertIn(t, s363)
        # Inget fast tak utan baslinjen i del 5-14 och 17 (taket 0 i del 13 och i del 4 är avsiktligt fast).
        self.assertIsNone(re.search(r"set varde = '(?:10|15|20|25|30|40|100)'(?:::jsonb)? where nyckel = 'kritisk\.kr_per_dygn'",
                                    s363[s363.index("for del in 5..14 loop"):]))
        for s, n in ((s363, 2), (s353, 2), (s335, 1)):
            self.assertEqual(s.count("update zeus_secrets set aktiv = false where workspace_id = wz and aktiv;"), n)
        fixtur = (ROOT / "tests/db/kritisk_planering_363_driftlik.sql").read_text(encoding="utf-8")
        for t in ("'claude-opus-5-5', r.kr, r.tp, 'reserverad'", "driftfixtur-aldre", "'pagar'", "'zeus_projektbygge_v1'",
                  "'unavailable', 'credits'", "insert into zeus_model_locks", "'pending'", "'failed'"):
            self.assertIn(t, fixtur)
        steg = PROV[PROV.index("4b. driftlikt läge, före installationen"):PROV.index("5. 363 två gånger\nmig")]
        for t in ('kopia "$DB" "${DB}_d"', "kritisk_planering_363 17/17\nrouting_skriva_353 8/8".replace("routing", "routning"),
                  "kontrollprov_335 18/18\nutredning_markering_340 6/6\nbyggplan_repo_327 4/4\nkallrepo_import_330 5/5",
                  "routning_skriva_353 5/8 kontrollprov_335 7/18 utredning_markering_340 1/6",
                  "|kritisk_planering_363 6/17|vaxel_spärr: ett loggat anrop kan inte flyttas eller skrivas om|",
                  "torr_d '' 'hög prognos'", "torr_d '' 'låg prognos'", 'test "$md" = 4'):
            self.assertIn(t, steg)
        self.assertLess(PROV.index("4b. driftlikt läge, före installationen"), PROV.index('mig "$DB" "$M363" || { tail -5 "$TMP/mig.err" >&2; fel \'363 gick inte att köra\'; }'))
        # Tiden: hela självtestkatalogen körs tre gånger (steg 1, 5 och 10 A), inte sju.
        self.assertEqual(re.findall(r"(?m)^roda_start \"\$\{?DB\}?(?:_a)?\" (\w+)", PROV), ["0", "1", "a"])
        self.assertEqual(len(re.findall(r"(?m)^roda_vanta ", PROV)), 3)
        self.assertEqual(len(re.findall(r"\$\(roda \"", PROV)), 0)

    def test_inget_drift_ja(self):
        """Före Tobias ja stoppar --forbered på att 363 saknas i DRIFT_JA. Med ett ja (kvittot) ska jat vara bundet till
        just dessa filer."""
        ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))["migrationer"].get("363")
        if ja is None:
            self.assertNotIn("363", z.las_drift_ja(ROOT))
            with self.assertRaises(z.Stopp) as e:
                z.forbered(["363"], rot=ROOT)
            self.assertIn("363 står inte i supabase/migrations/DRIFT_JA.json", str(e.exception))
        else:
            self.assertIn("363", z.las_drift_ja(ROOT))
            self.assertEqual(ja.get("sql_sha256"), hashlib.sha256((ROOT / "supabase/migrations" / MIG_NAMN).read_bytes()).hexdigest())
            if "rollback_sha256" in ja:
                self.assertEqual(ja["rollback_sha256"], hashlib.sha256((ROOT / "supabase/rollback" / MIG_NAMN).read_bytes()).hexdigest())

    def test_reservation_och_agarbeslut(self):
        res = json.loads((ROOT / "docs/zeus/RESERVATIONER.json").read_text(encoding="utf-8"))
        rad = [r for r in res["migrationer"] if r["nummer"] == 363]
        self.assertEqual(len(rad), 1)
        self.assertEqual((rad[0]["agare"], rad[0]["gren"], rad[0]["status"]), ("claude", "claude/zeus-kritisk-planering-363", "reserverad"))
        # Ägarcitatet prövas i tests/privat/test_agarcitat.py mot Carneteg/Zeus-private (Tobias 2026-12-10).


if __name__ == "__main__":
    unittest.main()
