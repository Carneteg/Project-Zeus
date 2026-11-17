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


if __name__ == '__main__':
    unittest.main()
