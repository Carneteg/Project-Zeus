"""Skydds- och integrationskontrakt. De riktiga datafallen körs i PG16 via rolltexter_452.sh."""
from pathlib import Path
import re
import unittest

REPO = Path(__file__).resolve().parents[1]
SQL = (REPO / "supabase/migrations/510_gemensamma_lardomar.sql").read_text()
ROLLBACK = (REPO / "supabase/rollback/510_gemensamma_lardomar.sql").read_text()


class Migration510(unittest.TestCase):
    def test_endast_nya_objekt_utan_api_grants(self):
        names = re.findall(r"^create function public\.(\w+)\(", SQL, re.M | re.I)
        self.assertEqual(len(names), 8)
        for name in names:
            self.assertRegex(SQL, rf"revoke all on function public\.{name}\([^)]*\) from public, anon, authenticated, service_role;")
            self.assertRegex(ROLLBACK, rf"drop function if exists public\.{name}\(")
        self.assertNotRegex(SQL, r"(?im)^\s*(create or replace|grant|drop|create trigger)\b")
        self.assertNotRegex(SQL.lower(), r"\bsecurity definer\b")
        self.assertIn("enable row level security", SQL)
        self.assertIn("revoke all on public.zeus_lardom_belagg_510 from public, anon, authenticated, service_role;", SQL)

    def test_endast_fast_delning_utan_kallfalt(self):
        body = SQL.split("as $gemensamma$", 1)[1].split("$gemensamma$;", 1)[0]
        self.assertIn("select s.kod, public.zeus_lardom_regel_510(s.kod)", body)
        self.assertIn("s.projekt_antal >= 2", body)
        self.assertNotRegex(body, r"\b(forsok_id|project_id|utfall|sammanfattning|task_id|provider|model|kostnad_sek)\b")
        self.assertIn("count(distinct k.projekt), count(distinct k.order_id)", SQL)
        self.assertIn("where b.aktiv and b.kod=k.kod", SQL)

    def test_inget_kallinnehall_eller_omskrivna_historiska_funktioner(self):
        self.assertNotRegex(SQL, r"(?im)^\s*(insert into|update|delete from|alter table)\s+public\.(zeus_byggorder|zeus_byggplaner|agent_tasks|zeus_forsok)\b")
        self.assertIn("on conflict (forsok_id) do nothing", SQL)
        self.assertIn("and f.testfall is false", SQL)
        self.assertIn("and o.project_id <> public.zeus_rokprov_projekt()", SQL)
        self.assertIn("and not exists (select from public.zeus_rokprov r where r.project_id=o.project_id)", SQL)
        self.assertIn("and o.project_id <> 'c0a80343-7f3b-4d2e-9b1a-343000000001'::uuid", SQL)
        self.assertIn("p.projektklass in ('prov','intakt')", SQL)
        self.assertIn("and t.status <> 'done_test'", SQL)
        self.assertIn("510 kräver 466:s projektklass", SQL)
        self.assertIn("o.project_id=f.project_id", SQL)
        self.assertIn("b.project_id=o.project_id", SQL)
        self.assertIn("t.projekt_id=o.project_id", SQL)
        self.assertIn("510: återställning stoppad; privata belägg måste bevaras", ROLLBACK)


if __name__ == "__main__":
    unittest.main()
