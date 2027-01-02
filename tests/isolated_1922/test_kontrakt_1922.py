"""Synthetic contract adapter and acceptance tests. No production imports beyond Z021."""
from contextlib import closing
from dataclasses import asdict, replace
from datetime import datetime, timedelta
import json
import sqlite3
import unittest
from uuid import UUID

from scripts.malbevis_1922 import ny_effekt

if __package__:
    from . import test_transaktion_1922 as tx
    from .test_planbyte_1922 import A, D, K, L, M, SCHEMA, T
else:
    import test_transaktion_1922 as tx
    from test_planbyte_1922 import A, D, K, L, M, SCHEMA, T


def identity(value):
    # Synthetic stand-in for an identity resolved by the trusted database.
    if type(value) is not str:
        raise ValueError
    parsed = UUID(value)
    if not parsed.int or str(parsed) != value.lower():
        raise ValueError
    return str(parsed)


def binding(value):
    if type(value) is not int or not 1 <= value <= 2**63 - 1:
        raise ValueError
    return str(value)


def key(m):
    return m.project_id, m.mal_id, m.revision


def frozen(*records):
    return json.dumps([asdict(r) for r in records], sort_keys=True,
                      default=datetime.isoformat, allow_nan=False)


def status(c, m):
    row = c.execute("""
        SELECT g.rev,g.src,g.active,e.receipt,d.snapshot
        FROM current_goal g LEFT JOIN effects e USING(cell,goal,rev,src)
        LEFT JOIN decision d USING(cell,goal,rev)
        WHERE g.cell=? AND g.goal=?
    """, key(m)[:2]).fetchone()
    if not row or row[:3] != (m.revision, m.kallversion, 1) or row[4] != frozen(m):
        return "not_current"
    return "achieved" if row[3] is not None else "no_effect"


def submit(c, m, a, delivery, receipt, now):
    if receipt is None:
        return "missing_receipt"
    if a is None or delivery is None or m is None:
        return "missing_chain"
    try:
        builder = identity(delivery.byggare)
        reviewer = identity(receipt.granskare)
    except ValueError:
        return "invalid_identity"
    if builder == reviewer:
        return "same_identity"
    try:
        l = replace(delivery, byggare=builder,
                    levererad_kravbindning=binding(delivery.levererad_kravbindning))
        k = replace(receipt, granskare=reviewer, bindning=binding(receipt.bindning))
    except ValueError:
        return "invalid_binding"

    def check_new(conn):
        row = conn.execute("SELECT snapshot,age_seconds FROM decision "
                           "WHERE cell=? AND goal=? AND rev=?", key(m)).fetchone()
        if not row or row[0] != frozen(m):
            return "unapproved_contract"
        age = row[1]
        if type(age) is not int or age <= 0:
            return "missing_freshness_rule"
        times = (m.godkand_at, a.beslutad_at, l.klar_at, k.uppmatt_at, now)
        if not all(isinstance(t, datetime) and t.utcoffset() is not None for t in times):
            return "invalid_time"
        if m.godkand_at > a.beslutad_at:
            return "plan_predates_decision"
        if k.uppmatt_at > now:
            return "future_receipt"
        if (now - k.uppmatt_at) // timedelta(microseconds=1) > age * 1_000_000:
            return "expired_receipt"
        if not l.verifierad_390:
            return "unverified_delivery"
        if not k.kriterium_uppfyllt:
            return "criterion_failed"
        if ny_effekt(m, a, l, k, now, frozenset()) != key(m):
            return "invalid_evidence"
        live = conn.execute("SELECT chain FROM selected WHERE cell=? AND goal=? AND rev=?",
                            key(m)).fetchone()
        if live != (frozen(a, l),):
            return "superseded"
        return None

    # Compare complete evidence, never only the observation ID. No wall clock
    # or mutable current pointer is part of an already saved request.
    return tx.finish(c, key(m), m.kallversion, frozen(m, a, l, k), check_new=check_new)


# Fictional fixture IDs and limits, never defaults for a missing decision.
BUILDER = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"
REVIEWER = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
DEL = replace(L, byggare=BUILDER, levererad_kravbindning=2**63-1)
OBS = replace(K, granskare=REVIEWER, bindning=2**63-1)
NOW = T+4*D


class Contract(unittest.TestCase):
    def setUp(self):
        self.c = tx.connect()
        self.addCleanup(self.c.close)
        self.c.executescript(SCHEMA + """
        PRAGMA recursive_triggers=ON;
        CREATE TABLE decision(cell,goal,rev,snapshot,age_seconds,PRIMARY KEY(cell,goal,rev));
        CREATE TRIGGER immutable_update BEFORE UPDATE ON decision
        BEGIN SELECT RAISE(ABORT,'immutable'); END;
        CREATE TRIGGER immutable_delete BEFORE DELETE ON decision
        BEGIN SELECT RAISE(ABORT,'immutable'); END;
        CREATE TABLE selected(cell,goal,rev,chain,PRIMARY KEY(cell,goal,rev));
        """)
        self.approve(M, 60)
        self.select(A, DEL)

    def approve(self, m, age):
        self.c.execute("INSERT INTO decision VALUES(?,?,?,?,?)", (*key(m), frozen(m), age))
        self.c.execute("INSERT OR REPLACE INTO current_goal VALUES(?,?,?,?,1)",
                       (*key(m), m.kallversion))

    def select(self, a, delivery):
        normalized = replace(delivery, byggare=identity(delivery.byggare),
                             levererad_kravbindning=binding(delivery.levererad_kravbindning))
        self.c.execute("INSERT OR REPLACE INTO selected VALUES(?,?,?,?)",
                       (*key(a.mal), frozen(a, normalized)))

    def send(self, m=M, a=A, l=DEL, k=OBS, now=NOW):
        return submit(self.c, m, a, l, k, now)

    def test_decision_is_frozen(self):
        for sql in ("UPDATE decision SET age_seconds=999", "DELETE FROM decision",
                    "INSERT OR REPLACE INTO decision SELECT * FROM decision"):
            with self.assertRaises(sqlite3.IntegrityError):
                self.c.execute(sql)
        with self.assertRaises(sqlite3.IntegrityError):
            self.approve(replace(M, kallversion="B"), 90)
        self.assertEqual(self.send(m=replace(M, kriterie_sha="f"*64)), "unapproved_contract")

    def test_later_source_requires_new_plan_and_delivery(self):
        self.assertEqual(self.send(), "new")
        m = replace(M, revision=3, godkand_at=NOW, beslut_id="later", kallversion="B")
        self.approve(m, 60)
        self.assertEqual(status(self.c, M), "not_current")
        self.assertEqual(status(self.c, m), "no_effect")
        self.assertEqual(self.send(), "replay")
        old_plan = replace(A, mal=m)
        old_release = replace(DEL, arbete=old_plan)
        fresh = replace(OBS, mal=m, kallversion="B", observation_id="new", uppmatt_at=NOW+3*D)
        self.select(old_plan, old_release)
        self.assertEqual(self.send(m, old_plan, old_release, fresh, NOW+3*D), "plan_predates_decision")
        plan = replace(old_plan, plan_id="later", plan_sha="e"*64, beslutad_at=NOW+D)
        delivery = replace(DEL, arbete=plan, plan_id=plan.plan_id, plan_sha=plan.plan_sha,
                           klar_at=NOW+2*D, levererad_kravbindning=17, commit_sha="f"*40,
                           slutlig_mergad_sha="f"*40, granskad_release="f"*40)
        self.select(plan, delivery)
        self.assertEqual(self.send(m, plan, delivery, OBS, NOW+3*D), "expired_receipt")
        new = replace(fresh, plan_id=plan.plan_id, plan_sha=plan.plan_sha, bindning=17,
                      release=delivery.commit_sha)
        self.assertEqual(self.send(m, plan, delivery, new, NOW+3*D), "new")
        self.assertEqual(status(self.c, m), "achieved")
        self.assertEqual(tx.counts(self.c), (2, 2))

    def test_status_survives_reopen(self):
        self.assertEqual(status(self.c, M), "no_effect")
        self.assertEqual(self.send(k=None), "missing_receipt")
        self.assertEqual(self.send(k=replace(OBS, release="e"*40)), "invalid_evidence")
        self.assertEqual(status(self.c, M), "no_effect")
        self.assertEqual(self.send(), "new")
        self.c.execute("DELETE FROM selected")
        with closing(sqlite3.connect(":memory:", isolation_level=None)) as reopened:
            self.c.backup(reopened)
            self.assertEqual(status(reopened, M), "achieved")
            self.assertEqual(submit(reopened, M, A, DEL, OBS, NOW+99*D), "replay")
            altered = replace(OBS, release="e"*40)
            self.assertEqual(submit(reopened, M, A, DEL, altered, NOW), "conflict")
            reopened.execute("UPDATE current_goal SET active=0")
            self.assertEqual(submit(reopened, M, A, DEL, OBS, NOW), "replay")
            self.assertEqual(status(reopened, M), "not_current")
            self.assertEqual(tx.counts(reopened), (1, 1))

    def test_identity_and_binding(self):
        self.assertEqual(self.send(k=replace(OBS, granskare=BUILDER.upper())), "same_identity")
        self.assertEqual(self.send(k=replace(OBS, granskare="Byggare")), "invalid_identity")
        for value in (True, 0, -1, 2**63, "17", None, 1.5):
            self.assertEqual(self.send(k=replace(OBS, bindning=value)), "invalid_binding")
        self.assertEqual(self.send(k=replace(OBS, bindning=1)), "invalid_evidence")
        self.assertEqual(self.send(), "new")
        self.assertEqual(self.send(k=replace(OBS, granskare=REVIEWER.upper())), "replay")

    def test_freshness(self):
        self.assertEqual(self.send(now=NOW+timedelta(days=730)), "expired_receipt")
        self.assertEqual(self.send(now=NOW+timedelta(microseconds=1)), "expired_receipt")
        self.assertEqual(self.send(now=T), "future_receipt")
        self.assertEqual(self.send(), "new")
        for rev, age in enumerate((None, 0, -1), start=3):
            m = replace(M, revision=rev, beslut_id=str(rev))
            self.approve(m, age)
            self.assertEqual(self.send(m=m), "missing_freshness_rule")

    def test_selected_release_and_current_status(self):
        changed = replace(DEL, commit_sha="c"*40, slutlig_mergad_sha="c"*40,
                          granskad_release="c"*40, levererad_kravbindning=27)
        self.select(A, changed)
        self.assertEqual(self.send(), "superseded")
        self.assertEqual(status(self.c, M), "no_effect")
        self.assertEqual(tx.counts(self.c), (0, 0))
        actual = replace(OBS, release="c"*40, bindning=27)
        self.assertEqual(self.send(l=changed, k=actual), "new")
        self.select(A, DEL)
        self.assertEqual(self.send(l=changed, k=actual), "replay")
        self.assertEqual(self.send(), "conflict")
        self.assertEqual(tx.counts(self.c), (1, 1))
