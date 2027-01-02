"""From repository root:
python3 -B -m unittest discover -s tests/isolated_1922 -p test_planbyte_1922.py

Synthetic design test. Both plans individually pass the isolated validator.
The current plan is checked inside the transaction only for a new effect.
"""
from contextlib import closing
from concurrent.futures import ThreadPoolExecutor
from threading import Event
import sqlite3
if __package__:
    from . import test_transaktion_1922 as tx
else:
    import test_transaktion_1922 as tx
from dataclasses import replace
from datetime import datetime, timedelta, timezone
import unittest

from scripts.malbevis_1922 import Arbete, Leverans, Mal, Matkvitto, ny_effekt


T = datetime(2027, 1, 1, tzinfo=timezone.utc)
D = timedelta(minutes=1)
M = Mal("cell-a", "mal", 2, "beslut-2", T, "A@1", "a"*64, 3, "b"*64)
A = Arbete(M, "plan", "c"*64, T+D)
L = Leverans(A, M.project_id, A.plan_id, A.plan_sha, M.kravversion, M.kravhash,
             "fryst", "d"*40, "d"*40, "d"*40, T+2*D, "byggare", True)
K = Matkvitto(M, A.plan_id, A.plan_sha, L.levererad_kravbindning, L.commit_sha,
              M.kallversion, "obs", T+3*D, "oberoende", True)



SCHEMA = """
        CREATE TABLE current_goal(cell TEXT,goal TEXT,rev INTEGER,src TEXT,active INTEGER,
                                  PRIMARY KEY(cell,goal)) WITHOUT ROWID;
        CREATE TABLE effects(cell TEXT,goal TEXT,rev INTEGER,src TEXT,receipt TEXT,
                             PRIMARY KEY(cell,goal,rev)) WITHOUT ROWID;
        CREATE TABLE events(cell TEXT,goal TEXT,rev INTEGER);
        CREATE TABLE live_plan(cell,goal,rev,plan,sha,binding,release,
                               PRIMARY KEY(cell,goal,rev));
        CREATE TABLE checked(receipt PRIMARY KEY,cell,goal,rev,plan,sha,binding,release);
"""

def current(c, key, receipt):
    match = c.execute("""
        SELECT 1 FROM checked JOIN live_plan USING(cell,goal,rev,plan,sha,binding,release)
        WHERE receipt=? AND cell=? AND goal=? AND rev=?
    """, (receipt, *key)).fetchone()
    return None if match else "superseded"


class PlanChange(unittest.TestCase):
    def race(self, guarded, commit):
        a2 = replace(A, plan_id="plan2", plan_sha="e"*64)
        l2 = replace(L, arbete=a2, plan_id=a2.plan_id, plan_sha=a2.plan_sha,
                     levererad_kravbindning="new", commit_sha="f"*40,
                     slutlig_mergad_sha="f"*40, granskad_release="f"*40)
        k2 = replace(K, plan_id=a2.plan_id, plan_sha=a2.plan_sha,
                     bindning="new", release="f"*40, observation_id="new-obs")
        key = (M.project_id, M.mal_id, M.revision)
        with closing(tx.connect()) as c:
            c.executescript(SCHEMA)
            c.execute("INSERT INTO current_goal VALUES (?,?,?,?,1)", (*key, M.kallversion))
            for a, delivery, k in [(A, L, K), (a2, l2, k2)]:
                self.assertEqual(ny_effekt(M, a, delivery, k, T+4*D, frozenset()), key)
                c.execute("INSERT INTO checked VALUES (?,?,?,?,?,?,?,?)",
                          (k.observation_id, *key, k.plan_id, k.plan_sha, k.bindning, k.release))
            self.assertIsNone(ny_effekt(M, a2, l2, K, T+4*D, frozenset()))
            c.execute("INSERT INTO live_plan VALUES (?,?,?,?,?,?,?)",
                      (*key, A.plan_id, A.plan_sha, K.bindning, K.release))

            def apply(conn, receipt):
                check = (lambda db: current(db, key, receipt)) if guarded else None
                return tx.finish(conn, key, M.kallversion, receipt, check_new=check)

            locked, resume = Event(), Event()

            def old_writer():
                with closing(tx.connect()) as w:
                    with self.assertRaises(sqlite3.OperationalError) as err:
                        apply(w, K.observation_id)
                    self.assertEqual(err.exception.sqlite_errorcode & 255, sqlite3.SQLITE_LOCKED)
                    locked.set()
                    self.assertTrue(resume.wait(5))
                    return apply(w, K.observation_id)

            c.execute("BEGIN IMMEDIATE")
            c.execute("UPDATE live_plan SET plan=?,sha=?,binding=?,release=? "
                      "WHERE cell=? AND goal=? AND rev=?",
                      (k2.plan_id, k2.plan_sha, k2.bindning, k2.release, *key))
            with ThreadPoolExecutor(1) as pool:
                future = pool.submit(old_writer)
                try:
                    self.assertTrue(locked.wait(5))
                    if commit:
                        c.commit()
                    else:
                        c.rollback()
                finally:
                    resume.set()
                first = future.result()
            second = apply(c, k2.observation_id)
            self.assertEqual(tx.counts(c), (1, 1))
            self.assertEqual(c.execute("SELECT * FROM events").fetchone(), key)
            return first, second, c.execute("SELECT receipt FROM effects").fetchone()[0]

    def test_negative_control_old_plan_wins_without_guard(self):
        self.assertEqual(self.race(False, True), ("new", "conflict", "obs"))

    def test_committed_plan_wins(self):
        self.assertEqual(self.race(True, True), ("superseded", "new", "new-obs"))

    def test_rollback_preserves_original_plan(self):
        self.assertEqual(self.race(True, False), ("new", "conflict", "obs"))

    def test_lost_response_then_new_plan_and_revision(self):
        key = (M.project_id, M.mal_id, M.revision)
        with closing(tx.connect()) as c:
            c.executescript(SCHEMA)
            c.execute("INSERT INTO current_goal VALUES (?,?,?,?,1)", (*key, M.kallversion))
            plan = (*key, A.plan_id, A.plan_sha, K.bindning, K.release)
            c.execute("INSERT INTO live_plan VALUES (?,?,?,?,?,?,?)", plan)
            c.execute("INSERT INTO checked VALUES (?,?,?,?,?,?,?,?)", (K.observation_id, *plan))

            def submit():
                return tx.finish(c, key, M.kallversion, K.observation_id,
                                 check_new=lambda db: current(db, key, K.observation_id))

            submit()  # answer lost
            c.execute("UPDATE live_plan SET plan='replacement'")
            self.assertEqual(current(c, key, K.observation_id), "superseded")
            self.assertEqual(submit(), "replay")
            c.execute("UPDATE current_goal SET rev=rev+1")
            self.assertEqual(submit(), "replay")
            self.assertEqual(tx.counts(c), (1, 1))
