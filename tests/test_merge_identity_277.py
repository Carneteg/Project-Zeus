"""Network-free evidence regressions for the existing merge producers."""
import unittest
import json
from pathlib import Path
import jsonschema
from unittest.mock import patch
from tests import test_merge_vakt as old
from tests import test_cockpit_atgarder as cockpit

v = old.v
c = cockpit.c


def merged():
    return {'number': 575, 'merged': True, 'merged_at': '2026-11-06T15:00:00Z',
            'merge_commit_sha': old.SHA, 'head': {'sha': old.HEAD}, 'base': {'ref': 'main'}}


class MergeIdentity(unittest.TestCase):
    def test_exact_github_identity_is_preserved(self):
        proof = v.merge_identity(merged(), 575, old.SHA)
        self.assertEqual(proof, {'version': 1, 'repo': 'Carneteg/Project-Zeus', 'base': 'main',
            'pr': 575, 'head_sha': old.HEAD, 'merge_sha': old.SHA, 'merged_at': '2026-11-06T15:00:00Z'})

    def test_unknown_mismatched_or_unmerged_evidence_fails_closed(self):
        for path, value in [('number', 576), ('merged', False), ('merged_at', None),
                            ('merged_at', '2026-11-06'), ('merged_at', '2026-02-30T15:00:00Z'),
                            ('merge_commit_sha', 'f' * 40), ('head', {'sha': 'bad'}),
                            ('base', {'ref': 'other'}), ('base', None), ('head', None), ('head', [])]:
            p = merged(); p[path] = value
            with self.subTest(path=path, value=value):
                self.assertIsNone(v.merge_identity(p, 575, old.SHA))

        # bool is an int subclass in Python, but never a GitHub PR number.
        for stored, requested in [(True, True), (True, 1), (1, True)]:
            p = merged(); p['number'] = stored
            with self.subTest(stored=stored, requested=requested):
                self.assertIsNone(v.merge_identity(p, requested, old.SHA))

    def test_exact_contract_rejects_unknown_or_missing_evidence(self):
        schema = json.loads((Path(__file__).resolve().parents[1] /
                             'contracts/merge-identity.schema.json').read_text())
        validator = jsonschema.Draft202012Validator(schema, format_checker=jsonschema.FormatChecker())
        proof = v.merge_identity(merged(), 575, old.SHA)
        self.assertEqual(list(validator.iter_errors(proof)), [])
        for bad in ({**proof, 'approved': True}, {**proof, 'pr': '575'},
                    {**proof, 'merged_at': '2026-02-30'},
                    {k: val for k, val in proof.items() if k != 'head_sha'}):
            self.assertTrue(list(validator.iter_errors(bad)))

    def test_identity_survives_quality_assessment_failure(self):
        class GH:
            def get(self, path):
                return (200, [merged()]) if path.endswith('/pulls') else (200, merged())
        class DB:
            def rapportera(self, sha, nr, login, auto):
                self.proof = auto['merge_identity']
        db = DB()
        with patch.object(v, 'bedom', side_effect=RuntimeError('synthetic')):
            v.kor(GH(), db, old.SHA)
        self.assertEqual(db.proof['merged_at'], merged()['merged_at'])

    def test_untrusted_fallback_and_other_repository_cannot_authorize(self):
        class GH:
            def get(self, path):
                return (200, [merged()]) if path.endswith('/pulls') else (200, merged())
        class DB:
            def rapportera(self, sha, nr, login, auto):
                self.proof = auto['merge_identity']
        db = DB()
        with patch.object(v, 'bedom', return_value={'auto': False, 'skal': []}):
            v.kor(GH(), db, old.SHA, utan_auto=True)
        self.assertIsNone(db.proof)
        with patch.object(v, 'REPO', 'Other/Repo'):
            self.assertIsNone(v.merge_identity(merged(), 575, old.SHA))

    def test_cockpit_preserves_and_fences_the_same_merge_identity(self):
        fixture = cockpit.Evidence()
        p = cockpit.pr(); p.update(merged()); p['number'] = 666
        p['head'] = {'sha': cockpit.HEAD}
        gateway = fixture.gateway({'pr': p})
        item = c.evidence(p, cockpit.checks(), 'not-a-key', gateway, cockpit.NOW)
        self.assertTrue(item['kallor_ok'])
        self.assertEqual(item['merge_identity']['merged_at'], p['merged_at'])
        self.assertEqual(item['merge_identity']['pr'], 666)
        calls = 0
        def changed(url, token):
            nonlocal calls
            out = gateway(url, token)
            if url.endswith('/pulls/666'):
                calls += 1
                if calls == 2:
                    out['merged_at'] = '2026-11-06T15:00:01Z'
            return out
        self.assertFalse(c.evidence(p, cockpit.checks(), 'not-a-key', changed, cockpit.NOW)['kallor_ok'])

    def test_cockpit_missing_merge_time_stays_unknown(self):
        fixture = cockpit.Evidence()
        p = cockpit.pr(); p.update(merged()); p['number'] = 666; p['head'] = {'sha': cockpit.HEAD}
        p.pop('merged_at')
        item = c.evidence(p, cockpit.checks(), 'not-a-key', fixture.gateway({'pr': p}), cockpit.NOW)
        self.assertFalse(item['kallor_ok'])
