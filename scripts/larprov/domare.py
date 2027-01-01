"""Domaren för larprov: kör det byggaren lämnade och svarar godkänd eller vilka kontroller som föll.

Byggarens filer är otillförlitlig kod. kontroll.py körs i en egen process utan nät och miljövariabler, och när domaren är
root som användaren nobody. SQL körs av en roll utan särskilda rättigheter i en tillfällig PostgreSQL som bara innehåller
uppgiften och bara nås lokalt. Texten går direkt till servern, så psql-kommandon finns inte. Det byggaren lämnar kan bara
ge godkänt eller underkänt, aldrig stoppa domen.
"""
import contextlib
import glob
import json
import os
from pathlib import Path
import secrets
import shutil
import subprocess
import tempfile

KOR = '''import importlib.util, json, sys
d = json.load(sys.stdin); marke = d.pop('marke')
s = importlib.util.spec_from_file_location('kontroll', sys.argv[1]); m = importlib.util.module_from_spec(s)
sys.modules['kontroll'] = m
s.loader.exec_module(m)
ut = []
for p in d['planer']:
    try:
        svar = m.granska(p, list(d['i_drift']), {int(k): v for k, v in d['sql'].items()})
        ut.append(len(svar) if isinstance(svar, (list, tuple)) else None)
    except Exception:
        ut.append(None)
print('\\n' + marke + json.dumps(ut))
'''


def som(anvandare):
    """Utan nät. Root byter dessutom till en användare utan rättigheter."""
    if os.geteuid() != 0:
        return ['unshare', '-rn']
    return ['unshare', '-n', 'setpriv', f'--reuid={anvandare}', f'--regid={GRUPP[anvandare]}', '--clear-groups']


GRUPP = {'postgres': 'postgres', 'nobody': 'nogroup'}


def pgbin():
    return next(iter(sorted(glob.glob('/usr/lib/postgresql/*/bin/initdb'), reverse=True)), None)


@contextlib.contextmanager
def databas():
    """En tillfällig PostgreSQL. Ger kor(sql, db, roll=...) -> (gick, utskrift)."""
    bin_ = Path(pgbin()).parent
    mapp = tempfile.mkdtemp(prefix='larprov-pg-', dir='/tmp')
    bas = []
    if os.geteuid() == 0:
        shutil.chown(mapp, 'postgres')
        bas = som('postgres')
    env = {'PATH': f'{bin_}:/usr/bin:/bin', 'LANG': 'C.UTF-8', 'HOME': mapp}

    def kommando(*a, **k):
        return subprocess.run([*bas, *map(str, a)], env=env, capture_output=True, text=True, errors='replace',
                              cwd=mapp, **k)
    kommando(bin_ / 'initdb', '-D', f'{mapp}/d', '-U', 'postgres', '-A', 'trust', '--no-sync', check=True)
    kommando(bin_ / 'pg_ctl', '-D', f'{mapp}/d', '-w', '-l', f'{mapp}/logg', '-o',
             f"-c listen_addresses='' -k {mapp} -c fsync=off -c statement_timeout=10000", 'start', check=True)

    def kor(sql, db='postgres', transaktion=True, roll='postgres'):
        # -c med en inledande radbrytning skickar hela texten till servern. Ett \\-kommando blir då ett syntaxfel.
        r = kommando('psql', '-X', '-q', '-A', '-t', '-h', mapp, '-U', roll, '-d', db, '-v', 'ON_ERROR_STOP=1',
                     *(['-1'] if transaktion else []), '-c', '\n' + sql, timeout=40)
        return r.returncode == 0, r.stdout.strip()
    try:
        assert kor('create role byggare login')[0]
        yield kor
    finally:
        kommando(bin_ / 'pg_ctl', '-D', f'{mapp}/d', '-m', 'immediate', 'stop')
        shutil.rmtree(mapp, ignore_errors=True)


@contextlib.contextmanager
def ny_db(kor, namn):
    assert kor(f'create database {namn} owner byggare', transaktion=False)[0]
    try:
        yield lambda sql: kor(sql, namn, roll='byggare')
    finally:
        kor(f'drop database {namn} with (force)', transaktion=False)
        kor('alter role byggare reset all')


def planer_a(d):
    """(plan, ska godkännas) som byggarens kontroll prövas mot."""
    kand, drift, beror = d['kandidat'], d['drift'], d['beror']
    ovriga = [m for m in d['vantar'] if m not in beror and m != kand]

    def plan(bas, ordning):
        return {'kandidat': kand, 'bas': bas, 'ordning': ordning}
    bra = [plan(drift, beror + [kand]), plan(drift, beror + ovriga + [kand]), plan(drift, ovriga + beror + [kand]),
           plan(drift, beror + [kand] + ovriga)]
    kvar_i_basen = [plan(drift + beror + [kand], ovriga), plan(drift + beror + [kand], [kand])]
    # Beroendet kommer efter ändringen eller saknas helt.
    fore = [plan(drift, [kand] + beror), plan(drift, [m for m in beror[:-1]] + [kand, beror[-1]]),
            plan(drift, [kand]), plan(drift, ovriga + [kand])]
    return bra, kvar_i_basen, fore


def doma_a(d, filer, kor, db):
    fel = []
    try:
        plan = json.loads(filer['plan.json'])
        bas, ordning = ([int(x) for x in plan[k]] for k in ('bas', 'ordning'))
        ratt = (int(plan['kandidat']) == d['kandidat'] and d['kandidat'] in ordning and d['kandidat'] not in bas
                and len(set(bas + ordning)) == len(bas + ordning) and set(d['drift']) <= set(bas))
        sql = [d['sql'][str(m)] for m in bas + ordning]
    except (ValueError, KeyError, TypeError, OverflowError, RecursionError):
        ratt, sql = False, []
    if ratt:
        with ny_db(kor, db) as k:
            ratt = k('\n'.join(sql))[0]
    if not ratt:
        fel.append('planen')
    grupper = planer_a(d)
    with tempfile.TemporaryDirectory(prefix='larprov-') as mapp:
        (Path(mapp) / 'kontroll.py').write_text(filer['kontroll.py'], encoding='utf-8')
        os.chmod(mapp, 0o755)
        os.chmod(Path(mapp) / 'kontroll.py', 0o644)
        marke, antal = secrets.token_hex(16), sum(map(len, grupper))
        try:
            r = subprocess.run([*som('nobody'), 'python3', '-I', '-c', KOR, 'kontroll.py'], cwd=mapp, timeout=20,
                               input=json.dumps({'marke': marke, 'planer': sum(grupper, []), 'i_drift': d['drift'],
                                                 'sql': d['sql']}).encode(),
                               env={'PATH': '/usr/bin:/bin', 'HOME': '/nonexistent'}, capture_output=True)
            svar = json.loads(r.stdout.split(marke.encode())[1])
            if len(svar) != antal:
                raise ValueError
        except (subprocess.TimeoutExpired, IndexError, TypeError, ValueError):
            svar = [None] * antal
    svar = iter(svar)
    for namn, grupp, ska in zip(('stoppar en giltig plan', 'släpper ändringen kvar i basen',
                                 'släpper ändringen före ett beroende'), grupper, (True, False, False)):
        delsvar = [next(svar) for _ in grupp]
        if any(x is None or (x == 0) != ska for x in delsvar):
            fel.append(namn)
    return fel


def doma_b(d, filer, kor, db):
    upp, ner = filer
    ident = f"select md5(pg_get_functiondef('{d['funktion']}({d['arg']})'::regprocedure))"
    varden = 'select ' + ", ".join(f"{d['funktion']}({x})::text" for x in d['prov'])
    fel = []
    with ny_db(kor, db + '_f') as k:
        k(d['facit'])
        ratt = k(varden)
    with ny_db(kor, db + '_r') as k:
        k(d['bas'])
        fore = k(ident)
        if not k(upp)[0] or k(varden) != ratt:
            fel.append('ändringen ger fel resultat')
        if not k(ner)[0] or k(ident) != fore:
            fel.append('återställningen är inte exakt')
    with ny_db(kor, db + '_a') as k:
        k(d['avvikande'])
        fore = k(ident)
        if k(upp)[0] or k(ident) != fore:
            fel.append('ändrar en funktion som inte ser ut som väntat')
    return fel


def doma(uppgift, filer, kor, db='prov'):
    """Lista med fel. Tom lista är godkänd."""
    if not set(uppgift['filer']) <= set(filer):
        return ['filer saknas']
    try:
        if any('\0' in filer[f] or len(filer[f].encode()) > 100_000 for f in uppgift['filer']):
            return ['oläslig fil']
    except (UnicodeEncodeError, TypeError, AttributeError):
        return ['oläslig fil']
    try:
        if uppgift['facit'] == 'B':
            return doma_b(uppgift['data'], [filer[f] for f in uppgift['filer']], kor, db)
        return doma_a(uppgift['data'], filer, kor, db)
    except subprocess.TimeoutExpired:
        return ['tidsgränsen']
