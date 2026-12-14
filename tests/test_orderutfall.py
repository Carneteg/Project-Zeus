"""Kör själva SELECT-frågan på en liten lokal relationsfixtur."""
from pathlib import Path
import sqlite3
import unittest


SQL = (Path(__file__).resolve().parents[1] / "scripts/prov/orderutfall.sql").read_text()


class Orderutfall(unittest.TestCase):
    def setUp(self):
        self.db = sqlite3.connect(":memory:")
        self.addCleanup(self.db.close)
        self.db.executescript("""
        ATTACH ':memory:' AS public;
        CREATE TABLE public.zeus_byggorder
          (id, project_id, plan_id, del_nr, forsok, status, created_at, head_sha, verifierad_sha, pr_nummer);
        CREATE TABLE public.zeus_projekt_leveranskvitton
          (order_id, project_id, nyckel, status, klar_at, head_sha, granskad_sha, pr_nummer);
        INSERT INTO public.zeus_byggorder VALUES
          ('a','p','plan',1,0,'underkand',1,'x','x',1),
          ('b','p','plan',1,1,'godkand',2,'y','y',2),
          ('c','p','plan',2,0,'byggs',3,NULL,NULL,NULL),
          ('d','p','plan',3,0,'stoppad',3,NULL,NULL,NULL),
          ('e','q','plan2',1,0,'godkand',2,'y','y',2);
        INSERT INTO public.zeus_projekt_leveranskvitton VALUES
          ('b','p','k','klar',3,'y','y',2);
        """)

    def rows(self, start=1, end=4):
        return {r[2]: r[-1] for r in self.db.execute(SQL, {"1": "p", "2": start, "3": end})}

    def test_latest_and_scope(self):
        self.assertEqual(self.rows(), {"b": "tekniskt_kvitto", "c": "vantar", "d": "misslyckad"})

    def test_interval(self):
        self.assertEqual(self.rows(end=3), {"b": "okant"})
        self.assertNotIn("b", self.rows(start=2))
        self.assertEqual(self.rows(start=4), {})

    def test_bad_evidence(self):
        for field in ("project_id", "order_id", "head_sha", "granskad_sha", "pr_nummer", "status", "klar_at"):
            with self.subTest(field=field):
                self.db.execute("SAVEPOINT one")
                self.db.execute(f"UPDATE public.zeus_projekt_leveranskvitton SET {field}=NULL")
                self.assertEqual(self.rows()["b"], "okant")
                self.db.execute("ROLLBACK TO one")
                self.db.execute("RELEASE one")
