"""437: flödesprov mot publicerad adress (cloud/flodesprov.py). Riktig Chrome när Playwright finns."""
import functools
import http.server
import importlib.util
import json
import shutil
import sys
import tempfile
import threading
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

from cloud import flodesprov as fpm  # noqa: E402
from cloud import bevis as bv  # noqa: E402

SOK = {'typ': 'flode', 'id': 'sok', 'steg': [
    {'gor': 'ga_till', 'mal': '/'}, {'gor': 'fyll_i', 'mal': 'Ort', 'varde': 'Göteborg'},
    {'gor': 'klicka', 'mal': 'Sök'}, {'gor': 'vanta', 'mal': '3 badplatser i Göteborg'}]}
ADRESS = 'https://zeus-vatten.vercel.app/?utm_source=x'

SIDA = """<!doctype html><meta charset="utf-8"><title>t</title>
<label for="ort">Ort</label><input id="ort"><button id="b">Sök</button><p id="ut"></p>
<script>document.getElementById('b').onclick = () => {
  %s
};</script>"""
HEL = SIDA % "setTimeout(() => { document.getElementById('ut').textContent = '3 badplatser i ' + document.getElementById('ort').value; }, 200);"
TRASIG = SIDA % "throw new Error('trasig');"


class Floden(unittest.TestCase):
    def test_giltiga_flode_ur_kraven_andra_krav_rors_inte(self):
        krav = [{'typ': 'sida'}, {'typ': 'webbprov', 'id': 'x'}, SOK, dict(SOK), {'typ': 'flode_ogiltig'}]
        self.assertEqual(fpm.floden(krav), [{'id': 'sok', 'steg': SOK['steg']}])
        self.assertEqual(fpm.floden(None), [])
        self.assertEqual(fpm.floden([{'typ': 'sida'}]), [])

    def test_ogiltiga_flode_hoppas_over(self):
        for fel in ({'gor': 'ga_till', 'mal': 'https://annan.se'}, {'gor': 'dra', 'mal': 'x'},
                    {'gor': 'fyll_i', 'mal': 'Ort'}, {'gor': 'klicka', 'mal': ''}, {'gor': 'klicka', 'mal': 'x' * 81}):
            self.assertEqual(fpm.floden([{'typ': 'flode', 'id': 'a', 'steg': [fel, {'gor': 'vanta', 'mal': 'y'}]}]), [])
        self.assertEqual(fpm.floden([{'typ': 'flode', 'id': 'A', 'steg': SOK['steg']}]), [])
        self.assertEqual(fpm.floden([{'typ': 'flode', 'id': 'a', 'steg': [{'gor': 'vanta', 'mal': 'y'}] * 9}]), [])

    def test_sokvagsgransen_ar_densamma_som_databasens(self):
        lang = {'typ': 'flode', 'id': 'a', 'steg': [{'gor': 'ga_till', 'mal': '/' + 'x' * 200}, {'gor': 'vanta', 'mal': 'y'}]}
        self.assertEqual(len(fpm.floden([lang])), 1)
        lang['steg'][0]['mal'] += 'x'
        self.assertEqual(fpm.floden([lang]), [])

    def test_hogst_fem(self):
        krav = [{'typ': 'flode', 'id': f'f{i}', 'steg': [{'gor': 'vanta', 'mal': 'y'}]} for i in range(7)]
        self.assertEqual([f['id'] for f in fpm.floden(krav)], ['f0', 'f1', 'f2', 'f3', 'f4'])


class Kor(unittest.TestCase):
    def test_inga_floden_ger_inget_och_startar_inget(self):
        self.assertEqual(fpm.kor(ADRESS, [{'typ': 'sida'}], binar='x', run=lambda *a: self.fail('ingen körning')), {})

    def test_adress_och_webblasare_kravs(self):
        self.assertEqual(fpm.kor('http://127.0.0.1:1', [SOK], binar='x', run=lambda *a: self.fail('x')),
                         {'flode': {'sok': False}, 'flode_orsak': {'sok': 'adressen är ogiltig'}})
        self.assertEqual(fpm.kor(ADRESS, [SOK], binar=None)['flode_orsak'], {'sok': 'ingen webbläsare i körningen'})

    def test_svaret_lases_och_bara_kanda_id_raknas(self):
        anrop = []

        def run(indata, grans):
            anrop.append((json.loads(indata), grans))
            return 0, 'brus\n' + json.dumps({'flode': {'sok': True, 'annan': True}, 'flode_orsak': {}})
        self.assertEqual(fpm.kor(ADRESS, [SOK], binar='/chrome', ua='UA', run=run),
                         {'flode': {'sok': True}, 'flode_orsak': {}})
        self.assertEqual(anrop[0][0]['bas'], 'https://zeus-vatten.vercel.app')
        self.assertEqual(anrop[0][1], fpm.FLODE_S + 30)

    def test_tidsgrans_och_trasigt_svar_underkanner_alla(self):
        self.assertEqual(fpm.kor(ADRESS, [SOK], binar='x', run=lambda *a: ('tid', ''))['flode_orsak'],
                         {'sok': 'flödesprovet blev inte klart i tid'})
        self.assertEqual(fpm.kor(ADRESS, [SOK], binar='x', run=lambda *a: (0, 'inte json'))['flode'], {'sok': False})
        self.assertEqual(fpm.kor(ADRESS, [SOK], binar='x', run=lambda *a: (3, '{}'))['flode'], {'sok': False})

        def kastar(*a):
            raise OSError('nej')
        self.assertEqual(fpm.kor(ADRESS, [SOK], binar='x', run=kastar)['flode_orsak'],
                         {'sok': 'flödesprovet startade inte (OSError)'})


class Barnprocess(unittest.TestCase):
    def test_hangande_barn_dodas(self):
        with tempfile.TemporaryDirectory() as d:
            skript = Path(d) / 'hang.py'
            skript.write_text('import time\ntime.sleep(30)\n', encoding='utf-8')
            orig = fpm.Path
            try:
                fpm.Path = lambda *_: orig(skript)  # barnet blir ett skript som aldrig svarar
                self.assertEqual(fpm._barn(sys.executable, '{}', 1), ('tid', ''))
            finally:
                fpm.Path = orig


@unittest.skipUnless(importlib.util.find_spec('playwright') and bv.chrome(), 'Playwright och Chrome saknas')
class RiktigChrome(unittest.TestCase):
    def setUp(self):
        orig = fpm.STEG_MS
        fpm.STEG_MS = 2000
        self.addCleanup(setattr, fpm, 'STEG_MS', orig)

    def server(self, html):
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d)
        (Path(d) / 'index.html').write_text(html, encoding='utf-8')
        h = functools.partial(http.server.SimpleHTTPRequestHandler, directory=d)
        h.log_message = lambda *a: None
        s = http.server.ThreadingHTTPServer(('127.0.0.1', 0), h)
        threading.Thread(target=s.serve_forever, daemon=True).start()
        self.addCleanup(s.shutdown)
        return f'http://127.0.0.1:{s.server_address[1]}'

    def kor(self, html, flode):
        return fpm.barn({'bas': self.server(html), 'binar': bv.chrome(), 'ua': '', 'floden': [flode]})

    def test_ett_riktigt_flode_gar_igenom(self):
        ut = self.kor(HEL, {k: v for k, v in SOK.items() if k != 'typ'})
        self.assertEqual(ut, {'flode': {'sok': True}, 'flode_orsak': {}})

    def test_ett_trasigt_flode_underkanns_med_steget(self):
        ut = self.kor(TRASIG, {k: v for k, v in SOK.items() if k != 'typ'})
        self.assertEqual(ut['flode'], {'sok': False})
        self.assertEqual(ut['flode_orsak']['sok'], 'steg 4 (vänta på "3 badplatser i Göteborg"): hittades inte i tid')

    def test_saknat_falt_underkanns(self):
        steg = [{'gor': 'fyll_i', 'mal': 'Postnummer', 'varde': '1'}, {'gor': 'vanta', 'mal': 'x'}]
        ut = self.kor(HEL, {'id': 'pn', 'steg': steg})
        self.assertEqual(ut['flode_orsak']['pn'], 'steg 1 (fyll i "Postnummer"): hittades inte i tid')


class Inkoppling(unittest.TestCase):
    def test_floden_kors_efter_400s_fakta_och_fore_innehallsprovet(self):
        src = (ROOT / 'cloud/projektpr.py').read_text(encoding='utf-8')
        anrop = "fakta.update(fpm.kor(url, krav, binar=bv.chrome(), ua=WEBBLASARE_UA))"
        self.assertEqual(src.count(anrop), 1)
        self.assertIn('if gick and fpm.floden(krav):', src)
        self.assertLess(src.index("fakta['exempel'] = "), src.index(anrop))
        self.assertLess(src.index(anrop), src.index("kv = db.rpc('zeus_projekt_innehallsprov_moln_400'"))


if __name__ == '__main__':
    unittest.main()
