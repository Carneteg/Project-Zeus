"""Detached Ed25519 review proof; this module never receives a private key.

The reviewer signs the prepared bytes in an isolated, trusted signing environment.
SQL/service_role access alone cannot produce this proof. No network or PR code runs
when verifying it. Only the configured Anthropic reviewer key is accepted.
"""
import argparse
import base64
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from scripts.merge_vakt import KODBLOCK, HTML_KOMMENTAR

PREFIX = 'Zeus-Review-Signature-v1: '
RECEIPT_PREFIX = 'Zeus-Review-Receipt-v1: '
VALIDITY_PREFIX = 'Zeus-Review-Validity-v1: '
GENERATION_PREFIX = 'Zeus-Review-Generation-v1: '
MAX_REVIEW_AGE = 3600
ZEUS_REPO = 'Carneteg/Project-Zeus'
DOMAIN = b'Zeus independent review v1\n'
SPKI = bytes.fromhex('302a300506032b6570032100')
FIELDS = ('repo', 'pr_nummer', 'head_sha', 'ci_sha', 'granskning_sha', 'atgard',
          'ci_slutsats', 'byggare_leverantor', 'byggare_modell',
          'granskare_leverantor', 'granskare_modell', 'policy_version', 'mandat_id', 'reviewed_at', 'expires_at',
          'review_generation')


class InvalidProof(Exception):
    """No sensitive input is included in this exception."""


def owned_repository(repository):
    return (isinstance(repository, str) and
            re.fullmatch(r'Carneteg/[A-Za-z0-9_.-]{1,100}', repository) is not None and
            repository.split('/')[1] not in ('.', '..'))


def review_window(row):
    values = []
    try:
        for key in ('reviewed_at', 'expires_at'):
            value = row.get(key)
            if not isinstance(value, str) or not re.fullmatch(r'\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z', value):
                raise ValueError()
            values.append(int(datetime.strptime(value, '%Y-%m-%dT%H:%M:%SZ').replace(tzinfo=timezone.utc).timestamp()))
        if not 0 < values[1] - values[0] <= MAX_REVIEW_AGE:
            raise ValueError()
    except Exception:
        raise InvalidProof('Granskningsbeviset kräver ett UTC-tidsintervall på högst en timme') from None
    return tuple(values)


def now_epoch():
    return datetime.now(timezone.utc).timestamp()


def current_window(row):
    issued, expires = review_window(row)
    return issued <= now_epoch() < expires


def format_validity(row):
    review_window(row)
    return VALIDITY_PREFIX + row['reviewed_at'] + '/' + row['expires_at']


def generation(value):
    # Public revocation epoch, controlled outside SQL and shared-account comments.
    # No default; the actual vars source must be independently inventoried.
    if not isinstance(value, str) or not re.fullmatch(r'[1-9][0-9]{0,17}', value):
        raise InvalidProof('En giltig skyddad granskningsgeneration krävs')
    return value


def configured_generation():
    return generation(os.environ.get('ZEUS_CLAUDE_REVIEW_GENERATION'))


def format_generation(row):
    return GENERATION_PREFIX + generation(row.get('review_generation'))


def message(row):
    """Bind the proof to all receipt decisions, including models and full paths.

    Exclude database ID and comment URL: they do not exist until registration/posting.
    Neither can substitute a different head/PR because those are signed explicitly.
    """
    if not isinstance(row, dict) or not owned_repository(row.get('repo')):
        raise InvalidProof('Fel repo i signeringsunderlaget')
    if type(row.get('pr_nummer')) is not int or row['pr_nummer'] <= 0:
        raise InvalidProof('PR-nummer saknas i signeringsunderlaget')
    if row['repo'] == ZEUS_REPO and (type(row.get('mandat_id')) is not int or row['mandat_id'] <= 0):
        raise InvalidProof('Mandat-ID saknas i signeringsunderlaget')
    if row['repo'] != ZEUS_REPO and ('mandat_id' not in row or row['mandat_id'] is not None):
        raise InvalidProof('Andra repon får inte använda Zeus databasmandat; mandat_id ska vara null')
    review_window(row)
    generation(row.get('review_generation'))
    data = {k: row.get(k) for k in FIELDS}
    if any(not isinstance(data[k], str) or not data[k] or len(data[k]) > 200
           for k in FIELDS if k not in ('pr_nummer', 'mandat_id')):
        raise InvalidProof('Ofullständigt signeringsunderlag')
    head = row['head_sha']
    if not re.fullmatch('[0-9a-f]{40}', head) or any(row[k] != head for k in ('ci_sha', 'granskning_sha')):
        raise InvalidProof('Signeringen kräver exakt head/CI/gransknings-SHA')
    if row['atgard'] != 'merge' or row['ci_slutsats'] != 'gron' or row['granskare_leverantor'] != 'anthropic':
        raise InvalidProof('Signeringen kräver grön CI och Anthropic-granskare')
    for key in ('filer', 'c_lista'):
        paths = row.get(key)
        if not isinstance(paths, list) or any(not isinstance(p, str) or not p or len(p) > 1000 for p in paths):
            raise InvalidProof('Filunderlaget saknas')
        if len(paths) != len(set(paths)):
            raise InvalidProof('Filunderlaget innehåller dubbletter')
        data[key] = sorted(paths)
    if not data['filer']:
        raise InvalidProof('Filunderlaget är tomt')
    raw = DOMAIN + json.dumps(data, sort_keys=True, ensure_ascii=True, separators=(',', ':')).encode('ascii')
    if len(raw) > 2_000_000:
        raise InvalidProof('Signeringsunderlaget är för stort')
    return raw


def public_der(pem):
    if not isinstance(pem, str) or len(pem) > 512:
        raise InvalidProof('Granskarens publika Ed25519-nyckel saknas')
    lines = pem.strip().splitlines()
    if len(lines) < 3 or lines[0] != '-----BEGIN PUBLIC KEY-----' or lines[-1] != '-----END PUBLIC KEY-----':
        raise InvalidProof('Granskarens publika Ed25519-nyckel är ogiltig')
    try:
        der = base64.b64decode(''.join(lines[1:-1]), validate=True)
    except Exception:
        raise InvalidProof('Granskarens publika Ed25519-nyckel är ogiltig') from None
    if len(der) != len(SPKI) + 32 or not der.startswith(SPKI):
        raise InvalidProof('Bara Ed25519-publiknycklar godtas')
    return der


def fingerprint(pem):
    return 'SHA256:' + hashlib.sha256(public_der(pem)).hexdigest()


def format_signature(raw):
    if len(raw) != 64:
        raise InvalidProof('En Ed25519-signatur ska vara 64 byte')
    return PREFIX + base64.urlsafe_b64encode(raw).decode('ascii').rstrip('=')


def format_receipt(row):
    raw = message(row)[len(DOMAIN):]
    if len(raw) > 42_000:
        raise InvalidProof('Kvittot ryms inte i en granskningskommentar; dela PR:en')
    return RECEIPT_PREFIX + base64.urlsafe_b64encode(raw).decode('ascii').rstrip('=')


def parse_receipt(body):
    if not isinstance(body, str) or len(body) > 100_000:
        raise InvalidProof('Ogiltigt granskningsunderlag')
    text = KODBLOCK.sub('', HTML_KOMMENTAR.sub('', body.replace('\r\n', '\n')))
    tokens = re.findall(r'^' + re.escape(RECEIPT_PREFIX) + r'([A-Za-z0-9_-]{1,56000})$', text, re.M)
    if len(tokens) != 1:
        raise InvalidProof('Exakt ett repoavgränsat signerat kvitto krävs')
    try:
        token = tokens[0]
        raw = base64.b64decode(token + '=' * (-len(token) % 4), altchars=b'-_', validate=True)
        row = json.loads(raw)
        if message(row)[len(DOMAIN):] != raw or format_receipt(row) != RECEIPT_PREFIX + token:
            raise ValueError()
        return row
    except Exception:
        raise InvalidProof('Granskningskvittot är ogiltigt eller inte kanoniskt') from None


def verify(row, comment, public_key):
    der = public_der(public_key)
    body = (comment.get('body') or '').replace('\r\n', '\n')
    if len(body) > 100_000:
        raise InvalidProof('Granskningsbeviset är för stort')
    text = KODBLOCK.sub('', HTML_KOMMENTAR.sub('', body))
    tokens = re.findall(r'^' + re.escape(PREFIX) + r'([A-Za-z0-9_-]{86})$', text, re.M)
    if len(tokens) != 1:
        raise InvalidProof('Exakt ett signerat granskningsbevis från Claude krävs')
    try:
        signature = base64.b64decode(tokens[0] + '==', altchars=b'-_', validate=True)
        if format_signature(signature) != PREFIX + tokens[0]:
            raise ValueError()
    except Exception:
        raise InvalidProof('Granskningssignaturen är ogiltig') from None
    windows = re.findall(r'^' + re.escape(VALIDITY_PREFIX) + r'([^\n]+)$', text, re.M)
    if len(windows) != 1 or len(windows[0].split('/')) != 2:
        raise InvalidProof('Exakt en signerad giltighetstid för granskningen krävs')
    reviewed_at, expires_at = windows[0].split('/')
    generations = re.findall(r'^' + re.escape(GENERATION_PREFIX) + r'([^\n]+)$', text, re.M)
    if len(generations) != 1:
        raise InvalidProof('Exakt en signerad granskningsgeneration krävs')
    epoch = generation(generations[0])
    bound = dict(row, reviewed_at=reviewed_at, expires_at=expires_at, review_generation=epoch)
    if any(k in row and row[k] != bound[k] for k in ('reviewed_at', 'expires_at', 'review_generation')):
        raise InvalidProof('Giltigheten eller generationen stämmer inte med det signerade kvittot')
    if epoch != configured_generation():
        raise InvalidProof('Granskningsbevisets generation har återkallats eller är ännu inte aktiv')
    if not current_window(bound):
        raise InvalidProof('Granskningsbeviset har löpt ut eller gäller ännu inte')
    payload = message(bound)
    try:
        with tempfile.TemporaryDirectory(prefix='zeus-review-') as directory:
            root = Path(directory)
            (root / 'public.der').write_bytes(der)
            (root / 'message').write_bytes(payload)
            (root / 'signature').write_bytes(signature)
            result = subprocess.run([
                'openssl', 'pkeyutl', '-verify', '-pubin', '-keyform', 'DER',
                '-inkey', str(root / 'public.der'), '-rawin', '-in', str(root / 'message'),
                '-sigfile', str(root / 'signature'),
            ], capture_output=True, timeout=10, check=False)
    except Exception:
        raise InvalidProof('Granskningssignaturen kunde inte verifieras') from None
    if result.returncode != 0:
        raise InvalidProof('Granskningssignaturen stämmer inte med kvittot och granskarens nyckel')
    if not current_window(bound):
        raise InvalidProof('Granskningsbeviset löpte ut under verifieringen')
    if epoch != configured_generation():
        raise InvalidProof('Granskningsbevisets generation ändrades under verifieringen')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest='command', required=True)
    prepare = sub.add_parser('prepare', help='Prepare public signing bytes; never loads a private key')
    prepare.add_argument('receipt')
    prepare.add_argument('output')
    encode = sub.add_parser('format', help='Encode a detached 64-byte signature for the ACK comment')
    encode.add_argument('signature')
    encode.add_argument('--receipt', required=True, help='Public signing input, including the signed UTC validity window')
    fp = sub.add_parser('fingerprint', help='Fingerprint a PUBLIC Ed25519 key; never reads a private key')
    fp.add_argument('public_key')
    args = parser.parse_args()
    if args.command == 'prepare':
        raw = Path(args.receipt).read_bytes()
        if len(raw) > 2_000_000:
            raise InvalidProof('Kvittounderlaget är för stort')
        payload = message(json.loads(raw))
        with open(args.output, 'xb') as output:
            output.write(payload)
        print('Signeringsunderlag skrivet. Verifiera hela kvittot före separat signering.')
    elif args.command == 'fingerprint':
        print(fingerprint(Path(args.public_key).read_text()))
    else:
        raw = Path(args.receipt).read_bytes()
        if len(raw) > 2_000_000:
            raise InvalidProof('Kvittounderlaget är för stort')
        row = json.loads(raw)
        print(format_validity(row))
        print(format_generation(row))
        if row.get('repo') != ZEUS_REPO:
            print(format_receipt(row))
        print(format_signature(Path(args.signature).read_bytes()))


if __name__ == '__main__':
    # Only run this helper from an independently reviewed, pinned trusted version.
    try:
        main()
    except Exception:
        raise SystemExit('Signeringsunderlaget kunde inte behandlas; inget bevis skapat.') from None
