"""Läs domän och varumärken för en förslagsversion. Ett okänt svar är aldrig en fri träff."""
import argparse
import json
import re
import socket
import sys
import unicodedata
from urllib.parse import urlencode, urlsplit
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from cloud.preview_http import bounded_get

TJÄNSTER = ('Elpriskollen', 'Energimarknadsinspektionen', 'Skatteverket', 'Försäkringskassan',
            '1177', 'SMHI', 'Polisen', 'Konsumentverket', 'Havs- och vattenmyndigheten')


def normalisera(namn):
    return re.sub('[^a-z0-9]', '', unicodedata.normalize('NFKD', namn.casefold()))


def whois(doman):
    with socket.create_connection(('whois.iis.se', 43), timeout=5) as anslutning:
        anslutning.sendall((doman + '\r\n').encode('ascii'))
        svar = anslutning.makefile('rb').read(65537)
    if len(svar) > 65536:
        raise ValueError('För stort WHOIS-svar')
    return svar.decode('utf-8', 'replace')


def prv(namn, api):
    # Använd endast ett verifierat öppet sökgränssnitt under PRV:s domän.
    u = urlsplit(api)
    if u.scheme != 'https' or not re.fullmatch(r'(?:[a-z0-9-]+\.)*prv\.se', u.netloc) or u.query or not u.path:
        raise ValueError('Ange PRV:s verifierade publika sökadress')
    kod, kropp = bounded_get(u.netloc, u.path + '?' + urlencode({'q': namn}), {}, 500000)
    if kod != 200:
        raise ValueError('PRV svarade inte med 200')
    data = json.loads(kropp)
    return data['results']


def kontroll(namn, doman, api, *, las=whois, sok=prv):
    if not namn.strip() or not re.fullmatch(r'[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.se', doman):
        raise ValueError('Namn och giltig .se-domän krävs')
    svar = las(doman).lower()
    d = re.escape(doman)
    if re.search(r'(?m)^domain:\s*'+d+r'\s*$', svar):
        status = 'upptagen'
    elif re.search(r'(?m)^(?:#\s*)?"?'+d+r'"? (?:not found|is free)\.?\s*$', svar):
        status = 'ledig'
    else:
        raise ValueError('Okänt WHOIS-svar')
    traffar = sok(namn, api)
    if not isinstance(traffar, list):
        raise ValueError('Okänt PRV-svar')
    return {'namn': namn, 'adress': doman, 'domän': status, 'prv': traffar,
            'krockar': [t for t in TJÄNSTER if normalisera(t) in normalisera(namn)]}


def nasta(rpc, api, *, prova=kontroll):
    """Ett öppet förslag per körning. Vid uppslagsfel skrivs inget godkännande."""
    rad = rpc('zeus_namnko_466', {})
    if not rad:
        return None
    svar = prova(rad['namn'], rad['adress'], api)
    kvitto = svar | {'forslag': rad['forslag'], 'version': rad['version']}
    rpc('zeus_namnresultat_466', {'p_forslag': rad['forslag'], 'p_resultat': kvitto})
    return kvitto


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('namn', nargs='?')
    parser.add_argument('doman', nargs='?')
    parser.add_argument('--ko', action='store_true')
    parser.add_argument('--prv-api', required=True)
    args = parser.parse_args()
    if args.ko:
        import os
        from cloud.rpc_http import CloudRPC
        nasta(CloudRPC(api_key=os.environ['SUPABASE_SERVICE_ROLE_KEY']), args.prv_api)
    elif args.namn and args.doman:
        print(json.dumps(kontroll(args.namn, args.doman, args.prv_api), ensure_ascii=False))
    else:
        parser.error('Ange namn och domän eller --ko')
