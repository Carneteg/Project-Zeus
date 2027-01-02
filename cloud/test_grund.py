"""Databasgrunden (cloud/grund.py, projektmallar/grund-databas/)."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
import unittest.mock

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))
from cloud import grund as gr  # noqa: E402
from cloud import projektbygge as pb  # noqa: E402
from cloud import repo_las  # noqa: E402
from cloud.provision import template_files  # noqa: E402

VAGAR = ['db/migrationer/001_skapa.sql', 'api/rad.js', 'index.html']
SQL = 'create table rad (id bigint generated always as identity primary key, text text not null);\n' \
      'alter table rad enable row level security;\n'


def nytt_repo(rot):
    """Repot som provisioneringen skapar det."""
    for rel, text in template_files('provet', avsandare='Testutgivare'):
        p = Path(rot) / rel
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(text, encoding='utf-8')
    (Path(rot) / 'ZEUS-PROJECT.json').write_text('{}\n', encoding='utf-8')


class Grund(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.wt = Path(tmp.name) / 'w'
        self.wt.mkdir()
        nytt_repo(self.wt)

    def las(self, f):
        return (self.wt / f).read_text(encoding='utf-8')

    def kor(self, *cmd, **env):
        r = subprocess.run(cmd, cwd=self.wt, capture_output=True, text=True, timeout=120,
                           env={k: v for k, v in os.environ.items() if not k.startswith(('POSTGRES', 'VERCEL'))} | env)
        return r.returncode, r.stdout + r.stderr

    def test_bara_en_order_som_ror_databasen_far_grunden(self):
        fore = sorted(p for p in self.wt.rglob('*'))
        self.assertIsNone(gr.Grund(self.wt, ['index.html', 'databas.html']).forbered())
        self.assertEqual(sorted(p for p in self.wt.rglob('*')), fore)
        g = gr.Grund(self.wt, VAGAR).forbered()
        for f in ('api/_db.js', 'api/_kropp.js', 'db/bygg.js', 'tests/databas.test.js', 'package-lock.json'):
            self.assertIn(f, g.zeus_filer())
            self.assertIn(f'`{f}`', g.ordertext())
        # Nästa order ser grunden på plats och ändrar inget.
        self.assertIsNone(gr.Grund(self.wt, VAGAR).forbered())

    def test_en_order_med_bara_funktioner_slapper_ut_api(self):
        # Med snedstreck sist (!/api/) byggde Vercel inga funktioner alls.
        g = gr.Grund(self.wt, ['api/rad.js']).forbered()
        self.assertEqual(list(g.skrivna), ['.vercelignore'])
        self.assertEqual(self.las('.vercelignore').split('\n')[-2], '!/api')
        self.assertNotIn('Databasgrund', g.ordertext())
        self.assertIsNone(gr.Grund(self.wt, ['api/ny.js']).forbered())
        # Behövs databasen först i en senare del läggs grunden in då, också när api/ redan finns.
        (self.wt / 'api').mkdir()
        (self.wt / 'api/rad.js').write_text('export default () => {};\n', encoding='utf-8')
        (self.wt / '.vercelignore').write_text(self.las('.vercelignore').replace('!/api\n', '!/api/\n'), encoding='utf-8')
        self.assertIn('api/_db.js', gr.Grund(self.wt, VAGAR).forbered().skrivna)
        self.assertNotIn('!/api/', self.las('.vercelignore'))
        self.assertEqual(self.las('.vercelignore').count('!/api\n'), 1)

    DOM = 'Varje svar provas som knapp mot ett riktigt DOM-träd.'

    def test_kravs_ett_riktigt_dom_trad_lagger_zeus_in_provpaketet(self):
        # Pant plan 15 del 2, 2027-01-01: ordern krävde provet, men paketlistan låg utanför delens filer och granskaren
        # underkände den egna DOM-modellen.
        vagar = ['app/*', 'tests/*']
        fore = json.loads(self.las('package.json'))
        for text in ('', 'Sidan läser DOM:en.', 'Prova knapparna.', 'En riktig domare väljer lag.'):
            self.assertIsNone(gr.Grund(self.wt, vagar, text).forbered(), text)
        self.assertEqual(json.loads(self.las('package.json')), fore)
        g = gr.Grund(self.wt, vagar, self.DOM).forbered()
        self.assertEqual(sorted(g.zeus_filer()), ['package-lock.json', 'package.json'])
        paket, las = (json.loads(self.las(f)) for f in ('package.json', 'package-lock.json'))
        self.assertEqual(paket['devDependencies'], las['packages']['']['devDependencies'])
        self.assertRegex(paket['devDependencies']['jsdom'], r'^\d+\.\d+\.\d+$')
        self.assertEqual({k: v for k, v in paket.items() if k != 'devDependencies'},
                         {k: v for k, v in fore.items() if k != 'devDependencies'})
        for namn, post in las['packages'].items():
            if namn and namn in json.loads(gr.DOMKALLA.read_text())['packages']:
                self.assertTrue(post['dev'] and post['integrity'].startswith('sha512-'), namn)
                self.assertTrue(post['resolved'].startswith('https://registry.npmjs.org/'), namn)
                self.assertNotIn('hasInstallScript', post)
        self.assertIn('jsdom', g.ordertext())
        self.assertNotIn('Databasgrund', g.ordertext())
        # Byggaren kan inte byta ut paketet, och nästa order ser det på plats.
        (self.wt / 'package.json').write_text('{}', encoding='utf-8')
        g.aterstall()
        self.assertEqual(json.loads(self.las('package.json')), paket)
        self.assertIsNone(gr.Grund(self.wt, vagar, self.DOM).forbered())

    def test_provpaketet_och_databasgrunden_i_samma_order(self):
        g = gr.Grund(self.wt, VAGAR, self.DOM).forbered()
        paket = json.loads(self.las('package.json'))
        self.assertIn('pg', paket['dependencies'])
        self.assertIn('jsdom', paket['devDependencies'])
        self.assertEqual(json.loads(g.zeus_filer()['package.json']), paket)
        self.assertIn('Databasgrund', g.ordertext())
        self.assertIn('Riktigt DOM-träd', g.ordertext())

    def test_provpaketet_ror_inte_andra_repon(self):
        (self.wt / 'ZEUS-PROJECT.json').unlink()
        self.assertIsNone(gr.Grund(self.wt, ['app/*'], self.DOM).forbered())

    def test_ett_repo_med_egen_databaskod_eller_annat_bygge_rors_inte(self):
        def paket(**nytt):
            p = self.wt / 'package.json'
            p.write_text(json.dumps({**json.loads(self.las('package.json')), **nytt}), encoding='utf-8')
        fall = {
            'db-kod': lambda: ((self.wt / 'db').mkdir(), (self.wt / 'db/x.js').write_text('')),
            'pg': lambda: paket(dependencies={'pg': '^8.0.0'}),
            'bygge': lambda: paket(scripts={'build': 'vite build'}),
            'commonjs': lambda: paket(type='commonjs'),
            'inte Zeus mall': lambda: (self.wt / 'ZEUS-PROJECT.json').unlink(),
            'trasig': lambda: (self.wt / 'vercel.json').write_text('{'),
            'utdatamapp': lambda: (self.wt / 'vercel.json').write_text('{"outputDirectory": "ut"}'),
        }
        for namn, andra in fall.items():
            with self.subTest(namn):
                shutil.rmtree(self.wt)
                self.wt.mkdir()
                nytt_repo(self.wt)
                andra()
                self.assertIsNone(gr.Grund(self.wt, VAGAR).forbered())
                self.assertFalse((self.wt / 'api/_db.js').exists())

    def test_byggaren_andrar_bara_det_som_ordern_ger(self):
        g = gr.Grund(self.wt, [*VAGAR, 'vercel.json']).forbered()
        (self.wt / 'api/_db.js').write_text('x', encoding='utf-8')
        (self.wt / 'vercel.json').write_text('{}', encoding='utf-8')
        g.aterstall()
        self.assertEqual(self.las('api/_db.js'), g.skrivna['api/_db.js'])
        self.assertEqual(self.las('vercel.json'), '{}')

    def test_ett_repo_fran_en_aldre_mall_far_det_nya_provet_av_vercelignore(self):
        # Före 2026-12-25 fällde provet package.json i .vercelignore också när repot hade ett byggskript.
        (self.wt / gr.IGNOREPROV).write_text('// äldre version\n', encoding='utf-8')
        g = gr.Grund(self.wt, VAGAR).forbered()
        self.assertEqual(self.las(gr.IGNOREPROV), (gr.MALL / gr.IGNOREPROV).read_text(encoding='utf-8'))
        self.assertIn(gr.IGNOREPROV, g.zeus_filer())

    def test_ett_repo_utan_vercel_json_far_grunden(self):
        (self.wt / 'vercel.json').unlink()
        gr.Grund(self.wt, VAGAR).forbered()
        self.assertEqual(json.loads(self.las('vercel.json')), {'regions': [gr.REGION]})

    def test_grunden_foljer_med_nar_delen_far_skriva_migrationer(self):
        for v, ja in (('db/migrationer/001_skapa.sql', True), ('db/migrationer/', True), ('db/', True), ('db/*', True),
                      ('db/migrationer/002_mer.sql', True), ('db/schema.sql', False), ('api/_db.js', False)):
            self.assertEqual(gr.ror_databas([v]), ja, v)

    def test_paketlistan_och_vercel_behaller_projektets_egna_rader(self):
        gr.Grund(self.wt, VAGAR).forbered()
        paket, las = json.loads(self.las('package.json')), json.loads(self.las('package-lock.json'))
        self.assertEqual((paket['name'], paket['scripts']), ('provet', {'test': 'node --test', 'build': 'node db/bygg.js'}))
        self.assertEqual(las['packages']['']['dependencies'], paket['dependencies'])
        self.assertTrue(all(v.get('integrity') and v['resolved'].startswith('https://registry.npmjs.org/')
                            for k, v in las['packages'].items() if k))
        vercel = json.loads(self.las('vercel.json'))
        self.assertEqual((vercel['regions'], vercel['cleanUrls'], len(vercel['headers'])), (['arn1'], True, 1))
        self.assertIn('!/om.html', self.las('.vercelignore').split('\n'))

    @unittest.skipUnless(shutil.which('npm') or os.environ.get('CI'), 'npm krävs')
    def test_nytt_repo_med_grund_har_grona_prov_utan_nat_och_paket(self):
        gr.Grund(self.wt, VAGAR).forbered()
        (self.wt / 'db/migrationer').mkdir()
        (self.wt / 'db/migrationer/001_skapa.sql').write_text(SQL, encoding='utf-8')
        kod, ut = self.kor('npm', 'test')
        self.assertEqual(kod, 0, ut[-3000:])
        for namn, sql, fel in (('001_skapa.sql', SQL.split('\n')[0], 'saknar radskydd'), ('003_ny.sql', SQL, 'numrerade'),
                               ('001_skapa.sql', SQL + 'commit;', 'styr transaktionen')):
            with self.subTest(fel):
                for p in (self.wt / 'db/migrationer').iterdir():
                    p.unlink()
                (self.wt / 'db/migrationer' / namn).write_text(sql, encoding='utf-8')
                kod, ut = self.kor('node', '--test', 'tests/databas.test.js')
                self.assertNotEqual(kod, 0)
                self.assertIn(fel, ut)

    @unittest.skipUnless(shutil.which('node') or os.environ.get('CI'), 'node krävs')
    def test_radskyddet_raknas_i_den_ordning_satserna_kors(self):
        # Här och inte i mallen: skyddsregeln radering stoppar en leverans vars text raderar tabeller.
        gr.Grund(self.wt, VAGAR).forbered()
        (self.wt / 'db/migrationer').mkdir()
        ny, pa = 'create table a (i int);', 'alter table a enable row level security;'
        for satser, saknar in (
                ([ny, pa], None), ([ny], 'a'), (['drop table if exists a;', ny], 'a'), ([ny, pa, 'drop table a;', ny], 'a'),
                ([ny, pa, 'alter table a disable row level security;'], 'a'),
                ([ny, 'create table b (i int);', 'drop table a, public.b cascade;'], None),
                ([ny, 'alter table a rename to b;', 'alter table b enable row level security;'], None),
                ([ny, pa, 'alter table a rename to b;'], None),
                ([ny, 'alter table a add column j int, enable row level security;'], None),
                ([ny, pa, 'create table if not exists public.a (i int);'], None)):
            with self.subTest(satser):
                (self.wt / 'db/migrationer/001_skapa.sql').write_text('\n'.join(satser), encoding='utf-8')
                kod, ut = self.kor('node', '--test', 'tests/databas.test.js')
                self.assertEqual(kod == 0, saknar is None, ut[-2000:])
                if saknar:
                    self.assertIn(f'{saknar} saknar radskydd', ut)

    @unittest.skipUnless(shutil.which('node') or os.environ.get('CI'), 'node krävs')
    def test_bygget_serverar_bara_sidan_och_stannar_inte_utan_databas(self):
        gr.Grund(self.wt, VAGAR).forbered()
        for env in ({}, {'VERCEL_ENV': 'production'}):
            kod, ut = self.kor('node', 'db/bygg.js', **env)
            self.assertEqual(kod, 0, ut)
            publikt = {p.relative_to(self.wt / 'public').as_posix() for p in (self.wt / 'public').rglob('*')}
            self.assertLessEqual({'index.html', 'om.html', 'stil.css', 'robots.txt'}, publikt)
            self.assertFalse({p for p in publikt if p.startswith(('api', 'db', 'tests', '.', 'package', 'vercel')) or p.endswith('.md')})
        self.assertIn('inte kopplad', ut)
        kod, ut = self.kor('node', 'db/bygg.js', VERCEL_ENV='production', SUPABASE_PROJECT_REF='a' * 20,
                           POSTGRES_URL='postgres://postgres:hemligt@db.' + 'b' * 20 + '.supabase.co/postgres')
        self.assertNotEqual(kod, 0)
        self.assertNotIn('hemligt', ut)

    def test_planeraren_far_veta_om_grunden_bara_nar_den_finns_att_fa(self):
        mall = sorted(gr.MALLFILER)
        self.assertIn('001_skapa.sql', gr.planeringstext(mall))
        for vagar in (['index.html'], [f for f in mall if f != 'package-lock.json'], [*mall, 'api/_db.js'], [*mall, 'db/schema.sql'],
                      [*mall, 'public/x.js']):
            self.assertEqual(gr.planeringstext(vagar), '')
        lasare = unittest.mock.Mock(sha='a' * 40, repo='x/y', gren='main', sokvagar=mall, trunkerad=False)
        self.assertIn('DATABAS:', repo_las.block(lasare))

    def test_ordern_beskriver_grunden(self):
        g = gr.Grund(self.wt, VAGAR).forbered()
        order = {'del_nr': 1, 'titel': 't', 'order_id': 'o', 'forsok': 1, 'budget_sek': 5, 'mal': 'm', 'klart_nar': ['k'],
                 'sokvagar': VAGAR, 'slug': 'provet', 'grund_md': g.ordertext()}
        self.assertIn('## Databasgrund, redan skriven av Zeus', pb.order_md(order))


if __name__ == '__main__':
    unittest.main()
