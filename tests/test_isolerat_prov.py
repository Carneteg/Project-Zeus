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

    def test_dynamisk_sql_nekas(self):
        """Allt utom en enda vanlig literal (eller dollar-kropp) efter EXECUTE är farligt och körs inte."""
        fall = [
            # DO-block
            "do $$ declare v text := 'select 1'; begin execute v; end $$;",
            "do $$ begin execute 'create ' || 'policy p on t using (true)'; end $$;",
            "do $$ begin execute format('grant select on %I to anon', 't'); end $$;",
            "do $$ begin execute 'select pg_read' || '_file(''/x'')'; end $$;",
            "do $$ begin execute 'select ' || quote_ident('x'); end $$;",
            "do $$ begin execute (select string_agg('select 1', ';')); end $$;",
            "do $$ begin execute 'select $1' || 'x' using 1; end $$;",
            "do $$ begin execute $q$select 1$q$ || 'x'; end $$;",
            "do $$ declare c refcursor; begin open c for execute 'select ' || 1; end $$;",
            "do $$ begin return query execute format('select %s', 1); end $$;",
            "do $$ declare j int; begin for j in execute 'select ' || 1 loop null; end loop; end $$;",
            # DO med kroppen i en vanlig sträng
            "do 'begin execute ''select '' || 1; end';",
            "do language plpgsql 'begin execute format(''select 1''); end';",
            # funktionskroppar
            "create function f() returns void language plpgsql as $f$ begin execute 'drop ' || 'table t'; end $f$;",
            "create or replace function f(n text) returns void language plpgsql as $f$ begin execute n; end $f$;",
            "create function f() returns void language plpgsql as 'begin execute ''x'' || ''y''; end';",
            # migrationen direkt, och frågor ur text
            "execute p(1);",
            "select query_to_xml('select 1', true, true, '');",
            "select * from ts_stat('select v from t');",
            # kropp som inte går att lexa: råtexten söks
            "do $x$ begin execute v; raise notice 'trasig; end $x$;",
        ]
        for sql in fall:
            with self.subTest(sql=sql):
                self.assertIn("dynamisk_sql", farligt(sql))
        # En vanlig literal (också med USING) och en dollar-kropp godtas och lexas.
        self.assertEqual(farligt("do $$ begin execute 'select 1 where $1 = 1' using 1; end $$;"), [])
        self.assertEqual(farligt("do $$ begin execute $q$create table t3 (id int)$q$; end $$;"), [])
        self.assertEqual(farligt("do $$ declare j int; begin for j in execute $q$select 1$q$ loop null; end loop; "
                                 "end $$;"), [])
        # Kod i en vanlig sträng räknas som kod.
        self.assertIn("rls_policy", ytor("do 'begin create policy p on t using (true); end';"))
        self.assertTrue(farligt("create function f() returns text language sql as 'select pg_read_file(''/x'')';"))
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

    def test_farligt_i_alla_exekveringskontexter(self):
        """Codex P1-1 (#834, 6899764619): COPY PROGRAM, COPY fil och LOAD nekas var de än står."""
        fall = {
            # Codex repro: första satsen i ett DO-block
            "do $$ begin copy (select 1) to program 'true'; end $$;": "copy_program",
            "do $$ begin load 'x'; end $$;": "load",
            # DECLARE-sektion, IF, LOOP, CASE, EXCEPTION
            "do $$ declare v int := 1; begin copy t from '/etc/passwd'; end $$;": "copy_fil",
            "do $$ declare v int; begin if true then copy t to program 'x'; end if; end $$;": "copy_program",
            "do $$ begin for i in 1..2 loop load 'x'; end loop; end $$;": "load",
            "do $$ begin case when true then copy t to '/tmp/x'; else null; end case; end $$;": "copy_fil",
            "do $$ begin perform 1; exception when others then copy t to program 'x'; end $$;": "copy_program",
            "do $$ <<l>> begin copy t to program 'x'; end l $$;": "copy_program",
            # funktions- och procedurkroppar, också nästlade i DO, och CALL/PERFORM-vägar
            "create function f() returns void language plpgsql as $f$ begin copy t to program 'x'; end $f$;":
                "copy_program",
            "create procedure p() language plpgsql as $p$ begin load 'x'; end $p$; call p();": "load",
            "do $$ begin create function g() returns void language plpgsql as $g$ begin copy t to program 'x'; "
            "end $g$; perform g(); end $$;": "copy_program",
            "create function f() returns void language plpgsql as 'begin copy t to program ''x''; end';":
                "copy_program",
            "do $$ begin perform lo_import('/x'); end $$;": "ord:lo_import",
            "do $$ begin perform 1; alter system set fsync = off; end $$;": "alter_system",
            "do $$ begin create extension plpython3u; end $$;": "extension",
            "do $$ begin create function h() returns int language plperlu as 'x'; end $$;": "sprak",
        }
        for sql, kat in fall.items():
            with self.subTest(sql=sql):
                self.assertIn(kat, farligt(sql))
        # COPY till stdout med en sträng i en delfråga är inte en fil.
        self.assertEqual(farligt("copy (select 1 from t where a = 'x') to stdout;"), [])

    def test_nastlad_dynamisk_sql(self):
        """Codex P1-2: kodsträngar klassas rekursivt; djupgränsen nekar."""
        repro = ("do $$ begin execute 'do $i$ begin execute ''copy (select 1) to program '' || "
                 "quote_literal(''true''); end $i$'; end $$;")
        self.assertIn("dynamisk_sql", farligt(repro))
        nastlad_auth = "do $$ begin execute 'do $i$ begin execute ''select auth.uid()''; end $i$'; end $$;"
        self.assertIn("auth", ytor(nastlad_auth))
        self.assertEqual(farligt(nastlad_auth), [])
        nastlad_copy = "do $$ begin execute 'do $i$ begin copy t to program ''x''; end $i$'; end $$;"
        self.assertIn("copy_program", farligt(nastlad_copy))
        # Kropp i en vanlig sträng inne i en EXECUTE-literal.
        self.assertIn("copy_program", farligt("do $$ begin execute 'do ''begin copy t to program ''''x''''; end'' "
                                              "language plpgsql'; end $$;"))
        # Tre nivåer kodsträngar: gränsen nås och nekas.
        djup = ("do $$ begin execute 'do $a$ begin execute ''do $b$ begin execute ''''select 1''''; "
                "end $b$''; end $a$'; end $$;")
        self.assertIn("nastling", farligt(djup))

    def test_fortsattningsliteraler(self):
        """Codex P1 (#834, 6908801426): PG slår ihop strängliteraler med radbrytning emellan; hela värdet klassas."""
        cp = "copy (select 1) to program ''true''; end" + "'"
        fall = {
            # Codex repro: DO och CREATE FUNCTION
            "do 'begin '\n'" + cp + ";": "copy_program",
            "create function public.p() returns void language plpgsql as 'begin '\n'" + cp + ";\nselect public.p();":
                "copy_program",
            "create procedure public.q() language plpgsql as 'begin '\n'" + cp + ";": "copy_program",
            # kommentarsrader och blanka rader mellan delarna, CR-radbrytning
            "do 'begin '   \n-- kommentar\n\n   -- till\n'" + cp + ";": "copy_program",
            "do 'begin '\r'" + cp + ";": "copy_program",
            # E-sträng som fortsätter (backslash nekas), och en fortsättning i en EXECUTE-literal
            "do E'begin '\n'" + cp + ";": "copy_program",
            "do E'begin \\n'\n'perform 1; end';": "escape_strang",
            "do $$ begin execute 'copy (select 1) '\n'to program ''true'' '; end $$;": "copy_program",
            # inte PG:s fortsättningsregel: blockkommentar, samma rad, kommentar före radbrytningen -> nekas
            "do 'begin ' /* c */ '" + cp + ";": "fortsattning",
            "do 'begin ' '" + cp + ";": "fortsattning",
            "do 'begin ' -- c\n'" + cp + ";": "fortsattning",
            "select 'a' 'b';": "fortsattning",
        }
        for sql, kat in fall.items():
            with self.subTest(sql=sql):
                self.assertIn(kat, farligt(sql))
        # Supabase-ytor i en fortsättning finns kvar.
        self.assertIn("auth", ytor("do 'begin '\n'perform auth.uid(); end';"))
        self.assertIn("rls_policy", ytor("do 'begin '\n-- x\n'create policy p on t using (true); end';"))
        # Det effektiva värdet är en token.
        self.assertEqual(ip.lexa("select 'a'\n  -- k\n'b''c';"), [("ord", "select"), ("str", "ab'c"), ("tecken", ";")])
        self.assertEqual(farligt("select 'a'\n'b';"), [])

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
        self.assertNotIn("detalj", k["steg"][0])
        self.assertEqual(k["felkoder"], [k["steg"][0]["kod"]])
        return k["steg"][0]["kod"]

    def avvikande(self, h=None):
        """Detaljen (aldrig i kvittot) från git_verifiera för det syntetiska repot."""
        filer = [(f, os.path.join(self.rot, f)) for f in ("supabase/migrations/002_mal.sql",
                 "supabase/rollback/002_mal.sql", ip.STUBBAR, "supabase/migrations/001_bas.sql")]
        with self.assertRaises(ip.ProvFel) as fel:
            ip.git_verifiera(self.rot, h or head(self.rot), filer + [(ip.HARNESS, os.path.abspath(ip.__file__))])
        return fel.exception.detalj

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
        self.assertEqual("git_fel", self.indatafel(self.utan_pg(migration="002", head=HEAD)))
        # En äldre commit som finns i repot men inte är HEAD.
        forsta = head(self.rot)
        committa(self.rot)
        self.assertEqual("git_fel", self.indatafel(self.utan_pg(migration="002", head=forsta)))

    def test_inte_git_repo_ger_false(self):
        rot = syntetiskt_repo(MAL, MAL_RB, checka_in=False)
        self.addCleanup(shutil.rmtree, rot)
        with mock.patch.object(ip, "Kluster", side_effect=AssertionError("klustret får inte startas")):
            k = ip.prova(rot, HEAD, migration="002")
        self.assertEqual("git_fel", self.indatafel(k))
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
                    self.assertEqual("git_fel", self.indatafel(self.utan_pg(migration="002")))
                self.assertIn(rel, self.avvikande())
                with open(sokvag, "wb") as fh:
                    fh.write(orig)
        # Ny ospårad migration i basen, och en borttagen.
        ny = os.path.join(self.rot, "supabase/migrations/001_extra.sql")
        with open(ny, "w", encoding="utf-8") as fh:
            fh.write("select 1;\n")
        self.assertEqual("git_fel", self.indatafel(self.utan_pg(migration="002")))
        os.remove(ny)
        os.remove(os.path.join(self.rot, "supabase/migrations/001_bas.sql"))
        self.assertEqual("git_fel", self.indatafel(self.utan_pg(migration="002")))

    def test_skriptet_ska_finnas_i_head(self):
        sokvag = os.path.join(self.rot, ip.HARNESS)
        with open(sokvag, "ab") as fh:
            fh.write(b"\n# annan version\n")
        h = committa(self.rot)
        self.assertEqual("git_fel", self.indatafel(self.utan_pg(migration="002", head=h)))
        self.assertIn(ip.HARNESS, self.avvikande(h))

    def test_saknad_postgres_anvandare_ger_kvitto(self):
        with mock.patch.object(ip.os, "geteuid", return_value=0), \
                mock.patch.object(ip.pwd, "getpwnam", side_effect=KeyError("postgres")):
            k = self.utan_pg(migration="002")
        self.assertEqual(k["resultat"], "failed")
        self.assertIs(k["isolerad_provning"], False)
        self.assertIn("provet avbröts", k["skal"])
        self.assertEqual(k["steg"][-1]["kod"], "kluster_fel")
        self.assertIn("kluster_fel", k["felkoder"])

    def test_dynamisk_sql_ger_false_utan_kluster(self):
        cp = "copy (select 1) to program ''true''; end" + "'" + ";\n"
        for mal, rb in ((MAL + "do 'begin '\n'" + cp, MAL_RB),
                        (MAL + "create function public.review834_probe() returns void language plpgsql as 'begin '\n'"
                         + cp + "select public.review834_probe();\n", MAL_RB),
(MAL + "do $$ begin copy (select 1) to program 'true'; end $$;\n", MAL_RB),
                        (MAL + "do $$ begin execute 'do $i$ begin execute ''copy (select 1) to program '' || "
                               "quote_literal(''true''); end $i$'; end $$;\n", MAL_RB),
                        (MAL, MAL_RB + "do $$ begin load 'x'; end $$;\n"),
(MAL + "do $$ begin execute 'select ' || '1'; end $$;\n", MAL_RB),
                        (MAL, MAL_RB + "do $$ begin execute format('drop table %I', 'zeus_bas'); end $$;\n")):
            rot = syntetiskt_repo(mal, rb)
            self.addCleanup(shutil.rmtree, rot)
            with mock.patch.object(ip, "Kluster", side_effect=AssertionError("klustret får inte startas")):
                k = ip.prova(rot, head(rot), migration="002")
            self.assertEqual((k["resultat"], k["isolerad_provning"], k["rollback"]), ("failed", False, False))
            self.assertEqual(len(k["felkoder"]), 1)
            self.assertIn(k["felkoder"][0], ("farlig_sql:dynamisk_sql", "farlig_sql:copy_program", "farlig_sql:load"))
            self.assertEqual([s["namn"] for s in k["steg"]], ["indata"])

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

    def test_359_provas_efter_363_och_tidigare_drift(self):
        migration = "supabase/migrations/359_byggplan_jsonblock.sql"
        self.assertNotIn(migration, ip.bas_ordning(ROT, 363))
        self.assertNotIn(migration, ip.bas_ordning(ROT, 366))
        bas = ip.bas_ordning(ROT, 359)
        self.assertNotIn(migration, bas)
        self.assertIn("supabase/migrations/363_kritisk_planering.sql", bas)
        self.assertEqual(bas[-1], "supabase/migrations/366_avsikt_tolka_punkt.sql")
        self.assertEqual(ip.bas_ordning(ROT, 367)[-1], migration)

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

    def test_citat_bevaras_i_schemaposter(self):
        """Codex P1-3: rader inne i strängar och dollar-kroppar normaliseras aldrig bort."""
        dump = ("--\n-- Name: f(); Type: FUNCTION; Schema: public; Owner: postgres\n--\n\n"
                "CREATE FUNCTION public.f() RETURNS text\n    LANGUAGE sql\n    AS $$ select '\n-- original\n\n"
                "--\n-- Name: x; Type: TABLE; Schema: public; Owner: postgres\n--\n' $$;\n\n"
                "--\n-- Name: g(); Type: FUNCTION; Schema: public; Owner: postgres\n--\n\n"
                "CREATE FUNCTION public.g() RETURNS text\n    LANGUAGE sql\n    AS $_$select E'a\\'\n\nb'$_$;\n")
        p = ip.schema_poster(dump)
        # En rubrik inne i en kropp skapar ingen post.
        self.assertEqual(set(p), {"FUNCTION|public|f()", "FUNCTION|public|g()"})
        self.assertIn("\n-- original\n\n--\n-- Name: x", p["FUNCTION|public|f()"])
        for gammal, ny in (("-- original", "-- changed"), ("original\n\n", "original\n"), ("\nb'", "\n\nb'"),
                           ("select '\n", "select ' \n")):
            with self.subTest(gammal=gammal):
                self.assertNotEqual(ip.schema_poster(dump.replace(gammal, ny, 1)), p)
        # pg_dumps egna kommentarer och tomrader utanför citat räknas inte.
        self.assertEqual(ip.schema_poster(dump.replace("--\n-- Name: g()", "\n\n-- extra\n--\n-- Name: g()")), p)

    def test_sjalvtestbedomning(self):
        bas = {"zeus_selftest_a": {"md5": "1", "ok": 2, "antal": 2, "fel": None}}
        efter = dict(bas, zeus_selftest_b={"md5": "2", "ok": 3, "antal": 3, "fel": None})
        b = ip.bedom_sjalvtester(bas, efter, {"zeus_selftest_b"})
        self.assertTrue(b["ok"])
        self.assertEqual((b["egna"], b["egna_resultat"]), (["zeus_selftest_b"], "3/3"))
        # Ett namn som inte står i källtexten (t.ex. skapat dynamiskt) skrivs bara som hash.
        self.assertRegex(ip.bedom_sjalvtester(bas, efter)["egna"][0], r"^okant:[0-9a-f]{12}$")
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
        self.assertEqual({s["namn"]: s for s in k["steg"]}["bas"]["roll"], ip.PR_ROLL)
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
        self.assertIn(ip.nyckel_hash("FUNCTION|public|zeus_dubbla(integer)"), k["schema_diff"]["rollback"]["tillkomna"])
        self.assertIn("schema_diff:rollback", k["felkoder"])
        # isolerad provning gäller migrationen, inte återställningen
        self.assertIs(k["isolerad_provning"], True)

    def test_markor_forklarar_kvarstaende_objekt(self):
        k = self.kor(MAL, "drop function if exists zeus_selftest_dubbla_002();\n"
                          "-- isolerat-prov: kvar funktion public.zeus_dubbla\n")
        self.assertIs(k["rollback"], True, k)
        self.assertEqual(k["schema_diff"]["rollback"]["forklarade"],
                         sorted(ip.nyckel_hash(n) for n in ("ACL|public|FUNCTION zeus_dubbla(x integer)",
                                                           "FUNCTION|public|zeus_dubbla(integer)")))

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
            self.assertIn(ip.nyckel_hash(nyckel), f)

    def test_feltext_hamnar_aldrig_i_kvittot(self):
        """PG:s feltexter, felande satsers meddelanden och identifierare ur SQL:en står aldrig i kvittot."""
        markor = "HEMLIGMARKOR7731"
        fall = [
            # migrationen faller med ett eget meddelande
            (MAL + "do $$ begin raise exception '%s'; end $$;\n" % markor, MAL_RB, "sql_fel_migration"),
            # rollbacken faller
            (MAL, MAL_RB + "do $$ begin raise exception '%s'; end $$;\n" % markor, "sql_fel_rollback"),
            # ett eget självtest kastar
            (MAL + SELFTEST % ("kastar_002", "select 'k'::text, (select false from (select 1/0) x), '%s'::text" % markor)
             + "create or replace function zeus_selftest_kastar2_002() returns table (test text, ok boolean, detalj text)"
             " language plpgsql as $f$ begin raise exception '%s'; end $f$;\n" % markor,
             MAL_RB, "selftest_rod:zeus_selftest_kastar2_002"),
            # en tabell med markören i namnet står kvar efter rollbacken
            (MAL + "create table if not exists zeus_%s (id int);\n" % markor.lower(), MAL_RB, "schema_diff:rollback"),
        ]
        for mal, rb, kod in fall:
            with self.subTest(kod=kod):
                k = self.kor(mal, rb)
                text = json.dumps(k, ensure_ascii=False)
                self.assertNotIn(markor.lower(), text.lower())
                self.assertIn(kod, k["felkoder"])
                self.assertEqual(k["resultat"], "failed")
                for s in k["steg"]:
                    self.assertFalse({"fel", "detalj", "meddelande"} & set(s), s)

    def test_andrad_kropptext_efter_rollback_ger_false(self):
        """Codex P1-3, hela kedjan: en rollback som ändrar en basfunktions text (en '--'-rad, en tomrad) ger
        rollback=false med en oförklarad ändring."""
        bas = ("create table zeus_bas (id int primary key);\n"
               "create function zeus_txt() returns text language sql as $f$ select '\n-- original\n\nslut' $f$;\n")
        for andring in ("-- changed", "-- original\n"):
            with self.subTest(andring=andring):
                rb = MAL_RB + ("create or replace function zeus_txt() returns text language sql as "
                               "$f$ select '\n%s\n\nslut' $f$;\n" % andring)
                rot = syntetiskt_repo(MAL, rb, bas_sql=bas)
                self.addCleanup(shutil.rmtree, rot)
                k = ip.prova(rot, head(rot), migration="002")
                self.assertIs(k["rollback"], False, k)
                self.assertEqual(k["resultat"], "failed")
                d = k["schema_diff"]["rollback"]
                self.assertEqual(d["oforklarade"], 1)
                self.assertEqual(d["andrade"], [ip.nyckel_hash("FUNCTION|public|zeus_txt()")])
                self.assertIn("schema_diff:rollback", k["felkoder"])

    def test_provrollen_stoppar_aven_utan_klassning(self):
        """Försvar på djupet: med klassningen bortkopplad körs PR-SQL ändå utan superuser och faller."""
        fall = [
            "do $$ begin copy (select 1) to program 'true'; end $$;",
            "select pg_read_file('/etc/hostname');",
            "reset role;\ncopy (select 1) to program 'true';",
            "set session authorization zeus_prov_superuser;",
            "alter role postgres superuser;",
            "set role zeus_prov_superuser;",
            "grant pg_execute_server_program to postgres;",
            "select lo_import('/etc/hostname');",
        ]
        for extra in fall:
            with self.subTest(sql=extra):
                with mock.patch.object(ip, "klassa", return_value=([], [])):
                    k = self.kor(MAL + extra + "\n", MAL_RB)
                self.assertEqual(k["resultat"], "failed", k)
                self.assertIs(k["isolerad_provning"], False)
                self.assertIn("sql_fel_migration", k["felkoder"])
                self.assertIn("kraver_superuser", k["felkoder"])
                self.assertEqual({s["namn"]: s for s in k["steg"]}["bas"]["roll"], ip.PR_ROLL)

    def test_supabase_yta_kraver_gren(self):
        mal = MAL + "create table zeus_t (id int);\nalter table zeus_t enable row level security;\n"
        k = self.kor(mal, MAL_RB + "drop table if exists zeus_t;\n")
        self.assertIs(k["rollback"], True, k)
        self.assertIs(k["isolerad_provning"], False)
        self.assertIs(k["kraver_supabase_gren"], True)
        self.assertEqual(k["ytor"], ["rls_policy"])


class RiktigtProvRepo(unittest.TestCase):
    def test_314_och_318_nekas_dynamisk_sql(self):
        """318:s rollback och 314 bygger SQL dynamiskt: nekas före klustret; beviset kräver en Supabase-gren."""
        head = subprocess.run(["git", "-C", ROT, "rev-parse", "HEAD"], capture_output=True, text=True).stdout.strip()
        if not ip.SHA.match(head):
            self.skipTest("repot saknar git-HEAD")
        for nr in ("314", "318"):
            with self.subTest(nr=nr):
                with mock.patch.object(ip, "Kluster", side_effect=AssertionError("klustret får inte startas")):
                    k = ip.prova(ROT, head, migration=nr)
                if not k["steg"][0]["ok"] and k["steg"][0].get("kod") == "git_fel":
                    self.skipTest("arbetskopian skiljer sig från HEAD")
                self.assertIn("farlig_sql:dynamisk_sql", k["felkoder"])
                self.assertEqual((k["resultat"], k["isolerad_provning"], k["rollback"]), ("failed", False, False))


if __name__ == "__main__":
    unittest.main()
