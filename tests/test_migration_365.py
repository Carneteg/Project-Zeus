"""365: rökprovets inlämning binder PR och SHA, och ett tekniskt granskningshinder stoppar ordern med ett ärende.
Statiska prov av migrationen, återställningen, listorna, reservationen och molnets anrop; databasprovet är
tests/db/rokprov_inlamning_365.sh.

Rotorsaken (Codex, ärende #1096 och PR #1104): 273:s kandidatgrind för granskning kräver orderns head_sha, men 249:s
zeus_byggorder_inlamnad(uuid, numeric) sparar bara status och kostnad; head_sha sätts först när försöket loggas, efter
granskningen. Rökprovet stannade därför i granskas utan granskare och slutade på sluttid 23-26/11.

Efter granskningen av 52f1d427 (B1, M3): ett granskningshinder är ett systemfel, inte byggarens. Hindret öppnar 339:s
ärende för den stoppade delen (inget försök med en annan modellfamilj, ingen fråga), molnets försök får signaturen
system_ci (byggarens familj räknas inte som misslyckad) och uppdraget avfärdas ur felkön (ingen incident, ingen utredning).

Efter granskningen av cd3fde4f (M2, M3, L1, L3, L4): de två triggrarna träffar bara en order som hindret har stoppat
(hindrets eget utfall krävs; negativt prov i självtestets del 8 och i databasprovet, med de breddande mutationerna c1
och c2), hindret avfärdar ett uppdrag som redan ligger i felkön (omvänd ordning), felkötriggern har ett felblock som
loggar felet som händelse, och sandlådans ärende hos codex har en signatur per projekt och del.

Efter granskningen av be1c5128 (M1, L1-L5): självtestets fixtur låser exekverare.tillfalliga_fel och exekverare.omforsok
och kräver att uppdraget står i felkön innan något prövas, del 6 räknar bara fixturens frågor, del 8 prövar den
omvända ordningen, och hindret gör delens väntande 339-fråga inaktuell och ett 339-ärende av typen hinder till ett
tekniskt fel, så 339 inte gör sitt betalda försök."""
import hashlib
import json
import re
import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(ROOT / "scripts"))
from scripts import zeus_drift_godkand as z  # noqa: E402
import isolerat_prov as ip  # noqa: E402

NR = "365"
MIG_NAMN = "365_rokprov_inlamning_sha.sql"
MIG = (ROOT / "supabase/migrations" / MIG_NAMN).read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback" / MIG_NAMN).read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/rokprov_inlamning_365.sh").read_text(encoding="utf-8")

# md5 av pg_get_functiondef i en PG16-kedja i driftens ordning (scripts/isolerat_prov.bas_ordning).
KALLOR = {"zeus_byggorder_inlamnad(uuid,numeric)": "c50088dfa5c6fd089043f77869633fc0",
          "zeus_arende_oppna(jsonb)": "edc154d151da430068e777f26ea865f9",
          "zeus_modellanslutning_kandidat(uuid,text,text,text,uuid)": "7709f06b2742c69a8803afca9792adbc",
          "zeus_byggorder_forsok_kostnad(uuid)": "3f085f4869eb7225e8013a135dd036b1",
          "zeus_request_role()": "4d2dcb5228d8caa4dfe88777e03a882f",
          "zeus_stopp_arende_339(uuid,text,text)": "9eeb427302cc39b3a81d453056285799"}
NYA = {"zeus_byggorder_inlamnad(uuid,numeric,integer,text)": "f37084478774a6481c58af242cbe2476",
       "zeus_byggorder_granskningshinder(uuid,text,text)": "4c9fdd52df49b1c17513b9eed79828bb",
       "zeus_granskningshinder_365(uuid)": "248515bf83e1513d371171a6ef8de58e",
       "zeus_forsok_granskningshinder_365()": "9a10e16b6a5a4919d34025c7a8687992",
       "zeus_felko_granskningshinder_365()": "28f249ebee21f2b6ecfeafd40c759760",
       "zeus_selftest_rokprov_inlamning_365()": "a4ff07ceb06ca5fd27be578d02bf9201"}
TRIGGRAR = ["create trigger zeus_forsok_granskningshinder_365 before insert on public.zeus_forsok",
            "create trigger zeus_z_felko_granskningshinder_365 after update on public.agent_tasks"]
# Fraser som scripts/zeus_drift_godkand.py läser som hårda krav på en migration (M2): de får bara stå om det som är i drift.
KRAVFRAS = r"(?i)(\bkräver|\bkörs?\s+(?:direkt\s+)?efter)\s+#?1104"


def kropp(sql, namn):
    start = sql.index("create or replace function public.%s(" % namn)
    return sql[start:sql.index("\nend $$;\n", start) + 9]


def kod(sql):
    return re.sub(r"'[^']*'", "''", re.sub(r"(?m)--.*$", "", sql))


def senaste(namn):
    return [p.name for p in sorted((ROOT / "supabase/migrations").glob("[0-9][0-9][0-9]_*.sql"))
            if re.search(r"(?i)create\s+(or\s+replace\s+)?function\s+(public\.)?%s\s*\(" % namn, p.read_text(encoding="utf-8"))]


def molnet():
    """cloud/projektpr.py på main, eller Codex gren codex/1096-rokprov när den finns lokalt (PR #1104)."""
    for ref in ("origin/codex/1096-rokprov", "origin/codex-1096", "pr/1104"):
        r = subprocess.run(["git", "show", ref + ":cloud/projektpr.py"], cwd=ROOT, capture_output=True, text=True)
        if r.returncode == 0:
            return r.stdout
    return (ROOT / "cloud/projektpr.py").read_text(encoding="utf-8")


class Migration365(unittest.TestCase):
    def test_den_gamla_inlamningen_ar_orord(self):
        # 249 är senaste källan för två-parameterversionen; 365 skapar bara överlagringen.
        defs = [p for p in senaste("zeus_byggorder_inlamnad")]
        self.assertEqual(defs[-1], MIG_NAMN)
        self.assertNotRegex(MIG, r"(?i)create\s+or\s+replace\s+function\s+(public\.)?zeus_byggorder_inlamnad\s*\(\s*p_order\s+uuid\s*,\s*p_kostnad_sek\s+numeric\s*\)")
        self.assertIn("create or replace function public.zeus_byggorder_inlamnad(p_order uuid, p_kostnad_sek numeric, p_pr integer, p_head text)", MIG)
        for p in defs[:-1]:
            self.assertLessEqual(p, "249_kostnad_och_miljofel.sql")
        skapade = re.findall(r"(?im)^create or replace function (?:public\.)?([a-z0-9_]+)\(", MIG)
        self.assertEqual(sorted(skapade), ["zeus_byggorder_granskningshinder", "zeus_byggorder_inlamnad",
                                           "zeus_felko_granskningshinder_365", "zeus_forsok_granskningshinder_365",
                                           "zeus_granskningshinder_365", "zeus_selftest_rokprov_inlamning_365"])
        # Inga tabeller, kolumner, index eller cron; bara 365:s två triggrar, och de enda drop är deras egna "if exists".
        self.assertNotRegex(kod(MIG).lower(), r"\b(create table|alter table|create index|cron\.schedule)")
        self.assertEqual(re.findall(r"(?im)^create trigger .*$", MIG), TRIGGRAR)
        self.assertEqual(re.findall(r"(?im)^drop .*$", MIG),
                         ["drop trigger if exists zeus_forsok_granskningshinder_365 on public.zeus_forsok;",
                          "drop trigger if exists zeus_z_felko_granskningshinder_365 on public.agent_tasks;"])
        self.assertNotRegex(kod(MIG).lower().replace("drop trigger if exists", ""), r"\bdrop\b")
        self.assertNotIn("insert into zeus_installningar", kod(MIG[:MIG.index("create or replace function public.zeus_selftest_rokprov_inlamning_365()")]).lower())

    def test_kallkontroll_fore_och_efter(self):
        forsta = MIG.index("create or replace function")
        self.assertLess(MIG.index("do $kalla365$"), forsta)
        kalla = MIG[MIG.index("do $kalla365$"):MIG.index("end $kalla365$;")]
        efter = MIG[MIG.index("do $efter365$"):]
        for fn, d in KALLOR.items():
            self.assertIn("('public.%s', '%s'" % (fn, d), kalla, fn)
        for fn, d in NYA.items():
            self.assertIn("('public.%s', '%s')" % (fn, d), kalla, fn)
            self.assertIn("('public.%s', '%s'" % (fn, d), efter, fn)
            self.assertIn("('public.%s', '%s')" % (fn, d), ATER, fn)
        self.assertIn("('public.zeus_byggorder_inlamnad(uuid,numeric)', 'c50088dfa5c6fd089043f77869633fc0', '{postgres=X/postgres,service_role=X/postgres}')", efter)
        self.assertIn("if st.alla <> 8 or st.gron <> 8 then", efter)
        self.assertIn("'365 kräver 185, 188, 209, 249, 253, 261, 273, 276, 339 och 343. Ingenting ändrat.'", kalla)

    def test_rattigheterna(self):
        for sig in ("uuid, numeric, integer, text", "uuid, text, text"):
            fn = "zeus_byggorder_inlamnad" if "numeric" in sig else "zeus_byggorder_granskningshinder"
            self.assertIn("revoke all on function public.%s(%s) from public, anon, authenticated;" % (fn, sig), MIG)
            self.assertIn("grant execute on function public.%s(%s) to service_role;" % (fn, sig), MIG)
        for fn in ("zeus_selftest_rokprov_inlamning_365()", "zeus_granskningshinder_365(uuid)",
                   "zeus_forsok_granskningshinder_365()", "zeus_felko_granskningshinder_365()"):
            self.assertIn("revoke all on function public.%s from public, anon, authenticated, service_role;" % fn, MIG)
        self.assertEqual(re.findall(r"(?im)^grant .*$", MIG),
                         ["grant execute on function public.zeus_byggorder_inlamnad(uuid, numeric, integer, text) to service_role;",
                          "grant execute on function public.zeus_byggorder_granskningshinder(uuid, text, text) to service_role;"])
        for namn in ("zeus_byggorder_inlamnad", "zeus_byggorder_granskningshinder"):
            k = kropp(MIG[MIG.index("-- ================================================================ 1."):], namn)
            self.assertIn("security definer set search_path = public", k)
            self.assertIn("if zeus_request_role() not in ('service_role', '') then", k)

    def test_inlamningen(self):
        k = kropp(MIG, "zeus_byggorder_inlamnad")
        # 249:s krav och kostnadsregel ordagrant.
        for rad in ("    raise exception 'zeus_spärr: bara Zeus lämnar in en byggorder';",
                    "  if p_kostnad_sek is null or p_kostnad_sek < 0 then",
                    "    raise exception 'zeus_spärr: kostnaden ska anges';",
                    "         kostnad_sek = greatest(coalesce(kostnad_sek, 0), zeus_byggorder_forsok_kostnad(p_order) + p_kostnad_sek),",
                    "    raise exception 'zeus_spärr: ordern byggs inte';"):
            self.assertIn(rad, k)
        self.assertIn(rad, (ROOT / "supabase/migrations/249_kostnad_och_miljofel.sql").read_text(encoding="utf-8"))
        self.assertIn("  if p_pr is null or p_pr <= 0 then", k)
        self.assertIn("  if p_head is null or p_head !~ '^[0-9a-f]{40}$' then", k)
        self.assertIn("  select * into o from zeus_byggorder where id = p_order for update;", k)
        # PR och SHA i samma sats som övergången.
        self.assertIn("  update zeus_byggorder set status = 'granskas',\n"
                      "         kostnad_sek = greatest(coalesce(kostnad_sek, 0), zeus_byggorder_forsok_kostnad(p_order) + p_kostnad_sek),\n"
                      "         pr_nummer = p_pr, head_sha = p_head,\n"
                      "         uppdaterad_at = now()\n"
                      "   where id = o.id and status = 'byggs';", k)
        self.assertIn("    if o.pr_nummer is not distinct from p_pr and o.head_sha is not distinct from p_head then\n"
                      "      return;  -- samma inlämning igen: ingenting ändras", k)
        self.assertIn("returns void language plpgsql", k)

    def test_hindret(self):
        k = kropp(MIG, "zeus_byggorder_granskningshinder")
        for rad in ("returns jsonb language plpgsql", "  if length(v_motiv) not between 10 and 2000 then",
                    "  if o.status <> 'granskas' then", "  if o.head_sha <> p_head then",
                    "  v_sig := case when o.project_id = zeus_rokprov_projekt()",
                    "then 'granskningshinder365:rokprov:' || o.project_id::text || ':del' || o.del_nr",
                    "else 'granskningshinder365:' || o.id::text || ':' || p_head end;",
                    "  if o.status = 'stoppad' and o.head_sha is not distinct from p_head and zeus_granskningshinder_365(o.id) then",
                    # M3: ett uppdrag som redan ligger i felkön avfärdas av hindret, med triggerns uppdatering och händelse.
                    "     where id = o.task_id and i_felko and status = 'failed';",
                    "values (o.task_id, 'felko_avfarda', jsonb_build_object('aktor', 'zeus', 'orsak', 'granskningshinder', 'via', '365', 'order', o.id));",
                    "    perform set_config('zeus.uppdrag_fn', v_uflagga, true);",
                    "values (o.task_id, 'granskningshinder_365_fel', jsonb_build_object('steg', 'hindret',",
                    "'uppdrag_avfardat', v_avf > 0",
                    # L3 (be1c5128): 339:s två vägar till ett betalt försök stängs utan att 339:s funktioner ändras.
                    "   where bunt = zeus_stopp_bunt_339(o.plan_id, o.del_nr) and status = 'vantar';",
                    "     set status = 'inaktuell', verkstalld_at = now(),",
                    "jsonb_build_object('typ', 'tekniskt_fel', 'typ_fore_365', underlag ->> 'typ', 'granskningshinder_365', v_arende)",
                    # 23fc8cbc, L1 och L2: bara typen hinder, och texten följer med typen.
                    "   where id = v_stopp and kalla = 'stoppad_del' and underlag ->> 'typ' = 'hinder';",
                    "         beskrivning = left(beskrivning || E'\\n' || 'Granskningshinder (365): ordern hämtades igen",
                    "         nasta_atgard = 'Claude: lägg om delen för hand när granskningen fungerar",
                    "'klass', 'arbete', 'kalla', 'granskningshinder', 'signatur', v_sig, 'ansvarig', 'codex',",
                    "update zeus_byggorder set status = 'stoppad', utfall = left('Granskningshinder (365): ' || v_motiv, 2000),",
                    "     set avslut = 'hinder', avslutad_at = now(),",
                    "   where project_id = o.project_id and plan_id = o.plan_id and avslutad_at is null;",
                    "zeus_arende_oppna(jsonb_build_object(", "  if o.head_sha is null then",
                    "  select * into o from zeus_byggorder where id = p_order for update;",
                    "  perform pg_advisory_xact_lock(hashtext('zeus_rokprov'), hashtext(v_projekt::text));",
                    "  v_stopp := zeus_stopp_arende_339(o.id, 'tekniskt_fel',",
                    "  perform set_config('zeus.byggorder_fn', v_flagga, true);"):
            self.assertIn(rad, k)
        # 343:s lås före orderns rad (samma ordning som svepet), och 339:s ärende efter att ordern har stoppats.
        self.assertLess(k.index("pg_advisory_xact_lock(hashtext('zeus_rokprov')"), k.index("for update;"))
        self.assertLess(k.index("update zeus_byggorder set status = 'stoppad'"), k.index("zeus_stopp_arende_339(o.id, 'tekniskt_fel',"))
        # M3: uppdraget avfärdas först när ordern är stoppad och 339:s ärende finns.
        self.assertLess(k.index("zeus_stopp_arende_339(o.id, 'tekniskt_fel',"), k.index("where id = o.task_id and i_felko and status = 'failed';"))
        tk = kropp(MIG, "zeus_felko_granskningshinder_365")
        avf = "set status = 'cancelled', i_felko = false,\n           felko_orsak = left(coalesce(felko_orsak, '') || ' Avfärdad av Zeus: granskningshindret (365) har ett ärende hos '"
        self.assertIn(avf, k)
        self.assertIn(avf, tk)
        self.assertIn("perform pg_advisory_xact_lock(hashtext('zeus_rokprov'), hashtext(v_projekt::text));",
                      (ROOT / "supabase/migrations/343_rokprov_natt.sql").read_text(encoding="utf-8"))
        # Inget underkänt bygge, ingen rättning, ingen ägarfråga.
        for ord_ in ("underkand", "zeus_byggorder_granskad", "insert into zeus_byggorder", "insert into zeus_agarbeslut",
                     "zeus_forsok", "zeus_nasta_atgard", "godkand"):
            self.assertNotIn(ord_, kod(k), ord_)
        # Den enda beröringen av ägarfrågor är att delens väntande 339-fråga blir inaktuell.
        self.assertEqual(kod(k).count("zeus_agarbeslut"), 1)
        self.assertIn("  update zeus_agarbeslut\n     set status = 'inaktuell', verkstalld_at = now(),", k)
        self.assertIn("to_regprocedure('public.zeus_stopp_bunt_339(uuid,integer)') is null then", MIG)
        self.assertEqual(senaste("zeus_stopp_bunt_339")[-1], "339_stopp_aldrig_tyst.sql")

    def test_efter_hindret(self):
        """B1 och M3: 339 gör aldrig sitt betalda försök, byggarens familj räknas inte, och felkön ger ingen utredning."""
        hj = MIG[MIG.index("create or replace function public.zeus_granskningshinder_365(p_order uuid)"):
                 MIG.index("create or replace function public.zeus_forsok_granskningshinder_365()")]
        for rad in ("returns boolean language sql stable security definer set search_path = public",
                    "a.kalla = 'granskningshinder'", "a.signatur in ('granskningshinder365:' || o.id::text || ':' || o.head_sha,",
                    "'granskningshinder365:rokprov:' || o.project_id::text || ':del' || o.del_nr",
                    "where o.id = p_order and o.status = 'stoppad'", "and (o.head_sha is not null",
                    # M2: hindrets eget utfall krävs, så en order som stoppats av annat aldrig träffas.
                    "and o.utfall like 'Granskningshinder (365): %'"):
            self.assertIn(rad, hj)
        tf = kropp(MIG, "zeus_forsok_granskningshinder_365")
        for rad in ("returns trigger language plpgsql security definer set search_path = public",
                    "  if new.order_id is null or coalesce(new.testfall, false) or new.resultat = 'godkand'",
                    "or not zeus_granskningshinder_365(new.order_id) then",
                    "  new.felsignatur_fore := new.felsignatur;", "  new.felsignatur := 'system_ci';"):
            self.assertIn(rad, tf)
        tk = kropp(MIG, "zeus_felko_granskningshinder_365")
        for rad in ("   where o.task_id = new.id and zeus_granskningshinder_365(o.id)", "     set status = 'cancelled', i_felko = false,",
                    "   where id = new.id and i_felko and status = 'failed';", "  perform set_config('zeus.uppdrag_fn', v_flagga, true);",
                    "'felko_avfarda', jsonb_build_object('aktor', 'zeus', 'orsak', 'granskningshinder'",
                    # L3: felblocket loggar felet som händelse och låter molnets uppdatering gå igenom.
                    "  exception when others then\n    v_fel := sqlerrm;", "'granskningshinder_365_fel', jsonb_build_object('steg', 'felkon',",
                    "      raise warning '365: uppdraget % kunde inte avfärdas ur felkön"):
            self.assertIn(rad, tk)
        self.assertTrue(tk.rstrip().endswith("  end;\n  return null;\nend $$;"), tk[-80:])
        # Hindrets utfall skrivs bara av hindret, och 188 och 343 skriver över utfallet när de ändrar orderns status.
        self.assertEqual(MIG.count("utfall = left('Granskningshinder (365): ' || v_motiv, 2000)"), 1)
        m188 = (ROOT / "supabase/migrations/188_moln_projektbygge.sql").read_text(encoding="utf-8")
        self.assertIn("utfall = 'Ägaren avfärdade orderns uppdrag.'", m188)
        self.assertIn("utfall = left('Körningen avbröts: '", m188)
        self.assertIn("create trigger zeus_z_felko_granskningshinder_365 after update on public.agent_tasks\n"
                      "  for each row when (new.i_felko and not coalesce(old.i_felko, false) and new.status = 'failed')\n"
                      "  execute function public.zeus_felko_granskningshinder_365();", MIG)
        self.assertIn("create trigger zeus_forsok_granskningshinder_365 before insert on public.zeus_forsok\n"
                      "  for each row execute function public.zeus_forsok_granskningshinder_365();", MIG)
        # Namnet lägger felkötriggern efter de andra efter-triggrarna och före 356:s, som ska gå sist (356:s självtest).
        self.assertLess("zeus_uppdrag_reservation_avsluta", "zeus_z_felko_granskningshinder_365")
        self.assertLess("zeus_z_felko_granskningshinder_365", "zeus_zz_byggplan_nekad_356")
        self.assertIn("<> 'zeus_zz_byggplan_nekad_356' then",
                      (ROOT / "supabase/migrations/356_plan_omforsok.sql").read_text(encoding="utf-8"))
        self.assertIn("plan_omforsok_356'", PROV)
        # 261 och 339 är orörda och bär det 365 lutar sig mot: system_ci räknas inte mot byggaren, och ett ärende om
        # den stoppade delen som inte är ett tillfälligt hinder gör att 339 varken försöker eller frågar.
        m261 = (ROOT / "supabase/migrations/261_incidenter_utreds.sql").read_text(encoding="utf-8")
        self.assertIn("and not f.testfall and coalesce(f.felsignatur, '') not in ('miljo', 'system_ci')", m261)
        m339 = (ROOT / "supabase/migrations/339_stopp_aldrig_tyst.sql").read_text(encoding="utf-8")
        self.assertIn("or (b.id is null and a.status in ('oppen', 'pagar') and a.underlag ->> 'typ' = 'hinder')) then", m339)
        self.assertIn("return jsonb_build_object('atgard', 'inget', 'orsak', 'redan hanterat', 'fraga', b.id, 'arende', a.id);", m339)
        self.assertIn("p_typ not in ('hinder', 'agarens_ja', 'tekniskt_fel')", m339)
        for namn in ("zeus_stopp_arende_339", "zeus_stopp_hantera_339", "zeus_nasta_atgard_leverantorer", "zeus_forsok_logga"):
            self.assertNotEqual(senaste(namn)[-1], MIG_NAMN, namn)

    def test_molnets_anrop_stammer(self):
        """Parameternamnen är exakt de som molnet skickar i PR #1104, och molnet läser inget svar."""
        py = molnet()
        if "zeus_byggorder_granskningshinder" not in py:
            self.skipTest("molnet på main anropar ännu inte 365 (PR #1104 är inte mergad och grenen finns inte lokalt)")
        self.assertIn("inlamning = {'p_order': order['order_id'], 'p_kostnad_sek': kostnad}", py)
        self.assertIn("inlamning.update({'p_pr': pr, 'p_head': head})", py)
        self.assertIn("db.rpc('zeus_byggorder_inlamnad', inlamning)\n", py)
        self.assertIn("db.rpc('zeus_byggorder_granskningshinder', {\n"
                      "                    'p_order': order['order_id'], 'p_head': head, 'p_motivering': mot})\n", py)
        self.assertIn("(p_order uuid, p_kostnad_sek numeric, p_pr integer, p_head text)", MIG)
        self.assertIn("(p_order uuid, p_head text, p_motivering text)", MIG)
        # Molnets ordning efter hindret: hindret, uppdraget failed, sedan försöket i finally som stoppad (B1).
        self.assertIn("resultat = 'stoppad' if res.get('verifieringsarbete') else ('godkand' if res['ok'] else 'underkand')", py)
        self.assertLess(py.index("db.rpc('zeus_byggorder_granskningshinder'"), py.index("db.avsluta_uppdrag(order['task_id'], code == 0, res['text'])"))
        self.assertLess(py.index("db.avsluta_uppdrag(order['task_id'], code == 0, res['text'])"), py.index("db.rpc('zeus_forsok_logga'"))

    def test_aterstallningen(self):
        self.assertEqual(re.findall(r"(?m)^drop .*$", ATER),
                         ["drop trigger if exists zeus_z_felko_granskningshinder_365 on public.agent_tasks;",
                          "drop trigger if exists zeus_forsok_granskningshinder_365 on public.zeus_forsok;",
                          "drop function if exists public.zeus_selftest_rokprov_inlamning_365();",
                          "drop function if exists public.zeus_felko_granskningshinder_365();",
                          "drop function if exists public.zeus_forsok_granskningshinder_365();",
                          "drop function if exists public.zeus_byggorder_granskningshinder(uuid, text, text);",
                          "drop function if exists public.zeus_granskningshinder_365(uuid);",
                          "drop function if exists public.zeus_byggorder_inlamnad(uuid, numeric, integer, text);"])
        # M2: ordningen mot molnet står i huvudet, utan fraser som driftskriptet läser som krav.
        huvud = ATER[:ATER.index("do $kalla365r$")]
        self.assertIn("ska #1104 därför återställas FÖRST och 365 sedan", huvud)
        self.assertIn("ska 365 vara i\n-- drift innan #1104 mergas", huvud)
        self.assertNotRegex(ATER, KRAVFRAS)
        self.assertEqual(z.forutsattningar(NR, ATER, {}), [])
        self.assertLess(ATER.index("do $kalla365r$"), ATER.index("drop function"))
        self.assertIn("do $efter365r$", ATER)
        k = kod(ATER).lower()
        for ord_ in ("delete from", "truncate", "insert into", "update ", "drop table", "create or replace"):
            self.assertNotIn(ord_, k, ord_)
        self.assertNotRegex(ATER, r"drop function if exists public\.zeus_byggorder_inlamnad\(uuid, numeric\);")
        for fn, d in NYA.items():
            self.assertRegex(ATER, r"(?m)^--   %s\s+%s -> finns inte$" % (re.escape(fn), d))

    def test_sjalvtestet(self):
        st = kropp(MIG, "zeus_selftest_rokprov_inlamning_365")
        self.assertEqual(len(re.findall(r"^    '[0-9]\. ", st, re.M)), 8)
        self.assertIn("raise exception 'zeus_selftest_365';", st)
        for t in ("zeus_modellanslutning_kandidat(ws, gl, gm, 'granska', tk)", "perform zeus_byggorder_inlamnad(o1, 1.5);",
                  "perform zeus_stopp_svep_339();", "r := zeus_rokprov_svep(t_in);", "zeus_rokprov_starta(t_in)",
                  "perform set_config('zeus.rokprov_prov_projekt', pid::text, true);",
                  "e.event_type = 'byggorder_aterkoppling'", "x.foregaende = o1",
                  "zeus_byggorder_granskad(o1, true,", "'mergad', 'klar'",
                  # L1 och B1/M3: ingen inlämnad SHA, en annan plans natt, flaggorna, molnets försök och felkön.
                  "'zeus_spärr: ordern har ingen inlämnad SHA (365)'", "'en annan plans öppna natt avslutades av hindret'",
                  "'inlämningen lämnade flaggan zeus.byggorder_fn satt'", "'hindret lämnade flaggan zeus.byggorder_fn satt'",
                  "perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'stoppad', 'leverantor', bl, 'modell', bm, 'fel', mot,",
                  "is distinct from ('stoppad', bl, bm, 'system_ci', 'ovrigt')", "r := zeus_stopp_hantera_339(o1);",
                  "r ->> 'orsak' is distinct from 'redan hanterat'", "e.data ->> 'orsak' = 'granskningshinder'",
                  "cardinality(zeus_nasta_atgard_leverantorer(o1)) <> 0", "x.underlag ->> 'typ' = 'tekniskt_fel'",
                  # M2, del 8: ett äkta fel utan hinder, en order stoppad av annat, och samma order efter ett hinder.
                  "    '8. negativt prov och omvänd ordning: ", "'ett äkta fel utan hinder avfärdades ur felkön av 365'",
                  "'en order som stoppats utan hinder räknas som stoppad av hindret: '",
                  "update zeus_byggorder set status = 'planerad', task_id = null, uppdaterad_at = now() where id = o1;",
                  "t2 := zeus_byggorder_uppdrag(o1);", "'det äkta felet efter ett löst hinder avfärdades ur felkön av 365'",
                  "'samma order, stoppad av annat efter ett löst hinder, räknas som stoppad av hindret: '",
                  "for j in 2 .. 8 loop", "for j in 1 .. 8 loop",
                  # be1c5128, M1: inställningarna 042 avgör felkön med är låsta, och felkön kontrolleras positivt.
                  "update zeus_installningar set varde = '1' where nyckel = 'exekverare.omforsok';",
                  "update zeus_installningar set varde = to_jsonb('timeout|tillfällig|\\m503\\M'::text) where nyckel = 'exekverare.tillfalliga_fel';",
                  "'fixturen: det äkta felet gick inte till felkön: '", "'fixturen: det äkta felet efter ett löst hinder gick inte till felkön: '",
                  # L1: bara fixturens frågor. L2: omvänd ordning. L4: ett godkänt försök märks inte om.
                  "n := (select count(*) from zeus_agarbeslut b where b.project_id = pid);",
                  "elsif (select count(*) from zeus_agarbeslut b where b.project_id = pid) <> n",
                  "'omvänd ordning: hindret avfärdade inte uppdraget som redan låg i felkön: '",
                  "(r ->> 'uppdrag_avfardat')::boolean is not true", "'ett godkänt försök märktes om: '",
                  # 23fc8cbc, L3: ett utfall som bara börjar som hindrets räknas inte.
                  "utfall = 'Granskningshinder lämnat utan åtgärd; ägaren avfärdade orderns uppdrag.',"):
            self.assertIn(t, st)
        self.assertNotIn("net.", st)
        self.assertNotIn("vault", st)
        self.assertNotIn("c0a80343-7f3b-4d2e-9b1a-343000000001", st)  # aldrig den riktiga sandlådan
        # Inget globalt antal ägarfrågor (L1), och samma lås som 332:s självtest.
        self.assertNotIn("(select count(*) from zeus_agarbeslut)", st)
        m332 = (ROOT / "supabase/migrations/332_kort_startunderlag.sql").read_text(encoding="utf-8")
        self.assertIn("update zeus_installningar set varde = to_jsonb('timeout|tillfällig|\\m503\\M'::text) where nyckel = 'exekverare.tillfalliga_fel';", m332)
        self.assertEqual(sorted(set(re.findall(r"where nyckel (?:= |in \()('[a-z_.]+'(?:, '[a-z_.]+')*)", st))),
                         ["'boardos.platser_max', 'boardos.platser_fran_start'", "'budget.manadstak_totalt_sek'",
                          "'bygge.order_budget_min_liten_sek'", "'exekverare.omforsok'", "'exekverare.tillfalliga_fel'",
                          "'nodstopp'", "'projekt.github_org'", "'rokprov.mal_steg'", "'rokprov.pa'", "'rokprov.tak_sek_per_natt'"])

    def test_huvudet_kraver_bara_det_som_ar_i_drift(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        for text in (MIG, ATER, status["driftordning"][NR]):
            krav = z.forutsattningar(NR, text, status)
            for nr in krav:
                self.assertIn(nr, status["i_drift"], nr)
        self.assertEqual(z.forutsattningar(NR, MIG, status),
                         ["185", "188", "209", "249", "253", "261", "273", "276", "339", "343"])
        self.assertEqual(z.transaktionskontroll(MIG), [])
        self.assertEqual(z.transaktionskontroll(ATER), [])
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_rokprov_inlamning_365"])
        self.assertFalse(MIG.startswith("-- körs efter:"))
        # M2: ordningen mot #1104 står i klartext, men aldrig som ett krav driftskriptet kan läsa.
        self.assertIn("365 ska därför vara i drift INNAN #1104 mergas", MIG)
        self.assertEqual(z.forutsattningar(NR, "", status), ["185", "188", "209", "249", "253", "261", "273", "276", "339", "343"])
        for text in (MIG, ATER, status["driftordning"][NR]):
            self.assertNotRegex(text, KRAVFRAS)

    def test_ordningen_och_listorna(self):
        u = ip.SELFTEST_UPPSKJUTNA
        i = u.index(MIG_NAMN)
        self.assertTrue(all(x[:3] < NR for x in u[:i]), u)
        self.assertTrue(all(x[:3] > NR for x in u[i + 1:]), u)
        self.assertIn('if [ "$(basename "$f")" = "365_rokprov_inlamning_sha.sql" ]; then m365="$f"; continue; fi', KEDJA)
        self.assertIn('elif ! sh "$DIR/rokprov_inlamning_365.sh" "$DB"; then echo "prov 365 misslyckades" >&2; fail=1; fi', KEDJA)
        self.assertTrue(KEDJA.endswith("\nexit $fail\n"))
        for f in ("legacy_pass_probe.py", "real_suite_probe.py"):
            t = (ROOT / "docs/reviews/nightly-isolation-2026-11-15" / f).read_text(encoding="utf-8")
            listor = re.findall(r"[({]276, ?279,[0-9, ]*[)}]", t)
            self.assertTrue(listor, f)
            for lista in listor:
                nr = re.findall(r"\d{3}", lista)
                self.assertEqual([n for n in nr if n <= NR][-1], NR, (f, lista))
        self.assertIn("if number == 365:", (ROOT / "docs/reviews/nightly-isolation-2026-11-15/legacy_pass_probe.py").read_text(encoding="utf-8"))
        bas = [f for f in ip.bas_ordning(str(ROOT), 366) if f]
        self.assertLess(bas.index("supabase/migrations/343_rokprov_natt.sql"), bas.index("supabase/migrations/" + MIG_NAMN))
        bas365 = [f for f in ip.bas_ordning(str(ROOT), 365) if f]
        for f in ("343_rokprov_natt.sql", "339_stopp_aldrig_tyst.sql", "273_modellanslutning_aterprov.sql"):
            self.assertIn("supabase/migrations/" + f, bas365)
        self.assertNotIn("supabase/migrations/" + MIG_NAMN, bas365)

    def test_status_reservation_och_driftordning(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        # Numret står i exakt en av listorna (tål att det senare flyttas till i_drift).
        self.assertEqual([NR in status["ej_i_drift"], NR in status["i_drift"]].count(True), 1)
        text = status["driftordning"][NR]
        sql_sha = hashlib.sha256((ROOT / "supabase/migrations" / MIG_NAMN).read_bytes()).hexdigest()
        ater_sha = hashlib.sha256((ROOT / "supabase/rollback" / MIG_NAMN).read_bytes()).hexdigest()
        for ord_ in ("Kräver 185, 188, 209, 249, 253, 261, 273, 276, 339 och 343", "tests/db/rokprov_inlamning_365.sh",
                     "supabase/rollback/365_rokprov_inlamning_sha.sql", "zeus_selftest_rokprov_inlamning_365 8/8",
                     "Kontroll före drift-ja", "Väntat efter drift", "#1104", sql_sha, ater_sha,
                     "365 ska vara i drift INNAN #1104 mergas", "ska #1104 återställas först",
                     "inget betalt försök", "stoppad_del", "system_ci", "avfärdas ur felkön",
                     # Granskningen av cd3fde4f: det som är rättat och det som bara är dokumenterat (L2, L5, L6).
                     "granskningshinder365:rokprov:<projekt>:del<nr>", "granskningshinder_365_fel", "omvänd ordning",
                     "Negativt prov", "zeus_byggorder_trappsteg_aktuell", "Prestanda", "zeus_stopp_hantera_339 visas inte",
                     "runtime_fel", "ger 8 och 8",
                     # Granskningen av be1c5128.
                     "exekverare.tillfalliga_fel och exekverare.omforsok", "stopp339:<plan>:<del>", "typ_fore_365",
                     "as bunt339", "alla 158 inställningar", "Mutationer som inte fångas",
                     # Granskningen av 23fc8cbc: L4 (återställningen lämnar raderna) och M1 (främmande rader orörda).
                     "De ändras inte tillbaka", "ärenden av typen agarens_ja eller tekniskt_fel rörs inte",
                     "alla tre raderna är oförändrade",
                     "pg_get_userbyid(p.proowner) as agare, p.prosecdef", "zeus_selftest_rokprov_inlamning_365'",
                     "to_regprocedure('public.zeus_stopp_svep_339()') is not null as svep339", "as avslut_check",
                     "tgname in ('zeus_forsok_granskningshinder_365', 'zeus_z_felko_granskningshinder_365')"):
            self.assertIn(ord_, text)
        for d in list(KALLOR.values()) + list(NYA.values()):
            self.assertIn(d, text)
        ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))["migrationer"]
        if NR in ja:
            self.assertEqual(ja[NR]["sql_sha256"], sql_sha)
            self.assertEqual(ja[NR]["rollback_sha256"], ater_sha)
        else:
            self.assertNotIn(NR, status["i_drift"])
        res = json.loads((ROOT / "docs/zeus/RESERVATIONER.json").read_text(encoding="utf-8"))
        rad = [m for m in res["migrationer"] if m["nummer"] == int(NR)]
        self.assertEqual(len(rad), 1)
        self.assertEqual((rad[0]["agare"], rad[0]["gren"]), ("claude", "claude/rokprov-inlamning-sha"))
        self.assertIn(rad[0]["status"], ("reserverad", "oppen", "mergad", "i_drift"))

    def test_dbprovet(self):
        self.assertEqual(len(re.findall(r"^stopp ", PROV, re.M)), 13)
        self.assertGreaterEqual(len(re.findall(r"^mutera ", PROV, re.M)), 54)
        # M2: de breddande mutationerna c1 och c2 står i listan, mot det negativa provet och mot självtestets del 8.
        for t in ('C1A="where o.task_id = new.id and zeus_granskningshinder_365(o.id) order by"', 'C1B="where o.task_id = new.id order by"',
                  'C2A="       and (o.head_sha is not null"', 'C2B="       and (true or o.head_sha is not null"',
                  'mutera "$TK" "$C1A" "$C1B" neg \'c1: ', 'mutera "$TK" "$C1A" "$C1B" 8 \'c1: ',
                  'mutera "$HJ" "$C2A" "$C2B" neg \'c2: ', 'mutera "$HJ" "$C2A" "$C2B" 8 \'c2: ',
                  'mutera "$HJ" "$UTFALL" "" neg ', "NEG=5", "'neg felko '", "'neg stoppad '", "'neg omlagd '", "'neg omlagd_stoppad '",
                  "select zeus_felko_atgard(t, 'avfarda') is null from n where namn = 'N';",
                  "'fel:blockerad:- stoppad:ovrigt:-'", "'stoppad:system_ci:ovrigt fel:blockerad:- stoppad:ovrigt:-'",
                  # M3: den omvända ordningen i ett vanligt projekt, med mutation.
                  'ut=$(vanligt "${DB}_v" "" true)', "'K:failed:true:granskas V:failed:true:granskas'",
                  """mutera "$GH" "     where id = o.task_id and i_felko and status = 'failed';" "     where false;" omvand """,
                  # L3 och L4.
                  "'vanligt felkon FEL K:failed:true V:failed:true'", "'vanligt felhandelse FEL 2 fel i avfärdandet: felkon: prov365: fel i avfärdandet'",
                  "'hinder natt2 '", "is distinct from '1:1:2'",
                  # be1c5128: M1-varianterna, g3 i självtestet, delen som 339 redan har tagit upp, och g6.
                  "for v in 'timeout|verifierad' 'timeout|går inte'; do", "KVAR=5",
                  # 23fc8cbc, M1: främmande rader och en besvarad fråga är orörda; e1, e2 och e5 står i listan.
                  "'kvar orort '", "create temp table frammande as select * from p where namn = 'X';",
                  "when (select rad from efter_orort) is distinct from (select rad from fore_orort) then",
                  """mutera "$GH" "   where id = v_stopp and kalla = 'stoppad_del' and underlag ->> 'typ' = 'hinder';" "   where kalla = 'stoppad_del' and underlag ->> 'typ' = 'hinder';" kvar 'e1: """,
                  """mutera "$GH" "   where bunt = zeus_stopp_bunt_339(o.plan_id, o.del_nr) and status = 'vantar';" "   where bunt = zeus_stopp_bunt_339(o.plan_id, o.del_nr);" kvar 'e2: """,
                  """mutera "$HJ" "and o.utfall like 'Granskningshinder (365): %'" "and o.utfall like 'Granskningshinder%'" 8 'e5: """, "'kvar betalt '", "'FEL 339 gjorde sitt försök'",
                  """mutera "$GH" "     where id = o.task_id and i_felko and status = 'failed';" "     where false;" 8 'g3: """,
                  """mutera "$GH" "   where bunt = zeus_stopp_bunt_339(o.plan_id, o.del_nr) and status = 'vantar';" "   where false;" kvar """,
                  """mutera "$TF" " or new.resultat = 'godkand'" "" 6 'g6: """):
            self.assertIn(t, PROV)
        self.assertGreaterEqual(len(re.findall(r"^mutera .* (repro|hinder) '", PROV, re.M)), 4)
        self.assertGreaterEqual(len(re.findall(r"^mutera .* vanligt '", PROV, re.M)), 5)
        # Fixturen är trogen molnet i PR #1104 (B1): uppdraget failed före försöket, och försöket bär byggarens
        # leverantör och modell. Provet i de vanliga projekten visar det betalda försöket när rättningen är avslagen.
        for t in ("'leverantor', 'openai', 'modell', 'gpt-6.1-sol',", "'leverantor', 'anthropic', 'modell', 'claude-sonnet-5-5',",
                  "VANLIGT=9", "select zeus_stoppvakt() is null;", "select zeus_testhjalp_projekt_nycklar() is null;",
                  "'vanligt betalt FEL en ny order: '", "'V del 1 försök 1 planerad'", "zeus_rokprov_projekt() in (select id from p)",
                  "alter table zeus_forsok disable trigger zeus_forsok_granskningshinder_365",
                  "'openai:gpt-6.1-sol:system_ci:ovrigt'", "e.data ->> 'orsak' = 'granskningshinder'"):
            self.assertIn(t, PROV)
        for namn in ("hinder", "vanligt"):
            k = PROV[PROV.index("\n%s() {" % namn):]
            k = k[:k.index("\nSQL\n}")]
            self.assertLess(k.index("zeus_byggorder_granskningshinder("), k.index("update agent_tasks set status = 'failed'"), namn)
            self.assertLess(k.index("update agent_tasks set status = 'failed'"), k.index("zeus_forsok_logga("), namn)
        for t in ("KALLOR_K='%s'" % " ".join(KALLOR.values()), "NYA_K='%s'" % " ".join(NYA.values()),
                  "echo 'prov 365: ok'", '$Q -1 -d "$DB" -f "$A365"', 'test "$t" = " 8/8 8/8"', "REPRO=6", "HINDER=9",
                  "ip.bas_ordning('.', 365)", 'r=$(monster "$DB"); test "$r" = 11111111',
                  "zeus_selftest_rokprov_inlamning_365' and r.status = 'passed' and r.ok = 8 and r.totalt = 8",
                  "'pr:sluttid'", "'mergad:klar'", "felko_avfarda"):
            self.assertIn(t, PROV)


if __name__ == "__main__":
    unittest.main()
