"""Globalt tak för samtidiga molnkörningar, före alla nycklar.

zeus-cloud-run.yml har en concurrency-grupp per projekt (zeus-cloud-executor-projekt-<uuid>) och en egen för Zeus
egna uppdrag (zeus-cloud-executor-zeus); zeus-build-live.yml grupperas likadant. Två körningar i samma projekt krockar
därför aldrig, men olika projekt kör parallellt. GitHub har inget tak över grupper, så jobbet `plats` väntar här tills
färre än ZEUS_MOLN_MAX_PARALLELL äldre körningar av molnflödena är igång (först in, först ut: bara körningar med lägre
run-id räknas). Databasen (dispatchen) är det primära taket; det här är spärren i GitHub om dispatchen skulle släppa
fler. Ingen plats inom ZEUS_PLATS_VANTA_S sekunder: exit 75 utan att något har startat (databasen ser starten utebli).

Bara GITHUB_TOKEN med actions: read används; inga hemligheter, ingen databas.
"""
from __future__ import annotations

import json
import os
import re
import sys
import time
import urllib.request

FLODEN = ('zeus-cloud-run.yml', 'zeus-build-live.yml')
AKTIVA = ('in_progress', 'queued')
UUID = re.compile(r'[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}')
TAK_STANDARD = 3
TAK_MAX = 20


def grupp(projekt: str) -> str:
    """Samma uttryck som concurrency.group i zeus-cloud-run.yml (provas mot YAML-texten i testerna)."""
    return 'zeus-cloud-executor-' + (f'projekt-{projekt}' if projekt else 'zeus')


def projekt_giltigt(projekt: str) -> bool:
    return projekt == '' or UUID.fullmatch(projekt) is not None


def tak(varde: str | None) -> int:
    try:
        n = int(str(varde or '').strip() or TAK_STANDARD)
    except ValueError:
        return TAK_STANDARD
    return min(max(n, 1), TAK_MAX)


def aldre_aktiva(egen: int, korningar) -> list[int]:
    return sorted({k['id'] for k in korningar if k.get('status') in AKTIVA and isinstance(k.get('id'), int) and k['id'] < egen})


def ledig(egen: int, korningar, gransen: int) -> bool:
    return len(aldre_aktiva(egen, korningar)) < gransen


def hamta(api: str, repo: str, token: str) -> list[dict]:
    ut = []
    for flode in FLODEN:
        for status in AKTIVA:
            req = urllib.request.Request(
                f'{api}/repos/{repo}/actions/workflows/{flode}/runs?status={status}&per_page=100',
                headers={'Authorization': f'Bearer {token}', 'Accept': 'application/vnd.github+json',
                         'X-GitHub-Api-Version': '2022-11-28', 'User-Agent': 'zeus-moln-plats'})
            with urllib.request.urlopen(req, timeout=15) as svar:
                data = json.load(svar)
            ut.extend({'id': r.get('id'), 'status': r.get('status')} for r in data.get('workflow_runs', []))
    return ut


def main(env=os.environ, hamta=hamta, sov=time.sleep, klocka=time.monotonic) -> int:
    egen = int(env['GITHUB_RUN_ID'])
    gransen = tak(env.get('ZEUS_MOLN_MAX_PARALLELL'))
    vanta = int(env.get('ZEUS_PLATS_VANTA_S') or 480)
    slut = klocka() + vanta
    while True:
        try:
            korningar = hamta(env.get('GITHUB_API_URL', 'https://api.github.com'), env['GITHUB_REPOSITORY'],
                              env['GITHUB_TOKEN'])
            aldre = aldre_aktiva(egen, korningar)
            if len(aldre) < gransen:
                print(f'Plats: {len(aldre)} äldre molnkörningar igång, tak {gransen}.')
                return 0
            print(f'Väntar: {len(aldre)} äldre molnkörningar igång, tak {gransen}.')
        except Exception as fel:  # nätfel: försök igen inom tidsgränsen, aldrig utan tak
            print(f'Kunde inte läsa körningarna ({type(fel).__name__}); försöker igen.')
        if klocka() >= slut:
            print('Ingen plats inom tidsgränsen; körningen startar inte.', file=sys.stderr)
            return 75
        sov(20)


if __name__ == '__main__':
    raise SystemExit(main())
