"""322: nattkörningens isolering (veckopunkt 4; Codex kandidat 5e93b40c, numrerad och rättad av Claude)."""
import hashlib
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from scripts import zeus_drift_godkand as z  # noqa: E402

MIG = (ROOT / "supabase/migrations/322_natt_isolering.sql").read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback/322_natt_isolering.sql").read_text(encoding="utf-8")
PAKET = ROOT / "docs/reviews/nightly-isolation-2026-11-15"
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/natt_isolering_322.sh").read_text(encoding="utf-8")
GAMMAL_NATT = "73347d9a394fb224628ca28965f41eab"
INST_FORE, INST_EFTER = "aaaca1c16a374ade5a82d0802f488652", "c0c1057407068866b6b9fb58eea6bb21"


def del_av(namn, inledning):
    """Paketfilen utan sina inledande kommentarsrader, som 322 tar in den."""
    rader = (PAKET / namn).read_text(encoding="utf-8").split("\n")
    assert all(r.startswith("--") for r in rader[:inledning]), namn
    return "\n".join(rader[inledning:]).strip("\n") + "\n"


def kropp(text, start):
    i = text.index(start)
    a = text.index("AS $function$", i) + len("AS $function$")
    return text[a:text.index("$function$", a)]


class Migration322(unittest.TestCase):
    def test_sjalvtesterna_hittas(self):
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_installningar", "zeus_selftest_natt_isolering_322"])

    def test_inga_destruktiva_satser_och_ingen_transaktionskontroll(self):
        self.assertEqual(z.destruktiva_rader(MIG), [])
        self.assertEqual(z.transaktionskontroll(MIG), [])
        self.assertEqual(z.transaktionskontroll(ATER), [])
        # Återställningen är destruktiv i ett enda, uttalat steg: schemat zeus_natt med sina kvitton.
        self.assertEqual([r for _, r in z.destruktiva_rader(ATER)], [
            "drop function public.zeus_selftest_natt_isolering_322();",
            "drop schema zeus_natt cascade;"])
        self.assertIn("DESTRUKTIVT i steg 4", ATER)

    def test_delarna_ar_paketets_filer_byte_for_byte(self):
        for namn, inledning in (("runner.sql", 3), ("cutover.sql", 2)):
            self.assertIn("-- ===== %s =====\n" % namn + del_av(namn, inledning), MIG, namn)
        self.assertIn("-- ===== rollback.sql =====\n" + del_av("rollback.sql", 2), ATER)
        # Inställningstestet bär ett syntetiskt nyckelvärde (sk-selftest-…); det får bara stå i migrationen, som
        # publiceringsgrinden undantar. Paketets settings.sql och settings-rollback.sql finns därför inte längre.
        self.assertFalse((PAKET / "settings.sql").exists())
        self.assertFalse((PAKET / "settings-rollback.sql").exists())
        self.assertNotIn("sk-selftest", ATER)
        self.assertEqual(MIG.count("-- ===== "), 3)
        # Ordning: spärren, runnern, policyerna, inställningstestet, bytet, självtestet.
        ordning = [MIG.index(s) for s in ("do $ordning322$", "create schema zeus_natt;", "create policy zeus_natt_pass_ingen",
                                          "CREATE OR REPLACE FUNCTION public.zeus_selftest_installningar()",
                                          "do $cutover$", "create or replace function public.zeus_selftest_natt_isolering_322()")]
        self.assertEqual(ordning, sorted(ordning))

    def test_installningstestets_versioner(self):
        self.assertEqual(hashlib.md5(kropp(MIG, "FUNCTION public.zeus_selftest_installningar()").encode()).hexdigest(), INST_EFTER)
        # Återställningen återskapar den gamla kroppen ur 322:s med exakta textbyten; samma byten här ger md5 före 322.
        efter = kropp(MIG, "FUNCTION public.zeus_selftest_installningar()")
        byten = re.findall(r"d := replace\(d, \$r\$(.*?)\$r\$, (?:\$r\$(.*?)\$r\$|'')\);", ATER, re.S)
        self.assertEqual(len(byten), 4)
        fore = efter
        for gammal, ny in byten:
            self.assertIn(gammal, fore)
            fore = fore.replace(gammal, ny)
        self.assertEqual(hashlib.md5(fore.encode()).hexdigest(), INST_FORE)
        self.assertIn("md5(p.prosrc) in ('%s','%s')" % (INST_FORE, INST_EFTER), MIG)
        self.assertIn("md5(p.prosrc) in ('%s', '%s')" % (INST_FORE, INST_EFTER), ATER)
        self.assertIn("raise exception 'nightly_settings_rollback_source_mismatch'", ATER)
        self.assertIn("md5(p.prosrc) = '%s'" % INST_EFTER, MIG)
        self.assertIn("md5(p.prosrc) = '%s'" % INST_FORE, ATER)
        # Alla 19 testnamn står kvar.
        namn = lambda t: re.findall(r"^  test := '([^']+)'", t, re.M)
        self.assertEqual(namn(efter), namn(fore))
        self.assertEqual(len(namn(efter)), 19)

    def test_bytet_och_aterstallningen_vaktas(self):
        self.assertEqual(MIG.count("md5(prosrc)='%s'" % GAMMAL_NATT), 1)
        self.assertEqual(ATER.count("md5(prosrc)='%s'" % GAMMAL_NATT), 1)
        for text in ("nightly_cutover_requires_libpq_cron", "nightly_cutover_requires_one_existing_job",
                     "nightly_cutover_unexpected_existing_job", "nightly_cutover_active_run",
                     "nightly_cutover_changed_other_job_metadata", "nightly_cutover_cron_job_table_missing"):
            self.assertIn("raise exception '%s'" % text, MIG)
        for text in ("nightly_rollback_job_changed", "nightly_rollback_active_run", "nightly_rollback_cron_job_table_missing"):
            self.assertIn("raise exception '%s'" % text, ATER)
        # Utan pg_cron hoppas bytet över; med pg_cron utan jobbtabell stoppar det. Kontrollen står först i blocket.
        block = MIG[MIG.index("do $cutover$"):]
        self.assertLess(block.index("to_regclass('cron.job') is null"), block.index("cron.use_background_workers"))
        self.assertIn("perform cron.alter_job(j.jobid,command=>cmd);", MIG)
        # Granskningen av #844 (P1-1): i Supabase har postgres bara SELECT på cron.job; inget radlås där.
        for text in (MIG, ATER):
            kod = z.utan_kommentarer(text)
            self.assertNotRegex(kod, r"from cron\.job\b[^;]*for update")
            self.assertIn("perform pg_advisory_xact_lock(hashtextextended('zeus-nightly-cutover-v1',0));", kod)
        self.assertIn('"reason": "nightly_runner_rolled_back"', ATER)
        self.assertNotIn("cron.schedule", z.utan_kommentarer(MIG))
        self.assertNotIn("cron.unschedule", z.utan_kommentarer(MIG))

    def test_rattigheter(self):
        kod = z.utan_kommentarer(MIG)
        self.assertNotRegex(kod, r"\bgrant\b")
        # Bara inställningstestet (oförändrat SECURITY DEFINER sedan 038) är definer; allt nytt är invoker.
        self.assertEqual(len(re.findall(r"security\s+definer", kod, re.I)), 1)
        self.assertLess(MIG.index("CREATE OR REPLACE FUNCTION public.zeus_selftest_installningar()"),
                        MIG.lower().index("security definer"))
        self.assertIn("revoke all on schema zeus_natt from public, anon, authenticated, service_role;", MIG)
        self.assertIn("revoke all on all functions in schema zeus_natt from public, anon, authenticated, service_role;", MIG)
        self.assertIn("revoke all on function public.zeus_selftest_natt_isolering_322() from public, anon, authenticated, service_role;", MIG)
        for tabell in ("pass", "result", "installation"):
            self.assertIn("alter table zeus_natt.%s enable row level security;" % tabell, MIG)
            self.assertIn("create policy zeus_natt_%s_ingen on zeus_natt.%s for all to public using (false) with check (false);"
                          % (tabell, tabell), MIG)
        # Varje funktion i zeus_natt är invoker med låst search_path.
        funktioner = re.findall(r"^create function zeus_natt\.(\w+)\(", MIG, re.M)
        self.assertEqual(len(funktioner), 11)
        self.assertEqual(len(re.findall(r"security invoker set search_path=pg_catalog,pg_temp", MIG)), 11)
        self.assertIn("ok := n = 11 and fel is null", MIG)

    def test_rattningarna_n8_och_n9(self):
        acc = (PAKET / "acceptance_probe.py").read_text(encoding="utf-8")
        self.assertIn("mutant_no_guard_after_suite_step", acc)
        self.assertIn("N8 mutant without step guard detected", acc)
        self.assertIn("mutant_rerun_hides_red_pass", acc)
        self.assertIn("N9 mutant detected", acc)
        self.assertIn("'same_day_red_pass',exists(", MIG)
        self.assertEqual(MIG.count("perform zeus_natt.legacy_guard("), 5)

    def test_kedjan_och_provet(self):
        self.assertIn('if [ "$(basename "$f")" = "322_natt_isolering.sql" ]; then m322="$f"; continue; fi', KEDJA)
        self.assertIn('sh "$DIR/natt_isolering_322.sh"', KEDJA)
        self.assertIn("st322:10/10", PROV)
        self.assertIn("inst:19/19", PROV)
        self.assertIn("supabase/rollback/322_natt_isolering.sql", PROV)
        self.assertIn("nattpass:", PROV)
        self.assertIn("322_natt_isolering.sql", (ROOT / "scripts/isolerat_prov.py").read_text(encoding="utf-8"))

    def test_status(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        self.assertNotEqual("322" in status["ej_i_drift"], "322" in status["i_drift"])
        ordning = status["driftordning"]["322"]
        self.assertTrue(ordning.startswith("Kräver 145, 226, 299 och 319, som är i drift."))
        for nr in ("145", "226", "299", "319"):
            self.assertIn(nr, status["i_drift"])
        self.assertIn("C-listad", ordning)
        self.assertIn("Advisors väntas bli 22/0/160/1 från 22/0/160/1", ordning)
        self.assertEqual(set(z.forutsattningar("322", MIG, status)), {"145", "226", "299", "319"})
        drift_ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))
        if "322" in drift_ja["migrationer"]:
            self.assertEqual(drift_ja["migrationer"]["322"]["sql_sha256"],
                             hashlib.sha256((ROOT / "supabase/migrations/322_natt_isolering.sql").read_bytes()).hexdigest())
        else:
            self.assertIn("322", status["ej_i_drift"])
            self.assertTrue(ordning.endswith("Ej i drift; drift-ja saknas i DRIFT_JA.json."))


if __name__ == "__main__":
    unittest.main()
