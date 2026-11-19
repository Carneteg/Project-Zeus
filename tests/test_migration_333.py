"""333: L-städningen 2026-11-17 (rad 7-11 och 14-15) och E2E-fynd 1 (repots CHECK). Statiska prov av migrationen,
återställningen och listorna; databasprovet är tests/db/l_stadning_333.sh. Rad 12, 13 och 16 och E2E-fynd 2 hör till
Codex 332 (PR #884, baslinjeflödet); 333 rör inga av dess funktioner."""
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

MIG_FIL = ROOT / "supabase/migrations/333_l_stadning.sql"
ATER_FIL = ROOT / "supabase/rollback/333_l_stadning.sql"
MIG = MIG_FIL.read_text(encoding="utf-8")
ATER = ATER_FIL.read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/l_stadning_333.sh").read_text(encoding="utf-8")

# md5(pg_get_functiondef) i drift, lästa med SELECT 2026-11-17 (= PG16-kedjan); 330:s två uppmätta på PG16.
DRIFT = {
    "zeus_selftest_incidenter_261()": "e9c7dd8e6f4b6b1ebdb9fac4326bdacb",
    "zeus_fore261_selftest_beslutsrouting_253()": "88d7fd091adb8c7ffc2b64a4e3c260c3",
    "zeus_selftest_styrkontrakt()": "3d6f6c93b921a5c96eb712f38018e35d",
    "zeus_selftest_fable_koda_stor_326()": "94dc1c09a82a58cf32ec14a9fb242a2c",
    "zeus_selftest_modellval_uppgift()": "88ede4b694194c77024174db6efd86d0",
    "zeus_byggplan_ur_uppdrag()": "ac7c51febdbd5e3c1392e09658250047",
    "zeus_byggplan_kalla_327(jsonb)": "5fd4c8e9997537df45d8f2e9fa06b3f5",
    "zeus_selftest_byggplan_repo_327()": "b77779fb6b82d24c8b24c7b946340f73",
    "zeus_selftest_kallrepo_import_330()": "84168eced5083ebc5e0ff7bee6d688dd",
}
CHK_GAMMAL = "^[A-Za-z0-9][A-Za-z0-9-]{0,38}/[a-z0-9][a-z0-9-]{1,28}[a-z0-9]$"
# Codex 332 (PR #884, 332_kort_startunderlag, e8f9fd26/838ccf07): de 30 funktionsnamn som filen ersätter,
# källkontrollerar eller lägger till (create or replace function och källkontrollens ('namn(...' i migrationen). 333 rör
# ingen av dem: baslinjeflödet (318, 319, 328, 237:s vakt, grind och prompt) är Codex område. Finns filen i kedjan läses
# namnen också ur den (test_disjunkt_fran_codex_332).
CODEX_332 = {
    "zeus_baslinje_fraga", "zeus_baslinje_kontroll", "zeus_baslinje_kostnad_332", "zeus_byggorder_baslinje_guard",
    "zeus_byggplan_baslinje_guard", "zeus_framtid_kontroll", "zeus_import_bygg_hinder", "zeus_import_byggkontext",
    "zeus_kort_framtid_kontroll_332", "zeus_kort_rapport_kontroll_332", "zeus_moln_nasta_bygge", "zeus_nasta_plan_hinder",
    "zeus_planeringsmal_baslinje", "zeus_projekt_infra_kontrollera", "zeus_projekt_infra_ta", "zeus_projekt_kontext_text",
    "zeus_projektanalys_begar", "zeus_projektanalys_delsvar_spara", "zeus_projektanalys_ur_uppdrag",
    "zeus_selftest_avsikt_265", "zeus_selftest_fortsattning_nekad_328", "zeus_selftest_kort_startunderlag_332",
    "zeus_selftest_rapport_loppande_318", "zeus_selftest_rapport_uppfoljning_319", "zeus_startdel_332",
    "zeus_startklar_332", "zeus_startorder_332", "zeus_startprofil_332", "zeus_uppdrag_baslinje_guard",
    "zeus_uppdrag_budget_guard",
}
C332_FIL = ROOT / "supabase/migrations/332_kort_startunderlag.sql"


def funktionsnamn(sql):
    """Namnen som en migration ersätter (create or replace function) eller källkontrollerar ('namn(...' i en tabell)."""
    return ({m.lower() for m in re.findall(r"(?i)create or replace function (?:public\.)?(\w+)\(", sql)}
            | set(re.findall(r"\('(zeus_\w+)\(", sql)))


CHK_NY = "^[A-Za-z0-9][A-Za-z0-9-]{0,38}/[A-Za-z0-9][A-Za-z0-9._-]{0,99}$"


def kroppar(sql):
    """De ordagranna kropparna (pg_get_functiondef + radslut) per funktionsnamn."""
    return {m.group(1): m.group(0) for m in
            re.finditer(r"^CREATE OR REPLACE FUNCTION public\.(\w+)\(.*?^end \$function\$\n", sql, re.S | re.M)}


class Migration333(unittest.TestCase):
    def test_aterstallningen_ger_driftens_kroppar(self):
        k = kroppar(ATER)
        self.assertEqual(len(k), 9)
        for sig, d in DRIFT.items():
            namn = sig.split("(")[0]
            self.assertEqual(hashlib.md5(k[namn].encode("utf-8")).hexdigest(), d, namn)
            # Källkontrollerna bär driftens md5.
            self.assertIn("('%s', '" % sig, MIG)
            self.assertIn("'%s'" % d, MIG.split("do $kalla333$", 1)[1].split("end $kalla333$", 1)[0])
            self.assertIn("'%s'" % d, ATER.split("do $efter333r$", 1)[1])

    def test_migrationens_kroppar_ar_andrade_och_markta(self):
        ny, gammal = kroppar(MIG), kroppar(ATER)
        self.assertEqual(sorted(ny), sorted(gammal))
        for namn in ny:
            self.assertNotEqual(ny[namn], gammal[namn], namn)
            self.assertIn("333", ny[namn], namn)
            # 333:s md5 står i efterkontrollen.
            self.assertIn("'%s'" % hashlib.md5(ny[namn].encode("utf-8")).hexdigest(), MIG.split("do $efter333$", 1)[1])

    def test_kallkontroll_fore_andring(self):
        for sql, kalla in ((MIG, "do $kalla333$"), (ATER, "do $kalla333r$")):
            forsta = min(sql.index(x) for x in ("CREATE OR REPLACE FUNCTION", "comment on column", "alter table")
                         if x in sql)
            self.assertLess(sql.index(kalla), forsta)
        self.assertIn("333 kräver 325, 326, 327 och 330 i drift (330 saknas)", MIG)
        for text in ("okänt villkor zeus_repo_lasningar_repo_check", "okänd kommentar på zeus_byggplaner.repo_orsak"):
            self.assertIn(text, MIG)
        # Det gamla villkoret (250:s, 250_kallatkomst.sql) källkontrolleras före bytet, och bytet sker bara från det.
        kalla = MIG.split("do $kalla333$", 1)[1].split("end $kalla333$", 1)[0]
        self.assertIn("'CHECK ((repo ~ ''%s''::text))'" % CHK_GAMMAL, kalla)
        self.assertIn("check (repo ~ '%s')" % CHK_GAMMAL, (ROOT / "supabase/migrations/250_kallatkomst.sql").read_text(encoding="utf-8"))

    def test_disjunkt_fran_codex_332(self):
        """Mekanisk jämförelse: 333:s mängd (ersatta och källkontrollerade funktioner) och Codex 332:s är disjunkta."""
        egen = funktionsnamn(MIG) | funktionsnamn(ATER)
        # De nio ersatta, självtestet och fem som 327:s och 330:s källkontroller (kropparna i 333) läser.
        self.assertEqual(egen, {s.split("(")[0] for s in DRIFT} | {"zeus_selftest_l_stadning_333"}
                         | {"zeus_byggplan_planeringsmal", "zeus_byggplan_repo_obs", "zeus_projekt_kallrepo",
                            "zeus_projekt_kallrepo_import", "zeus_repo_for_uppdrag"})
        self.assertEqual(len(CODEX_332), 30)
        self.assertEqual(egen & CODEX_332, set())
        if C332_FIL.exists():
            codex = funktionsnamn(C332_FIL.read_text(encoding="utf-8"))
            self.assertEqual(egen & codex, set(), "333 och 332 rör samma funktioner")
        # Inget ur 318, 319 eller 328: inga sådana namn ersätts eller källkontrolleras.
        self.assertFalse({n for n in egen if re.search(r"_31[89]$|_328$", n)})

    def test_inget_ur_baslinjeflodet(self):
        """Rad 12, 13, 16 och grindens toppnycklar hör till Codex 332: inga av dess funktioner, ingen trigger, ingen mall 43."""
        for sql in (MIG, ATER):
            for namn in CODEX_332:
                self.assertNotRegex(sql, r"(?i)create or replace function (public\.)?%s\(" % namn, namn)
                self.assertNotIn("'%s(" % namn, sql.split("do $kalla333", 1)[1].split("$;", 1)[0], namn)
            self.assertNotRegex(sql, r"(?i)(create|drop) trigger")
            self.assertNotIn("zeus_projektanalys_nekad_orsak_319", sql)
            kod = "\n".join(r for r in sql.splitlines() if not r.lstrip().startswith("--"))
            self.assertNotIn("zeus_projektanalys_fortsattning_319", kod)
            self.assertNotIn("zeus_selftest_fortsattning_nekad_328", kod)
            self.assertNotIn("exakt nycklarna rapport, framtid och gap", sql)
        self.assertNotIn("-- körs efter:", MIG.split("\n", 1)[0])

    def test_rad_7_till_16_och_tillaggen(self):
        ny = kroppar(MIG)
        self.assertEqual(ny["zeus_selftest_incidenter_261"].count("like 'baslinjehinder270:%' and coalesce(project_id = any(v_riktiga325), false)))"), 13)
        self.assertNotIn("and not coalesce(project_id = any(v_riktiga325), false))", ny["zeus_selftest_incidenter_261"])
        self.assertNotIn("where zeus_mandat_giltigt(bka.id", ny["zeus_fore261_selftest_beslutsrouting_253"])
        self.assertIn("order by p.provider, p.model  -- 333\n     limit 1", ny["zeus_selftest_styrkontrakt"])
        self.assertIn("ok := msg is null and coalesce(kort, 0) >= 1;", ny["zeus_selftest_fable_koda_stor_326"])
        self.assertIn("is distinct from 'claude-opus-5-5,claude-sonnet-5-5'", ny["zeus_selftest_modellval_uppgift"])
        self.assertIn("|| ')', 180)", ny["zeus_byggplan_ur_uppdrag"])
        self.assertIn("null = repot lästes, eller planen kommer inte från BYGGPLAN", MIG)
        self.assertIn("check (repo ~ '%s')" % CHK_NY, MIG)
        self.assertIn("check (repo ~ '%s')" % CHK_GAMMAL, ATER)
        # Återställningen återställer 250:s villkor bara när alla rader uppfyller det.
        self.assertIn("uppfyller inte 250:s villkor för repot", ATER)
        self.assertLess(ATER.index("uppfyller inte 250:s villkor för repot"), ATER.index("CREATE OR REPLACE FUNCTION"))
        # L4: återställningen är inte atomär själv; huvudet och provet kör den med psql -1.
        self.assertIn("Kör i en transaktion: psql -1", ATER.split("\ndo $kalla333r$", 1)[0])
        self.assertEqual(PROV.count('$Q -1 -d "$DB" -f "$A333"'), 3)
        self.assertNotRegex(PROV, r'\$Q -d "\$DB" -f "\$A333"')
        # Det nya villkoret godtar 330:s import och nekar annat.
        for repo, ok in (("Carneteg/Mingle", True), ("zeus-projekt/polymorphic", True), ("Carneteg/a.b_c-d", True),
                         ("Carneteg/Ming le", False), ("Carneteg/../x", False), ("-x/y", False), ("x/" + "a" * 101, False)):
            self.assertEqual(bool(re.fullmatch(CHK_NY[1:-1], repo)), ok, repo)
        self.assertIsNone(re.fullmatch(CHK_GAMMAL[1:-1], "Carneteg/Mingle"))

    def test_sjalvtestet(self):
        self.assertIn("create or replace function zeus_selftest_l_stadning_333()", MIG)
        self.assertIn("revoke all on function zeus_selftest_l_stadning_333() from public, anon, authenticated, service_role;", MIG)
        self.assertEqual(MIG.count("array_fill(null::text, array[9])"), 1)
        self.assertIn("drop function if exists zeus_selftest_l_stadning_333();", ATER)
        self.assertNotIn("@@", MIG + ATER)

    def test_kedjan_listorna_och_status(self):
        self.assertIn('if [ "$(basename "$f")" = "333_l_stadning.sql" ]; then m333="$f"; continue; fi', KEDJA)
        self.assertIn('elif ! sh "$DIR/l_stadning_333.sh" "$DB" "$m303" "$m319" "$m325" "$m326" "$m328"; then', KEDJA)
        # Relativ ordning (inga låsta positioner): 333 efter 325 och 326; inget efter 333 utom ett senare nummer.
        u = ip.SELFTEST_UPPSKJUTNA
        self.assertLess(u.index("326_fable_bort_koda_stor.sql"), u.index("333_l_stadning.sql"))
        self.assertLess(u.index("325_robusta_sjalvtester.sql"), u.index("333_l_stadning.sql"))
        self.assertTrue(all(int(f[:3]) > 333 for f in u[u.index("333_l_stadning.sql") + 1:]))
        bas = [f for f in ip.bas_ordning(str(ROOT), 333, "333_l_stadning.sql") if f]
        for nr in ("319_rapport_uppfoljning", "325_robusta_sjalvtester", "326_fable_bort_koda_stor", "327_byggplan_repovillkor",
                   "330_kallrepo_import_las"):
            self.assertIn("supabase/migrations/%s.sql" % nr, bas)
        self.assertNotIn("supabase/migrations/333_l_stadning.sql", bas)
        # Samma relativa regel för hela kedjan: 333 finns med, och efter den kommer bara senare nummer.
        senare = [f for f in ip.bas_ordning(str(ROOT), 999) if f]
        i333 = senare.index("supabase/migrations/333_l_stadning.sql")
        self.assertTrue(all(int(f.rsplit("/", 1)[1][:3]) > 333 for f in senare[i333 + 1:]), senare[i333 + 1:])
        for f in ("legacy_pass_probe.py", "real_suite_probe.py"):
            t = (ROOT / "docs/reviews/nightly-isolation-2026-11-15" / f).read_text(encoding="utf-8")
            # Efter 333 får bara senare nummer stå (335 lades till i #888).
            self.assertRegex(t, r"325, ?326(?:, ?332)?, ?333(?:, ?3[3-9][0-9])*[)}]")
            self.assertNotRegex(t, r"\b333, ?(?:[0-2][0-9][0-9]|3[0-2][0-9]|33[0-3])\b")
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        # Före drift under ej_i_drift, efter kvittot under i_drift; aldrig båda listorna.
        self.assertNotEqual("333" in status["ej_i_drift"], "333" in status["i_drift"])
        self.assertEqual(sorted(z.forutsattningar("333", MIG, status)), ["325", "326", "327", "330"])
        ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))["migrationer"]["333"]
        self.assertEqual(ja["sql_sha256"], hashlib.sha256(MIG_FIL.read_bytes()).hexdigest())
        self.assertEqual(ja["rollback_sha256"], hashlib.sha256(ATER_FIL.read_bytes()).hexdigest())
        for text in ("stopp \"${DB}_x\" \"\" 'kräver 325, 326, 327 och 330 i drift (330 saknas)'", "mutationsprov $n/$v", "test \"$n\" = \"$v\""):
            self.assertIn(text, PROV)


if __name__ == "__main__":
    unittest.main()
