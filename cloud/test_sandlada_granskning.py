"""cloud/sandlada_granskning.py without Docker: container flags for the
visual check, parsing and validation of both results, and the mutation run
with a fake test runner. The Docker proof is cloud/sandlada_prov.py."""
import importlib.util
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

REPO = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(REPO / 'cloud'))
spec = importlib.util.spec_from_file_location('sandlada_granskning', REPO / 'cloud' / 'sandlada_granskning.py')
g = importlib.util.module_from_spec(spec)
spec.loader.exec_module(g)
s = g.sandlada

SHA = 'c' * 40
KOD = 'def storst(a, b):\n    if a > b:\n        return a\n    return b\n'
DIFF = ('diff --git a/kalk.py b/kalk.py\n--- a/kalk.py\n+++ b/kalk.py\n@@ -0,0 +1,4 @@\n'
        + ''.join('+' + r + '\n' for r in KOD.splitlines()))


class VisualCommand(unittest.TestCase):
    def test_isolated_with_trusted_code_read_only(self):
        cmd = g.visual_command('/tmp/w', 'sajt', '/tmp/kod', 'n1', 'bild:1')
        joined = ' '.join(cmd)
        for flag in ('--network none', '--read-only', '--cap-drop ALL', '--user 65534:65534',
                     'dst=/w,readonly', 'dst=/zeus,readonly', '--shm-size 256m'):
            self.assertIn(flag, joined)
        envs = [cmd[i + 1] for i, x in enumerate(cmd) if x == '--env']
        self.assertEqual(sorted(envs), ['HOME=/tmp', 'PYTHONDONTWRITEBYTECODE=1'])
        self.assertIn("visuell.granska('/w/sajt'", joined)

    def test_refuses_an_odd_project_folder(self):
        for bad in ('../etc', 'a/b', '', 'Sajt', "x'); import os; ('"):
            with self.assertRaises(s.SandladaFel):
                g.visual_command('/tmp/w', bad, '/tmp/kod', 'n1', 'bild:1')

    def test_image_is_built_from_pinned_files(self):
        df = g.DOCKERFILE.read_text()
        self.assertRegex(df, r'FROM mcr\.microsoft\.com/playwright/python:[^\s]+@sha256:[0-9a-f]{64}')
        self.assertIn('--no-index', df); self.assertIn('--require-hashes', df)
        self.assertTrue(g.visual_image_tag().startswith('zeus-sandlada-visuell:'))
        krav = g.KRAV.read_text()
        cloud = (REPO / 'requirements-cloud.txt').read_text()
        for line in krav.splitlines():
            if '--hash=' in line:
                self.assertIn(line.strip().rstrip(' \\'), cloud, 'the same hashes as requirements-cloud.txt')


class RunVisual(unittest.TestCase):
    def good(self):
        return {'ok': True, 'fel': [], 'varningar': [], 'vyer': ['desktop', 'mobil'], 'sidor': 1,
                'tillstand': {'utan_js_tecken': 80, '404': 'finns'}, 'skarmbilder': []}

    def run_with(self, out, code=0, stopped=None):
        removed = []
        r = g.run_visual('/tmp/w', 'sajt', image='bild:1',
                         stream=lambda cmd, t, on_stop=None: (code, out.encode(), stopped), remove=removed.append)
        self.assertTrue(removed, 'the container is always removed')
        return r

    def test_parses_one_result_line(self):
        r = self.run_with('brus\n' + g.VISUAL_MARK + json.dumps(self.good()) + '\n')
        self.assertTrue(r['ok'])

    def test_missing_double_or_invalid_result_is_red(self):
        line = g.VISUAL_MARK + json.dumps(self.good())
        for out, code in (('inget', 0), (line + '\n' + line, 0), (line, 1), (g.VISUAL_MARK + '{"ok": true}', 0),
                          (g.VISUAL_MARK + '{bad json', 0)):
            r = self.run_with(out, code)
            self.assertFalse(r['ok'], out[:40])
            g.validate_visual(r) if r['sidor'] else None

    def test_timeout_and_flood_are_red(self):
        for stopped in ('tid', 'utdata'):
            self.assertFalse(self.run_with('', None, stopped)['ok'])


class ValidateVisual(unittest.TestCase):
    def base(self, **kw):
        d = {'ok': True, 'fel': [], 'varningar': [], 'vyer': ['desktop', 'mobil'], 'sidor': 2,
             'tillstand': {'utan_js_tecken': 100, '404': 'finns'},
             'skarmbilder': [{'sida': 'index.html', 'vy': 'mobil', 'fil': 'index-mobil.png', 'sha256': 'a' * 64, 'bytes': 10}]}
        d.update(kw)
        return d

    def test_accepts_a_valid_result(self):
        self.assertTrue(g.validate_visual(self.base())['ok'])
        self.assertFalse(g.validate_visual(self.base(ok=False, fel=['index.html: tom']))['ok'])

    def test_refuses_inconsistent_or_odd_results(self):
        for bad in (self.base(fel=['x']), self.base(ok=False), self.base(sidor=0), self.base(sidor=21),
                    self.base(vyer=['tv']), self.base(publicera=True), self.base(fel='x'),
                    self.base(tillstand={'404': 'kanske'}), self.base(skarmbilder=[{'sida': 'x'}]),
                    self.base(varningar=['x'] * 31)):
            with self.assertRaises(s.SandladaFel):
                g.validate_visual(bad)
        with self.assertRaises(s.SandladaFel):
            g.validate_visual('{"ok": true, "x": NaN}')


class RunMutations(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(); self.addCleanup(self.tmp.cleanup)
        self.tree = Path(self.tmp.name) / 'w'
        (self.tree / 'tests').mkdir(parents=True)
        (self.tree / 'kalk.py').write_text(KOD)
        (self.tree / 'tests' / 'test_kalk.py').write_text('x')

    def fake_run(self, kills):
        seen = []

        def run(work, commit, image=None, timeout=None):
            code = (Path(work) / 'kalk.py').read_text()
            seen.append(code)
            mutated = code != KOD
            return {'ok': not (mutated and kills(code)), 'fel': None}
        return run, seen

    def test_strong_tests_kill_every_mutant_and_the_export_is_untouched(self):
        run, seen = self.fake_run(lambda code: True)
        r = g.run_mutations(self.tree, DIFF, SHA, antal=3, run=run)
        self.assertTrue(r['ok']); self.assertEqual((r['korda'], r['dodade']), (3, 3))
        self.assertEqual((self.tree / 'kalk.py').read_text(), KOD, 'the export is never written')
        self.assertTrue(all(c != KOD for c in seen), 'every run saw a mutant')
        g.validate_mutation(r)

    def test_weak_tests_let_a_mutant_survive(self):
        run, _ = self.fake_run(lambda code: False)
        r = g.run_mutations(self.tree, DIFF, SHA, antal=2, run=run)
        self.assertFalse(r['ok']); self.assertTrue(r['overlevande'])
        g.validate_mutation(r)

    def test_mutants_run_the_same_project_test_folder(self):
        seen = []

        def run(work, commit, image=None, timeout=None, katalog=None):
            seen.append(katalog)
            return {'ok': (Path(work) / 'kalk.py').read_text() == KOD, 'fel': None}
        r = g.run_mutations(self.tree, DIFF, SHA, antal=2, run=run, katalog='zeus_tests/bokning')
        self.assertTrue(r['ok'])
        self.assertTrue(seen and all(k == 'zeus_tests/bokning' for k in seen))

    def test_too_large_diff_and_symlinks_are_refused(self):
        self.assertIn('för stor', g.run_mutations(self.tree, None, SHA, run=lambda *a, **k: {})['fel'])
        (self.tree / 'kalk.py').unlink()
        os.symlink('tests/test_kalk.py', self.tree / 'kalk.py')
        r = g.run_mutations(self.tree, DIFF, SHA, run=lambda *a, **k: {'ok': True})
        self.assertFalse(r['ok']); self.assertIn('symlänk', r['fel'])


class ValidateMutation(unittest.TestCase):
    def base(self, **kw):
        d = {'antal': 2, 'korda': 2, 'dodade': 2, 'overlevande': [], 'ej_korda': 0, 'platser': 4, 'sekunder': 3.0,
             'ok': True, 'mutanter': [{'fil': 'kalk.py', 'rad': 2, 'typ': 'jamforelse', 'beskrivning': 'a > b',
                                       'utfall': 'dodad'}] * 2}
        d.update(kw)
        return d

    def test_accepts_and_refuses(self):
        self.assertTrue(g.validate_mutation(self.base())['ok'])
        rad = {'fil': 'kalk.py', 'rad': 2, 'typ': 'retur', 'beskrivning': 'None'}
        for bad in (self.base(dodade=1), self.base(ok=False), self.base(overlevande=[rad], dodade=1),
                    self.base(korda=9), self.base(sekunder=float('inf')), self.base(publicera=1),
                    self.base(mutanter=[{'fil': 'x'}] * 2), self.base(fel='x')):
            with self.assertRaises(s.SandladaFel):
                g.validate_mutation(bad)
        self.assertFalse(g.validate_mutation(self.base(overlevande=[rad], dodade=1, ok=False))['ok'])


if __name__ == '__main__':
    unittest.main()
