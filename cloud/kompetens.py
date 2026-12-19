"""Lokalt H7-underlag. Ingen dispatch, behörighetsgivning eller åtkomst till upstream."""
import hashlib
import json
from datetime import date
from pathlib import Path
from uuid import UUID

from cloud_runtime import PROJEKTBUNDET_MAL, zeus_kontext

ROOT = Path(__file__).resolve().parents[1]
META = ROOT / 'skills/zeus'
FAKTA = {'verifierat', 'extern', 'observation'}
KLASSER = FAKTA | {'uppskattning', 'hypotes', 'antagande', 'saknas'}
KORT = json.loads((META/'metoder.json').read_text())
ROLLER = json.loads((META/'roller.json').read_text())
RAM = ('Internt metodprov. Följ rollpaket, mandat och budget. Ingen extern åtgärd. '
       'Ange källa och datum. Skilj fakta, extern uppgift, observation, uppskattning, '
       'hypotes, antagande och saknat underlag.\n')


def version(kort):
    return hashlib.sha256(json.dumps(kort, sort_keys=True).encode()).hexdigest()


def giltig(post, projekt, idag, typ):
    if not post or post.get('projekt') != projekt or not post.get('referens', '').strip():
        return False
    try:
        start, slut = (date.fromisoformat(post[k]) for k in ('kontroll', 'giltig_till'))
    except (ValueError, KeyError, TypeError):
        return False
    tillåtna = FAKTA | {'antagande', 'uppskattning'} if typ == 'kalkyl' else FAKTA
    return (start <= idag <= slut and post.get('klass') in tillåtna
            and (typ != 'alternativ' or (idag - start).days <= 7))


def torrprov(goal, *, projekt, roll, fas, uppdrag, problem, mål, underlag, idag,
             analysmandat, budget_ok, tokenutrymme):
    """Parametrar från provledaren, aldrig från agentens fritext. Returnerar högst ett kort."""
    m = PROJEKTBUNDET_MAL.match(goal)
    if not m or not m[3] or m[3] != projekt or str(UUID(projekt)) != projekt or (
            not m[0].endswith(f'[ROLL:{roll} {projekt}]')):
        raise ValueError('fel projekthuvud')
    if analysmandat is not True or budget_ok is not True or type(tokenutrymme) is not int:
        raise ValueError('oklar ram')
    val = [(namn, k) for namn, k in KORT.items() if k['status'] == 'anpassad'
           and namn in ROLLER.get(roll, []) and roll in k['roller'] and fas in k['faser']
           and (uppdrag, problem, mål) == (k['uppdrag'], k['problem'], k['mål'])]
    if len(val) != 1:
        raise ValueError('inget entydigt kort')
    namn, k = val[0]
    saknas = [s for s in k['källor'] if not giltig(underlag.get(s), projekt, idag, s)]
    if saknas:
        raise ValueError('saknat underlag för ' + ', '.join(saknas))
    extra = '\n' + RAM + k['text']
    # Konservativ övre gräns för tillägget vid byte-BPE. Ingen faktureringsuppgift.
    tak = len(extra.encode())
    if tak > min(600, tokenutrymme):
        raise ValueError('otillräckligt tokenutrymme')
    bas = goal + zeus_kontext(goal, '', 'text')
    return dict(namn=namn, version=version(k), kontroll=bas, prov=bas + extra,
                tillägg=extra, max_byte=tak, operativ=False)


def överlämning(steg, källor, plan):
    """Kräv hela den avtalade kedjan inklusive varje beroende och belägg."""
    if not plan or len(steg) != len(plan):
        raise ValueError('ofullständig kedja')
    klara = set()
    for rad, (roll, namn, krav) in zip(steg, plan):
        if (not rad['id'] or rad['id'] in klara or rad['roll'] != roll
                or rad['extern'] is not False or set(rad.get('fran', [])) != set(krav) or not set(krav) <= klara
                or not rad['leverans'].strip() or not rad['granskningskrav'].strip()
                or not rad['belagg'] or not set(rad['belagg']) <= källor
                or any(n not in KORT or roll not in KORT[n]['roller'] or n not in rad['leverans'] for n in namn)):
            raise ValueError('ogiltig överlämning')
        klara.add(rad['id'])
    return len(klara)
