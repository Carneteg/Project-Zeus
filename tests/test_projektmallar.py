"""Zeus-prov för de versionsbundna projektmallarna (statisk, vercel-api, supabase-app).

Mallarnas egna prov (`npm test`) körs här på en provisionerad kopia (template_files med mallens rot), utan nycklar
och utan nätverk, och de gemensamma verktygens prov (projektmallar/prov/verktyg.test.mjs) körs med node.
Valet av mall är inte kopplat än: byggare 3 kopplar registret projektmallar/mallar.json till provisioneringen
(cloud/provision.py, mall_for_plan). Tills dess provisioneras alltid statisk.
"""
from __future__ import annotations

import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

from cloud.provision import MALL_MAX, template_files

ROOT = Path(__file__).resolve().parents[1]
REGISTER = json.loads((ROOT / 'projektmallar' / 'mallar.json').read_text(encoding='utf-8'))
MALLAR = {namn: ROOT / m['sokvag'] for namn, m in REGISTER['mallar'].items()}
# Filer som ska vara byte-lika i alla mallar (regler, CI och de gemensamma proven).
GEMENSAMMA = (
    '.github/workflows/ci.yml', 'AGENTS.md', 'ORDER.md', 'PROJEKT.md', '.cursor/rules/kodkvalitet-js-ts.mdc',
    'tests/arlighet.js', 'tests/arlighet.test.js', 'tests/gemensam.test.js', 'tests/mergekrav.js',
    'tests/orderfiler.js', 'tests/vercelignore.js', 'tests/vercelignore.test.js',
)
LANGSTA_SLUG = 'a' * 30


def kraver(*program):
    """Hoppar över lokalt när programmet saknas, men fäller i CI (miljövariabeln CI satt): där ska node finnas."""
    saknas = [p for p in program if not shutil.which(p)]
    if saknas and os.environ.get('CI'):
        def fall(fn):
            def prov(self):
                self.fail(f'{", ".join(saknas)} saknas i CI; mallarnas prov kan inte köras')
            prov.__name__ = fn.__name__
            return prov
        return fall
    return unittest.skipIf(saknas, f'{", ".join(saknas)} krävs')
MARGINAL = 1024  # byte under MALL_MAX, så att en byggorder kan växa utan att provisioneringen stannar


class Projektmallar(unittest.TestCase):
    def test_registret_och_mallarnas_versioner_stammer(self):
        self.assertEqual(set(MALLAR), {'statisk', 'vercel-api', 'supabase-app'})
        self.assertEqual(REGISTER['val'][-1], {'mall': 'statisk', 'nar_planen_behover': []})
        self.assertEqual({v['mall'] for v in REGISTER['val']}, set(MALLAR))
        for namn, rot in MALLAR.items():
            with self.subTest(namn):
                meta = json.loads((rot / '.zeus' / 'mall.json').read_text(encoding='utf-8'))
                reg = REGISTER['mallar'][namn]
                self.assertEqual((meta['mall'], meta['version']), (namn, reg['version']))
                self.assertEqual(sorted(meta['prov']), sorted(reg['prov']))
                self.assertEqual(meta.get('miljovariabler', []), reg['miljovariabler'])

    def test_varje_mall_ryms_i_provisioneringen_med_langsta_slug(self):
        for namn, rot in MALLAR.items():
            with self.subTest(namn):
                files = dict(template_files(LANGSTA_SLUG, root=rot))
                total = sum(len(t.encode()) for t in files.values())
                self.assertLessEqual(total, MALL_MAX - MARGINAL, (namn, total, MALL_MAX))
                for f in ('.github/workflows/ci.yml', 'README.md', 'index.html', 'tests/mall.test.js', '.vercelignore'):
                    self.assertIn(f, files)
                self.assertNotIn('{{slug}}', ''.join(files.values()))

    def test_gemensamma_filer_ar_lika_i_alla_mallar(self):
        for fil in GEMENSAMMA:
            texter = {namn: (rot / fil).read_bytes() for namn, rot in MALLAR.items()}
            self.assertEqual(len(set(texter.values())), 1, f'{fil} skiljer sig mellan mallarna')

    def test_inga_latsade_mottagare_eller_miljofiler_i_mallarna(self):
        for namn, rot in MALLAR.items():
            for p in rot.rglob('*'):
                rel = p.relative_to(rot).as_posix()
                if not p.is_file() or rel.startswith('tests/'):
                    continue
                with self.subTest(namn=namn, fil=rel):
                    self.assertNotIn('example.invalid', p.read_text(encoding='utf-8'))
                    self.assertFalse(rel == '.env' or (rel.startswith('.env.') and rel != '.env.example'))

    def test_serverlosa_mallar_slapper_ut_api_och_aldrig_supabase(self):
        for namn in ('vercel-api', 'supabase-app'):
            regler = (MALLAR[namn] / '.vercelignore').read_text(encoding='utf-8').split()
            self.assertIn('!/api/', regler)
            self.assertFalse(any('supabase' in r for r in regler if r.startswith('!')))

    @kraver('node')
    def test_de_gemensamma_verktygens_prov(self):
        r = subprocess.run(['node', '--test', str(ROOT / 'projektmallar' / 'prov' / 'verktyg.test.mjs')],
                           capture_output=True, text=True, encoding='utf-8')
        self.assertEqual(r.returncode, 0, r.stdout[-4000:] + r.stderr[-2000:])

    def test_alla_mallar_har_besoksraknaren(self):
        for namn, rot in MALLAR.items():
            with self.subTest(namn):
                self.assertEqual((rot / 'zeus-besok.js').read_bytes(), (MALLAR['statisk'] / 'zeus-besok.js').read_bytes())
                self.assertIn('!/zeus-besok.js', (rot / '.vercelignore').read_text(encoding='utf-8').split())
                self.assertRegex((rot / 'index.html').read_text(encoding='utf-8'),
                                 r'<script src="zeus-besok\.js" data-projekt="\{\{slug\}\}" data-zeus-prov="besok"')

    @kraver('npm', 'node')
    def test_varje_provisionerad_mall_far_gron_npm_test_utan_nycklar(self):
        for namn, rot in MALLAR.items():
            with self.subTest(namn), tempfile.TemporaryDirectory() as tmp:
                for rel, text in template_files('elpriskollen', root=rot, avsandare='Testutgivare'):
                    path = Path(tmp) / rel
                    path.parent.mkdir(parents=True, exist_ok=True)
                    path.write_text(text, encoding='utf-8')
                (Path(tmp) / 'ZEUS-PROJECT.json').write_text('{"schema": 1}\n', encoding='utf-8')
                env = {'PATH': os.environ.get('PATH', ''), 'HOME': tmp}
                r = subprocess.run(['npm', 'test'], cwd=tmp, capture_output=True, text=True, encoding='utf-8', env=env)
                self.assertEqual(r.returncode, 0, r.stdout[-4000:] + r.stderr[-2000:])


if __name__ == '__main__':
    unittest.main()
