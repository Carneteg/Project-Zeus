#!/usr/bin/env python3
"""Mät provkörningen (scripts/provkor_plan.py) mot ordrar som redan är avgjorda.

    python3 -m scripts.provkor_historik --underlag planer.json --ordrar ordrar.json --repon <mapp med projektrepon>

planer.json är {plan-id: underlag} och ordrar.json en lista ur zeus_byggorder: slug, plan, del, forsok, status, skapad,
uppd, titel, mal, klart, sok. Filerna innehåller projektens planer och sparas **utanför repot**, som är publikt. Varje
order provkörs mot repots main vid den tid då ordern skapades, med ordertexten som den löd då. Inget skrivs och inga
modeller anropas.

Ordrar före K1_FRAN prövas utan K1, eftersom grinden inte fanns då. Övriga regler är dagens: svaret är vad provkörningen
hade sagt i dag, inte vad kedjan sa då.
"""
import argparse
from concurrent.futures import ProcessPoolExecutor
import copy
import json
from pathlib import Path
import subprocess
import sys
import tempfile

ROT = Path(__file__).resolve().parents[1]
if str(ROT) not in sys.path:
    sys.path.insert(0, str(ROT))

from scripts import provkor_plan as pp  # noqa: E402

K1_FRAN = '2026-12-17T09:01'  # 466 i drift
KRAVPROV_FRAN = '2026-12-12'


def namn(o):
    return f"{o['plan'][:4]}/{o['del']}/{o['forsok']}"


def underlag_da(underlag, o, ordrar):
    """Planens underlag som det var när ordern skapades, och vilka delar som då var klara."""
    u = copy.deepcopy(underlag)
    for d in u['plan']['delar']:
        if d.get('nr') == o['del']:
            d.update(titel=o['titel'], mal=o['mal'], klart_nar=o['klart'], sokvagar=o['sok'])
    u.setdefault('installningar', {})['kravprov'] = o['skapad'] >= KRAVPROV_FRAN
    if o.get('projektklass'):
        u['projekt']['k1'] = (u['projekt'].get('k1') or {}) | {'projektklass': o['projektklass']}
    klara = sorted({x['del'] for x in ordrar
                    if x['plan'] == o['plan'] and x['status'] == 'godkand' and x['uppd'] <= o['skapad']})
    return u, klara


def prova(jobb):
    underlag, o, ordrar, kalla = jobb
    git = ['git', '-C', str(kalla)]
    sha = subprocess.run([*git, 'rev-list', '-1', '--before=' + o['skapad'], 'origin/HEAD'],
                         check=True, capture_output=True, text=True).stdout.strip()
    rad = {'order': namn(o), 'status': o['status'], 'sha': sha, 'stopp': None}
    if not sha:
        return rad
    u, klara = underlag_da(underlag, o, ordrar)
    with tempfile.TemporaryDirectory(prefix='provkor-historik-') as mapp:
        subprocess.run(['git', 'clone', '-q', str(kalla), f'{mapp}/r'], check=True)
        subprocess.run(['git', '-C', f'{mapp}/r', 'checkout', '-q', sha], check=True)
        k1 = pp.kor_k1 if o['skapad'] >= K1_FRAN else (lambda *_: [])
        ut = pp.provkor(u, f'{mapp}/r', klara, k1_fel=k1)
    rad['stopp'] = [f"{f['grind']}: {f['text']}" for f in ut['fynd'] if f['niva'] == 'stopp' and o['del'] in f['delar']]
    return rad


def summera(rader):
    matta = [r for r in rader if r['stopp'] is not None]
    bra = [r for r in matta if r['status'] == 'godkand']
    fel = [r for r in matta if r['status'] in ('underkand', 'stoppad')]
    return {'matta': len(matta), 'utan_repo': len(rader) - len(matta),
            'godkanda': len(bra), 'falska_stopp': [r['order'] for r in bra if r['stopp']],
            'misslyckade': len(fel), 'fangade': [r['order'] for r in fel if r['stopp']]}


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--underlag', type=Path, required=True)
    p.add_argument('--ordrar', type=Path, required=True)
    p.add_argument('--repon', type=Path, required=True)
    p.add_argument('--json', type=Path)
    a = p.parse_args(argv)
    planer, ordrar = (json.loads(f.read_text(encoding='utf-8')) for f in (a.underlag, a.ordrar))
    jobb = [(planer[o['plan']], o, ordrar, a.repon.resolve() / o['slug']) for o in ordrar]
    with ProcessPoolExecutor(4) as pool:
        rader = list(pool.map(prova, jobb))
    svar = summera(rader)
    if a.json:
        a.json.write_text(json.dumps({'summa': svar, 'rader': rader}, ensure_ascii=False, indent=1), encoding='utf-8')
    print(json.dumps(svar, ensure_ascii=False, indent=1))
    return 0


if __name__ == '__main__':
    sys.exit(main())
