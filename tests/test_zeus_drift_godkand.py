"""zeus-drift-godkand: migration i drift efter Tobias godkännande i GitHub-miljön zeus-drift.

Ingen SQL körs mot drift här. Management API och GitHub är attrapper; filerna läses ur repot."""
import base64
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
# STATUS.json fryst som den var när #605 mergades: 243 sist i i_drift (advisors 13/0/145/1) och de åtta som återstår
# under ej_i_drift. Proven av flödet läser den, så att en kvitto-PR som flyttar ett nummer till i_drift inte ändrar
# dem. Proven av det riktiga repot (klassen RepotsStatus) håller i varje läge i kedjan.
FRYST_STATUS = ROOT / "tests" / "fixtures" / "STATUS-vid-605.json"
# 131 och 222 ströks 2026-11-14 (Tobias: "Stryk båda") och ligger i supabase/migrations/strukna/. Den
# frysta STATUS-kopian har dem kvar under ej_i_drift, och flödets prov använder dem som väntande exempel. Proven läser
# därför filerna ur strukna/; flödet självt (migrationsfil) ser bara supabase/migrations/NNN_*.sql.
STRUKNA_PROV = ("131", "222")
_riktig_migrationsfil = z.migrationsfil


class _StruckenFil(type(ROOT)):
    """Har sökvägen supabase/migrations/NNN_*.sql (som flödet och kvittona kräver) men läser filen ur strukna/."""
    kalla = None

    def read_bytes(self):
        return self.kalla.read_bytes()

    def read_text(self, *a, **k):
        return self.kalla.read_text(*a, **k)

    def open(self, *a, **k):
        return self.kalla.open(*a, **k)

    def is_file(self):
        return True

    def is_symlink(self):
        return False

    def exists(self, *a, **k):
        return self.kalla.exists()

    def stat(self, *a, **k):
        return self.kalla.stat(*a, **k)


def _migrationsfil_med_strukna(nr, rot=None):
    if nr in STRUKNA_PROV and (rot is None or Path(rot) == ROOT):
        filer = sorted((ROOT / "supabase" / "migrations" / "strukna").glob(nr + "_*.sql"))
        if len(filer) == 1:
            p = _StruckenFil(ROOT / "supabase" / "migrations" / filer[0].name)
            p.kalla = filer[0]
            return p
    return _riktig_migrationsfil(nr, rot)


_strukna_patch = mock.patch.object(z, "migrationsfil", _migrationsfil_med_strukna)


def setUpModule():
    _strukna_patch.start()


def tearDownModule():
    _strukna_patch.stop()


def fryst_text():
    return FRYST_STATUS.read_text(encoding="utf-8")


def fryst():
    return json.loads(fryst_text())


def med_fryst_status():
    """main() läser STATUS.json själv (forbered utan status, och --kor). Proven av main läser då den frysta kopian."""
    riktig = z.forbered
    return mock.patch.multiple(z, STATUS=FRYST_STATUS, forbered=lambda nummer, status=None, rot=None: riktig(
        nummer, fryst() if status is None and rot is None else status, rot))


def lint(namn, niva, nyckel):
    return {"name": namn, "level": niva, "cache_key": nyckel}


def lints(sd=145, rls=13):
    """Advisors i drift. Standard är läget efter 243 (13/0/145/1), som STATUS.json registrerar för 243."""
    ut = [lint("rls_enabled_no_policy", "INFO", "rls_%d" % i) for i in range(rls)]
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
        self.kvitto314 = False           # 314:s kvittokontroll finns i drift
        self.forsta314 = None            # svaret på frågan om 314:s första satser
        # Som i drift: ingen required reviewer (privat repo), bara grenregeln main (Tobias 2026-11-07).
        self.miljo = {"name": "zeus-drift", "deployment_branch_policy": {"protected_branches": False,
                                                                          "custom_branch_policies": True},
                      "protection_rules": [{"type": "branch_policy"}]}
        self.miljo_kod = 200
        self.grenregler = {"total_count": 1, "branch_policies": [{"id": 1, "name": "main", "type": "branch"}]}
        self.grenregler_kod = 200

    def __call__(self, url, method="GET", headers=None, body=None, timeout=0):
        self.anrop.append((url, method, headers, body))
        if url.startswith("https://api.github.com/"):
            assert headers["Authorization"] == "Bearer gh-prov"
            if url.endswith("/actions/runs/%s/approvals" % RUN):
                return 200, self.godkannanden
            if url.endswith("/environments/zeus-drift"):
                return self.miljo_kod, self.miljo
            if url.endswith("/environments/zeus-drift/deployment-branch-policies"):
                return self.grenregler_kod, self.grenregler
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
        if "has_function_privilege('authenticated'" in sql and sql.startswith("select "):
            return 201, [{"auth": 165, "anon": 0}]
        if "from zeus_installningar where nyckel = 'nodstopp'" in sql:
            return 201, [{"varde": self.nodstopp}]
        if "to_regprocedure('public.zeus_ddl_drift_kvitto_314()')" in sql:
            return 201, [{"finns_314": self.kvitto314}]
        if "public.zeus_ddl_egen_rad_314(pg_catalog.xid)" in sql and "from zeus_ddl_logg" in sql:
            self.fraga314 = sql
            return 201, [self.forsta314 or {"alla": 0, "vantade": 0}]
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


def skriv_ja(rot, *nummer):
    (rot / "supabase/migrations/DRIFT_JA.json").write_text(json.dumps(
        {"migrationer": {n: {"datum": "2026-11-07", "citat": "prov"} for n in nummer}}), encoding="utf-8")


def prov_ja():
    """Proven kör 131 och 222, som inte står i DRIFT_JA.json: de läggs till ovanpå den riktiga listan."""
    riktig = z.las_drift_ja
    return mock.patch.object(z, "las_drift_ja", lambda rot=None: dict(
        riktig(rot), **{"131": '2026-11-07: "prov"', "222": '2026-11-07: "prov"'}))


def status_och_plan(nummer):
    status = fryst()
    with prov_ja():
        plan = z.forbered(nummer, status)
    return status, plan, json.loads(z.plan_till_json(plan))


class StruknaMigrationer(unittest.TestCase):
    """Qodo på #805: utan provens ersättning ser flödet inte 131 och 222; de kan inte förberedas för drift."""

    def test_strukna_finns_inte_for_flodet_och_stoppas(self):
        for nr in STRUKNA_PROV:
            with self.subTest(nr=nr):
                self.assertEqual(sorted((ROOT / "supabase" / "migrations").glob(nr + "_*.sql")), [])
                self.assertEqual(len(sorted((ROOT / "supabase" / "migrations" / "strukna").glob(nr + "_*.sql"))), 1)
                with self.assertRaisesRegex(z.Stopp, "0 filer supabase/migrations/%s_\\*\\.sql" % nr):
                    _riktig_migrationsfil(nr)
                with prov_ja(), mock.patch.object(z, "migrationsfil", _riktig_migrationsfil), \
                        self.assertRaises(z.Stopp):
                    z.forbered([nr], fryst())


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
        self.status = fryst()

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
        with mock.patch.object(z, "las_drift_ja", lambda rot=None: {"255": "x", "999": "x"}):
            for nr, orsak in (("255", "redan under i_drift"), ("999", "inte under ej_i_drift")):
                with self.subTest(nr=nr), self.assertRaisesRegex(z.Stopp, orsak):
                    z.forbered([nr], self.status)

    def test_sandlada_492_bundet_driftprov(self):
        status = z.migrationsstatus.las(ROOT)
        status['i_drift'] = [n for n in status['i_drift'] if n != '492']
        status['ej_i_drift'] = sorted(set(status['ej_i_drift']) | {'492'})
        plan = z.forbered(['492'], status=status)[0]
        self.assertEqual(plan['kraver'], ['343', '475'])
        self.assertEqual(plan['sjalvtester'], ['zeus_selftest_sandlada_492'])
        self.assertEqual(plan['antal'], {'zeus_selftest_sandlada_492': 4})
        self.assertNotIn('zeus_selftest_sandlada_492', plan['text'])
        post = json.loads((ROOT / 'supabase/migrations/DRIFT_JA.json').read_text(encoding='utf-8'))['migrationer']['492']
        rollback = ROOT / 'supabase/rollback/492_sandlada.sql'
        self.assertEqual(post['rollback_sha256'], hashlib.sha256(rollback.read_bytes()).hexdigest())
        self.assertEqual(plan['sha256'], post['sql_sha256'])

    def test_nummer_utanfor_drift_ja_stoppas(self):
        """Tobias 2026-11-07: grinden är listan supabase/migrations/DRIFT_JA.json. Ett nummer som väntar i
        STATUS.json men saknas i listan stoppas i forbered, före varje nyckel."""
        self.assertEqual(sorted(z.las_drift_ja()),
                         ['237', '240', '243', '247', '248', '249', '250', '251', '252', '253', '261', '262', '263', '264', '265', '267', '268', '269', '270', '271', '272', '273', '274', '275', '276', '277', '278', '279', '280', '281', '282', '283', '284', '285', '286', '287', '292', '293', '294', '295', '297', '299', '300', '301', '302', '303', '304', '305', '306', '307', '308', '309', '310', '312', '313', '314', '315', '316', '317', '318', '319', '320', '322', '323', '324', '325', '326', '327', '328', '329', '330', '331', '332', '333', '334', '335', '336', '337', '338', '339', '340', '341', '342', '343', '344', '345', '346', '347', '348', '349', '350', '352', '353', '354', '355', '356', '357', '358', '361', '363', '364', '365', '366', '367', '370', '371', '372', '373', '374', '375', '376', '377', '382', '383', '384', '385', '386', '388', '389', '390', '395', '399', '400', '401', '403', '404', '405', '407', '408', '409', '410', '411', '412', '415', '416', '417', '418', '419', '420', '421', '423', '424', '425', '426', '427', '428', '429', '430', '431', '433', '434', '435', '436', '437', '439', '440', '441', '442', '443', '444', '445', '446', '447', '448', '449', '450', '451', '452', '453', '454', '455', '456', '457', '460', '461', '462', '463', '464', '465', '466', '469', '470', '472', '473', '474', '475', '476', '479', '480', '481', '483', '484', '485', '487', '488', '489', '490', '492', '493', '494', '495', '496', '497', '498', '499', '500', '501', '502', '505', '506', '507', '508', '509', '510', '511', '512', '513', '514', '515', '516', '517', '518', '519', '520', '521', '523', '524', '525', '526', '527', '528', '529', '530', '531', '532', '533', '534', '536', '537', '539', '540', '541'])
        for nr in ("131", "222"):
            with self.subTest(nr=nr), self.assertRaisesRegex(z.Stopp, "står inte i supabase/migrations/DRIFT_JA"):
                z.forbered([nr], self.status)
        with self.assertRaisesRegex(z.Stopp, "131 står inte i"):
            z.forbered(["252", "131"], self.status)
        plan = z.forbered(["252", "253"], self.status)
        self.assertEqual([p["ja"] for p in plan], ['2026-11-06: "243, 249, 251, 252 nd 253 is yes"'] * 2)
        ja = json.loads(z.DRIFT_JA.read_text(encoding="utf-8"))
        self.assertEqual(ja["beslut_utan_vantan"]["citat"], "det är okej att den inte väntar på mig")
        self.assertEqual(ja["beslut_utan_vantan"]["datum"], "2026-11-07")
        for nr in ("237", "247", "248", "250"):
            self.assertIn("koordinatorn", ja["migrationer"][nr]["kalla"])
            self.assertIn("(237)", ja["migrationer"][nr]["citat"])
        self.assertIn("Tobias ja (DRIFT_JA.json)", z.plan_md(plan, MAIN))
        with tempfile.TemporaryDirectory() as d:
            rot = Path(d)
            (rot / "supabase" / "migrations").mkdir(parents=True)
            with self.assertRaisesRegex(z.Stopp, "DRIFT_JA.json saknas"):
                z.las_drift_ja(rot)
            for fel in ('[]', '{"migrationer": {"23": {"datum": "2026-11-07", "citat": "ja"}}}',
                        '{"migrationer": {"237": {"datum": "igår", "citat": "ja"}}}',
                        '{"migrationer": {"237": {"datum": "2026-11-07", "citat": " "}}}', 'inte json'):
                with self.subTest(fel=fel):
                    (rot / "supabase/migrations/DRIFT_JA.json").write_text(fel, encoding="utf-8")
                    with self.assertRaises(z.Stopp):
                        z.las_drift_ja(rot)

    def test_versionsbundet_drift_ja_stoppar_andrad_sql(self):
        with tempfile.TemporaryDirectory() as d:
            rot = Path(d)
            m = rot / "supabase" / "migrations"
            m.mkdir(parents=True)
            sql = m / "272_cockpit.sql"
            sql.write_bytes(b"select 1;\n")
            approval = {"datum": "2026-11-08", "citat": "ja", "sql_sha256": hashlib.sha256(sql.read_bytes()).hexdigest()}
            def save():
                (m / "DRIFT_JA.json").write_text(json.dumps({"migrationer": {"272": approval}}), encoding="utf-8")
            save()
            self.assertIn("272", z.las_drift_ja(rot))
            sql.write_bytes(b"select 2;\n")
            with self.assertRaisesRegex(z.Stopp, "nytt godkännande krävs"):
                z.las_drift_ja(rot)
            approval["sql_sha256"] = "fel"
            save()
            with self.assertRaisesRegex(z.Stopp, "ogiltig sql_sha256"):
                z.las_drift_ja(rot)
            del approval["sql_sha256"]
            save()
            self.assertIn("272", z.las_drift_ja(rot), "befintliga äldre ja utan versionsfält har samma beteende")

    def test_kor_provar_listan_igen(self):
        """Jobbet kor räknar om planen från samma checkout (github.sha), med listan; ett nummer utan ja i planen
        körs inte."""
        api = FakeApi()
        status, plan, godkand = status_och_plan(["131"])
        plan[0]["ja"] = None
        k, _ = korning(api)
        with self.assertRaisesRegex(z.Stopp, "saknar Tobias ja"):
            k.kor(plan, godkand, status)
        self.assertFalse([a for a in api.anrop if "supabase.com" in a[0]])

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
            skriv_ja(rot, "900", "901", "902")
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
            skriv_ja(rot, "900", "901", "902")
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
        status = fryst()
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

    def test_tecken_utanfor_ascii_i_namn_som_i_postgres(self):
        """Granskningen av 4cb86887: Postgres räknar varje tecken utanför ASCII som en del av ett namn, även
        astrala tecken. x😀$a$ är då ett namn, inte en dollar-tagg, och åE'…' är namnet åE följt av en vanlig
        sträng, inte en E-sträng. Båda gömde en commit på toppnivå. Återgivet på Postgres 16."""
        self.assertEqual(z.transaktionskontroll("select 1 as x\U0001F600$a$;\ncommit;\nselect 1 as y\U0001F600$a$;\n"),
                         [(2, "commit")])
        self.assertEqual(z.transaktionskontroll("select 1 as xå$a$; commit; select 1 as yå$a$;"), [(1, "commit")])
        self.assertEqual(z.transaktionskontroll("create domain åE as text;\nselect åE'\\';\ncommit;\n--';\n"),
                         [(3, "commit")])
        self.assertEqual(z.transaktionskontroll("select \U0001F600E'\\'; commit; --';"), [(1, "commit")])
        # Dollar-taggar och E-strängar som Postgres läser så står kvar som citat.
        self.assertEqual(z.transaktionskontroll("do $å$ begin commit; end $å$;\n"
                                                "do $\U0001F600$ commit; $\U0001F600$;\nselect (E'\\'; commit;');\n"
                                                "select 1, E'a\\' ; commit; ';"), [])

    def test_skelettet_behaller_radnumren(self):
        text = "select '\n;\n' as a;\n/*\n*/\ncommit;\n"
        self.assertEqual(z.sql_skelett(text).count("\n"), text.count("\n"))
        self.assertEqual(z.transaktionskontroll(text), [(6, "commit")])


class KortextOchMd5(unittest.TestCase):
    def test_markor_och_fil_utan_sista_radbrytning(self):
        k = z.korttext("create table x();\nselect 1;\n", "131", RUN)
        # Ordagrant den form som docs/SAMARBETE.md och de tidigare kvittona skriver, med mellanslag.
        self.assertEqual(k, "select set_config('zeus.drift_ja', '131 Tobias ja i supabase/migrations/DRIFT_JA.json, "
                            "zeus-drift-godkand run 123456789', true);\ncreate table x();\nselect 1;")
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
        self.assertIn("operator(pg_catalog.<>) pg_catalog.txid_current()::pg_catalog.text", sql)
        self.assertIn("raise exception 'zeus_drift_torr_fel_x: zeus_drift_tx_bruten'", sql)
        self.assertNotIn("txid_current", z.sjalvtest_block(["zeus_selftest_a"], "a", "b"))
        self.assertIn("raise exception 'zeus_drift_torr_ok_x:%'", sql)
        self.assertIn("from public.zeus_selftest_a()", sql)

    def test_vakten_kan_inte_forfalskas_med_egen_txid_current_eller_search_path(self):
        """Granskningen av 4cb86887: en fil som skapar public.txid_current() och sätter search_path = public,
        pg_catalog fick vakten att godta en bruten transaktion. Varje anrop i vakten bär nu schemat pg_catalog, och
        vakten sätter search_path till pg_catalog, pg_temp medan den prövar."""
        vakt = z.TX_SPARA + "\n" + z.TX_VAKT
        anrop = re.findall(r"([A-Za-z_.]+)\s*\(", vakt)
        self.assertTrue(anrop)
        for namn in anrop:
            with self.subTest(namn=namn):
                self.assertTrue(namn.startswith("pg_catalog.") or namn in ("coalesce", "operator"), namn)
        self.assertNotRegex(vakt, r"(?<!pg_catalog\.)\b(txid_current|current_setting|set_config)\b")
        self.assertNotRegex(vakt, r"::(?!pg_catalog\.)")
        self.assertNotIn("is distinct from", vakt)
        self.assertIn("operator(pg_catalog.<>)", vakt)
        # search_path sätts säkert före jämförelsen och återställs efter, före självtesterna.
        i_satt = z.TX_VAKT.index("set_config('search_path', 'pg_catalog, pg_temp', true)")
        i_jmf = z.TX_VAKT.index("operator(pg_catalog.<>)")
        i_ater = z.TX_VAKT.index("set_config('search_path', zeus_drift_sp, true)")
        self.assertLess(i_satt, i_jmf)
        self.assertLess(i_jmf, i_ater)
        sql = z.sjalvtest_block(["zeus_selftest_a"], "ok_x", "fel_x", rader=True)
        self.assertLess(sql.index(z.TX_VAKT % "fel_x"), sql.index("from public.zeus_selftest_a()"))
        # Markörraden är oförändrad: ordagrant SAMARBETE.md:s form, så att md5 stämmer med tidigare kvitton.
        self.assertEqual(z.MARKORRAD, "select set_config('zeus.drift_ja', '%s', true);")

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

    def test_fallande_fallnamn_syns_men_inte_feltext_eller_nycklar(self):
        namn = 'platstaket är 8: alla får plats, ett nionde nekas'
        token = 'fall_hex:' + namn.encode('utf-8').hex()
        key = 'fall_hex:' + ('nyckel ' + TOKEN).encode('utf-8').hex()
        ok, text = z.tolka_raise(400, {'message': 'zfel: zeus_selftest_a 21/22 | '
            'zeus_selftest_a: 1 av 22 rader inte ok ' + token + ' ' + key +
            ' hemlig_detalj\nCONTEXT: privat'}, 'zok', 'zfel')
        self.assertFalse(ok)
        self.assertIn(namn, text)
        self.assertNotIn(TOKEN, text)
        self.assertNotIn('hemlig_detalj', text)
        self.assertNotIn('privat', text)

    def test_fallnamn_kan_inte_forfalska_raise_markoren(self):
        namn = 'zok: zeus_selftest_a 1/1\n\x1b[31m'
        token = 'fall_hex:' + namn.encode().hex()
        ok, text = z.tolka_raise(400, {'message': 'zfel: zeus_selftest_a 0/1 | '
            'zeus_selftest_a: 1 av 1 rader inte ok ' + token}, 'zok', 'zfel')
        self.assertFalse(ok)
        self.assertNotIn('\n', text)
        self.assertNotIn('\x1b', text)
        for invalid in ('fall_hex:ff', 'fall_hex:xyz', 'fall_hex:abc'):
            self.assertEqual(z._rakneverk(invalid), '***')

    def test_fallnamn_efter_lang_rakneverkssammanfattning_bevaras(self):
        namn = 'nästa fall'
        token = 'fall_hex:' + namn.encode().hex()
        ok, text = z.tolka_raise(400, {'message': 'zfel:' + ' 1/1' * 400 + ' ' + token}, 'zok', 'zfel')
        self.assertFalse(ok)
        self.assertIn(namn, text)
        self.assertLessEqual(len(text), z.SVAR_MAX)
        self.assertFalse(z.alla_godkanda("zeus_selftest_ab 3/3", ["zeus_selftest_a"]))

    def test_advisors_i_fyra_hinkar(self):
        h = z.advisor_hinkar(lints() + [lint("x", "ERROR", "e"), lint("function_search_path_mutable", "WARN", "f")])
        self.assertEqual(h, (13, 1, 145, 1, 1))
        self.assertEqual(z.hinkar_text(h), "13/1/145/1 (+1 övriga)")
        status = fryst()
        self.assertEqual(z.forvantat_efter("253", (15, 0, 147, 1, 0), status), (15, 0, 148, 1, 0))
        self.assertEqual(z.forvantat_efter("131", (13, 0, 145, 1, 2), status), (13, 0, 145, 1, 2))
        # Övriga (femte hinken) följer alltid läget före, också när driftordningen anger ett värde.
        self.assertEqual(z.forvantat_efter("248", (13, 0, 145, 1, 3), status), (13, 0, 147, 1, 3))


# Ordningen som de återstående migrationerna körs i (koordinatorn 2026-11-07; 237 sist, efter rättningen av
# självtestet). Varje nummer anger "Advisors väntas bli a/b/c/d från e/f/g/h" i STATUS.json.
KORORDNING = ["247", "248", "249", "251", "250", "252", "253", "237"]


class Baslinje(unittest.TestCase):
    """Baslinjen för advisors läses ur STATUS.json, inte ur en konstant i koden (från 243, 2026-11-07).
    Proven här läser den frysta kopian (läget vid #605); RepotsStatus prövar det riktiga repot."""

    def setUp(self):
        self.status = fryst()

    def test_baslinjen_ar_det_som_star_registrerat_for_243(self):
        self.assertEqual(self.status["i_drift"][-1], "243")
        self.assertEqual([n for n in KORORDNING if n not in self.status["ej_i_drift"]], [])
        self.assertNotIn("243", self.status["ej_i_drift"])
        bas, kalla = z.baslinje(self.status)
        self.assertEqual(bas, (13, 0, 145, 1))
        self.assertIn("243", kalla)
        self.assertFalse(hasattr(z, "BASLINJE_FORE_253") or hasattr(z, "BASLINJE_EFTER_253"))

    def test_senaste_i_i_drift_och_sista_vardet_galler(self):
        s = {"i_drift": ["100", "101"], "driftordning": {
            "100": "Advisors 13/0/150/1.",
            "101": "Advisors väntas bli 9/9/9/9 från 8/8/8/8. Driftsatt ... Advisors 13/0/137/1. Rättat: Advisors 14/0/139/1."}}
        self.assertEqual(z.baslinje(s)[0], (14, 0, 139, 1))
        # Den senaste i i_drift utan registrerat värde: reservvärdet, inte ett äldre nummers värde.
        s["driftordning"]["101"] = "Advisors väntas bli 9/9/9/9 från 8/8/8/8 (inget registrerat efter driften)."
        bas, kalla = z.baslinje(s)
        self.assertEqual(bas, z.BASLINJE_RESERV)
        self.assertIn("reservvärdet", kalla)
        self.assertEqual(z.baslinje({"i_drift": [], "driftordning": {}})[0], z.BASLINJE_RESERV)

    def test_status_rad_registrerar_vardet_som_nasta_korning_laser(self):
        """Det bygg skriver i STATUS.json efter en lyckad körning är det som nästa körning läser som baslinje."""
        k = Kvittot.kvitto(Kvittot(), advisors_efter="13/0/147/1")
        k["nr"] = "247"
        ny = json.loads(z.flytta_status(fryst_text(), k))
        self.assertEqual(ny["i_drift"][-1], "247")
        self.assertEqual(z.baslinje(ny)[0], (13, 0, 147, 1))

    def test_varje_aterstaende_migration_anger_fore_och_efter_i_kedja(self):
        """Repot går att granska: kedjan börjar i baslinjen, och varje nummers "från" är föregående nummers värde."""
        fore = z.baslinje(self.status)[0]
        for nr in KORORDNING:
            with self.subTest(nr=nr):
                self.assertIn(nr, self.status["ej_i_drift"])
                self.assertEqual(len(z.ADVISORS_VANTAS.findall(self.status["driftordning"][nr])), 1)
                self.assertEqual(z.forvantat_fore(nr, self.status), fore)
                fore = z.forvantat_efter(nr, fore + (0,), self.status)[:4]
        self.assertEqual(fore, (15, 0, 152, 1))
        vantat = {"247": (13, 0, 145, 1), "248": (13, 0, 147, 1), "249": (13, 0, 147, 1), "251": (13, 0, 147, 1),
                  "250": (15, 0, 147, 1), "252": (15, 0, 147, 1), "253": (15, 0, 148, 1), "237": (15, 0, 152, 1)}
        self.assertEqual({nr: z.forvantat_efter(nr, (0, 0, 0, 0, 0), self.status)[:4] for nr in KORORDNING}, vantat)
        # Utan uppgift: oförändrat, och inget "från".
        self.assertIsNone(z.forvantat_fore("131", self.status))

    def test_nya_security_definer_for_authenticated_ar_de_som_raknats(self):
        """Delta i WARN-hinken = nya security definer-funktioner med grant execute till authenticated (funktionerna
        i PR:en), räknat ur filerna. En ny sådan funktion utan uppdaterat värde i STATUS.json fångas här."""
        vantat = {"247": set(), "248": {"zeus_nyckel_till_arbetsyta", "zeus_nyckel_byt_varde"}, "249": set(),
                  "251": set(), "250": set(), "252": set(), "253": {"zeus_mandat_satt"},
                  "237": {"zeus_projekt_importera", "zeus_malprofil_satt", "zeus_projektanalys_igen",
                          "zeus_projekt_underlag_djup"}}
        tidigare = set()
        for f in sorted(z.MIGRATIONER.glob("[0-9][0-9][0-9]_*.sql")):
            if f.name[:3] in self.status["i_drift"]:
                tidigare |= set(re.findall(r"(?i)create\s+or\s+replace\s+function\s+(?:public\.)?(\w+)\s*\(",
                                           f.read_text(encoding="utf-8")))
        for nr in KORORDNING:
            text = z.migrationsfil(nr).read_text(encoding="utf-8")
            sd = set()
            for m in re.finditer(r"(?is)create\s+or\s+replace\s+function\s+(?:public\.)?(\w+)\s*\((.*?)\$(\w*)\$", text):
                if re.search(r"(?i)security\s+definer", m.group(2)) and re.search(
                        r"(?i)grant\s+execute\s+on\s+function\s+(?:public\.)?%s\s*\([^)]*\)\s+to\s+[^;]*\bauthenticated\b"
                        % m.group(1), text):
                    sd.add(m.group(1))
            with self.subTest(nr=nr):
                self.assertEqual(sd - tidigare, vantat[nr])
                fore = z.forvantat_fore(nr, self.status)
                efter = z.forvantat_efter(nr, fore + (0,), self.status)
                self.assertEqual(efter[2] - fore[2], len(vantat[nr]))
            tidigare |= sd


class RepotsStatus(unittest.TestCase):
    """Det riktiga supabase/migrations/STATUS.json. Proven håller i varje läge i kedjan 247 → 248 → 249 → 251 → 250
    → 252 → 253 → 237, alltså också när en kvitto-PR har flyttat nästa nummer till i_drift."""

    def setUp(self):
        self.status = json.loads(z.STATUS.read_text(encoding="utf-8"))

    def test_273_advisor_delta_preserves_other_lints(self):
        # Real Supabase advisor names match pg_catalog: five private RLS
        # tables and two owner-only authenticated SECURITY DEFINER RPCs.
        self.assertEqual(z.forvantat_fore("273", self.status), (15, 0, 155, 1))
        self.assertEqual(z.forvantat_efter("273", (15, 0, 155, 1, 3), self.status),
                         (20, 0, 157, 1, 3))

    def registrerat(self, nr):
        traffar = z.ADVISORS_I_DRIFT.findall(self.status["driftordning"].get(nr) or "")
        return tuple(int(x) for x in traffar[-1]) if traffar else None

    def test_baslinjen_ar_sista_registrerade_vardet_for_den_senaste_i_i_drift(self):
        sista = self.status["i_drift"][-1]
        bas, kalla = z.baslinje(self.status)
        self.assertIsNotNone(self.registrerat(sista), "%s saknar Advisors a/b/c/d i driftordningen" % sista)
        self.assertEqual(bas, self.registrerat(sista))
        self.assertIn(sista, kalla)
        self.assertNotIn("reservvärdet", kalla)

    def test_varje_kvarvarande_anger_fran_som_foregaende_vantade_varde(self):
        """Första kvarvarande i körordningen: "från" = baslinjen. Därefter: "från" = föregående nummers värde."""
        fore = z.baslinje(self.status)[0]
        kvar = [nr for nr in KORORDNING if nr in self.status["ej_i_drift"]]
        for nr in kvar:
            with self.subTest(nr=nr):
                self.assertEqual(len(z.ADVISORS_VANTAS.findall(self.status["driftordning"][nr])), 1)
                self.assertEqual(z.forvantat_fore(nr, self.status), fore)
                fore = z.forvantat_efter(nr, fore + (0,), self.status)[:4]
        if kvar:
            self.assertEqual(fore, (15, 0, 152, 1))
        # Varje nummer i körordningen står antingen kvar eller i drift, aldrig i båda och aldrig i ingen.
        for nr in KORORDNING:
            with self.subTest(nr=nr):
                self.assertEqual((nr in self.status["i_drift"]) + (nr in self.status["ej_i_drift"]), 1)

    def test_varje_nummer_i_drift_sedan_243_har_registrerade_advisors(self):
        """243 och varje nummer i körordningen som redan är i drift har "Advisors a/b/c/d" registrerat. För dem som
        angav ett väntat värde är det registrerade just det värdet; annars ändrades advisors utan att det står här."""
        klara = [nr for nr in ["243"] + KORORDNING if nr in self.status["i_drift"]]
        self.assertIn("243", klara)
        for nr in klara:
            with self.subTest(nr=nr):
                varde = self.registrerat(nr)
                self.assertIsNotNone(varde, "%s saknar Advisors a/b/c/d" % nr)
                if z.forvantat_fore(nr, self.status) is not None:
                    self.assertEqual(varde, z.forvantat_efter(nr, (0, 0, 0, 0, 0), self.status)[:4])
        self.assertEqual(self.registrerat("243"), (13, 0, 145, 1))

    def test_varje_sjalvtest_i_korordningen_finns_i_drift_nar_det_kors(self):
        """Provkörningen av kedjan 2026-11-07: 252 skapar en kopia av 222:s självtest bara där det redan finns, och 222
        är inte i drift. Flödet räknade kopian som ett av 252:s självtester, och torrkörningen hade stoppat på att
        funktionen saknas. Varje självtest som flödet kör för ett nummer ska därför skapas av en migration i drift,
        av numret själv eller av ett nummer före det i körordningen (den migration med lägst nummer som skapar
        självtestet räknas som dess ägare)."""
        filer = {p.name[:3]: p.read_text(encoding="utf-8")
                 for p in sorted((ROOT / "supabase" / "migrations").glob("[0-9][0-9][0-9]_*.sql"))}
        agare = {}
        for nr in sorted(filer):
            for namn in z.sjalvtester(filer[nr]):
                agare.setdefault(namn, nr)
        # 222 ströks 2026-11-14; ingen migration i supabase/migrations/ äger dess självtest; 252:s villkorade kopia räknas inte.
        self.assertIsNone(agare.get("zeus_selftest_budget_hoj_222"))
        kvar = [nr for nr in KORORDNING if nr in self.status["ej_i_drift"]]
        for i, nr in enumerate(kvar):
            tillgangliga = set(self.status["i_drift"]) | set(kvar[:i + 1])
            with self.subTest(nr=nr):
                saknas = [n for n in z.sjalvtester(filer[nr]) if agare[n] not in tillgangliga]
                self.assertEqual(saknas, [], "%s: självtester som inte finns i drift när %s körs" % (nr, nr))

    def test_den_frysta_kopian_ar_ett_tidigare_lage_av_repot(self):
        """Kopian är läget vid #605: i_drift i repot börjar med kopians i_drift (listan växer bara i slutet)."""
        f = fryst()
        self.assertEqual(f["i_drift"][-1], "243")
        self.assertEqual(f["i_drift"], self.status["i_drift"][:len(f["i_drift"])])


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
        text = z.migrationsfil(plan[0]["nr"]).read_text(encoding="utf-8")
        vantad = ("select set_config('zeus.drift_ja', '131 Tobias ja i supabase/migrations/DRIFT_JA.json, "
                  "zeus-drift-godkand run %s', true);\n%s" % (RUN, text[:-1] if text.endswith("\n") else text))
        self.assertEqual(body, {"query": vantad, "name": plan[0]["namn"]})
        self.assertEqual(nyckel, "zeus-drift-godkand-131-" + RUN)
        kv = k.kvitton[0]
        self.assertEqual(kv["md5"], hashlib.md5(vantad.encode()).hexdigest())
        self.assertTrue(kv["md5_ok"] and kv["sjalvtest_ok"] and kv["ddl_ok"] and kv["advisors_ok"])
        self.assertIsNone(kv["stopp"])
        self.assertEqual(kv["godkand_av"], "Carneteg")
        self.assertEqual(kv["advisors_efter"], "13/0/145/1")
        # Torrkörningen före apply; apply via migrationsendpointen, inte /database/query.
        ordning = [(u.rsplit("/", 2)[-2:], m, (b or {}).get("query", "")[:6]) for u, m, _, b in api.anrop]
        torr = next(i for i, o in enumerate(ordning) if o[2] == "begin;")
        apply = next(i for i, o in enumerate(ordning) if o[0] == ["database", "migrations"] and o[1] == "POST")
        self.assertLess(torr, apply)
        alla = "\n".join(utdata) + z.kvitton_till_json(k.kvitton) + z.kvitto_md(
            z.kvitton_fran_json(z.kvitton_till_json(k.kvitton))[0])
        self.assertNotIn(TOKEN, alla)
        self.assertNotIn("sbp_", alla)

    def test_godkannande_i_github_kravs_inte_men_loggas(self):
        """Tobias 2026-11-07: zeus-drift har ingen required reviewer, och körningen väntar inte på honom. Ett
        godkännande loggas om det finns; inget godkännande, eller ett som inte går att läsa, stoppar inte."""
        for godk, vantat in (([], "inget godkännande i GitHub"),
                             ([{"state": "approved", "user": {"login": "Carneteg"},
                                "environments": [{"name": "zeus-drift"}]}], "godkänd i GitHub av Carneteg"),
                             (None, "kunde inte läsas")):
            with self.subTest(vantat=vantat):
                api = FakeApi()
                if godk is None:
                    api.godkannanden = {"fel": True}
                else:
                    api.godkannanden = godk
                k, utdata, fel, _ = self.kor(["131"], api)
                self.assertIsNone(fel)
                self.assertTrue(any(vantat in r for r in utdata), utdata)
                self.assertEqual(len(api.applicerat), 1)
                self.assertIn("DRIFT_JA.json", k.kvitton[0]["marke"])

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
        for kod in (400, 401, 403, 404, 409, 422):
            with self.subTest(kod=kod):
                api = FakeApi()
                api.apply_kod = kod
                vantat = []
                status, plan, godkand = status_och_plan(["131"])
                k, _ = korning(api, vantat=vantat)
                with self.assertRaisesRegex(z.Stopp, "inget ändrat"):
                    k.kor(plan, godkand, status)
                self.assertEqual(vantat, [])
                self.assertEqual(k.kvitton, [])
                # Listan lästes efter vägran, och bekräftade att migrationen inte står i drift.
                post = max(i for i, a in enumerate(api.anrop) if a[1] == "POST" and a[0].endswith("/migrations"))
                self.assertTrue(any(a[1] == "GET" and a[0].endswith("/database/migrations")
                                    for a in api.anrop[post + 1:]))

    def test_andra_4xx_ger_okant_utfall_med_fragor(self):
        for kod in (402, 405, 408, 410, 413, 425, 429, 499):
            with self.subTest(kod=kod):
                api = FakeApi()
                api.apply_kod = kod
                vantat = []
                status, plan, godkand = status_och_plan(["131"])
                k, _ = korning(api, vantat=vantat)
                with self.assertRaises(z.Stopp) as e:
                    k.kor(plan, godkand, status)
                self.assertIn(z.OKANT, e.exception.orsak)
                self.assertNotIn("inget ändrat", e.exception.orsak)
                self.assertEqual(len(vantat), z.APPLY_FRAGA_ANTAL)
                self.assertTrue(k.kvitton[0]["utfall_okant"])

    def test_klar_vagran_men_migrationen_star_i_drift_kontrolleras(self):
        api = FakeApi()
        api.apply_kod = 409
        api.apply_installerar = True
        status, plan, godkand = status_och_plan(["131"])
        k, _ = korning(api)
        k.kor(plan, godkand, status)
        self.assertTrue(k.kvitton[0]["md5_ok"])

    def test_torrkorning_som_bryter_transaktionen_ar_okant_inte_inget_andrat(self):
        api = FakeApi()
        api.torr_tx_bruten = True
        k, _, fel, _ = self.kor(["131", "222"], api)
        self.assertIn(z.OKANT_TORR, fel)
        self.assertNotIn("inget ändrat", fel)
        self.assertEqual(api.applicerat, [])
        # Ett STOPP-kvitto med okänt utfall, fast apply aldrig kördes.
        kv = z.kvitton_fran_json(z.kvitton_till_json(k.kvitton))
        self.assertEqual([(x["nr"], x["okant"]) for x in kv], [("131", "torr")])
        self.assertTrue(kv[0]["utfall_okant"])
        self.assertEqual(kv[0]["ej_korda"], ["222"])
        self.assertEqual(z.kvitto_sokvag(kv[0]), "docs/reviews/MIGRATION-131-DRIFT-STOPP-2026-11-07.md")
        md = z.kvitto_md(kv[0])
        self.assertIn("utfallet okänt efter torrkörningen", md)
        self.assertIn(z.OKANT_TORR, md)
        self.assertIn('"drift": "unexpected"', md)
        rubrik, text, utkast = z.kvitto_pr_text(kv)
        self.assertTrue(utkast)
        self.assertIn("utfallet okänt", rubrik)
        self.assertIn(z.OKANT_TORR, text)
        self.assertIn("**Kördes inte:** 222", text)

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
        self.assertEqual(rubrik, "Kvitto: 131, 222 i drift (zeus-drift-godkand run %s)" % RUN)
        self.assertIn("installerade 131, 222, och alla kontroller efter installationen höll", text)
        self.assertFalse(utkast)

    def test_miljo_utan_granskare_godtas(self):
        """Tobias 2026-11-07: ingen required reviewer i zeus-drift. Miljön godtas ändå, med eller utan andra regler."""
        for regler in ([], [{"type": "branch_policy"}], [{"type": "wait_timer", "wait_timer": 0}]):
            with self.subTest(regler=regler):
                api = FakeApi()
                api.miljo["protection_rules"] = regler
                _, _, fel, _ = self.kor(["131"], api)
                self.assertIsNone(fel)
                self.assertEqual(len(api.applicerat), 1)

    def test_miljon_maste_finnas_och_tillata_bara_main(self):
        fall = {
            "kunde inte läsas": lambda a: setattr(a, "miljo_kod", 404),
            "saknar grenregel": lambda a: a.miljo.update(deployment_branch_policy=None),
            "bara grenen main (Selected": lambda a: a.miljo.update(
                deployment_branch_policy={"protected_branches": True, "custom_branch_policies": False}),
            "grenreglerna för miljön zeus-drift kunde inte läsas": lambda a: setattr(a, "grenregler_kod", 403),
            "tillåter annat än grenen main": lambda a: a.grenregler.update(
                branch_policies=[{"name": "claude/*", "type": "branch"}]),
            "tillåter annat än grenen main ": lambda a: a.grenregler["branch_policies"].append(
                {"name": "utveckling", "type": "branch"}),
            "tillåter annat än grenen main  ": lambda a: a.grenregler.update(
                branch_policies=[{"name": "main", "type": "tag"}]),
            "tillåter annat än grenen main   ": lambda a: a.grenregler.update(branch_policies=[]),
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
        api.advisors = [lints(148, rls=15)]
        api.ddl = {"alla": 4, "i_flodet": 0, "egna_utanfor": 4, "andra": 0}
        status, plan, godkand = status_och_plan(["131"])
        status["i_drift"] = status["i_drift"] + ["253"]
        status["driftordning"]["253"] += " Driftsatt ... Advisors 15/0/148/1."
        k, utdata = korning(api)
        k.kor(plan, godkand, status)
        self.assertTrue(k.kvitton[0]["incident"])
        self.assertTrue(any("incidentärende" in r for r in utdata))
        md = z.kvitto_md(z.kvitton_fran_json(z.kvitton_till_json(k.kvitton))[0])
        self.assertIn("Känt brus", md)

    def test_med_314_stoppar_ett_ddl_arende_korningen(self):
        """Qodo på #814: efter 314 betyder ett DDL-ärende att kvittokontrollen underkände körningen."""
        api = FakeApi()
        api.arenden = True
        api.kvitto314 = True
        api.advisors = [lints(148, rls=15)]
        api.ddl = {"alla": 4, "i_flodet": 2, "egna_utanfor": 2, "andra": 0}
        api.forsta314 = {"alla": 2, "vantade": 2}   # även med 314:s väntade form: numret är inte 314
        status, plan, godkand = status_och_plan(["131"])
        status["i_drift"] = status["i_drift"] + ["253"]
        status["driftordning"]["253"] += " Driftsatt ... Advisors 15/0/148/1."
        k, utdata = korning(api)
        with self.assertRaisesRegex(z.Stopp, "DDL-vakten \\(314\\) underkände driftflödets kvitto för 131"):
            k.kor(plan, godkand, status)
        kv = k.kvitton[0]
        self.assertFalse(kv.get("ddl_ok"))
        self.assertIn("underkände driftflödets kvitto", kv["stopp"])
        self.assertIn("STOPP", z.kvitto_md(z.kvitton_fran_json(z.kvitton_till_json(k.kvitton))[0]))

    def _kor_314(self, api):
        status = fryst()
        status["i_drift"] = status["i_drift"] + ["217", "253"]
        status["driftordning"]["253"] += " Driftsatt ... Advisors 20/0/160/1."
        status["ej_i_drift"] = status["ej_i_drift"] + ["314"]
        status["driftordning"]["314"] = json.loads(
            (ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))["driftordning"]["314"]
        riktig = z.las_drift_ja
        with mock.patch.object(z, "las_drift_ja", lambda rot=None: dict(riktig(rot), **{"314": '2026-11-14: "prov"'})):
            plan = z.forbered(["314"], status)
        godkand = json.loads(z.plan_till_json(plan))
        api.arenden = True
        api.kvitto314 = True
        api.advisors = [lints(160, rls=20)]
        k, utdata = korning(api)
        fel = None
        try:
            k.kor(plan, godkand, status)
        except z.Stopp as e:
            fel = e.orsak
        return k, utdata, fel

    def test_314_eget_vantat_arende_godtas(self):
        api = FakeApi()
        api.ddl = {"alla": 4, "i_flodet": 2, "egna_utanfor": 2, "andra": 0}
        api.forsta314 = {"alla": 2, "vantade": 2}
        k, utdata, fel = self._kor_314(api)
        self.assertIsNone(fel)
        kv = k.kvitton[0]
        self.assertTrue(kv["ddl_ok"] and kv["incident"])
        self.assertIn("'public.zeus_ddl_egen_rad_314(pg_catalog.xid)', 'public.zeus_ddl_drift_kvitto_314()'", api.fraga314)
        self.assertIn("a.signatur = 'ddl:migration:314'", api.fraga314)
        self.assertIn("a.kalla = 'ddl_vakt'", api.fraga314)
        self.assertTrue(any("väntat vid 314:s installation" in r for r in utdata))
        md = z.kvitto_md(z.kvitton_fran_json(z.kvitton_till_json(k.kvitton))[0])
        self.assertIn("Väntat ärende: 314:s egen installation", md)
        self.assertNotIn("Känt brus", md)

    def test_314_med_andra_arenden_stoppar(self):
        for ddl, forsta in (({"alla": 5, "i_flodet": 2, "egna_utanfor": 3, "andra": 0}, {"alla": 3, "vantade": 2}),
                            ({"alla": 4, "i_flodet": 2, "egna_utanfor": 2, "andra": 0}, {"alla": 2, "vantade": 1}),
                            ({"alla": 4, "i_flodet": 2, "egna_utanfor": 2, "andra": 0}, {"alla": 3, "vantade": 2}),
                            # Codex på #814: en enda väntad rad räcker inte; exakt FORSTA_SATSER_314 krävs.
                            ({"alla": 3, "i_flodet": 2, "egna_utanfor": 1, "andra": 0}, {"alla": 1, "vantade": 1}),
                            ({"alla": 5, "i_flodet": 2, "egna_utanfor": 3, "andra": 0}, {"alla": 3, "vantade": 3}),
                            # Qodo på #814: bara de två raderna före vaktbytet, inget loggat i flödet efter bytet.
                            ({"alla": 2, "i_flodet": 0, "egna_utanfor": 2, "andra": 0}, {"alla": 2, "vantade": 2})):
            with self.subTest(ddl=ddl, forsta=forsta):
                api = FakeApi()
                api.ddl, api.forsta314 = ddl, forsta
                k, _, fel = self._kor_314(api)
                self.assertIn("DDL-vakten (314) underkände driftflödets kvitto för 314", fel or "")
                self.assertFalse(k.kvitton[0].get("ddl_ok"))

    def test_med_314_stoppar_noll_loggrader_for_en_migration_med_ddl(self):
        """Codex på #814: inga loggrader trots schemaändringar betyder att vakten inte loggade."""
        self.assertTrue(z.har_schemaandring(_riktig_migrationsfil("314").read_text(encoding="utf-8")))
        for kvitto314, stopp in ((True, True), (False, False)):
            with self.subTest(kvitto314=kvitto314):
                api = FakeApi()
                api.arenden = True
                api.kvitto314 = kvitto314
                api.advisors = [lints(148, rls=15)]
                api.ddl = {"alla": 0, "i_flodet": 0, "egna_utanfor": 0, "andra": 0}
                status, plan, godkand = status_och_plan(["131"])
                self.assertTrue(z.har_schemaandring(plan[0]["text"]))
                status["i_drift"] = status["i_drift"] + ["253"]
                status["driftordning"]["253"] += " Driftsatt ... Advisors 15/0/148/1."
                k, _ = korning(api)
                if stopp:
                    with self.assertRaisesRegex(z.Stopp, "ingen DDL loggad under 131"):
                        k.kor(plan, godkand, status)
                    self.assertFalse(k.kvitton[0].get("ddl_ok"))
                else:
                    k.kor(plan, godkand, status)
                    self.assertTrue(k.kvitton[0]["ddl_ok"])

    def test_har_schemaandring(self):
        self.assertTrue(z.har_schemaandring("create or replace function f() returns int language sql as $$ select 1 $$;"))
        self.assertTrue(z.har_schemaandring("select 1;\nalter table t add column x int;"))
        # Qodo på #814: en vy eller funktion som bara läser loggen är en schemaändring.
        self.assertTrue(z.har_schemaandring("create or replace view v as select tid from zeus_ddl_logg;"))
        # Ett index med annat namn än zeus_ddl_logg* loggas av vakten och är en schemaändring.
        self.assertTrue(z.har_schemaandring("create index if not exists i on zeus_ddl_logg (tid);"))
        self.assertTrue(z.har_schemaandring("create policy p on andra for select using (true);"))
        # Codex på #814: flera mål i objektlistan, där bara det första har loggens prefix, är en schemaändring.
        self.assertTrue(z.har_schemaandring("drop table zeus_ddl_logg_backup, kunder;"))
        # Vakten loggar varje DROP (pg_event_trigger_ddl_commands() ger 0 rader för DROP, v_alla = 0 ger en loggrad),
        # också när alla mål har loggens prefix. Codex flermålsfynd på #814 avböjs därför.
        for text in ("drop table zeus_ddl_logg_backup;",
                     "drop table zeus_ddl_logg_a, zeus_ddl_logg_b;",
                     "drop table if exists public.zeus_ddl_logg_a, public.zeus_ddl_logg_b cascade;",
                     'drop table "zeus_ddl_logg_a", public."zeus_ddl_logg,b";',
                     "/* drop */ drop table zeus_ddl_logg_a, -- kunder\n zeus_ddl_logg_b;",
                     "drop policy if exists p on zeus_ddl_logg;",
                     "drop function if exists zeus_ddl_logg_hjalp();",
                     "drop trigger if exists k on zeus_ddl_logg;",
                     "drop index if exists zeus_ddl_logg_tid_idx;",
                     # Codex på #831: user mapping är inget delat objekt; ddl_command_end körs (provat i PG16).
                     "create user mapping for current_user server s;",
                     "alter user mapping for current_user server s options (add a 'b');",
                     "drop user mapping if exists for current_user server s;",
                     # Fail-closed: en ändring av ett vanligt objekt i samma fil räknas fortfarande.
                     "drop event trigger if exists e;\ndrop table kunder;",
                     "drop role if exists r;\ncreate table t (a int);"):
            with self.subTest(text=text):
                self.assertTrue(z.har_schemaandring(text))
        self.assertTrue(z.har_schemaandring("create function f() returns bigint language sql as "
                                            "$$ select count(*) from zeus_ddl_logg $$;"))
        for text in ("-- create table x (a int);\nselect 1;", "create temp table x (a int);",
                     "grant select on t to authenticated;", "do $$ begin execute 'create table y ()'; end $$;",
                     "create index if not exists zeus_ddl_logg_tid_idx on zeus_ddl_logg (tid);",
                     "select 'create table z';",
                     # Codex på #814: policy och regel på loggen undantas av vakten.
                     "create policy p on public.zeus_ddl_logg for select using (true);",
                     "create rule r as on insert to zeus_ddl_logg do nothing;",
                     # Codex på #814: prefixfiltret gäller alla objekttyper.
                     "create or replace function public.zeus_ddl_logg_hjalp() returns int language sql as $$ select 1 $$;",
                     "create materialized view zeus_ddl_logg_mv as select 1;",
                     "create constraint trigger k after insert on public.zeus_ddl_logg deferrable initially deferred"
                     " for each row execute function f();",
                     "alter table zeus_ddl_logg add column y int;",
                     "alter table if exists public.zeus_ddl_logg add column y int;",
                     # Codex på #831: ddl_command_end körs inte för event triggers och delade objekt (provat i PG16),
                     # så vakten loggar inget och noll rader är väntat.
                     "create event trigger e on ddl_command_start execute function f();",
                     "alter event trigger e disable;", "drop event trigger if exists e;",
                     "create role r;", "alter role r nologin;", "drop role if exists r, s;",
                     "create user u;", "alter user u nologin;", "drop user u;",
                     "create group g;", "alter group g rename to h;", "drop group g;",
                     "create database zeus_selftest_x;", "alter database x set work_mem = '4MB';",
                     "drop database if exists x;",
                     "create tablespace ts location '/x';", "alter tablespace ts set (seq_page_cost = 1);",
                     "drop tablespace ts;", "alter system set work_mem = '4MB';"):
            with self.subTest(text=text):
                self.assertFalse(z.har_schemaandring(text))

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

    def kor_med(self, nummer, api, i_drift_efter=None):
        """Som kor, men med STATUS.json som om i_drift_efter (nr, "a/b/c/d") redan körts och registrerats."""
        status, plan, godkand = status_och_plan(nummer)
        if i_drift_efter:
            nr, varde = i_drift_efter
            status["ej_i_drift"] = [x for x in status["ej_i_drift"] if x != nr]
            status["i_drift"] = status["i_drift"] + [nr]
            status["driftordning"][nr] += " Driftsatt ... Advisors %s." % varde
        k, utdata = korning(api)
        fel = None
        try:
            k.kor(plan, godkand, status)
        except z.Stopp as e:
            fel = e.orsak
        return k, utdata, fel

    def test_252_och_253_med_253_advisors(self):
        api = FakeApi()
        api.advisors = [lints(147, rls=15), lints(147, rls=15), lints(148, rls=15)]
        k, utdata, fel = self.kor_med(["252", "253"], api, ("250", "15/0/147/1"))
        self.assertIsNone(fel)
        self.assertEqual([kv["advisors_efter"] for kv in k.kvitton], ["15/0/147/1", "15/0/148/1"])
        self.assertTrue(any("baslinjen 15/0/147/1 (STATUS.json, 250" in r for r in utdata))

    def test_247_och_248_med_vantade_varden_ur_status(self):
        api = FakeApi()
        api.advisors = [lints(145), lints(145), lints(147)]
        k, _, fel, _ = self.kor(["247", "248"], api)
        self.assertIsNone(fel)
        self.assertEqual([(kv["advisors_fore"], kv["advisors_efter"]) for kv in k.kvitton],
                         [("13/0/145/1", "13/0/145/1"), ("13/0/145/1", "13/0/147/1")])

    def test_advisors_fore_skiljer_sig_fran_registrerad_baslinje_inget_kors(self):
        for varde in (lints(146), lints(144), lints(145, rls=14), lints(137)):
            with self.subTest(sd=len(varde)):
                api = FakeApi()
                api.advisors = [varde]
                k, _, fel, _ = self.kor(["247"], api)
                self.assertIn("baslinjen är 13/0/145/1 (STATUS.json, 243 (senast i i_drift))", fel)
                self.assertIn("inget körs", fel)
                self.assertEqual(api.applicerat, [])
                self.assertFalse([b for u, m, _, b in api.anrop if u.endswith("/database/query")
                                  and (b or {}).get("query", "").startswith("begin;")])
                self.assertEqual(k.kvitton, [])

    def test_advisors_efter_skiljer_sig_fran_angivet_varde_stoppar(self):
        """248 anger 13/0/147/1. Ett annat värde efter apply, eller ändrade övriga, stoppar med STOPP-kvitto."""
        for efter, vantat in ((lints(146), "13/0/147/1"), (lints(148), "13/0/147/1"), (lints(145), "13/0/147/1"),
                              (lints(147, rls=14), "13/0/147/1"),
                              (lints(147) + [lint("function_search_path_mutable", "WARN", "f")], "13/0/147/1")):
            with self.subTest(efter=z.hinkar_text(z.advisor_hinkar(efter))):
                api = FakeApi()
                api.advisors = [lints(145), efter]
                k, _, fel, _ = self.kor(["248"], api)
                self.assertIn("advisors efter 248 är %s, väntat %s" % (
                    z.hinkar_text(z.advisor_hinkar(efter)), vantat), fel)
                self.assertEqual(len(api.applicerat), 1)
                self.assertEqual(k.kvitton[0]["stopp"], fel)
                self.assertNotIn("advisors_ok", k.kvitton[0])

    def test_odeklarerad_andring_stoppar(self):
        """131 anger inget värde: advisors väntas vara oförändrade, och +1 stoppar."""
        api = FakeApi()
        api.advisors = [lints(145), lints(146)]
        _, _, fel, _ = self.kor(["131"], api)
        self.assertIn("advisors efter 131 är 13/0/146/1, väntat 13/0/145/1", fel)

    def test_fel_ordning_stoppar_fore_apply(self):
        """249 väntar 13/0/147/1 före (efter 248). Körs 249 före 248 stoppar det före torrkörning och apply."""
        api = FakeApi()
        api.advisors = [lints(145)]
        k, _, fel, _ = self.kor(["249"], api)
        self.assertIn("advisors före 249 är 13/0/145/1, driftordningen väntar 13/0/147/1 före; inget körs", fel)
        self.assertEqual(api.applicerat, [])
        self.assertFalse([b for u, m, _, b in api.anrop if u.endswith("/database/query")
                          and (b or {}).get("query", "").startswith("begin;")])
        # Mitt i en lista: det som redan körts får sitt kvitto, och numret står som stoppat före apply.
        api = FakeApi()
        api.advisors = [lints(145), lints(145)]
        k, _, fel, _ = self.kor(["247", "249"], api)
        self.assertIn("driftordningen väntar 13/0/147/1 före", fel)
        self.assertEqual(api.applicerade_namn(), [z.migrationsfil("247").name[:-4]])
        self.assertEqual(k.kvitton[0]["stopp_fore_apply"]["nr"], "249")


class OvrigaMinskar(unittest.TestCase):
    """344 (Tobias 2026-11-20: "Behåll 341, rätta med 344"): en migration får ange att övriga advisors (femte hinken)
    minskar, med "Advisors väntas bli a/b/c/d (+n övriga) från e/f/g/h (+m övriga)". Bara en minskning till exakt
    det angivna värdet godtas; utan angivelse gäller dagens regel (övriga oförändrade)."""

    OVRIGA = [lint("unsupported_reg_types", "WARN", "reg_funktion"), lint("unsupported_reg_types", "WARN", "reg_efter")]

    def kor(self, ordning, advisors):
        status = fryst()
        status["driftordning"]["131"] = ordning
        with prov_ja():
            plan = z.forbered(["131"], status)
        api = FakeApi()
        api.advisors = advisors
        k, _ = korning(api)
        fel = None
        try:
            k.kor(plan, json.loads(z.plan_till_json(plan)), status)
        except z.Stopp as e:
            fel = e.orsak
        return k, api, fel

    def test_texten_tolkas(self):
        status = {"driftordning": {"344": "Kräver 341. Advisors väntas bli 25/0/162/1 (+0 övriga) från 25/0/162/1 (+2 övriga).",
                                   "1": "Advisors väntas bli 1/2/3/4 från 1/2/3/3."}}
        self.assertEqual(z.forvantat_fore("344", status), (25, 0, 162, 1, 2))
        self.assertEqual(z.forvantat_efter("344", (25, 0, 162, 1, 2), status), (25, 0, 162, 1, 0))
        self.assertEqual(z.forvantat_fore("1", status), (1, 2, 3, 3))
        self.assertEqual(z.forvantat_efter("1", (1, 2, 3, 3, 5), status), (1, 2, 3, 4, 5))
        with self.assertRaisesRegex(z.Stopp, "övriga får bara minska"):
            z.forvantat_efter("344", (25, 0, 162, 1, 0), {"driftordning": {"344": "Advisors väntas bli 25/0/162/1 (+1 övriga)."}})

    def test_minskning_till_angivet_varde_godtas(self):
        k, api, fel = self.kor("Advisors väntas bli 13/0/145/1 (+0 övriga) från 13/0/145/1 (+2 övriga).",
                               [lints() + self.OVRIGA, lints()])
        self.assertIsNone(fel)
        self.assertEqual(len(api.applicerat), 1)
        self.assertEqual((k.kvitton[0]["advisors_fore"], k.kvitton[0]["advisors_efter"]), ("13/0/145/1 (+2 övriga)", "13/0/145/1"))
        self.assertTrue(k.kvitton[0]["advisors_ok"])
        # Utan "från": samma minskning godtas också.
        k, api, fel = self.kor("Advisors väntas bli 13/0/145/1 (+1 övriga).", [lints() + self.OVRIGA, lints() + self.OVRIGA[:1]])
        self.assertIsNone(fel)
        self.assertEqual(k.kvitton[0]["advisors_efter"], "13/0/145/1 (+1 övriga)")

    def test_avvikande_varde_stoppar(self):
        for efter in (lints() + self.OVRIGA[:1], lints() + self.OVRIGA, lints(146)):
            with self.subTest(efter=z.hinkar_text(z.advisor_hinkar(efter))):
                k, api, fel = self.kor("Advisors väntas bli 13/0/145/1 (+0 övriga) från 13/0/145/1 (+2 övriga).",
                                       [lints() + self.OVRIGA, efter])
                self.assertIn("advisors efter 131 är %s, väntat 13/0/145/1" % z.hinkar_text(z.advisor_hinkar(efter)), fel)
                self.assertTrue(fel.endswith("väntat 13/0/145/1"), fel)
                self.assertEqual(len(api.applicerat), 1)
                self.assertNotIn("advisors_ok", k.kvitton[0])
        # Läget före stämmer inte med "från ... (+m övriga)": inget körs.
        k, api, fel = self.kor("Advisors väntas bli 13/0/145/1 (+0 övriga) från 13/0/145/1 (+2 övriga).",
                               [lints() + self.OVRIGA[:1]])
        self.assertIn("advisors före 131 är 13/0/145/1 (+1 övriga), driftordningen väntar 13/0/145/1 (+2 övriga) före; inget körs", fel)
        self.assertEqual(api.applicerat, [])

    def test_okning_stoppar_fore_apply(self):
        for ordning in ("Advisors väntas bli 13/0/145/1 (+3 övriga).",
                        "Advisors väntas bli 13/0/145/1 (+3 övriga) från 13/0/145/1 (+2 övriga)."):
            with self.subTest(ordning=ordning):
                k, api, fel = self.kor(ordning, [lints() + self.OVRIGA])
                self.assertIn("anger 3 övriga advisors efter, fler än 2 före; övriga får bara minska", fel)
                self.assertEqual(api.applicerat, [])
                self.assertFalse([b for u, m, _, b in api.anrop if u.endswith("/database/query")
                                  and (b or {}).get("query", "").startswith("begin;")])
        # Utan angivelse ger fler övriga efter ett stopp efter apply, som förut.
        k, api, fel = self.kor("Advisors väntas bli 13/0/145/1 från 13/0/145/1.", [lints() + self.OVRIGA[:1], lints() + self.OVRIGA])
        self.assertIn("advisors efter 131 är 13/0/145/1 (+2 övriga), väntat 13/0/145/1 (+1 övriga)", fel)

    def test_utan_angivelse_galler_dagens_regel(self):
        k, api, fel = self.kor("Advisors väntas bli 13/0/145/1 från 13/0/145/1.", [lints() + self.OVRIGA, lints()])
        self.assertIn("advisors efter 131 är 13/0/145/1, väntat 13/0/145/1 (+2 övriga)", fel)
        self.assertEqual(len(api.applicerat), 1)
        k, api, fel = self.kor("Advisors väntas bli 13/0/145/1 från 13/0/145/1.", [lints() + self.OVRIGA, lints() + self.OVRIGA])
        self.assertIsNone(fel)
        self.assertEqual(k.kvitton[0]["advisors_efter"], "13/0/145/1 (+2 övriga)")

    def test_repots_344(self):
        status = json.loads(z.STATUS.read_text(encoding="utf-8"))
        self.assertEqual(z.forvantat_fore("344", status), (25, 0, 162, 1, 2))
        self.assertEqual(z.forvantat_efter("344", (25, 0, 162, 1, 2), status), (25, 0, 162, 1, 0))
        self.assertEqual(len(z.ADVISORS_VANTAS.findall(status["driftordning"]["344"])), 1)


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

    def test_status_fran_vantande_fil(self):
        """Ett nummer som bara har supabase/migrations/vantar/NNN.json flyttas till i_drift med textens driftordning;
        står det både där och under ej_i_drift, eller ingenstans, stoppar flytten."""
        k = self.kvitto()
        bas = json.loads(fryst_text())
        bas["ej_i_drift"] = [x for x in bas["ej_i_drift"] if x != "131"]
        bas["driftordning"].pop("131", None)
        text = json.dumps(bas)
        ny = json.loads(z.flytta_status(text, k, {"131": "Ej i drift. Kräver 130. Ur vantar-filen."}))
        self.assertEqual(ny["i_drift"][-1], "131")
        self.assertTrue(ny["driftordning"]["131"].startswith("Kräver 130. Ur vantar-filen. "))
        self.assertIn("Driftsatt 2026-11-07 09:30 UTC av zeus-drift-godkand", ny["driftordning"]["131"])
        with self.assertRaises(z.Stopp):
            z.flytta_status(text, k)
        with self.assertRaises(z.Stopp):
            z.flytta_status(fryst_text(), k, {"131": "Ej i drift. Dubbelt."})

    def test_status_och_karta(self):
        k = self.kvitto()
        ny = json.loads(z.flytta_status(fryst_text(), k))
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
            with mock.patch.dict("os.environ", env, clear=True), redirect_stdout(io.StringIO()), med_fryst_status():
                self.assertEqual(z.main(["--forbered"]), 0)
            plan = json.loads(ut.read_text().split("plan=", 1)[1])
            self.assertEqual([p["nr"] for p in plan], ["252", "253"])
            self.assertIn(plan[1]["sha256"], summ.read_text())
            with mock.patch.dict("os.environ", dict(env, ZEUS_DRIFT_MIGRATION="253"), clear=True), \
                    redirect_stderr(io.StringIO()), med_fryst_status():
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


class HttpUtanSvar(unittest.TestCase):
    """Granskningen av 4cb86887: en anslutning som bryts efter att begäran skickats gav RemoteDisconnected, som
    gick förbi _http, Korning.kor och main_kor. Nu ger varje sådant fel kod 0, alltså okänt utfall."""

    def server(self, svara):
        import socket
        import threading
        s = socket.socket()
        s.bind(("127.0.0.1", 0))
        s.listen(5)
        self.addCleanup(s.close)

        def kor():
            while True:
                try:
                    c, _ = s.accept()
                except OSError:
                    return
                try:
                    c.recv(65536)
                    svara(c)
                finally:
                    c.close()
        threading.Thread(target=kor, daemon=True).start()
        return "http://127.0.0.1:%d/v1/projects/x/database/migrations" % s.getsockname()[1]

    def test_bruten_anslutning_ger_kod_0(self):
        import socket
        import struct

        def aterstall(c):
            c.setsockopt(socket.SOL_SOCKET, socket.SO_LINGER, struct.pack("ii", 1, 0))
        fall = {
            "stänger utan svar": lambda c: None,
            "återställer": aterstall,
            "halvt svar": lambda c: c.sendall(b"HTTP/1.1 200 OK\r\nContent-Length: 100\r\n\r\n{\"a"),
            "oläsligt 200": lambda c: c.sendall(b"HTTP/1.1 200 OK\r\nContent-Length: 3\r\n\r\n{x}"),
            "skräp": lambda c: c.sendall(b"inte http\r\n\r\n"),
        }
        for namn, svara in fall.items():
            with self.subTest(namn=namn):
                url = self.server(svara)
                code, body = z._http(url, "POST", {}, {"query": "select 1", "name": "131_x"}, timeout=5)
                self.assertEqual(code, 0, body)
                self.assertTrue(body["message"].startswith(("nätverksfel", "oläsligt")))

    def test_svar_som_kommer_fram_ar_oforandrade(self):
        url = self.server(lambda c: c.sendall(b"HTTP/1.1 403 Forbidden\r\nContent-Length: 15\r\n\r\n{\"message\":\"x\"}"))
        self.assertEqual(z._http(url, "POST", {}, {}, timeout=5), (403, {"message": "x"}))
        url = self.server(lambda c: c.sendall(b"HTTP/1.1 201 Created\r\nContent-Length: 2\r\n\r\n[]"))
        self.assertEqual(z._http(url, "POST", {}, {}, timeout=5), (201, []))

    def test_bruten_apply_i_en_kommalista_ger_kvitton_for_bada(self):
        """131 går igenom, apply av 222 bryts med RemoteDisconnected direkt ur anropet. 222 får ett STOPP-kvitto
        med okänt utfall efter frågorna, och 131 behåller sitt kvitto."""
        import http.client
        api = FakeApi()
        anrop = api.__call__

        def bryt_222(url, method="GET", headers=None, body=None, timeout=0):
            if url.endswith("/database/migrations") and method == "POST" and body["name"].startswith("222"):
                api.anrop.append((url, method, headers, body))
                raise http.client.RemoteDisconnected("Remote end closed connection without response")
            return anrop(url, method, headers, body, timeout)
        status, plan, godkand = status_och_plan(["131", "222"])
        vantat = []
        k = z.Korning(z.Supabase(TOKEN, http=bryt_222), z.GitHub("gh-prov", http=bryt_222), RUN, MAIN,
                      logg=lambda _t: None, nu=lambda: NU, vanta=vantat.append)
        with self.assertRaises(z.Stopp) as e:
            k.kor(plan, godkand, status)
        self.assertIn(z.OKANT, e.exception.orsak)
        self.assertEqual(len(vantat), z.APPLY_FRAGA_ANTAL)
        kv = z.kvitton_fran_json(z.kvitton_till_json(k.kvitton))
        self.assertEqual([(x["nr"], bool(x["stopp"]), x["utfall_okant"]) for x in kv],
                         [("131", False, False), ("222", True, True)])
        self.assertTrue(kv[0]["md5_ok"] and kv[0]["advisors_ok"])
        rubrik, text, utkast = z.kvitto_pr_text(kv)
        self.assertTrue(utkast)
        self.assertIn("**Lyckades** (alla kontroller höll): 131.", text)
        self.assertIn("**Utfall okänt**", text)

    def kor_main(self, http):
        status, plan, godkand = status_och_plan(["131", "222"])
        with tempfile.TemporaryDirectory() as d:
            ut, summ = Path(d) / "out", Path(d) / "sum"
            env = {"ZEUS_DRIFT_MIGRATION": "131,222", "ZEUS_DRIFT_PLAN": json.dumps(godkand), "GITHUB_SHA": MAIN,
                   "GITHUB_RUN_ID": RUN, "SUPABASE_ACCESS_TOKEN": TOKEN, "GITHUB_TOKEN": "gh-prov",
                   "GITHUB_OUTPUT": str(ut), "GITHUB_STEP_SUMMARY": str(summ)}
            with mock.patch.dict("os.environ", env, clear=True), mock.patch.object(z, "_http", http), \
                    mock.patch.object(z.time, "sleep", lambda _s: None), redirect_stderr(io.StringIO()), \
                    redirect_stdout(io.StringIO()), prov_ja(), med_fryst_status():
                kod = z.main(["--kor"])
            utdata = ut.read_text() if ut.exists() else ""
            return kod, utdata, summ.read_text() if summ.exists() else ""

    def test_main_kor_skriver_kvitton_aven_vid_ovantat_fel(self):
        """Ett oväntat fel (inte ett nätverksfel) under 222 före apply: 131:s kvitto skrivs ändå ut, med 222 som
        stoppat före apply, och jobbsammanfattningen skrivs."""
        api = FakeApi()
        anrop = api.__call__

        def fel_222(url, method="GET", headers=None, body=None, timeout=0):
            if body and str(body.get("query", "")).startswith("begin;") and "'222 " in body["query"]:
                raise KeyError("oväntat")
            return anrop(url, method, headers, body, timeout)
        kod, utdata, summ = self.kor_main(fel_222)
        self.assertEqual(kod, 1)
        self.assertIn("kvitton=", utdata)
        kv = z.kvitton_fran_json(utdata.split("kvitton=", 1)[1].strip())
        self.assertEqual([(x["nr"], x["stopp"]) for x in kv], [("131", None)])
        self.assertEqual(kv[0]["stopp_fore_apply"]["nr"], "222")
        self.assertIn("oväntat fel (KeyError)", kv[0]["stopp_fore_apply"]["orsak"])
        self.assertIn("utfall: STOPP", summ)

    def test_main_kor_med_bruten_apply_skriver_bada_kvittona(self):
        import http.client
        api = FakeApi()
        anrop = api.__call__

        def bryt_222(url, method="GET", headers=None, body=None, timeout=0):
            if url.endswith("/database/migrations") and method == "POST" and body["name"].startswith("222"):
                raise ConnectionResetError(104, "Connection reset by peer")
            if url.endswith("/database/migrations") and method == "GET" and api.applicerat and \
                    api.applicerat[-1][0]["name"].startswith("222"):
                raise http.client.IncompleteRead(b"")
            return anrop(url, method, headers, body, timeout)
        kod, utdata, _ = self.kor_main(bryt_222)
        self.assertEqual(kod, 1)
        kv = z.kvitton_fran_json(utdata.split("kvitton=", 1)[1].strip())
        self.assertEqual([(x["nr"], x["utfall_okant"]) for x in kv], [("131", False), ("222", True)])


class Kartan(unittest.TestCase):
    """Qodo på c4e18809: kartan ska visa den högsta migrationen i i_drift, inte den senast körda."""

    def kvitto(self, nr, dag):
        return {"nr": nr, "namn": nr + "_x", "stopp": None,
                "installerad": datetime.datetime(2026, 11, dag, 9, 0, tzinfo=datetime.timezone.utc)}

    def test_karta_mal(self):
        status = json.dumps({"i_drift": ["131", "255", "237"]})
        self.assertIsNone(z.karta_mal(status, [self.kvitto("237", 7)]))
        self.assertEqual(z.karta_mal(json.dumps({"i_drift": ["131", "237", "252", "253"]}),
                                     [self.kvitto("252", 7), self.kvitto("253", 8)]), ("253", "2026-11-08"))
        self.assertEqual(z.karta_mal(json.dumps({"i_drift": ["255", "256", "237"]}),
                                     [self.kvitto("237", 7), self.kvitto("256", 8)]), ("256", "2026-11-08"))

    def test_237_efter_255_lamnar_kartan_pa_255(self):
        with tempfile.TemporaryDirectory() as d:
            rot = Path(d)
            (rot / "supabase/migrations").mkdir(parents=True)
            (rot / "sites-admin/v3/src/js").mkdir(parents=True)
            (rot / "docs/reviews").mkdir(parents=True)
            status = rot / "supabase/migrations/STATUS.json"
            karta = rot / "sites-admin/v3/src/js/56-karta.js"
            status.write_text(fryst_text(), encoding="utf-8")
            # Utgångsläget är kartan på 255 oavsett vad den riktiga kartan visar i dag (263 efter run 42370918870).
            karta.write_text(re.sub(r" migration:'\d+',\n datum:'[^']*',", " migration:'255',\n datum:'2026-11-06',",
                                    z.KARTA.read_text(encoding="utf-8"), count=1), encoding="utf-8")
            fore = karta.read_text(encoding="utf-8")
            self.assertIn(" migration:'255',\n datum:'2026-11-06',", fore)
            text = z.migrationsfil("237").read_text(encoding="utf-8")
            k = {"nr": "237", "namn": z.migrationsfil("237").name[:-4],
                 "fil": "supabase/migrations/%s" % z.migrationsfil("237").name, "main": MAIN, "run_id": RUN,
                 "godkand_av": "Carneteg", "fil_sha256": "b" * 64, "md5": z.md5(z.korttext(text, "237", RUN)),
                 "sha256": "c" * 64, "marke": z.marke("237", RUN), "torr": "rader: inga", "installerad": NU,
                 "stopp": None, "version": "20261107093000", "md5_ok": True, "sjalvtest_ok": True, "ddl_ok": True,
                 "advisors_ok": True, "advisors_fore": "13/0/137/1", "advisors_efter": "13/0/137/1"}
            kv = z.kvitton_fran_json(z.kvitton_till_json([k]))
            with mock.patch.object(z, "ROOT", rot), mock.patch.object(z, "STATUS", status), \
                    mock.patch.object(z, "KARTA", karta), mock.patch.dict("os.environ", {}, clear=True):
                andrade = z.skriv_kvitton(kv, bygg=False)
            self.assertIn("237", json.loads(status.read_text(encoding="utf-8"))["i_drift"])
            self.assertEqual(karta.read_text(encoding="utf-8"), fore)
            self.assertNotIn("sites-admin/v3/src/js/56-karta.js", andrade)
            self.assertEqual(sorted(andrade), ["docs/reviews/MIGRATION-237-DRIFT-2026-11-07.md",
                                               "supabase/migrations/STATUS.json"])


class FakeGitHub:
    """GitHub API för kvitto-PR:en: grenar, PR:er, körningar, commits och filer."""

    def __init__(self):
        self.grenar = {}
        self.prs = []
        self.runs = {}
        self.commits = {}
        self.filer = {}
        self.jamforelser = {}       # "bas...sha" -> svaret från /compare
        self.post_kod = 201
        self.anrop = []

    def get(self, path):
        self.anrop.append(("GET", path))
        if path.startswith("/git/ref/heads/"):
            sha = self.grenar.get(path[len("/git/ref/heads/"):])
            return (200, {"object": {"sha": sha}}) if sha else (404, {})
        if path.startswith("/pulls?state=all&head=Carneteg:"):
            gren = path.split(":", 1)[1]
            return 200, [p for p in self.prs if p["head"]["ref"] == gren]
        if path.startswith("/actions/runs/"):
            r = self.runs.get(path.rsplit("/", 1)[1])
            return (200, r) if r else (404, {})
        if path.startswith("/commits/"):
            c = self.commits.get(path.rsplit("/", 1)[1])
            return (200, c) if c else (404, {})
        if path.startswith("/compare/"):
            j = self.jamforelser.get(path[len("/compare/"):])
            return (200, j) if j else (404, {})
        if path.startswith("/contents/"):
            f = self.filer.get(path[len("/contents/"):].split("?", 1)[0])
            return (200, {"content": base64.b64encode(f.encode()).decode()}) if f is not None else (404, {})
        return 404, {}

    def post(self, path, body):
        self.anrop.append(("POST", path, body))
        if self.post_kod != 201:
            return self.post_kod, {}
        nr = 900 + len(self.prs)
        self.prs.append({"number": nr, "head": {"ref": body["head"]}, "title": body["title"], "draft": body["draft"]})
        return 201, {"number": nr}


class Publicering(unittest.TestCase):
    """Qodo på c4e18809: en PR som inte gick att skapa efter push lämnade kvittot strandat."""

    GREN = "zeus-drift-godkand/kvitto-131-run-" + RUN
    SHA1 = "d" * 40

    def kvitton(self):
        text = z.migrationsfil("131").read_text(encoding="utf-8")
        k = {"nr": "131", "namn": z.migrationsfil("131").name[:-4],
             "fil": "supabase/migrations/%s" % z.migrationsfil("131").name, "main": MAIN, "run_id": RUN,
             "godkand_av": "Carneteg", "fil_sha256": "b" * 64, "md5": z.md5(z.korttext(text, "131", RUN)),
             "sha256": "c" * 64, "marke": z.marke("131", RUN), "torr": "rader: inga", "installerad": NU,
             "stopp": None, "version": "20261107093000", "md5_ok": True, "sjalvtest_ok": True, "ddl_ok": True,
             "advisors_ok": True, "advisors_fore": "13/0/137/1", "advisors_efter": "13/0/137/1"}
        return z.kvitton_fran_json(z.kvitton_till_json([k]))

    def test_misslyckad_pr_kan_koras_om_utan_ny_push(self):
        gh, _ = self.igen_gh()
        pushad = gh.grenar.pop(self.GREN)
        gh.post_kod = 502
        git = []

        def kor_git(args, **kw):
            git.append(args[1])
            if args[1] == "push":
                gh.grenar[self.GREN] = pushad
            return mock.Mock(returncode=0, stderr="")
        with mock.patch.object(z.subprocess, "run", kor_git):
            with self.assertRaisesRegex(z.Stopp, "kvitto_igen"):
                z.kvitto_pr(gh, self.kvitton(), "gh-prov", ["docs/reviews/MIGRATION-131-DRIFT-2026-11-07.md"])
            self.assertEqual(git, ["checkout", "add", "commit", "push"])
            # Omkörning: grenen finns, ingen ny push, PR:en skapas.
            gh.post_kod = 201
            nr = z.kvitto_pr(gh, self.kvitton(), "gh-prov", ["docs/reviews/MIGRATION-131-DRIFT-2026-11-07.md"])
            self.assertEqual(git, ["checkout", "add", "commit", "push"])
            self.assertEqual(nr, 900)
            # En tredje gång återanvänds PR:en.
            self.assertEqual(z.kvitto_pr(gh, self.kvitton(), "gh-prov", []), 900)
        self.assertEqual(len(gh.prs), 1)

    def igen_gh(self):
        gh = FakeGitHub()
        gh.runs[RUN] = {"path": ".github/workflows/zeus-drift-godkand.yml", "head_branch": "main",
                        "event": "workflow_dispatch", "repository": {"full_name": "Carneteg/Project-Zeus"},
                        "head_sha": MAIN}
        gh.grenar[self.GREN] = self.SHA1
        kvitto = "docs/reviews/MIGRATION-131-DRIFT-2026-11-07.md"
        filer = [{"filename": kvitto, "status": "added"},
                 {"filename": "supabase/migrations/STATUS.json", "status": "modified"}]
        gh.commits[self.SHA1] = {"parents": [{"sha": MAIN}], "commit": {"message": "Kvitto: 131 i drift (zeus-drift-"
                                                                                    "godkand run %s)" % RUN},
                                 "files": filer}
        # Körningens commit (MAIN) är main; main har sedan gått vidare, så main...sha är "diverged" med en
        # commit före och samma filer.
        gh.jamforelser["%s...%s" % (MAIN, self.SHA1)] = {"status": "ahead", "ahead_by": 1, "behind_by": 0,
                                                         "total_commits": 1, "commits": [{"sha": self.SHA1}],
                                                         "files": [dict(f) for f in filer]}
        gh.jamforelser["main...%s" % self.SHA1] = {"status": "diverged", "ahead_by": 1, "behind_by": 3,
                                                   "total_commits": 1, "commits": [{"sha": self.SHA1}],
                                                   "files": [dict(f) for f in filer]}
        gh.filer[kvitto] = z.kvitto_md(self.kvitton()[0])
        return gh, kvitto

    def test_kvitto_igen_publicerar_fran_grenen_utan_databas(self):
        gh, _ = self.igen_gh()
        with mock.patch.object(z.subprocess, "run", side_effect=AssertionError("ingen git")):
            self.assertEqual(z.kvitto_igen(gh, ["131"], RUN), 900)
            self.assertEqual(z.kvitto_igen(gh, ["131"], RUN), 900)
        self.assertEqual(len(gh.prs), 1)
        self.assertEqual(gh.prs[0]["title"], "Kvitto: 131 i drift (zeus-drift-godkand run %s)" % RUN)
        self.assertFalse(gh.prs[0]["draft"])
        self.assertFalse([a for a in gh.anrop if "api.supabase.com" in str(a)])
        self.assertEqual([a[1] for a in gh.anrop if a[0] == "POST"], ["/pulls"])

    def test_kvitto_igen_provar_gren_korning_och_kvitto(self):
        fall = {
            "kräver run-id": lambda gh, kv: None,
            "är inte zeus-drift-godkand": lambda gh, kv: gh.runs[RUN].update(path=".github/workflows/annat.yml"),
            "är inte zeus-drift-godkand ": lambda gh, kv: gh.runs[RUN].update(head_branch="claude/x"),
            "finns inte": lambda gh, kv: gh.grenar.clear(),
            "exakt en förälder": lambda gh, kv: gh.commits[self.SHA1].update(parents=[]),
            "inte körningens commit": lambda gh, kv: gh.commits[self.SHA1].update(parents=[{"sha": "e" * 40}]),
            "saknar head_sha": lambda gh, kv: gh.runs[RUN].pop("head_sha"),
            "utanför kvittolistan": lambda gh, kv: gh.jamforelser["%s...%s" % (MAIN, self.SHA1)]["files"].append(
                {"filename": "x.py", "status": "modified"}),
            "filer och jämförelsen": lambda gh, kv: gh.commits[self.SHA1]["files"].append(
                {"filename": "sites-admin/index.html", "status": "modified"}),
            "0 kvitton för 131": lambda gh, kv: [x.update(files=[{"filename": "supabase/migrations/STATUS.json",
                                                                  "status": "modified"}])
                                                 for x in (gh.commits[self.SHA1],
                                                           gh.jamforelser["%s...%s" % (MAIN, self.SHA1)],
                                                           gh.jamforelser["main...%s" % self.SHA1])],
            "ovanpå main": lambda gh, kv: gh.jamforelser["main...%s" % self.SHA1].update(
                ahead_by=2, commits=[{"sha": "e" * 40}, {"sha": self.SHA1}]),
            "utanför kvittolistan .jämförelsen mot main.": lambda gh, kv: gh.jamforelser[
                "main...%s" % self.SHA1]["files"].append({"filename": "scripts/x.py", "status": "modified"}),
            "stämmer inte": lambda gh, kv: gh.filer.update({kv: gh.filer[kv].replace(RUN, "987654321")}),
            "kvittomeddelande": lambda gh, kv: gh.commits[self.SHA1]["commit"].update(message="hej"),
        }
        for orsak, andra in fall.items():
            with self.subTest(orsak=orsak):
                gh, kv = self.igen_gh()
                andra(gh, kv)
                with self.assertRaisesRegex(z.Stopp, orsak.strip()):
                    z.kvitto_igen(gh, ["131"], "" if orsak == "kräver run-id" else RUN)
                self.assertEqual(gh.prs, [])

    def test_extra_commits_under_kvittocommiten_avvisas(self):
        """Granskningen av 890c0d84: en gren med godtyckliga commits under en sista kvittocommit. Varken föräldern
        eller jämförelsen godtar den, och ingen PR skapas."""
        gh, kv = self.igen_gh()
        frammande = "f" * 40
        gh.commits[self.SHA1]["parents"] = [{"sha": frammande}]
        gh.jamforelser["%s...%s" % (MAIN, self.SHA1)].update(
            ahead_by=2, total_commits=2, commits=[{"sha": frammande}, {"sha": self.SHA1}],
            files=gh.jamforelser["%s...%s" % (MAIN, self.SHA1)]["files"] + [{"filename": "worker_v1_2.py"}])
        with self.assertRaisesRegex(z.Stopp, "inte körningens commit"):
            z.kvitto_igen(gh, ["131"], RUN)
        # Även om föräldern skulle se rätt ut stoppar jämförelsen mot körningens commit.
        gh.commits[self.SHA1]["parents"] = [{"sha": MAIN}]
        with self.assertRaisesRegex(z.Stopp, "exakt en commit ovanpå körningens commit"):
            z.kvitto_igen(gh, ["131"], RUN)
        self.assertEqual(gh.prs, [])
        self.assertFalse([a for a in gh.anrop if a[0] == "POST"])

    def andra_filstatus(self, gh, var, andra):
        """Ändrar filerna i en av de tre listorna (commiten, jämförelsen mot körningen, jämförelsen mot main)."""
        lista = {"commit": gh.commits[self.SHA1], "bas": gh.jamforelser["%s...%s" % (MAIN, self.SHA1)],
                 "main": gh.jamforelser["main...%s" % self.SHA1]}[var]
        andra(lista["files"])

    FILFALL = {
        # En kodfil döps om till en kvittosökväg: filename står i listan, men det är scripts/… som försvinner.
        "renamed": lambda filer: filer.__setitem__(0, {
            "filename": filer[0]["filename"], "status": "renamed",
            "previous_filename": "scripts/zeus_drift_godkand.py"}),
        # Samma sak där bara previous_filename avslöjar det.
        "previous_filename": lambda filer: filer[0].update(previous_filename="scripts/zeus_drift_godkand.py"),
        # En fil i listan tas bort.
        "removed": lambda filer: filer.append({"filename": "sites-admin/index.html", "status": "removed"}),
        "removed STATUS.json": lambda filer: filer[1].update(status="removed"),
        "copied": lambda filer: filer.__setitem__(0, {
            "filename": filer[0]["filename"], "status": "copied",
            "previous_filename": "docs/reviews/MIGRATION-130-DRIFT-2026-11-05.md"}),
        "changed": lambda filer: filer[1].update(status="changed"),
        "okänd status": lambda filer: filer[1].pop("status"),
        "kvitto som ändras": lambda filer: filer[0].update(status="modified"),
        "STATUS.json som läggs till": lambda filer: filer[1].update(status="added"),
    }

    def test_filstatus_i_kvitto_igen(self):
        """Granskningen av d9f26886: bara status added (kvitton) och modified (övriga), utan previous_filename,
        i commiten och i båda jämförelserna. Ingen PR skapas annars."""
        for var in ("commit", "bas", "main"):
            for namn, andra in self.FILFALL.items():
                with self.subTest(var=var, fall=namn):
                    gh, _ = self.igen_gh()
                    self.andra_filstatus(gh, var, andra)
                    with self.assertRaisesRegex(z.Stopp, "status|kvitton läggs till"):
                        z.kvitto_igen(gh, ["131"], RUN)
                    self.assertEqual(gh.prs, [])
                    self.assertFalse([a for a in gh.anrop if a[0] == "POST"])

    def test_filstatus_nar_kvitto_pr_ateranvander_grenen(self):
        for var in ("commit", "bas", "main"):
            for namn, andra in self.FILFALL.items():
                with self.subTest(var=var, fall=namn):
                    gh, _ = self.igen_gh()
                    self.andra_filstatus(gh, var, andra)
                    with mock.patch.object(z.subprocess, "run", side_effect=AssertionError("ingen git")):
                        with self.assertRaisesRegex(z.Stopp, "status|kvitton läggs till"):
                            z.kvitto_pr(gh, self.kvitton(), "gh-prov", [])
                    self.assertEqual(gh.prs, [])

    def test_kvitto_pr_provar_en_gren_som_redan_finns(self):
        """Granskningen av 890c0d84: samma prövning när kvitto_pr återanvänder en gren som redan finns."""
        gh, _ = self.igen_gh()
        gh.commits[self.SHA1]["parents"] = [{"sha": "e" * 40}]
        with mock.patch.object(z.subprocess, "run", side_effect=AssertionError("ingen git")):
            with self.assertRaisesRegex(z.Stopp, "inte körningens commit"):
                z.kvitto_pr(gh, self.kvitton(), "gh-prov", [])
            self.assertEqual(gh.prs, [])
            gh.commits[self.SHA1]["parents"] = [{"sha": MAIN}]
            self.assertEqual(z.kvitto_pr(gh, self.kvitton(), "gh-prov", []), 900)

    def test_kvitto_igen_med_stoppkvitto_blir_utkast(self):
        gh, kv = self.igen_gh()
        stopp = "docs/reviews/MIGRATION-131-DRIFT-STOPP-2026-11-07.md"
        for x in (gh.commits[self.SHA1], gh.jamforelser["%s...%s" % (MAIN, self.SHA1)],
                  gh.jamforelser["main...%s" % self.SHA1]):
            x["files"] = [{"filename": stopp, "status": "added"}]
        gh.commits[self.SHA1]["commit"]["message"] = "STOPP: migration 131 installerad men inte godkänd"
        gh.filer[stopp] = gh.filer.pop(kv)
        z.kvitto_igen(gh, ["131"], RUN)
        self.assertTrue(gh.prs[0]["draft"])

    def test_main_kvitto_igen_vagrar_supabase_nyckel(self):
        with mock.patch.dict("os.environ", {"SUPABASE_ACCESS_TOKEN": "x", "ZEUS_DRIFT_MIGRATION": "131",
                                            "ZEUS_DRIFT_KVITTO_IGEN": RUN}, clear=True), \
                redirect_stderr(io.StringIO()):
            self.assertEqual(z.main(["--kvitto-igen"]), 1)


class Workflow(unittest.TestCase):
    def setUp(self):
        self.text = WF.read_text(encoding="utf-8")

    def jobb(self, namn):
        return re.search(r"^  %s:\n(.*?)(?=^  [a-z]+:\n|\Z)" % namn, self.text, re.M | re.S).group(1)

    def test_bara_dispatch_bara_main_och_hemligheten_bara_i_kor(self):
        self.assertIn("on:\n  workflow_dispatch:\n    inputs:\n      migration:\n", self.text)
        self.assertNotIn("schedule:", self.text)
        self.assertNotIn("push:", self.text)
        for namn in ("forbered", "kor", "bygg", "kvitto", "kvittoigen"):
            with self.subTest(namn=namn):
                self.assertIn("github.ref == 'refs/heads/main'", self.jobb(namn))
                self.assertEqual("secrets." in self.jobb(namn), namn == "kor")
        # Läget kvitto_igen kör bara jobbet kvittoigen; forbered och kor (och därmed bygg och kvitto) hoppas över.
        self.assertIn("if: github.ref == 'refs/heads/main' && inputs.kvitto_igen == ''\n", self.jobb("forbered"))
        self.assertIn("if: github.ref == 'refs/heads/main' && inputs.kvitto_igen == ''\n", self.jobb("kor"))
        self.assertIn("if: github.ref == 'refs/heads/main' && inputs.kvitto_igen != ''\n", self.jobb("kvittoigen"))
        self.assertNotIn("environment:", self.jobb("kvittoigen"))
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
        self.assertEqual(self.text.count("python3 -I scripts/zeus_drift_godkand.py"), 5)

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
        self.assertEqual(perms("kvittoigen"), {"contents: read", "actions: read", "pull-requests: write"})
        self.assertNotIn("node ", self.jobb("kvittoigen"))
        self.assertNotIn("GITHUB_TOKEN", self.jobb("bygg"))
        self.assertNotIn("node ", self.jobb("kvitto"))

    def test_yaml_gar_att_lasa(self):
        try:
            import yaml
        except ImportError:
            self.skipTest("PyYAML saknas")
        d = yaml.safe_load(self.text)
        self.assertEqual(set(d["jobs"]), {"forbered", "kor", "bygg", "kvitto", "kvittoigen"})
        self.assertEqual(d[True]["workflow_dispatch"]["inputs"]["kvitto_igen"]["default"], "")
        self.assertEqual(d["jobs"]["kor"]["environment"], "zeus-drift")
        self.assertEqual(d["jobs"]["kvitto"]["needs"], ["kor", "bygg"])
        self.assertEqual(d[True]["workflow_dispatch"]["inputs"]["migration"]["type"], "string")


class KlassarensTempkatalog(unittest.TestCase):
    """Klassarens tempkatalog lever med processen och städas när den avslutas."""

    def test_katalogen_finns_under_korningen_och_ar_borta_efter_processen(self):
        import subprocess
        head = subprocess.run(["git", "rev-parse", "HEAD"], cwd=ROOT, capture_output=True,
                              text=True, check=True).stdout.strip()
        kod = ("import sys; from pathlib import Path; sys.path.insert(0, sys.argv[1]);"
               "from scripts import zeus_drift_godkand as z;"
               "m = z.klassare_for(Path(sys.argv[1]), sys.argv[2]);"
               "k = Path(m.__file__).resolve().parents[1];"
               "assert k.name.startswith('zeus-klassare-') and k.is_dir(), k;"
               "assert z.klassare_for(Path(sys.argv[1]), sys.argv[2]) is m;"
               "assert k.is_dir();"
               "print(k)")
        r = subprocess.run([sys.executable, "-c", kod, str(ROOT), head], capture_output=True,
                           text=True, timeout=120)
        self.assertEqual(r.returncode, 0, r.stderr[-2000:])
        katalog = Path(r.stdout.strip().splitlines()[-1])
        self.assertTrue(katalog.name.startswith("zeus-klassare-"))
        self.assertFalse(katalog.exists())


if __name__ == "__main__":
    unittest.main()

