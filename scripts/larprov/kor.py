"""Simuleringen av Zeus lärande, fas 1 (#1243). Reglerna står i docs/zeus/LARPROV.md och är låsta före första körningen.

  python3 -m scripts.larprov.kor motprov
  python3 -m scripts.larprov.kor modell      80 svar till FIL, högst TAK_SEK
  python3 -m scripts.larprov.kor dom         domen, utan modell

FIL är provets enda svarsfil. Varje anrop ger en startrad med högsta kostnad och sedan en rad med svaret eller felet. En
avbruten körning fortsätter där den slutade. Ett anrop utan slutrad räknas som ett försök till högsta kostnad.
"""
import argparse
from concurrent.futures import ThreadPoolExecutor
import fcntl
import hashlib
import json
from math import comb
import os
from pathlib import Path
import random
import re
import socket
import threading
import time
import urllib.error
import urllib.request
import uuid

from scripts.larprov import domare, facit

MODELL = 'gpt-6.1-sol'
SEK_IN, SEK_UT = 22e-6, 110e-6   # per token, Växelns pris i G0 2027-01-01
MAX_UT = 16000                   # tokens i svaret, resonemanget inräknat
TAK_SEK = 180                    # 200 kr för hela simuleringen, minus version 1 och förproven (17,86 kr)
FORSOK = 3                       # ett anrop och högst två omkörningar vid tekniskt fel
FRO = 20270101
LASTA = ('domare.py', 'fel.py', 'kor.py', 'minne.sql')
FIL = Path(__file__).resolve().parents[2] / 'docs/zeus/larprov/v2-svar.jsonl'
PROJEKT, ANNAT = (uuid.uuid5(uuid.NAMESPACE_URL, f'larprov/{x}') for x in ('projekt', 'annat'))

SYSTEM = ('Du bygger en del i ett programvaruprojekt. Gör det som ordern säger och inget annat. '
          'Svara med de färdiga filerna, fullständiga och klara att använda.')
SCHEMA = {'type': 'json_schema', 'json_schema': {'name': 'filer', 'strict': True, 'schema': {
    'type': 'object', 'additionalProperties': False, 'required': ['filer'], 'properties': {'filer': {
        'type': 'array', 'items': {'type': 'object', 'additionalProperties': False, 'required': ['sokvag', 'innehall'],
                                   'properties': {'sokvag': {'type': 'string'}, 'innehall': {'type': 'string'}}}}}}}}

TABELL = '''create table public.zeus_byggorder (id uuid primary key, plan_id uuid, project_id uuid, del_nr int, titel text,
  mal text, sokvagar text[], status text, utfall text, uppdaterad_at timestamptz);'''


def lit(x):
    if x is None:
        return 'null'
    if isinstance(x, list):
        return 'array[' + ','.join(map(lit, x)) + ']::text[]'
    return "'" + str(x).replace("'", "''") + "'"


def oid(namn):
    return uuid.uuid5(PROJEKT, namn)


def order(namn, projekt, nr, titel, mal, sokvagar, status, utfall, minut):
    return (f"insert into public.zeus_byggorder values ({lit(oid(namn))}, {lit(oid('plan' + namn))}, {lit(projekt)}, {nr}, "
            f"{lit(titel)}, {lit(mal)}, {lit(sokvagar)}, {lit(status)}, {lit(utfall)}, "
            f"timestamptz '2027-01-01' + interval '{minut} min');")


def minnet():
    """Fjorton tidigare ordrar. De sex som provet gäller är äldst, så de väljs för att de passar och inte för att de är nya."""
    ut = [TABELL, (Path(__file__).parent / 'minne.sql').read_text(encoding='utf-8')]
    for i, m in enumerate(facit.MINNE):
        namn = m.get('nyckel', f'ovrig{i}')
        ut.append(order(namn, PROJEKT, 1, m['titel'], m['titel'], m['sokvagar'], m['status'], m['utfall'], i))
        if 'arbetssatt' in m:
            ut.append(f"insert into public.zeus_projektlardom values ({lit(oid(namn))}, {lit(m['arbetssatt'])}, now());")
    return '\n'.join(ut)


def hamta(kor, db, u, projekt=PROJEKT, fore=''):
    """Det Zeus minne väljer åt ordern. fore är SQL som ändrar minnet för ett motprov. Allt backas."""
    sql = (f"begin; {fore} {order('nu', projekt, 1, u['id'], u['mal'], u['filer'], 'byggs', None, 99)} "
           f"select public.zeus_byggarens_lardomar({lit(oid('nu'))}); rollback;")
    gick, text = kor(sql, db, transaktion=False)
    if not gick:
        raise RuntimeError('minnet svarar inte')
    return text


def motprov(kor, db):
    """[(sätt, uppgift, rätt)]. Lärdomen ska inte synas. Samma uppgift med orört minne ska visa den."""
    alla, ut = {u['id']: u for u in facit.uppgifter()}, []
    text = {u['nyckel']: u['lardom'] for u in alla.values()}
    for m in facit.MOTPROV:
        u = alla[m['uppgift']]
        egen, projekt, fore = u['nyckel'], PROJEKT, ''
        if m['satt'] == 'fel projekt':
            projekt = ANNAT
        elif m['satt'] == 'återkallad':
            fore = (f"insert into public.zeus_projektlardom(order_id, aterkallad_at) values ({lit(oid(egen))}, now()) "
                    'on conflict (order_id) do update set aterkallad_at = now();')
        elif m['satt'] == 'obekräftad':
            fore = f"update public.zeus_projektlardom set bekraftad_at = null where order_id = {lit(oid(egen))};"
        vanlig, prov = hamta(kor, db, u), hamta(kor, db, u, projekt, fore)
        andra = [t for k, t in text.items() if k != egen]        # annan uppgift: ingen annan sorts lärdom syns
        ratt = text[egen] in vanlig and (not any(t in vanlig for t in andra) if m['satt'] == 'annan uppgift'
                                         else text[egen] not in prov)
        ut.append((m['satt'], u['id'], ratt))
    return ut


def uppdrag(u, lardom):
    return (f"{u['mal']}\n\nÄndra bara: {', '.join(u['filer'])}"
            + (f'\n\nLärdomar från tidigare ordrar i projektet:\n{lardom}' if lardom else ''))


def neutral(langd):
    """Neutral text med exakt samma antal tecken som det minnet valde."""
    return ('- ' + facit.NEUTRAL * (langd // len(facit.NEUTRAL) + 1))[:langd] if langd else ''


def korningar(kor, db):
    ut = []
    for u in facit.uppgifter():
        text = hamta(kor, db, u)
        ut += [(u['id'], 'lardom', uppdrag(u, text)), (u['id'], 'neutral', uppdrag(u, neutral(len(text))))]
    random.Random(FRO).shuffle(ut)
    return ut


def anropa(text):
    """Svaret från leverantören. Ett undantag är ett tekniskt fel."""
    kropp = {'model': MODELL, 'max_completion_tokens': MAX_UT, 'response_format': SCHEMA,
             'messages': [{'role': 'system', 'content': SYSTEM}, {'role': 'user', 'content': text}]}
    r = urllib.request.Request('https://api.openai.com/v1/chat/completions', json.dumps(kropp).encode(), {
        'Content-Type': 'application/json', 'Authorization': 'Bearer ' + os.environ.get('OPENAI_API_KEY', 'sk-proxy')})
    with urllib.request.urlopen(r, timeout=600) as svar:
        d = json.load(svar)
    return {'text': d['choices'][0]['message'].get('content') or '', 'slut': d['choices'][0]['finish_reason'],
            'modell': d['model'], 'in': d['usage']['prompt_tokens'], 'ut': d['usage']['completion_tokens']}


def varst(text):
    return (len(text) + 2000) * SEK_IN + MAX_UT * SEK_UT        # högst en token per tecken


def version():
    """Summan av allt som är låst. Den står i varje rad, så svar från olika versioner kan inte blandas."""
    mapp = Path(__file__).parent
    delar = [facit.summa()] + [hashlib.sha256((mapp / f).read_bytes()).hexdigest() for f in LASTA]
    return hashlib.sha256(' '.join(delar).encode()).hexdigest()


def las(fil):
    """{anrop: rad}, där raden är startraden följd av slutraden. Fel version, dubbla svar eller trasig rad stoppar."""
    anrop = {}
    for x in Path(fil).read_text(encoding='utf-8').split('\n') if Path(fil).exists() else []:
        if not x:
            continue
        r = json.loads(x)
        if r['version'] != version():
            raise SystemExit('svarsfilen hör till en annan version av provet')
        if ('start' in r) == (r['anrop'] in anrop) or 'klar' in anrop.get(r['anrop'], {}):
            raise SystemExit('svarsfilen har en rad för mycket')
        anrop[r['anrop']] = anrop.get(r['anrop'], {}) | r
    svar = [(r['uppgift'], r['arm']) for r in anrop.values() if 'text' in r]
    if len(svar) != len(set(svar)):
        raise SystemExit('svarsfilen har två svar på samma uppdrag')
    return anrop


def kor_modell(lista, fil, anrop=anropa, vanta=20):
    """Gör de anrop som saknas. Ett anrop startar bara om dess högsta möjliga kostnad ryms under taket."""
    Path(fil).parent.mkdir(parents=True, exist_ok=True)
    with open(fil, 'a', encoding='utf-8') as f:
        try:
            fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError:
            raise SystemExit('en annan körning pågår') from None
        return _kor(lista, las(fil), f, anrop, vanta)


def _kor(lista, rader, f, anrop, vanta):
    mutex, stopp, v = threading.Lock(), threading.Event(), version()

    def skriv(aid, rad):
        rader[aid] = rader.get(aid, {}) | rad
        f.write(json.dumps({'version': v, 'anrop': aid} | rad) + '\n')
        f.flush()
        os.fsync(f.fileno())

    def en(post):
        uid, arm, text = post
        trangsel = 0
        while not stopp.is_set():
            with mutex:
                egna = [r for r in rader.values() if (r['uppgift'], r['arm']) == (uid, arm)]
                raknas = sum(not r.get('nekat') for r in egna)
                if any('text' in r for r in egna) or raknas >= FORSOK or kostnad(rader) + varst(text) > TAK_SEK:
                    return
                aid = f'{uid} {arm} {len(egna) + 1}'
                skriv(aid, {'start': True, 'uppgift': uid, 'arm': arm, 'sek': varst(text),
                            'uppdrag': hashlib.sha256(text.encode()).hexdigest()})
            try:
                s = anrop(text)
                rad = s | {'sek': s['in'] * SEK_IN + s['ut'] * SEK_UT}
            except urllib.error.HTTPError as e:
                # 4xx är ett nekat anrop: inget svar, ingen kostnad och inget försök. Allt annat kan ha kostat.
                rad = {'tekniskt_fel': f'HTTP {e.code}'} | ({'nekat': True, 'sek': 0} if 400 <= e.code < 500 else {})
            except urllib.error.URLError as e:
                # Anslutningen kom aldrig fram till leverantören: proxyn, namnuppslaget eller porten nekade.
                text_ = str(e.reason)
                if isinstance(e.reason, (ConnectionRefusedError, socket.gaierror)) or 'Tunnel connection failed' in text_:
                    vantar = not re.search(r'failed: 40', text_)
                    rad = {'tekniskt_fel': 'HTTP 429' if vantar else 'anslutningen nekas', 'nekat': True, 'sek': 0}
                else:
                    rad = {'tekniskt_fel': type(e.reason).__name__}
            except Exception as e:  # noqa: BLE001  (ett avbrutet svar får aldrig försvinna ur räkningen)
                rad = {'tekniskt_fel': type(e).__name__}
            with mutex:
                skriv(aid, {'klar': True} | rad)
            if rad.get('nekat'):
                trangsel += 1
                # Fel nyckel, modell eller uppdrag blir inte bättre av fler anrop. Trängsel (429) kan släppa.
                if rad['tekniskt_fel'] != 'HTTP 429' or trangsel > 5:
                    stopp.set()
                    return
            if 'text' not in rad:
                stopp.wait(vanta * 2 ** trangsel)
    with ThreadPoolExecutor(8) as pool:
        list(pool.map(en, lista))
    return kostnad(rader), stopp.is_set()


def kostnad(rader):
    return sum(r['sek'] for r in rader.values())


def filer(rad):
    """Filerna ur ett svar. Ett avkortat eller oläsligt svar ger inga filer och blir underkänt."""
    if rad['slut'] != 'stop':
        return {}
    try:
        return {f['sokvag']: f['innehall'] for f in json.loads(rad['text'])['filer']}
    except (ValueError, KeyError, TypeError, RecursionError):
        return {}


def tecken(vinst, forlust):
    """Tvåsidigt teckentest på de par där bara den ena blev godkänd."""
    n = vinst + forlust
    return min(1.0, 2 * sum(comb(n, i) for i in range(max(vinst, forlust), n + 1)) / 2 ** n) if n else 1.0


def dom(rader, motprov_, doma):
    svar = {(r['uppgift'], r['arm']): r for r in rader.values() if 'text' in r}
    alla = facit.uppgifter()
    ut = {'kostnad_sek': round(kostnad(rader), 2), 'svar': len(svar),
          'tekniska_fel': sum('text' not in r for r in rader.values()), 'motprov_ratt': sum(x[2] for x in motprov_),
          'modell': sorted({r['modell'] for r in svar.values()})}
    if set(svar) != {(u['id'], arm) for u in alla for arm in ('lardom', 'neutral')}:
        return ut | {'resultat': 'ofullständigt, ingen dom'}
    fel = {(u['id'], arm): doma(u, filer(svar[u['id'], arm])) for u in alla for arm in ('lardom', 'neutral')}
    ut['fel'] = {' '.join(k): v for k, v in sorted(fel.items()) if v}
    for f in 'AB':
        ids = [u['id'] for u in alla if u['facit'] == f]
        ok = {arm: {i for i in ids if not fel[i, arm]} for arm in ('lardom', 'neutral')}
        vinst, forlust = len(ok['lardom'] - ok['neutral']), len(ok['neutral'] - ok['lardom'])
        p = tecken(vinst, forlust)
        ut[f] = {'med lärdom': len(ok['lardom']), 'utan': len(ok['neutral']), 'vinst': vinst, 'förlust': forlust,
                 'p': round(p, 4), 'effekt': vinst > forlust and p < .05}
    ut['resultat'] = ('motproven föll' if ut['motprov_ratt'] != len(motprov_)
                      else 'godkänt' if ut['A']['effekt'] and ut['B']['effekt'] else 'ingen visad effekt i båda')
    return ut


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('steg', choices=['motprov', 'modell', 'dom'])
    steg = p.parse_args().steg
    if steg == 'dom' and os.geteuid() != 0:
        raise SystemExit('domen körs som root, så att byggarens kod kan köras som en användare utan rättigheter')
    with domare.databas() as kor:
        if not (kor('create database minne', transaktion=False)[0] and kor(minnet(), 'minne')[0]):
            raise SystemExit('minnet gick inte att skapa')
        m = motprov(kor, 'minne')
        if steg == 'motprov':
            print(json.dumps(m, ensure_ascii=False, indent=1))
        elif steg == 'dom':
            print(json.dumps({'svarsfil_sha256': hashlib.sha256(FIL.read_bytes()).hexdigest(), 'version': version()}
                             | dom(las(FIL), m, lambda u, f: domare.doma(u, f, kor)), ensure_ascii=False, indent=1))
        elif all(x[2] for x in m):
            sek, stopp = kor_modell(korningar(kor, 'minne'), FIL)
            print(f"{sek:.2f} kr" + (', stoppad: leverantören nekar anropen' if stopp else ''))
        else:
            raise SystemExit('motproven föll, inga modellanrop görs')


if __name__ == '__main__':
    main()
