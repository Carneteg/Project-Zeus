"""330: planeraren läser ett importerat och verifierat Carneteg-repo (Mingle), aldrig Zeus egna repon.

Statiska prov av migrationen, återställningen och listorna, läsvägen i cloud/repo_las.py (nyckel för exakt ett repo,
bara läsning, bara GET, strikt namn) och workerns rad. Databasprovet är tests/db/kallrepo_import_330.sh."""
import hashlib
import json
import re
import sys
import types
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(ROOT / "scripts"))
sys.path.insert(0, str(ROOT / "tests"))
from scripts import zeus_drift_godkand as z  # noqa: E402
import isolerat_prov as ip  # noqa: E402
from cloud import github_app  # noqa: E402
from cloud import repo_las as rl  # noqa: E402

MIG_FIL = ROOT / "supabase/migrations/330_kallrepo_import_las.sql"
ATER_FIL = ROOT / "supabase/rollback/330_kallrepo_import_las.sql"
MIG = MIG_FIL.read_text(encoding="utf-8")
ATER = ATER_FIL.read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/kallrepo_import_330.sh").read_text(encoding="utf-8")
WORKER = (ROOT / "worker_v1_2.py").read_text(encoding="utf-8")

# Lästa med SELECT i drift 2026-11-17 (md5(pg_get_functiondef)).
KALL_DRIFT = "f0fd69b549dac2f285f6e280f7dd8215"
UPP_DRIFT = "e96be54ad80544859bc8264e155ea7da"
K327_DRIFT = "f9850cd03d32491c6c6ec4420fb1dfff"
# Uppmätta med pg_get_functiondef på PG16.
KALL_330 = "43d873ed4eebb1575adfe22750d59f5e"
UPP_330 = "26309613d0c481e51d7a7f8338578b1e"
K327_330 = "5fd4c8e9997537df45d8f2e9fa06b3f5"
IMP_330 = "4cf0cb78348da74a7a1e476a5ed81cd3"

SHA = "a" * 40
KEY = "-----BEGIN PRIVATE KEY-----\nsynthetic\n-----END PRIVATE KEY-----\n"
TOKEN = "ghs_" + "m" * 36
MINGLE_ID = "861234567"      # importens repo_id (verifierat av 237)
PZ_ID = 772345678            # Project-Zeus id: ett annat repo som döpts om till Mingle


def definition(sql, namn):
    m = re.search(r"^CREATE OR REPLACE FUNCTION public\.%s\(.*?\$function\$\n(?=;\n)" % namn, sql, re.S | re.M)
    return m.group(0)


def md5(t):
    return hashlib.md5(t.encode("utf-8")).hexdigest()


class Migration330(unittest.TestCase):
    def test_kallkontrollen_ligger_forst(self):
        forsta = re.search(r"(?m)^(?!\s*--)\s*\S", MIG)
        self.assertTrue(MIG[forsta.start():].lstrip().startswith("do $kalla330$"))
        kalla = MIG.split("do $kalla330$", 1)[1].split("end $kalla330$;", 1)[0]
        for d in (KALL_DRIFT, KALL_330, UPP_DRIFT, UPP_330, K327_DRIFT, K327_330, IMP_330):
            self.assertIn("'%s'" % d, kalla)
        for text in ("'{postgres=X/postgres}'", "'{postgres=X/postgres,service_role=X/postgres}'", "'search_path=public'",
                     "raise exception 'zeus_spärr: 330: %; ingenting ändrat', v_fel;",
                     "raise exception 'zeus_spärr: 330: kräver 237, 250 och 327; ingenting ändrat';"):
            self.assertIn(text, kalla)

    def test_aterstallningen_ar_driftens_ordagrant(self):
        self.assertEqual(md5(definition(ATER, "zeus_projekt_kallrepo")), KALL_DRIFT)
        self.assertEqual(md5(definition(ATER, "zeus_repo_for_uppdrag")), UPP_DRIFT)
        self.assertEqual(md5(definition(ATER, "zeus_byggplan_kalla_327")), K327_DRIFT)
        self.assertEqual(md5(definition(MIG, "zeus_byggplan_kalla_327")), K327_330)
        # 330:s källkontroll i 327 skiljer sig från driftens bara i raden för kallrepo.
        ny, gammal = definition(MIG, "zeus_byggplan_kalla_327"), definition(ATER, "zeus_byggplan_kalla_327")
        self.assertEqual(ny.replace(
            "    -- 330: också 330:s zeus_projekt_kallrepo (250:s villkor ordagrant plus importens gren).\n", "").replace(
            " and v ->> 'kall_md5' is distinct from '%s'" % KALL_330, ""), gammal)
        self.assertLess(ATER.index("do $kalla330r$"), ATER.index("CREATE OR REPLACE FUNCTION"))
        self.assertEqual([r.strip() for _, r in z.destruktiva_rader(ATER)], [
            "drop function if exists public.zeus_selftest_kallrepo_import_330();",
            "drop function if exists public.zeus_projekt_kallrepo_import(uuid);"])
        for d in (KALL_DRIFT, KALL_330, UPP_DRIFT, UPP_330, K327_DRIFT, K327_330):
            self.assertIn("'%s'" % d, ATER)

    def test_kallrepo_har_250_ordagrant_och_en_andra_gren(self):
        kropp = MIG.split("create or replace function zeus_projekt_kallrepo(p_projekt uuid)", 1)[1].split("$$;", 1)[0]
        self.assertIn("""  select i.repo from zeus_projekt_infra i
   where i.project_id = p_projekt and i.status = 'klar' and not coalesce(i.sjalv, false)
     and i.repo <> 'Carneteg/zeus-produkter' and zeus_projekt_repo_giltigt(i.repo, i.slug)
  union all
""", kropp)
        self.assertIn("select r.repo from (select zeus_projekt_kallrepo_import(p_projekt) as repo) r where r.repo is not null", kropp)
        imp = MIG.split("create or replace function zeus_projekt_kallrepo_import(p_projekt uuid)", 1)[1].split("$$;", 1)[0]
        for villkor in ("i.status = 'klar'", "i.importerad", "not coalesce(i.sjalv, false)", "i.repo_id is not null",
                        "i.repo_sha is not null", "i.repo = imp.repo", "split_part(i.repo, '/', 1) = 'Carneteg'",
                        "lower(i.repo) not in ('carneteg/project-zeus', 'carneteg/zeus-produkter')",
                        "zeus_projekt_import_repo_giltigt(i.repo)", "i.repo = any (array['Carneteg/Mingle'])"):
            self.assertIn(villkor, imp)
        self.assertNotIn("Project-Zeus'", imp.split("i.repo = any", 1)[1])
        self.assertIn("v_imp := v_repo is not null and v_repo is not distinct from zeus_projekt_kallrepo_import((u ->> 'project_id')::uuid);", MIG)
        self.assertIn("'repo_id', case when v_imp then (select i.repo_id from zeus_projekt_infra i", MIG)

    def test_urvalet_ar_detsamma_i_sql_och_python(self):
        """Fråga 1 i granskningen: appens urval står på två ställen och ska vara identiskt."""
        imp = MIG.split("create or replace function zeus_projekt_kallrepo_import(p_projekt uuid)", 1)[1].split("$$;", 1)[0]
        m = re.findall(r"and i\.repo = any \(array\[([^\]]*)\]\)", imp)
        self.assertEqual(len(m), 1)
        sql = {tuple(x.split("/")) for x in re.findall(r"'([^']*)'", m[0])}
        self.assertEqual(sql, set(rl.IMPORT_URVAL))
        self.assertEqual(sql, {("Carneteg", "Mingle")})
        self.assertTrue(all((o.lower(), n.lower()) not in rl.ZEUS_EGNA for o, n in sql))

    def test_inga_nya_rattigheter_inga_rader_inga_nekade_ord(self):
        self.assertNotRegex(MIG, r"(?im)^\s*grant\b")
        self.assertEqual(re.findall(r"(?im)^revoke .*$", MIG), [
            "revoke all on function zeus_projekt_kallrepo_import(uuid) from public, anon, authenticated, service_role;",
            "revoke all on function zeus_selftest_kallrepo_import_330() from public, anon, authenticated, service_role;"])
        self.assertEqual(z.destruktiva_rader(MIG), [])
        utan_test = re.sub(r"(?s)create or replace function zeus_selftest_kallrepo_import_330\(\).*?end \$\$;", "", MIG)
        kod = re.sub(r"'[^']*'", "''", re.sub(r"(?m)--.*$", "", utan_test))
        self.assertNotRegex(kod, r"(?i)\b(update|insert into|execute|alter table|create table)\b")
        self.assertFalse(MIG.startswith("-- körs efter:"))

    def test_sjalvtestet(self):
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_kallrepo_import_330"])
        s = MIG.split("create or replace function zeus_selftest_kallrepo_import_330()", 1)[1].split("end $$;", 1)[0]
        self.assertEqual(s.count("return next;"), 5)
        self.assertEqual(s.count("raise exception 'zeus_selftest_rollback';"), 4)
        self.assertIn("language plpgsql set search_path = public as $$", s)  # invoker
        for text in ("'carneteg/project-zeus'", "'Carneteg/Project-Zeus'", "set repo_id = null", "repo_sha = null",
                     "u ->> 'repo_id' is distinct from (select i.repo_id from zeus_projekt_infra i where i.project_id = q)",
                     "'annan-org-330/Mingle'", "'Carneteg/Sjalvtest-Urval-330'", "'Carneteg/Sjalvtest-Annat-330'",
                     "exception when check_violation then null;", "has_function_privilege"):
            self.assertIn(text, s)

    def test_kedjan_provet_och_listorna(self):
        self.assertIn('if [ "$(basename "$f")" = "330_kallrepo_import_las.sql" ]; then continue; fi', KEDJA)
        self.assertNotIn("m330=", KEDJA)
        self.assertNotIn("330_kallrepo_import_las.sql", ip.SELFTEST_UPPSKJUTNA)
        self.assertLess(KEDJA.index('sh "$DIR/byggplan_repo_327.sh" "$DB"'), KEDJA.index('sh "$DIR/kallrepo_import_330.sh" "$DB"'))
        # 330 beror inte på något uppskjutet: 237, 250 och 327 körs i nummerordning, också i nattproberna.
        for f in ("237_projektimport.sql", "250_kallatkomst.sql", "327_byggplan_repovillkor.sql"):
            self.assertNotIn(f, ip.SELFTEST_UPPSKJUTNA)
        for f in ("legacy_pass_probe.py", "real_suite_probe.py"):
            t = (ROOT / "docs/reviews/nightly-isolation-2026-11-15" / f).read_text(encoding="utf-8")
            self.assertNotRegex(t, r"\b(237|250|327|330)\b")
        bas = [f for f in ip.bas_ordning(str(ROOT), 330, "330_kallrepo_import_las.sql") if f]
        self.assertLess(bas.index("supabase/migrations/250_kallatkomst.sql"), bas.index("supabase/migrations/327_byggplan_repovillkor.sql"))
        self.assertNotIn("supabase/migrations/330_kallrepo_import_las.sql", bas)
        self.assertEqual(len(re.findall(r"^stopp ", PROV, re.M)), 4)
        self.assertEqual(len(re.findall(r"^mut ", PROV, re.M)), 6)
        for text in ("$KALL_250", "$UPP_330", "strategy file_copy", "drop constraint zeus_projekt_import_repo_check",
                     "zeus_selftest_byggplan_repo_327", "test \"$(sjalvtest \"$DB\")\" = 11111"):
            self.assertIn(text, PROV)

    def test_status_och_drift_ja(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        # Före drift under ej_i_drift, efter kvittot under i_drift; aldrig båda listorna.
        self.assertNotEqual("330" in status["ej_i_drift"], "330" in status["i_drift"])
        self.assertEqual(sorted(z.forutsattningar("330", MIG, status)), ["237", "250", "327"])
        rad = status["driftordning"]["330"]
        for text in ("Kräver 237, 250 och 327", "327 är driftsatt 2026-11-17, zeus-drift-godkand körning 65, men står under ej_i_drift",
                     "C-listad", "Ej i drift", "Advisors väntas oförändrade", "repo_id"):
            self.assertIn(text, rad)
        ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))["migrationer"]["330"]
        self.assertEqual(ja["citat"], "ja till dessa: Läsrätt till importerade Carneteg-repon (Mingle)")
        self.assertEqual(ja["datum"], "2026-11-17")
        self.assertIn("Tobias", ja["kalla"])
        self.assertEqual(ja["sql_sha256"], hashlib.sha256(MIG_FIL.read_bytes()).hexdigest())


class FakeGitHub:
    """GitHub för Carneteg/Mingle: installationen via repot, nyckeln och läsningen. Allt annat ger 404."""

    def __init__(self, installerad=True, repo=None):
        self.calls = []
        self.installerad = installerad
        self.repo = {"id": int(MINGLE_ID), "full_name": "Carneteg/Mingle", "fork": False, "owner": {"login": "Carneteg"},
                     "default_branch": "main", "size": 5}
        self.repo.update(repo or {})

    def __call__(self, host, path, headers, maximum, *, method="GET", body=None):
        self.calls.append((path, method, json.loads(body) if body else None))
        assert host == "api.github.com"
        if path == "/repos/Carneteg/Mingle/installation" and method == "GET":
            if not self.installerad:
                return 404, b"{}"
            return 200, json.dumps({"id": 9, "account": {"login": "Carneteg"}}).encode()
        if path == "/app/installations/9/access_tokens" and method == "POST":
            return 201, json.dumps({"token": TOKEN}).encode()
        assert headers["Authorization"] == "Bearer " + TOKEN
        assert method == "GET"
        base = "/repos/Carneteg/Mingle"
        if path == base:
            return 200, json.dumps(self.repo).encode()
        if path == base + "/commits/main":
            return 200, json.dumps({"sha": SHA}).encode()
        if path == base + "/git/trees/" + SHA + "?recursive=1":
            return 200, json.dumps({"truncated": False, "tree": [{"path": "README.md", "type": "blob", "mode": "100644"}]}).encode()
        return 404, b"{}"


class Lasvagen(unittest.TestCase):
    def setUp(self):
        self.orig_imp, self.orig_proj = github_app.installation_token_import, github_app.installation_token
        self.seen = []

        def spy(owner, repo, app_id, key, **kw):
            self.seen.append((owner, repo, kw.get("permissions")))
            return self.orig_imp(owner, repo, app_id, key, sign=lambda m, k: b"s" * 256, **kw)

        def projektvag(*a, **kw):
            raise AssertionError("projektvägens installation_token får inte användas för en import")
        github_app.installation_token_import, github_app.installation_token = spy, projektvag

    def tearDown(self):
        github_app.installation_token_import, github_app.installation_token = self.orig_imp, self.orig_proj

    def test_mingle_lases_med_en_nyckel_for_exakt_repot_och_bara_lasning(self):
        gh = FakeGitHub()
        las = rl.oppna("Carneteg", "Mingle", "12345", KEY, request=gh, importerad=True, repo_id=MINGLE_ID)
        self.assertEqual((las.repo, las.sha, las.sokvagar), ("Carneteg/Mingle", SHA, ["README.md"]))
        self.assertEqual(self.seen, [("Carneteg", "Mingle", {"contents": "read", "metadata": "read"})])
        post = [c for c in gh.calls if c[1] == "POST"]
        self.assertEqual(post, [("/app/installations/9/access_tokens", "POST",
                                 {"permissions": {"contents": "read", "metadata": "read"}, "repositories": ["Mingle"]})])
        self.assertTrue(all(m == "GET" for p, m, _ in gh.calls if p != "/app/installations/9/access_tokens"))

    def test_lasaren_gor_bara_get(self):
        gh = FakeGitHub()
        las = rl.oppna("Carneteg", "Mingle", "12345", KEY, request=gh, importerad=True, repo_id=MINGLE_ID)
        with self.assertRaises(rl.RepoLasFel):
            las._request("api.github.com", "/repos/Carneteg/Mingle/git/refs", {}, 100, method="POST", body=b"{}")
        with self.assertRaises(rl.RepoLasFel):
            las._request("api.github.com", "/repos/Carneteg/Mingle", {}, 100, method="DELETE")

    def test_zeus_egna_repon_och_andra_nekas_fore_varje_anrop(self):
        for org, slug in (("Carneteg", "Project-Zeus"), ("carneteg", "project-zeus"), ("Carneteg", "zeus-produkter"),
                          ("Carneteg", "Aurefold"), ("annan-org", "Mingle"), ("Carneteg", "mingle"),
                          ("Carneteg", ".."), ("Carneteg", "Mingle/../Project-Zeus"), ("Carneteg ", "Mingle"),
                          ("Carneteg", "Mingle\n"), (None, "Mingle"), ("Carneteg", None), ("Carneteg", "Project-Zeus.git"),
                          ("Carneteg", "zeus-produkter.GIT"), ("Carneteg", "Mingle.git")):
            gh = FakeGitHub()
            with self.subTest(org=org, slug=slug), self.assertRaises(rl.RepoLasFel) as e:
                rl.oppna(org, slug, "12345", KEY, request=gh, importerad=True, repo_id=MINGLE_ID)
            self.assertEqual(e.exception.felklass, "ovrigt")
            self.assertEqual(gh.calls, [], "inget anrop mot GitHub")
            self.assertEqual(self.seen, [])
        with self.assertRaises(rl.RepoLasFel):
            rl.RepoLasare("Carneteg", "Project-Zeus", TOKEN, request=FakeGitHub(), importerad=True, repo_id=MINGLE_ID)

    def test_git_suffixet_normaliseras_for_zeus_egna(self):
        """L5: Project-Zeus.git är Project-Zeus; den nekas av ZEUS_EGNA även om urvalet skulle ändras."""
        orig = rl.IMPORT_URVAL
        try:
            rl.IMPORT_URVAL = frozenset({("Carneteg", "Project-Zeus.git"), ("Carneteg", "zeus-produkter.git"),
                                         ("Carneteg", "Mingle")})
            self.assertFalse(rl.import_repo_ok("Carneteg", "Project-Zeus.git"))
            self.assertFalse(rl.import_repo_ok("Carneteg", "zeus-produkter.git"))
            self.assertTrue(rl.import_repo_ok("Carneteg", "Mingle"))
        finally:
            rl.IMPORT_URVAL = orig

    def test_lasningen_ar_bunden_till_repo_id(self):
        """M1: ett omdöpt repo (Project-Zeus som heter Mingle), en fork, ett annat full_name eller en annan ägare
        nekas innan något innehåll lämnas ut; utan giltigt repo_id begärs ingen nyckel."""
        for namn, repo in (("omdöpt Project-Zeus", {"id": PZ_ID}),
                           ("fork", {"fork": True}),
                           ("fork saknas", {"fork": None}),
                           ("id som text", {"id": MINGLE_ID}),
                           ("annat full_name", {"full_name": "Carneteg/Project-Zeus"}),
                           ("full_name i gemener", {"full_name": "carneteg/mingle"}),
                           ("annan ägare", {"owner": {"login": "annan"}})):
            gh = FakeGitHub(repo=repo)
            with self.subTest(namn), self.assertRaises(rl.RepoLasFel) as e:
                rl.oppna("Carneteg", "Mingle", "12345", KEY, request=gh, importerad=True, repo_id=MINGLE_ID)
            self.assertIn("har bytts ut", e.exception.orsak)
            self.assertEqual(e.exception.felklass, "ovrigt")
            lasta = [p for p, m, _ in gh.calls if "/commits/" in p or "/git/trees/" in p or "/contents/" in p]
            self.assertEqual(lasta, [], "ingenting lästes efter repots svar")
        for repo_id in (None, "", "0", "abc", "1 ", 861234567, "9" * 21):
            gh = FakeGitHub()
            with self.subTest(repo_id=repo_id), self.assertRaises(rl.RepoLasFel):
                rl.oppna("Carneteg", "Mingle", "12345", KEY, request=gh, importerad=True, repo_id=repo_id)
            self.assertEqual(gh.calls, [], "ingen nyckel utan repo_id")
        # En läsare som inte är bunden lämnar inget innehåll ut.
        las = rl.RepoLasare("Carneteg", "Mingle", TOKEN, request=FakeGitHub(), importerad=True, repo_id=MINGLE_ID)
        self.assertFalse(las.lista("")["success"])
        self.assertFalse(las.las("README.md")["success"])

    def test_appen_utan_repot_i_urvalet_ger_installation_och_ingen_nyckel(self):
        gh = FakeGitHub(installerad=False)
        with self.assertRaises(rl.RepoLasFel) as e:
            rl.oppna("Carneteg", "Mingle", "12345", KEY, request=gh, importerad=True, repo_id=MINGLE_ID)
        self.assertEqual(e.exception.felklass, "installation")
        self.assertEqual([c[1] for c in gh.calls], ["GET"], "ingen nyckel begärdes")
        self.assertNotIn(TOKEN, str(e.exception))

    def test_utan_nyckel_och_projektvagen_som_forut(self):
        with self.assertRaises(rl.RepoLasFel) as e:
            rl.oppna("Carneteg", "Mingle", "", "", request=FakeGitHub(), importerad=True, repo_id=MINGLE_ID)
        self.assertEqual(e.exception.felklass, "ingen_nyckel")
        # Utan importerad (och med importerad som inte är exakt True) nekas Carneteg som före 330.
        for imp in (False, "true", 1, None):
            with self.subTest(importerad=imp), self.assertRaises(rl.RepoLasFel):
                rl.oppna("Carneteg", "Mingle", "", "", request=FakeGitHub(), token_fn=lambda: TOKEN, importerad=imp)
        with self.assertRaises(rl.RepoLasFel):
            rl.RepoLasare("Carneteg", "mingle", TOKEN, request=FakeGitHub())

    def test_nyckeln_star_aldrig_i_lasaren_eller_ett_fel(self):
        las = rl.oppna("Carneteg", "Mingle", "12345", KEY, request=FakeGitHub(), importerad=True, repo_id=MINGLE_ID)
        self.assertNotIn(TOKEN, repr(las))
        self.assertNotIn(TOKEN, json.dumps(rl.lasning(las)))
        self.assertNotIn("som är i drift", MIG.split("Driftordning:", 1)[1].split("\n-- Självtest", 1)[0])
        self.assertNotIn(TOKEN, rl.block(las))
        src = (ROOT / "cloud/repo_las.py").read_text(encoding="utf-8")
        self.assertNotRegex(src, r"(?i)\b(print|logging|log_db_event)\s*\(")
        self.assertNotRegex(src, r"ghs_[A-Za-z0-9]{10,}|BEGIN [A-Z ]*PRIVATE KEY")


class Workern(unittest.TestCase):
    """worker_v1_2.forbered_repo_lasning: databasens "importerad" förs vidare, bara när den är exakt sann."""

    def kor(self, info):
        import importlib
        sys.path.insert(0, str(ROOT / "tests"))
        base = importlib.import_module("test_board_os")
        worker = base.worker
        anrop = []

        class Svar:
            def __init__(self, data):
                self.data = data

            def execute(self):
                return self

        class Klient:
            def rpc(self, name, args):
                anrop.append(name)
                if name == "zeus_repo_for_uppdrag":
                    return Svar(info)
                return Svar({"status": "ok", "kor_modell": True})

        seen = {}

        def oppna(org, slug, app_id, key, **kw):
            seen.update(org=org, slug=slug, kw=kw)
            return types.SimpleNamespace(repo=org + "/" + slug, sha=SHA, gren="main", sokvagar=[], lasta=[], trunkerad=False)
        lasare, _, kor = worker.forbered_repo_lasning(Klient(), "t1", "w1", env={}, oppna=oppna)
        return seen, lasare, anrop

    def test_importerad_fors_vidare(self):
        seen, lasare, _ = self.kor({"project_id": "p", "repo": "Carneteg/Mingle", "org": "Carneteg", "slug": "Mingle",
                                    "importerad": True, "repo_id": MINGLE_ID})
        self.assertEqual(seen["kw"], {"importerad": True, "repo_id": MINGLE_ID})
        self.assertEqual(lasare.repo, "Carneteg/Mingle")

    def test_utan_importerad_som_forut(self):
        for v in (False, None, "true", 1):
            info = {"project_id": "p", "repo": "zeus-projekt/x", "org": "zeus-projekt", "slug": "x"}
            if v is not None:
                info["importerad"] = v
            seen, _, _ = self.kor(info)
            self.assertEqual(seen["kw"], {}, v)

    def test_en_rad_i_workern(self):
        self.assertEqual(WORKER.count("# 330"), 1)
        self.assertIn('**({"importerad": True, "repo_id": info.get("repo_id")} if info.get("importerad") is True else {}))  # 330', WORKER)


if __name__ == "__main__":
    unittest.main()
