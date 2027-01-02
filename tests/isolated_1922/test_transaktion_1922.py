"""Run: python3 -I -B test_transaktion_1922.py

Synthetic SQLite design test only. No Zeus imports, environment settings,
external services, disk database or production data. Not a PostgreSQL test.
The current pointer models an already approved revision. Evidence validation
and immutable storage of the full contract are separate responsibilities.
The child process receives a serialized snapshot, not a crash recovery log.
"""
import sqlite3 as db
import subprocess
import sys
import unittest
from threading import Event
from concurrent.futures import ThreadPoolExecutor
from contextlib import closing

if not __debug__:
    raise RuntimeError("Run without -O")
uri = "file:local1922?mode=memory&cache=shared"

def connect():
    return db.connect(uri, uri=True, isolation_level=None, timeout=0)

def finish(c, key, source, receipt, pause=None, abort=False, unsafe=False, check_new=None):
    c.execute("BEGIN IMMEDIATE")
    try:
        # Serialized writer. Replay is historical, not permission for new work.
        old = c.execute("SELECT src,receipt FROM effects WHERE cell=? AND goal=? AND rev=?",
                        key).fetchone()
        if old is not None:
            c.rollback()
            return "replay" if old == (source, receipt) else "conflict"
        row = c.execute("SELECT rev,src,active FROM current_goal WHERE cell=? AND goal=?",
                        key[:2]).fetchone()
        if not unsafe and row != (key[2], source, 1):
            c.rollback()
            return "stale"
        if check_new:
            rejection = check_new(c)
            if rejection is not None:
                c.rollback()
                return rejection
        c.execute("INSERT INTO effects VALUES(?,?,?,?,?)", (*key, source, receipt))
        if pause:
            pause()
        if abort:
            raise ValueError("interrupt before event")
        c.execute("INSERT INTO events VALUES(?,?,?)", key)
        c.commit()
        return "new"
    except BaseException:
        c.rollback()
        raise

def counts(c):
    return tuple(c.execute("SELECT count(*) FROM " + t).fetchone()[0]
                 for t in ("effects", "events"))

A = ("A", "g", 1)
B = ("B", "g", 1)

def restart(image):
    with closing(db.connect(":memory:", isolation_level=None)) as c:
        c.deserialize(image)
        assert c.execute("PRAGMA integrity_check").fetchone() == ("ok",)
        assert counts(c) == (2, 2)
        assert finish(c, B, "X", "b") == "replay"
        assert finish(c, A, "X", "a") == "replay"
        assert counts(c) == (2, 2)
        print("restored image: integrity ok, replay and revocation retained", counts(c))

def main(child=True):
    print("SQLite", db.sqlite_version, flush=True)
    with closing(connect()) as c:
        c.executescript("""
        CREATE TABLE current_goal(cell TEXT,goal TEXT,rev INTEGER,src TEXT,active INTEGER,
                                  PRIMARY KEY(cell,goal)) WITHOUT ROWID;
        CREATE TABLE effects(cell TEXT,goal TEXT,rev INTEGER,src TEXT,receipt TEXT,
                             PRIMARY KEY(cell,goal,rev)) WITHOUT ROWID;
        CREATE TABLE events(cell TEXT,goal TEXT,rev INTEGER);
        INSERT INTO current_goal VALUES('A','g',1,'X',1),('B','g',1,'X',1);
        """)
        held, collided, done = Event(), Event(), Event()
        def pause():
            held.set()
            assert collided.wait(5)
        def first():
            with closing(connect()) as w:
                try:
                    return finish(w, A, "X", "a", pause)
                finally:
                    done.set()
        def second():
            with closing(connect()) as w:
                assert held.wait(5)
                try:
                    finish(w, A, "X", "a")
                    raise AssertionError("writer passed open transaction")
                except db.OperationalError as e:
                    assert (e.sqlite_errorcode & 255) in (db.SQLITE_LOCKED, db.SQLITE_BUSY)
                    lock = e.sqlite_errorname
                finally:
                    collided.set()
                assert done.wait(5)
                return lock, finish(w, A, "X", "a")
        with ThreadPoolExecutor(2) as pool:
            one, two = pool.submit(first), pool.submit(second)
            assert one.result() == "new" and two.result()[1] == "replay"
            assert counts(c) == (1, 1)
            print("concurrent", one.result(), two.result(), counts(c))
        assert finish(c, A, "X", "other") == "conflict"
        assert finish(c, A, "Y", "a") == "conflict"
        assert counts(c) == (1, 1)
        try:
            finish(c, B, "X", "b", abort=True)
        except ValueError as e:
            assert str(e) == "interrupt before event"
        else:
            raise AssertionError("fault not raised")
        assert counts(c) == (1, 1)
        print("conflict, wrong source and rollback", counts(c))
        finish(c, B, "X", "b")  # discard acknowledgement
        with closing(connect()) as retry:
            assert finish(retry, B, "X", "b") == "replay"
        assert counts(c) == (2, 2)
        print("lost ack and independent cell", counts(c))
        c.execute("UPDATE current_goal SET rev=2,src='Y' WHERE cell='A'")
        assert finish(c, A, "X", "a") == "replay"
        old = ("A", "g", 2)
        c.execute("UPDATE current_goal SET rev=3,src='X' WHERE cell='A'")
        assert finish(c, old, "Y", "old") == "stale"
        assert finish(c, A, "X", "a") == "replay"
        assert finish(c, ("A","g",3), "Y", "wrong-source") == "stale"
        c.execute("UPDATE current_goal SET active=0 WHERE cell='A'")
        assert finish(c, ("A","g",3), "X", "revoked") == "stale"
        assert counts(c) == (2, 2)
        assert c.execute("SELECT * FROM events ORDER BY cell").fetchall() == [A, B]
        assert c.execute("SELECT receipt FROM effects ORDER BY cell").fetchall() == [("a",), ("b",)]
        print("revision change, X-Y-X, revocation", counts(c), flush=True)
        with closing(db.connect(":memory:")) as copy:
            c.backup(copy)
            image = copy.serialize()
    if child:
        subprocess.run([*sys.orig_argv, "restart"], input=image, check=True)
    else:
        restart(image)
    with closing(db.connect(":memory:", isolation_level=None)) as negative:
        negative.deserialize(image)
        assert finish(negative, old, "Y", "old", unsafe=True) == "new"
        assert counts(negative) == (3, 3)
        print("negative: uniqueness alone accepted stale rev 2", counts(negative))


class Transaction(unittest.TestCase):
    def test_transactions(self):
        main(child=False)


if __name__ == "__main__":
    if sys.argv[1:] == ["restart"]:
        restart(sys.stdin.buffer.read())
    else:
        main()
