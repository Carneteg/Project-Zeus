"""Parallell molnkörning per projekt: concurrency-grupperna i molnflödena och det globala taket (jobbet plats).

Grupputtrycken läses ur workflowfilerna och räknas ut med en liten utvärderare av GitHubs uttryck (&&, ||, format,
strängar och inputs.*), så att provet visar vad GitHub faktiskt får: två projekt får olika grupper, samma projekt
samma grupp i båda flödena, och Zeus egna uppdrag en egen grupp som inget projekt kan få.
"""
from __future__ import annotations

import importlib.util
import re
import shutil
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WF = ROOT / '.github' / 'workflows'
spec = importlib.util.spec_from_file_location('zeus_moln_plats', ROOT / '.github' / 'zeus_moln_plats.py')
plats = importlib.util.module_from_spec(spec)
spec.loader.exec_module(plats)

A = '11111111-1111-4111-8111-111111111111'
B = '22222222-2222-4222-8222-222222222222'


def _uttryck(text: str, inputs: dict) -> str:
    """Utvärderar ett GitHub-uttryck av formen som står i grupperna (JS-lik sanningshalt: '' är falskt)."""
    tokens = re.findall(r"'(?:[^']|'')*'|&&|\|\||[(),]|[A-Za-z_][\w.-]*", text)
    pos = 0

    def nasta():
        nonlocal pos
        pos += 1
        return tokens[pos - 1]

    def primar():
        t = nasta()
        if t.startswith("'"):
            return t[1:-1].replace("''", "'")
        if t == '(':
            v = eller()
            assert nasta() == ')'
            return v
        if t == 'format':
            assert nasta() == '('
            args = [eller()]
            while tokens[pos] == ',':
                nasta()
                args.append(eller())
            assert nasta() == ')'
            return re.sub(r'\{(\d+)\}', lambda m: str(args[int(m.group(1)) + 1]), args[0])
        if t.startswith('inputs.'):
            return inputs.get(t[len('inputs.'):], '')
        raise AssertionError(f'okänt uttryck {t!r}')

    def och():
        v = primar()
        while pos < len(tokens) and tokens[pos] == '&&':
            nasta()
            h = primar()
            v = h if v else v
        return v

    def eller():
        v = och()
        while pos < len(tokens) and tokens[pos] == '||':
            nasta()
            h = och()
            v = v if v else h
        return v

    v = eller()
    assert pos == len(tokens), tokens[pos:]
    return v


def grupp(flode: str, **inputs) -> str:
    text = (WF / flode).read_text(encoding='utf-8')
    rad = re.search(r'(?m)^concurrency:\n  group: (.+)$', text).group(1)
    return re.sub(r'\$\{\{(.*?)\}\}', lambda m: _uttryck(m.group(1), inputs), rad)


class ConcurrencyPerProjekt(unittest.TestCase):
    def test_tva_projekt_far_olika_grupper_och_zeus_egen_grupp(self):
        ga, gb, gz = grupp('zeus-cloud-run.yml', projekt=A), grupp('zeus-cloud-run.yml', projekt=B), grupp('zeus-cloud-run.yml')
        self.assertEqual(ga, f'zeus-cloud-executor-projekt-{A}')
        self.assertEqual(gb, f'zeus-cloud-executor-projekt-{B}')
        self.assertEqual(gz, 'zeus-cloud-executor-zeus')
        self.assertEqual(len({ga, gb, gz}), 3)
        # Samma uträkning som skriptet (en källa för rapporter och databasens dispatch).
        for p in ('', A, B):
            self.assertEqual(grupp('zeus-cloud-run.yml', projekt=p), plats.grupp(p))

    def test_samma_projekt_krockar_aldrig_mellan_flodena(self):
        self.assertEqual(grupp('zeus-build-live.yml', projekt=A), grupp('zeus-cloud-run.yml', projekt=A))
        self.assertEqual(grupp('zeus-cloud-run.yml', projekt=A), grupp('zeus-cloud-run.yml', projekt=A))

    def test_zeus_blockeras_aldrig_av_projekt(self):
        zeus = grupp('zeus-cloud-run.yml')
        for p in (A, B, 'zeus', ''):
            self.assertNotEqual(grupp('zeus-build-live.yml', projekt=p), zeus, p)
            if p:
                self.assertNotEqual(grupp('zeus-cloud-run.yml', projekt=p), zeus, p)
        self.assertEqual(grupp('zeus-build-live.yml'), 'zeus-cloud-executor-projekt-okant')
        self.assertEqual(grupp('zeus-cloud-preflight.yml'), zeus)

    def test_ingen_global_seriegrupp_finns_kvar(self):
        for p in WF.glob('*.yml'):
            self.assertNotRegex(p.read_text(encoding='utf-8'), r'(?m)^\s+group:\s*zeus-cloud-executor\s*$', p.name)

    def test_projekt_ar_valfri_indata_och_valideras_fore_nycklar(self):
        for flode in ('zeus-cloud-run.yml', 'zeus-build-live.yml'):
            text = (WF / flode).read_text(encoding='utf-8')
            self.assertRegex(text, r"(?m)^      projekt:\n        description: .+\n        required: false\n        default: ''\n")
        live = (WF / 'zeus-build-live.yml').read_text(encoding='utf-8')
        self.assertLess(live.index("re.fullmatch('(' + uuid + ')?', os.environ.get('ZEUS_PROJEKT_ID', ''))"), live.index('secrets.'))
        # zeus-cloud-run.yml: jobbet plats står sist i filen men run_once (nycklarna) väntar på det (needs).
        run = (WF / 'zeus-cloud-run.yml').read_text(encoding='utf-8')
        jobb = run[run.index('\n  plats:\n'):]
        self.assertIn('  run_once:\n    needs: plats\n', run)
        self.assertLess(jobb.index('Validate the project id'), jobb.index('zeus_moln_plats.py'))
        self.assertNotIn('secrets.', jobb)
        self.assertNotIn('environment:', jobb)
        self.assertIn('actions: read', jobb)
        self.assertIn('python3 .github/zeus_moln_plats.py', jobb)
        self.assertIn('ZEUS_PROJEKT_ID: ${{ inputs.projekt }}', run[run.index('Run exactly the requested cloud run'):])

    @unittest.skipUnless(shutil.which('bash'), 'bash krävs')
    def test_valideringssteget_avvisar_annat_an_uuid(self):
        run = (WF / 'zeus-cloud-run.yml').read_text(encoding='utf-8')
        skript = re.search(r"Validate the project id before anything else\n.*?run: \|\n(.*?)\n      - uses:", run, re.S).group(1)
        skript = '\n'.join(r[10:] for r in skript.splitlines())
        for varde, kod in (('', 0), (A, 0), ('zeus', 64), ('AAAAAAAA-1111-4111-8111-111111111111', 64), (A + '\nx', 64), ("x' || true", 64)):
            r = subprocess.run(['bash', '-c', skript], env={'ZEUS_PROJEKT_ID': varde}, capture_output=True)
            self.assertEqual(r.returncode, kod, varde)
            self.assertEqual(plats.projekt_giltigt(varde), kod == 0, varde)


class GlobaltTak(unittest.TestCase):
    def korning(self, *aktiva, egen=100, tak='2', fel=0):
        anrop = {'n': 0, 'sov': 0}
        tid = {'t': 0.0}

        def hamta(api, repo, token):
            anrop['n'] += 1
            if anrop['n'] <= fel:
                raise OSError('nät')
            return [{'id': i, 'status': s} for i, s in aktiva]

        def sov(s):
            anrop['sov'] += 1
            tid['t'] += s

        env = {'GITHUB_RUN_ID': str(egen), 'GITHUB_REPOSITORY': 'o/r', 'GITHUB_TOKEN': 'x',
               'ZEUS_MOLN_MAX_PARALLELL': tak, 'ZEUS_PLATS_VANTA_S': '60'}
        return plats.main(env, hamta=hamta, sov=sov, klocka=lambda: tid['t']), anrop

    def test_aldsta_far_plats_nyare_vantar_inom_taket(self):
        self.assertEqual(self.korning((90, 'in_progress'))[0], 0)
        self.assertEqual(self.korning((90, 'in_progress'), (95, 'queued'), (120, 'in_progress'))[0], 75)
        # Nyare körningar och färdiga räknas inte; den egna räknas inte.
        self.assertEqual(self.korning((100, 'in_progress'), (120, 'in_progress'), (80, 'completed'))[0], 0)

    def test_natfel_provas_igen_och_taket_galler_alltid(self):
        kod, anrop = self.korning(egen=100, fel=1)
        self.assertEqual(kod, 0)
        self.assertEqual(anrop['sov'], 1)
        kod, _ = self.korning(egen=100, fel=99)
        self.assertEqual(kod, 75)

    def test_taket_har_standard_och_granser(self):
        self.assertEqual([plats.tak(v) for v in (None, '', 'x', '0', '4', '999')], [3, 3, 3, 1, 4, 20])
        self.assertTrue(plats.ledig(10, [{'id': 5, 'status': 'in_progress'}], 2))
        self.assertFalse(plats.ledig(10, [{'id': 5, 'status': 'in_progress'}, {'id': 6, 'status': 'queued'}], 2))


if __name__ == '__main__':
    unittest.main()
