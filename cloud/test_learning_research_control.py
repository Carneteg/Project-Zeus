"""Synthetic control-plane contract tests; no network or secrets."""
import hashlib
import unittest
import unicodedata
from uuid import uuid4

from cloud.learning_research import EvidenceQuery, authorized_cache_lookup


class EvidenceCacheTests(unittest.TestCase):
    def setUp(self):
        self.query = EvidenceQuery(str(uuid4()), 2, "Vad ändrades?")

    def test_no_control_plane_fails_closed(self):
        with self.assertRaises(PermissionError):
            authorized_cache_lookup(self.query)

    def test_authorized_cache_hit_uses_bigint_ids_and_only_rpc(self):
        calls = []

        def rpc(params):
            calls.append(params)
            return {"authorized": True, "hit": True, "evidence_ids": [17, 19]}

        result = authorized_cache_lookup(self.query, read_rpc=rpc)
        self.assertEqual(result, {"hit": True, "evidence_ids": (17, 19)})
        self.assertEqual(calls, [{
            "p_task": self.query.task_id,
            "p_fraga_hash": hashlib.sha256(self.query.question.encode()).hexdigest(),
            "p_provider_id": "anthropic",
            "p_kravversion": 2,
        }])

    def test_question_hash_uses_trimmed_nfc_and_preserves_case(self):
        composed = EvidenceQuery(self.query.task_id, 2, "  café  ")
        decomposed = EvidenceQuery(self.query.task_id, 2, unicodedata.normalize("NFD", "café"))
        upper = EvidenceQuery(self.query.task_id, 2, "CAFÉ")
        self.assertEqual(composed.question_hash, decomposed.question_hash)
        self.assertNotEqual(composed.question_hash, upper.question_hash)

    def test_denied_cache_never_becomes_miss(self):
        for response in (
            {"authorized": False, "hit": True, "evidence_ids": [1]},
            {"hit": False}, {"authorized": True}, None,
        ):
            with self.subTest(response=response), self.assertRaises(PermissionError):
                authorized_cache_lookup(self.query, read_rpc=lambda _: response)

    def test_miss_does_not_authorize_paid_research(self):
        result = authorized_cache_lookup(
            self.query, read_rpc=lambda _: {"authorized": True, "hit": False})
        self.assertEqual(result, {"hit": False, "evidence_ids": ()})

    def test_malformed_or_contradictory_receipts_are_denied(self):
        for response in (
            {"authorized": True, "hit": False, "evidence_ids": [1]},
            {"authorized": True, "hit": True, "evidence_ids": [1, 1]},
            {"authorized": True, "hit": True, "evidence_ids": [True]},
            {"authorized": True, "hit": True, "evidence_ids": [0]},
            {"authorized": True, "hit": True, "evidence_ids": [str(uuid4())]},
        ):
            with self.subTest(response=response), self.assertRaises(PermissionError):
                authorized_cache_lookup(self.query, read_rpc=lambda _: response)

    def test_invalid_provider_or_identity_rejected_before_rpc(self):
        with self.assertRaises(ValueError):
            EvidenceQuery(self.query.task_id, 2, "question", provider_id="arbitrary")
        with self.assertRaises(ValueError):
            EvidenceQuery("model-chosen", 2, "question")


if __name__ == "__main__":
    unittest.main()
