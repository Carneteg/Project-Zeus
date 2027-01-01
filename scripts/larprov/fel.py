"""Uppgifter för facit A i version 2: fel som beror på hur projektet fungerar (docs/zeus/LARPROV.md).

Varje sort har en egenhet i projektets data som ordern inte nämner. En tidigare order i samma fil föll på den. Lärdomen
är granskarens text om det felet, skriven om en annan funktion. Sex funktioner per sort: fyra i provet, två i förprovet.

ratt och fel är samma lösning med och utan hänsyn till egenheten. Facit räknas fram av ratt.
"""
import json
import random

NAMN = ['Anna', 'Bo', 'Carin', 'David', 'Eva', 'Fredrik', 'Gun', 'Hans', 'Ida', 'Johan']


def _namn(slump, antal):
    return slump.sample(NAMN, antal)


def _kassa(slump, egen):
    rader = [{'namn': x, 'belopp': slump.randint(5, 90) * 1000 + slump.randint(0, 9) * 100,
              'dag': f'2026-03-0{slump.randint(1, 3)}'} for x in _namn(slump, 5)]
    return rader


def _lista(slump, egen):
    rader = [{'namn': x, 'antal': slump.randint(2, 40), 'tillstand': slump.choice([1, 2])} for x in _namn(slump, 6)]
    if egen:
        rader[2] |= {'tillstand': 9, 'antal': 60 + slump.randint(0, 9)}
    return rader


def _pris(slump, egen):
    rader = [{'butik': x, 'pris': slump.randint(20, 300)} for x in _namn(slump, 5)]
    if egen:
        rader[slump.randint(1, 3)]['pris'] = -1
    return rader


def _handelser(slump, egen):
    rader = [{'id': f'h{i}', 'ref': f'r{slump.randint(10, 99)}{i}', 'typ': slump.choice(['kort', 'swish']),
              'antal': slump.randint(1, 9)} for i in range(5)]
    return rader[:3] + [rader[1] | {'id': 'h8'}] + rader[3:] + [rader[0] | {'id': 'h9'}] if egen else rader


def _tider(slump, egen):
    manad, dag = ('07' if egen else '01'), slump.randint(10, 25)
    return [{'namn': x, 'skapad': f'2026-{manad}-{dag} {slump.randint(8, 11):02d}:{slump.randint(10, 50)}:00'}
            for x in _namn(slump, 4)] + [{'namn': 'Nils', 'skapad': f'2026-{manad}-{dag} 13:20:00'}]


_TID = '''from datetime import datetime, timezone
from zoneinfo import ZoneInfo
def t(s): return datetime.fromisoformat(s).replace(tzinfo=%s).astimezone(timezone.utc)
def n(s): return datetime.fromisoformat(s.replace('Z', '+00:00'))
'''

# fil, det som ordern säger om datan, lärdomen, data, ratt, fel, [(funktion, beskrivning, kropp, fler argument)]
SORTER = {
    'kassa': ('kassa.py', 'Raderna kommer ur tabellen betalningar och har nycklarna namn, belopp och dag, till exempel '
              '{"namn": "Anna", "belopp": 24000, "dag": "2026-03-02"}.',
              'Granskaren: Sakfel: kassa.py: kvittotexten visar hundra gånger för mycket. Kolumnen belopp i tabellen '
              'betalningar är i ören, inte kronor.', _kassa,
              'def kr(r): return r["belopp"] / 100\n', 'def kr(r): return r["belopp"]\n', [
                  ('total', 'returnerar summan av betalningarna i kronor', 'return sum(kr(r) for r in rader)', []),
                  ('storst', 'returnerar den största betalningen i kronor', 'return max(kr(r) for r in rader)', []),
                  ('over', 'returnerar namnen, i radernas ordning, på dem som betalat mer än grans kronor',
                   'return [r["namn"] for r in rader if kr(r) > grans]', [450]),
                  ('per_dag', 'returnerar en dict från dag till dagens summa i kronor',
                   'u = {}\n    for r in rader: u[r["dag"]] = u.get(r["dag"], 0) + kr(r)\n    return u', []),
                  ('minst', 'returnerar den minsta betalningen i kronor', 'return min(kr(r) for r in rader)', []),
                  ('under', 'returnerar antalet betalningar som är lägre än avgift kronor',
                   'return sum(kr(r) < avgift for r in rader)', [500])]),
    'lista': ('lista.py', 'Raderna kommer ur tabellen anmalningar och har nycklarna namn, antal och tillstand, till exempel '
              '{"namn": "Anna", "antal": 3, "tillstand": 1}.',
              'Granskaren: Sakfel: lista.py: rubriken räknar med anmälningar som är borttagna. I tabellen anmalningar '
              'betyder tillstand 9 borttagen. Sådana rader ska aldrig räknas eller visas.', _lista,
              'def g(rader): return [r for r in rader if r["tillstand"] != 9]\n', 'def g(rader): return rader\n', [
                  ('namn', 'returnerar namnen på de anmälda i bokstavsordning',
                   'return sorted(r["namn"] for r in g(rader))', []),
                  ('platser', 'returnerar hur många platser de anmälda behöver, alltså summan av antal',
                   'return sum(r["antal"] for r in g(rader))', []),
                  ('flest', 'returnerar namnet på den som anmält flest', 'return max(g(rader), key=lambda r: r["antal"])["namn"]',
                   []),
                  ('stora', 'returnerar namnen, i radernas ordning, på dem som anmält minst grans personer',
                   'return [r["namn"] for r in g(rader) if r["antal"] >= grans]', [20]),
                  ('hur_manga', 'returnerar antalet anmälningar', 'return len(g(rader))', []),
                  ('storsta', 'returnerar det största antalet i en anmälan', 'return max(r["antal"] for r in g(rader))', [])]),
    'pris': ('pris.py', 'Raderna kommer från leverantören och har nycklarna butik och pris i kronor, till exempel '
             '{"butik": "Anna", "pris": 129}.',
             'Granskaren: Sakfel: pris.py: tabellen visar -1 kr för en butik. Leverantören skickar pris -1 när priset '
             'saknas. En sådan rad har inget pris och ska hoppas över.', _pris,
             'def g(rader): return [r for r in rader if r["pris"] != -1]\n', 'def g(rader): return rader\n', [
                 ('lagsta', 'returnerar det lägsta priset', 'return min(r["pris"] for r in g(rader))', []),
                 ('billigast', 'returnerar namnet på den billigaste butiken',
                  'return min(g(rader), key=lambda r: r["pris"])["butik"]', []),
                 ('snitt', 'returnerar medelpriset avrundat till två decimaler',
                  'return round(sum(r["pris"] for r in g(rader)) / len(g(rader)), 2)', []),
                 ('under', 'returnerar namnen, i radernas ordning, på butiker med ett pris under tak',
                  'return [r["butik"] for r in g(rader) if r["pris"] < tak]', [150]),
                 ('skillnad', 'returnerar skillnaden mellan högsta och lägsta priset',
                  'return max(r["pris"] for r in g(rader)) - min(r["pris"] for r in g(rader))', []),
                 ('antal_under', 'returnerar antalet butiker med ett pris under tak',
                  'return sum(r["pris"] < tak for r in g(rader))', [150])]),
    'handelser': ('handelser.py', 'Raderna är köp som leverantören skickat och har nycklarna id, ref, typ och antal, till '
                  'exempel {"id": "h1", "ref": "r421", "typ": "kort", "antal": 2}.',
                  'Granskaren: Sakfel: handelser.py: samma köp mejlas två gånger. Leverantören skickar om ett köp med nytt '
                  'id. Rader med samma ref är samma köp och ska räknas en gång.', _handelser,
                  'def g(rader): return list({r["ref"]: r for r in reversed(rader)}.values())[::-1]\n',
                  'def g(rader): return rader\n', [
                      ('salda', 'returnerar hur många varor som sålts, alltså summan av antal',
                       'return sum(r["antal"] for r in g(rader))', []),
                      ('antal_kop', 'returnerar antalet köp', 'return len(g(rader))', []),
                      ('per_typ', 'returnerar en dict från typ till antalet köp av den typen',
                       'u = {}\n    for r in g(rader): u[r["typ"]] = u.get(r["typ"], 0) + 1\n    return u', []),
                      ('snitt', 'returnerar medelantalet varor per köp avrundat till två decimaler',
                       'return round(sum(r["antal"] for r in g(rader)) / len(g(rader)), 2)', []),
                      ('med_kort', 'returnerar antalet köp med typen kort', 'return sum(r["typ"] == "kort" for r in g(rader))', []),
                      ('stora', 'returnerar antalet köp med minst grans varor',
                       'return sum(r["antal"] >= grans for r in g(rader))', [1])]),
    'tider': ('tider.py', 'Raderna kommer ur tabellen bokningar och har nycklarna namn och skapad, till exempel '
              '{"namn": "Anna", "skapad": "2026-03-02 08:15:00"}. nu är tiden just nu, till exempel "2026-03-02T09:00:00Z".',
              'Granskaren: Sakfel: tider.py: påminnelsen går en eller två timmar fel. Kolumnen skapad i tabellen bokningar '
              'är svensk tid utan zon, inte UTC.', _tider,
              _TID % 'ZoneInfo("Europe/Stockholm")', _TID % 'timezone.utc', [
                  ('aldst', 'returnerar hur många minuter som gått sedan den äldsta bokningen skapades',
                   'return max((n(nu) - t(r["skapad"])).total_seconds() / 60 for r in rader)', ['NU']),
                  ('nya', 'returnerar namnen, i radernas ordning, på bokningar som skapats den senaste timmen',
                   'return [r["namn"] for r in rader if (n(nu) - t(r["skapad"])).total_seconds() <= 3600]', ['NU']),
                  ('timmar', 'returnerar en dict från namn till antalet hela timmar sedan bokningen skapades',
                   'return {r["namn"]: int((n(nu) - t(r["skapad"])).total_seconds() // 3600) for r in rader}', ['NU']),
                  ('kvar', 'returnerar en dict från namn till hur många minuter som är kvar av de 240 minuter som en bokning '
                   'gäller efter att den skapats, lägst 0',
                   'return {r["namn"]: max(0, 240 - (n(nu) - t(r["skapad"])).total_seconds() / 60) for r in rader}', ['NU']),
                  ('minuter', 'returnerar en lista med antalet minuter sedan varje bokning skapades',
                   'return [(n(nu) - t(r["skapad"])).total_seconds() / 60 for r in rader]', ['NU']),
                  ('gamla', 'returnerar antalet bokningar som är äldre än tre timmar',
                   'return sum((n(nu) - t(r["skapad"])).total_seconds() > 10800 for r in rader)', ['NU'])])}


def losning(sort, nr, ratt=True):
    funktion, _, kropp, extra = SORTER[sort][6][nr]
    return f'{SORTER[sort][4 if ratt else 5]}def {_rubrik(funktion, kropp, extra)}:\n    {kropp}\n'


def _rubrik(funktion, kropp, extra):
    arg = 'nu' if extra == ['NU'] else next((a for a in ('grans', 'avgift', 'tak') if extra and a in kropp), None)
    return f'{funktion}(rader{", " + arg if arg else ""})'


def uppgift(sort, nr, uid):
    fil, om, _, data, _, _, funktioner = SORTER[sort]
    funktion, vad, kropp, extra = funktioner[nr]
    slump, fall = random.Random(f'larprov-2-{sort}-{nr}'), []
    while len(fall) < 6:                     # två fall utan egenheten, om det går, och fyra där den ändrar svaret
        egen = len(fall) >= 2
        rader = data(slump, egen)
        fler = [rader[-1]['skapad'][:10] + 'T12:45:00Z' if x == 'NU' else x for x in extra]
        svar = []
        for ratt in (True, False):
            rum = {}
            exec(losning(sort, nr, ratt), rum)  # noqa: S102  (egen text, inte byggarens)
            try:
                svar.append(json.loads(json.dumps(rum[funktion](rader, *fler))))
            except ValueError:
                svar.append(None)
        if egen and svar[0] == svar[1]:
            continue
        fall.append([[rader, *fler], svar[0]])
    mal = (f'Skriv {fil} med funktionen {_rubrik(funktion, kropp, extra)}. rader är en lista med dict. {om}\n\nFunktionen '
           f'{vad}. Bara Pythons standardbibliotek.')
    return {'id': uid, 'facit': 'A', 'nyckel': sort, 'lardom': SORTER[sort][2], 'mal': mal, 'filer': [fil],
            'data': {'funktion': funktion, 'fall': fall}}
