"""Etapp E1 (#681): isolerat prov och rollbackbevis, scripts/isolerat_prov.py.

Utan PG16 prövas klassningen, metakommandospärren, kvittots schema, sha256-bindningen, basordningen och
jämförelsen. Med PG16 (/usr/lib/postgresql/16/bin) körs dessutom hela kedjan på ett litet syntetiskt repo och ett
riktigt prov på migration 318 i repot (sätt ZEUS_ISOLERAT_PROV_SNABB=1 för att hoppa över det riktiga provet).
"""
import hashlib
import json
import os
import re
import shutil
import subprocess
import tempfile
import unittest
from unittest import mock

from scripts import isolerat_prov as ip

ROT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HEAD = "a" * 40
NYCKLAR = {"version", "policy", "head_sha", "kalla", "harness", "migration", "bas", "steg", "schema_diff",
           "fingeravtryck", "ytor", "kraver_supabase_gren", "isolerad_provning", "rollback", "resultat", "skal",
           "tidsstampel"}


def pg16_finns():
    if not os.path.isfile(os.path.join(ip.PG_BIN, "initdb")):
        return False
    if os.geteuid() == 0:
        try:
            import pwd
            pwd.getpwnam("postgres")
        except KeyError:
            return False
        return bool(shutil.which("runuser") or os.path.exists("/usr/sbin/runuser"))
    return True


def ytor(sql):
    return ip.klassa(sql)[0]


def farligt(sql):
    return ip.klassa(sql)[1]


SELFTEST = """create or replace function zeus_selftest_%s() returns table (test text, ok boolean, detalj text)
language sql as $f$ %s $f$;
"""


def git(rot, *args):
    return subprocess.run(["git", "-C", rot, "-c", "user.email=t@t", "-c", "user.name=t",
                           "-c", "commit.gpgsign=false"] + list(args),
                          check=True, capture_output=True, text=True).stdout.strip()


def committa(rot):
    """Checka in allt och returnera HEAD."""
    git(rot, "add", "-A")
    git(rot, "commit", "-qm", "x", "--allow-empty")
    return git(rot, "rev-parse", "HEAD")


def syntetiskt_repo(mal_sql, rollback_sql, bas_sql="create table zeus_bas (id int primary key);\n", checka_in=True):
    """Ett litet git-repo med stubbarna, skriptet (byte-likt det som körs), en bas och målet 002, incheckat."""
    rot = tempfile.mkdtemp(prefix="zeus_iso_test_")
    os.makedirs(os.path.join(rot, "supabase", "migrations"))
    os.makedirs(os.path.join(rot, "supabase", "rollback"))
    os.makedirs(os.path.join(rot, "tests", "db"))
    os.makedirs(os.path.join(rot, "scripts"))
    shutil.copy(os.path.join(ROT, ip.STUBBAR), os.path.join(rot, ip.STUBBAR))
    shutil.copy(os.path.abspath(ip.__file__), os.path.join(rot, ip.HARNESS))
    with open(os.path.join(rot, "supabase/migrations/001_bas.sql"), "w", encoding="utf-8") as fh:
        fh.write(bas_sql + SELFTEST % ("bas_001", "select 'bas'::text, to_regclass('zeus_bas') is not null, ''::text"))
    with open(os.path.join(rot, "supabase/migrations/002_mal.sql"), "w", encoding="utf-8") as fh:
        fh.write(mal_sql)
    if rollback_sql is not None:
        with open(os.path.join(rot, "supabase/rollback/002_mal.sql"), "w", encoding="utf-8") as fh:
            fh.write(rollback_sql)
    if checka_in:
        subprocess.run(["git", "init", "-q", rot], check=True)
        committa(rot)
    return rot


def head(rot):
    return git(rot, "rev-parse", "HEAD")


MAL = ("create or replace function zeus_dubbla(x int) returns int language sql immutable as $$ select 2 * x $$;\n"
       "revoke all on function zeus_dubbla(int) from public, anon, authenticated;\n"
       + SELFTEST % ("dubbla_002", "select 'dubbla'::text, zeus_dubbla(21) = 42, ''::text"))
MAL_RB = "drop function if exists zeus_selftest_dubbla_002();\ndrop function if exists zeus_dubbla(int);\n"


class Klassning(unittest.TestCase):
    def test_ren_sql_har_inga_ytor(self):
        self.assertEqual(ytor(MAL + MAL_RB), [])
        self.assertEqual(ytor("create table t (id int); insert into t values (1);"), [])

    def test_varje_supabase_yta_hittas(self):
        fall = {
            "alter table t enable row level security;": "rls_policy",
            "create policy p on t for select using (true);": "rls_policy",
            "select auth.uid();": "auth",
            "insert into storage.buckets (id, name) values ('a', 'a');": "storage",
            "select cron.schedule('a', '* * * * *', 'select 1');": "cron",
            "create extension if not exists pgcrypto;": "extensions",
            "alter default privileges in schema public grant execute on functions to service_role;": "default_privileges",
            "grant select on t to anon;": "grant_anon_authenticated",
            "grant execute on function f() to authenticated;": "grant_anon_authenticated",
            "grant select on t to public;": "grant_anon_authenticated",
            "select * from vault.decrypted_secrets;": "vault",
            "set local role authenticated;": "api_roll",
            "select set_config('role', 'anon', true);": "api_roll",
            "select current_setting('request.jwt.claims', true);": "auth",
            "create event trigger e on ddl_command_end execute function f();": "event_trigger",
            "create role r nologin;": "roller",
            "select net.http_post('https://x');": "pg_net",
            "notify pgrst, 'reload schema';": "postgrest_realtime",
        }
        for sql, yta in fall.items():
            with self.subTest(sql=sql):
                self.assertIn(yta, ytor(sql))

    def test_pg_cron_versaler(self):
        self.assertEqual(ip.forbered("CREATE EXTENSION IF NOT EXISTS pg_cron;\nselect 1;"), "-- pg_cron (stubb)\nselect 1;")

    def test_kommentarer_och_strangar_raknas_inte(self):
        self.assertEqual(ytor("-- create policy p on t; auth.uid()\n/* grant select on t to anon; */ select 1;"), [])
        self.assertEqual(ytor("select 'create policy p on t using (true)', 'auth.uid()', 'vault.secrets';"), [])

    def test_revoke_fran_api_roller_ar_ingen_yta(self):
        self.assertEqual(ytor("revoke all on function f() from public, anon, authenticated;"), [])

    def test_funktionskroppar_ar_kod(self):
        sql = "do $x$ begin create policy p on t using (true); end $x$;"
        self.assertIn("rls_policy", ytor(sql))
        sql = "create function f() returns void language plpgsql as $f$ begin perform auth.uid(); end $f$;"
        self.assertIn("auth", ytor(sql))

    def test_dynamisk_sql_ar_osaker(self):
        self.assertIn("osaker:dynamisk_sql", ytor("do $$ declare v text := 'select 1'; begin execute v; end $$;"))
        self.assertIn("osaker:dynamisk_sql", ytor("do $$ begin execute 'create ' || 'policy p on t using (true)'; end $$;"))
        self.assertIn("osaker:dynamisk_sql", ytor("do $$ begin execute format('grant select on %I to anon', 't'); end $$;"))
        # En enda literal lexas och klassas.
        self.assertEqual(ytor("do $$ begin execute 'create table t2 (id int)'; end $$;"), [])
        self.assertIn("rls_policy", ytor("do $$ begin execute 'create policy p on t using (true)'; end $$;"))
        # grant execute och execute function i en trigger är inte dynamisk SQL.
        self.assertEqual(ytor("grant execute on function f() to service_role; "
                              "create trigger tr after insert on t for each row execute function f();"), [])

    def test_okant_ar_yta(self):
        self.assertEqual(ytor("select 'oavslutad"), ["osaker:lexning"])
        self.assertIn("osaker:lexning", ytor("do $x$ select 'trasig $x$;"))

    def test_farlig_sql_kors_inte(self):
        for sql in ("copy t to program 'curl x';", "copy t from '/etc/passwd';", "select pg_read_file('/etc/passwd');",
                    "create function f() returns int language c as 'x', 'y';", "create extension plpython3u;",
                    "alter system set fsync = off;", "load 'x';", "select lo_import('/etc/passwd');",
                    "create language plperlu;"):
            with self.subTest(sql=sql):
                self.assertTrue(farligt(sql))
        self.assertEqual(farligt(MAL + "create extension if not exists pgcrypto;"), [])

    def test_unicode_escape_nekas(self):
        for sql in ('select U&"a\\0075th".uid();', "select U&\"pg\\005fread\\005ffile\"('/etc/passwd');",
                    "select u&'\\0041';", "select U&'!0041' uescape '!';", 'select U&"x" UESCAPE \'!\';',
                    "do $$ begin perform U&\"pg\\005fread\\005ffile\"('/etc/passwd'); end $$;",
                    "do $$ begin execute 'select U&\"pg\\005fread\\005ffile\"(''/x'')'; end $$;",
                    # kroppen går inte att lexa: råtexten söks
                    "do $x$ begin perform U&\"pg\\005fread\\005ffile\"('/x'); raise notice 'trasig; end $x$;",
                    "do $x$ begin perform pg_read_file('/x'); raise notice 'trasig; end $x$;"):
            with self.subTest(sql=sql):
                self.assertTrue(farligt(sql))
        # I kommentarer och vanliga strängar räknas det inte; ett ord som slutar på u före & är ingen U&.
        self.assertEqual(farligt("-- U&\"x\"\n/* U&'y' */ select 'U&\"z\"', menu & 1 from t;"), [])

    def test_dynamisk_sql_med_backslash_nekas(self):
        self.assertTrue(farligt("do $$ begin execute E'select pg\\x5fread_file(''/x'')'; end $$;"))
        self.assertTrue(farligt("set standard_conforming_strings = off;"))
        # En vanlig sträng med backslash (standard_conforming_strings på) godtas, som i 304.
        self.assertEqual(farligt("do $$ begin execute 'select 1 where ''a'' like ''\\_%'''; end $$;"), [])

    def test_repots_318_ror_rls(self):
        with open(os.path.join(ROT, "supabase/migrations/318_rapport_loppande.sql"), encoding="utf-8") as fh:
            y = ytor(fh.read())
        self.assertIn("rls_policy", y)
        self.assertIn("grant_anon_authenticated", y)


class Metakommandon(unittest.TestCase):
    def test_rad_som_borjar_med_backslash_nekas(self):
        self.assertTrue(ip.metakommandon("select 1;\n\\! id\n"))
        self.assertTrue(ip.metakommandon("select 1;\n   \\copy t to 'x'\n"))
        self.assertTrue(ip.metakommandon("\\set ON_ERROR_STOP on\nselect 1;"))

    def test_backslash_mitt_pa_raden_nekas(self):
        self.assertTrue(ip.metakommandon("select 1; \\gexec\n"))
        self.assertTrue(ip.metakommandon("select 1 \\g /tmp/x\n"))

    def test_backslash_i_strang_eller_kropp_godtas(self):
        self.assertEqual(ip.metakommandon("select E'a\\nb', 'c\\d';"), [])
        self.assertEqual(ip.metakommandon("do $$ begin raise notice 'x\\y'; end $$;"), [])
        self.assertEqual(ip.metakommandon("-- kommentar med \\! id\nselect 1;"), [])

    def test_repots_migrationer_har_inga(self):
        katalog = os.path.join(ROT, ip.MIGRATIONER)
        for f in sorted(os.listdir(katalog)):
            if f.endswith(".sql"):
                with open(os.path.join(katalog, f), encoding="utf-8") as fh:
                    self.assertEqual(ip.metakommandon(fh.read()), [], f)

    def test_metakommando_ger_false_utan_kluster(self):
        rot = syntetiskt_repo(MAL + "\\! id\n", MAL_RB)
        self.addCleanup(shutil.rmtree, rot)
        with mock.patch.object(ip, "Kluster", side_effect=AssertionError("klustret får inte startas")):
            k = ip.prova(rot, head(rot), migration="002")
        self.assertFalse(k["isolerad_provning"])
        self.assertFalse(k["rollback"])
        self.assertEqual(k["resultat"], "failed")
        self.assertIn("psql-metakommando i PR:ens SQL", k["skal"])
        self.assertTrue(k["steg"][0]["metakommandon"]["migration"])

    def test_farlig_sql_ger_false_utan_kluster(self):
        rot = syntetiskt_repo(MAL, MAL_RB + "copy (select 1) to program 'id';\n")
        self.addCleanup(shutil.rmtree, rot)
        with mock.patch.object(ip, "Kluster", side_effect=AssertionError("klustret får inte startas")):
            k = ip.prova(rot, head(rot), migration="002")
        self.assertFalse(k["rollback"])
        self.assertIn("farlig SQL (körs inte)", k["skal"])


class Kvitto(unittest.TestCase):
    def setUp(self):
        self.rot = syntetiskt_repo(MAL, MAL_RB)
        self.addCleanup(shutil.rmtree, self.rot)

    def utan_pg(self, **kw):
        return ip.prova(self.rot, kw.pop("head", None) or head(self.rot), pg_bin="/finns/inte",
                        tmp=tempfile.gettempdir(), **kw)

    def indatafel(self, k):
        self.assertEqual(k["steg"][0]["namn"], "indata")
        self.assertFalse(k["steg"][0]["ok"])
        self.assertEqual((k["resultat"], k["isolerad_provning"], k["rollback"]), ("failed", False, False))
        return k["steg"][0]["detalj"]

    def test_schema_och_storlek(self):
        with mock.patch.dict(os.environ, {"GITHUB_TOKEN": "ghs_hemlig_provtoken_123", "SUPABASE_ACCESS_TOKEN": "sbp_hemlig"}):
            k = self.utan_pg(migration="002")
        self.assertTrue(NYCKLAR <= set(k), NYCKLAR - set(k))
        self.assertEqual((k["version"], k["policy"], k["kalla"]), (1, "iso-681-v1", "pg16-stubbar"))
        self.assertRegex(k["tidsstampel"], r"^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$")
        for s in k["steg"]:
            self.assertIsInstance(s["namn"], str)
            self.assertIsInstance(s["ok"], bool)
        text = json.dumps(k, ensure_ascii=False)
        self.assertLessEqual(len(text.encode()), ip.MAX_KVITTO)
        self.assertNotIn("hemlig", text)
        self.assertIs(k["isolerad_provning"], False)
        self.assertIs(k["rollback"], False)

    def test_ren_miljo_saknar_hemligheter(self):
        with mock.patch.dict(os.environ, {"GITHUB_TOKEN": "x", "AWS_SECRET_ACCESS_KEY": "y", "HTTPS_PROXY": "z"}):
            env = ip.ren_miljo("/tmp")
        self.assertEqual(set(env), {"PATH", "LANG", "LC_ALL", "TZ", "HOME"})
        self.assertTrue(env["PATH"].startswith("/usr/local/bin:"))

    def test_sha256_binds_till_filerna(self):
        k = self.utan_pg(migration="002")
        m = k["migration"]
        with open(os.path.join(self.rot, "supabase/migrations/002_mal.sql"), "rb") as fh:
            self.assertEqual(m["sha256"], hashlib.sha256(fh.read()).hexdigest())
        with open(os.path.join(self.rot, "supabase/rollback/002_mal.sql"), "rb") as fh:
            self.assertEqual(m["rollback_sha256"], hashlib.sha256(fh.read()).hexdigest())
        self.assertEqual(m["fil"], "supabase/migrations/002_mal.sql")
        self.assertEqual(k["head_sha"], head(self.rot))
        with open(os.path.join(self.rot, "supabase/rollback/002_mal.sql"), "a", encoding="utf-8") as fh:
            fh.write("-- isolerat-prov: kvar funktion public.zeus_dubbla\n")
        k2 = self.utan_pg(migration="002", head=committa(self.rot))
        self.assertEqual(k2["migration"]["sha256"], m["sha256"])
        self.assertNotEqual(k2["migration"]["rollback_sha256"], m["rollback_sha256"])
        self.assertEqual(k2["migration"]["markorer"], ["funktion public.zeus_dubbla"])

    def test_fel_ger_false(self):
        fall = [
            dict(migration="002", head="kort"),
            dict(migration="002", head="A" * 40),
            dict(migration="009"),
            dict(migration="2"),
            dict(fil="../utanfor.sql"),
            dict(fil="supabase/migrations/002_mal.sql", andrade=["supabase/migrations/001_bas.sql"]),
            dict(migration="002"),  # inget PG16 här: provet avbryts
        ]
        for f in fall:
            with self.subTest(f=f):
                k = self.utan_pg(**f)
                self.assertIs(k["isolerad_provning"], False)
                self.assertIs(k["rollback"], False)
                self.assertEqual(k["resultat"], "failed")
                self.assertTrue(k["skal"])

    def test_saknad_rollback_ger_rollback_false(self):
        os.remove(os.path.join(self.rot, "supabase/rollback/002_mal.sql"))
        k = self.utan_pg(migration="002")
        self.assertIsNone(k["migration"]["rollback"])
        self.assertIn("rollbackfil saknas", k["skal"])
        self.assertIs(k["rollback"], False)

    def test_fel_head_i_git_repo(self):
        self.assertIn("HEAD", self.indatafel(self.utan_pg(migration="002", head=HEAD)))
        # En äldre commit som finns i repot men inte är HEAD.
        forsta = head(self.rot)
        committa(self.rot)
        self.assertIn("HEAD", self.indatafel(self.utan_pg(migration="002", head=forsta)))

    def test_inte_git_repo_ger_false(self):
        rot = syntetiskt_repo(MAL, MAL_RB, checka_in=False)
        self.addCleanup(shutil.rmtree, rot)
        with mock.patch.object(ip, "Kluster", side_effect=AssertionError("klustret får inte startas")):
            k = ip.prova(rot, HEAD, migration="002")
        self.assertIn("git", self.indatafel(k))
        # En underkatalog i ett git-repo räknas inte som repots rot.
        with mock.patch.object(ip, "Kluster", side_effect=AssertionError("klustret får inte startas")):
            k = ip.prova(os.path.join(self.rot, "supabase"), head(self.rot), fil="supabase/migrations/002_mal.sql")
        self.assertFalse(k["steg"][0]["ok"])

    def test_smutsiga_filer_ger_false(self):
        """Varje provad fil ska vara byte-lik med blobben i head_sha."""
        for rel in ("supabase/migrations/002_mal.sql", "supabase/rollback/002_mal.sql", ip.STUBBAR,
                    "supabase/migrations/001_bas.sql"):
            with self.subTest(rel=rel):
                sokvag = os.path.join(self.rot, rel)
                with open(sokvag, "rb") as fh:
                    orig = fh.read()
                with open(sokvag, "ab") as fh:
                    fh.write(b"\n-- andrad\n")
                with mock.patch.object(ip, "Kluster", side_effect=AssertionError("klustret får inte startas")):
                    self.assertIn(rel, self.indatafel(self.utan_pg(migration="002")))
                with open(sokvag, "wb") as fh:
                    fh.write(orig)
        # Ny ospårad migration i basen, och en borttagen.
        ny = os.path.join(self.rot, "supabase/migrations/001_extra.sql")
        with open(ny, "w", encoding="utf-8") as fh:
            fh.write("select 1;\n")
        self.assertIn("001_extra.sql", self.indatafel(self.utan_pg(migration="002")))
        os.remove(ny)
        os.remove(os.path.join(self.rot, "supabase/migrations/001_bas.sql"))
        self.assertIn("001_bas.sql", self.indatafel(self.utan_pg(migration="002")))

    def test_skriptet_ska_finnas_i_head(self):
        sokvag = os.path.join(self.rot, ip.HARNESS)
        with open(sokvag, "ab") as fh:
            fh.write(b"\n# annan version\n")
        h = committa(self.rot)
        self.assertIn(ip.HARNESS, self.indatafel(self.utan_pg(migration="002", head=h)))

    def test_saknad_postgres_anvandare_ger_kvitto(self):
        with mock.patch.object(ip.os, "geteuid", return_value=0), \
                mock.patch.object(ip.pwd, "getpwnam", side_effect=KeyError("postgres")):
            k = self.utan_pg(migration="002")
        self.assertEqual(k["resultat"], "failed")
        self.assertIs(k["isolerad_provning"], False)
        self.assertIn("provet avbröts", k["skal"])
        self.assertIn("postgres", k["steg"][-1]["detalj"])

    def test_stort_kvitto_kapas(self):
        k = self.utan_pg(migration="002")
        k["schema_diff"] = {"rollback": {"tillkomna": ["TABLE|public|t%04d" % i for i in range(2000)],
                                         "borttagna": [], "andrade": [], "forklarade": [], "oforklarade": 2000}}
        ut = ip.bygg_kvitto(k)
        self.assertLessEqual(len(json.dumps(ut, ensure_ascii=False, separators=(",", ":")).encode()), ip.MAX_KVITTO)
        self.assertEqual(ut["schema_diff"]["rollback"]["oforklarade"], 2000)


class Basordning(unittest.TestCase):
    def test_uppskjutna_stammer_med_selftest_sh(self):
        with open(os.path.join(ROT, "tests/db/selftest.sh"), encoding="utf-8") as fh:
            text = fh.read()
        i_sh = re.findall(r'if \[ "\$\(basename "\$f"\)" = "([0-9]{3}_[a-z0-9_]+\.sql)" \]; then m[0-9]{3}="\$f"; continue; fi',
                          text)
        self.assertEqual(tuple(i_sh), ip.SELFTEST_UPPSKJUTNA)

    def test_ordning_som_selftest(self):
        rot = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, rot)
        os.makedirs(os.path.join(rot, ip.MIGRATIONER))
        filer = {"100_a.sql": "", "101_b.sql": "-- körs efter: 103\n", "103_c.sql": "", "104_d.sql": "-- körs efter: 312\n",
                 "276_granskare_valfri_fore_bygge.sql": "", "279_objektivt_modellval.sql": "", "300_x.sql": "",
                 "310_mal.sql": "", "311_senare.sql": ""}
        for namn, text in filer.items():
            with open(os.path.join(rot, ip.MIGRATIONER, namn), "w", encoding="utf-8") as fh:
                fh.write(text)
        o = [None if f is None else os.path.basename(f) for f in ip.bas_ordning(rot, 310, "310_mal.sql")]
        self.assertEqual(o, ["100_a.sql", "103_c.sql", "101_b.sql", "300_x.sql", None,
                             "276_granskare_valfri_fore_bygge.sql", "279_objektivt_modellval.sql"])
        # 101 kördes efter 103 i drift: basen för 103 har inte 101.
        o = [os.path.basename(f) for f in ip.bas_ordning(rot, 103) if f]
        self.assertEqual(o, ["100_a.sql"])

    def test_repots_bas_for_318(self):
        o = [f for f in ip.bas_ordning(ROT, 318, "318_rapport_loppande.sql") if f]
        self.assertNotIn("supabase/migrations/318_rapport_loppande.sql", o)
        self.assertEqual(len(o), len(set(o)))
        self.assertEqual(o[-1], "supabase/migrations/303_leverantorsborttag_516.sql")


class Jamforelse(unittest.TestCase):
    DUMP = """--
-- Name: t; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.t (
    id integer NOT NULL
);
\\unrestrict abc123

--
-- Name: t t_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.t
    ADD CONSTRAINT t_pkey PRIMARY KEY (id);

--
-- Name: TABLE t; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON TABLE public.t TO service_role;

--
-- Name: g(); Type: FUNCTION; Schema: public; Owner: postgres
--

CREATE FUNCTION public.g() RETURNS integer LANGUAGE sql AS $$ select 1 $$;
"""

    def test_normalisering(self):
        p = ip.schema_poster(self.DUMP)
        self.assertEqual(set(p), {"TABLE|public|t", "CONSTRAINT|public|t t_pkey", "ACL|public|TABLE t",
                                  "FUNCTION|public|g()"})
        self.assertNotIn("unrestrict", p["TABLE|public|t"])
        self.assertEqual(ip.fingeravtryck(p), ip.fingeravtryck(ip.schema_poster(self.DUMP.replace("abc123", "xyz"))))

    def test_markor_forklarar_bara_tillkomna(self):
        efter = ip.schema_poster(self.DUMP)
        fore = {"FUNCTION|public|g()": efter["FUNCTION|public|g()"]}
        d = ip.jamfor(fore, efter)
        self.assertEqual(d["oforklarade"], 3)
        mark = ip.markorer("-- isolerat-prov: kvar tabell public.t\n")
        self.assertEqual(ip.jamfor(fore, efter, mark)["oforklarade"], 0)
        # Ett ändrat objekt förklaras aldrig.
        fore2 = dict(efter, **{"TABLE|public|t": "owner=postgres\nCREATE TABLE public.t (x int);"})
        self.assertEqual(ip.jamfor(fore2, efter, mark)["oforklarade"], 1)
        # Markören måste stå som egen kommentarsrad.
        self.assertEqual(ip.markorer("select 1; -- isolerat-prov: kvar tabell public.t\n"), [])

    SERIAL = """--
-- Name: s; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.s (
    id integer NOT NULL
);

--
-- Name: s_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

CREATE SEQUENCE public.s_id_seq
    AS integer
    START WITH 1;

--
-- Name: s_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: postgres
--

ALTER SEQUENCE public.s_id_seq OWNED BY public.s.id;

--
-- Name: s id; Type: DEFAULT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.s ALTER COLUMN id SET DEFAULT nextval('public.s_id_seq'::regclass);

--
-- Name: SEQUENCE s_id_seq; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON SEQUENCE public.s_id_seq TO service_role;

--
-- Name: annan_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

CREATE SEQUENCE public.annan_seq;
"""

    def test_kvar_tabell_forklarar_sin_sekvens(self):
        efter = ip.schema_poster(self.SERIAL)
        self.assertIn("SEQUENCE|public|s_id_seq", efter)
        self.assertIn("ACL|public|SEQUENCE s_id_seq", efter)
        d = ip.jamfor({}, efter, ip.markorer("-- isolerat-prov: kvar tabell public.s\n"))
        # Tabellens sekvens (och dess ACL) förklaras; en orelaterad sekvens gör det inte.
        self.assertEqual(d["_oforklarade"], ["SEQUENCE|public|annan_seq"])
        self.assertIn("SEQUENCE|public|s_id_seq", d["forklarade"])
        self.assertIn("ACL|public|SEQUENCE s_id_seq", d["forklarade"])
        # Utan markör förklaras ingenting.
        self.assertEqual(ip.jamfor({}, efter)["oforklarade"], len(efter))

    def test_sjalvtestbedomning(self):
        bas = {"zeus_selftest_a": {"md5": "1", "ok": 2, "antal": 2, "fel": None}}
        efter = dict(bas, zeus_selftest_b={"md5": "2", "ok": 3, "antal": 3, "fel": None})
        b = ip.bedom_sjalvtester(bas, efter)
        self.assertTrue(b["ok"])
        self.assertEqual((b["egna"], b["egna_resultat"]), (["zeus_selftest_b"], "3/3"))
        rod = dict(efter, zeus_selftest_a={"md5": "1", "ok": 1, "antal": 2, "fel": None})
        self.assertEqual(ip.bedom_sjalvtester(bas, rod)["regression"], ["zeus_selftest_a"])
        self.assertFalse(ip.bedom_sjalvtester(bas, rod)["ok"])
        self.assertEqual(ip.bedom_sjalvtester(bas, bas)["egna"], [])


@unittest.skipUnless(pg16_finns(), "PG16 saknas (%s)" % ip.PG_BIN)
class RiktigtProvSyntetiskt(unittest.TestCase):
    def kor(self, mal, rb):
        rot = syntetiskt_repo(mal, rb)
        self.addCleanup(shutil.rmtree, rot)
        fore = set(os.listdir("/dev/shm")) if os.path.isdir("/dev/shm") else set()
        k = ip.prova(rot, head(rot), migration="002")
        if os.path.isdir("/dev/shm"):
            self.assertFalse([d for d in set(os.listdir("/dev/shm")) - fore if d.startswith("zeus_isoprov_")],
                             "klustret ska vara raderat")
        return k

    def test_ren_migration_med_rollback(self):
        k = self.kor(MAL, MAL_RB)
        self.assertEqual(k["resultat"], "passed", k)
        self.assertIs(k["rollback"], True)
        self.assertIs(k["isolerad_provning"], True)
        self.assertIs(k["kraver_supabase_gren"], False)
        self.assertEqual(k["ytor"], [])
        self.assertEqual(k["fingeravtryck"]["fore"], k["fingeravtryck"]["efter_rollback"])
        self.assertEqual(k["fingeravtryck"]["efter_migration"], k["fingeravtryck"]["efter_omkorning"])
        steg = {s["namn"]: s for s in k["steg"]}
        self.assertEqual(steg["sjalvtest_efter"]["egna_resultat"], "1/1")

    def test_ofullstandig_rollback_ger_false(self):
        k = self.kor(MAL, "drop function if exists zeus_selftest_dubbla_002();\n")
        self.assertIs(k["rollback"], False)
        self.assertEqual(k["resultat"], "failed")
        self.assertIn("oförklarad schemaskillnad efter rollback", k["skal"])
        self.assertIn("FUNCTION|public|zeus_dubbla(integer)", k["schema_diff"]["rollback"]["tillkomna"])
        # isolerad provning gäller migrationen, inte återställningen
        self.assertIs(k["isolerad_provning"], True)

    def test_markor_forklarar_kvarstaende_objekt(self):
        k = self.kor(MAL, "drop function if exists zeus_selftest_dubbla_002();\n"
                          "-- isolerat-prov: kvar funktion public.zeus_dubbla\n")
        self.assertIs(k["rollback"], True, k)
        self.assertEqual(k["schema_diff"]["rollback"]["forklarade"],
                         ["ACL|public|FUNCTION zeus_dubbla(x integer)", "FUNCTION|public|zeus_dubbla(integer)"])

    def test_rod_sjalvtest_och_trasig_migration(self):
        rod = MAL.replace("= 42", "= 43")
        k = self.kor(rod, MAL_RB)
        self.assertFalse(k["isolerad_provning"] or k["rollback"])
        self.assertIn("självtester röda efter migrationen", k["skal"])
        k = self.kor("create table zeus_bas (id int);\n", MAL_RB)
        self.assertFalse(k["isolerad_provning"] or k["rollback"])
        self.assertIn("migrationen föll", k["skal"])

    def test_kvar_tabell_med_serial_och_identity(self):
        mal = MAL + ("create table if not exists zeus_s (id serial primary key, x int);\n"
                     "create table if not exists zeus_i (id int generated always as identity primary key);\n"
                     "grant all on sequence zeus_s_id_seq to service_role;\n")
        k = self.kor(mal, MAL_RB + "-- isolerat-prov: kvar tabell public.zeus_s\n"
                                   "-- isolerat-prov: kvar tabell public.zeus_i\n")
        self.assertIs(k["rollback"], True, k)
        f = k["schema_diff"]["rollback"]["forklarade"]
        for nyckel in ("SEQUENCE|public|zeus_s_id_seq", "SEQUENCE OWNED BY|public|zeus_s_id_seq",
                       "ACL|public|SEQUENCE zeus_s_id_seq", "SEQUENCE|public|zeus_i_id_seq", "TABLE|public|zeus_s"):
            self.assertIn(nyckel, f)

    def test_supabase_yta_kraver_gren(self):
        mal = MAL + "create table zeus_t (id int);\nalter table zeus_t enable row level security;\n"
        k = self.kor(mal, MAL_RB + "drop table if exists zeus_t;\n")
        self.assertIs(k["rollback"], True, k)
        self.assertIs(k["isolerad_provning"], False)
        self.assertIs(k["kraver_supabase_gren"], True)
        self.assertEqual(k["ytor"], ["rls_policy"])


@unittest.skipUnless(pg16_finns() and not os.environ.get("ZEUS_ISOLERAT_PROV_SNABB"), "PG16 saknas eller snabbläge")
class RiktigtProvRepo(unittest.TestCase):
    def test_318(self):
        head = subprocess.run(["git", "-C", ROT, "rev-parse", "HEAD"], capture_output=True, text=True).stdout.strip()
        if not ip.SHA.match(head):
            self.skipTest("repot saknar git-HEAD")
        k = ip.prova(ROT, head, migration="318")
        steg = {s["namn"]: s for s in k["steg"]}
        self.assertTrue(steg["bas"]["ok"] and steg["migration"]["ok"] and steg["sjalvtest_efter"]["ok"], k)
        self.assertEqual(steg["sjalvtest_efter"]["egna"], ["zeus_selftest_rapport_loppande_318"])
        self.assertTrue(steg["rollback"]["ok"] and steg["omkorning"]["ok"], k)
        # 318 rör RLS och policy: Supabase-gren krävs.
        self.assertIs(k["isolerad_provning"], False)
        self.assertIs(k["kraver_supabase_gren"], True)
        self.assertIn("rls_policy", k["ytor"])
        # Tabellen står kvar efter rollbacken utan markör i rollbackfilen: rollback=false tills den deklareras.
        if not k["migration"]["markorer"]:
            self.assertIs(k["rollback"], False)
        self.assertIn("TABLE|public|zeus_projektanalys_avsnitt", k["schema_diff"]["rollback"]["tillkomna"])


if __name__ == "__main__":
    unittest.main()
