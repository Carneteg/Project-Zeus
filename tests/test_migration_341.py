"""341: hälsa utan modell. Statiska prov av migrationen, återställningen och listorna; databasprovet är
tests/db/halsa_341.sh (i tests/db/selftest.sh)."""
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import isolerat_prov as ip  # noqa: E402

MIG_NAMN = "341_halsa_utan_modell.sql"
MIG = (ROOT / "supabase/migrations" / MIG_NAMN).read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback" / MIG_NAMN).read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/halsa_341.sh").read_text(encoding="utf-8")
# Funktioner som 335, 339 och 340 ersätter eller äger; 341 får inte röra dem.
ANDRAS_INTE = ("zeus_utredning_starta", "zeus_stoppvakt", "zeus_byggorder_nasta", "zeus_moln_nasta_bygge",
               "zeus_projektens_lage", "zeus_utredning_mal", "zeus_utredning_svep", "zeus_beteendevakt_kor")
REGLER = ["natt", "fel", "hjarta", "bygg", "familj", "ja", "arende"]
INSTALLNINGAR = ["halsa.fel_antal", "halsa.fel_timmar", "halsa.bygg_timmar", "halsa.familj_min", "halsa.ja_timmar",
                 "halsa.arende_timmar", "halsa.natt_timmar", "halsa.max_nya_per_svep", "halsa.max_stadade_per_svep"]


def kod(sql):
    """SQL utan kommentarer och strängar."""
    return re.sub(r"'[^']*'", "''", re.sub(r"(?m)--.*$", "", sql))


def skapade(sql, slag):
    return re.findall(r"(?im)^create (?:or replace )?%s (?:if not exists )?(?:public\.)?([a-z0-9_]+)" % slag, sql)


class Migration341(unittest.TestCase):
    def test_kontrollen_overst_fore_allt(self):
        forsta = min(m.start() for m in re.finditer(r"(?im)^(create|insert|alter|drop|grant|revoke) ", MIG))
        self.assertLess(MIG.index("do $ordning341$"), forsta)
        kontroll = MIG[MIG.index("do $ordning341$"):MIG.index("end $ordning341$;")]
        for krav in ("zeus_arende_oppna(jsonb)", "zeus_arende_uppdatera(uuid,text,text,text,text)", "zeus_beteende_tal(text,integer)",
                     "zeus_modell_ranking(text,text,boolean)", "zeus_natt.pass", "zeus_projekt_pausar(uuid)"):
            self.assertIn(krav, kontroll)

    def test_bara_nya_funktioner(self):
        """341 skapar bara nya namn: ingen funktion som finns i en tidigare migration eller i 335, 339 och 340."""
        nya = set(skapade(MIG, "function"))
        self.assertTrue(nya)
        for namn in nya:
            self.assertTrue(namn.startswith(("zeus_halsa", "zeus_fraga_", "zeus_selftest_halsa_341")), namn)
            self.assertNotIn(namn, ANDRAS_INTE)
            self.assertFalse(namn.startswith("zeus_stopp_"), namn)
        for f in sorted((ROOT / "supabase/migrations").glob("[0-9][0-9][0-9]_*.sql")):
            if f.name[:3] >= MIG_NAMN[:3]:
                continue  # 341 själv och senare migrationer (344 ersätter zeus_fraga_stada)
            tidigare = set(skapade(f.read_text(encoding="utf-8"), "function"))
            self.assertEqual(nya & tidigare, set(), f.name)
        # Ingen befintlig funktion skrivs om via execute eller ankare.
        self.assertNotIn("pg_get_functiondef", MIG)
        for namn in ANDRAS_INTE:
            self.assertNotRegex(kod(MIG), r"(?i)create or replace function (public\.)?%s\(" % namn)

    def test_inga_modellanrop_och_inga_agarfragor(self):
        k = kod(MIG)
        for forbjudet in ("net.http", "zeus_vaxel_anrop", "zeus_moln_dispatch", "zeus_workflow_dispatch", "zeus_utredning_starta",
                          "zeus_agarbeslut_skapa", "insert into agent_tasks",
                          "insert into zeus_agarbeslut"):
            # Självtestets fixturer får lägga frågor och uppdrag; driftfunktionerna får inte.
            drift = k[:k.index("create or replace function zeus_selftest_halsa_341()")]
            self.assertNotIn(forbjudet, drift, forbjudet)

    def test_reglerna(self):
        self.assertIn("select array['natt', 'fel', 'hjarta', 'bygg', 'familj', 'ja', 'arende']", MIG)
        for r in REGLER:
            self.assertIn("create or replace function zeus_halsa_regel_%s(p_nu timestamptz)" % r, MIG)
            self.assertIn("when '%s' then (select coalesce(jsonb_agg(to_jsonb(r)), '[]'::jsonb) from zeus_halsa_regel_%s(p_nu) r)" % (r, r), MIG)
        self.assertIn("zeus_halsa_cron_minuter(j.schedule) is null or j.senast_ok is null", MIG)
        self.assertIn("j.senast_ok < p_nu - make_interval(mins => greatest(2 * zeus_halsa_cron_minuter(j.schedule), 5))", MIG)
        self.assertIn("having count(*) > g.n", MIG)
        self.assertIn("zeus_modell_ranking(a.slug, a.klass, true)", MIG)
        self.assertIn("a.ansvarig in ('claude', 'codex', 'cursor') and a.kalla <> 'halsa'", MIG)

    def test_svepet_som_beteendevakten(self):
        kor = MIG[MIG.index("create or replace function zeus_halsa_kor("):MIG.index("end $$;", MIG.index("create or replace function zeus_halsa_kor("))]
        # Granskningen B2: arbete hos claude, så att 261:s utredning (incident, eller arbete hos zeus) aldrig tar dem.
        self.assertIn("'klass', 'arbete', 'kalla', 'halsa', 'signatur', f.signatur, 'ansvarig', 'claude',", kor)
        self.assertNotIn("'klass', 'incident'", kor)
        self.assertIn("if v_ny and nya >= v_max then", kor)
        self.assertIn("perform zeus_arende_uppdatera(a.id, 'lost', 'Hälsan (341): regeln ' || a.regel || ' är grön igen.');", kor)
        self.assertIn("if coalesce(a.regel, '') = any (v_felande) or a.regel is null then", kor)
        self.assertIn("zeus_installning('nodstopp')", kor)
        self.assertIn("v_stad := zeus_fraga_stada(null);", kor)
        self.assertIn("perform cron.schedule('zeus-halsa-svep', '53 * * * *',", MIG)
        self.assertIn("grant execute on function zeus_halsa_kor(timestamptz) to service_role;", MIG)

    def test_stadningen_och_registret(self):
        for producent, fn in (("cockpit272", "zeus_fraga_giltig_cockpit272_341(uuid)"),
                              ("stoppvakt_nasta_steg", "zeus_fraga_giltig_nasta_steg_341(uuid)"),
                              ("utredning269", "zeus_fraga_giltig_utredning269_341(uuid)")):
            self.assertRegex(MIG, r"\('%s', [0-9]+, '%s'," % (producent, re.escape(fn)))
        stada = MIG[MIG.index("create or replace function zeus_fraga_stada("):]
        self.assertIn("where b.status = 'vantar' and b.svar is null", stada)
        self.assertIn("where id = q.id and status = 'vantar' and svar is null;", stada)
        # Cockpits städning läser bara den verifierade läsningen i databasen; inget nytt GitHub-anrop.
        cp = MIG[MIG.index("create or replace function zeus_fraga_giltig_cockpit272_341"):MIG.index("revoke all on function zeus_fraga_giltig_cockpit272_341")]
        self.assertIn("a.underlag ->> 'kallor_ok' = 'true' and a.underlag ->> 'pr_lage' = 'mergad'", cp)
        self.assertNotIn("http", cp)
        ny = MIG[MIG.index("create or replace function zeus_fraga_giltig_nyckel_341"):MIG.index("revoke all on function zeus_fraga_giltig_nyckel_341")]
        # Granskningen M1: samma urval som zeus_utredning_valj_modell, inte bara en nyckel.
        self.assertIn("cross join lateral zeus_modell_ranking('zeus', k, true) r", ny)
        self.assertIn("where r.eligible and zeus_utredning_anropbar(r.provider, r.model)) x", ny)
        self.assertIn("v.klass = 'skriva'", ny)
        # B1: 269:s fall (b).
        u = MIG[MIG.index("create or replace function zeus_fraga_giltig_utredning269_341"):MIG.index("revoke all on function zeus_fraga_giltig_utredning269_341")]
        self.assertIn("u.status = 'misslyckad') >= m.v_max", u)
        self.assertIn("'zeus_fraga_giltig_nyckel_341(uuid)', 'zeus_fraga_efter_nyckel_341(uuid)',", MIG)

    def test_installningarna_registrerade_och_aterstallda(self):
        reg = json.loads((ROOT / "contracts/installningar.json").read_text(encoding="utf-8"))
        ids = {i["id"]: i for i in reg["installningar"]}
        for k in INSTALLNINGAR:
            self.assertRegex(MIG, r"\('%s', '[0-9]+', '[0-9]+', 'heltal'," % re.escape(k))
            self.assertEqual(ids[k]["status"], "migration 341")
            self.assertIn("'%s'" % k, ATER)
        self.assertIn("and varde = standard;", ATER)

    def test_aterstallningen_tar_bort_allt(self):
        for namn in set(skapade(MIG, "function")):
            self.assertRegex(ATER, r"drop function if exists %s\(" % namn)
        self.assertIn("where kalla = 'halsa' and status in ('oppen', 'pagar');", ATER)
        for namn in set(skapade(MIG, "table")):
            self.assertIn("drop table if exists %s;" % namn, ATER)
        self.assertIn("drop view if exists zeus_halsa;", ATER)
        self.assertIn("perform cron.unschedule('zeus-halsa-svep');", ATER)
        self.assertLess(ATER.index("cron.unschedule"), ATER.index("drop function"))

    def test_sjalvtestet_och_efterkontrollen(self):
        st = MIG[MIG.index("create or replace function zeus_selftest_halsa_341()"):]
        self.assertEqual(len(re.findall(r"(?m)^    '[0-9]+\. ", st)), 15)
        self.assertIn("array_fill(null::text, array[15])", st)
        self.assertIn("if st.alla <> 15 or st.gron <> 15 then", MIG)
        self.assertIn("revoke all on function zeus_selftest_halsa_341() from public, anon, authenticated, service_role;", MIG)

    def test_listorna_341_sist(self):
        # Senare nummer som kräver 341 (344) får komma efter.
        self.assertEqual([n for n in ip.SELFTEST_UPPSKJUTNA if n[:3] <= "341"][-1], MIG_NAMN)
        self.assertTrue(all(n[:3] > "341" for n in ip.SELFTEST_UPPSKJUTNA[ip.SELFTEST_UPPSKJUTNA.index(MIG_NAMN) + 1:]))
        self.assertIn('if [ "$(basename "$f")" = "341_halsa_utan_modell.sql" ]; then m341="$f"; continue; fi', KEDJA)
        sista = KEDJA[KEDJA.rindex("# 341: hälsa utan modell"):]
        self.assertIn('elif ! sh "$DIR/halsa_341.sh" "$DB" "$m299" "$m319" "$m320" "$m322"; then echo "prov 341 misslyckades" >&2; fail=1; fi\n', sista)
        self.assertEqual(re.findall(r"(?m)^# ([0-9]{3}): ", sista), ["341"] + sorted(set(re.findall(r"(?m)^# (34[2-9]): ", sista))))
        legacy = (ROOT / "docs/reviews/nightly-isolation-2026-11-15/legacy_pass_probe.py").read_text(encoding="utf-8")
        real = (ROOT / "docs/reviews/nightly-isolation-2026-11-15/real_suite_probe.py").read_text(encoding="utf-8")
        self.assertRegex(legacy, r"deferred = \([0-9, ]*, 341(, 34[2-9])*\)")
        self.assertRegex(real, r"deferred=\{[0-9,]*,341(,34[2-9])*\}")
        self.assertRegex(real, r"for nr in \([0-9,]*,341(,34[2-9])*\):")
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        # Före drift under ej_i_drift, efter kvittot under i_drift; aldrig båda listorna.
        self.assertNotEqual("341" in status["ej_i_drift"], "341" in status["i_drift"])
        self.assertIn("341", status["driftordning"])
        res = json.loads((ROOT / "docs/zeus/RESERVATIONER.json").read_text(encoding="utf-8"))
        m = [x for x in res["migrationer"] if x["nummer"] == 341]
        self.assertEqual(len(m), 1)
        self.assertEqual(m[0]["gren"], "claude/halsa-341")
        # Tobias drift-ja 2026-11-20 ("ja 341") är bundet till filernas sha256: ändras en fil gäller ja:t inte den nya.
        import hashlib
        ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))["migrationer"]["341"]
        self.assertEqual(ja["citat"], "ja 341 e7e029c8")
        for fil, nyckel in (("supabase/migrations/341_halsa_utan_modell.sql", "sql_sha256"),
                            ("supabase/rollback/341_halsa_utan_modell.sql", "rollback_sha256")):
            self.assertEqual(hashlib.sha256((ROOT / fil).read_bytes()).hexdigest(), ja[nyckel], fil)

    def test_provets_mutationer_traffar_migrationen(self):
        """Varje mutation i halsa_341.sh ska träffa exakt ett ställe i migrationen (annars prövar den ingenting)."""
        block = PROV[PROV.index("M = {"):PROV.index("\n}\n", PROV.index("M = {"))]
        par = re.findall(r'^ "([a-z_0-9]+)": \("(.*)", "(.*)"\),$', block, re.M)
        self.assertGreaterEqual(len(par), 6)
        namn = re.search(r'^MUTATIONER="([^"]+)"$', PROV, re.M).group(1).split()
        listor = re.findall(r'^ "([a-z_0-9]+)": \[', block, re.M)
        self.assertEqual(sorted(namn), sorted([p[0] for p in par] + listor))
        for p, gammal, _ in par:
            gammal = gammal.encode().decode("unicode_escape").encode("latin-1").decode("utf-8")
            self.assertEqual(MIG.count(gammal), 1, p)
        for m in ("utan_felregeln", "utan_hjartslaget", "utan_stadningen_i_svepet", "utan_cockpit272", "stanger_aldrig", "utan_tak",
                  "halsan_som_incident", "utredning269_utan_fall_b", "cockpit272_utan_kallor_ok", "nyckel_bara_nyckel",
                  "bygg_samma_timme", "familj_lika_rott", "ja_verkstallt_raknas", "natt_utan_deadline"):
            self.assertIn(m, namn)


if __name__ == "__main__":
    unittest.main()
