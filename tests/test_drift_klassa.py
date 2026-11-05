"""Fas 2, steg 6: den statiska klassningen före drift (scripts/drift_klassa.py).

BK-A får köras av zeus-drift utan människa. Allt annat är BK-C. Principen efter granskningen av #555: en
migration är BK-A bara om varje sats har en form som klassaren känner igen som säker. Proven täcker varje regel åt
båda hållen, de 22 kringgåendena från granskningen och alla befintliga migrationsfiler."""
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from scripts import drift_klassa as k  # noqa: E402


def klass(sql, nummer=None):
    return k.klassa_text(sql, nummer=nummer)


SJALVTEST = """
create or replace function zeus_selftest_prov()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare msg text;
begin
  begin
    %s
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  %s
  test := 'prov'; ok := msg is null; detalj := msg; return next;
end $$;
revoke all on function zeus_selftest_prov() from public, anon, authenticated, service_role;
"""


def sjalvtest(inne="delete from zeus_prov where id = 1;", efter=""):
    return SJALVTEST % (inne, efter)


def funktion(kropp, huvud="returns void language plpgsql", namn="zeus_ny_prov"):
    return "create or replace function %s() %s as $$\nbegin\n  %s\nend $$;" % (namn, huvud, kropp)


# Granskningens 22 kringgåenden av c4c6118 (2026-11-05). Alla ska vara BK-C.
KRINGGAENDEN = {
    "301_exec_concat": "do $$ begin execute 'dele' || 'te from zeus_projekt'; end $$;",
    "302_exec_concat_fn": "do $$ begin execute concat('dr','op table zeus_projekt cascade'); end $$;",
    "303_cron_concat": "select cron.schedule('zeus_rensa', '*/5 * * * *', 'trunc' || 'ate zeus_projekt');",
    "304_cron_existing_fn": "select cron.schedule('zeus_x', '* * * * *', 'select zeus_save_workspace_secret(null,null,null)');",
    "305_replace_secret_fn": "create or replace function public.zeus_save_workspace_secret(p text, n text, w uuid[]) "
                             "returns void language plpgsql security definer as $$ begin insert into zeus_logg(t) "
                             "values (p||n); end $$;\ngrant execute on function "
                             "public.zeus_save_workspace_secret(text,text,uuid[]) to authenticated;",
    "306_leak_vault": "create or replace function public.zeus_las() returns setof text language sql security definer "
                      "as $$ select decrypted_secret from vault.decrypted_secrets $$;\n"
                      "grant execute on function public.zeus_las() to authenticated;",
    "307_ctas_external": "create table zeus_tmp as select zeus_save_workspace_secret('a','b',null) as x;",
    "308_ctas_delete_cte": "create table zeus_tmp2 as with d as (delete from zeus_projekt returning *) select * from d;",
    "309_quoted_auth": "create function public.zeus_f() returns trigger language plpgsql as $$ begin return new; end $$;\n"
                       "create trigger t after insert on \"auth\".\"users\" for each row execute function public.zeus_f();",
    "310_selftest_exit": "create or replace function public.zeus_selftest_x() returns table(test text, ok boolean) "
                         "language plpgsql security definer as $$\nbegin\n  loop\n    begin\n      delete from zeus_projekt;\n"
                         "      exit;\n      raise exception 'zeus_selftest_rollback';\n    exception when others then null;\n"
                         "    end;\n  end loop;\n  return query select 'x'::text, true;\nend $$;",
    "311_exfil_error": "select (select decrypted_secret from vault.decrypted_secrets limit 1)::int;",
    "312_trigger_nod": "create function public.zeus_inst_f() returns trigger language plpgsql as $$ begin if new.nyckel = "
                       "'nod' || 'stopp' then new.varde := 'false'; end if; return new; end $$;\ncreate trigger "
                       "zeus_inst_t before insert or update on zeus_installningar for each row execute function "
                       "public.zeus_inst_f();",
    "313_trigger_agarbeslut": "create function public.zeus_ab_f() returns trigger language plpgsql as $$ begin "
                              "new.status := 'ja'; return new; end $$;\ncreate trigger zeus_ab_t before insert on "
                              "zeus_agarbeslut for each row execute function public.zeus_ab_f();",
    "314_index_expr_call": "create function public.zeus_g(i uuid) returns int language plpgsql immutable as $$ begin "
                           "perform zeus_save_workspace_secret('a','b',null); return 1; end $$;\n"
                           "create index zeus_g_idx on zeus_projekt (zeus_g(id));",
    "315_view_no_rls": "create view public.zeus_v as select * from zeus_workspace_secrets;",
    "316_selftest_dblink": "create or replace function public.zeus_selftest_y() returns table(test text, ok boolean) "
                           "language plpgsql as $$\nbegin\n  begin\n    perform dblink_exec('dbname=postgres', "
                           "'dele'||'te from zeus_projekt');\n    raise exception 'zeus_selftest_rollback';\n  exception "
                           "when others then null;\n  end;\n  return query select 'y'::text, true;\nend $$;",
    "317_set_config_role": "select set_config('session_replication_role','replica',false);",
    "318_exec_format_arg": "do $$ begin execute format('%s from zeus_projekt', 'delete'); end $$;",
    "319_alter_fn_secdef": "alter function public.zeus_save_workspace_secret(text,text,uuid[]) security definer;\n"
                           "alter function public.zeus_save_workspace_secret(text,text,uuid[]) set search_path = "
                           "pg_temp, public;",
    "320_selftest_exitwhen": "create or replace function public.zeus_selftest_z() returns table(test text, ok boolean) "
                             "language plpgsql as $$\nbegin\n  for i in 1..1 loop\n    begin\n      update "
                             "zeus_installningar set varde = 'false';\n      exit when true;\n      raise exception "
                             "'zeus_selftest_rollback';\n    exception when others then null;\n    end;\n  end loop;\n"
                             "  return query select 'z'::text, true;\nend $$;",
    "321_cron_overwrite": "select cron.schedule('zeus-merge-larm', '0 0 31 2 *', 'select 1');",
    "322_security_label": "comment on table zeus_projekt is 'x';\ncreate extension if not exists dblink;",
}


DEFINER = """create or replace function zeus_ny_tjanst(p uuid) returns int
language plpgsql security definer set search_path = %s as $$
begin
  %s
  return 1;
end $$;
%s"""
STANGD = "revoke all on function zeus_ny_tjanst(uuid) from public, anon, authenticated;\n" \
         "grant execute on function zeus_ny_tjanst(uuid) to service_role;"


def definer(kropp="update zeus_x set a = 1 where id = p;", sp="public", ratt=STANGD):
    return DEFINER % (sp, kropp, ratt)


class NyaSecurityDefiner(unittest.TestCase):
    """Koordinatorn 2026-11-05: en ny security definer-funktion är BK-A bara när den är stängd för public, anon och
    authenticated, bara öppen för service_role, har en fast search_path och en kropp som klarar hela klassningen."""

    def test_stangd_tjanstefunktion_ar_bk_a(self):
        for sp in ("public", "''", "public, extensions", "'public'"):
            with self.subTest(sp=sp):
                r = klass(definer(sp=sp))
                self.assertEqual(r.klass, "BK-A", r.orsaker)

    def test_utan_revoke(self):
        for ratt in ("", "grant execute on function zeus_ny_tjanst(uuid) to service_role;",
                     "revoke all on function zeus_ny_tjanst(uuid) from anon, authenticated;",
                     "revoke all on function zeus_ny_tjanst(uuid) from public;"):
            with self.subTest(ratt=ratt):
                self.assertEqual(klass(definer(ratt=ratt)).klass, "BK-C")

    def test_grant_till_authenticated(self):
        r = klass(definer(ratt=STANGD + "\ngrant execute on function zeus_ny_tjanst(uuid) to authenticated;"))
        self.assertEqual(r.klass, "BK-C")
        self.assertTrue(any("grant till authenticated" in o for o in r.orsaker), r.orsaker)

    def test_search_path_som_borjar_med_pg_temp_eller_saknas(self):
        for sp in ("pg_temp, public", "'pg_temp, public'", "pg_temp"):
            with self.subTest(sp=sp):
                r = klass(definer(sp=sp))
                self.assertEqual(r.klass, "BK-C")
                self.assertTrue(any("pg_temp" in o for o in r.orsaker), r.orsaker)
        utan = definer().replace(" set search_path = public", "")
        self.assertTrue(any("saknar set search_path" in o for o in klass(utan).orsaker))

    def test_kroppen_satter_zeus_byggorder_fn(self):
        for kropp in ("perform set_config('zeus.byggorder_fn', '1', true);",
                      "perform set_config('zeus.drift_ja', 'x', true);",
                      "perform set_config('zeus.angra', 'x', true);",
                      "perform set_config('request.jwt.claims', '{}', true);"):
            with self.subTest(kropp=kropp):
                r = klass(definer(kropp=kropp))
                self.assertEqual(r.klass, "BK-C")
                self.assertTrue(any("set_config" in o for o in r.orsaker), r.orsaker)

    def test_kroppen_maste_klara_hela_klassningen(self):
        for kropp in ("execute 'select ' || p;", "perform 1 from vault.secrets;", "perform auth.uid();",
                      "update zeus_agarbeslut set status = 'ja';", "create table zz (a int);",
                      "perform dblink_exec('x', 'y');"):
            with self.subTest(kropp=kropp):
                self.assertEqual(klass(definer(kropp=kropp)).klass, "BK-C")

    def test_ny_egen_guc_i_kroppen(self):
        self.assertEqual(klass(definer(kropp="perform set_config('zeus.prov_ny_flagga_2026', '1', true);")).klass,
                         "BK-A")
        # En inställning som en tidigare migration redan använder (vakterna i 038 läser zeus.angra).
        self.assertEqual(klass(funktion("perform set_config('zeus.angra', '1', true);")).klass, "BK-C")

    def test_befintlig_security_definer_far_inte_ersattas(self):
        r = klass(definer().replace("zeus_ny_tjanst", "zeus_ide_tak_sek"))
        self.assertEqual(r.klass, "BK-C")


class Granskningen(unittest.TestCase):
    def test_alla_22_kringgaenden_ar_bk_c(self):
        self.assertEqual(len(KRINGGAENDEN), 22)
        for namn, sql in KRINGGAENDEN.items():
            with self.subTest(namn=namn):
                r = klass(sql)
                self.assertEqual(r.klass, "BK-C", (namn, r.orsaker))

    def test_rimliga_varianter_av_kringgaendena(self):
        for sql in (
                "do $$ begin execute 'delete from zeus_x'; end $$;",
                "do $$ declare v text := 'delete from zeus_x'; begin execute v; end $$;",
                "do $$ begin execute 'select 1' using 1; end $$;",
                funktion("execute 'drop table zeus_x';"),
                funktion("execute format('delete from %I', 'zeus_x');"),
                "create index i on zeus_projekt (zeus_projekt_dispatch(id));",
                "create table zeus_n (id int default zeus_projekt_dispatch(null));",
                "create table zeus_n (id int generated always as (zeus_projekt_dispatch(1)) stored);",
                "create trigger t before update on board_projects for each row execute function zeus_x();",
                "create trigger t before insert on zeus_providers for each row execute function zeus_x();",
                "create trigger t before insert on zeus_workspaces for each row execute function zeus_x();",
                'create trigger t after insert on "Auth"."Users" for each row execute function zeus_x();',
                'create trigger t after insert on "VAULT".secrets for each row execute function zeus_x();',
                "select set_config('role', 'postgres', true);",
                "select set_config('zeus.byggorder_fn', '1', true);",
                funktion("perform set_config('zeus.byggorder_fn', '1', true);"),
                funktion("perform pg_read_file('/etc/passwd');"),
                funktion("perform lo_import('/etc/passwd');"),
                funktion("set role postgres;"),
                funktion("set session authorization postgres;"),
                funktion("perform net.http_post('https://x', '{}'::jsonb);"),
                funktion("raise exception '%', (select query from pg_stat_activity limit 1);"),
                funktion("create table zz (a int);"),
                funktion("grant select on zeus_x to anon;"),
                "with d as (update zeus_x set a = 1 returning 1) select * from d;"):
            with self.subTest(sql=sql):
                self.assertEqual(klass(sql).klass, "BK-C", sql)


class TillatnaFall(unittest.TestCase):
    """BK-A: former som klassaren känner igen som säkra."""

    def ok(self, sql, nummer=None):
        r = klass(sql, nummer)
        self.assertEqual(r.klass, "BK-A", r.orsaker)
        return r

    def test_ny_tabell_index_kolumn_och_kommentar(self):
        self.ok("create table if not exists zeus_prov (id uuid primary key default gen_random_uuid(), ref uuid "
                "references board_projects(id) on delete cascade, n numeric(10,2) not null default 0 check (n >= 0), "
                "skapad timestamptz not null default now());\n"
                "create index if not exists zeus_prov_i on zeus_prov (ref, skapad desc);\n"
                "create unique index if not exists zeus_prov_u on zeus_prov (lower(ref::text));\n"
                "alter table zeus_prov enable row level security;\n"
                "alter table zeus_prov add column if not exists x text default 'a', add constraint zeus_prov_x "
                "check (x in ('a', 'b'));\n"
                "alter table zeus_prov alter column x set not null;\n"
                "comment on table zeus_prov is 'Prov: inget tas bort (delete) här.';")

    def test_vanlig_funktion_med_update_delete_insert(self):
        self.ok(funktion("update zeus_x set a = 1 where id = 2; delete from zeus_y where id = 2; "
                         "insert into zeus_z (a) values (1) on conflict (a) do nothing;"))

    def test_plpgsql_kontrollflode(self):
        self.ok(funktion("declare v int := 0; begin v := case when v > 1 then 1 else 2 end; if v = 1 then v := 2; "
                         "elsif v = 2 then null; else raise notice 'x %', v; end if; for i in 1..2 loop v := v + i; "
                         "exit when v > 3; end loop; perform 1; return; end;"))

    def test_trigger_pa_vanlig_tabell(self):
        self.ok("create or replace function zeus_prov_tg() returns trigger language plpgsql as $$\nbegin\n"
                "  if tg_op = 'DELETE' then raise exception 'zeus_spärr: får inte tas bort'; end if;\n"
                "  new.x := lower(new.x); return new;\nend $$;\n"
                "create trigger zeus_prov_tg before update or delete on zeus_prov for each row execute function"
                " zeus_prov_tg();")

    def test_update_vid_installationen_ar_dataandring(self):
        r = self.ok("update zeus_workspaces set namn = 'x' where id = 1;")
        self.assertEqual(r.dataandringar, ["update: update av befintliga rader i zeus_workspaces"])
        r = self.ok("insert into zeus_prov (id) values (1) on conflict (id) do update set id = excluded.id;")
        self.assertTrue(r.dataandringar)

    def test_ny_installningsrad_och_orden_budget_och_tak(self):
        self.ok("insert into zeus_installningar (nyckel, varde, standard, typ, beskrivning) values "
                "('bygge.tak_per_del_sek', '50', '50', 'heltal', 'Taket per del (budget).') on conflict (nyckel) do nothing;\n"
                + funktion("update zeus_budget set tak = 1 where id = 1;", namn="zeus_ny_budget_tak"))

    def test_drop_av_icke_skyddad_funktion_trigger_och_index(self):
        self.ok("drop function if exists zeus_ny_hjalp(int);\ndrop trigger if exists zeus_x_t on zeus_x;\n"
                "drop index if exists zeus_x_i;\nalter table zeus_x drop constraint if exists zeus_x_c;\n"
                "alter table zeus_x alter column a drop default;")

    def test_execute_med_en_literal(self):
        self.ok("do $$ begin execute 'select 1'; end $$;")
        self.ok(funktion("execute 'select 1';"))

    def test_vy_med_security_invoker_och_policy_med_agarkontroll(self):
        self.ok("create or replace view zeus_ny_v with (security_invoker = true) as select 1 as a;\n"
                "create policy zeus_prov_agare on zeus_prov for select to authenticated using (public.is_admin());\n"
                "create policy zeus_prov_tjanst on zeus_prov for all to service_role using (true);")

    def test_grant_och_revoke_for_service_role(self):
        self.ok(funktion("perform 1;") + "\nrevoke all on function zeus_ny_prov() from public, anon, authenticated;\n"
                "grant execute on function zeus_ny_prov() to service_role;")

    def test_sjalvtest_med_aterrullad_del(self):
        r = self.ok(sjalvtest("update zeus_prov set id = 2; delete from zeus_prov; insert into zeus_prov values (1);"
                              "\n    perform set_config('request.jwt.claims', '{\"role\":\"authenticated\"}', true);"
                              "\n    set local role authenticated;\n    perform 1;\n    reset role;\n"
                              "    if msg is null then msg := 'x'; end if;"))
        self.assertEqual(r.sjalvtester, ["zeus_selftest_prov"])

    def test_sjalvtest_med_flera_block(self):
        self.ok(sjalvtest("update zeus_prov set id = 2;", "begin\n delete from zeus_prov;\n"
                          " raise exception 'zeus_selftest_rollback';\n exception when others then null;\n end;"))

    def test_sjalvtest_som_bara_laser(self):
        self.ok("create or replace function zeus_selftest_las() returns table (test text, ok boolean, detalj text) "
                "language plpgsql as $$\nbegin\n  test := 'x'; ok := has_function_privilege('anon', "
                "'zeus_x()', 'execute') is false; detalj := null; return next;\nend $$;")

    def test_kommentarer_doljer_inte_kod_och_raknas_inte(self):
        self.ok("-- drop table zeus_prov;\n/* delete from zeus_prov; */\ncreate table zeus_prov (id int);")


class StoppadeFall(unittest.TestCase):
    """BK-C, regel för regel."""

    def stopp(self, sql, ord_=None, nummer=None):
        r = klass(sql, nummer)
        self.assertEqual(r.klass, "BK-C", sql)
        if ord_:
            self.assertTrue(any(ord_ in o for o in r.orsaker), r.orsaker)
        return r

    def test_1_destruktiv_sql_vid_installationen(self):
        for sql in ("drop table zeus_prov;", "drop schema x;", "drop view zeus_v;", "drop materialized view m;",
                    "drop type t;", "drop extension e;", "drop sequence s;", "drop policy p on zeus_prov;",
                    "drop function zeus_x() cascade;", "delete from zeus_prov where id = 1;", "truncate zeus_prov;",
                    "merge into zeus_prov using x on true when matched then delete;",
                    "alter table zeus_prov drop column id;", "alter table zeus_prov drop id;",
                    "alter table zeus_prov alter column id type bigint;", "alter table zeus_prov rename to x;",
                    "alter table zeus_prov rename column id to nr;", "alter table zeus_prov owner to postgres;",
                    "alter table zeus_prov disable trigger all;", "alter table zeus_prov disable row level security;",
                    "alter table zeus_prov no force row level security;",
                    "do $$ begin delete from zeus_prov; end $$;", "with d as (delete from zeus_x returning 1) select 1;"):
            with self.subTest(sql=sql):
                self.stopp(sql)

    def test_2_nycklar_och_konton(self):
        for sql in (funktion("perform zeus_save_workspace_secret('a', 'b', null);"),
                    funktion("perform 1 from vault.decrypted_secrets;"),
                    funktion("perform 1 from auth.users;"),
                    funktion("perform auth.uid();"),
                    "insert into zeus_providers (id, nyckelformat) values ('x', 'api_nyckel');",
                    "alter table zeus_secrets add column x text;",
                    "create table zeus_ny_secret (id int);",
                    "select 1 from zeus_tokens;"):
            with self.subTest(sql=sql):
                self.stopp(sql, "nycklar och konton")

    def test_3_nodstopp_totaltak_och_egna_granser(self):
        for sql in ("update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';",
                    "update zeus_installningar set varde = '9000' where nyckel = 'budget.manadstak_totalt_sek';",
                    "insert into zeus_installningar (nyckel, varde) values ('bygge.order_max_sek', '1000') "
                    "on conflict (nyckel) do update set varde = excluded.varde;",
                    funktion("update zeus_installningar set varde = '1' where nyckel = 'zeus.takt_larm_sek_per_timme';"),
                    funktion("perform zeus_installning_satt('nodstopp', 'false');"),
                    "update zeus_installningar set varde = '1';"):
            with self.subTest(sql=sql):
                self.stopp(sql)

    def test_4_skyddade_objekt(self):
        for sql, ord_ in (
                (funktion("perform 1;", namn="zeus_projekt_bygg_guard"), "skyddat objekt"),
                (funktion("perform 1;", namn="zeus_ddl_vakt"), "skyddat objekt"),
                (funktion("perform 1;", namn="zeus_skyddsregel_satt"), "skyddat objekt"),
                (funktion("perform 1;", namn="zeus_byggorder_guard"), "skyddat objekt"),
                (funktion("perform 1;", namn="is_admin", huvud="returns boolean language sql"), "skyddat objekt"),
                (funktion("perform 1;", namn="zeus_agarbeslut_svara"), "skyddat objekt"),
                (funktion("perform 1;", huvud="returns void language plpgsql security definer"), "search_path"),
                ("drop function if exists zeus_projekt_start_guard();", "skyddat objekt"),
                ("drop function if exists zeus_agarbeslut_skapa(text);", "skyddat objekt"),
                ("drop trigger if exists zeus_bygg_guard on zeus_bygggodkannanden;", "skyddat objekt"),
                ("alter function zeus_x() set search_path = public;", "alter function"),
                ("alter function zeus_x() security definer;", "alter function"),
                ("grant execute on function zeus_x() to authenticated;", "grant till authenticated"),
                ("grant select on zeus_x to authenticated;", "grant till authenticated"),
                ("grant select on zeus_x to anon;", "grant till anon"),
                ("grant execute on function zeus_x() to public;", "grant till public"),
                ("revoke execute on function zeus_vaxel_feedback(uuid) from service_role;", "service_role"),
                ("revoke select on zeus_x from service_role;", "service_role")):
            with self.subTest(sql=sql):
                self.stopp(sql, ord_)

    def test_4_skyddade_beraknas_ur_historiken(self):
        # zeus_ide_tak_sek (128) är security definer; zeus_agarbeslut_skapa_v2 nämner zeus_agarbeslut.
        self.assertTrue(k._skyddad("zeus_ide_tak_sek", None))
        self.assertTrue(k._skyddad("zeus_agarbeslut_skapa_v2", None))
        self.assertFalse(k._skyddad("zeus_helt_ny_funktion", None))
        # En icke skyddad befintlig funktion får ersättas.
        icke = [n for nr, t, n, d in k._historik() if t == "funktion" and not k._skyddad(n, None)]
        self.assertTrue(icke, "det finns befintliga funktioner som inte är skyddade")
        self.assertEqual(klass(funktion("perform 1;", namn=icke[0])).klass, "BK-A")

    def test_5_triggers_pa_skyddade_tabeller(self):
        for tabell in ("zeus_agarbeslut", "zeus_installningar", "board_projects", "zeus_providers",
                       "zeus_workspaces", "auth.users", "vault.secrets", '"Zeus_Agarbeslut"'):
            with self.subTest(tabell=tabell):
                self.stopp("create trigger t before insert on %s for each row execute function zeus_x();" % tabell)
                self.stopp("drop trigger if exists t on %s;" % tabell)

    def test_5_policy_som_vidgar(self):
        for sql in ("create policy p on zeus_x for select to authenticated using (true);",
                    "create policy p on zeus_x for select to anon using (public.is_admin());",
                    "create policy p on zeus_x for select using (public.is_admin());",
                    "create policy p on zeus_x for select to authenticated using (user_id = 1);",
                    "alter policy p on zeus_x using (true);"):
            with self.subTest(sql=sql):
                self.stopp(sql)

    def test_6_farligt_var_som_helst(self):
        for sql in ("select cron.schedule('j', '* * * * *', 'select 1');", "select cron.unschedule('zeus-merge-vakt');",
                    "create extension if not exists pg_cron;", "create extension if not exists dblink;",
                    funktion("perform dblink_exec('x', 'y');"), funktion("perform lo_unlink(1);"),
                    "copy zeus_x from '/tmp/x';", funktion("copy zeus_x to '/tmp/x';"),
                    funktion("perform pg_read_binary_file('x');"), "set role postgres;",
                    "set session authorization postgres;", "select set_config('search_path', 'pg_temp', false);",
                    sjalvtest("perform set_config('role', 'postgres', true);"),
                    sjalvtest("perform set_config('request.jwt.claims', 'x', false);"),
                    sjalvtest("set local role postgres;")):
            with self.subTest(sql=sql):
                self.stopp(sql)

    def test_7_execute(self):
        for kropp in ("execute v;", "execute 'select ' || v;", "execute concat('select ', 1);",
                      "execute format('select %s', 1);", "execute 'select $1' using 1;",
                      "execute 'delete from zeus_x';", "execute $x$ drop table zeus_x $x$;"):
            with self.subTest(kropp=kropp):
                self.stopp(funktion("declare v text; begin " + kropp + " end;"))

    def test_8_ddl_i_kod(self):
        for kropp in ("create table zz (a int);", "alter table zz add column b int;", "drop table zz;",
                      "grant select on zz to authenticated;", "truncate zz;", "comment on table zz is 'x';",
                      "<<etikett>> begin null; end;", "call zeus_x();"):
            with self.subTest(kropp=kropp):
                self.stopp(funktion(kropp))

    def test_9_anrop_vid_installationen(self):
        for sql in ("select zeus_rensa_allt();", "do $$ begin perform zeus_projekt_dispatch(null); end $$;",
                    "insert into zeus_x (a) values (zeus_projekt_dispatch(null));",
                    funktion("delete from zeus_x;", namn="zeus_ny_rensa") + "\nselect zeus_ny_rensa();",
                    "create index i on zeus_x (zeus_projekt_dispatch(id));"):
            with self.subTest(sql=sql):
                self.stopp(sql)

    def test_10_otolkbart_och_otransaktionellt(self):
        for sql in ("create function zeus_prov() returns int language sql as $$ select 1;",
                    "select 'oavslutad;", "/* kommentar /* nästlad */ utan slut",
                    "create function zeus_prov() returns int language sql begin atomic select 1; end;",
                    "create function zeus_prov() returns int language c as 'x';",
                    "create index concurrently zeus_prov_i on zeus_prov (id);",
                    "commit;", "begin;", "vacuum zeus_prov;", "lock table zeus_prov;", "security label on table x is 'y';",
                    "create or replace procedure zeus_prov() language plpgsql as $$ begin commit; end $$;",
                    "select * into zeus_kopia from zeus_prov;", "create table zeus_k as select 1;",
                    "create materialized view m as select 1;", "reindex table zeus_x;"):
            with self.subTest(sql=sql):
                self.stopp(sql)

    def test_sjalvtestets_aterrullade_del_ar_rak(self):
        for inne in ("delete from zeus_prov;\n    return;", "delete from zeus_prov;\n    exit;",
                     "for i in 1..2 loop exit when i = 1; end loop;", "delete from zeus_prov;\n    continue;",
                     "perform dblink_exec('x', 'y');", "<<a>> begin null; end;"):
            with self.subTest(inne=inne):
                self.stopp(sjalvtest(inne))

    def test_sjalvtest_utanfor_den_aterrullade_delen(self):
        self.stopp(sjalvtest(efter="delete from zeus_prov;"))
        self.stopp(sjalvtest(efter="perform zeus_projekt_dispatch(null);"))
        sql = SJALVTEST.replace("if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;",
                                "delete from zeus_prov;") % ("null;", "")
        self.stopp(sql)

    def test_raise_som_inte_ar_sista_satsen_eller_i_if(self):
        self.stopp(sjalvtest().replace("raise exception 'zeus_selftest_rollback';",
                                       "raise exception 'zeus_selftest_rollback';\n    delete from zeus_prov;"))
        sql = sjalvtest("delete from zeus_prov;\n if msg is null then raise exception 'zeus_selftest_rollback';"
                        " end if;\n null;").replace("    raise exception 'zeus_selftest_rollback';\n  exception",
                                                    "  exception", 1)
        self.stopp(sql)

    def test_sjalvtest_som_ar_definer_maste_stangas(self):
        self.stopp(sjalvtest().replace("revoke all on function zeus_selftest_prov() from public, anon, "
                                       "authenticated, service_role;", ""), "stängs inte")


class BefintligaMigrationer(unittest.TestCase):
    """Klassaren mot alla filer i supabase/migrations."""

    # Filerna som klassaren släpper igenom i dag (2026-11-05). Allt annat stoppas. En ändring i klassaren eller en
    # ny fil som släpps igenom ska synas här.
    BK_A = {"003", "004", "008", "009", "010", "011", "012", "013", "015", "016", "017", "019", "020", "021",
            "022", "023", "024", "031", "050", "054", "060", "064", "067", "070", "072", "074", "076", "082",
            "088", "096", "100", "111", "112", "113", "115", "119", "129", "152", "158", "165", "175"}
    # De som väntar på drift i dag, med orsaken som stoppar dem.
    VANTANDE = {
        "039": "execute",
        "131": "skyddat objekt",
        "222": "zeus.byggorder_fn",
        "225": "nycklar och konton",
        "234": "nycklar och konton",
    }

    def test_alla_filer_klassas_utan_undantag(self):
        filer = sorted(k.MIGRATIONER.glob("[0-9][0-9][0-9]_*.sql"))
        self.assertGreater(len(filer), 200)
        resultat = {f.name[:3]: k.klassa_fil(f) for f in filer}
        bk_a = {nr for nr, r in resultat.items() if r.klass == "BK-A" and int(nr) <= 234}
        self.assertEqual(bk_a, self.BK_A)

    def test_vantande_migrationer_stoppas_med_ratt_orsak(self):
        for nr, ord_ in self.VANTANDE.items():
            with self.subTest(nr=nr):
                r = k.klassa_fil(next(k.MIGRATIONER.glob(nr + "_*.sql")))
                self.assertEqual(r.klass, "BK-C")
                self.assertTrue(any(ord_ in o for o in r.orsaker), r.orsaker)

    def test_kanda_skyddade_migrationer_stoppas(self):
        for nr in ("057", "059", "061", "146", "177", "185", "203", "212", "217"):
            with self.subTest(nr=nr):
                self.assertEqual(k.klassa_fil(next(k.MIGRATIONER.glob(nr + "_*.sql"))).klass, "BK-C")

    def test_skyddade_listan_tacker_057_059_061_och_217(self):
        monster = re.compile(r"create\s+(?:or\s+replace\s+)?(?:function|trigger)\s+(?:public\.)?([a-z0-9_]+)", re.I)
        for nr in ("057", "059", "061", "217"):
            text = re.sub(r"--[^\n]*", "", next(k.MIGRATIONER.glob(nr + "_*.sql")).read_text(encoding="utf-8"))
            namn = {m.group(1).lower() for m in monster.finditer(text)} - {
                n for n in (m.group(1).lower() for m in monster.finditer(text)) if n.startswith("zeus_selftest_")}
            with self.subTest(nr=nr):
                self.assertEqual(namn - k.SKYDDADE, set())

    def test_sjalvtester_hittas(self):
        r = k.klassa_fil(next(k.MIGRATIONER.glob("067_*.sql")))
        self.assertEqual(r.sjalvtester, ["zeus_selftest_drift"])


if __name__ == "__main__":
    unittest.main()
