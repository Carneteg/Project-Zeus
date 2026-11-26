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
        "zeus_selftest_kontrollprov_335": "f2360777e7e864c24a3df4f3a4d88d5c"}
EFTER = {"zeus_byggplan_planeringsmal": "c6cdb782b7b3cb1fb257071a4a6baeed",
         "zeus_byggdel_omplaneringsmal": "66d9e416aeffb3d9370e845ea5a758dd",
         "zeus_utredning_mal": "748baafb8ea642d2a008f256e86d9b3b",
         "zeus_utredning_valj_modell": "72cf3a6a6bf917c8dc274ca19e49615b",
         "zeus_byggplan_kalla_327": "293098611e9dcbee8b59138dc074cb4c",
         "zeus_selftest_byggplan_repo_327": "460d0528e408f8035ca11a79e97c56d9",
         "zeus_selftest_kallrepo_import_330": "a0e7c42dc732af613e8e132200460e73",
         "zeus_selftest_utredning_markering_340": "90be1717b4c4b778ddc99cdbfea26071",
         "zeus_selftest_kontrollprov_335": "93431a327e039e5f7fdf04781a5a7e76"}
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
    "zeus_selftest_kontrollprov_335": [],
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
        self.assertIn("('kritisk.kr_per_dygn', '15', '15', 'heltal', 0, 100, null, 'kr',", MIG)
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
        self.assertIn("const orsak = research ? null : budgetSkip(fel, route);\n        if (orsak) { await skip(route, steg, orsak); continue; }", index)
        self.assertIn("[...toppRoutes.map(x => ({...x, topp:true})), ...routes.filter(x =>", index)
        self.assertIn("const base = { workspace_id: wsId, task_id: r.task_id ?? null, klass: r.klass, kritisk: r.kritisk ?? false, topp,", index)

    def test_transaktion_och_sjalvtester(self):
        self.assertEqual(z.transaktionskontroll(MIG), [])
        self.assertEqual(z.transaktionskontroll(ATER), [])
        self.assertIn(ST, z.sjalvtester(MIG))
        self.assertIn("353", z.forutsattningar("363", MIG, STATUS))

    def test_vaxeln_och_molnet_rors_inte(self):
        ut = subprocess.run(["git", "diff", "--name-only", "49233446", "--", "supabase/functions", "cloud", "cloud_runtime.py"],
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
        self.assertIn("363", STATUS["ej_i_drift"])
        self.assertNotIn("363", STATUS["i_drift"])
        text = STATUS["driftordning"]["363"]
        self.assertTrue(text.startswith("Kräver 353"), text[:40])
        for f in ("supabase/migrations/" + MIG_NAMN, "supabase/rollback/" + MIG_NAMN):
            self.assertIn(hashlib.sha256((ROOT / f).read_bytes()).hexdigest(), text)
        self.assertIn("Växelns kod ändras inte", text)
        for t in ("Körs efter 353, 356 och 358", "zeus_vaxel_zzz_kritisk_tak_363", "16/16",
                  # B2, L4 och standardvärdena (granskningen av 87a9f9c7).
                  "pg_try_advisory_xact_lock(hashtext('zeus_kritisk_utredning_363'))", "L4 i granskningen av 87a9f9c7",
                  "Utredningar får Opus först när kritisk.kr_per_dygn är minst lika stort som utredning.tak_sek"):
            self.assertIn(t, text)

    def test_inget_drift_ja(self):
        self.assertNotIn("363", z.las_drift_ja(ROOT))
        with self.assertRaises(z.Stopp) as e:
            z.forbered(["363"], rot=ROOT)
        self.assertIn("363 står inte i supabase/migrations/DRIFT_JA.json", str(e.exception))

    def test_reservation_och_agarbeslut(self):
        res = json.loads((ROOT / "docs/zeus/RESERVATIONER.json").read_text(encoding="utf-8"))
        rad = [r for r in res["migrationer"] if r["nummer"] == 363]
        self.assertEqual(len(rad), 1)
        self.assertEqual((rad[0]["agare"], rad[0]["gren"], rad[0]["status"]), ("claude", "claude/zeus-kritisk-planering-363", "reserverad"))
        agar = (ROOT / "docs/zeus/AGARBESLUT.md").read_text(encoding="utf-8")
        self.assertIn('| 19:45 | "ja enig, kör på detta men glöm inte det andra du skall göra" |', agar)
        for t in ('punkt 1 "starkaste modellen planerar"', 'punkt 2 "arbetsfördelare"', 'punkt 4 "mått på självständighet"',
                  'punkt 5 "framförhållning"'):
            self.assertIn(t, agar)


if __name__ == "__main__":
    unittest.main()
