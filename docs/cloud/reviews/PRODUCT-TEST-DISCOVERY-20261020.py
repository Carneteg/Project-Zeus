"""Hur `unittest discover` hittar projektbundna tester (underlag för #104).

Bara fasta, betrodda fixturer körs, i tillfälliga kataloger: inget nät, inga
nycklar, ingen Docker och ingen genererad kod. Kör från reporoten med varje
Python som ska prövas, till exempel:

    python3.12 -B docs/cloud/reviews/PRODUCT-TEST-DISCOVERY-20261020.py

Sandlådans avbild är python:3.12-slim (cloud/sandlada.py, IMAGE). Utfallet här
gäller värdens Python, inte containern; containerprovet körs i CI
(zeus-sandlada.yml). Avslutas med fel om något fall avviker från det
förväntade, så att en ändrad Pythonversion syns direkt.
"""
import re
import subprocess
import sys
import tempfile
from pathlib import Path

SLUG = 'lokala-ai-nyhetspoddar'  # bindestreck som i riktiga slugs ([a-z0-9-]{3,30})
GRON = ('import unittest\nfrom pathlib import Path\n'
        'class Sida(unittest.TestCase):\n'
        ' def test_rubrik(self):\n'
        '  self.assertIn("Fixtur", Path("%s/index.html").read_text())\n' % SLUG)
ROD = GRON.replace('"Fixtur"', '"Saknas"')
TEST = f'tests/{SLUG}/test_sida.py'
INIT = {'tests/__init__.py': '', f'tests/{SLUG}/__init__.py': ''}
NY = sys.version_info >= (3, 12)  # 3.12 avslutar med 5 när inget test kördes

# namn, filer, discover-argument, förväntad (returkod, körda tester eller None)
FALL = [
    ('A -s tests/<slug>, utan __init__', {TEST: GRON}, ['-s', f'tests/{SLUG}'], (0, 1)),
    ('B -s tests/<slug> -t ., utan __init__', {TEST: GRON}, ['-s', f'tests/{SLUG}', '-t', '.'], (1, None)),
    ('C -s tests/<slug> -t ., med __init__', {TEST: GRON, **INIT}, ['-s', f'tests/{SLUG}', '-t', '.'], (0, 1)),
    ('D dagens -s tests, test i undermapp utan __init__', {TEST: GRON}, ['-s', 'tests'], (5 if NY else 0, 0)),
    ('E dagens -s tests, med __init__', {TEST: GRON, **INIT}, ['-s', 'tests'], (0, 1)),
    ('F -s tests/<slug>, noll tester', {f'tests/{SLUG}/README.md': 'x'}, ['-s', f'tests/{SLUG}'], (5 if NY else 0, 0)),
    ('G -s tests/<slug>, felande test', {TEST: ROD}, ['-s', f'tests/{SLUG}'], (1, 1)),
    ('H -s tests/<slug>, katalogen saknas', {}, ['-s', f'tests/{SLUG}'], (1, None)),
    ('I bara grannprojektets tester finns', {'tests/annat-projekt/test_x.py': GRON}, ['-s', f'tests/{SLUG}'], (1, None)),
    # Föreslagen rot som aldrig kan vara en produktslug (understreck), se ARBETSKONTEXT 4.3.
    ('J -s zeus_tests/<slug>, utan __init__', {f'zeus_tests/{SLUG}/test_sida.py': GRON}, ['-s', f'zeus_tests/{SLUG}'], (0, 1)),
]


def kor(filer, argument):
    with tempfile.TemporaryDirectory(prefix='zeus-discover-') as tmp:
        rot = Path(tmp)
        (rot / SLUG).mkdir()
        (rot / SLUG / 'index.html').write_text('<h1>Fixtur</h1>')
        for rel, text in filer.items():
            fil = rot / rel
            fil.parent.mkdir(parents=True, exist_ok=True)
            fil.write_text(text)
        # -I: ingen användarsite eller PYTHONPATH; -B: ingen bytekod (som sandlådan).
        r = subprocess.run([sys.executable, '-I', '-B', '-m', 'unittest', 'discover', '-v', *argument],
                           cwd=rot, capture_output=True, text=True, timeout=60)
        ut = r.stdout + r.stderr
        korda = re.search(r'^Ran (\d+) tests?', ut, re.M)
        return r.returncode, int(korda.group(1)) if korda else None, ut


def main():
    print('Python', sys.version.split()[0])
    avvikelser = 0
    for namn, filer, argument, (kod, antal) in FALL:
        fick_kod, fick_antal, ut = kor(filer, argument)
        lika = (fick_kod, fick_antal) == (kod, antal)
        avvikelser += not lika
        orsak = re.search(r'(ImportError[^\n]*|NO TESTS RAN|FAILED[^\n]*)', ut)
        print(f"{'ok ' if lika else 'AVVIKER'} {namn:50} kod={fick_kod} körda={fick_antal}"
              f"{'  ' + orsak.group(1)[:60] if orsak else ''}")
    return 1 if avvikelser else 0


if __name__ == '__main__':
    raise SystemExit(main())
