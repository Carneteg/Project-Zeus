"""Statiskt förprov av väntande migrationer. Samma bas och hinkar som drift."""
import re
from pathlib import Path

from scripts import migrationsstatus, zeus_drift_godkand as drift

ROT = Path(__file__).resolve().parents[1]
NAMN = r'(?:public\.)?(\w+)'
TOKEN = re.compile(r"""--[^\n]*|/\*.*?\*/|'(?:''|[^'])*'|(\$\w*\$)(.*?)\1""", re.S)


def ddl(sql):
    """Läs även DO-block (466), men aldrig funktionskroppar eller kommenterad DDL."""
    def ersatt(m):
        if m[1] and re.search(r'\bdo\s*$', sql[:m.start()], re.I):
            return ddl(m[2])
        if m[0].startswith("'") and re.search(r'\b(?:array\s*\[[^]]*|format\s*\()\s*$', sql[:m.start()], re.I):
            return m[0]
        return ' '
    return TOKEN.sub(ersatt, sql).lower().replace('"', '')


def signatur(namn, args):
    typer = []
    for arg in args.split(','):
        ord_ = re.split(r'\s+default\s+|=', arg.strip())[0].split()
        if ord_:
            typer.append(ord_[-1])
    return namn + '(' + ','.join(typer) + ')'


def rakna(sql):
    kod = ddl(sql)
    tabeller = set(re.findall(r'\bcreate\s+table\s+(?:if\s+not\s+exists\s+)?'+NAMN, kod))
    rls = set(re.findall(r'alter\s+table\s+(?:only\s+)?'+NAMN+r'\s+enable\s+row\s+level\s+security', kod))
    for variabel, lista, kropp in re.findall(
            r'foreach\s+(\w+)\s+in\s+array\s+array\s*\[(.*?)\]\s+loop(.*?)end\s+loop', kod, re.S):
        if re.search(r"format\s*\(\s*'alter table (?:public\.)?%i enable row level security'\s*,\s*"
                     + variabel + r'\s*\)', kropp):
            rls.update(re.findall(r"'(\w+)'", lista))
    policy = set(re.findall(r'create\s+policy\s+\w+\s+on\s+'+NAMN, kod))
    roller = {}
    fel = []
    for sats in kod.split(';'):
        fn = re.search(r'create\s+(?:or\s+replace\s+)?function\s+'+NAMN+r'\s*\(([^)]*)\)', sats)
        if fn and re.search(r'\bsecurity\s+definer\b', sats):
            nyckel = signatur(*fn.groups())
            if not re.search(r'\bset\s+search_path\s*(?:=|to\b)', sats):
                fel.append(nyckel+' saknar låst search_path')
            roller.setdefault(nyckel, {'public', 'authenticated', 'anon'})
        acl = re.search(r'(grant|revoke)\s+(?:all(?:\s+privileges)?|execute)\s+on\s+(?:function|routine)\s+'
                        r'(.*?)\s+(?:to|from)\s+(.+)', sats, re.S)
        if acl:
            for fn in re.findall(NAMN+r'\s*\(([^)]*)\)', acl[2]):
                namn = signatur(*fn)
                if namn in roller:
                    andring = set(re.findall(r'\w+', acl[3]))
                    if acl[1] == 'grant':
                        roller[namn].update(andring)
                    else:
                        roller[namn].difference_update(andring)
    for namn, acl in roller.items():
        if acl & {'public', 'anon'}:
            fel.append(namn+' kan köras av anon')
    return (len((tabeller & rls) - policy), len(tabeller - rls),
            sum(bool(a & {'authenticated', 'public'}) for a in roller.values()), 0), fel


def prova(nr, sql, rad, bas):
    delta, fel = rakna(sql)
    match = drift.ADVISORS_VANTAS.search(rad)
    if any(delta) or match:
        if not match or not match[6]:
            fel.append('saknar Advisors väntas bli X från Y')
        else:
            fore = tuple(map(int, match.group(6, 7, 8, 9)))
            efter = tuple(map(int, match.group(1, 2, 3, 4)))
            if any(delta) and fore != bas:
                fel.append(f'fel bas {fore}, väntade {bas}')
            vantat = tuple(x+y for x, y in zip(fore, delta))
            if efter != vantat:
                fel.append(f'väntade {drift.hinkar_text(vantat)} från {drift.hinkar_text(fore)}')
    return [f'{nr}: {f}' for f in fel]


def kontroll(rot=ROT):
    status = migrationsstatus.las(rot)
    bas, _ = drift.baslinje(status)
    m = rot / 'supabase/migrations'
    fel = []
    for fil in sorted((m/'vantar').glob('*.json')):
        nr = fil.stem
        if nr in status['i_drift']:
            continue
        sql, = m.glob(nr+'_*.sql')
        fel.extend(prova(nr, sql.read_text(), status['driftordning'][nr], bas))
    return fel
