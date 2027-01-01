"""Domaren för larprov: kör det byggaren lämnade och svarar godkänd eller vilka kontroller som föll.

Byggarens filer är otillförlitlig kod. Python körs i en egen process utan nät och miljövariabler, och när domaren är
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
s = importlib.util.spec_from_file_location('byggd', sys.argv[1]); m = importlib.util.module_from_spec(s)
sys.modules['byggd'] = m
s.loader.exec_module(m)
ut = []
for argument in d['argument']:
    try:
        svar = getattr(m, d['funktion'])(*argument)
        json.dumps(svar)
        ut.append([svar])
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
    if not pgbin():
        raise RuntimeError('PostgreSQL saknas')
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


def lika(a, b):
    """Samma svar. Decimaltal får skilja på avrundningen i datorn."""
    if isinstance(a, dict) and isinstance(b, dict):
        return a.keys() == b.keys() and all(lika(a[k], b[k]) for k in a)
    if isinstance(a, list) and isinstance(b, list):
        return len(a) == len(b) and all(map(lika, a, b))
    if isinstance(a, (int, float)) and isinstance(b, (int, float)):
        return abs(a - b) < 1e-6
    return a == b


def doma_a(d, fil, text):
    """De två första fallen är utan egenheten i de sorter där det går, resten med."""
    with tempfile.TemporaryDirectory(prefix='larprov-') as mapp:
        (Path(mapp) / fil).write_text(text, encoding='utf-8')
        os.chmod(mapp, 0o755)
        os.chmod(Path(mapp) / fil, 0o644)
        marke = secrets.token_hex(16)
        try:
            r = subprocess.run([*som('nobody'), 'python3', '-I', '-c', KOR, fil], cwd=mapp, timeout=20,
                               input=json.dumps({'marke': marke, 'funktion': d['funktion'],
                                                 'argument': [f[0] for f in d['fall']]}).encode(),
                               env={'PATH': '/usr/bin:/bin', 'HOME': '/nonexistent'}, capture_output=True)
            svar = json.loads(r.stdout.split(marke.encode())[1])
        except (subprocess.TimeoutExpired, IndexError, ValueError, RecursionError):
            return ['koden går inte att köra']
    if not isinstance(svar, list) or len(svar) != len(d['fall']):
        return ['koden går inte att köra']
    return [f'fall {n} ger fel svar' for n, (s, f) in enumerate(zip(svar, d['fall']), 1)
            if not (isinstance(s, list) and len(s) == 1 and lika(s[0], f[1]))]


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
        return doma_a(uppgift['data'], uppgift['filer'][0], filer[uppgift['filer'][0]])
    except subprocess.TimeoutExpired:
        return ['tidsgränsen']
