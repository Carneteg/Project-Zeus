"""zeus-drift-godkand: migration i drift efter Tobias godkännande i GitHub-miljön zeus-drift.

Ingen SQL körs mot drift här. Management API och GitHub är attrapper; filerna läses ur repot."""
import datetime
import hashlib
import io
import json
import re
import sys
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from scripts import zeus_drift_godkand as z  # noqa: E402

WF = ROOT / ".github" / "workflows" / "zeus-drift-godkand.yml"
TOKEN = "sbp_hemlig_prov_0123456789abcdef0123"
RUN = "123456789"
MAIN = "a" * 40
NU = datetime.datetime(2026, 11, 7, 9, 30, tzinfo=datetime.timezone.utc)


def lint(namn, niva, nyckel):
    return {"name": namn, "level": niva, "cache_key": nyckel}


def lints(sd=137):
    ut = [lint("rls_enabled_no_policy", "INFO", "rls_%d" % i) for i in range(13)]
    ut += [lint("authenticated_security_definer_function_executable", "WARN", "sd_%d" % i) for i in range(sd)]
    ut.append(lint("auth_leaked_password_protection", "WARN", "lpp"))
    return ut


class FakeApi:
    """Management API och GitHub API: svarar på URL, metod och SQL-mönster och loggar varje anrop."""

    def __init__(self):
        self.anrop = []
        self.godkannanden = [{"state": "approved", "user": {"login": "Carneteg"},
                              "environments": [{"name": "zeus-drift"}], "comment": ""}]
        self.nodstopp = False
        self.installerade = [{"version": "20261106183545", "name": "255_totaltak_10000"}]
        self.advisors = [lints(), lints()]
        self.arenden = False
        self.ja = []
        self.torr_fel = None
        self.test_fel = None
        self.lagrad = None          # None = md5 av det som applicerades
        self.ddl = None             # None = alla rader med markören, i flödet
        self.apply_kod = 200
        self.apply_installerar = False   # med apply_kod != 200: installeras migrationen ändå (svaret gick förlorat)
        self.syns_efter = 0              # antal list_migrations efter apply innan posten syns
        self.vantande = None
        self.applicerat = []
        self.torr_tx_bruten = False
        self.miljo = {"name": "zeus-drift", "deployment_branch_policy": {"protected_branches": False,
                                                                          "custom_branch_policies": True},
                      "protection_rules": [{"type": "required_reviewers", "prevent_self_review": False,
                                            "reviewers": [{"type": "User", "reviewer": {"login": "Carneteg"}}]},
                                           {"type": "branch_policy"}]}
        self.miljo_kod = 200

    def __call__(self, url, method="GET", headers=None, body=None, timeout=0):
        self.anrop.append((url, method, headers, body))
        if url.startswith("https://api.github.com/"):
            assert headers["Authorization"] == "Bearer gh-prov"
            if url.endswith("/actions/runs/%s/approvals" % RUN):
                return 200, self.godkannanden
            if url.endswith("/environments/zeus-drift"):
                return self.miljo_kod, self.miljo
            return 404, {}
        assert headers["Authorization"] == "Bearer " + TOKEN
        if url.endswith("/advisors/security"):
            return 200, {"lints": self.advisors.pop(0) if len(self.advisors) > 1 else self.advisors[0]}
        if url.endswith("/database/migrations") and method == "GET":
            if self.vantande is not None:
                self.syns_efter -= 1
                if self.syns_efter <= 0:
                    self.installerade.append(self.vantande)
                    self.vantande = None
            return 200, list(self.installerade)
        if url.endswith("/database/migrations") and method == "POST":
            if self.apply_kod != 200:
                if self.apply_installerar:
                    self.applicerat.append((body, headers.get("Idempotency-Key")))
                    self.vantande = {"version": "2026110709%04d" % len(self.applicerat), "name": body["name"]}
                return self.apply_kod, {"message": "ERROR: 42501: permission denied for secret 'x'"}
            self.applicerat.append((body, headers.get("Idempotency-Key")))
            self.installerade.append({"version": "2026110709%04d" % len(self.applicerat), "name": body["name"]})
            return 200, []
        assert url.endswith("/database/query"), url
        sql = body["query"]
        m = re.findall(r"raise exception '(zeus_drift_(?:torr|sjalvtest)_(?:ok|fel)_[0-9a-f]+):", sql)
        if sql.startswith("begin;") or sql.startswith("do $zeus_drift_kontroll$"):
            ok_ord = next(o for o in m if "_ok_" in o)
            fel_ord = next(o for o in m if "_fel_" in o)
            tester = re.findall(r"from public\.(zeus_selftest_[a-z0-9_]+)\(\)", sql)
            torr = sql.startswith("begin;")
            fel = self.torr_fel if torr else self.test_fel
            if torr and self.torr_tx_bruten:
                return 400, {"message": "ERROR: P0001: %s: zeus_drift_tx_bruten" % fel_ord}
            if fel:
                return 400, {"message": "ERROR: P0001: %s: x |%s 0/1" % (fel_ord, fel)}
            sammanf = " ".join("%s 3/3" % t for t in tester)
            return 400, {"message": "ERROR: P0001: %s:%s%s\nCONTEXT: PL/pgSQL" % (
                ok_ord, "rader: inga | " if torr else " ", sammanf)}
        if "from zeus_installningar where nyckel = 'nodstopp'" in sql:
            return 201, [{"varde": self.nodstopp}]
        if "to_regclass('public.zeus_arende')" in sql:
            return 201, [{"finns": self.arenden}]
        if "fragat_av in ('ddl_vakt', 'merge_vakt')" in sql:
            return 201, [{"id": "0badc0de", "fragat_av": "merge_vakt", "rubrik": "Merge utanför verkställaren: PR #1"}]
        if "from zeus_arende" in sql:
            return 201, []
        if "typ = 'drift_migration'" in sql:
            return 201, list(self.ja)
        if "clock_timestamp()" in sql:
            return 201, [{"t": "2026-11-07 09:30:00+00"}]
        if "count(*)::int as n from supabase_migrations.schema_migrations" in sql:
            namn = re.search(r"where name = '([^']+)'", sql).group(1)
            return 201, [{"n": sum(1 for m in self.installerade if m["name"] == namn)}]
        if "supabase_migrations.schema_migrations" in sql:
            if self.lagrad is not None:
                return 201, [self.lagrad]
            q = self.applicerat[-1][0]["query"]
            return 201, [{"n": 1, "m": hashlib.md5(q.encode()).hexdigest()}]
        if "from zeus_ddl_logg" in sql:
            return 201, [self.ddl or {"alla": 4, "i_flodet": 4, "egna_utanfor": 0, "andra": 0}]
        raise AssertionError("oväntad SQL: " + sql[:200])

    def applicerade_namn(self):
        return [b["name"] for b, _ in self.applicerat]


def korning(api, status=None, vantat=None):
    sb = z.Supabase(TOKEN, http=api)
    gh = z.GitHub("gh-prov", http=api)
    utdata = []
    vantat = [] if vantat is None else vantat
    k = z.Korning(sb, gh, RUN, MAIN, logg=utdata.append, nu=lambda: NU, vanta=vantat.append)
    return k, utdata


def status_och_plan(nummer):
    status = json.loads(z.STATUS.read_text(encoding="utf-8"))
    plan = z.forbered(nummer, status)
    return status, plan, json.loads(z.plan_till_json(plan))


class Indata(unittest.TestCase):
    def test_ett_nummer_eller_en_kommalista(self):
        self.assertEqual(z.las_nummer("131"), ["131"])
        self.assertEqual(z.las_nummer(" 252, 253 "), ["252", "253"])
        for fel in ("", "13", "1311", "131;drop", "131,131", "abc", ",".join(["%03d" % i for i in range(11)]),
                    "131 222", "$(id)"):
            with self.subTest(fel=fel), self.assertRaises(z.Stopp):
                z.las_nummer(fel)


class Forbered(unittest.TestCase):
    def setUp(self):
        self.status = json.loads(z.STATUS.read_text(encoding="utf-8"))

    def test_en_vantande_migration_ger_plan_med_sha256_och_destruktiva_rader(self):
        plan = z.forbered(["237"], self.status)
        self.assertEqual(len(plan), 1)
        p = plan[0]
        data = (ROOT / p["fil"]).read_bytes()
        self.assertEqual(p["sha256"], hashlib.sha256(data).hexdigest())
        self.assertEqual(p["storlek"], len(data))
        self.assertTrue(p["sjalvtester"])
        self.assertTrue(all(re.search(r"(?i)drop|delete|truncate", rad) for _, rad in p["destruktiva"]))
        md = z.plan_md(plan, MAIN)
        self.assertIn(p["sha256"], md)
        self.assertIn("%d byte" % len(data), md)
        self.assertIn("Rader med drop, delete eller truncate (%d)" % len(p["destruktiva"]), md)

    def test_nummer_som_redan_ar_i_drift_eller_inte_vantar_stoppar(self):
        for nr in ("255", "999"):
            with self.subTest(nr=nr), self.assertRaises(z.Stopp):
                z.forbered([nr], self.status)

    def test_forutsattningar_ska_vara_i_drift_eller_fore_i_listan(self):
        with self.assertRaisesRegex(z.Stopp, "253 kräver 252"):
            z.forbered(["253"], self.status)
        self.assertEqual([p["nr"] for p in z.forbered(["252", "253"], self.status)], ["252", "253"])
        with self.assertRaisesRegex(z.Stopp, "253 kräver 252"):
            z.forbered(["253", "252"], self.status)
        self.assertIn("252", z.forutsattningar("253", z.migrationsfil("253").read_text(encoding="utf-8"), self.status))

    def test_forutsattningar_ur_driftordning_och_fil(self):
        status = {"driftordning": {"900": "Kräver 101, 102 och 103 (spärr överst). Kör efter 104. 905 före 906."}}
        text = "-- Driftordning: kräver 107 och\n-- 108.\ndo $$ begin raise exception '900 kräver 109, 110'; end $$;\n" \
               "-- 911 kräver 912\n"
        self.assertEqual(z.forutsattningar("900", text, status), ["101", "102", "103", "104", "107", "108", "109", "110"])

    def test_exakt_en_fil_och_ett_sjalvtest(self):
        with tempfile.TemporaryDirectory() as d:
            rot = Path(d)
            (rot / "supabase" / "migrations").mkdir(parents=True)
            status = {"i_drift": [], "ej_i_drift": ["900", "901", "902"], "driftordning": {}}
            (rot / "supabase/migrations/900_a.sql").write_text("select 1;\n")
            (rot / "supabase/migrations/900_b.sql").write_text("select 1;\n")
            (rot / "supabase/migrations/902_c.sql").write_text(
                "-- create function zeus_selftest_bara_kommentar()\nselect 1;\n")
            for nr, fel in (("900", "2 filer"), ("901", "0 filer"), ("902", "inget självtest")):
                with self.subTest(nr=nr), self.assertRaisesRegex(z.Stopp, fel):
                    z.forbered([nr], status, rot)

    def test_sjalvtester_utan_argument_i_filens_ordning(self):
        text = ("create or replace function zeus_selftest_b() returns table (test text, ok boolean)\n"
                "create function public.zeus_selftest_a ( ) returns setof record\n"
                "create function zeus_selftest_med_arg(p int)\n"
                "create function zeus_fore253_selftest_x()\n"
                "-- create function zeus_selftest_kommentar()\n")
        self.assertEqual(z.sjalvtester(text), ["zeus_selftest_b", "zeus_selftest_a"])


class Transaktionskontroll(unittest.TestCase):
    """Granskningen av c4b3aad5: en toppnivå-commit i filen committar torrkörningen före dess raise."""

    def test_toppniva_commit_avvisas_i_forbered(self):
        with tempfile.TemporaryDirectory() as d:
            rot = Path(d)
            (rot / "supabase" / "migrations").mkdir(parents=True)
            status = {"i_drift": [], "ej_i_drift": ["900"], "driftordning": {}}
            (rot / "supabase/migrations/900_a.sql").write_text(
                "begin;\ncreate table bevis_commit(x int);\ncreate function public.zeus_selftest_y() returns table"
                " (test text, ok boolean) language sql as $$ select 'a'::text, true $$;\ncommit;\n")
            with self.assertRaisesRegex(z.Stopp, r"transaktionskontroll på toppnivå \(rad 1: begin, rad 4: commit\)"):
                z.forbered(["900"], status, rot)

    def test_varje_sats_som_styr_transaktionen(self):
        for sats in ("commit", "COMMIT AND CHAIN", "end", "end transaction", "rollback", "abort", "savepoint s",
                     "release savepoint s", "release s", "prepare transaction 'x'", "commit prepared 'x'",
                     "rollback prepared 'x'", "start transaction", "begin", "begin work", "Begin isolation level serializable"):
            with self.subTest(sats=sats):
                self.assertTrue(z.transaktionskontroll("create table a(x int);\n  %s;\nselect 1;\n" % sats))
        self.assertEqual(z.transaktionskontroll("select 1;\n-- x\n/* y */ commit;\n"), [(3, "commit")])
        self.assertTrue(z.transaktionskontroll("create function f() returns int language sql\nbegin atomic\n"
                                               "select 1;\nend;\n"))

    def test_begin_end_i_dollarkropp_strang_och_kommentar_godtas(self):
        text = ("create or replace function public.zeus_selftest_a() returns table (test text, ok boolean)\n"
                "language plpgsql as $$\nbegin\n  begin\n    perform 1;\n  exception when others then null;\n"
                "  end;\n  return query select 'x'::text, true;\nend;\n$$;\n"
                "do $zeus$ begin commit; end $zeus$;\n"
                "do $$ declare s text := $q$ ; commit; $q$; begin null; end $$;\n"
                "select '; commit; ''; end;', \"; rollback;\" from (select 1) as \"x\"\"y\";\n"
                "select E'\\'; commit; \\\\', 2;\n"
                "-- ; commit;\n/* ; commit; /* nästlad ; end; */ ; rollback; */ select 3;\n"
                "select $1, a$b$c from t;\n")
        self.assertEqual(z.transaktionskontroll(text), [])

    def test_oavslutat_citat_eller_kommentar_stoppar(self):
        for text in ("select 'a;\n", "select \"a;\n", "do $$ begin; commit;\n", "/* /* */ commit;\n",
                     "select E'\\';\n"):
            with self.subTest(text=text), self.assertRaises(z.Stopp):
                z.transaktionskontroll(text)

    def test_de_nio_vantande_filerna_godtas_och_150_151_169_avvisas(self):
        status = json.loads(z.STATUS.read_text(encoding="utf-8"))
        for nr in ("237", "243", "247", "248", "249", "250", "251", "252", "253"):
            with self.subTest(nr=nr):
                self.assertEqual(z.transaktionskontroll(z.migrationsfil(nr).read_text(encoding="utf-8")), [])
        for nr in status["ej_i_drift"]:
            with self.subTest(nr=nr):
                self.assertEqual(z.transaktionskontroll(z.migrationsfil(nr).read_text(encoding="utf-8")), [])
        for nr in ("150", "151", "169"):
            with self.subTest(nr=nr):
                fynd = [s for _, s in z.transaktionskontroll(z.migrationsfil(nr).read_text(encoding="utf-8"))]
                self.assertEqual(fynd, ["begin", "commit"])

    def test_skelettet_behaller_radnumren(self):
        text = "select '\n;\n' as a;\n/*\n*/\ncommit;\n"
        self.assertEqual(z.sql_skelett(text).count("\n"), text.count("\n"))
        self.assertEqual(z.transaktionskontroll(text), [(6, "commit")])


class KortextOchMd5(unittest.TestCase):
    def test_markor_och_fil_utan_sista_radbrytning(self):
        k = z.korttext("create table x();\nselect 1;\n", "131", RUN)
        # Ordagrant den form som docs/SAMARBETE.md och de tidigare kvittona skriver, med mellanslag.
        self.assertEqual(k, "select set_config('zeus.drift_ja', '131 Tobias godkände körningen i GitHub-miljön "
                            "zeus-drift, run 123456789', true);\ncreate table x();\nselect 1;")
        samarbete = (ROOT / "docs" / "SAMARBETE.md").read_text(encoding="utf-8")
        self.assertIn("select set_config('zeus.drift_ja', 'NNN <var ja finns>', true);", samarbete)
        self.assertEqual(z.MARKORRAD % "NNN <var ja finns>", "select set_config('zeus.drift_ja', 'NNN <var ja finns>', true);")
        self.assertEqual(z.md5(k), hashlib.md5(k.encode("utf-8")).hexdigest())
        self.assertEqual(z.korttext("select 1;", "131", RUN).split("\n", 1)[1], "select 1;")
        for nr, run in (("13", RUN), ("131", "1;drop"), ("131", "")):
            with self.subTest(nr=nr, run=run), self.assertRaises(z.Stopp):
                z.marke(nr, run)

    def test_torrkorningen_ar_hela_texten_i_en_transaktion_som_rullas_tillbaka(self):
        k = z.korttext("select 1;\n", "131", RUN)
        sql = z.torrkorning_sql(k, ["zeus_selftest_a"], "zeus_drift_torr_ok_x", "zeus_drift_torr_fel_x")
        self.assertTrue(sql.startswith("begin;\n" + z.TX_SPARA + "\n" + k + "\n"))
        self.assertTrue(sql.endswith("rollback;"))
        # Vakten: samma transaktion vid självtesterna som direkt efter begin, annars fel med tx_bruten.
        self.assertIn("is distinct from txid_current()::text", sql)
        self.assertIn("raise exception 'zeus_drift_torr_fel_x: zeus_drift_tx_bruten'", sql)
        self.assertNotIn("txid_current", z.sjalvtest_block(["zeus_selftest_a"], "a", "b"))
        self.assertIn("raise exception 'zeus_drift_torr_ok_x:%'", sql)
        self.assertIn("from public.zeus_selftest_a()", sql)

    def test_sjalvtestsvaret_bara_raknevark(self):
        ok, text = z.tolka_raise(400, {"message": "ERROR: zok: zeus_selftest_a 3/3 hemlig_data\nCONTEXT"},
                                 "zok", "zfel")
        self.assertTrue(ok)
        self.assertEqual(text, "zeus_selftest_a 3/3 ***")
        self.assertFalse(z.tolka_raise(200, [], "zok", "zfel")[0])
        self.assertFalse(z.tolka_raise(400, {"message": "zok: a zok: b"}, "zok", "zfel")[0])
        self.assertTrue(z.alla_godkanda("zeus_selftest_a 3/3 zeus_selftest_b 1/1", ["zeus_selftest_a", "zeus_selftest_b"]))
        self.assertFalse(z.alla_godkanda("zeus_selftest_a 2/3", ["zeus_selftest_a"]))
        self.assertFalse(z.alla_godkanda("zeus_selftest_a 0/0", ["zeus_selftest_a"]))
        self.assertFalse(z.alla_godkanda("zeus_selftest_ab 3/3", ["zeus_selftest_a"]))

    def test_advisors_i_fyra_hinkar(self):
        h = z.advisor_hinkar(lints() + [lint("x", "ERROR", "e"), lint("function_search_path_mutable", "WARN", "f")])
        self.assertEqual(h, (13, 1, 137, 1, 1))
        self.assertEqual(z.hinkar_text(h), "13/1/137/1 (+1 övriga)")
        self.assertEqual(z.baslinje(["246"]), (13, 0, 137, 1))
        self.assertEqual(z.baslinje(["253"]), (13, 0, 138, 1))
        status = json.loads(z.STATUS.read_text(encoding="utf-8"))
        self.assertEqual(z.forvantat_efter("253", (13, 0, 137, 1, 0), status), (13, 0, 138, 1, 0))
        self.assertEqual(z.forvantat_efter("131", (13, 0, 137, 1, 0), status), (13, 0, 137, 1, 0))


class Korning(unittest.TestCase):
    def kor(self, nummer, api, plan_godkand=None):
        status, plan, godkand = status_och_plan(nummer)
        k, utdata = korning(api)
        fel = None
        try:
            k.kor(plan, godkand if plan_godkand is None else plan_godkand, status)
        except z.Stopp as e:
            fel = e.orsak
        return k, utdata, fel, plan

    def test_lyckad_korning_md5_och_inga_hemligheter(self):
        api = FakeApi()
        k, utdata, fel, plan = self.kor(["131"], api)
        self.assertIsNone(fel)
        self.assertEqual(len(api.applicerat), 1)
        body, nyckel = api.applicerat[0]
        text = (ROOT / plan[0]["fil"]).read_text(encoding="utf-8")
        vantad = ("select set_config('zeus.drift_ja', '131 Tobias godkände körningen i GitHub-miljön zeus-drift, "
                  "run %s', true);\n%s" % (RUN, text[:-1] if text.endswith("\n") else text))
        self.assertEqual(body, {"query": vantad, "name": plan[0]["namn"]})
        self.assertEqual(nyckel, "zeus-drift-godkand-131-" + RUN)
        kv = k.kvitton[0]
        self.assertEqual(kv["md5"], hashlib.md5(vantad.encode()).hexdigest())
        self.assertTrue(kv["md5_ok"] and kv["sjalvtest_ok"] and kv["ddl_ok"] and kv["advisors_ok"])
        self.assertIsNone(kv["stopp"])
        self.assertEqual(kv["godkand_av"], "Carneteg")
        self.assertEqual(kv["advisors_efter"], "13/0/137/1")
        # Torrkörningen före apply; apply via migrationsendpointen, inte /database/query.
        ordning = [(u.rsplit("/", 2)[-2:], m, (b or {}).get("query", "")[:6]) for u, m, _, b in api.anrop]
        torr = next(i for i, o in enumerate(ordning) if o[2] == "begin;")
        apply = next(i for i, o in enumerate(ordning) if o[0] == ["database", "migrations"] and o[1] == "POST")
        self.assertLess(torr, apply)
        alla = "\n".join(utdata) + z.kvitton_till_json(k.kvitton) + z.kvitto_md(
            z.kvitton_fran_json(z.kvitton_till_json(k.kvitton))[0])
        self.assertNotIn(TOKEN, alla)
        self.assertNotIn("sbp_", alla)

    def test_utan_godkannande_kors_ingenting(self):
        for godk in ([], [{"state": "rejected", "user": {"login": "Carneteg"}, "environments": [{"name": "zeus-drift"}]}],
                     [{"state": "approved", "user": {"login": "nagon"}, "environments": [{"name": "zeus-drift"}]}],
                     [{"state": "approved", "user": {"login": "Carneteg"}, "environments": [{"name": "zeus-cloud"}]}]):
            with self.subTest(godk=godk):
                api = FakeApi()
                api.godkannanden = godk
                _, _, fel, _ = self.kor(["131"], api)
                self.assertIn("inget godkännande", fel)
                self.assertFalse([a for a in api.anrop if "supabase.com" in a[0]])

    def test_annan_plan_an_den_visade_kors_inte(self):
        api = FakeApi()
        _, _, fel, _ = self.kor(["131"], api, plan_godkand=[{"nr": "131", "fil": "x", "sha256": "0" * 64}])
        self.assertIn("planen skiljer sig", fel)
        self.assertEqual(api.anrop, [])

    def test_stopp_fore_apply_andrar_inget(self):
        fall = {
            "nödstoppet är på": lambda a: setattr(a, "nodstopp", True),
            "advisors före": lambda a: setattr(a, "advisors", [lints(136)]),
            "finns redan i drift": lambda a: a.installerade.append({"version": "1", "name": "131_x"}),
            "torrkörningen": lambda a: setattr(a, "torr_fel", " zeus_selftest_x: 1 av 1 rader inte ok"),
            "apply av 131 misslyckades": lambda a: setattr(a, "apply_kod", 403),
        }
        for orsak, andra in fall.items():
            with self.subTest(orsak=orsak):
                api = FakeApi()
                andra(api)
                k, _, fel, _ = self.kor(["131"], api)
                self.assertIn(orsak, fel)
                self.assertEqual(api.applicerat, [])
                self.assertEqual(k.kvitton, [])
                self.assertNotIn("secret 'x'", fel)

    def test_fel_efter_apply_ger_stoppkvitto_och_stoppar_listan(self):
        fall = {
            "lagrade texten": lambda a: setattr(a, "lagrad", {"n": 1, "m": "0" * 32}),
            "antal satser": lambda a: setattr(a, "lagrad", None) or setattr(a, "lagrad", {"n": 2, "m": "x"}),
            "självtesterna i drift": lambda a: setattr(a, "test_fel", " zeus_selftest_x: 1 av 3 rader inte ok"),
            "rader utan körningens markör": lambda a: setattr(a, "ddl", {"alla": 5, "i_flodet": 4, "egna_utanfor": 0,
                                                                          "andra": 1}),
            "utanför flödet": lambda a: setattr(a, "ddl", {"alla": 4, "i_flodet": 0, "egna_utanfor": 4, "andra": 0}),
            "advisors efter": lambda a: setattr(a, "advisors", [lints(), lints(138)]),
        }
        for orsak, andra in fall.items():
            with self.subTest(orsak=orsak):
                api = FakeApi()
                andra(api)
                k, _, fel, _ = self.kor(["131", "222"], api)
                self.assertIn(orsak, fel)
                self.assertEqual(api.applicerade_namn(), [z.migrationsfil("131").name[:-4]])
                self.assertEqual(len(k.kvitton), 1)
                self.assertIn(orsak.split()[0], k.kvitton[0]["stopp"])
                md = z.kvitto_md(z.kvitton_fran_json(z.kvitton_till_json(k.kvitton))[0])
                self.assertIn("STOPP", md)
                self.assertIn('"drift": "unexpected"', md)

    def test_apply_utan_svar_men_installerad_kontrolleras_anda(self):
        api = FakeApi()
        anrop = api.__call__

        def tidsgrans(url, method="GET", headers=None, body=None, timeout=0):
            svar = anrop(url, method, headers, body, timeout)
            if url.endswith("/database/migrations") and method == "POST":
                return 0, {"message": "nätverksfel: TimeoutError"}
            return svar
        status, plan, godkand = status_och_plan(["131"])
        k = z.Korning(z.Supabase(TOKEN, http=tidsgrans), z.GitHub("gh-prov", http=tidsgrans), RUN, MAIN,
                      logg=lambda _t: None, nu=lambda: NU)
        k.kor(plan, godkand, status)
        self.assertTrue(k.kvitton[0]["md5_ok"])
        self.assertIsNone(k.kvitton[0]["stopp"])

    def test_apply_utan_svar_och_inte_synlig_ger_stoppkvitto_med_okant_utfall(self):
        for kod in (0, 502, 504):
            with self.subTest(kod=kod):
                api = FakeApi()
                api.apply_kod = kod
                status, plan, godkand = status_och_plan(["131", "222"])
                vantat = []
                k, utdata = korning(api, vantat=vantat)
                with self.assertRaises(z.Stopp) as e:
                    k.kor(plan, godkand, status)
                self.assertIn(z.OKANT, e.exception.orsak)
                self.assertNotIn("inget ändrat", e.exception.orsak)
                self.assertEqual(vantat, [z.APPLY_FRAGA_VANTA] * z.APPLY_FRAGA_ANTAL)
                # Både list_migrations och den lagrade satsens md5 frågades efter varje väntan.
                md5_fragor = [b for u, m, _, b in api.anrop if u.endswith("/database/query")
                              and "count(*)::int as n from supabase_migrations" in b["query"]]
                self.assertEqual(len(md5_fragor), z.APPLY_FRAGA_ANTAL + 1)
                self.assertIn(k.kvitton[0]["md5"], md5_fragor[0]["query"])
                self.assertEqual([kv["nr"] for kv in k.kvitton], ["131"])
                kv = z.kvitton_fran_json(z.kvitton_till_json(k.kvitton))[0]
                self.assertTrue(kv["utfall_okant"])
                self.assertEqual(kv["ej_korda"], ["222"])
                self.assertEqual(z.kvitto_sokvag(kv), "docs/reviews/MIGRATION-131-DRIFT-STOPP-2026-11-07.md")
                md = z.kvitto_md(kv)
                self.assertIn("utfallet okänt", md)
                self.assertIn(z.OKANT, md)
                self.assertNotIn("inget ändrat", md)
                rubrik, text, utkast = z.kvitto_pr_text([kv])
                self.assertIn("utfallet okänt", rubrik)
                self.assertTrue(utkast)
                self.assertIn("**Kördes inte:** 222", text)
                self.assertNotIn("alla kontroller", text)

    def test_apply_utan_svar_som_syns_senare_kontrolleras(self):
        api = FakeApi()
        api.apply_kod = 0
        api.apply_installerar = True
        api.syns_efter = 3          # posten syns i list_migrations först vid tredje frågan efter apply
        status, plan, godkand = status_och_plan(["131"])
        vantat = []
        k, _ = korning(api, vantat=vantat)
        k.kor(plan, godkand, status)
        self.assertTrue(k.kvitton[0]["md5_ok"])
        self.assertIsNone(k.kvitton[0]["stopp"])
        self.assertTrue(vantat)

    def test_4xx_fran_apply_ar_inget_andrat_utan_vantan(self):
        api = FakeApi()
        api.apply_kod = 400
        vantat = []
        status, plan, godkand = status_och_plan(["131"])
        k, _ = korning(api, vantat=vantat)
        with self.assertRaisesRegex(z.Stopp, "inget ändrat"):
            k.kor(plan, godkand, status)
        self.assertEqual(vantat, [])
        self.assertEqual(k.kvitton, [])

    def test_torrkorning_som_bryter_transaktionen_ar_okant_inte_inget_andrat(self):
        api = FakeApi()
        api.torr_tx_bruten = True
        _, _, fel, _ = self.kor(["131"], api)
        self.assertIn("utfallet är okänt", fel)
        self.assertNotIn("inget ändrat", fel)
        self.assertEqual(api.applicerat, [])

    def test_kommalista_dar_ett_senare_nummer_stoppar_fore_apply(self):
        api = FakeApi()
        anrop = api.__call__

        def torr_fel_for_222(url, method="GET", headers=None, body=None, timeout=0):
            if body and body.get("query", "").startswith("begin;") and "222" in body["query"].split("\n", 3)[2]:
                api.torr_fel = " zeus_selftest_x: 1 av 1 rader inte ok"
            return anrop(url, method, headers, body, timeout)
        status, plan, godkand = status_och_plan(["131", "222"])
        k = z.Korning(z.Supabase(TOKEN, http=torr_fel_for_222), z.GitHub("gh-prov", http=torr_fel_for_222), RUN,
                      MAIN, logg=lambda _t: None, nu=lambda: NU, vanta=lambda _s: None)
        with self.assertRaisesRegex(z.Stopp, "torrkörningen av 222"):
            k.kor(plan, godkand, status)
        self.assertEqual([n[:3] for n in api.applicerade_namn()], ["131"])
        kv = z.kvitton_fran_json(z.kvitton_till_json(k.kvitton))
        self.assertEqual(len(kv), 1)
        self.assertIsNone(kv[0]["stopp"])
        self.assertEqual(kv[0]["stopp_fore_apply"]["nr"], "222")
        self.assertIn("Senare nummer i samma körning", z.kvitto_md(kv[0]))
        rubrik, text, utkast = z.kvitto_pr_text(kv)
        self.assertIn("222 stoppades före apply", rubrik)
        self.assertIn("**Lyckades** (alla kontroller höll): 131.", text)
        self.assertIn("**Stoppade före apply** (inte installerat): 222", text)
        self.assertNotIn("alla kontroller efter installationen höll", text)
        self.assertFalse(utkast)

    def test_kvitto_pr_text_nar_allt_lyckades(self):
        api = FakeApi()
        k, _, fel, _ = self.kor(["131", "222"], api)
        self.assertIsNone(fel)
        rubrik, text, utkast = z.kvitto_pr_text(z.kvitton_fran_json(z.kvitton_till_json(k.kvitton)))
        self.assertEqual(rubrik, "Kvitto: 131, 222 i drift (Tobias godkände run %s)" % RUN)
        self.assertIn("installerade 131, 222, och alla kontroller efter installationen höll", text)
        self.assertFalse(utkast)

    def test_miljon_maste_ha_tobias_som_required_reviewer_och_grenregel(self):
        """Granskningen av c4b3aad5: approvals skiljer inte på försök, så en omkörning kunde godtas med ett tidigare
        försöks godkännande om miljön saknar required reviewer."""
        fall = {
            "kunde inte läsas": lambda a: setattr(a, "miljo_kod", 403),
            "har inte Carneteg som required reviewer": lambda a: a.miljo.update(protection_rules=[]),
            "har inte Carneteg som required reviewer ": lambda a: a.miljo.update(protection_rules=[
                {"type": "required_reviewers", "reviewers": [{"type": "User", "reviewer": {"login": "nagon"}}]}]),
            "saknar grenregel": lambda a: a.miljo.update(deployment_branch_policy=None),
        }
        for orsak, andra in fall.items():
            with self.subTest(orsak=orsak):
                api = FakeApi()
                andra(api)
                _, _, fel, _ = self.kor(["131"], api)
                self.assertIn(orsak.strip(), fel)
                self.assertFalse([a for a in api.anrop if "supabase.com" in a[0]])

    def test_kommalista_i_ordning(self):
        api = FakeApi()
        k, _, fel, _ = self.kor(["131", "222"], api)
        self.assertIsNone(fel)
        self.assertEqual([n[:3] for n in api.applicerade_namn()], ["131", "222"])
        self.assertEqual([kv["nr"] for kv in k.kvitton], ["131", "222"])

    def test_med_253_blir_en_korning_utan_ja_ett_incidentarende_inte_ett_fel(self):
        api = FakeApi()
        api.arenden = True
        api.advisors = [lints(138)]
        api.ddl = {"alla": 4, "i_flodet": 0, "egna_utanfor": 4, "andra": 0}
        status, plan, godkand = status_och_plan(["131"])
        status["i_drift"] = status["i_drift"] + ["253"]
        k, utdata = korning(api)
        k.kor(plan, godkand, status)
        self.assertTrue(k.kvitton[0]["incident"])
        self.assertTrue(any("incidentärende" in r for r in utdata))
        md = z.kvitto_md(z.kvitton_fran_json(z.kvitton_till_json(k.kvitton))[0])
        self.assertIn("Känt brus", md)

    def test_ja_i_beslutskon_skrivs_ut_men_skrivs_aldrig(self):
        api = FakeApi()
        api.ja = [{"id": "d464110b", "status": "ja", "besvarad_at": "2026-11-07 08:00:00+00", "inom_24h": True}]
        k, utdata, fel, _ = self.kor(["131"], api)
        self.assertIsNone(fel)
        self.assertEqual(k.kvitton[0]["ja_fraga"], "d464110b")
        self.assertTrue(any("d464110b" in r for r in utdata))
        skrivande = [b["query"] for u, m, _, b in api.anrop if u.endswith("/database/query") and not b.get("read_only")]
        self.assertTrue(all(q.startswith("begin;") or q.startswith("do $zeus_drift_kontroll$") for q in skrivande))
        self.assertFalse([q for q in skrivande if re.search(r"(?i)\b(insert|update)\b[^;]*zeus_agarbeslut", q)])

    def test_252_och_253_med_253_advisors(self):
        api = FakeApi()
        api.advisors = [lints(137), lints(137), lints(138)]
        k, _, fel, _ = self.kor(["252", "253"], api)
        self.assertIsNone(fel)
        self.assertEqual([kv["advisors_efter"] for kv in k.kvitton], ["13/0/137/1", "13/0/138/1"])


class Kvittot(unittest.TestCase):
    def kvitto(self, **andra):
        text = z.migrationsfil("131").read_text(encoding="utf-8")
        k = {"nr": "131", "namn": z.migrationsfil("131").name[:-4], "fil": "supabase/migrations/%s" %
             z.migrationsfil("131").name, "main": MAIN, "run_id": RUN, "godkand_av": "Carneteg",
             "fil_sha256": "b" * 64, "md5": z.md5(z.korttext(text, "131", RUN)), "sha256": "c" * 64,
             "marke": z.marke("131", RUN), "torr": "rader: inga | zeus_selftest_x 3/3", "installerad": NU,
             "stopp": None, "version": "20261107093000", "sjalvtest": "zeus_selftest_x 3/3", "md5_ok": True,
             "sjalvtest_ok": True, "ddl_ok": True, "advisors_ok": True, "ddl": {"alla": 4, "egna_utanfor": 0},
             "advisors_fore": "13/0/137/1", "advisors_efter": "13/0/137/1"}
        k.update(andra)
        return z.kvitton_fran_json(z.kvitton_till_json([k]))[0]

    def test_kvittot_har_driftkvittots_falt(self):
        md = z.kvitto_md(self.kvitto())
        js = json.loads(md.split("```json\n", 1)[1].split("\n```", 1)[0])
        self.assertEqual(set(js), {"verified_at", "repository", "main_commit", "migration_ledger", "edge_functions",
                                   "database_checks", "security_checks", "drift", "evidence_refs", "verified_by"})
        self.assertEqual(js["drift"], "none")
        self.assertEqual(js["migration_ledger"][0]["version"], "20261107093000")
        self.assertIn("GitHub Actions run %s" % RUN, js["evidence_refs"])
        self.assertEqual(z.kvitto_sokvag(self.kvitto()), "docs/reviews/MIGRATION-131-DRIFT-2026-11-07.md")
        self.assertEqual(z.kvitto_sokvag(self.kvitto(stopp="x")), "docs/reviews/MIGRATION-131-DRIFT-STOPP-2026-11-07.md")

    def test_status_och_karta(self):
        k = self.kvitto()
        ny = json.loads(z.flytta_status(z.STATUS.read_text(encoding="utf-8"), k))
        self.assertNotIn("131", ny["ej_i_drift"])
        self.assertEqual(ny["i_drift"][-1], "131")
        self.assertIn("Driftsatt 2026-11-07 09:30 UTC av zeus-drift-godkand", ny["driftordning"]["131"])
        self.assertIn(k["md5"], ny["driftordning"]["131"])
        with self.assertRaises(z.Stopp):
            z.flytta_status(json.dumps(ny), k)
        karta = z.KARTA.read_text(encoding="utf-8")
        ny_karta = z.uppdatera_karta(karta, "131", "2026-11-07")
        self.assertIn(" migration:'131',\n datum:'2026-11-07',", ny_karta)
        self.assertEqual(len(ny_karta.splitlines()), len(karta.splitlines()))

    def test_kvitton_mellan_jobben_provas(self):
        rad = json.loads(z.kvitton_till_json([dict(self.kvitto())]))[0]
        for falt, varde in (("nr", "13"), ("main", "x"), ("godkand_av", "nagon"), ("marke", "131 annan"),
                            ("fil", "supabase/migrations/../x.sql"), ("run_id", "1;2")):
            with self.subTest(falt=falt):
                d = dict(rad, **{falt: varde})
                with self.assertRaises(z.Stopp):
                    z.kvitton_fran_json(json.dumps([d]))
        d = z.kvitton_fran_json(json.dumps([dict(rad, torr="a|b`c", version="x", ja_fraga="<b>",
                                                 advisors_efter="nej")]))[0]
        self.assertEqual((d["torr"], d["version"], d["ja_fraga"], d["advisors_efter"]), ("a/b'c", None, None, None))

    def test_kvittosteget_vagrar_med_nyckel_i_miljon(self):
        with mock.patch.dict("os.environ", {"SUPABASE_ACCESS_TOKEN": "x"}):
            with self.assertRaises(z.Stopp):
                z.skriv_kvitton([self.kvitto()], bygg=False)
            buf = io.StringIO()
            with redirect_stderr(buf):
                self.assertEqual(z.main(["--kvitto-skriv", "--bygg", "/tmp/x"]), 1)
                self.assertEqual(z.main(["--kvitto-pr", "--bygg", "/tmp/x"]), 1)
                self.assertEqual(z.main(["--forbered"]), 1)


class Main(unittest.TestCase):
    def test_forbered_skriver_plan_och_sammanfattning(self):
        with tempfile.TemporaryDirectory() as d:
            ut, summ = Path(d) / "out", Path(d) / "sum"
            env = {"ZEUS_DRIFT_MIGRATION": "252,253", "GITHUB_SHA": MAIN, "GITHUB_OUTPUT": str(ut),
                   "GITHUB_STEP_SUMMARY": str(summ)}
            with mock.patch.dict("os.environ", env, clear=True), redirect_stdout(io.StringIO()):
                self.assertEqual(z.main(["--forbered"]), 0)
            plan = json.loads(ut.read_text().split("plan=", 1)[1])
            self.assertEqual([p["nr"] for p in plan], ["252", "253"])
            self.assertIn(plan[1]["sha256"], summ.read_text())
            with mock.patch.dict("os.environ", dict(env, ZEUS_DRIFT_MIGRATION="253"), clear=True), \
                    redirect_stderr(io.StringIO()):
                self.assertEqual(z.main(["--forbered"]), 1)

    def test_kor_utan_nyckel_eller_med_fel_ref_stoppar(self):
        status, plan, godkand = status_och_plan(["131"])
        for env in ({}, {"SUPABASE_PROJECT_REF": "annat"}):
            with self.subTest(env=env):
                env = dict(env, ZEUS_DRIFT_MIGRATION="131", ZEUS_DRIFT_PLAN=json.dumps(godkand), GITHUB_SHA=MAIN,
                           GITHUB_RUN_ID=RUN)
                with mock.patch.dict("os.environ", env, clear=True), redirect_stderr(io.StringIO()):
                    with mock.patch.object(z, "_http", side_effect=AssertionError("nätverk")):
                        self.assertEqual(z.main(["--kor"]), 1)


class Workflow(unittest.TestCase):
    def setUp(self):
        self.text = WF.read_text(encoding="utf-8")

    def jobb(self, namn):
        return re.search(r"^  %s:\n(.*?)(?=^  [a-z]+:\n|\Z)" % namn, self.text, re.M | re.S).group(1)

    def test_bara_dispatch_bara_main_och_hemligheten_bara_i_kor(self):
        self.assertIn("on:\n  workflow_dispatch:\n    inputs:\n      migration:\n", self.text)
        self.assertNotIn("schedule:", self.text)
        self.assertNotIn("push:", self.text)
        for namn in ("forbered", "kor", "bygg", "kvitto"):
            with self.subTest(namn=namn):
                self.assertIn("github.ref == 'refs/heads/main'", self.jobb(namn))
                self.assertEqual("secrets." in self.jobb(namn), namn == "kor")
        self.assertEqual(self.text.count("secrets."), 1)
        kor = self.jobb("kor")
        self.assertIn("    needs: forbered\n", kor)
        self.assertIn("    environment: zeus-drift\n", kor)
        self.assertIn("    concurrency:\n      group: zeus-drift\n      cancel-in-progress: false\n", kor)
        self.assertIn('echo "::add-mask::${SUPABASE_ACCESS_TOKEN}"', kor)
        self.assertNotIn("set -x", self.text)
        self.assertNotIn("environment:", self.text.replace("    environment: zeus-drift\n", "", 1))

    def test_indata_aldrig_i_skalet_och_utcheckning_utan_token(self):
        for rad in self.text.splitlines():
            if rad.strip().startswith("run:") or rad.startswith("          python3"):
                self.assertNotIn("${{", rad)
        self.assertEqual(self.text.count("uses: actions/checkout@"), self.text.count("persist-credentials: false"))
        self.assertEqual(self.text.count("python3 -I scripts/zeus_drift_godkand.py"), 4)

    def test_behorigheter_ar_minsta_mojliga(self):
        def perms(namn):
            block = self.jobb(namn).split("    permissions:\n", 1)[1]
            rader = []
            for r in block.splitlines():
                if not r.startswith("      "):
                    break
                rader.append(r.strip())
            return set(rader)
        self.assertEqual(perms("forbered"), {"contents: read"})
        self.assertEqual(perms("kor"), {"contents: read", "actions: read"})
        self.assertEqual(perms("bygg"), {"contents: read"})
        self.assertEqual(perms("kvitto"), {"contents: write", "pull-requests: write"})
        self.assertNotIn("GITHUB_TOKEN", self.jobb("bygg"))
        self.assertNotIn("node ", self.jobb("kvitto"))

    def test_yaml_gar_att_lasa(self):
        try:
            import yaml
        except ImportError:
            self.skipTest("PyYAML saknas")
        d = yaml.safe_load(self.text)
        self.assertEqual(set(d["jobs"]), {"forbered", "kor", "bygg", "kvitto"})
        self.assertEqual(d["jobs"]["kor"]["environment"], "zeus-drift")
        self.assertEqual(d["jobs"]["kvitto"]["needs"], ["kor", "bygg"])
        self.assertEqual(d[True]["workflow_dispatch"]["inputs"]["migration"]["type"], "string")


if __name__ == "__main__":
    unittest.main()
