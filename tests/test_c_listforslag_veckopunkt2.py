"""Veckopunkt 2 must not authorise the proposed list before activation."""
import importlib.util
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('week_merge_vakt', ROOT / 'scripts/merge_vakt.py')
v = importlib.util.module_from_spec(spec)
spec.loader.exec_module(v)


class InaktivCLista(unittest.TestCase):
    def test_owner_proposal_is_explicitly_inactive_and_gated(self):
        proposal = v.c_listforslag()
        self.assertEqual(proposal['status'], 'inaktivt_forslag')
        self.assertEqual(proposal['gallande_klassning'], 'befintlig_c_lista')
        self.assertEqual(set(proposal['skyddade_filer']), {
            'docs/zeus/AUTONOMI.md', 'CLAUDE.md', 'AGENTS.md', 'docs/SAMARBETE.md'})
        self.assertEqual(set(proposal['skyddade_omraden']), {
            'nycklar/hemligheter', 'nödstopp', 'totaltak', 'destruktiv SQL',
            'RLS/auth', 'grindkoden', 'mergevakten'})
        gates = ' '.join(proposal['aktiveringskrav'])
        for condition in ('#645', 'zeus_leveranskvitto', 'credentialseparation',
                          'alla mergevägar', 'admin/bypass', 'Tobias'):
            self.assertIn(condition, gates)
        self.assertIn('F36', ' '.join(proposal['bk_a_villkor']))

    def test_proposal_cannot_reclassify_current_protected_paths(self):
        paths = ['.github/workflows/ordinary.yml', 'supabase/migrations/999_ordinary.sql',
                 'supabase/functions/ordinary/index.ts', 'contracts/example.json',
                 'docs/BESLUTSKO.md', 'scripts/merge_vakt.py', 'config/.env',
                 'worker_v1_2.py', 'AGENTS.md']
        before = [v.c_orsak(path) for path in paths]
        self.assertTrue(all(before))
        proposal = v.c_listforslag()
        proposal.update(status='aktiv', aktiveringskrav=[], skyddade_filer=[], skyddade_omraden=[])
        self.assertEqual([v.c_orsak(path) for path in paths], before)
        self.assertEqual(v.c_listforslag()['status'], 'inaktivt_forslag')
        self.assertIsNone(v.c_orsak('docs/reviews/example.md'))

    def test_current_rename_and_status_receipt_guards_remain(self):
        status = v.STATUS_UNDANTAG
        self.assertFalse(v.c_traffar([{'filename': status}]))
        self.assertTrue(v.c_traffar([{'filename': status, 'previous_filename': 'config/.env'}]))
        self.assertTrue(v.c_traffar([{'filename': 'docs/report.md', 'previous_filename': 'config/.env'}]))
        self.assertTrue(v.egen_kod([{'filename': '.github/workflows/ordinary.yml'}]))

    def test_failed_publish_prevents_green_overall_even_with_successful_code_checks(self):
        runs = [{'status': 'completed', 'conclusion': 'success'} for _ in range(4)]
        runs.append({'status': 'completed', 'conclusion': 'failure'})
        self.assertEqual(v.ci_lage(runs, []), 'rod')
        self.assertEqual(v.ci_lage(runs[:-1], [{'state': 'failure'}]), 'rod')


if __name__ == '__main__':
    unittest.main()
