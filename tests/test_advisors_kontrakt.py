"""G-D. Körs av Kontrakt med unittest discover -s tests."""
import unittest

from scripts import advisors_kontrakt as a


class Advisors(unittest.TestCase):
    def test_vantar(self):
        self.assertEqual(a.kontroll(), [])

    def test_472_och_466_med_mutationer(self):
        for nr, bas, delta in [('472', (27, 0, 173, 1), (4, 0, 0, 0)),
                               ('466', (31, 0, 173, 1), (4, 0, 3, 0))]:
            with self.subTest(nr=nr):
                sql = next((a.ROT/'supabase/migrations').glob(nr+'_*.sql')).read_text()
                self.assertEqual(a.rakna(sql), (delta, []))
                rad = a.migrationsstatus.las()['driftordning'][nr]
                self.assertEqual(a.prova(nr, sql, rad, bas), [])
                self.assertTrue(a.prova(nr, sql, 'Ej i drift.', bas))
                self.assertTrue(a.prova(nr, sql, rad.replace('väntas bli ', 'väntas bli 9'), bas))
                self.assertTrue(a.prova(nr, sql, rad, (0, 0, 0, 0)))

    def test_roller_och_sokvag(self):
        sql = """create function public.f(a uuid) returns int language sql security definer
                 set search_path=public,pg_temp as $$ select 1 $$;
                 revoke all on function public.f(uuid) from public,anon,authenticated;
                 grant execute on function public.f(uuid) to authenticated;"""
        self.assertEqual(a.rakna(sql), ((0, 0, 1, 0), []))
        self.assertTrue(a.rakna(sql.replace('set search_path=public,pg_temp', ''))[1])
        self.assertTrue(a.rakna(sql.replace('to authenticated', 'to anon'))[1])
        self.assertTrue(a.rakna(sql.replace('f(uuid) from', 'f(text) from'))[1])

    def test_policy_och_kommentarer(self):
        sql = """-- create table public.fel(id int);
                 create table public.x(id int);
                 alter table public.x enable row level security;
                 /* create policy dold on public.x using(true); */"""
        self.assertEqual(a.rakna(sql)[0], (1, 0, 0, 0))
        self.assertEqual(a.rakna(sql+'create policy riktig on x using(true);')[0], (0, 0, 0, 0))
        self.assertEqual(a.rakna(sql.replace('enable', 'disable'))[0], (0, 1, 0, 0))
