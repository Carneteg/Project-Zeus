"""Globalt tak för samtidiga körningar av zeus-cloud-run.yml, före alla nycklar.

zeus-cloud-run.yml och zeus-build-live.yml har samma concurrency-uttryck: en grupp per projekt
(zeus-cloud-executor-projekt-<uuid>) och gruppen zeus-cloud-executor-zeus för tom projekt-indata. Två körningar i
samma projekt krockar aldrig.

VILLKOR för parallellt: databasen får inte skicka indatan projekt förrän arbetarnamnet är unikt per körning. I dag
registrerar varje körning arbetaren zeus-cloud (cloud_runtime.WORKER_NAME); två samtidiga körningar skulle dela den.
Tills dess skickar dispatchen ingen projekt-indata, allt hamnar i gruppen zeus och taket här gör ingenting.

Taket: GitHub har inget tak över grupper, så jobbet plats väntar tills färre än ZEUS_MOLN_MAX_PARALLELL (standard 3,
golv 2, högst 20) äldre körningar av zeus-cloud-run.yml är igång (först in, först ut: bara lägre run-id räknas).
Databasens dispatch är det PRIMÄRA taket och ska aldrig begära fler; det här är bara spärren om den gör det.
Koppling till databasen: en körning som avslutas här har aldrig anropat zeus_moln_start, och databasen bokför den som
en utebliven start (start_uteblev). Tre sådana på en timme ger starter_uteblir (252) och stoppar hela molnet. Därför:
- exit 75 bara när GitHub faktiskt visar att taket är fullt hela väntetiden (ZEUS_PLATS_VANTA_S, under databasens 15
  minuter); databasens tak ska vara lika med eller lägre än ZEUS_MOLN_MAX_PARALLELL;
- tar väntetiden slut medan körningarna inte går att läsa (API-fel i senaste försöket) släpps körningen igenom:
  databasen är taket.

Bara GITHUB_TOKEN med actions: read används; inga hemligheter, ingen databas.
"""
from __future__ import annotations

import json
import os
import re
import sys
import time
import urllib.request

FLODE = 'zeus-cloud-run.yml'
AKTIVA = ('in_progress', 'queued')
UUID = re.compile(r'[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}')
TAK_STANDARD = 3
TAK_MIN = 2
TAK_MAX = 20


def grupp(projekt: str) -> str:
    """Samma uttryck som concurrency.group i zeus-cloud-run.yml och zeus-build-live.yml."""
    return 'zeus-cloud-executor-' + (f'projekt-{projekt}' if projekt else 'zeus')


def projekt_giltigt(projekt: str) -> bool:
    return projekt == '' or UUID.fullmatch(projekt) is not None


def tak(varde: str | None) -> int:
    try:
        n = int(str(varde or '').strip() or TAK_STANDARD)
    except ValueError:
        return TAK_STANDARD
    return min(max(n, TAK_MIN), TAK_MAX)


def aldre_aktiva(egen: int, korningar) -> list[int]:
    return sorted({k['id'] for k in korningar if k.get('status') in AKTIVA and isinstance(k.get('id'), int) and k['id'] < egen})


def ledig(egen: int, korningar, gransen: int) -> bool:
    return len(aldre_aktiva(egen, korningar)) < gransen


def hamta(api: str, repo: str, token: str) -> list[dict]:
    ut = []
    for status in AKTIVA:
        req = urllib.request.Request(
            f'{api}/repos/{repo}/actions/workflows/{FLODE}/runs?status={status}&per_page=100',
            headers={'Authorization': f'Bearer {token}', 'Accept': 'application/vnd.github+json',
                     'X-GitHub-Api-Version': '2022-11-28', 'User-Agent': 'zeus-moln-plats'})
        with urllib.request.urlopen(req, timeout=15) as svar:
            data = json.load(svar)
        ut.extend({'id': r.get('id'), 'status': r.get('status')} for r in data.get('workflow_runs', []))
    return ut


def main(env=os.environ, hamta=hamta, sov=time.sleep, klocka=time.monotonic) -> int:
    egen = int(env['GITHUB_RUN_ID'])
    gransen = tak(env.get('ZEUS_MOLN_MAX_PARALLELL'))
    try:
        vanta_s = int(str(env.get('ZEUS_PLATS_VANTA_S') or '').strip() or 480)
    except ValueError:
        vanta_s = 480
    slut = klocka() + vanta_s
    sett_fullt = False
    while True:
        try:
            aldre = aldre_aktiva(egen, hamta(env.get('GITHUB_API_URL', 'https://api.github.com'),
                                             env['GITHUB_REPOSITORY'], env['GITHUB_TOKEN']))
            if len(aldre) < gransen:
                print(f'Plats: {len(aldre)} äldre molnkörningar igång, tak {gransen}.')
                return 0
            sett_fullt = True
            print(f'Väntar: {len(aldre)} äldre molnkörningar igång, tak {gransen}.')
        except Exception as fel:
            sett_fullt = False
            print(f'Kunde inte läsa körningarna ({type(fel).__name__}); försöker igen.')
        if klocka() >= slut:
            if not sett_fullt:
                print('Körningarna gick inte att läsa; databasen är taket, körningen fortsätter.')
                return 0
            print('Taket var fullt hela väntetiden; körningen startar inte.', file=sys.stderr)
            return 75
        sov(20)


if __name__ == '__main__':
    raise SystemExit(main())
