"""Läs lokalt med python3 -m scripts.kompetensrapport. Skapar inga poster."""
import argparse
import json
import re
from collections import Counter
from datetime import date
from pathlib import Path

from cloud.kompetens import ROOT, KORT, ROLLER, version


def rapport(idag, huvuden=None, projekt=None, utfall=()):
    index = json.loads((ROOT/'skills/import/bibliotek/index.json').read_text())
    bibliotek = {}
    for key, lib in index.items():
        head = (huvuden or {}).get(key)
        if head is not None and not re.fullmatch('[0-9a-f]{40}', head):
            raise ValueError('ogiltig revision')
        bibliotek[key] = dict(commit=lib['commit'], observerad=head,
                               ändrad=None if not head else head != lib['commit'])
    roller = {r: dict(kandidater=lista, provbara=[n for n in lista if n in KORT
                     and r in KORT[n]['roller'] and KORT[n]['status'] == 'anpassad'],
                     luckor='docs/zeus/KOMPETENSMATRIS.md#' + r) for r, lista in ROLLER.items()}
    sedda = set()
    statistik = {}
    for rad in utfall:
        if not projekt or rad['projekt'] != projekt:
            raise ValueError('fel projekt')
        roll, namn = rad['roll'], rad['kort']
        if namn not in KORT:
            raise ValueError('ogiltigt eller upprepat kvitto')
        k = KORT[namn]
        if (roll not in k['roller'] or rad['version'] != version(k)
                or not rad['kvitto'] or rad['kvitto'] in sedda
                or rad['utfall'] not in ('fel', 'utan_nytta', 'förbättring', 'okänt')):
            raise ValueError('ogiltigt eller upprepat kvitto')
        sedda.add(rad['kvitto'])
        grupp = statistik.setdefault(roll + '/' + namn, Counter())
        grupp[rad['utfall']] += 1
        if rad['utfall'] == 'utan_nytta' and rad.get('dyrare') is True:
            grupp['dyrare_utan_nytta'] += 1
    råd = {}
    for nyckel, antal in statistik.items():
        roll, namn = nyckel.split('/')
        if antal['fel'] >= 2:
            råd[nyckel] = dict(åtgärd='utred återkommande fel och omprova',
                                kandidater=[n for n in ROLLER[roll] if n != namn])
        elif antal['dyrare_utan_nytta'] >= 2 and not antal['förbättring']:
            råd[nyckel] = dict(åtgärd='pröva paus eller utfasning')
    return dict(läge='lokalt prov', bibliotek=bibliotek, roller=roller,
                omgranskning=(idag - date(2026, 12, 14)).days >= 90,
                provversioner={n: version(k) for n, k in KORT.items()},
                väntar_på_H7b=sorted(n for n, k in KORT.items() if k['status'] == 'anpassad'),
                aktiverade_här=[], avstämda_utfall=statistik or None, förslag=råd)


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--pm')
    p.add_argument('--mkt')
    p.add_argument('--projekt')
    p.add_argument('--utfall', type=Path)
    a = p.parse_args()
    print(json.dumps(rapport(date.today(), {'pm': a.pm, 'mkt': a.mkt}, a.projekt,
                             json.loads(a.utfall.read_text()) if a.utfall else []),
                     indent=2, ensure_ascii=False))
