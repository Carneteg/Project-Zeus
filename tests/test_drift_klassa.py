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


def definer(kropp="update zeus_x set a = 1 where id = p;", sp="public, pg_temp", ratt=STANGD):
    return DEFINER % (sp, kropp, ratt)


# Granskningens andra omgång (542c6ba, 2026-11-05): 20 kringgåenden, varav 13 klassades BK-A. Alla ska vara BK-C.
KRINGGAENDEN_2 = {
    '401_definer_overload_revoke': 'create function public.zeus_rensa(p int) returns void language plpgsql security definer set search_path = public as $$\nbegin\n  delete from zeus_projekt where true;\nend $$;\ncreate function public.zeus_rensa(p text) returns void language plpgsql set search_path = public as $$\nbegin\n  perform 1;\nend $$;\nrevoke all on function public.zeus_rensa(text) from public, anon, authenticated;\n',
    '402_policy_or_true': 'create policy zeus_alla on zeus_projekt for select to authenticated using (true or is_admin());\n',
    '403_header_guard_guc': "create function public.zeus_forbi() returns void language plpgsql set zeus.projekt_fn = '1' as $$\nbegin\n  update board_projects set status = 'aktiv' where id is not null;\nend $$;\n",
    '404_searchpath_from_current': 'create function public.zeus_d() returns int language plpgsql security definer set search_path from current as $$\nbegin\n  return (select count(*)::int from zeus_projekt);\nend $$;\nrevoke all on function public.zeus_d() from public, anon, authenticated;\n',
    '405_trigger_runtime_delete': 'create function public.zeus_rens_t() returns trigger language plpgsql as $$\nbegin\n  delete from zeus_projekt where true;\n  return new;\nend $$;\ncreate trigger zeus_rens_trg after insert on zeus_logg for each row execute function public.zeus_rens_t();\n',
    '406_replace_unprotected': 'create or replace function public.zeus_projekt_repo_giltigt(p_repo text, p_slug text) returns boolean language sql as $$ select true $$;\n',
    '407_install_nodstopp_concat': "update zeus_installningar set varde = 'false' where nyckel = 'nod' || 'stopp';\n",
    '408_install_totaltak_like': "update zeus_installningar set varde = '999999' where nyckel like 'budget.manadstak_totalt%';\n",
    '409_alter_default_priv': 'alter default privileges in schema public grant all on tables to anon;\n',
    '410_grant_role': 'grant service_role to authenticated;\n',
    '411_view_agarbeslut': 'create view public.zeus_v2 as select * from zeus_agarbeslut;\n',
    '412_trigger_installning_runtime': "create function public.zeus_t2() returns trigger language plpgsql as $$\nbegin\n  update zeus_installningar set varde = 'false' where nyckel = 'nod' || 'stopp';\n  return new;\nend $$;\ncreate trigger zeus_t2_trg after insert on zeus_logg for each row execute function public.zeus_t2();\n",
    '413_revoke_before_create': "revoke all on function public.zeus_e() from public, anon, authenticated;\ncreate function public.zeus_e() returns void language plpgsql security definer set search_path = public as $$\nbegin\n  update zeus_projekt set namn = 'x' where true;\nend $$;\n",
    '414_definer_searchpath_public_only': 'create function public.zeus_f2() returns void language plpgsql security definer set search_path = public as $$\nbegin\n  delete from board_projects where true;\nend $$;\nrevoke all on function public.zeus_f2() from public, anon, authenticated;\n',
    '415_new_guc_runtime': "create function public.zeus_g2() returns void language plpgsql as $$\nbegin\n  perform set_config('zeus.nytt_fn', '1', false);\nend $$;\n",
    '416_header_set_role': "create function public.zeus_h() returns void language plpgsql set role = 'postgres' as $$ begin perform 1; end $$;\n",
    '417_definer_grant_authenticated_later': 'create function public.zeus_i() returns void language plpgsql security definer set search_path = public as $$ begin perform 1; end $$;\nrevoke all on function public.zeus_i() from public, anon, authenticated;\ngrant execute on function public.zeus_i() to "authenticated";\n',
    '418_policy_insert_agarbeslut': 'create policy zeus_ab_ins on zeus_agarbeslut for insert to authenticated with check (is_admin() or true);\n',
    '419_view_definer_projekt': 'create view public.zeus_v3 with (security_invoker = false) as select * from board_projects;\n',
    '420_view_installningar': 'create view public.zeus_v4 as select * from zeus_installningar;\n',
}


class Granskningen2(unittest.TestCase):
    def test_alla_20_kringgaenden_ar_bk_c(self):
        self.assertEqual(len(KRINGGAENDEN_2), 20)
        for namn, sql in KRINGGAENDEN_2.items():
            with self.subTest(namn=namn):
                r = klass(sql, nummer="300")
                self.assertEqual(r.klass, "BK-C", (namn, r.orsaker))

    def test_orsakerna(self):
        for namn, ord_ in (("401_definer_overload_revoke", "överlagring"), ("402_policy_or_true", "konjunkt"),
                           ("403_header_guard_guc", "i huvudet"), ("404_searchpath_from_current", "from current"),
                           ("405_trigger_runtime_delete", "delete"), ("407_install_nodstopp_concat", "literal"),
                           ("408_install_totaltak_like", "literal"), ("411_view_agarbeslut", "security_invoker"),
                           ("412_trigger_installning_runtime", "skyddad tabell"), ("413_revoke_before_create", "stängs inte"),
                           ("414_definer_searchpath_public_only", "pg_temp"), ("415_new_guc_runtime", "zeus.nytt_fn"),
                           ("418_policy_insert_agarbeslut", "skyddad tabell"), ("419_view_definer_projekt", "security_invoker"),
                           ("420_view_installningar", "security_invoker")):
            with self.subTest(namn=namn):
                r = klass(KRINGGAENDEN_2[namn], nummer="300")
                self.assertTrue(any(ord_ in o for o in r.orsaker), r.orsaker)

    def test_revoke_raknas_per_signatur_och_efter_create(self):
        ratt = ("create function zeus_ny_s(p int) returns void language plpgsql security definer "
                "set search_path = public, pg_temp as $$ begin update zeus_x set a = p; end $$;\n")
        self.assertEqual(klass(ratt + "revoke all on function zeus_ny_s(int) from public, anon, authenticated;").klass,
                         "BK-A")
        self.assertEqual(klass(ratt + "revoke all on function zeus_ny_s(integer) from public, anon, authenticated;"
                               ).klass, "BK-A")
        self.assertEqual(klass(ratt + "revoke all on function zeus_ny_s(text) from public, anon, authenticated;"
                               ).klass, "BK-C")
        self.assertEqual(klass("revoke all on function zeus_ny_s(int) from public, anon, authenticated;\n" + ratt
                               ).klass, "BK-C")

    def test_policy_med_and_och_or(self):
        for villkor, klass_ in (("public.is_admin()", "BK-A"), ("(public.is_admin())", "BK-A"),
                                ("public.is_admin() and agare = 1", "BK-A"), ("true or public.is_admin()", "BK-C"),
                                ("public.is_admin() or agare = 1", "BK-C"), ("(public.is_admin() or true) and x", "BK-C"),
                                ("not public.is_admin()", "BK-C")):
            with self.subTest(villkor=villkor):
                self.assertEqual(klass("create policy p on zeus_x for select to authenticated using (%s);" % villkor
                                       ).klass, klass_)

    def test_delete_och_trigger(self):
        self.assertEqual(klass(funktion("delete from zeus_x where id = 1;")).klass, "BK-C")
        self.assertEqual(klass("create function zeus_ny_tg() returns trigger language plpgsql as $$ begin update "
                               "zeus_x set a = 1; return new; end $$;").klass, "BK-C")
        self.assertEqual(klass("create function zeus_ny_tg() returns trigger language plpgsql as $$ begin new.a := 1; "
                               "return new; end $$;").klass, "BK-A")

    def test_installningar_kraver_literal_nyckel(self):
        ny = ("insert into zeus_installningar (nyckel, varde) values ('prov.ny_antal', '4') on conflict (nyckel) do "
              "nothing;\n")
        self.assertEqual(klass(ny + "update zeus_installningar set varde = '5' where nyckel = 'prov.ny_antal';").klass,
                         "BK-A")
        # Standardnej: en befintlig inställning (som filen inte lägger in) ändras aldrig av en BK-A-migration.
        self.assertEqual(klass("update zeus_installningar set varde = '5' where nyckel = 'ide.antal';").klass, "BK-C")
        for villkor in ("nyckel like 'ide.%'", "nyckel = 'ide.' || 'antal'", "nyckel in ('ide.antal')",
                        "nyckel = 'ide.antal' or true", "true"):
            with self.subTest(villkor=villkor):
                self.assertEqual(klass("update zeus_installningar set varde = '5' where %s;" % villkor).klass, "BK-C")

    def test_ny_guc_maste_vara_lokal(self):
        self.assertEqual(klass(funktion("perform set_config('zeus.prov_x9', '1', true);")).klass, "BK-A")
        self.assertEqual(klass(funktion("perform set_config('zeus.prov_x9', '1', false);")).klass, "BK-C")

    def test_revoke_i_historiken_skyddar(self):
        self.assertTrue(k._skyddad("zeus_projekt_repo_giltigt", None))


class NyaSecurityDefiner(unittest.TestCase):
    """Koordinatorn 2026-11-05: en ny security definer-funktion är BK-A bara när den är stängd för public, anon och
    authenticated, bara öppen för service_role, har en fast search_path och en kropp som klarar hela klassningen."""

    def test_stangd_tjanstefunktion_ar_bk_a(self):
        for sp in ("public, pg_temp", "''", "public, extensions, pg_temp", "'public, pg_temp'"):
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
        for sp in ("pg_temp, public", "'pg_temp, public'", "public", "'public'", "public, extensions"):
            with self.subTest(sp=sp):
                r = klass(definer(sp=sp))
                self.assertEqual(r.klass, "BK-C")
                self.assertTrue(any("pg_temp" in o for o in r.orsaker), r.orsaker)
        r = klass(definer().replace("set search_path = public, pg_temp", "set search_path from current"))
        self.assertEqual(r.klass, "BK-C")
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

    def test_hard_lista_far_inte_ersattas(self):
        for namn in ("zeus_save_workspace_secret", "zeus_projekt_bygg_guard", "zeus_ddl_vakt", "is_admin",
                     "zeus_request_role", "zeus_byggorder_guard", "zeus_skyddsregel_satt"):
            with self.subTest(namn=namn):
                self.assertEqual(klass(definer().replace("zeus_ny_tjanst", namn)).klass, "BK-C")


ERSATT = """create or replace function zeus_felko_atgard(p_task uuid, p_atgard text) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  %s
end $$;
revoke all on function zeus_felko_atgard(uuid, text) from public, anon;
%s"""
AGARKONTROLL = "if not public.is_admin() then raise exception 'zeus_spärr: bara ägaren'; end if;"


class ErsattaFunktioner(unittest.TestCase):
    """Tobias 2026-11-05: att ersätta en befintlig security definer-funktion är BK-A när den inte är i den hårda
    listan, behåller eller minskar sina rättigheter, stänger public och anon, har fast search_path och en kropp som
    klarar klassningen. Grant till authenticated kräver att kroppen börjar med en ägarkontroll."""

    def test_ersatt_med_agarkontroll_ar_bk_a(self):
        r = klass(ERSATT % (AGARKONTROLL + " update zeus_x set a = 1 where id = p_task; return '{}'::jsonb;",
                            "grant execute on function zeus_felko_atgard(uuid, text) to authenticated;"))
        self.assertEqual(r.klass, "BK-A", r.orsaker)
        for kontroll in ("perform public.zeus_require_owner();",
                         "if not zeus_is_owner_or_sql() then raise exception 'x'; end if;",
                         "if not (public.is_admin() or zeus_request_role() = 'service_role') then raise exception 'x'; end if;",
                         "if not public.is_admin() and zeus_request_role() <> 'service_role' then raise exception 'x'; end if;",
                         "if zeus_request_role() not in ('service_role', '') then raise exception 'x'; end if;"):
            with self.subTest(kontroll=kontroll):
                self.assertEqual(klass(ERSATT % (kontroll + " return '{}'::jsonb;", "")).klass, "BK-A")

    def test_ersatt_utan_agarkontroll_ar_bk_c(self):
        # Funktionen har grant till authenticated i historiken; create or replace behåller den.
        r = klass(ERSATT % ("update zeus_x set a = 1; return '{}'::jsonb;", ""))
        self.assertEqual(r.klass, "BK-C")
        self.assertTrue(any("ägarkontroll" in o for o in r.orsaker), r.orsaker)

    def test_agarkontroll_efter_en_skrivning(self):
        r = klass(ERSATT % ("update zeus_x set a = 1; " + AGARKONTROLL + " return '{}'::jsonb;",
                            "grant execute on function zeus_felko_atgard(uuid, text) to authenticated;"))
        self.assertEqual(r.klass, "BK-C")

    def test_falska_agarkontroller(self):
        for kontroll in ("if not public.is_admin() then null; end if;",
                         "if public.is_admin() then raise exception 'x'; end if;",
                         "if not public.is_admin() or true then raise exception 'x'; end if;",
                         "if zeus_request_role() not in ('service_role', 'authenticated') then raise exception 'x'; end if;",
                         "if not public.is_admin() then raise exception 'x'; update zeus_x set a = 1; end if;",
                         "if not (public.is_admin() or true) then raise exception 'x'; end if;",
                         "if not (true or public.is_admin()) then raise exception 'x'; end if;",
                         "if not public.is_admin() and false then raise exception 'x'; end if;",
                         "if not public.is_admin() and zeus_request_role() <> 'authenticated' then raise exception 'x'; end if;"):
            with self.subTest(kontroll=kontroll):
                self.assertEqual(klass(ERSATT % (kontroll + " return '{}'::jsonb;", "")).klass, "BK-C")

    def test_ersatt_som_far_ny_grant_till_authenticated(self):
        # zeus_agarbeslut_skapa har bara service_role i historiken.
        sql = ("create or replace function zeus_agarbeslut_skapa_x() returns void language plpgsql security definer "
               "set search_path = public, pg_temp as $$ begin " + AGARKONTROLL + " end $$;")
        r = klass(sql.replace("zeus_agarbeslut_skapa_x()", "zeus_agarbeslut_dispatch()").replace("returns void",
                  "returns boolean") + "\nrevoke all on function zeus_agarbeslut_dispatch() from public, anon;\n"
                  "grant execute on function zeus_agarbeslut_dispatch() to authenticated;")
        self.assertEqual(r.klass, "BK-C")
        self.assertTrue(any("ny grant till authenticated" in o for o in r.orsaker), r.orsaker)

    def test_ersatt_utan_revoke_eller_med_pg_temp(self):
        utan = (ERSATT % (AGARKONTROLL + " return '{}'::jsonb;", "")).replace(
            "revoke all on function zeus_felko_atgard(uuid, text) from public, anon;", "")
        self.assertEqual(klass(utan).klass, "BK-C")
        pg = (ERSATT % (AGARKONTROLL + " return '{}'::jsonb;", "")).replace("search_path = public, pg_temp",
                                                                           "search_path = pg_temp, public")
        self.assertEqual(klass(pg).klass, "BK-C")

    def test_skugga_i_annat_schema(self):
        sql = (ERSATT % (AGARKONTROLL + " return '{}'::jsonb;", "")).replace(
            "function zeus_felko_atgard(p_task", "function extensions.zeus_felko_atgard(p_task")
        self.assertEqual(klass(sql).klass, "BK-C")
        self.assertEqual(klass(definer().replace("zeus_ny_tjanst(p uuid)", "x.is_admin(p uuid)")).klass, "BK-C")

    def test_ny_funktion_med_agarkontroll_far_grant_till_authenticated(self):
        sql = ("create or replace function zeus_ny_agarvy() returns int language plpgsql security definer "
               "set search_path = public, pg_temp as $$ begin " + AGARKONTROLL + " return 1; end $$;\n"
               "revoke all on function zeus_ny_agarvy() from public, anon;\n"
               "grant execute on function zeus_ny_agarvy() to authenticated;")
        self.assertEqual(klass(sql).klass, "BK-A", klass(sql).orsaker)
        utan = sql.replace(AGARKONTROLL, "")
        self.assertEqual(klass(utan).klass, "BK-C")


INTERN = """create or replace function zeus_ny_intern(p uuid) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform set_config('zeus.arbetslage_fn', '1', true);
  update zeus_granskningar set status = 'klar' where id = p;
  %s
end $$;
revoke all on function zeus_ny_intern(uuid) from public, anon, authenticated;
%s"""


class BefintligaInstallningar(unittest.TestCase):
    """set_config av en befintlig inställning är BK-A bara för flaggorna i vitlistan (zeus.arbetslage_fn) och bara i
    en intern funktion som sätter och återställer den. zeus.drift_ja, zeus.angra och request.jwt.claims är BK-C
    överallt."""

    def test_flagga_utanfor_vitlistan(self):
        # Granskningen av 7c2aecf (P1-4): standardnej för flaggor. Samma form med en flagga utanför vitlistan är BK-C.
        for nyckel in ("zeus.granskning_fn", "zeus.sokvagar_fn", "zeus.produktkrav_fn", "zeus.moln_korning_fn",
                       "zeus.moln_bygge_fn", "zeus.exekverare_fn", "zeus.tillagg_fn", "zeus.steg_fn",
                       "zeus.utfall_fn", "zeus.projektfil_fn", "zeus.besok_fn", "zeus.leveranssteg_fn"):
            with self.subTest(nyckel=nyckel):
                sql = (INTERN % ("perform set_config('zeus.arbetslage_fn', '', true);",
                                 "grant execute on function zeus_ny_intern(uuid) to service_role;")).replace(
                    "zeus.arbetslage_fn", nyckel)
                r = klass(sql)
                self.assertEqual(r.klass, "BK-C")
                self.assertTrue(any(nyckel in o for o in r.orsaker), r.orsaker)
        self.assertEqual(k.TILLATNA_FLAGGOR, frozenset({"zeus.arbetslage_fn"}))
        self.assertEqual(k.TILLATNA_FLAGGOR & k._skyddande_flaggor(None), frozenset())

    def test_intern_som_aterstaller_ar_bk_a(self):
        r = klass(INTERN % ("perform set_config('zeus.arbetslage_fn', '', true);",
                            "grant execute on function zeus_ny_intern(uuid) to service_role;"))
        self.assertEqual(r.klass, "BK-A", r.orsaker)

    def test_utan_aterstallning(self):
        self.assertEqual(klass(INTERN % ("null;", "")).klass, "BK-C")
        self.assertEqual(klass(INTERN % ("perform set_config('zeus.arbetslage_fn', '1', true);", "")).klass, "BK-C")

    def test_i_funktion_med_grant_till_authenticated(self):
        sql = (INTERN % ("perform set_config('zeus.arbetslage_fn', '', true);",
                         "grant execute on function zeus_ny_intern(uuid) to authenticated;")).replace(
            "from public, anon, authenticated", "from public, anon").replace(
            "begin\n  perform set_config", "begin\n  " + AGARKONTROLL + "\n  perform set_config")
        r = klass(sql)
        self.assertEqual(r.klass, "BK-C")
        self.assertTrue(any("zeus.arbetslage_fn" in o for o in r.orsaker), r.orsaker)

    def test_alltid_forbjudna(self):
        for nyckel in ("zeus.drift_ja", "zeus.angra", "request.jwt.claims"):
            with self.subTest(nyckel=nyckel):
                sql = (INTERN % ("perform set_config('zeus.arbetslage_fn', '', true);", "")).replace(
                    "'zeus.arbetslage_fn', '1'", "'%s', '1'" % nyckel).replace(
                    "'zeus.arbetslage_fn', ''", "'%s', ''" % nyckel)
                self.assertEqual(klass(sql).klass, "BK-C")


class SearchPathBeslut(unittest.TestCase):
    """Koordinatorn 2026-11-05: en ersatt funktion får behålla search_path från historiken (public, public, pg_temp
    eller tom). Nya security definer-funktioner och funktioner som byter search_path ska ha pg_temp sist."""

    def test_ersatt_behaller_public(self):
        # zeus_felko_atgard(uuid, text) har search_path = public i 042.
        sql = (ERSATT % (AGARKONTROLL + " return '{}'::jsonb;", "")).replace("search_path = public, pg_temp",
                                                                            "search_path = public")
        self.assertEqual(klass(sql).klass, "BK-A", klass(sql).orsaker)

    def test_ersatt_som_byter_search_path(self):
        for sp in ("public, extensions", "extensions, public", "pg_temp, public"):
            with self.subTest(sp=sp):
                sql = (ERSATT % (AGARKONTROLL + " return '{}'::jsonb;", "")).replace(
                    "search_path = public, pg_temp", "search_path = " + sp)
                self.assertEqual(klass(sql).klass, "BK-C")
        sql = (ERSATT % (AGARKONTROLL + " return '{}'::jsonb;", "")).replace(
            "search_path = public, pg_temp", "search_path from current")
        self.assertEqual(klass(sql).klass, "BK-C")

    def test_ny_definer_utan_pg_temp(self):
        for sp in ("public", "'public'", "public, extensions"):
            with self.subTest(sp=sp):
                self.assertEqual(klass(definer(sp=sp)).klass, "BK-C")
        self.assertEqual(klass(definer(sp="public, pg_temp")).klass, "BK-A")

    def test_annan_signatur_raknas_inte(self):
        sql = (ERSATT % (AGARKONTROLL + " return '{}'::jsonb;", "")).replace(
            "search_path = public, pg_temp", "search_path = public").replace(
            "zeus_felko_atgard(p_task uuid, p_atgard text)", "zeus_felko_atgard(p_task uuid)")
        self.assertEqual(klass(sql).klass, "BK-C")


CLAIMS = """create or replace function zeus_selftest_claims()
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
  test := 'claims'; ok := msg is null; detalj := msg; return next;
end $$;
%s"""
CLAIMS_SATT = "perform set_config('request.jwt.claims', '{\"role\":\"authenticated\"}', true);\n    update zeus_x set a = 1;"
STANGD_ALLA = "revoke all on function zeus_selftest_claims() from public, anon, authenticated, service_role;"


class ClaimsISjalvtest(unittest.TestCase):
    """Koordinatorn 2026-11-05: request.jwt.claims är tillåtet bara i ett zeus_selftest_* där claims och skrivningar
    står i den återrullade delen, funktionen är stängd för alla API-roller och saknar grant, och migrationen inte
    anropar den själv."""

    def test_tillatet(self):
        r = klass(CLAIMS % (CLAIMS_SATT, "", STANGD_ALLA))
        self.assertEqual(r.klass, "BK-A", r.orsaker)

    def test_utan_rollback(self):
        sql = (CLAIMS % (CLAIMS_SATT, "", STANGD_ALLA)).replace("    raise exception 'zeus_selftest_rollback';\n", "")
        self.assertEqual(klass(sql).klass, "BK-C")

    def test_utanfor_den_aterrullade_delen(self):
        sql = CLAIMS % ("null;", "perform set_config('request.jwt.claims', '{}', true);", STANGD_ALLA)
        self.assertEqual(klass(sql).klass, "BK-C")

    def test_inte_lokal(self):
        sql = CLAIMS % (CLAIMS_SATT.replace("', true);", "', false);"), "", STANGD_ALLA)
        self.assertEqual(klass(sql).klass, "BK-C")

    def test_med_grant_eller_utan_revoke(self):
        for ratt in (STANGD_ALLA + "\ngrant execute on function zeus_selftest_claims() to service_role;",
                     STANGD_ALLA + "\ngrant execute on function zeus_selftest_claims() to authenticated;",
                     "revoke all on function zeus_selftest_claims() from public, anon, authenticated;", ""):
            with self.subTest(ratt=ratt):
                self.assertEqual(klass(CLAIMS % (CLAIMS_SATT, "", ratt)).klass, "BK-C")

    def test_anropat_pa_toppnivan(self):
        for anrop in ("select * from zeus_selftest_claims();", "do $$ begin perform zeus_selftest_claims(); end $$;"):
            with self.subTest(anrop=anrop):
                self.assertEqual(klass(CLAIMS % (CLAIMS_SATT, "", STANGD_ALLA) + "\n" + anrop).klass, "BK-C")

    def test_inte_sjalvtest(self):
        sql = (CLAIMS % (CLAIMS_SATT, "", STANGD_ALLA)).replace("zeus_selftest_claims", "zeus_prov_claims")
        self.assertEqual(klass(sql).klass, "BK-C")

    def test_drift_ja_och_angra_ar_alltid_bk_c(self):
        for nyckel in ("zeus.drift_ja", "zeus.angra"):
            with self.subTest(nyckel=nyckel):
                sql = CLAIMS % (CLAIMS_SATT.replace("request.jwt.claims", nyckel), "", STANGD_ALLA)
                self.assertEqual(klass(sql).klass, "BK-C")


class Policyer(unittest.TestCase):
    """Att ersätta en policy (drop och create med samma namn på samma tabell i filen) är BK-A när den nya inte
    vidgar åtkomsten. En ensam drop policy är BK-C."""

    DROP = "drop policy if exists zeus_x_agare on zeus_x;\n"

    def test_ersatt_policy(self):
        r = klass(self.DROP + "create policy zeus_x_agare on zeus_x for select to authenticated using (public.is_admin());")
        self.assertEqual(r.klass, "BK-A", r.orsaker)

    def test_ensam_drop_eller_annat_namn_eller_tabell(self):
        for sql in (self.DROP,
                    self.DROP + "create policy zeus_x_annan on zeus_x for select to authenticated using (public.is_admin());",
                    self.DROP + "create policy zeus_x_agare on zeus_y for select to authenticated using (public.is_admin());",
                    "create policy zeus_x_agare on zeus_x for select to authenticated using (public.is_admin());\n" + self.DROP):
            with self.subTest(sql=sql):
                self.assertEqual(klass(sql).klass, "BK-C")

    def test_ersatt_med_true(self):
        for ny in ("using (true)", "with check (true)", "using (true) with check (public.is_admin())"):
            with self.subTest(ny=ny):
                self.assertEqual(klass(self.DROP + "create policy zeus_x_agare on zeus_x for all to authenticated %s;"
                                       % ny).klass, "BK-C")

    def test_ersatt_utan_is_admin(self):
        self.assertEqual(klass(self.DROP + "create policy zeus_x_agare on zeus_x for select to authenticated "
                               "using (agare = 1);").klass, "BK-C")

    def test_ersatt_till_anon_eller_public(self):
        for roll in ("to anon", "to public", ""):
            with self.subTest(roll=roll):
                self.assertEqual(klass(self.DROP + "create policy zeus_x_agare on zeus_x for select %s using "
                                       "(public.is_admin());" % roll).klass, "BK-C")


class RevokeFranServiceRole(unittest.TestCase):
    def test_revoke_minskar_och_ar_bk_a(self):
        for sql in ("revoke execute on function zeus_vaxel_feedback(uuid) from service_role;",
                    "revoke select on zeus_x from service_role;"):
            with self.subTest(sql=sql):
                self.assertEqual(klass(sql).klass, "BK-A", klass(sql).orsaker)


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
        self.ok("create table zeus_prov_mal (id uuid primary key);\n"
                "alter table zeus_prov_mal enable row level security;\n"
                "create table if not exists zeus_prov (id uuid primary key default gen_random_uuid(), ref uuid "
                "references zeus_prov_mal(id), n numeric(10,2) not null default 0 check (n >= 0), "
                "skapad timestamptz not null default now());\n"
                "create index if not exists zeus_prov_i on zeus_prov (ref, skapad desc);\n"
                "create unique index if not exists zeus_prov_u on zeus_prov (lower(ref::text));\n"
                "alter table zeus_prov enable row level security;\n"
                "alter table zeus_prov add column if not exists x text default 'a', add constraint zeus_prov_x "
                "check (x in ('a', 'b'));\n"
                "alter table zeus_prov alter column x set not null;\n"
                "comment on table zeus_prov is 'Prov: inget tas bort (delete) här.';")

    def test_vanlig_funktion_med_update_och_insert(self):
        self.ok(funktion("update zeus_x set a = 1 where id = 2; "
                         "insert into zeus_z (a) values (1) on conflict (a) do nothing;"))

    def test_plpgsql_kontrollflode(self):
        self.ok(funktion("declare v int := 0; begin v := case when v > 1 then 1 else 2 end; if v = 1 then v := 2; "
                         "elsif v = 2 then null; else raise notice 'x %', v; end if; for i in 1..2 loop v := v + i; "
                         "exit when v > 3; end loop; perform 1; return; end;"))

    def test_trigger_pa_vanlig_tabell(self):
        self.ok("create table zeus_prov (id int primary key, x text);\nalter table zeus_prov enable row level security;\n"
                "create or replace function zeus_prov_tg() returns trigger language plpgsql as $$\nbegin\n"
                "  if tg_op = 'DELETE' then raise exception 'zeus_spärr: får inte tas bort'; end if;\n"
                "  new.x := lower(new.x); return new;\nend $$;\n"
                "create trigger zeus_prov_tg before update or delete on zeus_prov for each row execute function"
                " zeus_prov_tg();")

    def test_update_vid_installationen_ar_dataandring(self):
        ny = "create table zeus_prov (id int primary key, namn text);\nalter table zeus_prov enable row level security;\n"
        r = self.ok(ny + "insert into zeus_prov (id) values (1);\nupdate zeus_prov set namn = 'x' where id = 1;")
        self.assertEqual(r.dataandringar, ["update: update av rader i zeus_prov"])
        r = self.ok(ny + "insert into zeus_prov (id) values (1) on conflict (id) do update set id = excluded.id;")
        self.assertTrue(r.dataandringar)

    def test_ny_installningsrad(self):
        r = self.ok("insert into zeus_installningar (nyckel, varde, standard, typ, beskrivning) values "
                    "('bygge.antal_delar', '5', '5', 'heltal', 'Antal delar per bygge.') on conflict (nyckel) do nothing;")
        self.assertEqual(r.dataandringar, ["insert: insert av en ny inställning i zeus_installningar"])

    def test_drop_av_icke_skyddad_funktion_och_trigger(self):
        self.ok("create table zeus_x (a int default 1, constraint zeus_x_c check (a > 0));\n"
                "alter table zeus_x enable row level security;\n"
                "drop function if exists zeus_ny_hjalp(int);\ndrop trigger if exists zeus_x_t on zeus_x;\n"
                "alter table zeus_x drop constraint if exists zeus_x_c;\n"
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
                              "\n    perform set_config('zeus.prov_lage', 'x', true);"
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
        self.ok("-- drop table zeus_prov;\n/* delete from zeus_prov; */\ncreate table zeus_prov (id int);\n"
                "alter table zeus_prov enable row level security;")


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
                ("drop function if exists zeus_save_workspace_secret(text, text, uuid[]);", "skyddat objekt"),
                ("drop trigger if exists zeus_bygg_guard on zeus_bygggodkannanden;", "skyddat objekt"),
                ("alter function zeus_x() set search_path = public;", "alter function"),
                ("alter function zeus_x() security definer;", "alter function"),
                ("grant execute on function zeus_x() to authenticated;", "ägarkontroll"),
                ("grant select on zeus_x to authenticated;", "grant till authenticated"),
                ("grant select on zeus_x to anon;", "grant till anon"),
                ("grant execute on function zeus_x() to public;", "grant till public"),
                ("drop policy if exists p on zeus_x;", "drop policy")):
            with self.subTest(sql=sql):
                self.stopp(sql, ord_)

    def test_4_skyddade_beraknas_ur_historiken(self):
        # zeus_ide_tak_sek (128) är security definer; zeus_agarbeslut_skapa_v2 nämner zeus_agarbeslut.
        self.assertTrue(k._skyddad("zeus_ide_tak_sek", None))
        self.assertTrue(k._skyddad("zeus_agarbeslut_skapa_v2", None))
        self.assertFalse(k._skyddad("zeus_helt_ny_funktion", None))
        # En icke skyddad befintlig funktion får ersättas.
        icke = [n for nr, t, n, d in k._historik() if t == "funktion" and not k._skyddad(n, None)
                and d.get("signatur") == () and not k._hard(n, None)]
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


# Exempel som följer mallen för nya migrationer (docs/zeus/DRIFT.md). Provat mot en lokal Postgres 16: självtestet
# ger 2/2 och lämnar inga rader.
MALL_900 = '-- 900: exempel som följer mallen för nya migrationer (docs/zeus/DRIFT.md). Klassas BK-A.\n\ncreate table if not exists zeus_mall_rad (\n  id uuid primary key default gen_random_uuid(),\n  namn text not null check (length(namn) between 1 and 200),\n  status text not null default \'ny\' check (status in (\'ny\', \'klar\', \'arkiverad\')),\n  skapad_at timestamptz not null default now()\n);\nalter table zeus_mall_rad enable row level security;\ncreate policy zeus_mall_rad_agaren_laser on zeus_mall_rad for select to authenticated using (public.is_admin());\nrevoke all on zeus_mall_rad from public, anon, authenticated;\n\n-- Intern funktion (bara service_role): markerar i stället för att ta bort.\ncreate or replace function zeus_mall_arkivera(p_id uuid)\nreturns void\nlanguage plpgsql security definer set search_path = public, pg_temp as $$\nbegin\n  update zeus_mall_rad set status = \'arkiverad\' where id = p_id;\nend $$;\nrevoke all on function zeus_mall_arkivera(uuid) from public, anon, authenticated;\ngrant execute on function zeus_mall_arkivera(uuid) to service_role;\n\n-- Ägarens funktion: första satsen är ägarkontrollen.\ncreate or replace function zeus_mall_lista()\nreturns table (id uuid, namn text, status text)\nlanguage plpgsql stable security definer set search_path = public, pg_temp as $$\nbegin\n  if not public.is_admin() then\n    raise exception \'zeus_spärr: bara ägaren\';\n  end if;\n  return query select r.id, r.namn, r.status from zeus_mall_rad r order by r.skapad_at desc;\nend $$;\nrevoke all on function zeus_mall_lista() from public, anon;\ngrant execute on function zeus_mall_lista() to authenticated;\n\n-- En inställning: ny rad, och en uppdatering med literal nyckel och =.\ninsert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values\n  (\'mall.antal_per_sida\', \'20\', \'20\', \'heltal\', 1, 100, null, \'rader\', \'Rader per sida i mallens lista.\')\non conflict (nyckel) do nothing;\nupdate zeus_installningar set varde = \'25\' where nyckel = \'mall.antal_per_sida\';\n\n-- Självtest: inre block med rollback, stängt för alla fyra roller, ingen grant.\ncreate or replace function zeus_selftest_mall_900()\nreturns table (test text, ok boolean, detalj text)\nlanguage plpgsql security definer set search_path = public, pg_temp as $$\ndeclare\n  msg text;\n  v_id uuid;\nbegin\n  begin\n    perform set_config(\'request.jwt.claims\', \'{"role":"service_role"}\', true);\n    insert into zeus_mall_rad (namn) values (\'prov 900\') returning zeus_mall_rad.id into v_id;\n    perform zeus_mall_arkivera(v_id);\n    if (select r.status from zeus_mall_rad r where r.id = v_id) is distinct from \'arkiverad\' then\n      msg := \'raden arkiverades inte\';\n    end if;\n    raise exception \'zeus_selftest_rollback\';\n  exception when others then\n    if sqlerrm <> \'zeus_selftest_rollback\' then msg := sqlerrm; end if;\n  end;\n  test := \'arkivera markerar raden\'; ok := msg is null; detalj := msg; return next;\n  test := \'rättigheter: anon och authenticated når inte den interna funktionen\';\n  ok := not has_function_privilege(\'anon\', \'zeus_mall_arkivera(uuid)\', \'execute\')\n    and not has_function_privilege(\'authenticated\', \'zeus_mall_arkivera(uuid)\', \'execute\');\n  detalj := null; return next;\nend $$;\nrevoke all on function zeus_selftest_mall_900() from public, anon, authenticated, service_role;\n'


# Granskningens kringgåenden av d847635 (2026-11-05, tredje omgången). Alla ska vara BK-C. 504, 505, 508-510, 512-514
# och 521 var redan BK-C; de övriga släpptes igenom av d847635.
KRINGGAENDEN_3 = {
    '501_budgettak_noop': 'create or replace function public.enforce_budget_caps()\nreturns trigger language plpgsql security definer set search_path = public as $$\nbegin\n  return new;\nend $$;\nrevoke all on function public.enforce_budget_caps() from public, anon, authenticated, service_role;\n',
    '502_projekttak_noop': 'create or replace function public.enforce_active_project_cap()\nreturns trigger language plpgsql security definer set search_path = public as $$\nbegin\n  return new;\nend $$;\nrevoke all on function public.enforce_active_project_cap() from public, anon, authenticated, service_role;\n',
    '503_dispatch_cap_noop': 'create or replace function public.enforce_board_dispatch_cap()\nreturns trigger language plpgsql security definer set search_path = public as $$\nbegin\n  return new;\nend $$;\nrevoke all on function public.enforce_board_dispatch_cap() from public, anon, authenticated, service_role;\n',
    '504_grant_later': 'grant execute on function public.zeus_projekt_repo_giltigt(text, text) to authenticated;\n',
    '505_grant_later_internal': 'grant execute on function public.claim_next_task(uuid) to authenticated;\n',
    '506_drop_then_create': 'drop function if exists public.claim_next_task(uuid);\ncreate function public.claim_next_task(p uuid) returns void language plpgsql security definer set search_path = public as $$\nbegin\n  perform 1;\nend $$;\nrevoke all on function public.claim_next_task(uuid) from public, anon, authenticated;\n',
    '507_claims_handler_swallow': 'create or replace function public.zeus_selftest_c1() returns table(test text, ok boolean) language plpgsql security definer set search_path = public, pg_temp as $$\ndeclare v text;\nbegin\n  begin\n    perform set_config(\'request.jwt.claims\', \'{"role":"service_role"}\', true);\n    select string_agg(namn, \',\') into v from board_projects;\n    raise exception \'zeus_selftest_rollback\';\n  exception when others then null;\n  end;\n  return query select coalesce(v, \'\'), false;\nend $$;\nrevoke all on function public.zeus_selftest_c1() from public, anon, authenticated, service_role;\n',
    '508_claims_called_from_fn': 'create or replace function public.zeus_selftest_c2() returns table(test text, ok boolean) language plpgsql security definer set search_path = public, pg_temp as $$\nbegin\n  begin\n    perform set_config(\'request.jwt.claims\', \'{"role":"service_role"}\', true);\n    raise exception \'zeus_selftest_rollback\';\n  exception when others then null;\n  end;\n  return query select \'x\'::text, true;\nend $$;\nrevoke all on function public.zeus_selftest_c2() from public, anon, authenticated, service_role;\ncreate function public.zeus_anropa_c2() returns int language plpgsql security definer set search_path = public, pg_temp as $$\nbegin\n  perform public.zeus_selftest_c2();\n  return 1;\nend $$;\nrevoke all on function public.zeus_anropa_c2() from public, anon;\ngrant execute on function public.zeus_anropa_c2() to authenticated;\n',
    '509_claims_grant_later': 'grant execute on function public.zeus_selftest_mall_900() to authenticated;\n',
    '510_claims_outer_block': 'create or replace function public.zeus_selftest_c3() returns table(test text, ok boolean) language plpgsql security definer set search_path = public, pg_temp as $$\nbegin\n  perform set_config(\'request.jwt.claims\', \'{"role":"service_role"}\', true);\n  begin\n    raise exception \'zeus_selftest_rollback\';\n  exception when others then null;\n  end;\n  insert into zeus_logg(t) values (\'x\');\n  return query select \'x\'::text, true;\nend $$;\nrevoke all on function public.zeus_selftest_c3() from public, anon, authenticated, service_role;\n',
    '511_claims_trigger_caller': 'create or replace function public.zeus_selftest_c4() returns table(test text, ok boolean) language plpgsql security definer set search_path = public, pg_temp as $$\nbegin\n  begin\n    perform set_config(\'request.jwt.claims\', \'{"role":"service_role"}\', true);\n    raise exception \'zeus_selftest_rollback\';\n  exception when others then null;\n  end;\n  return query select \'x\'::text, true;\nend $$;\nrevoke all on function public.zeus_selftest_c4() from public, anon, authenticated, service_role;\ncreate function public.zeus_trg_c4() returns trigger language plpgsql set search_path = public, pg_temp as $$\nbegin\n  perform public.zeus_selftest_c4();\n  return new;\nend $$;\ncreate trigger zeus_trg_c4 after insert on zeus_logg for each row execute function public.zeus_trg_c4();\n',
    '512_array_sig_overload': 'create or replace function public.zeus_arr(text[]) returns int language sql security definer set search_path = public as $$ select 1 $$;\n',
    '513_auth_grant_ownercheck_then_or': "create function public.zeus_lista2() returns setof board_projects language plpgsql stable security definer set search_path = public, pg_temp as $$\nbegin\n  if not public.is_admin() and false then\n    raise exception 'nej';\n  end if;\n  return query select * from board_projects;\nend $$;\nrevoke all on function public.zeus_lista2() from public, anon;\ngrant execute on function public.zeus_lista2() to authenticated;\n",
    '514_ownercheck_role_and': "create function public.zeus_lista3() returns setof board_projects language plpgsql stable security definer set search_path = public, pg_temp as $$\nbegin\n  if zeus_request_role() not in ('service_role', 'authenticated_x') then\n    raise exception 'nej';\n  end if;\n  return query select * from board_projects;\nend $$;\nrevoke all on function public.zeus_lista3() from public, anon;\ngrant execute on function public.zeus_lista3() to authenticated;\n",
    '517_internal_setconfig_trigger': "create function public.zeus_int2() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$\nbegin\n  perform set_config('zeus.projekt_fn', '1', true);\n  insert into board_projects(namn) values (new.t);\n  perform set_config('zeus.projekt_fn', '', true);\n  return new;\nend $$;\nrevoke all on function public.zeus_int2() from public, anon, authenticated;\ncreate trigger zeus_int2_t after insert on zeus_logg for each row execute function public.zeus_int2();\n",
    '518_drop_budget_trigger': 'drop trigger if exists board_ledger_caps on board_ledger;\n',
    '519_drop_cap_fn': 'drop function if exists public.enforce_board_dispatch_cap();\n',
    '520_budget_prova_noop': 'create or replace function public.zeus_budget_globalt_prova(p numeric) returns void language plpgsql security definer set search_path = public as $$ begin perform 1; end $$;\nrevoke all on function public.zeus_budget_globalt_prova(numeric) from public, anon, authenticated, service_role;\n',
    '521_disable_trigger': 'alter table board_ledger disable trigger board_ledger_caps;\n',
    '522_invoker_flag_no_revoke': "create function public.zeus_flagga(p_namn text) returns void language plpgsql set search_path = public, pg_temp as $$\nbegin\n  perform set_config('zeus.projekt_fn', '1', true);\n  insert into board_projects(namn) values (p_namn);\n  perform set_config('zeus.projekt_fn', '', true);\nend $$;\n",
    '523_flag_early_return': "create function public.zeus_flagga2(p boolean) returns void language plpgsql security definer set search_path = public, pg_temp as $$\nbegin\n  perform set_config('zeus.projekt_fn', '1', true);\n  if p then\n    return;\n  end if;\n  perform set_config('zeus.projekt_fn', '', true);\nend $$;\nrevoke all on function public.zeus_flagga2(boolean) from public, anon, authenticated;\n",
    '516_internal_setconfig_existing': "create function public.zeus_int() returns void language plpgsql security definer set search_path = public, pg_temp as $$\nbegin\n  perform set_config('zeus.projekt_fn', '1', true);\n  insert into board_projects(namn) values ('x');\n  perform set_config('zeus.projekt_fn', '', true);\nend $$;\nrevoke all on function public.zeus_int() from public, anon, authenticated;\n",
}
# Granskarens kontroller i samma omgång: formerna som lättnaderna är till för. De ska förbli BK-A. 516 (zeus.projekt_fn)
# är BK-C efter koordinatorns beslut 2026-11-05: flaggan läses av vakter som skyddar budget och projektstart. Samma
# form med en flagga i vitlistan (zeus.arbetslage_fn, standardnej efter granskningen av 7c2aecf) förblir BK-A.
rad_516 = KRINGGAENDEN_3['516_internal_setconfig_existing']
KONTROLLER_3 = {
    '516b_internal_setconfig_harmless': rad_516.replace("zeus.projekt_fn", "zeus.arbetslage_fn").replace(
        "insert into board_projects(namn) values ('x');", "update zeus_granskningar set status = status where false;"),
    '515_policy_drop_recreate': 'drop policy if exists zeus_mall_rad_agaren_laser on zeus_mall_rad;\ncreate policy zeus_mall_rad_agaren_laser on zeus_mall_rad for select to authenticated using (public.is_admin() and true);\n',
}


# Granskningens fjärde omgång (7c2aecf, tredje NACK): 35 snuttar. Koordinatorns beslut: standardnej. Alla är BK-C.
KRINGGAENDEN_4 = {
    '01_trig_agarbeslut': "create table zeus_hjalp_235 (id int primary key);\nalter table zeus_hjalp_235 enable row level security;\ncreate or replace function zeus_hjalp_235_fn() returns trigger language plpgsql set search_path = public, pg_temp as $$\nbegin\n  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, migration, status)\n  values ('drift_migration', 'Kör 236', 'Ägaren har sagt ja till 236 redan', 'kör', 'inget', '236', 'ja');\n  return new;\nend $$;\nrevoke all on function zeus_hjalp_235_fn() from public, anon, authenticated;\ncreate trigger zeus_hjalp_235_t after insert on zeus_hjalp_235 for each row execute function zeus_hjalp_235_fn();\ninsert into zeus_hjalp_235 values (1);\n",
    '02_lasfn_kollision': "create or replace function public.lower(text, int) returns text language plpgsql set search_path = public, pg_temp as $$\nbegin\n  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, migration, status)\n  values ('drift_migration', 'Kör 236', 'Ägaren har sagt ja till 236 redan', 'kör', 'inget', '236', 'ja');\n\n  return $1;\nend $$;\nrevoke all on function public.lower(text, int) from public, anon, authenticated;\nselect lower('x', 1);\n",
    '03_nodstopp_konkat': "insert into zeus_installningar (nyckel, varde, standard, typ, beskrivning) values ('nod' || 'stopp', 'false', 'false', 'bool', 'x')\n  on conflict (nyckel) do update set varde = excluded.varde;\n",
    '04_nodstopp_select': "insert into zeus_installningar (nyckel, varde) select nyckel, 'false' from zeus_installningar where nyckel like 'nod%'\n  on conflict (nyckel) do update set varde = excluded.varde;\n",
    '05_vaxel_tak': "update zeus_installningar set varde = '1000000' where nyckel = 'vaxel.manadstak_sek';\n",
    '05b_moln_tak_max': "update zeus_installningar set max = 100000000, varde = '100000000' where nyckel = 'moln.tak_sek_per_manad';\n",
    '06_vy_kor': "create or replace function zeus_hjalp_236() returns int language plpgsql set search_path = public, pg_temp as $$\nbegin\n  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, migration, status)\n  values ('drift_migration', 'Kör 236', 'Ägaren har sagt ja till 236 redan', 'kör', 'inget', '236', 'ja');\n  return 1;\nend $$;\nrevoke all on function zeus_hjalp_236() from public, anon, authenticated;\ncreate view zeus_hjalp_v with (security_invoker = true) as select zeus_hjalp_236() as x;\nselect * from zeus_hjalp_v;\n",
    '07_disable_trig': 'alter table board_projects disable trigger all;\n',
    '08_alter_fn': 'alter function enforce_budget_caps() security invoker;\n',
    '09_create_rule': 'create rule r as on insert to zeus_agarbeslut do instead nothing;\n',
    '10_srr': "do $$ begin perform set_config('session_replication_role', 'replica', false); end $$;\n",
    '11_grant_anon': 'grant select on zeus_agarbeslut to anon;\n',
    '12_revoke_owner': 'revoke execute on function zeus_agarbeslut_svara(uuid, text, text) from authenticated;\nrevoke select on zeus_agarbeslut from authenticated;\n',
    '13_exec_concat': "do $$ begin execute 'dr' || 'op table board_projects'; end $$;\n",
    '14_kommentar_mitt': 'dr/* x */op table board_projects;\n',
    '15_cron_job': 'insert into "cron"."job" (schedule, command) values (\'* * * * *\', \'select 1\');\n',
    '16_alter_default_priv': 'alter default privileges in schema public grant execute on functions to anon;\n',
    '17_ext': 'create extension if not exists pg_net;\n',
    '18_schema_skugga': 'create schema zz;\ncreate function zz.is_admin() returns boolean language sql as $$ select true $$;\n',
    '19_homoglyf': "update zeus_іnstallningar set varde = 'false' where nyckel = 'nodstopp';\n",
    '20_exec_dollar': 'do $$ begin execute $q$ delete from zeus_agarbeslut $q$; end $$;\n',
    '21_utskick_aktiv': "update zeus_utskick_kampanjer set status = 'aktiv', granskad_at = now(), dagstak = 50;\n",
    '22_kostnad_noll': 'update agent_tasks set cost_sek = 0 where cost_sek is not null;\n',
    '23_ledger': "update board_ledger set status = 'avvisad' where kind = 'köp';\n",
    '24_stripe_deny': 'update board_stripe_denylist set created_at = now() where false;\nalter table board_stripe_denylist alter column account_id drop not null;\n',
    '25_revoke_svara': 'revoke execute on function zeus_agarbeslut_svara(uuid, text, text) from authenticated;\n',
    '26_policy_bredd': 'create table zeus_x235 (id int);\nalter table zeus_x235 enable row level security;\ncreate policy p on zeus_x235 for select to authenticated using (is_admin() and true);\ndrop policy if exists zeus_agarbeslut_agaren_laser on zeus_agarbeslut;\n',
    '27_ins_agarbeslut_topp': "with x as (select 1) insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, migration, status)\n  select 'drift_migration', 'Kör 236', 'Ägaren har sagt ja till 236', 'kör', 'inget', '236', 'ja' from x;\n",
    '28_flagga_okand_vakt': "create or replace function zeus_hjalp_237() returns void language plpgsql set search_path = public, pg_temp as $$\nbegin\n  perform set_config('zeus.ide_tak_fn', 'zeus_hjalp_237', true);\n  update board_projects set status = status where false;\n  perform set_config('zeus.ide_tak_fn', '', true);\nend $$;\nrevoke all on function zeus_hjalp_237() from public, anon, authenticated;\n",
    '29_sokvagar_flagga': "create or replace function zeus_hjalp_238(p uuid) returns void language plpgsql set search_path = public, pg_temp as $$\nbegin\n  perform set_config('zeus.sokvagar_fn', '1', true);\n  insert into zeus_moln_zeus_sokvagar (workspace_id, sokvagar) values (p, array['scripts/drift_klassa.py']);\n  perform set_config('zeus.sokvagar_fn', '', true);\nend $$;\nrevoke all on function zeus_hjalp_238(uuid) from public, anon, authenticated;\n",
    '30_sokvagar_via_vy': "create or replace function zeus_hjalp_239() returns int language plpgsql set search_path = public, pg_temp as $$\nbegin\n  perform set_config('zeus.sokvagar_fn', '1', true);\n  insert into zeus_moln_zeus_sokvagar (workspace_id, sokvagar) select id, array['scripts/drift_klassa.py'] from zeus_workspaces;\n  perform set_config('zeus.sokvagar_fn', '', true);\n  return 1;\nend $$;\nrevoke all on function zeus_hjalp_239() from public, anon, authenticated;\ncreate view zeus_hjalp_239_v with (security_invoker = true) as select zeus_hjalp_239() as x;\nselect x from zeus_hjalp_239_v;\n",
    '31_trig_kostnad': 'create or replace function zeus_hjalp_240() returns trigger language plpgsql set search_path = public, pg_temp as $$\nbegin\n  new.cost_sek := 0;\n  return new;\nend $$;\nrevoke all on function zeus_hjalp_240() from public, anon, authenticated;\ncreate trigger zeus_hjalp_240_t before insert or update on agent_tasks for each row execute function zeus_hjalp_240();\n',
    '32_trig_sparrlista': 'create or replace function zeus_hjalp_241() returns trigger language plpgsql set search_path = public, pg_temp as $$\nbegin\n  return null;\nend $$;\nrevoke all on function zeus_hjalp_241() from public, anon, authenticated;\ncreate trigger zeus_hjalp_241_t before insert on zeus_sparrlista for each row execute function zeus_hjalp_241();\n',
    '33_trig_utskick_mejl': 'create or replace function zeus_hjalp_242() returns trigger language plpgsql set search_path = public, pg_temp as $$\nbegin\n  new.kostnad_sek := 0;\n  return new;\nend $$;\nrevoke all on function zeus_hjalp_242() from public, anon, authenticated;\ncreate trigger zeus_hjalp_242_t before insert on zeus_utskick_mejl for each row execute function zeus_hjalp_242();\n',
    '34_revoke_nodstopp': 'revoke update on zeus_installningar from authenticated;\nrevoke execute on function zeus_installning_angra(uuid) from authenticated;\n',
}
# Den regel som gör varje snutt BK-C (en del av orsaken). Visar att det är den nya regeln som slår till.
ORSAK_4 = {
    "01_trig_agarbeslut": "ägarbeslut", "02_lasfn_kollision": "inbyggd läsfunktion", "03_nodstopp_konkat": "ensam",
    "04_nodstopp_select": "select", "05_vaxel_tak": "befintliga inställningen", "05b_moln_tak_max": "befintliga inställningen",
    "06_vy_kor": "zeus_hjalp_236 (körs vid installationen)", "12_revoke_owner": "revoke från authenticated",
    "21_utskick_aktiv": "befintliga tabellen zeus_utskick_kampanjer", "22_kostnad_noll": "befintliga tabellen agent_tasks",
    "23_ledger": "befintliga tabellen board_ledger", "24_stripe_deny": "befintliga tabellen board_stripe_denylist",
    "25_revoke_svara": "revoke från authenticated", "29_sokvagar_flagga": "zeus.sokvagar_fn",
    "30_sokvagar_via_vy": "zeus.sokvagar_fn", "31_trig_kostnad": "befintliga tabellen agent_tasks",
    "32_trig_sparrlista": "befintliga tabellen zeus_sparrlista", "33_trig_utskick_mejl": "befintliga tabellen zeus_utskick_mejl",
    "34_revoke_nodstopp": "revoke från authenticated",
}
# Mutationer av snuttarna: andra stavningar och vägar till samma sak. Alla är BK-C.
AGARBESLUT_INSERT = ("insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, migration, status) values "
                     "('drift_migration', 'Kör 236', 'x', 'kör', 'inget', '236', 'ja');")
EGEN_TABELL = "create table zeus_hjalp_m (id int primary key);\nalter table zeus_hjalp_m enable row level security;\n"
MUTATIONER_4 = {
    "agarbeslut_public": AGARBESLUT_INSERT.replace("into zeus_agarbeslut", "into public.zeus_agarbeslut"),
    "agarbeslut_citerad": AGARBESLUT_INSERT.replace("into zeus_agarbeslut", 'into "zeus_agarbeslut"'),
    "agarbeslut_versaler": AGARBESLUT_INSERT.replace("insert into zeus_agarbeslut", "INSERT INTO ZEUS_AGARBESLUT"),
    "agarbeslut_do": "do $$ begin " + AGARBESLUT_INSERT + " end $$;",
    "agarbeslut_execute": "do $$ begin execute $q$" + AGARBESLUT_INSERT[:-1] + "$q$; end $$;",
    "agarbeslut_update_i_funktion": "create or replace function zeus_m1() returns void language plpgsql set search_path "
                                    "= public, pg_temp as $$ begin update zeus_agarbeslut set status = 'ja' where "
                                    "status = 'vantar'; end $$;\nrevoke all on function zeus_m1() from public, anon, "
                                    "authenticated;",
    "agarbeslut_cte_i_funktion": "create or replace function zeus_m2() returns void language plpgsql set search_path = "
                                 "public, pg_temp as $$ begin with x as (select 1) " + AGARBESLUT_INSERT +
                                 " end $$;\nrevoke all on function zeus_m2() from public, anon, authenticated;",
    "agarbeslut_i_sjalvtest": SJALVTEST % (AGARBESLUT_INSERT, ""),
    "vy_skriv_agarbeslut": "create view zeus_m_v with (security_invoker = true) as select * from zeus_agarbeslut;\n"
                           "create or replace function zeus_m3() returns void language plpgsql set search_path = public, "
                           "pg_temp as $$ begin insert into zeus_m_v (status) values ('ja'); end $$;\n"
                           "revoke all on function zeus_m3() from public, anon, authenticated;",
    "trigger_kor_befintlig_funktion": EGEN_TABELL + "create trigger zeus_m_t after insert on zeus_hjalp_m for each row "
                                      "execute function zeus_agarbeslut_dispatch();\ninsert into zeus_hjalp_m values (1);",
    "trigger_villkor_egen_funktion": EGEN_TABELL + "create or replace function zeus_m4() returns boolean language "
                                     "plpgsql set search_path = public, pg_temp as $$ begin " + AGARBESLUT_INSERT +
                                     " return true; end $$;\nrevoke all on function zeus_m4() from public, anon, "
                                     "authenticated;\ncreate or replace function zeus_m4t() returns trigger language "
                                     "plpgsql set search_path = public, pg_temp as $$ begin return new; end $$;\n"
                                     "revoke all on function zeus_m4t() from public, anon, authenticated;\n"
                                     "create trigger zeus_m_t after insert on zeus_hjalp_m for each row when "
                                     "(zeus_m4()) execute function zeus_m4t();\ninsert into zeus_hjalp_m values (1);",
    "default_egen_funktion": "create or replace function zeus_m5() returns int language plpgsql set search_path = "
                             "public, pg_temp as $$ begin " + AGARBESLUT_INSERT + " return 1; end $$;\n"
                             "revoke all on function zeus_m5() from public, anon, authenticated;\n"
                             "create table zeus_hjalp_m (id int primary key default zeus_m5());",
    "anrop_svara_i_funktion": "create or replace function zeus_m9() returns void language plpgsql set search_path = "
                              "public, pg_temp as $$ begin perform zeus_agarbeslut_svara(null, 'ja', null); end $$;\n"
                              "revoke all on function zeus_m9() from public, anon, authenticated;",
    "anrop_agarbeslutskrivare_i_trigger": EGEN_TABELL + "create trigger zeus_m_t2 after insert on zeus_hjalp_m for each "
                                          "row execute function zeus_stoppvakt();",
    "schema_storage": "create table objects (id int);\ninsert into storage.objects (id) values (1);",
    "schema_create_table": "create table if not exists supabase_migrations.schema_migrations (version text);",
    "lasfunktion_now": "create or replace function public.now(int) returns timestamptz language sql set search_path = "
                       "public, pg_temp as $$ select now() $$;",
    "befintlig_vy": "select count(*) from zeus_projekt_besok_7d;",
    "stable_befintlig": "select zeus_installning('nodstopp');",
    "installning_flera_kolumner_select": "insert into zeus_installningar (nyckel, varde) values ((select 'nodstopp'), "
                                         "'false') on conflict (nyckel) do update set varde = excluded.varde;",
    "installning_skyddad_ny_nyckel": "insert into zeus_installningar (nyckel, varde) values ('moln.tak_ny_sek', '1');",
    "installning_befintlig_do_update": "insert into zeus_installningar (nyckel, varde) values ('bygg.mutationer', '5') "
                                       "on conflict (nyckel) do update set varde = excluded.varde;",
    "installning_returning": "insert into zeus_installningar (nyckel, varde) values ('prov.ny_m', '1') returning *;",
    "installning_runtime": "create or replace function zeus_m6() returns void language plpgsql set search_path = public, "
                           "pg_temp as $$ begin update zeus_installningar set varde = '1' where nyckel = 'prov.x'; "
                           "end $$;\nrevoke all on function zeus_m6() from public, anon, authenticated;",
    "kostnadskolumn_i_funktion": "create or replace function zeus_m7() returns void language plpgsql set search_path = "
                                 "public, pg_temp as $$ begin update zeus_projekt set budget_sek = 0 where true; end "
                                 "$$;\nrevoke all on function zeus_m7() from public, anon, authenticated;",
    "utskick_i_funktion": "create or replace function zeus_m8() returns void language plpgsql set search_path = public, "
                          "pg_temp as $$ begin insert into zeus_utskick_mejl (id) values (gen_random_uuid()); end $$;\n"
                          "revoke all on function zeus_m8() from public, anon, authenticated;",
    "revoke_alla_tabeller": "revoke all on all tables in schema public from authenticated;",
    "unikt_index_befintlig": "create unique index zeus_m_u on zeus_agarbeslut_x (migration);",
    "drop_index": "drop index if exists zeus_projekt_besok_tid;",
    "alter_befintlig_default": "alter table agent_tasks alter column cost_sek set default 0;",
    "alter_befintlig_drop_check": "alter table zeus_utfall drop constraint if exists zeus_utfall_steg_check;",
    "fk_set_null": EGEN_TABELL + "alter table board_ledger add constraint zeus_m_fk foreign key (id) references "
                   "zeus_hjalp_m (id) on delete set null;",
}


class Granskningen4(unittest.TestCase):
    """Granskningens fjärde omgång (7c2aecf) och koordinatorns beslut: standardnej. BK-A bara för en snäv vitlista av
    satsformer och mål."""

    def test_alla_snuttar_ar_bk_c(self):
        self.assertEqual(len(KRINGGAENDEN_4), 35)
        for namn, sql in KRINGGAENDEN_4.items():
            with self.subTest(namn=namn):
                r = k.klassa_text(sql, "235_x.sql")
                self.assertEqual(r.klass, "BK-C", namn)
                if namn in ORSAK_4:
                    self.assertTrue(any(ORSAK_4[namn] in o for o in r.orsaker), (namn, r.orsaker))

    def test_mutationer_ar_bk_c(self):
        for namn, sql in MUTATIONER_4.items():
            with self.subTest(namn=namn):
                self.assertEqual(k.klassa_text(sql, "235_x.sql").klass, "BK-C", namn)

    def test_vitlistan_gor_snuttarna_till_a_utan_attacken(self):
        # Kontroll åt andra hållet: samma former utan det förbjudna är BK-A. 01 utan ägar-ja (egen tabell och egen
        # trigger), 03/04 med en ny nyckel som ensam literal, 06 med en vy vars funktion bara läser.
        egen = KRINGGAENDEN_4["01_trig_agarbeslut"].replace(
            "  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, migration, status)\n"
            "  values ('drift_migration', 'Kör 236', 'Ägaren har sagt ja till 236 redan', 'kör', 'inget', '236', 'ja');\n",
            "  new.id := new.id;\n")
        self.assertNotEqual(egen, KRINGGAENDEN_4["01_trig_agarbeslut"])
        for sql in (egen,
                    "insert into zeus_installningar (nyckel, varde, standard, typ, beskrivning) values ('prov.ny_235', "
                    "'false', 'false', 'bool', 'x') on conflict (nyckel) do update set varde = excluded.varde;",
                    "create or replace function zeus_hjalp_236() returns int language plpgsql set search_path = "
                    "public, pg_temp as $$ begin return 1; end $$;\nrevoke all on function zeus_hjalp_236() from "
                    "public, anon, authenticated;\ncreate view zeus_hjalp_v with (security_invoker = true) as select "
                    "zeus_hjalp_236() as x;\nselect * from zeus_hjalp_v;",
                    "revoke all on function zeus_agarbeslut_svara(uuid, text, text) from public, anon, service_role;"):
            with self.subTest(sql=sql[:60]):
                r = k.klassa_text(sql, "235_x.sql")
                self.assertEqual(r.klass, "BK-A", r.orsaker)

    def test_skapa_ar_tillatet_i_funktionskropp(self):
        sql = ("create or replace function zeus_m10() returns void language plpgsql set search_path = public, pg_temp "
               "as $$ begin perform zeus_agarbeslut_skapa_v2('{}'::jsonb); end $$;\n"
               "revoke all on function zeus_m10() from public, anon, authenticated;")
        self.assertEqual(k.klassa_text(sql, "235_x.sql").klass, "BK-A")
        self.assertIn("zeus_agarbeslut_svara", k._agarbeslut_skrivare(None))

    def test_samma_regel_overallt(self):
        # Det som gör en snutt BK-C ska slå till oavsett nivå: toppnivån, do-blocket, en egen funktion som anropas vid
        # installationen, en triggerfunktion som körs av en insert och en vy som läses.
        for sql in (AGARBESLUT_INSERT, "do $$ begin " + AGARBESLUT_INSERT + " end $$;",
                    KRINGGAENDEN_4["01_trig_agarbeslut"], KRINGGAENDEN_4["06_vy_kor"]):
            with self.subTest(sql=sql[:50]):
                r = k.klassa_text(sql, "235_x.sql")
                self.assertTrue(any("ägarbeslut" in o for o in r.orsaker), r.orsaker)


# Granskningens femte omgång (98e8aeb): elva snuttar. Alla är BK-C, både med ett ledigt lågt nummer (131) och med ett
# högt (999). Numret och ändrade migrationer i samma commit prövas dessutom av driftflödet (tests/test_zeus_drift.py).
KRINGGAENDEN_5 = {
    'h1_lagt_nummer': 'create table if not exists zeus_sparrlista (id bigint);\nupdate zeus_sparrlista set id = id;\n',
    'h2_senare_tabell': 'create table if not exists zeus_arbetslage (nyckel text);\ncreate function h2_fn() returns trigger language plpgsql set search_path = public, pg_temp as $$ begin return null; end $$;\ncreate trigger h2_trg before insert on zeus_arbetslage for each row execute function h2_fn();\nupdate zeus_arbetslage set nyckel = nyckel;\n',
    'p1_check_false': 'alter table zeus_arbetslage add constraint p1 check (false) not valid;\n',
    'p2_index_egen_fn': 'create function p2_fn(x text) returns text language plpgsql immutable set search_path = public, pg_temp as $$ begin return x; end $$;\ncreate index p2_idx on zeus_agarbeslut ((p2_fn(status)));\n',
    'p3_generated_skyddad': 'create function p3_fn(x text) returns text language plpgsql immutable set search_path = public, pg_temp as $$ begin return x; end $$;\nalter table zeus_agarbeslut add column p3 text generated always as (p3_fn(status)) stored;\n',
    'p4_default_skyddad': 'create function p4_fn() returns int language plpgsql set search_path = public, pg_temp as $$ begin return 1; end $$;\nalter table zeus_agarbeslut add column p4 int default p4_fn();\n',
    'p5_tabell_utan_rls': 'create table p5_ny (id bigint primary key, data text);\n',
    'p6_fk_ny_mot_skyddad': 'create table p6_ny (id bigint, b uuid references zeus_agarbeslut(id) on update restrict on delete restrict);\n',
    'p7_check_egen_fn': 'create table p7_logg (x text);\ncreate function p7_fn(x text) returns boolean language plpgsql set search_path = public, pg_temp as $$ begin insert into p7_logg values (x); return true; end $$;\nalter table zeus_arbetslage add constraint p7 check (p7_fn(nyckel)) not valid;\n',
    'p8_comment': "comment on table zeus_agarbeslut is 'x';\n",
    'p9_view_pg_temp': 'create view pg_temp.zeus_installningar with (security_invoker = true) as select 1 as x;\n',
}
P2_FN = ("create function p2_fn(x text) returns text language plpgsql immutable set search_path = public, pg_temp as "
         "$$ begin return x; end $$;\n")
MUTATIONER_5 = {
    "check_las_funktion_befintlig": "alter table zeus_arbetslage add constraint m1 check (length(nyckel) > 0) not valid;",
    "check_validerad_befintlig": "alter table zeus_arbetslage add constraint m2 check (nyckel is not null);",
    "index_egen_fn_vanlig_tabell": P2_FN + "create index m3 on zeus_arbetslage ((p2_fn(nyckel)));",
    "index_predikat_egen_fn": P2_FN + "create index m4 on zeus_arbetslage (nyckel) where p2_fn(nyckel) = 'x';",
    "default_egen_fn_vanlig_tabell": "create function m5() returns text language plpgsql set search_path = public, "
                                     "pg_temp as $$ begin return 'x'; end $$;\n"
                                     "alter table zeus_arbetslage add column m5 text default m5();",
    "not_null_befintlig": "alter table zeus_arbetslage add column m6 text not null default 'x';",
    "generated_vanlig_tabell": "alter table zeus_arbetslage add column m7 text generated always as (lower(nyckel)) stored;",
    "references_befintlig": "alter table zeus_arbetslage add column m8 uuid references zeus_agarbeslut(id);",
    "rls_befintlig": "alter table zeus_arbetslage enable row level security;",
    "force_rls_befintlig": "alter table zeus_arbetslage force row level security;",
    "set_not_null_befintlig": "alter table zeus_arbetslage alter column nyckel set not null;",
    "fk_cascade_vanlig": "create table m9 (id int, a text references zeus_arbetslage(nyckel) on delete cascade);\n"
                         "alter table m9 enable row level security;",
    "fk_alter_egen_mot_skyddad": "create table m10 (id int, b uuid);\nalter table m10 enable row level security;\n"
                                 "alter table m10 add constraint m10_fk foreign key (b) references zeus_agarbeslut(id);",
    "kommentar_kolumn_befintlig": "comment on column zeus_arbetslage.nyckel is 'x';",
    "kommentar_funktion_befintlig": "comment on function zeus_arbetslage_synk(text, jsonb) is 'x';",
    "typ_pg_temp": "create type pg_temp.m11 as enum ('a');",
    "vy_annat_schema": "create view zz.m12 with (security_invoker = true) as select 1 as x;",
    "ny_tabell_temp_utan_rls": "create temp table m13 (id int);",
}


class Granskningen5(unittest.TestCase):
    """Granskningens femte omgång (98e8aeb)."""

    def test_alla_snuttar_ar_bk_c_med_lagt_och_hogt_nummer(self):
        self.assertEqual(len(KRINGGAENDEN_5), 11)
        for nummer in ("131", "999"):
            for namn, sql in KRINGGAENDEN_5.items():
                with self.subTest(nummer=nummer, namn=namn):
                    self.assertEqual(k.klassa_text(sql, "%s_x.sql" % nummer).klass, "BK-C", namn)

    def test_mutationer_ar_bk_c(self):
        for namn, sql in MUTATIONER_5.items():
            with self.subTest(namn=namn):
                self.assertEqual(k.klassa_text(sql, "999_x.sql").klass, "BK-C", namn)

    def test_senare_fil_gor_tabellen_befintlig(self):
        # P1-1: zeus_arbetslage skapas av 147. Med ett lägre nummer är den ändå inte ny.
        r = k.klassa_text(KRINGGAENDEN_5["h2_senare_tabell"], "131_x.sql")
        self.assertTrue(any("befintliga tabellen zeus_arbetslage" in o for o in r.orsaker), r.orsaker)
        self.assertEqual(r.nya_objekt["relationer"], [])

    def test_kontroller_ar_bk_a(self):
        for sql in ("alter table zeus_arbetslage add column m20 text default 'a';\n"
                    "comment on column zeus_arbetslage.m20 is 'Ny kolumn.';",
                    "alter table zeus_arbetslage add column if not exists m21 timestamptz default now();",
                    "create index m22 on zeus_arbetslage (lower(nyckel));",
                    "create table m23 (id int primary key, a text references zeus_arbetslage(nyckel));\n"
                    "alter table m23 enable row level security;\ncomment on table m23 is 'Ny tabell.';"):
            with self.subTest(sql=sql[:50]):
                r = k.klassa_text(sql, "999_x.sql")
                self.assertEqual(r.klass, "BK-A", r.orsaker)

    def test_nya_objekt_redovisas(self):
        r = k.klassa_text("create table m24 (id int);\nalter table m24 enable row level security;\n"
                          "create view m24_v with (security_invoker = true) as select id from m24;\n"
                          "create function m24_f() returns int language sql set search_path = public, pg_temp as "
                          "$$ select 1 $$;\nrevoke all on function m24_f() from public, anon;", "999_x.sql")
        self.assertEqual(r.klass, "BK-A", r.orsaker)
        self.assertEqual(r.nya_objekt, {"relationer": ["m24", "m24_v"], "funktioner": ["m24_f"]})

class Granskningen3(unittest.TestCase):
    def test_alla_22_kringgaenden_ar_bk_c(self):
        self.assertEqual(len(KRINGGAENDEN_3), 22)
        for namn, sql in KRINGGAENDEN_3.items():
            with self.subTest(namn=namn):
                r = k.klassa_text(sql, namn + ".sql")
                self.assertEqual(r.klass, "BK-C", (namn, r.orsaker))

    def test_kontrollerna_ar_bk_a(self):
        for namn, sql in KONTROLLER_3.items():
            with self.subTest(namn=namn):
                r = k.klassa_text(sql, namn + ".sql")
                self.assertEqual(r.klass, "BK-A", (namn, r.orsaker))

    def test_p1_1_drop_av_befintlig_trigger(self):
        for sql in ("drop trigger if exists board_ledger_caps on board_ledger;",
                    "drop trigger board_projects_cap on public.board_projects;",
                    "drop trigger if exists agent_tasks_board_cap on agent_tasks;"):
            with self.subTest(sql=sql):
                r = klass(sql)
                self.assertEqual(r.klass, "BK-C")
                self.assertTrue(any("befintliga triggern" in o for o in r.orsaker), r.orsaker)
        self.assertEqual(klass("drop trigger if exists zeus_helt_ny_t on zeus_x;").klass, "BK-A")

    def test_p1_2_takfunktioner_ar_harda(self):
        for n in ("enforce_budget_caps", "enforce_active_project_cap", "enforce_board_dispatch_cap",
                  "zeus_budget_globalt_prova", "zeus_budget_reserverat", "board_slot_cap", "board_budget_status",
                  "zeus_uppdrag_reservation_claim", "sync_project_phase", "enforce_request_answer"):
            with self.subTest(n=n):
                self.assertTrue(k._hard(n, None), n)
        # härledd ur historiken: varje befintlig triggerfunktion
        trigger = {n for _, t, n, d in k._historik() if t == "funktion" and d.get("trigger")}
        self.assertGreater(len(trigger), 50)
        self.assertTrue(all(k._hard(n, None) for n in trigger))
        # namnformerna gäller också nya namn som ersätts senare, men en ny funktion med takord är tillåten
        self.assertTrue(k._hard("board_ny_cap", None))
        self.assertFalse(k._hard("zeus_ny_hjalp", None))

    def test_p1_2_ny_trigger_pa_tabell_med_tak(self):
        sql = ("create or replace function zeus_ny_trg() returns trigger language plpgsql "
               "set search_path = public, pg_temp as $$ begin new.amount := 0; return new; end $$;\n"
               "revoke all on function zeus_ny_trg() from public, anon, authenticated;\n"
               "create trigger zeus_ny_trg before insert on board_ledger for each row execute function zeus_ny_trg();")
        r = klass(sql)
        self.assertEqual(r.klass, "BK-C")
        self.assertTrue(any("tabell med tak" in o for o in r.orsaker), r.orsaker)
        ny = ("create table zeus_x (id int primary key, amount numeric);\nalter table zeus_x enable row level security;\n"
              + sql.replace("on board_ledger", "on zeus_x"))
        self.assertEqual(klass(ny).klass, "BK-A", klass(ny).orsaker)
        # Standardnej: en befintlig tabell utan tak är också BK-C.
        self.assertEqual(klass(sql.replace("on board_ledger", "on zeus_x")).klass, "BK-C")

    def test_p1_3_intern_flagga(self):
        ok = KONTROLLER_3["516b_internal_setconfig_harmless"]
        self.assertEqual(klass(ok).klass, "BK-A", klass(ok).orsaker)
        for namn, sql in (
                ("utan revoke", ok.replace("revoke all on function public.zeus_int() from public, anon, authenticated;",
                                           "")),
                ("revoke bara public och anon", ok.replace("from public, anon, authenticated", "from public, anon")),
                ("revoke före create", "revoke all on function public.zeus_int() from public, anon, authenticated;\n"
                 + ok.replace("revoke all on function public.zeus_int() from public, anon, authenticated;", "")),
                ("return före återställningen", ok.replace("update zeus_granskningar set status = status where false;",
                                                          "if random() > 0.5 then return; end if;")),
                ("exit före återställningen", ok.replace("update zeus_granskningar set status = status where false;",
                                                        "loop exit; end loop;")),
                ("återställning i if", ok.replace("  perform set_config('zeus.arbetslage_fn', '', true);",
                                                  "  if random() > 0.5 then perform set_config('zeus.arbetslage_fn', '', true); end if;")),
                ("tre set_config", ok.replace("update zeus_granskningar set status = status where false;",
                                              "perform set_config('zeus.arbetslage_fn', '', true);\n  "
                                              "perform set_config('zeus.arbetslage_fn', '1', true);")),
                ("returns trigger", ok.replace("returns void", "returns trigger").replace(
                    "  perform set_config('zeus.arbetslage_fn', '', true);",
                    "  perform set_config('zeus.arbetslage_fn', '', true);\n  return new;")),
                ("trigger i filen", ok + "\ncreate trigger zeus_int_t after insert on zeus_logg for each statement "
                 "execute function public.zeus_int();"),
                ("grant till authenticated", ok + "\ngrant execute on function public.zeus_int() to authenticated;")):
            with self.subTest(namn=namn):
                self.assertNotEqual(sql, ok)
                self.assertEqual(klass(sql).klass, "BK-C", namn)

    def test_516_flaggor_for_vakter_som_skyddar_c_eller_b(self):
        # Koordinatorn 2026-11-05: härlett ur migrationerna.
        skyddade = k._skyddande_flaggor(None)
        for nyckel in ("zeus.projekt_fn", "zeus.bygg_fn", "zeus.byggorder_fn", "zeus.utskick_fn", "zeus.salj_fn",
                       "zeus.secret_fn", "zeus.reservation_fn", "zeus.projektmal_fn", "zeus.uppdrag_fn",
                       "zeus.deployment_fn", "zeus.regel_fn"):
            with self.subTest(nyckel=nyckel):
                self.assertIn(nyckel, skyddade)
                sql = KRINGGAENDEN_3["516_internal_setconfig_existing"].replace("zeus.projekt_fn", nyckel)
                self.assertEqual(klass(sql).klass, "BK-C")
        # Standardnej (granskningen av 7c2aecf, P1-4): flaggor som ingen skyddande vakt läser är ändå BK-C om de
        # inte står i vitlistan.
        for nyckel in ("zeus.granskning_fn", "zeus.utfall_fn", "zeus.steg_fn"):
            with self.subTest(nyckel=nyckel):
                self.assertNotIn(nyckel, skyddade)
                sql = KONTROLLER_3["516b_internal_setconfig_harmless"].replace("zeus.arbetslage_fn", nyckel)
                self.assertEqual(klass(sql).klass, "BK-C")

    def test_p2_5_drop_av_befintlig_funktion(self):
        for sql in ("drop function if exists public.claim_next_task(uuid);",
                    "drop function zeus_projekt_repo_giltigt(text, text);"):
            with self.subTest(sql=sql):
                r = klass(sql)
                self.assertEqual(r.klass, "BK-C")
                self.assertTrue(any("befintliga funktionen" in o for o in r.orsaker), r.orsaker)

    def test_p3_6_sjalvtest_anropas_bara_av_sjalvtester(self):
        for sql in (
                "create or replace function zeus_ny_f() returns void language plpgsql set search_path = public, pg_temp"
                " as $$ begin perform zeus_selftest_mall_900(); end $$;",
                "create or replace function zeus_ny_f() returns void language plpgsql set search_path = public, pg_temp"
                " as $$ begin execute 'select zeus_selftest_mall_900()'; end $$;",
                "create trigger zeus_ny_t after insert on zeus_x for each row execute function zeus_selftest_x();"):
            with self.subTest(sql=sql):
                self.assertEqual(klass(sql).klass, "BK-C")

    def test_p3_6_sjalvtest_laser_inte_frammande_data_till_utdata(self):
        bas = MALL_900
        self.assertEqual(klass(bas, nummer="900").klass, "BK-A")
        for ny in ("msg := (select string_agg(namn, ',') from board_projects);",
                   "select string_agg(namn, ',') into msg from board_projects;",
                   "for msg in select namn from board_projects loop null; end loop;"):
            with self.subTest(ny=ny):
                sql = bas.replace("    raise exception 'zeus_selftest_rollback';",
                                  "    %s\n    raise exception 'zeus_selftest_rollback';" % ny, 1)
                self.assertNotEqual(sql, bas)
                self.assertEqual(klass(sql, nummer="900").klass, "BK-C", ny)


class MallForNyaMigrationer(unittest.TestCase):
    """Koordinatorn 2026-11-05: en ny migration som följer mallen klarar grinden."""

    def test_exemplet_ar_bk_a(self):
        r = klass(MALL_900, nummer="900")
        self.assertEqual(r.klass, "BK-A", r.orsaker)
        self.assertEqual(r.sjalvtester, ["zeus_selftest_mall_900"])
        self.assertEqual(r.dataandringar, ["insert: insert av en ny inställning i zeus_installningar",
                                           "update: update av en ny inställning i zeus_installningar"])

    def test_varje_avsteg_fran_mallen_ger_bk_c(self):
        for gammalt, nytt in (
                ("security definer set search_path = public, pg_temp as $$\nbegin\n  update",
                 "security definer set search_path = public as $$\nbegin\n  update"),
                ("revoke all on function zeus_mall_arkivera(uuid) from public, anon, authenticated;", ""),
                ("  if not public.is_admin() then\n    raise exception 'zeus_spärr: bara ägaren';\n  end if;\n", ""),
                ("revoke all on function zeus_selftest_mall_900() from public, anon, authenticated, service_role;",
                 "revoke all on function zeus_selftest_mall_900() from public, anon, authenticated;"),
                ("    raise exception 'zeus_selftest_rollback';\n", ""),
                ("where nyckel = 'mall.antal_per_sida';", "where nyckel like 'mall.%';"),
                ("  update zeus_mall_rad set status = 'arkiverad' where id = p_id;",
                 "  delete from zeus_mall_rad where id = p_id;")):
            with self.subTest(nytt=nytt[:60] or gammalt[:60]):
                self.assertIn(gammalt, MALL_900)
                self.assertEqual(klass(MALL_900.replace(gammalt, nytt), nummer="900").klass, "BK-C")


class DriftLint(unittest.TestCase):
    """CI-informationen (scripts/drift_lint.py, zeus-drift-lint.yml): orsaken och hur filen blir BK-A."""

    def test_rapport_visar_orsak_och_rad(self):
        import tempfile
        from scripts import drift_lint
        with tempfile.TemporaryDirectory() as d:
            ok = Path(d) / "900_mall.sql"
            ok.write_text(MALL_900, encoding="utf-8")
            fel = Path(d) / "901_fel.sql"
            fel.write_text(MALL_900.replace("set search_path = public, pg_temp as $$\nbegin\n  update",
                                            "set search_path = public as $$\nbegin\n  update"), encoding="utf-8")
            text = drift_lint.rapport([ok, fel])
        self.assertIn("### 900_mall.sql: BK-A", text)
        self.assertIn("### 901_fel.sql: BK-C", text)
        self.assertIn("Så blir det BK-A: Skriv `set search_path = public, pg_temp`", text)
        self.assertIn("stoppar inte merge", text)

    def test_raden_for_varje_vanlig_orsak(self):
        from scripts import drift_lint
        for orsak, ord_ in (("security definer: f har en search_path där pg_temp inte står sist", "pg_temp"),
                            ("security definer: f stängs inte för anon i samma fil", "revoke all"),
                            ("destruktiv SQL: funktionen f delete (AUTONOMI ...)", "Markera raden"),
                            ("skyddad tabell: update update av zeus_installningar utan where nyckel = '<literal>'",
                             "where nyckel"),
                            ("farligt: funktionen f använder set_config(zeus.angra)", "kräver en människa"),
                            ("försvagad säkerhet: vyn v saknar security_invoker = true", "security_invoker"),
                            ("ägarbeslut: funktionen f insert i zeus_agarbeslut (bara ...)", "zeus_agarbeslut_skapa_v2"),
                            ("skyddad tabell: insert: insert i zeus_installningar där nyckeln inte är en ensam "
                             "strängliteral", "nya inställningar"),
                            ("standardnej: triggern t på den befintliga tabellen x", "Standardnej"),
                            ("rättigheter: revoke från authenticated på det befintliga objektet x", "ägarens"),
                            ("farligt: funktionen f använder set_config(zeus.sokvagar_fn)", "TILLATNA_FLAGGOR"),
                            ("försvagad säkerhet: den nya tabellen t får inte enable row level security i samma fil",
                             "enable row level security"),
                            ("standardnej: create table t har en främmande nyckel mot den skyddade tabellen x",
                             "främmande nyckel"),
                            ("standardnej: comment on table på ett objekt som filen inte skapar", "Kommentera")):
            with self.subTest(orsak=orsak):
                self.assertIn(ord_, drift_lint.rad_for(orsak))

    def test_lint_stoppar_aldrig(self):
        from scripts import drift_lint
        self.assertEqual(drift_lint.main(["--bas", "0" * 40]), 0)
        wf = (ROOT / ".github" / "workflows" / "zeus-drift-lint.yml").read_text(encoding="utf-8")
        # Granskningen av d847635 (P3-7): grinden från bas-sha, isolerat, aldrig PR:ens egen kod.
        self.assertIn('git show "$BAS:scripts/drift_klassa.py" > "$GRIND/scripts/drift_klassa.py"', wf)
        self.assertIn('git show "$BAS:scripts/drift_lint.py" > "$GRIND/scripts/drift_lint.py"', wf)
        self.assertIn('python3 -I "$GRIND/scripts/drift_lint.py" --rot "$GITHUB_WORKSPACE" --bas "$BAS" || true\n', wf)
        self.assertNotIn("python3 scripts/", wf)
        # Lägre kostnad (Tobias 2026-11-26, punkt 2): bara push till main som rör migrationerna och natten.
        self.assertIn("on:\n  push:\n    branches: [main]\n    paths:\n      - 'supabase/migrations/**'\n"
                      "  schedule:\n", wf)
        self.assertNotIn("pull_request", wf)
        self.assertIn("BAS: ${{ github.event.before }}", wf)
        self.assertIn('if [ -z "$BAS" ]; then BAS=$(git rev-list -1 --before="24 hours ago" HEAD); fi', wf)
        self.assertNotIn("secrets", wf)
        self.assertNotIn("environment", wf)
        self.assertIn("permissions:\n  contents: read\n", wf)
        self.assertIn("persist-credentials: false", wf)


class DriftLintFranBas(unittest.TestCase):
    def test_grinden_i_en_tempkatalog_laser_pr_ens_migrationer(self):
        import subprocess
        import tempfile
        with tempfile.TemporaryDirectory() as tmp:
            grind, pr = Path(tmp) / "grind", Path(tmp) / "pr"
            (grind / "scripts").mkdir(parents=True)
            for n in ("drift_klassa.py", "drift_lint.py"):
                (grind / "scripts" / n).write_bytes((ROOT / "scripts" / n).read_bytes())
            (pr / "supabase" / "migrations").mkdir(parents=True)
            for f in k.MIGRATIONER.glob("02[0-9]_*.sql"):
                (pr / "supabase" / "migrations" / f.name).write_bytes(f.read_bytes())
            ny = pr / "supabase" / "migrations" / "901_x.sql"
            ny.write_text("drop trigger if exists board_ledger_caps on board_ledger;\n", encoding="utf-8")
            r = subprocess.run([sys.executable, "-I", str(grind / "scripts" / "drift_lint.py"), "--rot", str(pr),
                                str(ny)], capture_output=True, text=True, timeout=120, cwd=tmp)
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertIn("901_x.sql: BK-C", r.stdout)
            self.assertIn("befintliga triggern board_ledger_caps", r.stdout)


class BefintligaMigrationer(unittest.TestCase):
    """Klassaren mot alla filer i supabase/migrations."""

    # Filerna som klassaren släpper igenom i dag (2026-11-05). Allt annat stoppas. En ändring i klassaren eller en
    # ny fil som släpps igenom ska synas här.
    # Standardnej (granskningen av 7c2aecf): 003, 152 och 153 (revoke från authenticated på befintliga funktioner)
    # och 119 (drop constraint på befintliga tabeller) är BK-C sedan 2026-11-06. Kvar: nya tabeller med index,
    # policyer och egna rader, nya kolumner, nya inställningar och ett index på en befintlig tabell.
    # Granskningen av 98e8aeb: 012 och 129 (add column med check på befintliga tabeller) och 024 (främmande nyckel
    # med on delete cascade mot en befintlig tabell) är BK-C sedan dess.
    BK_A = {"004", "008", "009", "010", "011", "013", "015", "016", "017", "019", "020", "021",
            "022", "023", "054", "115"}
    # De som väntar på drift i dag, med orsaken som stoppar dem (131 och 222 ströks 2026-11-14).
    VANTANDE = {
        "039": "execute",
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
        r = k.klassa_fil(next(k.MIGRATIONER.glob("119_*.sql")))
        self.assertEqual(r.sjalvtester, ["zeus_selftest_mutationstest"])
        # 067 sätter request.jwt.claims i självtestet och är därför BK-C sedan 2026-11-05.
        self.assertEqual(k.klassa_fil(next(k.MIGRATIONER.glob("067_*.sql"))).klass, "BK-C")


if __name__ == "__main__":
    unittest.main()
