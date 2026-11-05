"""Fas 2, steg 6: den statiska klassningen före drift (scripts/drift_klassa.py).

BK-A får köras av zeus-drift utan människa. Allt annat är BK-C. Proven täcker båda hållen och kör klassaren
mot alla befintliga migrationsfiler, så att en ändring i klassaren syns som en ändring i listan."""
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from scripts import drift_klassa as k  # noqa: E402


def klass(sql):
    return k.klassa_text(sql)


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


class TillatnaFall(unittest.TestCase):
    """BK-A: nya objekt, create or replace utan destruktiv SQL, självtest som rullar tillbaka."""

    def ok(self, sql):
        r = klass(sql)
        self.assertEqual(r.klass, "BK-A", r.orsaker)
        return r

    def test_ny_tabell_index_och_kommentar(self):
        self.ok("create table if not exists zeus_prov (id int primary key, ref uuid references board_projects(id)"
                " on delete cascade);\ncreate index if not exists zeus_prov_i on zeus_prov (id);\n"
                "comment on table zeus_prov is 'Prov: inget tas bort (delete) här.';")

    def test_funktion_utan_destruktiv_sql(self):
        self.ok("create or replace function zeus_prov_las(p int) returns int language sql stable as $$\n"
                "  select id from zeus_prov where id = p for update skip locked\n$$;\n"
                "revoke all on function zeus_prov_las(int) from public, anon;\n"
                "grant execute on function zeus_prov_las(int) to authenticated, service_role;")

    def test_trigger_pa_update_och_delete_ar_ingen_andring(self):
        self.ok("create or replace function zeus_prov_tg() returns trigger language plpgsql as $$\nbegin\n"
                "  if tg_op = 'DELETE' then raise exception 'zeus_spärr: får inte tas bort'; end if;\n"
                "  return new;\nend $$;\n"
                "create trigger zeus_prov_tg before update or delete on zeus_prov for each row execute function"
                " zeus_prov_tg();")

    def test_insert_on_conflict_do_nothing(self):
        self.ok("insert into zeus_prov (id) values (1) on conflict (id) do nothing;")

    def test_sjalvtest_med_delete_i_aterrullad_del(self):
        r = self.ok(sjalvtest())
        self.assertEqual(r.sjalvtester, ["zeus_selftest_prov"])

    def test_sjalvtest_med_flera_aterrullade_block(self):
        sql = sjalvtest("update zeus_prov set id = 2;", "begin\n delete from zeus_prov;\n"
                        " raise exception 'zeus_selftest_rollback';\n exception when others then null;\n end;")
        self.ok(sql)

    def test_sjalvtest_med_if_loop_och_case_i_aterrullad_del(self):
        self.ok(sjalvtest("for i in 1..2 loop\n if i = 1 then delete from zeus_prov; elsif i = 2 then"
                          " update zeus_prov set id = case when id > 1 then 1 else 2 end; end if;\n"
                          " exit when i = 2;\n end loop;\n case msg when 'x' then null; else null; end case;\n"
                          " return next;"))

    def test_dollarcitat_med_egen_tagg_och_strangar(self):
        self.ok("create or replace function zeus_prov_t() returns text language plpgsql as $f$\nbegin\n"
                "  return 'it''s $$ not a quote' || E'\\' delete' || $x$ text $x$;\nend $f$;")

    def test_installningsrad_som_loggas_ar_undantaget(self):
        self.ok("update zeus_installningar set varde = '5' where nyckel = 'ide.antal_forslag';\n"
                "insert into zeus_sjalvandring (vad, nyckel, fran, till, motivering) values"
                " ('kontext', 'ide.antal_forslag', '3', '5', 'Prov: fler förslag per vecka.');")


class StoppadeFall(unittest.TestCase):
    """BK-C: destruktiv SQL utanför återrullade självtester, C-listan och allt som inte går att tolka."""

    def stopp(self, sql, ord_=None):
        r = klass(sql)
        self.assertEqual(r.klass, "BK-C", sql)
        if ord_:
            self.assertTrue(any(ord_ in o for o in r.orsaker), r.orsaker)
        return r

    def test_destruktiva_satser_pa_oversta_nivan(self):
        for sql, ord_ in (("drop table zeus_prov;", "drop"),
                          ("drop function if exists zeus_prov();", "drop"),
                          ("drop policy if exists p on zeus_prov;", "drop"),
                          ("delete from zeus_prov where id = 1;", "delete"),
                          ("truncate zeus_prov;", "truncate"),
                          ("update zeus_prov set id = 1 where id = 2;", "update"),
                          ("merge into zeus_prov using x on true when matched then delete;", "merge"),
                          ("alter table zeus_prov drop column id;", "drop"),
                          ("alter table zeus_prov drop constraint if exists c;", "drop"),
                          ("alter table zeus_prov alter column id drop not null;", "drop"),
                          ("alter table zeus_prov rename to zeus_prov2;", "rename"),
                          ("alter table zeus_prov rename column id to nr;", "rename"),
                          ("alter table zeus_prov alter column id type bigint;", "type"),
                          ("revoke select on zeus_prov from service_role;", "service_role"),
                          ("revoke execute on function zeus_prov() from service_role;", "service_role"),
                          ("insert into zeus_prov (id) values (1) on conflict (id) do update set id = 2;",
                           "on conflict")):
            with self.subTest(sql=sql):
                self.stopp(sql, ord_)

    def test_destruktiv_sql_i_vanlig_funktionskropp(self):
        for inne in ("delete from zeus_prov;", "update zeus_prov set id = 1;", "truncate zeus_prov;",
                     "insert into zeus_prov values (1) on conflict (id) do update set id = 2;",
                     "execute format('delete from %I', 'zeus_prov');", "execute 'drop table zeus_prov';",
                     "execute v_sql;"):
            with self.subTest(inne=inne):
                self.stopp("create or replace function zeus_prov_f() returns void language plpgsql as $$\n"
                           "declare v_sql text;\nbegin\n  %s\nend $$;" % inne)

    def test_destruktiv_sql_dold_i_inre_dollarcitat(self):
        self.stopp("create or replace function zeus_prov_f() returns void language plpgsql as $yttre$\nbegin\n"
                   "  execute $inre$ delete from zeus_prov $inre$;\nend $yttre$;", "dynamisk")

    def test_do_block_kor_direkt(self):
        self.stopp("do $$ begin delete from zeus_prov; end $$;", "do-blocket")
        self.stopp("do $$ begin perform zeus_rensa(); end $$;", "anropar")

    def test_sjalvtest_delete_utanfor_aterrullningen(self):
        self.stopp(sjalvtest(efter="delete from zeus_prov;"), "utanför")

    def test_sjalvtest_delete_i_exception_avsnittet(self):
        sql = SJALVTEST.replace("if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;",
                                "delete from zeus_prov;") % ("null;", "")
        self.stopp(sql, "utanför")

    def test_sjalvtest_raise_i_if_rullar_inte_alltid_tillbaka(self):
        sql = sjalvtest("delete from zeus_prov;\n if msg is null then raise exception 'zeus_selftest_rollback';"
                        " end if;\n null;")
        sql = sql.replace("    raise exception 'zeus_selftest_rollback';\n  exception",
                          "  exception", 1)
        self.stopp(sql)

    def test_sjalvtest_med_return_fore_raise(self):
        self.stopp(sjalvtest("delete from zeus_prov;\n return;"), "return")

    def test_sjalvtest_utan_rollback_eller_med_fel_namn(self):
        self.stopp(sjalvtest().replace("zeus_selftest_rollback", "annat"), "delete")
        self.stopp(sjalvtest().replace("zeus_selftest_prov", "zeus_prov_rensa"), "delete")

    def test_raise_som_inte_ar_sista_satsen(self):
        sql = sjalvtest().replace("raise exception 'zeus_selftest_rollback';",
                                  "raise exception 'zeus_selftest_rollback';\n    delete from zeus_prov;")
        self.stopp(sql, "sista")

    def test_c_listan(self):
        for sql, ord_ in (
                ("alter table zeus_prov enable row level security;", "row level security"),
                ("alter table zeus_prov disable row level security;", "row level security"),
                ("create policy p on zeus_prov for select to authenticated using (true);", "policy"),
                ("alter policy p on zeus_prov using (false);", "policy"),
                ("grant select on zeus_prov to authenticated;", "authenticated"),
                ("grant select on table zeus_prov to anon;", "anon"),
                ("grant execute on function zeus_prov() to anon;", "anon"),
                ("insert into zeus_installningar (nyckel, varde) values ('budget.manadstak_totalt_sek', '3000');",
                 "budget"),
                ("create or replace function zeus_prov() returns int language sql as $$ select 1 $$;\n"
                 "comment on function zeus_prov() is 'x';\n"
                 "select zeus_installning('nodstopp');", "nodstopp"),
                ("create or replace function zeus_ddl_vakt() returns event_trigger language plpgsql as $$ begin"
                 " null; end $$;", "ddl_vakt"),
                ("create or replace function zeus_prov() returns void language plpgsql as $$ begin"
                 " perform set_config('zeus.byggorder_fn', '1', true); end $$;", "byggorder_fn"),
                ("create or replace function zeus_prov() returns void language sql as $$ select zeus_merge_vakt()"
                 " $$;", "merge_vakt"),
                ("create or replace function public.is_admin() returns boolean language sql as $$ select true $$;",
                 "is_admin"),
                ("create event trigger e on ddl_command_end execute function zeus_prov();", "event"),
                ("create or replace function zeus_prov() returns int language sql as $$"
                 " select zeus_forsok_tak(null) $$;", "tak"),
                ("create or replace function zeus_prov() returns void language plpgsql as $$ begin"
                 " perform zeus_eskalera(null); end $$;", "eskal"),
                ("create or replace function zeus_prov() returns void language plpgsql as $$ begin"
                 " perform zeus_projekt_start_guard(); end $$;", "zeus_projekt_start_guard"),
                ("create or replace function zeus_prov() returns void language plpgsql as $$ begin"
                 " update zeus_installningar set varde = '9' where nyckel = 'bygge.order_max_sek'; end $$;",
                 "order_max_sek"),
                ("update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';\n"
                 "insert into zeus_sjalvandring (vad, nyckel, fran, till, motivering) values"
                 " ('kontext', 'nodstopp', 'false', 'true', 'Prov: nödstopp.');", "nodstopp"),
                ("create or replace function zeus_prov() returns uuid language sql as $$ select id from auth.users"
                 " limit 1 $$;", "auth")):
            with self.subTest(sql=sql):
                self.stopp(sql, ord_)

    def test_installningsundantaget_kraver_logg_och_en_nyckel(self):
        self.stopp("update zeus_installningar set varde = '5' where nyckel = 'ide.antal_forslag';", "update")
        self.stopp("update zeus_installningar set varde = '5' where nyckel like 'ide.%';\n"
                   "insert into zeus_sjalvandring (vad, nyckel, fran, till, motivering) values"
                   " ('kontext', 'ide.%', '3', '5', 'Prov: fler förslag per vecka.');", "update")

    def test_otolkbart_och_otransaktionellt(self):
        for sql in ("create function zeus_prov() returns int language sql as $$ select 1;",
                    "select 'oavslutad;", "/* kommentar /* nästlad */ utan slut",
                    "create function zeus_prov() returns int language sql begin atomic select 1; end;",
                    "create index concurrently zeus_prov_i on zeus_prov (id);",
                    "commit;", "begin;", "set role postgres;", "reset role;", "vacuum zeus_prov;",
                    "create or replace procedure zeus_prov() language plpgsql as $$ begin commit; end $$;",
                    "copy zeus_prov from '/tmp/x';", "call zeus_prov();", "lock table zeus_prov;",
                    "select zeus_rensa_allt();", "select cron.unschedule('zeus-merge-vakt');",
                    "select cron.schedule('j', '* * * * *', $$ delete from zeus_prov $$);",
                    "select * into zeus_kopia from zeus_prov;", "with x as (delete from zeus_prov returning 1)"
                    " select 1;"):
            with self.subTest(sql=sql):
                self.stopp(sql)

    def test_kommentarer_doljer_inte_kod_och_raknas_inte(self):
        self.assertEqual(klass("-- drop table zeus_prov;\n/* delete from zeus_prov; */\ncreate table zeus_prov"
                               " (id int);").klass, "BK-A")
        self.stopp("create table zeus_prov (id int); -- slut\ndrop table zeus_prov;", "drop")


class BefintligaMigrationer(unittest.TestCase):
    """Klassaren mot alla filer i supabase/migrations."""

    # Filerna som klassaren släpper igenom i dag (2026-11-05). Allt annat stoppas. En ändring i klassaren eller en
    # ny fil som släpps igenom ska synas här.
    BK_A = {"002", "003", "004", "011", "012", "015", "019", "020", "037", "048", "080", "104", "115", "129",
            "179", "191"}
    # De som väntar på drift i dag, med orsaken som stoppar dem.
    VANTANDE = {
        "039": "delete from",
        "131": "update",
        "222": "budget",
        "225": "drop",
        "234": "budget",
    }

    def test_alla_filer_klassas_utan_undantag(self):
        filer = sorted(k.MIGRATIONER.glob("[0-9][0-9][0-9]_*.sql"))
        self.assertGreater(len(filer), 200)
        resultat = {f.name[:3]: k.klassa_fil(f) for f in filer}
        bk_a = {nr for nr, r in resultat.items() if r.klass == "BK-A" and int(nr) <= 234}
        self.assertEqual(bk_a, self.BK_A)
        for r in resultat.values():
            self.assertFalse(any("går inte att tolka" in o for o in r.orsaker), (r.fil, r.orsaker))

    def test_vantande_migrationer_stoppas_med_ratt_orsak(self):
        for nr, ord_ in self.VANTANDE.items():
            with self.subTest(nr=nr):
                f = next(k.MIGRATIONER.glob(nr + "_*.sql"))
                r = k.klassa_fil(f)
                self.assertEqual(r.klass, "BK-C")
                self.assertTrue(any(ord_ in o for o in r.orsaker), r.orsaker)

    def test_kanda_destruktiva_och_c_migrationer_stoppas(self):
        # 217 (larmen), 057/059 (ägarspärrar), 146/177 (taken) och 203 (F36) är aldrig BK-A.
        for nr in ("057", "059", "146", "177", "203", "212", "217"):
            with self.subTest(nr=nr):
                self.assertEqual(k.klassa_fil(next(k.MIGRATIONER.glob(nr + "_*.sql"))).klass, "BK-C")

    def test_sjalvtester_hittas(self):
        r = k.klassa_fil(next(k.MIGRATIONER.glob("191_*.sql")))
        self.assertEqual(r.sjalvtester, ["zeus_selftest_search_path_konstanter"])


if __name__ == "__main__":
    unittest.main()
