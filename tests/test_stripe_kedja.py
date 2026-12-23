"""Hela kedjan för betallänken: molnbyggarens riktiga anrop (cloud/projektbygge.py
stripe_betallank) mot den riktiga Edge Function stripe, med attrapper för Supabase
och Stripe (tests/stripe_kedja/attrapp.ts). Provkörningen 23/12 missade att
funktionen nekade molnets sb_secret-nyckel; det här provet hade fångat det.
Kräver deno (CI installerar det i Edge-jobbet)."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import unittest
import urllib.request

ROT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROT / 'cloud'))
import projektbygge as pb  # noqa: E402

DENO = os.environ.get('DENO') or shutil.which('deno')
SB = 'sb_secret_' + 'a' * 32
TASK = '00000000-0000-4000-8000-0000000000bb'
ARGS = {'namn': 'Elpriskollen Pro', 'pris_sek': 19, 'beskrivning': 'Prov', 'intervall': 'manad'}


@unittest.skipUnless(DENO, 'deno saknas')
class StripeKedja(unittest.TestCase):
    def kor(self, scenario, nyckel=SB, keys=None):
        env = {'PATH': os.environ['PATH'], 'HOME': os.environ.get('HOME', '/tmp'), 'SCENARIO': scenario,
               'SUPABASE_URL': 'https://attrapp.supabase.co', 'SUPABASE_SERVICE_ROLE_KEY': 'legacy.jwt.nyckel',
               'SUPABASE_SECRET_KEYS': json.dumps(keys if keys is not None else {'default': SB}),
               'DENO_DIR': os.environ.get('DENO_DIR', '/tmp/deno-kedja')}
        p = subprocess.Popen([DENO, 'run', '--allow-net=127.0.0.1', '--allow-env', '--allow-read',
                              str(ROT / 'tests/stripe_kedja/attrapp.ts')],
                             cwd=ROT, env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        def stang():
            p.kill()
            p.wait()
            p.stdout.close()
            p.stderr.close()
        self.addCleanup(stang)
        rad = p.stdout.readline()
        self.assertTrue(rad.startswith('PORT '), p.stderr.read() if p.poll() is not None else rad)
        bas = f'http://127.0.0.1:{rad.split()[1]}'
        text = pb.stripe_betallank(bas, nyckel, TASK)(dict(ARGS))
        with urllib.request.urlopen(bas + '/__logg', timeout=10) as r:
            logg = json.loads(r.read())
        return text, logg

    def test_molnets_sb_secret_far_testlank(self):
        text, logg = self.kor('ok')
        self.assertTrue(text.startswith('betallänk: https://buy.stripe.com/'), text)
        self.assertIn('GET api.stripe.com/v1/account', logg)
        self.assertIn('POST api.stripe.com/v1/payment_links', logg)
        self.assertFalse([x for x in logg if x.endswith('LIVE')])

    def test_okand_nyckel_nekas_fore_allt(self):
        text, logg = self.kor('ok', nyckel='sb_secret_' + 'b' * 32)
        self.assertIn('401', text)
        self.assertEqual(logg, [])

    def test_publishable_nekas(self):
        text, logg = self.kor('ok', nyckel='sb_publishable_' + 'c' * 32)
        self.assertIn('401', text)
        self.assertEqual(logg, [])

    def test_utan_agarbeslut_lases_ingen_nyckel(self):
        text, logg = self.kor('utan_beslut')
        self.assertIn('403', text)
        self.assertFalse([x for x in logg if 'zeus_edge_read_secret' in x or 'api.stripe.com' in x], logg)

    def test_inget_agarsvar_oppnar_inte(self):
        for scenario in ('ja_utan_agarsvar', 'zeus_svar', 'senare_nej', 'pausad'):
            with self.subTest(scenario):
                text, logg = self.kor(scenario)
                self.assertIn('403', text)
                self.assertFalse([x for x in logg if 'zeus_edge_read_secret' in x or 'api.stripe.com' in x], logg)

    def test_skarp_nyckel_nar_aldrig_stripe(self):
        text, logg = self.kor('live_nyckel')
        self.assertIn('403', text)
        self.assertIn('testläge', text)
        self.assertFalse([x for x in logg if 'api.stripe.com' in x], logg)

    def test_annat_konto_nekas_fore_produkt(self):
        text, logg = self.kor('fel_konto')
        self.assertIn('403', text)
        self.assertIn('…T999', text)
        self.assertFalse([x for x in logg if 'products' in x or 'payment_links' in x], logg)


if __name__ == '__main__':
    unittest.main()
