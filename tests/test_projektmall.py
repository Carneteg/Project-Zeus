"""Zeus-prov för projektmallen: saker som kräver cloud/provision och Project-Zeus.

Mallens egna `projektmall/tests/` kopieras in i varje zeus-projekt-cell och får
bara pröva det som finns i ett fristående projektrepo (Claude #1136).
"""
from __future__ import annotations

import json
import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

from cloud.provision import MALL_MAX, template_files

ROOT = Path(__file__).resolve().parents[1]


class ProjektmallProvision(unittest.TestCase):
    def test_elpriskollen_ryms_under_mall_max(self):
        files = template_files('elpriskollen')
        total = sum(len(t.encode()) for _, t in files)
        names = {r for r, _ in files}
        self.assertIn('zeus-besok.js', names)
        self.assertIn('zeus-vantelista.js', names)
        self.assertIn('zeus-kontakt.js', names)
        self.assertTrue(
            any('data-projekt="elpriskollen"' in t for r, t in files if r == 'index.html')
        )
        self.assertLessEqual(total, MALL_MAX, (total, MALL_MAX))

    def test_elpriskollen_mall_har_mergekrav_utan_vercel_steg(self):
        files = dict(template_files('elpriskollen'))
        ci = files['.github/workflows/ci.yml']
        self.assertIn('npm test', ci)
        for line in ci.splitlines():
            low = line.lower()
            if 'vercel' in low and (line.strip().startswith('run:') or 'uses:' in line):
                self.fail(f'Vercel-steg i ci.yml: {line!r}')
        readme = files['README.md']
        self.assertIn('Obligatoriska kontroller för merge', readme)
        self.assertTrue(
            'aldrig blockera' in readme or 'får aldrig blockera' in readme
        )
        pkg = json.loads(files['package.json'])
        self.assertTrue(pkg.get('scripts', {}).get('test'))

    @unittest.skipUnless(shutil.which('npm') and shutil.which('node'), 'npm/node krävs')
    def test_provisionerad_elpriskollen_npm_test_gron(self):
        """Acceptans: mallen som ett fristående repo får grön npm test (Elpriskollen-prov)."""
        files = template_files('elpriskollen')
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            for rel, text in files:
                path = root / rel
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text(text, encoding='utf-8')
            # Mallens proven får inte kräva Project-Zeus (körbara import/cwd).
            forbjudet = re.compile(
                r"(?:^|[^\w/])from\s+cloud\.|require\(['\"]cloud\.|cwd:\s*repo\b",
                re.M,
            )
            for p in (root / 'tests').rglob('*.js'):
                body = '\n'.join(
                    r for r in p.read_text(encoding='utf-8').splitlines()
                    if not r.lstrip().startswith('//') and not r.lstrip().startswith('*')
                )
                self.assertIsNone(
                    forbjudet.search(body),
                    f'{p.relative_to(root)} får inte importera Zeus-provision eller cwd: repo',
                )
            r = subprocess.run(
                ['npm', 'test'],
                cwd=root,
                capture_output=True,
                text=True,
                encoding='utf-8',
            )
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)


if __name__ == '__main__':
    unittest.main()
