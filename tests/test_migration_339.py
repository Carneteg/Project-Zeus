"""339: en stoppad del stoppar aldrig ett projekt tyst. Statiska prov av migrationen, återställningen och listorna;
databasprovet är tests/db/stopp_339.sh (i tests/db/selftest.sh)."""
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

MIG_FIL = ROOT / "supabase/migrations/339_stopp_aldrig_tyst.sql"
ATER_FIL = ROOT / "supabase/rollback/339_stopp_aldrig_tyst.sql"
MIG = MIG_FIL.read_text(encoding="utf-8")
ATER = ATER_FIL.read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/stopp_339.sh").read_text(encoding="utf-8")
EFTER = (ROOT / "tests/db/stopp_339_efter.sql").read_text(encoding="utf-8")

# Driftens källor (SELECT i drift 2026-11-19, lika med PG16-kedjan) och 339:s.
DRIFT = {"zeus_byggorder_nasta": "7515edd3621ddfbecab5c218d2c0e7ec", "zeus_moln_nasta_bygge": "3a182e8f62c6790454a9a3238fd73af0",
         "zeus_projektens_lage": "1f5cc10b960f534e6ca22f30b9219198", "zeus_stoppvakt": "12abfdcaac3cadaf3f31cd8f391d0b14"}
NY = {"zeus_byggorder_nasta": "81a0b1011269741272647e47a916481b", "zeus_moln_nasta_bygge": "8c84f95fa90d6a5b9e962466565100f7",
      "zeus_projektens_lage": "89ac6e4d2c67a6ce147d6ee48f5a73e1", "zeus_stoppvakt": "b5c6150bc7c662fe73ad89473dfcf60c"}
NYA_FUNKTIONER = ["zeus_byggplan_beroenden_angivna_339(jsonb)", "zeus_stopp_bunt_339(uuid, int)", "zeus_projekt_ror_sig_339(uuid)",
                  "zeus_stopp_forsok_hinder_339(uuid)", "zeus_stopp_forsok_339(uuid)", "zeus_stopp_ja_hinder_339(uuid)",
                  "zeus_stopp_agarsvar_339(uuid)", "zeus_stopp_arende_339(uuid, text, text)",
                  "zeus_stopp_nasta_steg_inaktuell_339(uuid)", "zeus_stopp_fraga_339(uuid, text)",
                  "zeus_stopp_hantera_339(uuid, boolean)", "zeus_stopp_svep_339()", "zeus_stopp_svar_339()",
                  "zeus_stillastaende_339(numeric)", "zeus_selftest_stopp_339()"]


def utan_kommentarer(text):
    return re.sub(r"(?m)^\s*--.*$", "", text)


class Migration339(unittest.TestCase):
    def test_sjalvtestet_hittas(self):
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_stopp_339"])

    def test_kallkontroll_fore_allt(self):
        for namn, md5 in DRIFT.items():
            self.assertIn("'%s'" % md5, MIG, namn)
            self.assertIn("'%s'" % md5, ATER, namn)
            self.assertIn("'%s'" % NY[namn], MIG, namn)
            self.assertIn("'%s'" % NY[namn], ATER, namn)
        forsta_andring = min(MIG.index("create or replace function"), MIG.index("do $andra339$"))
        self.assertLess(MIG.index("do $kalla339$"), forsta_andring)
        self.assertGreater(MIG.index("do $efter339$"), MIG.index("create or replace function public.zeus_selftest_stopp_339()"))
        # Ägare, ACL, säkerhet, volatilitet och search_path prövas efter varje ersättning.
        self.assertIn("p.proowner <> v_agare or coalesce(p.proacl::text, '') <> v_acl or p.prosecdef <> v_sec", MIG)
        self.assertIn("p.proowner <> v_agare or coalesce(p.proacl::text, '') <> v_acl or p.prosecdef <> v_sec", ATER)

    def test_inga_nya_rattigheter(self):
        kod = utan_kommentarer(MIG)
        self.assertNotRegex(kod, r"(?i)\bgrant\b")
        for f in NYA_FUNKTIONER:
            self.assertIn("revoke all on function public.%s from public, anon, authenticated, service_role;" % f, MIG, f)
        self.assertNotRegex(kod, r"(?i)\b(create|alter|drop)\s+table\b")
        self.assertNotRegex(kod, r"(?i)\b(delete\s+from|truncate)\b")
        # Det enda nya schemaobjektet utöver funktionerna och triggern: det unika indexet på bunten (granskningen L2).
        self.assertEqual(re.findall(r"(?i)create\s+(?:unique\s+)?index[^;]*;", kod),
                         ["create unique index if not exists zeus_agarbeslut_stopp339_en_fraga on public.zeus_agarbeslut (bunt)\n"
                          "  where bunt like 'stopp339:%' and status <> 'inaktuell';"])
        self.assertNotRegex(kod, r"(?i)insert into (public\.)?zeus_installningar")
        self.assertNotRegex(kod, r"(?i)cron\.schedule")

    def test_mekanismen(self):
        # 1. Annan familj via 251:s utredningsorder; 279:s modellval prövar klassen; ägarens modellval gäller.
        self.assertIn("zeus_nasta_atgard_utredningsorder(o.id, null, 'order',", MIG)
        self.assertIn("zeus_nasta_atgard_leverantorer(o.id)", MIG)
        self.assertIn("zeus_modell_valbar(o.klass, f.provider, f.model)", MIG)
        self.assertIn("v_agar := zeus_byggorder_agarval(o.id);", MIG)
        self.assertIn("zeus_installning('bygge.order_max_sek')", MIG)
        self.assertIn("zeus_installning('bygge.utredning_max')", MIG)
        self.assertIn("e.event_type = 'stopp339_forsok'", MIG)
        # B1: 251:s räkning mot bygge.utredning_max.
        self.assertIn("v_antal := zeus_nasta_atgard_antal(o.id);", MIG)
        self.assertIn("if v_antal >= v_utr then", MIG)
        # B2: ägarens svar på Byggorder stoppad (också utan project_id) och stoppvaktens fråga om delens uppdrag.
        self.assertIn("or (g.project_id is null and g.forklaring like 'Del ' || o.del_nr || ' underkändes %'))", MIG)
        self.assertIn("and (b.status = 'vantar' or (b.svar is not null and b.skapad_at >= o.created_at))", MIG)
        # M2/M3: två alternativ, ja och nej; ett ja som inte kan verkställas blir ett ärende hos Claude.
        self.assertIn("'alternativ', jsonb_build_array('Ja: Zeus föreslår en ny plan där delen delas upp eller tas bort',\n"
                      "                                    'Nej: delen står kvar stoppad; att hoppa över delen eller stoppa planen gör du i Styrning'),", MIG)
        self.assertIn("if zeus_byggplan_repo_orsak(p_projekt) = 'zeus_egen_cell' then", MIG)
        self.assertIn("if not zeus_startklar_332(p_projekt) then", MIG)
        self.assertIn("'klass', 'arbete', 'kalla', 'stoppad_del', 'signatur', v_sig, 'ansvarig', 'claude',", MIG)
        # L1/L2: lås i svepet och hindret inne i felhanteringen per rad.
        self.assertIn("perform pg_advisory_xact_lock(339339);", MIG)
        self.assertNotIn("order by (zeus_stopp_forsok_hinder_339(", MIG)
        # L3: stoppvaktens väntande fråga om nästa steg blir inaktuell, och del c) frågar inte när ett ärende är öppet.
        self.assertIn("and b.rubrik like 'Projektet har inget nästa steg:%'", MIG)
        self.assertIn("and not exists (select 1 from zeus_arende a where a.project_id = bp.id and a.kalla = 'stoppad_del'", MIG)
        # 2. Frågan: v2, bunt per plan och del, tre alternativ, rekommendation, vad som fortsätter; svaret bara från ägaren.
        self.assertIn("return zeus_agarbeslut_skapa_v2(jsonb_build_object(", MIG)
        self.assertIn("select 'stopp339:' || p_plan::text || ':' || p_del::text", MIG)
        self.assertIn("'Under tiden: ", MIG)
        self.assertIn("and new.svar is not null)", MIG)
        # 3. Oberoende delar: bara när varje del har beror_pa.
        self.assertIn("jsonb_typeof(d -> 'beror_pa') is distinct from 'array'", MIG)
        # 4. Stillastående: ärende hos ägaren, klass info (utreds inte av en modell), 6 timmar i stoppvakten.
        self.assertIn("'klass', 'info', 'kalla', 'stillastaende_vakt'", MIG)
        self.assertIn("'ansvarig', 'agaren'", MIG)
        self.assertIn("perform zeus_stillastaende_339(6);", MIG)
        self.assertIn("perform zeus_stopp_svep_339();", MIG)

    def test_aterstallningen(self):
        for f in NYA_FUNKTIONER:
            self.assertIn("drop function if exists public.%s;" % f.replace(", ", ", "), ATER, f)
        self.assertIn("drop trigger if exists zeus_stopp_svar_339 on public.zeus_agarbeslut;", ATER)
        self.assertIn("drop index if exists public.zeus_agarbeslut_stopp339_en_fraga;", ATER)
        self.assertNotRegex(utan_kommentarer(ATER), r"(?i)\b(delete from|truncate|drop table)\b")
        self.assertIn("Körs med psql -1", ATER)
        # Ersättningarna baklänges: varje 339-text i migrationen finns i återställningen.
        for ny in re.findall(r"\$n\$(.*?)\$n\$", MIG, re.S):
            self.assertIn(ny, ATER)
        for gammal in re.findall(r"\$g\$(.*?)\$g\$", MIG, re.S):
            self.assertIn(gammal, ATER)

    def test_provet_och_kedjan(self):
        self.assertIn('if [ "$(basename "$f")" = "339_stopp_aldrig_tyst.sql" ]; then m339="$f"; continue; fi', KEDJA)
        self.assertIn('elif ! sh "$DIR/stopp_339.sh" "$DB" "$m303" "$m319" "$m325" "$m326" "$m328" "$m333"; then', KEDJA)
        self.assertGreaterEqual(PROV.count("\nmutera "), 30)
        for g in range(1, 11):  # granskarens G1-G10
            self.assertIn("'G%d " % g, PROV)
        self.assertIn("rr=$(roda \"${d}r\")", PROV)
        self.assertIn("lasprov", PROV)
        for steg in ("stopp_339_fixtur.sql", "stopp_339_fore.sql", "stopp_339_efter.sql", "$Q -1 -d \"$DB\" -f \"$A339\""):
            self.assertIn(steg, PROV)
        self.assertIn("ägarens nej verkställt", EFTER)
        self.assertFalse(MIG.startswith("-- körs efter:"))

    def test_uppskjuten_efter_333(self):
        u = ip.SELFTEST_UPPSKJUTNA
        self.assertIn("339_stopp_aldrig_tyst.sql", u)
        self.assertLess(u.index("333_l_stadning.sql"), u.index("339_stopp_aldrig_tyst.sql"))
        self.assertLess(u.index("332_kort_startunderlag.sql"), u.index("339_stopp_aldrig_tyst.sql"))
        bas = [f for f in ip.bas_ordning(str(ROOT), 339, "339_stopp_aldrig_tyst.sql") if f]
        for nr in ("332_kort_startunderlag", "333_l_stadning", "280_providerparallelitet"):
            self.assertIn("supabase/migrations/%s.sql" % nr, bas)
        self.assertNotIn("supabase/migrations/339_stopp_aldrig_tyst.sql", bas)
        for f in ("legacy_pass_probe.py", "real_suite_probe.py"):
            t = (ROOT / "docs/reviews/nightly-isolation-2026-11-15" / f).read_text(encoding="utf-8")
            # 335 och 338 (mergade före 339) står mellan 333 och 339.
            self.assertRegex(t, r"333(?:, ?33[4-8])*, ?339(?:, ?337)?(?:, ?3[4-9][0-9])*[)}]", f)

    def test_status_och_reservationen(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        self.assertNotEqual("339" in status["ej_i_drift"], "339" in status["i_drift"])
        self.assertEqual(sorted(z.forutsattningar("339", MIG, status)),
                         ["229", "251", "253", "270", "279", "306", "313", "327", "332", "333"])
        for nr in z.forutsattningar("339", MIG, status):
            self.assertIn(nr, status["i_drift"], nr)
        r = json.loads((ROOT / "docs/zeus/RESERVATIONER.json").read_text(encoding="utf-8"))
        rad = next(m for m in r["migrationer"] if m["nummer"] == 339)
        self.assertEqual((rad["agare"], rad["gren"]), ("claude", "claude/uppfoljning-339"))
        if "339" in status["i_drift"]:
            self.assertEqual(rad["status"], "i_drift")
        else:
            self.assertIn(rad["status"], ("reserverad", "oppen", "mergad"))
        ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))["migrationer"]
        if "339" in ja:  # drift-ja kommer senare, bundet till filens sha256
            import hashlib
            self.assertEqual(ja["339"]["sql_sha256"], hashlib.sha256(MIG_FIL.read_bytes()).hexdigest())


if __name__ == "__main__":
    unittest.main()
