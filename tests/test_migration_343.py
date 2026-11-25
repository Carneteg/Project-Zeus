"""343: nattligt rökprov R1. Statiska prov av migrationen, återställningen och listorna; databasprovet är
tests/db/rokprov_343.sh (i tests/db/selftest.sh)."""
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import isolerat_prov as ip  # noqa: E402
import zeus_drift_godkand as z  # noqa: E402

MIG_NAMN = "343_rokprov_natt.sql"
MIG = (ROOT / "supabase/migrations" / MIG_NAMN).read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback" / MIG_NAMN).read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/rokprov_343.sh").read_text(encoding="utf-8")
SJALVTEST = MIG[MIG.index("create or replace function zeus_selftest_rokprov_343()"):
                MIG.index("-- ================================================================ efterkontroll")]
DRIFT = MIG[:MIG.index("create or replace function zeus_selftest_rokprov_343()")]
SANDLADA = "c0a80343-7f3b-4d2e-9b1a-343000000001"
# De nio källor som 343 ersätter: md5 av pg_get_functiondef före och efter.
ERSATTA = {
    "zeus_nasta_plan_hinder(uuid)": ("fa0ea3a99b3deb257c81ed9cf878411c", "ea1bf7abaa1b8ea57a1211035ed16bcb"),
    "zeus_stoppvakt()": ("b5c6150bc7c662fe73ad89473dfcf60c", "cf4a3a682a3c029d9b0eed4be5b6df3d"),
    "zeus_projekt_dispatch()": ("f8515dd58b4d7cdd59ecc24f5e9cceff", "20ae529d987c69022ca80652abd2b48f"),
    "zeus_projekt_komponent_dispatch()": ("aaf57803828c2d4cd4772d1f7ad17ea0", "4b7e9cd2e22d771e61b1a61d0e7af168"),
    "zeus_halsa_regelnamn()": ("0abe3159fb889aa24e8f4838c2d25b1d", "71d0b5f5dccce6c6332bc52212c7420b"),
    "zeus_halsa_rubrik(text)": ("a1df7be40087a3026ae89a3dba4da2a3", "312bf6fab58de3bcd4263a97e96d7711"),
    "zeus_halsa_fynd(timestamp with time zone)": ("402e4e8d5ab2f34a4f0bf27596f3b979", "beca5dc06516fd77e982a03d0e2681d4"),
    "zeus_selftest_halsa_341()": ("ce6450f4cf502ed140e66234dfd45e20", "8b7873bd9cfc6829c474da292aa47ab7"),
    "zeus_moln_nasta_bygge()": ("8c84f95fa90d6a5b9e962466565100f7", "6a8c7d05d062e8435ca45123d1c559d7"),
}
# Funktioner som 343 inte får röra: planeringen, ordrarna, molnet (utom urvalet zeus_moln_nasta_bygge, som ersätts
# exakt ovan), 339:s svep och hälsans svep.
ANDRAS_INTE = ("zeus_byggplan_planera", "zeus_byggplan_foresla", "zeus_byggplan_godkann_intern", "zeus_byggorder_nasta",
               "zeus_moln_begar_bygge_intern", "zeus_moln_bygghinder", "zeus_moln_svep", "zeus_stopp_svep_339", "zeus_halsa_kor", "zeus_fraga_stada",
               "zeus_projekt_uppdrag", "zeus_stoppforslag", "zeus_vaxel_ide_tak_guard", "zeus_agarbeslut_routning")
INSTALLNINGAR = {"rokprov.pa": "bool", "rokprov.tak_sek_per_natt": "heltal", "rokprov.mal_steg": "text"}


def kod(sql):
    """SQL utan kommentarer och strängar."""
    return re.sub(r"'[^']*'", "''", re.sub(r"(?m)--.*$", "", sql))


def skapade(sql, slag):
    return re.findall(r"(?im)^create (?:or replace )?%s (?:if not exists )?(?:public\.)?([a-z0-9_]+)" % slag, sql)


class Migration343(unittest.TestCase):
    def test_kontrollen_overst_fore_allt(self):
        forsta = min(m.start() for m in re.finditer(r"(?im)^(create|insert|alter|drop|grant|revoke|update|delete) ", MIG))
        self.assertLess(MIG.index("do $ordning343$"), forsta)
        kontroll = MIG[MIG.index("do $ordning343$"):MIG.index("end $ordning343$;")]
        for krav in ("zeus_halsa_fynd(timestamptz)", "zeus_selftest_halsa_341()", "zeus_byggplan_foresla(uuid,jsonb,text,uuid)",
                     "zeus_byggplan_godkann_intern(uuid,text)", "zeus_nasta_plan_hinder(uuid)", "zeus_stoppvakt()",
                     "zeus_arende_oppna(jsonb)", "zeus_stoppforslag_logg", "zeus_vaxel_log", "zeus_projektbyggen"):
            self.assertIn(krav, kontroll, krav)
        self.assertEqual(kontroll.count("Ingenting ändrat."), 4)
        # Varje källa som ersätts kontrolleras redan här, så att ingenting skapas över en okänd källa.
        for fn, (fore, efter) in ERSATTA.items():
            self.assertIn("('%s', '%s', '%s')" % (fn, fore, efter), kontroll, fn)

    def test_ersattningarna_ar_exakta_och_lika_overallt(self):
        """Samma md5 före och efter i migrationen, återställningen, självtestet och databasprovet."""
        block = MIG[MIG.index("do $ersatt343$"):MIG.index("end $ersatt343$;")]
        ater = ATER[ATER.index("do $ersatt343r$"):ATER.index("end $ersatt343r$;")]
        self.assertEqual(len(re.findall(r"(?m)^      \('zeus_[a-z_0-9]+\(", block)), len(ERSATTA))
        self.assertEqual(len(re.findall(r"(?m)^      \('zeus_[a-z_0-9]+\(", ater)), len(ERSATTA))
        for fn, (fore, efter) in ERSATTA.items():
            for text in (block, ater):
                self.assertIn("('%s', '%s', '%s',\n       array[" % (fn, fore, efter), text, fn)
            self.assertIn("('%s', '%s', '%s')" % (fn, fore, efter), ATER[:ATER.index("end $kontroll343r$;")], fn)
            self.assertIn("('%s', '%s')" % (fn, efter), SJALVTEST, fn)
            self.assertIn("%s -> %s" % (fore, efter), MIG[:MIG.index("do $ordning343$")], fn)
        self.assertIn("FORE_K='%s'" % " ".join(v[0] for v in ERSATTA.values()), PROV)
        self.assertIn("EFTER_K='%s'" % " ".join(v[1] for v in ERSATTA.values()), PROV)
        # Samma textbitar åt båda hållen: återställningen byter tillbaka exakt det migrationen bytte.
        def bitar(t):
            return re.findall(r"(?m)^ +(?:array\[)?E'.*$", t)

        self.assertEqual(bitar(block), bitar(ater))
        self.assertGreaterEqual(len(bitar(block)), 18)
        # Källan kontrolleras före bytet, textbiten ska finnas exakt en gång, och resultatet kontrolleras efter.
        for text in (block, ater):
            self.assertIn("har en okänd källtext", text)
            self.assertIn("finns inte exakt en gång", text)
            self.assertEqual(text.count("execute n;"), 1)
        self.assertIn("continue when md5(d) = r.efter;", block)
        self.assertIn("continue when md5(d) = r.fore;", ater)
        self.assertIn("continue when to_regprocedure('public.' || r.fn) is null;", ater)

    def test_bara_nya_namn_utom_de_atta(self):
        nya = set(skapade(MIG, "function"))
        self.assertTrue(nya)
        for namn in nya:
            self.assertTrue(namn.startswith("zeus_rokprov_") or namn in ("zeus_halsa_regel_rokprov", "zeus_selftest_rokprov_343"), namn)
            self.assertNotIn(namn, ANDRAS_INTE)
        for f in sorted((ROOT / "supabase/migrations").glob("[0-9][0-9][0-9]_*.sql")):
            if f.name == MIG_NAMN:
                continue
            # 355 ersätter 343:s självtest (del 9 räknar från fixturens första natt); inget annat av 343 definieras om.
            # 356 ersätter det igen från 355:s källa med två ändringar: hindrets och stoppvaktens nya md5 i källvakten
            # (tests/test_migration_356.py).
            senare = {"355_sjalvtest_platstak.sql": {"zeus_selftest_rokprov_343"},
                      "356_plan_omforsok.sql": {"zeus_selftest_rokprov_343"}}.get(f.name, set())
            self.assertEqual(nya & set(skapade(f.read_text(encoding="utf-8"), "function")), senare, f.name)
        for namn in ANDRAS_INTE:
            self.assertNotRegex(kod(MIG), r"(?i)create or replace function (public\.)?%s\(" % namn)
        self.assertEqual(set(skapade(MIG, "table")), {"zeus_rokprov"})
        self.assertEqual(set(skapade(MIG, "view")), {"zeus_rokprov_lage"})
        self.assertEqual(sorted(re.findall(r"(?m)^create trigger ([a-z0-9_]+) before insert on ([a-z_]+)$", MIG)),
                         [("zeus_agarbeslut_q_rokprov_343", "zeus_agarbeslut"), ("zeus_moln_zz_rokprov_tak", "zeus_moln_korningar"),
                          ("zeus_vaxel_zzz_rokprov_tak", "zeus_vaxel_log")])
        self.assertNotIn("pg_temp.", MIG)

    def test_rattigheter(self):
        for namn in set(skapade(MIG, "function")):
            self.assertRegex(MIG, r"revoke all on function %s\([a-z, ]*\) from public, anon, authenticated, service_role;" % namn, namn)
        self.assertNotRegex(kod(DRIFT), r"grant execute")
        self.assertIn("revoke all on zeus_rokprov from public, anon, authenticated, service_role;", MIG)
        self.assertIn("alter table zeus_rokprov enable row level security;", MIG)
        self.assertIn("revoke all on zeus_rokprov_lage from public, anon, authenticated, service_role;\ngrant select on zeus_rokprov_lage to service_role;", MIG)
        # Varje security definer-funktion har pg_temp sist i search_path.
        self.assertEqual(len(re.findall(r"security definer", DRIFT)), len(re.findall(r"security definer set search_path = public, pg_temp as", DRIFT)))

    def test_inga_modellanrop_och_inga_agarfragor(self):
        k = kod(DRIFT)
        for forbjudet in ("net.http", "zeus_vaxel_anrop", "zeus_moln_dispatch", "zeus_workflow_dispatch", "zeus_utredning_starta",
                          "zeus_agarbeslut_skapa", "insert into agent_tasks", "insert into zeus_agarbeslut", "insert into board_requests",
                          "zeus_nasta_plan_lagg", "zeus_projekt_uppdrag"):
            self.assertNotIn(forbjudet, k, forbjudet)
        # Dämpningen: före routningen, bara väntande frågor, ett ärende hos Claude, och raden släpps aldrig in vid en träff.
        d = MIG[MIG.index("create or replace function zeus_rokprov_fraga_dampa_343()"):MIG.index("create trigger zeus_agarbeslut_q_rokprov_343")]
        self.assertIn("if new.status is distinct from 'vantar' then\n    return new;", d)
        self.assertIn("'klass', 'arbete', 'kalla', 'rokprov', 'ansvarig', 'claude', 'project_id', v_projekt,", d)
        self.assertTrue(d.rstrip().endswith("drop trigger if exists zeus_agarbeslut_q_rokprov_343 on zeus_agarbeslut;"))
        self.assertIn("  return null;\nend $$;", d)
        self.assertLess("zeus_agarbeslut_projekt_fran_plan", "zeus_agarbeslut_q_rokprov_343")
        self.assertLess("zeus_agarbeslut_q_rokprov_343", "zeus_agarbeslut_routning")
        # Hälsoregeln skriver ingenting.
        h = MIG[MIG.index("create or replace function zeus_halsa_regel_rokprov("):MIG.index("revoke all on function zeus_halsa_regel_rokprov(")]
        self.assertIn("language plpgsql stable security definer", h)
        self.assertNotRegex(kod(h), r"(?i)\b(insert|update|delete)\b")

    def test_taket(self):
        self.assertIn("('rokprov.tak_sek_per_natt', '20', '20', 'heltal', 1, 500, null, 'kr',", MIG)
        g = MIG[MIG.index("create or replace function zeus_rokprov_tak_guard_343()"):MIG.index("create trigger zeus_vaxel_zzz_rokprov_tak")]
        self.assertIn("if new.status is distinct from 'reserverad' or new.task_id is null then\n    return new;", g)
        self.assertIn("if v_kostnad + coalesce(new.kostnad_sek, 0) > v_tak then\n    raise exception 'budget_spärr: rökprovets tak", g)
        self.assertIn("v_natt date := (now() at time zone 'UTC')::date;", g)
        # Efter Växelns budgetspärr (som tar det gemensamma låset), alltså sist bland triggrarna före insert.
        self.assertGreater("zeus_vaxel_zzz_rokprov_tak", "zeus_vaxel_zz_utredning_guard")
        # Molnkörningarna (granskningen av a9a5b2d4, M1): triggern efter 212:s parallellvakt (som tar budgetlåset), samma
        # hinder i urvalet, körningen räknad med orderns hela tidsgräns (207), inte bygge.tid_auto_max_min.
        mg = MIG[MIG.index("create or replace function zeus_rokprov_moln_tak_guard_343()"):MIG.index("create trigger zeus_moln_zz_rokprov_tak")]
        self.assertIn("raise exception 'budget_spärr: % (343)', v_hinder;", mg)
        self.assertGreater("zeus_moln_zz_rokprov_tak", "zeus_moln_z_parallel_guard")
        mh = MIG[MIG.index("create or replace function zeus_rokprov_moln_hinder("):MIG.index("revoke all on function zeus_rokprov_moln_hinder(")]
        self.assertIn("if v_kostnad + v_korning > v_tak then", mh)
        self.assertIn("create or replace function zeus_rokprov_moln_hinder(p_projekt uuid, p_order uuid)", mh)
        self.assertIn("v_korning := zeus_moln_order_timeout_min(p_order)", mh)
        self.assertNotIn("tid_auto_max_min", mh)
        self.assertIn("v_hinder := zeus_rokprov_moln_hinder(v_projekt, new.byggorder_id);", mg)
        self.assertIn("and zeus_rokprov_moln_hinder(o.project_id, o.id) is null", MIG[MIG.index("do $ersatt343$"):MIG.index("end $ersatt343$;")])
        self.assertIn("drop function if exists zeus_rokprov_moln_hinder(uuid, uuid);", ATER)
        k = MIG[MIG.index("create or replace function zeus_rokprov_natt_kostnad("):MIG.index("revoke all on function zeus_rokprov_natt_kostnad(")]
        self.assertIn("else zeus_moln_korning_timeout_min(k.id)", k)
        self.assertNotIn("tid_auto_max_min", k)
        # Självtestet prövar godkänd tid 30 min: 51 min och 4,08 kr; nekas vid 16 kr, släpps vid 15 kr.
        self.assertIn("update zeus_byggorder set godkand_min = 30 where id = o1;", SJALVTEST)
        self.assertIn("molnkörningen kan kosta upp till 4.08 kr (343)", SJALVTEST)
        self.assertIn("zeus_rokprov_natt_kostnad(v_natt, pid) <> 19.08", SJALVTEST)
        # Zeus egen cell: bara 42501 från set_config fångas, i en egen deltransaktion, och utfallet säger att fallet hoppades.
        self.assertIn("exception when insufficient_privilege then\n          notis[5] := 'ok; Zeus egen cell: hoppat (42501)';", SJALVTEST)
        self.assertNotIn("sqlstate <> '42501'", SJALVTEST)
        self.assertIn("detalj := coalesce(fel[i], notis[i], 'ok');", SJALVTEST)
        self.assertIn("v.status in ('reserverad', 'klar', 'fel', 'osaker')", k)
        self.assertIn("zeus_moln_korningar k join zeus_byggorder o on o.id = k.byggorder_id", k)
        s = MIG[MIG.index("create or replace function zeus_rokprov_svep("):MIG.index("revoke all on function zeus_rokprov_svep(")]
        for ord_ in ("if v_kostnad > v_tak - 1 then\n        v_avslut := 'tak';", "elsif p_nu >= zeus_rokprov_sluttid(r.natt) then",
                     "zeus_rokprov_stang(v_projekt, 'ingen natt pågår')"):
            self.assertIn(ord_, s)
        self.assertIn("select (p_natt::timestamp + interval '4 hours 30 minutes') at time zone 'UTC'", MIG)

    def test_sandladan_och_bindningen(self):
        self.assertEqual(len(set(re.findall(r"c0a80343-7f3b-4d2e-9b1a-34300000000[0-9]", MIG))), 2)
        self.assertIn("return '%s'::uuid;" % SANDLADA, MIG)
        self.assertIn("and zeus_request_role() = '' then\n    return v::uuid;", MIG)
        rader = MIG[MIG.index("do $rader343$"):MIG.index("end $rader343$;")]
        self.assertIn("values (v_projekt, v_ide, 600, 0, 0, '{}',", rader)
        self.assertNotIn("publicera'", kod(rader))
        self.assertIn("'aktiv', 'Validering',", rader)
        self.assertIn("'rokprov-sandlada'", rader)
        self.assertIn("set status = 'cancelled', felko_orsak = 'Rökprovets sandlåda behöver ingen systemkarta (343).'", rader)
        self.assertIn("array['bevis_saknas', 'ingen_efterfragan', 'ingen_intakt', 'lag_intakt']", rader)
        # Mingle: bara raden i zeus_projektbyggen, bara för den importerade cellen, inget mandat.
        self.assertIn("where p.slug = 'mingle' and i.importerad and not i.sjalv and i.repo = 'Carneteg/Mingle';", rader)
        self.assertIn("values (v_mingle, 'mingle', 'https://minglemingle.se/', now(),", rader)
        self.assertEqual(rader.count("insert into zeus_projektmandat"), 1)
        self.assertNotIn("zeus_projektmandat_tillagg", MIG)
        h = MIG[MIG.index("create or replace function zeus_rokprov_hinder("):MIG.index("revoke all on function zeus_rokprov_hinder(")]
        for ord_ in ("if i.sjalv then", "if i.importerad then", "lower(v_org) = 'carneteg'", "lower(split_part(i.repo, '/', 1)) = 'carneteg'",
                     "i.repo is distinct from v_org || '/' || bp.slug", "not zeus_projekt_repo_giltigt(i.repo, i.slug)"):
            self.assertIn(ord_, h)
        d = MIG[MIG.index("create or replace function zeus_rokprov_starta("):MIG.index("revoke all on function zeus_rokprov_starta(")]
        self.assertLess(d.index("v_hinder := zeus_rokprov_hinder(v_projekt);"), d.index("zeus_byggplan_foresla("))
        self.assertLess(d.index("zeus_byggplan_foresla("), d.index("zeus_byggplan_godkann_intern("))
        self.assertIn("'sokvagar', jsonb_build_array('index.html', 'tests/rokprov.test.js'),", d)
        self.assertIn("if exists (select 1 from zeus_rokprov where natt = v_natt and project_id = v_projekt) then", d)

    def test_cron(self):
        self.assertIn("perform cron.schedule('zeus-rokprov-start', '20 0 * * *',", MIG)
        self.assertIn("perform cron.schedule('zeus-rokprov-svep', '*/5 * * * *',", MIG)
        self.assertEqual(MIG.count("select set_config('request.jwt.claims', '', false); select zeus_rokprov_"), 2)
        for jobb in ("zeus-rokprov-start", "zeus-rokprov-svep"):
            self.assertIn("perform cron.unschedule('%s');" % jobb, ATER)
        self.assertLess(ATER.index("cron.unschedule"), ATER.index("drop trigger"))

    def test_installningarna_registrerade_och_aterstallda(self):
        reg = json.loads((ROOT / "contracts/installningar.json").read_text(encoding="utf-8"))
        ids = {i["id"]: i for i in reg["installningar"]}
        for k, typ in INSTALLNINGAR.items():
            self.assertRegex(MIG, r"\('%s', '[^']+', '[^']+', '%s'," % (re.escape(k), typ))
            self.assertEqual(ids[k]["status"], "migration 343")
            self.assertEqual(ids[k]["kalla"], {"tabell": "zeus_installningar", "nyckel": k})
            self.assertIn("'%s'" % k, ATER)
        block = MIG[MIG.index("insert into zeus_installningar"):MIG.index("on conflict (nyckel) do nothing;")]
        self.assertEqual(len(re.findall(r"\('rokprov\.[a-z_]+', ", block)), len(INSTALLNINGAR))
        self.assertIn("and varde = standard;", ATER)

    def test_aterstallningen_tar_bort_allt(self):
        for namn in set(skapade(MIG, "function")):
            self.assertRegex(ATER, r"drop function if exists %s\(" % namn, namn)
        self.assertIn("drop table if exists zeus_rokprov;", ATER)
        self.assertIn("drop view if exists zeus_rokprov_lage;", ATER)
        self.assertIn("drop trigger if exists zeus_vaxel_zzz_rokprov_tak on zeus_vaxel_log;", ATER)
        self.assertIn("drop trigger if exists zeus_agarbeslut_q_rokprov_343 on zeus_agarbeslut;", ATER)
        self.assertIn("drop trigger if exists zeus_moln_zz_rokprov_tak on zeus_moln_korningar;", ATER)
        # Kontrollen först, sedan cron, stängningen (medan funktionerna finns), triggrarna, källorna och sist raderna.
        ordning = [ATER.index(x) for x in ("do $kontroll343r$", "do $cron343r$", "do $stang343r$", "drop trigger if exists",
                                           "do $ersatt343r$", "drop function if exists", "drop table if exists zeus_rokprov;",
                                           "do $rader343r$", "delete from zeus_installningar")]
        self.assertEqual(ordning, sorted(ordning))
        # En använd sandlåda tas aldrig bort; bara en oanvänd ger exakt före-läget.
        r = ATER[ATER.index("do $rader343r$"):ATER.index("end $rader343r$;")]
        self.assertIn("if v_anvand then\n      update board_projects\n         set status = 'dödad', phase = 'Avvecklat',", r)
        for tabell in ("zeus_byggplaner", "zeus_byggorder", "zeus_projekt_infra", "zeus_projektbyggen"):
            self.assertIn("exists (select 1 from %s where project_id = v_projekt)" % tabell, r)
        # Vakttriggrarna slås på igen direkt efter raderingen.
        for tabell, vakt in (("zeus_projektmandat", "zeus_ide_guard"), ("zeus_projektbyggen", "zeus_projektbygge_guard")):
            av = r.index("alter table %s disable trigger %s;" % (tabell, vakt))
            pa = r.index("alter table %s enable trigger %s;" % (tabell, vakt))
            self.assertLess(av, pa)
            self.assertEqual(r[av:pa].count("delete from"), 1)
        self.assertIn("and b.sammanfattning like '%lagd av migration 343%';", r)
        self.assertNotRegex(kod(ATER), r"(?i)\btruncate\b|drop table if exists (?!zeus_rokprov;)")

    def test_sjalvtestet_och_efterkontrollen(self):
        self.assertEqual(len(re.findall(r"(?m)^    '[0-9]+\. ", SJALVTEST)), 10)
        self.assertIn("array_fill(null::text, array[10])", SJALVTEST)
        self.assertIn("if st.alla <> 10 or st.gron <> 10 then", MIG)
        self.assertIn("language plpgsql set search_path = public as $$", SJALVTEST[:400])
        self.assertNotIn("security definer", SJALVTEST[:400])
        # Fixturen är ett eget projekt; den riktiga sandlådan pekas aldrig om utanför provvärdet.
        self.assertIn("perform set_config('zeus.rokprov_prov_projekt', pid::text, true);", SJALVTEST)
        self.assertGreaterEqual(SJALVTEST.count("raise exception '%', rulla;"), 9)

    def test_sjalvtestet_kan_koras_tva_ganger_i_en_transaktion(self):
        """Lärdomen från 341 (fall 15): driftflödets torrkörning anropar självtestet två gånger i samma transaktion.
        En literal '...'::regprocedure eller ::regclass på ett objekt som provet skapar blir ett fast oid i den sparade
        planen och pekar andra gången på ett återrullat objekt. Självtestet skapar därför inga objekt alls, och de
        literaler som finns pekar på tabeller som alltid finns."""
        k = kod(SJALVTEST[SJALVTEST.index("as $$"):])
        self.assertNotRegex(k, r"(?i)\bcreate\s+(or\s+replace\s+)?(temp\s+|temporary\s+)?(function|table|view|trigger|type|schema|index)\b")
        self.assertNotIn("pg_temp", SJALVTEST)
        self.assertNotRegex(SJALVTEST, r"'::regprocedure|'::regproc\b|'::regtype|'::regoper")
        self.assertEqual(set(re.findall(r"'([a-z_.]+)'::regclass", SJALVTEST)), {"zeus_vaxel_log", "zeus_agarbeslut", "zeus_moln_korningar"})
        self.assertEqual(set(re.findall(r"'([a-z_.]+)'::regnamespace", SJALVTEST)), {"public"})
        # Funktioner slås upp vid körning.
        self.assertIn("to_regprocedure('public.' || rad.fn)", SJALVTEST)
        self.assertIn("to_regprocedure('public.zeus_stoppvakt()')", SJALVTEST)
        # Databasprovet kör just mönstret: 343 och självtestet två gånger i en transaktion som rullas tillbaka.
        torr = PROV[PROV.index("# ---------------------------------------------------------------- 6. torrkörningens mönster"):
                    PROV.index("# ---------------------------------------------------------------- 7. mutationer")]
        self.assertEqual(torr.count("from zeus_selftest_rokprov_343();"), 2)
        self.assertLess(torr.index("echo 'begin;'"), torr.index("from zeus_selftest_rokprov_343();"))
        self.assertIn("echo 'rollback;'", torr)
        self.assertIn('[ "$t" = "torr:$SJALVTEST torr:$SJALVTEST torr:15/15 " ]', torr)

    def test_ordningen_och_listorna(self):
        u = ip.SELFTEST_UPPSKJUTNA
        # 343 kommer efter 341 och alla lägre nummer; bara senare migrationer får ligga efter (342 ligger före 343).
        self.assertTrue(all(x[:3] > "343" for x in u[u.index(MIG_NAMN) + 1:]), u)
        self.assertTrue(all(x[:3] < "343" for x in u[:u.index(MIG_NAMN)] if x[:3] >= "332"), u)
        self.assertLess(u.index("341_halsa_utan_modell.sql"), u.index(MIG_NAMN))
        self.assertIn('if [ "$(basename "$f")" = "343_rokprov_natt.sql" ]; then m343="$f"; continue; fi', KEDJA)
        self.assertIn('elif ! sh "$DIR/rokprov_343.sh" "$DB" "$m299" "$m303" "$m319" "$m320" "$m322" "$m328" "$m325" "$m326" \\\n'
                      '       "$REPO/supabase/migrations/330_kallrepo_import_las.sql" "$m332" "$m333" "$m339" "$m341"; then', KEDJA)
        self.assertLess(KEDJA.index('sh "$DIR/halsa_341.sh" "$DB"'), KEDJA.index('sh "$DIR/rokprov_343.sh" "$DB"'))
        self.assertTrue(KEDJA.endswith("\nexit $fail\n"))
        self.assertFalse(MIG.startswith("-- körs efter:"))
        for f in ("legacy_pass_probe.py", "real_suite_probe.py"):
            t = (ROOT / "docs/reviews/nightly-isolation-2026-11-15" / f).read_text(encoding="utf-8")
            listor = re.findall(r"[({]276, ?279,[0-9, ]*[)}]", t)
            self.assertTrue(listor, f)
            for lista in listor:
                nr = re.findall(r"\d{3}", lista)
                self.assertIn("343", nr, (f, lista))
                self.assertLess(nr.index("341"), nr.index("343"), (f, lista))
                self.assertTrue(all(n > "343" for n in nr[nr.index("343") + 1:]), (f, lista))
        # Den äldre proben installerar aldrig 341 och därför inte heller 343.
        legacy = (ROOT / "docs/reviews/nightly-isolation-2026-11-15/legacy_pass_probe.py").read_text(encoding="utf-8")
        self.assertIn("if number == 343:", legacy)
        bas = [f for f in ip.bas_ordning(str(ROOT), 999) if f]
        i343 = bas.index("supabase/migrations/" + MIG_NAMN)
        self.assertTrue(all(b.split("/")[-1][:3] > "343" for b in bas[i343 + 1:]), bas[i343:])
        for fore in ("339_stopp_aldrig_tyst.sql", "341_halsa_utan_modell.sql", "332_kort_startunderlag.sql"):
            self.assertLess(bas.index("supabase/migrations/" + fore), i343, fore)

    def test_status_reservation_och_driftordning(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        self.assertNotEqual("343" in status["ej_i_drift"], "343" in status["i_drift"])
        text = status["driftordning"]["343"]
        for ord_ in ("20 kr per natt", "https://minglemingle.se/", "tests/db/rokprov_343.sh", "zeus_selftest_rokprov_343 10/10",
                     "343 driftsätts efter 341", "Återställs före 341 och 339"):
            self.assertIn(ord_, text)
        for fn, (fore, efter) in ERSATTA.items():
            self.assertIn("%s… -> %s…" % (fore[:8], efter[:8]), text, fn)
        self.assertEqual(z.forutsattningar("343", MIG, status), ["185", "186", "229", "253", "332", "339", "341"])
        res = json.loads((ROOT / "docs/zeus/RESERVATIONER.json").read_text(encoding="utf-8"))
        rad = [m for m in res["migrationer"] if m["nummer"] == 343]
        self.assertEqual(len(rad), 1)
        self.assertEqual((rad[0]["agare"], rad[0]["gren"]), ("claude", "claude/rokprov-343"))
        self.assertTrue([x for x in res["uppdrag"] if x["id"] == "mig-343" and x["gren"] == "claude/rokprov-343"])
        # Inget drift-ja läggs av byggaren: Tobias ja binds till filens sha256 i en egen ändring.
        ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))["migrationer"]
        if "343" in ja:
            import hashlib
            for fil, nyckel in (("supabase/migrations/" + MIG_NAMN, "sql_sha256"), ("supabase/rollback/" + MIG_NAMN, "rollback_sha256")):
                self.assertEqual(hashlib.sha256((ROOT / fil).read_bytes()).hexdigest(), ja["343"][nyckel], fil)

    def test_provets_mutationer_traffar_migrationen(self):
        """Varje mutation i rokprov_343.sh ska träffa exakt ett ställe i migrationen (annars prövar den ingenting)."""
        block = PROV[PROV.index("M = {"):PROV.index("\n}\n", PROV.index("M = {"))]
        par = re.findall(r'^ "([a-z_0-9]+)": \("(.*)", "(.*)"\),$', block, re.M)
        listor = re.findall(r'^ "([a-z_0-9]+)": \[\("(.*)", "(.*)"\)\],$', block, re.M)
        efter = re.findall(r'^ "([a-z_0-9]+)": ers\("([^"]+)", "(.*)", "(.*)"\),$', block, re.M)
        namn = re.search(r'^MUTATIONER="([^"]+)"$', PROV, re.M).group(1).split()
        self.assertEqual(sorted(namn), sorted([p[0] for p in par] + [p[0] for p in listor] + [p[0] for p in efter]))
        self.assertGreaterEqual(len(namn), 25)
        for p, gammal, _ in par + listor:
            gammal = gammal.encode().decode("unicode_escape").encode("latin-1").decode("utf-8")
            self.assertEqual(MIG.count(gammal), 1, p)
        # Mutationerna efter installationen ändrar en av de nio ersatta källorna.
        for p, fn, _, _ in efter:
            self.assertIn(fn, ERSATTA, p)
        # Taket, hälsoregeln och "inga ägarfrågor" har var sin mutation (minst).
        for m in ("utan_tak", "svepet_stoppar_inte_vid_taket", "halsan_gron_under_malet", "regeln_ej_inkopplad", "utan_dampning",
                  "stoppvakten_fragar", "planeringen_ser_sandladan", "utdelningen_tar_importerade", "bindningen_utan_repo", "mandat_med_publicera",
                  "moln_utan_tak", "urvalet_utan_tak", "bindningen_utan_carneteg_org", "bindningen_utan_sjalv", "dampar_bunt_med_annat_projekt"):
            self.assertIn(m, namn)
        self.assertIn("REPRO=15", PROV)
        self.assertEqual(len(re.findall(r"^select 'repro [a-z_]+ ' \|\| case", PROV, re.M)), 15)
        # Molnkörningens tidsgräns: hindret, triggern, urvalet och den pågående körningens kostnad.
        for m in ("moln_hinder_tid_auto", "kostnad_pagaende_tid_auto", "moln_trigger_utan_order", "urvalet_utan_order"):
            self.assertIn(m, namn)

    def test_inget_utanfor_uppdraget(self):
        """Övertagandet av Mingles sida ingår inte i R1, och Zeus egen kod rörs aldrig."""
        k = kod(DRIFT)
        for forbjudet in ("netlify", "zeus_projekt_publicerad", "zeus_projektmandat_tillagg", "project-zeus'", "automerge"):
            self.assertNotIn(forbjudet, k.lower(), forbjudet)
        self.assertNotIn("Carneteg/Project-Zeus", DRIFT)


if __name__ == "__main__":
    unittest.main()
