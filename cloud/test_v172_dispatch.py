"""Migration 172 adapter (cloud/v172_dispatch.py) against docs/cloud/KOKOPPLAD-START.md.

zeus_moln_start before claim; stopped before start ends without zeus_moln_klar; zeus_moln_klar always
runs afterwards; a task that was never claimed ends as ('avbruten', 'ej_claimad') so it is requested
again for the same attempt.
"""
from pathlib import Path
import importlib.util
import os
import sys
import types
import unittest
from unittest.mock import patch

REPO = Path(__file__).resolve().parents[1]
sys.modules.setdefault("supabase", types.SimpleNamespace(create_client=None))
spec = importlib.util.spec_from_file_location("v172_dispatch", REPO / "cloud" / "v172_dispatch.py")
d = importlib.util.module_from_spec(spec)
spec.loader.exec_module(d)

KORNING = "11111111-1111-4111-8111-111111111111"
TASK = "22222222-2222-4222-8222-222222222222"


class FakeQuery:
    def __init__(self, db, name):
        self.db, self.name = db, name

    def select(self, *_):
        return self

    def eq(self, *_):
        return self

    def execute(self):
        if self.db.read_fails:
            raise RuntimeError("read failed")
        state = self.db.states.pop(0) if len(self.db.states) > 1 else self.db.states[0]
        return types.SimpleNamespace(data=[state] if state else [])


class FakeRpc:
    def __init__(self, db, name, args):
        self.db, self.name, self.args = db, name, args

    def execute(self):
        self.db.calls.append((self.name, self.args))
        return types.SimpleNamespace(data=self.db.started if self.name == "zeus_moln_start" else {})


class FakeDb:
    def __init__(self, started=TASK, states=None, read_fails=False):
        self.started, self.calls, self.read_fails = started, [], read_fails
        self.states = states or [{"status": "pending", "forsok": 0, "claimed_by": None},
                                 {"status": "completed", "forsok": 0, "claimed_by": "zeus-cloud"}]

    def rpc(self, name, args):
        return FakeRpc(self, name, args)

    def table(self, name):
        return FakeQuery(self, name)


class FakeChild:
    def __init__(self, code=0, raises=None):
        self.code, self.raises, self.terminated = code, raises, False

    def wait(self, timeout=None):
        if self.raises:
            exc, self.raises = self.raises, None
            raise exc
        return self.code

    def poll(self):
        return None if not self.terminated else self.code

    def terminate(self):
        self.terminated = True

    def kill(self):
        self.terminated = True


ENV = {"ZEUS_KORNING_ID": KORNING, "GITHUB_RUN_ID": "4242", "SUPABASE_URL": "https://x.supabase.co",
       "SUPABASE_SERVICE_ROLE_KEY": "test-only"}


def kor(db, child=None, env=ENV):
    child = child or FakeChild()
    with patch.dict(os.environ, env, clear=False), \
            patch.object(d, "create_client", lambda *_: db), \
            patch.object(d.subprocess, "Popen", lambda *a, **k: child) as _, \
            patch.object(d.signal, "signal", lambda *_: None):
        return d.main(), child


def klar(db):
    return [a for n, a in db.calls if n == "zeus_moln_klar"]


class V172Dispatch(unittest.TestCase):
    def test_start_comes_first_with_the_exact_run_and_the_task_is_targeted(self):
        db = FakeDb()
        seen = {}
        with patch.dict(os.environ, ENV, clear=False), patch.object(d, "create_client", lambda *_: db), \
                patch.object(d.signal, "signal", lambda *_: None), \
                patch.object(d.subprocess, "Popen", lambda cmd, env: seen.update(env=env) or FakeChild()):
            self.assertEqual(d.main(), 0)
        self.assertEqual(db.calls[0], ("zeus_moln_start", {"p_korning": KORNING, "p_github_run_id": 4242}))
        self.assertEqual(seen["env"]["ZEUS_TARGET_TASK_ID"], TASK)
        self.assertEqual([(a["p_utfall"], a["p_orsak"]) for a in klar(db)], [("klar", None)])

    def test_stopped_before_start_ends_without_claim_and_without_klar(self):
        db = FakeDb(started=None)
        code, _ = kor(db)
        self.assertEqual(code, 0)
        self.assertEqual([n for n, _ in db.calls], ["zeus_moln_start"])

    def test_a_runtime_failure_after_claim_is_misslyckad(self):
        db = FakeDb(states=[{"status": "pending", "forsok": 0, "claimed_by": None},
                            {"status": "failed", "forsok": 0, "claimed_by": "zeus-cloud"}])
        code, _ = kor(db, FakeChild(code=2))
        self.assertEqual(code, 2)
        self.assertEqual([(a["p_utfall"], a["p_orsak"]) for a in klar(db)], [("misslyckad", "runtime_fel")])

    def test_zero_exit_does_not_hide_a_failed_task(self):
        db = FakeDb(states=[
            {"status": "pending", "forsok": 0, "claimed_by": None},
            {"status": "failed", "forsok": 0, "claimed_by": "zeus-cloud",
             "error": "växeln HTTP 409 ingen_modell"},
        ])
        code, _ = kor(db, FakeChild(code=0))
        self.assertEqual(code, 0)
        self.assertEqual(
            [(a["p_utfall"], a["p_orsak"]) for a in klar(db)],
            [("misslyckad", "ingen_kompatibel_modell")],
        )

    def test_failure_evidence_is_mapped_to_stable_non_secret_reasons(self):
        cases = [
            ({"status": "failed", "error": "ingen_modell: provider body"}, "ingen_kompatibel_modell"),
            ({"status": "failed", "error": "underlag_otillgangligt: token x"}, "underlag_otillgangligt"),
            ({"status": "failed", "error": "Agenten blev inte godkänd i verifieringen"}, "verifiering_underkand"),
            ({"status": "failed", "error": "leverantor_fel: secret body"}, "leverantor_fel"),
            ({"status": "cancelled", "result": "avbrottskontroll kunde inte läsas"}, "avbrottskontroll_fel"),
        ]
        for state, expected in cases:
            with self.subTest(expected=expected):
                self.assertEqual(d.typed_reason(state), expected)

    def test_a_task_that_was_never_claimed_is_ej_claimad_and_can_be_requested_again(self):
        # cloud_runtime.py returns 0 when the targeted claim gives no row (cloud_idle) or is blocked.
        db = FakeDb(states=[{"status": "pending", "forsok": 0, "claimed_by": None},
                            {"status": "pending", "forsok": 0, "claimed_by": None}])
        code, _ = kor(db)
        self.assertEqual(code, 0)
        self.assertEqual([(a["p_utfall"], a["p_orsak"]) for a in klar(db)], [("avbruten", "ej_claimad")])

    def test_a_042_retry_after_a_claimed_failure_is_not_ej_claimad(self):
        db = FakeDb(states=[{"status": "pending", "forsok": 0, "claimed_by": None},
                            {"status": "pending", "forsok": 1, "claimed_by": None}])
        kor(db, FakeChild(code=1))
        self.assertEqual([(a["p_utfall"], a["p_orsak"]) for a in klar(db)], [("misslyckad", "runtime_fel")])

    def test_cancellation_still_ends_the_run_through_klar(self):
        db = FakeDb()
        code, child = kor(db, FakeChild(raises=d.Cancelled()))
        self.assertEqual(code, 130)
        self.assertTrue(child.terminated)
        self.assertEqual([(a["p_utfall"], a["p_orsak"]) for a in klar(db)], [("avbruten", "avbruten")])

    def test_an_unreadable_task_never_turns_into_ej_claimad(self):
        db = FakeDb(read_fails=True)
        code, _ = kor(db)
        self.assertEqual(code, 1)
        self.assertEqual([(a["p_utfall"], a["p_orsak"]) for a in klar(db)], [("misslyckad", "runtime_fel")])

    def test_zero_exit_with_an_unfinished_claimed_task_is_not_success(self):
        db = FakeDb(states=[
            {"status": "pending", "forsok": 0, "claimed_by": None},
            {"status": "running", "forsok": 0, "claimed_by": "zeus-cloud"},
        ])
        code, _ = kor(db)
        self.assertEqual(code, 1)
        self.assertEqual([(a["p_utfall"], a["p_orsak"]) for a in klar(db)], [("misslyckad", "runtime_fel")])

    def test_invalid_input_never_reaches_the_database(self):
        db = FakeDb()
        code, _ = kor(db, env={**ENV, "ZEUS_KORNING_ID": "not-a-uuid"})
        self.assertEqual(code, 64)
        self.assertEqual(db.calls, [])


if __name__ == "__main__":
    unittest.main()
