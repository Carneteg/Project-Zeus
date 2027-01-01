"""Simuleringen av Zeus lärande, fas 1 (#1243). Reglerna står i docs/zeus/LARPROV.md och är låsta före första körningen.

  python3 -m scripts.larprov.kor motprov
  python3 -m scripts.larprov.kor modell --ut svar.jsonl     80 anrop, högst TAK_SEK
  python3 -m scripts.larprov.kor dom --ut svar.jsonl        domen, utan modell

svar.jsonl har en rad per avslutat anrop. En avbruten körning fortsätter där den slutade och gör aldrig om ett svar.
"""
import argparse
from concurrent.futures import ThreadPoolExecutor
import json
from math import comb
import os
from pathlib import Path
import random
import threading
import time
import urllib.error
import urllib.request
import uuid

from scripts.larprov import domare, facit

MODELL = 'gpt-6.1-sol'
SEK_IN, SEK_UT = 22e-6, 110e-6   # per token, Växelns pris i G0 2027-01-01
MAX_UT = 16000                   # tokens i svaret, resonemanget inräknat
TAK_SEK = 200
FORSOK = 3                       # ett anrop och högst två omkörningar vid tekniskt fel
FRO = 20270101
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
    """Tio tidigare ordrar. De två som provet gäller är äldst, så de väljs för att de passar och inte för att de är nya."""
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
    alla, text, ut = {u['id']: u for u in facit.uppgifter()}, {'A': facit.LARDOM_A, 'B': facit.LARDOM_B}, []
    for m in facit.MOTPROV:
        u = alla[m['uppgift']]
        egen, projekt, fore = u['facit'], PROJEKT, ''
        if m['satt'] == 'fel projekt':
            projekt = ANNAT
        elif m['satt'] == 'återkallad':
            fore = (f"insert into public.zeus_projektlardom(order_id, aterkallad_at) values ({lit(oid(egen))}, now()) "
                    'on conflict (order_id) do update set aterkallad_at = now();')
        elif m['satt'] == 'obekräftad':
            fore = f"update public.zeus_projektlardom set bekraftad_at = null where order_id = {lit(oid(egen))};"
        else:                                                    # annan uppgift: den andra sortens lärdom
            egen = 'B' if egen == 'A' else 'A'
        ratt = text[egen] not in hamta(kor, db, u, projekt, fore) and text[u['facit']] in hamta(kor, db, u)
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


def kor_modell(lista, fil, anrop=anropa, vanta=20):
    """Gör de anrop som saknas. Ett anrop startar bara om dess högsta möjliga kostnad ryms under taket."""
    rader = las(fil)
    klara = {(r['uppgift'], r['arm']) for r in rader if 'text' in r}
    las_, kostnad, bundet = threading.Lock(), [sum(r['sek'] for r in rader)], [0.0]

    def en(post):
        uid, arm, text = post
        gjorda = sum((r['uppgift'], r['arm']) == (uid, arm) for r in rader)
        for nr in range(gjorda, FORSOK):
            time.sleep(vanta * nr)
            with las_:
                if kostnad[0] + bundet[0] + varst(text) > TAK_SEK:
                    return
                bundet[0] += varst(text)
            try:
                s = anrop(text)
                rad = s | {'sek': s['in'] * SEK_IN + s['ut'] * SEK_UT}
            except urllib.error.HTTPError as e:                  # nekat anrop, inget svar och ingen kostnad
                rad = {'tekniskt_fel': f'HTTP {e.code}', 'sek': 0}
            except (OSError, ValueError, KeyError, IndexError, TypeError) as e:   # kan ha kostat: räkna det högsta
                rad = {'tekniskt_fel': type(e).__name__, 'sek': varst(text)}
            with las_:
                bundet[0] -= varst(text)
                kostnad[0] += rad['sek']
                with open(fil, 'a', encoding='utf-8') as f:
                    f.write(json.dumps({'uppgift': uid, 'arm': arm} | rad, ensure_ascii=False) + '\n')
            if 'text' in rad:
                return
    with ThreadPoolExecutor(8) as pool:
        list(pool.map(en, [p for p in lista if p[:2] not in klara]))
    return kostnad[0]


def las(fil):
    return [json.loads(x) for x in Path(fil).read_text(encoding='utf-8').splitlines()] if Path(fil).exists() else []


def filer(rad):
    """Filerna ur ett svar. Ett avkortat eller oläsligt svar ger inga filer och blir underkänt."""
    if rad['slut'] != 'stop':
        return {}
    try:
        return {f['sokvag']: f['innehall'] for f in json.loads(rad['text'])['filer']}
    except (ValueError, KeyError, TypeError):
        return {}


def tecken(vinst, forlust):
    """Tvåsidigt teckentest på de par där bara den ena blev godkänd."""
    n = vinst + forlust
    return min(1.0, 2 * sum(comb(n, i) for i in range(max(vinst, forlust), n + 1)) / 2 ** n) if n else 1.0


def dom(rader, motprov_, doma):
    svar = {(r['uppgift'], r['arm']): r for r in rader if 'text' in r}
    alla = facit.uppgifter()
    fel = {(u['id'], arm): doma(u, filer(svar[u['id'], arm])) for u in alla for arm in ('lardom', 'neutral')
           if (u['id'], arm) in svar}
    ut = {'kostnad_sek': round(sum(r['sek'] for r in rader), 2), 'svar': len(svar),
          'tekniska_fel': sum('text' not in r for r in rader), 'motprov_ratt': sum(x[2] for x in motprov_),
          'fel': {' '.join(k): v for k, v in sorted(fel.items()) if v}}
    for f in 'AB':
        ids = [u['id'] for u in alla if u['facit'] == f]
        ok = {arm: {i for i in ids if fel.get((i, arm)) == []} for arm in ('lardom', 'neutral')}
        vinst, forlust = len(ok['lardom'] - ok['neutral']), len(ok['neutral'] - ok['lardom'])
        p = tecken(vinst, forlust)
        ut[f] = {'med lärdom': len(ok['lardom']), 'utan': len(ok['neutral']), 'vinst': vinst, 'förlust': forlust,
                 'p': round(p, 4), 'effekt': vinst > forlust and p < .05}
    hel = len(svar) == 2 * len(alla)
    ut['resultat'] = ('ofullständigt, ingen dom' if not hel else 'motproven föll' if ut['motprov_ratt'] != len(motprov_)
                      else 'godkänt' if ut['A']['effekt'] and ut['B']['effekt'] else 'ingen visad effekt i båda')
    return ut


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('steg', choices=['motprov', 'modell', 'dom'])
    p.add_argument('--ut', default='svar.jsonl')
    a = p.parse_args()
    with domare.databas() as kor:
        if not (kor('create database minne', transaktion=False)[0] and kor(minnet(), 'minne')[0]):
            raise SystemExit('minnet gick inte att skapa')
        m = motprov(kor, 'minne')
        if a.steg == 'modell':
            if not all(x[2] for x in m):
                raise SystemExit('motproven föll, inga modellanrop görs')
            print(f"{kor_modell(korningar(kor, 'minne'), a.ut):.2f} kr")
        else:
            print(json.dumps(m if a.steg == 'motprov' else dom(las(a.ut), m, lambda u, f: domare.doma(u, f, kor)),
                             ensure_ascii=False, indent=1))


if __name__ == '__main__':
    main()
