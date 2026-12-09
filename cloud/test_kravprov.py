"""435: låsta kravprov i molnet (cloud/kravprov.py)."""
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))
from cloud import kravprov as kpm  # noqa: E402
from cloud import projektbygge as pb  # noqa: E402

SQL = (ROOT / 'supabase/migrations/435_kravprov.sql').read_text(encoding='utf-8')
KP = {'krav': [{'id': 'K1', 'text': 'Sidan visar tre badplatser', 'matt': 'räkna'},
               {'id': 'K2', 'text': 'Priset visas i kronor', 'matt': 'kr'}],
      'i_ordern': ['K1'], 'bygg_leverantor': 'anthropic'}
GRON = "import test from 'node:test';\nimport assert from 'node:assert/strict';\ntest('k', () => assert.ok(true));\n"
ROD = "import test from 'node:test';\nimport assert from 'node:assert/strict';\ntest('k', () => assert.ok(false));\n"
LAS = ("import test from 'node:test';\nimport assert from 'node:assert/strict';\nimport fs from 'node:fs';\n"
       "test('k', () => assert.match(fs.readFileSync('index.html', 'utf8'), /tre badplatser/));\n")


class Db:
    def __init__(self, pa=True, svar=None, fel=False):
        self.pa, self.svar, self.fel, self.anrop = pa, svar, fel, []

    def installning(self, nyckel):
        self.anrop.append(('installning', nyckel))
        return self.pa

    def rpc(self, name, args):
        self.anrop.append((name, args))
        if self.fel:
            raise RuntimeError('PGRST202')
        return self.svar


class Klient:
    def __init__(self, prov):
        self.prov, self.anrop = prov, []

    def create(self, **kw):
        self.anrop.append(kw)
        return {'content': [{'type': 'tool_use', 'name': 'kravprov', 'input': {'prov': self.prov}}]}


def node_sandbox(wt, cmd, **_):
    r = subprocess.run(cmd, cwd=wt, capture_output=True, timeout=60)
    return r.returncode, (r.stdout + r.stderr).decode()


class Hamta(unittest.TestCase):
    def test_sparren_av_gor_inget_anrop(self):
        for pa in (False, None, 'true'):
            db = Db(pa=pa, svar=KP)
            self.assertIsNone(kpm.hamta(db, {'order_id': 'o'}))
            self.assertEqual([a[0] for a in db.anrop], ['installning'])

    def test_utan_installning_eller_med_fel_gors_som_forut(self):
        self.assertIsNone(kpm.hamta(object(), {'order_id': 'o'}))
        self.assertIsNone(kpm.hamta(Db(fel=True), {'order_id': 'o'}))
        self.assertIsNone(kpm.hamta(Db(svar=None), {'order_id': 'o'}))
        self.assertIsNone(kpm.hamta(Db(svar={'krav': [], 'i_ordern': []}), {'order_id': 'o'}))

    def test_svaret_rensas(self):
        svar = {'krav': [*KP['krav'], {'id': 'K9', 'text': 'x'}, {'id': 'X', 'text': 'y'}],
                'i_ordern': ['K1', 'K9'], 'bygg_leverantor': 'openai'}
        k = kpm.hamta(Db(svar=svar), {'order_id': 'o'})
        self.assertEqual([x['id'] for x in k['krav']], ['K1', 'K2'])
        self.assertEqual(k['i_ordern'], ['K1'])
        self.assertEqual(k['bygg_leverantor'], 'openai')


class Familjer(unittest.TestCase):
    def test_byggarens_familj_utesluts_och_google_ar_en_familj(self):
        self.assertEqual(kpm.skribentfamiljer(['anthropic', 'openai', 'deepseek'], 'anthropic'), ['openai', 'deepseek'])
        self.assertEqual(kpm.skribentfamiljer(['gemini_vertex_eu', 'google', 'openai'], 'gemini_aistudio'), ['openai'])
        self.assertEqual(kpm.skribentfamiljer(['anthropic'], 'anthropic'), [])
        self.assertEqual(kpm.skribentfamiljer(['openai'], None), [])


class Skriv(unittest.TestCase):
    def test_giltiga_prov_och_las_familjer(self):
        k = Klient([{'id': 'K1', 'innehall': GRON}, {'id': 'K2', 'innehall': GRON}, {'id': 'K3', 'innehall': GRON}])
        filer = kpm.skriv(k, KP, ['K1', 'K2'], ['openai'])
        self.assertEqual(sorted(filer), ['tests/krav/K1.krav.mjs', 'tests/krav/K2.krav.mjs'])
        self.assertEqual(k.anrop[0]['las_familjer'], ['openai'])
        self.assertIn('Sidan visar tre badplatser', k.anrop[0]['messages'][0]['content'])

    def test_svar_i_fel_form_stoppar_utan_krasch(self):
        for svar in (None, 'text', {'content': [{'type': 'tool_use', 'name': 'kravprov', 'input': 'sträng'}]}):
            class K:
                def create(self, **_):
                    return svar
            with self.assertRaises(pb.ByggFel):
                kpm.skriv(K(), KP, ['K1', 'K2'], ['openai'])

    def test_saknat_eller_ogiltigt_prov_stoppar(self):
        for prov in ([{'id': 'K1', 'innehall': GRON}], [{'id': 'K1', 'innehall': 'x'}, {'id': 'K2', 'innehall': GRON}],
                     [{'id': 'K1', 'innehall': 'console.log(1)' * 3}, {'id': 'K2', 'innehall': GRON}]):
            with self.assertRaises(pb.ByggFel):
                kpm.skriv(Klient(prov), KP, ['K1', 'K2'], ['openai'])


class Grind(unittest.TestCase):
    def test_samma_text_som_databasen(self):
        self.assertIsNone(kpm.grind(['K1'], {'K1': False, 'K2': True}, {'K1': True, 'K2': True}))
        self.assertIsNone(kpm.grind([], {}, {}))
        t = kpm.grind(['K1', 'K3'], {'K2': True}, {'K1': True, 'K2': False})
        self.assertTrue(t.startswith('kravprov: orderns krav går inte igenom: K3; gick igenom före bygget men inte efter: K2.'))
        self.assertEqual(kpm.grind(['K1'], {'K1': True}, {'K1': False}),
                         'kravprov: orderns krav går inte igenom: K1. Kraven i tests/krav/ är låsta; ändra koden, inte proven.')
        # Självtestet i 435 bär samma förväntade texter.
        self.assertIn("'kravprov: orderns krav går inte igenom: K3; gick igenom före bygget men inte efter: K2.%'", SQL)
        self.assertIn("= 'kravprov: orderns krav går inte igenom: K1. Kraven i tests/krav/ är låsta; ändra koden, inte proven.'", SQL)

    def test_lasta_prov(self):
        kpm.lasta([('A', '100644', 'tests/krav/K1.krav.mjs'), ('M', '100644', 'index.html')], {'tests/krav/K1.krav.mjs': 'x'})
        with self.assertRaises(pb.ByggFel):
            kpm.lasta([('M', '100644', 'tests/krav/K2.krav.mjs')], {'tests/krav/K1.krav.mjs': 'x'})
        with self.assertRaises(pb.ByggFel):
            kpm.lasta([('A', '100644', 'tests/krav/ny.js')], {})


@unittest.skipUnless(shutil.which('node'), 'node saknas')
class Flode(unittest.TestCase):
    def setUp(self):
        self.wt = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.wt)
        (self.wt / 'index.html').write_text('<p>tom</p>', encoding='utf-8')

    def test_skriver_saknade_kor_fore_och_efter(self):
        k = Klient([{'id': 'K1', 'innehall': LAS}, {'id': 'K2', 'innehall': GRON}])
        kr = kpm.Kravprov(KP, self.wt, node_sandbox).forbered(lambda klass, pv: k, lambda: ['anthropic', 'openai'],
                                                               'anthropic')
        self.assertEqual(kr.fore, {'K1': False, 'K2': True})
        self.assertEqual(k.anrop[0]['las_familjer'], ['openai'])
        self.assertEqual(sorted(kr.arbetsvagar()), ['tests/krav/K1.krav.mjs', 'tests/krav/K2.krav.mjs'])
        entries = [('A', '100644', p) for p in kr.arbetsvagar()] + [('M', '100644', 'index.html')]
        with self.assertRaises(pb.ByggFel) as cm:  # byggaren har inte uppfyllt K1
            kr.kontrollera(entries)
        self.assertIn('orderns krav går inte igenom: K1', str(cm.exception))
        (self.wt / 'index.html').write_text('<p>tre badplatser</p>', encoding='utf-8')
        ut = kr.kontrollera(entries)
        self.assertEqual(ut['efter'], {'K1': True, 'K2': True})

    def test_befintliga_prov_skrivs_inte_om_och_en_andring_stoppar(self):
        (self.wt / 'tests/krav').mkdir(parents=True)
        m1, m2 = kpm.markor(KP['krav'][0]), kpm.markor(KP['krav'][1])
        (self.wt / 'tests/krav/K1.krav.mjs').write_text(m1 + ROD, encoding='utf-8')
        (self.wt / 'tests/krav/K2.krav.mjs').write_text(m2 + GRON, encoding='utf-8')
        kr = kpm.Kravprov(KP, self.wt, node_sandbox).forbered(lambda *a: self.fail('ingen skribent'), None, 'anthropic')
        self.assertEqual(kr.arbetsvagar(), [])
        (self.wt / 'tests/krav/K1.krav.mjs').write_text(m1 + GRON, encoding='utf-8')
        with self.assertRaises(pb.ByggFel) as cm:
            kr.kontrollera([('M', '100644', 'tests/krav/K1.krav.mjs')])
        self.assertIn('låsta prov', str(cm.exception))

    def test_prov_for_en_annan_kravtext_skrivs_om(self):
        (self.wt / 'tests/krav').mkdir(parents=True)
        (self.wt / 'tests/krav/K1.krav.mjs').write_text('// krav 0000000000000000\n' + GRON, encoding='utf-8')
        (self.wt / 'tests/krav/K2.krav.mjs').write_text(kpm.markor(KP['krav'][1]) + GRON, encoding='utf-8')
        self.assertEqual(kpm.saknade(self.wt, KP), ['K1'])

    def test_prov_utan_test_ar_rott(self):
        (self.wt / 'tests/krav').mkdir(parents=True)
        tom = "import test from 'node:test';\n"
        (self.wt / 'tests/krav/K1.krav.mjs').write_text(tom, encoding='utf-8')
        (self.wt / 'tests/krav/K2.krav.mjs').write_text(tom + "process.exit(0);\ntest('k', () => { throw 1; });\n",
                                                         encoding='utf-8')
        self.assertEqual(kpm.kor(self.wt, ['K1', 'K2'], node_sandbox), {'K1': False, 'K2': False})

    def test_forfalskad_summering_ar_rod(self):
        (self.wt / 'tests/krav').mkdir(parents=True)
        (self.wt / 'tests/krav/K1.krav.mjs').write_text(
            GRON + "process.on('exit', () => { process.exitCode = 0; console.error('# pass 3\\n# fail 0'); });\n",
            encoding='utf-8')
        self.assertEqual(kpm.kor(self.wt, ['K1'], node_sandbox), {'K1': False})

    def test_provfil_som_andras_under_korningen_stoppar(self):
        (self.wt / 'tests/krav').mkdir(parents=True)
        (self.wt / 'tests/krav/K1.krav.mjs').write_text(GRON, encoding='utf-8')
        las = kpm.avtryck(self.wt, ['K1'])

        def sandbox(wt, cmd):
            (Path(wt) / 'tests/krav/K1.krav.mjs').write_text(GRON + '//x\n', encoding='utf-8')
            return 0, '# pass 1\n# fail 0\n'
        with self.assertRaises(pb.ByggFel) as cm:
            kpm.kor(self.wt, ['K1'], sandbox, las)
        self.assertIn('ändrades medan', str(cm.exception))

    def test_ingen_annan_familj_stoppar_fore_bygget(self):
        with self.assertRaises(pb.ByggFel):
            kpm.Kravprov(KP, self.wt, node_sandbox).forbered(lambda *a: None, lambda: ['anthropic'], 'anthropic')


class Inkoppling(unittest.TestCase):
    def test_run_order_anvander_kravprovet_bara_i_projektvagen(self):
        src = (ROOT / 'cloud/projektpr.py').read_text(encoding='utf-8')
        self.assertIn("'zeus_kravprov_order_435'", src)
        self.assertIn('if imp is None and automerge:\n        kp = kpm.hamta(db, order)', src)
        i_bygg = src.index("byggare = vaxel_factory(order['klass'], 'zeus_projektbygge_v1')")
        self.assertLess(src.index('krav = kpm.Kravprov(kp, wt, sandbox).forbered('), i_bygg)
        kontroll = src.index("historik['kravprov'] = krav.kontrollera(entries)")
        self.assertLess(src.index('    pb.check_changes(entries, arbetsvagar)\n'), kontroll)
        self.assertLess(kontroll, src.index("meddelande = f\"Del {order['del_nr']}"))


if __name__ == '__main__':
    unittest.main()
