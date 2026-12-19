"""Två åtskilda PostgREST-anrop. Ingen tjänstenyckel eller generell RPC-klient."""
import argparse
import base64
import json
import os
import re
import sys

from cloud.preview_http import bounded_request
from cloud.rpc_http import HOST


def anropa(lage, env, kvitto=None, *, request=bounded_request):
    funktion, roll = {
        'las': ('zeus_namnko_466', 'zeus_namn_las_466'),
        'spara': ('zeus_namnresultat_466', 'zeus_namn_spara_466'),
    }[lage]
    jwt = env.get('ZEUS_NAMN_JWT', '')
    publik = env.get('ZEUS_PUBLISHABLE_KEY', '')
    if (not re.fullmatch(r'sb_publishable_[A-Za-z0-9_-]+', publik)
            or not re.fullmatch(r'[\w-]+\.[\w-]+\.[\w-]+', jwt, re.ASCII)):
        raise ValueError('Namnkön kräver publik projektnyckel och avgränsad roll')
    # Avvisa fel roll redan lokalt. Supabase verifierar signatur, giltighet och behörighet.
    data = jwt.split('.')[1]
    if json.loads(base64.urlsafe_b64decode(data + '=' * (-len(data) % 4))).get('role') != roll:
        raise ValueError('Fel roll för namnkontrollen')
    argument = {} if lage == 'las' else {'p_forslag': kvitto['forslag'], 'p_resultat': kvitto}
    status, svar = request(HOST, '/rest/v1/rpc/' + funktion,
                           {'apikey': publik, 'Authorization': 'Bearer ' + jwt,
                            'Content-Type': 'application/json'}, 64000,
                           method='POST', body=json.dumps(argument).encode())
    if status != 200:
        raise ValueError('Namnkön kunde inte nås')
    resultat = json.loads(svar)
    if lage == 'las' and resultat is not None:
        return {k: resultat[k] for k in ('namn', 'adress', 'forslag', 'version')}
    if lage == 'spara' and resultat is not True:
        raise ValueError('Namnresultatet registrerades inte')
    return resultat


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('lage', choices=('las', 'spara'))
    args = parser.parse_args()
    try:
        if args.lage == 'las':
            print(json.dumps(anropa('las', os.environ)))
        else:
            kvitto = json.load(sys.stdin)
            if kvitto is not None:
                anropa('spara', os.environ, kvitto)
    except Exception:
        sys.exit('Namnkön stoppades. Kontrollera roller, konfiguration och förslagsversion.')
