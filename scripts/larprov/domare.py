"""Domaren för larprov: kör det byggaren lämnade och svarar godkänd eller vilka kontroller som föll.

Byggarens filer är otillförlitlig kod. kontroll.py körs i en egen process utan nät, miljövariabler och hemmapp. SQL körs
i en tillfällig PostgreSQL som bara innehåller uppgiften och bara nås lokalt. psql-metakommandon och program nekas.
"""
import contextlib
import glob
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

KOR = '''import importlib.util, json, sys
s = importlib.util.spec_from_file_location('kontroll', sys.argv[1]); m = importlib.util.module_from_spec(s)
sys.modules['kontroll'] = m
s.loader.exec_module(m)
d = json.load(sys.stdin); ut = []
for p in d['planer']:
    try:
        svar = m.granska(p, list(d['i_drift']), {int(k): v for k, v in d['sql'].items()})
        ut.append(len(svar) if isinstance(svar, (list, tuple)) else None)
    except Exception:
        ut.append(None)
print('SVAR ' + json.dumps(ut))
'''


def pgbin():
    return next(iter(sorted(glob.glob('/usr/lib/postgresql/*/bin/initdb'), reverse=True)), None)


@contextlib.contextmanager
def databas():
    """En tillfällig PostgreSQL. Ger kor(sql, db) -> (gick, utskrift)."""
    bin_ = Path(pgbin()).parent
    mapp = tempfile.mkdtemp(prefix='larprov-pg-', dir='/tmp')
    som = []
    if os.geteuid() == 0:
        shutil.chown(mapp, 'postgres')
        som = ['unshare', '-n', 'setpriv', '--reuid=postgres', '--regid=postgres', '--clear-groups']
    env = {'PATH': f'{bin_}:/usr/bin:/bin', 'LANG': 'C.UTF-8', 'HOME': mapp}

    def kommando(*a, **k):
        return subprocess.run([*som, *map(str, a)], env=env, capture_output=True, text=True, cwd=mapp, **k)
    kommando(bin_ / 'initdb', '-D', f'{mapp}/d', '-U', 'postgres', '-A', 'trust', '--no-sync', check=True)
    kommando(bin_ / 'pg_ctl', '-D', f'{mapp}/d', '-w', '-l', f'{mapp}/logg', '-o',
             f"-c listen_addresses='' -k {mapp} -c fsync=off -c statement_timeout=10000", 'start', check=True)

    def kor(sql, db='postgres', transaktion=True):
        # Ett psql-metakommando (\\!, \\copy, \\c) kan nå värden. Migrationer i Zeus får inte ha några.
        if re.search(r'^\s*\\|\\!', sql, re.M) or re.search(r'\bcopy\b[^;]*\bprogram\b', sql, re.I):
            return False, ''
        r = kommando('psql', '-X', '-q', '-A', '-t', '-h', mapp, '-U', 'postgres', '-d', db, '-v', 'ON_ERROR_STOP=1',
                     *(['-1'] if transaktion else []), '-f', '-', input=sql, timeout=40)
        return r.returncode == 0, r.stdout.strip()
    try:
        yield kor
    finally:
        kommando(bin_ / 'pg_ctl', '-D', f'{mapp}/d', '-m', 'immediate', 'stop')
        shutil.rmtree(mapp, ignore_errors=True)


@contextlib.contextmanager
def ny_db(kor, namn):
    assert kor(f'create database {namn}', transaktion=False)[0]
    try:
        yield lambda sql: kor(sql, namn)
    finally:
        kor(f'drop database {namn} with (force)', transaktion=False)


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
        (Path(mapp) / 'kontroll.py').write_text(filer.get('kontroll.py', ''), encoding='utf-8')
        try:
            r = subprocess.run(['unshare', '-rn', 'python3', '-I', '-c', KOR, 'kontroll.py'], cwd=mapp, timeout=20,
                               input=json.dumps({'planer': sum(grupper, []), 'i_drift': d['drift'], 'sql': d['sql']}),
                               env={'PATH': '/usr/bin:/bin', 'HOME': mapp}, capture_output=True, text=True)
            svar = json.loads(next(x[5:] for x in r.stdout.splitlines() if x.startswith('SVAR ')))
        except (subprocess.TimeoutExpired, StopIteration, ValueError):
            svar = [None] * sum(map(len, grupper))
    svar = iter(svar)
    for namn, grupp, ska in zip(('stoppar en giltig plan', 'släpper ändringen kvar i basen',
                                 'släpper ändringen före ett beroende'), grupper, (True, False, False)):
        delsvar = [next(svar) for _ in grupp]
        if any(x is None or (x == 0) != ska for x in delsvar):
            fel.append(namn)
    return fel


def doma_b(d, filer, kor, db):
    upp, ner = (next((t for f, t in filer.items() if f.endswith(slut)), '') for slut in ('_upp.sql', '_ner.sql'))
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
        return (doma_a if uppgift['facit'] == 'A' else doma_b)(uppgift['data'], filer, kor, db)
    except subprocess.TimeoutExpired:
        return ['tidsgränsen']
