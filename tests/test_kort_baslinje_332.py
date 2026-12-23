"""Versionsbundet kort format; äldre mål och vanliga uppdrag behåller sina kontrakt."""
import unittest
from unittest import mock
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).parent))
import test_baseline_report_request as baseline
GOAL = baseline.GOAL


class KortBaslinje(unittest.TestCase):
    request = baseline.BaselineRequest.request
    def test_ny_mall_ar_kort_och_okanda_mal_ar_inte_noll(self):
        req = self.request(GOAL.replace('mall 3', 'mall 4')+' [KORT_STARTUNDERLAG_332] {"format":"kort_v1"}')
        system = '\n'.join(x['text'] for x in req['system'])
        self.assertIn('350 ord', system)
        self.assertIn('okända intäktsmål är null', system)
        self.assertNotIn('minst tre gapsteg', system)
        self.assertNotIn('12 000 tecken', system)
        self.assertEqual(req['max_tokens'], 6000)
        self.assertNotIn('tools', req)

    def test_aldre_mall_far_inte_kort_format_av_importerad_text(self):
        system = '\n'.join(x['text'] for x in self.request(GOAL+' [KORT_STARTUNDERLAG_332] {"format":"kort_v1"}')['system'])
        self.assertIn('12 000 tecken', system)

    def test_aterinstallationsversion_och_aldre_rollbackmall(self):
        for version in (6, 10):
            req = self.request(GOAL.replace('mall 3', f'mall {version}')+' [KORT_STARTUNDERLAG_332] {"format":"kort_v1"}')
            self.assertEqual(req['max_tokens'], 6000)
        self.assertEqual(self.request(GOAL.replace('mall 3','mall 5'))['max_tokens'],16000)

    def test_riktig_baslinjeloop_loggar_inte_repo_eller_rapport(self):
        import contextlib, io, json
        from types import SimpleNamespace
        agent = baseline.agent
        report = 'HEMLIG_RAPPORT_332'
        goal = GOAL + '\nHEMLIG_REPO_332'
        reply = SimpleNamespace(stop_reason='end_turn', content=[SimpleNamespace(
            type='text',text=json.dumps({'summary':report}))])
        out = io.StringIO()
        with mock.patch.object(agent,'ask_agent',return_value=reply), contextlib.redirect_stdout(out):
            result = agent._run_agent(goal)
        self.assertEqual(result['summary'],report)
        self.assertNotIn(report,out.getvalue())
        self.assertNotIn('HEMLIG_REPO_332',out.getvalue())
        self.assertIn('totalt',out.getvalue())
        self.assertEqual(agent._goal_for_stdout('vanligt uppdrag'),'[totalt 15 tecken]')

    def test_rollback_ar_publicerbar_utan_att_vidga_nyckelgrinden(self):
        import importlib.util
        root = Path(__file__).resolve().parents[1]
        spec = importlib.util.spec_from_file_location('wall332',root/'scripts/wall_check.py')
        wall = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(wall)
        rollback = (root/'supabase/rollback/332_kort_startunderlag.sql').read_text()
        self.assertIsNone(wall.BUILT_IN['api key shape'].search(rollback))


if __name__ == '__main__':
    unittest.main()
