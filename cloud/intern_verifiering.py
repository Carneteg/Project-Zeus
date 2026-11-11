"""#681: internal verification without a model, with explicit criterion evidence.

The executor injects a trusted test runner. Generated code/model messages never
supply that callback or a database client. This module cannot merge or deploy.
Missing test mappings are verification work, never an invented positive verdict.
"""
from __future__ import annotations

import json
import re
from uuid import UUID

from scripts import kvalitet
from scripts.merge_vakt import c_traffar

VERSION = '681-intern-v1'
MAX_BYTES = 65536
TEST_ID = re.compile(r'^[A-Za-z0-9_.:/-]{1,500}$')
FIELDS = {'version', 'verifierare_version', 'task_id', 'head_sha', 'kravversion', 'kravhash',
          'kvalitet', 'tester', 'kriterier', 'verifierade_tillagg', 'filer'}


class Verifieringsfel(ValueError):
    """No final receipt exists; caller must preserve the actual delivery state."""


def _uuid(value):
    try:
        return isinstance(value, str) and str(UUID(value)) == value
    except (TypeError, ValueError, AttributeError):
        return False


def validate_underlag(value, task_id):
    if (not isinstance(value, dict) or value.get('version') != 1
            or type(value.get('version')) is not int or value.get('policy_version') != VERSION
            or value.get('task_id') != task_id or not _uuid(task_id)):
        raise Verifieringsfel('Ogiltigt versions- eller uppdragsbundet verifieringsunderlag')
    criteria = value.get('kriterier')
    if (not isinstance(criteria, list) or not 1 <= len(criteria) <= 30
            or not all(isinstance(c, str) and 1 <= len(c) <= 20000 for c in criteria)
            or len(set(criteria)) != len(criteria)):
        raise Verifieringsfel('Låsta kriterier saknas, är dubblerade eller kan inte verifieras i en omgång')
    if value.get('riskklass_min') not in kvalitet.RISKER:
        raise Verifieringsfel('Kvalitetsrisken är okänd')
    version, digest = value.get('kravversion'), value.get('kravhash')
    if version is not None and (type(version) is not int or version < 0):
        raise Verifieringsfel('Kravversionen är ogiltig')
    if digest is not None and (not isinstance(digest, str) or not re.fullmatch(r'[0-9a-f]{64}', digest)):
        raise Verifieringsfel('Kravhashen är ogiltig')
    if (version in (None, 0)) != (digest is None):
        raise Verifieringsfel('Kravversion och kravhash hör inte ihop')
    if value.get('tidigare_fynd'):
        raise Verifieringsfel('Tidigare blockerande fynd kräver en verklig rättning; metodbyte löser dem inte')
    return value


def validate_manifest(value, underlag, head, actual_files=None):
    """The runner's results are checked again before the DB checks its mandate.

    No aggregate green suite stands in for an untested natural-language criterion.
    All locked texts must have explicit references to executed successful tests.
    """
    if not isinstance(value, dict) or set(value) != FIELDS:
        raise Verifieringsfel('Verifieringsbeviset har fel fält')
    try:
        raw = json.dumps(value, ensure_ascii=False, allow_nan=False).encode('utf-8')
    except (ValueError, TypeError, OverflowError):
        raise Verifieringsfel('Verifieringsbeviset är inte ändlig JSON') from None
    if len(raw) > MAX_BYTES:
        raise Verifieringsfel('Verifieringsbeviset är för stort')
    if (value.get('version') != 1 or type(value.get('version')) is not int
            or value.get('verifierare_version') != VERSION
            or value.get('task_id') != underlag['task_id'] or value.get('head_sha') != head
            or not isinstance(head, str) or not kvalitet.SHA.fullmatch(head)
            or value.get('kravversion') != underlag.get('kravversion')
            or type(value.get('kravversion')) is not type(underlag.get('kravversion'))
            or value.get('kravhash') != underlag.get('kravhash')):
        raise Verifieringsfel('Beviset gäller fel uppdrag, kod- eller kravversion')
    q = value.get('kvalitet')
    if not kvalitet.giltig(q, head):
        raise Verifieringsfel('Riskbaserade kvalitetsprov saknas eller är röda')
    if kvalitet.RISKER.index(q['riskklass']) < kvalitet.RISKER.index(underlag['riskklass_min']):
        raise Verifieringsfel('Producenten får inte sänka den fastställda kvalitetsrisken')
    files = value.get('filer')
    if (not isinstance(files, list) or not 1 <= len(files) <= 500
            or not all(isinstance(f, str) and 1 <= len(f) <= 400 and not any(ord(c) < 32 for c in f) for f in files)
            or len(set(files)) != len(files)):
        raise Verifieringsfel('En fullständig, entydig ändrad filslista krävs')
    if actual_files is not None and set(files) != set(actual_files):
        raise Verifieringsfel('Manifestets filslista matchar inte den faktiska diffen')
    changed = [{'filename': f} for f in files]
    floor = kvalitet.riskklass(changed, c_traffar(changed))
    if kvalitet.RISKER.index(q['riskklass']) < kvalitet.RISKER.index(floor):
        raise Verifieringsfel('Ändrade filer kräver högre kvalitetsrisk')
    if q['riskklass'] == 'kritisk':
        # 275 does not guess an owner decision from a model, PR text or bool.
        raise Verifieringsfel('Kritisk verifiering kräver ett separat exakt bundet ägarkvitto')
    tests = value.get('tester')
    if not isinstance(tests, list) or not 1 <= len(tests) <= 1000:
        raise Verifieringsfel('Verkligt körda prov saknas')
    ids = set()
    for test in tests:
        if (not isinstance(test, dict) or set(test) != {'id', 'ok', 'kord'}
                or not isinstance(test.get('id'), str) or not TEST_ID.fullmatch(test['id'])
                or test['id'] in ids or test.get('ok') is not True or test.get('kord') is not True):
            raise Verifieringsfel('Ett prov är rött, okört, dubblerat eller saknar giltig identitet')
        ids.add(test['id'])
    criteria = value.get('kriterier')
    if not isinstance(criteria, list) or len(criteria) != len(underlag['kriterier']):
        raise Verifieringsfel('Alla låsta kriterier måste ha egna provbevis')
    seen = set()
    for criterion in criteria:
        if not isinstance(criterion, dict) or set(criterion) != {'kriterium', 'prov_ids'}:
            raise Verifieringsfel('Kriteriemappningen är ogiltig')
        text, refs = criterion.get('kriterium'), criterion.get('prov_ids')
        if (not isinstance(text, str) or text not in underlag['kriterier'] or text in seen
                or not isinstance(refs, list) or not refs or len(refs) > 1000
                or not all(isinstance(r, str) and r in ids for r in refs)
                or len(refs) != len(set(refs))):
            raise Verifieringsfel('Kriteriet saknar entydigt bevis från körda prov')
        seen.add(text)
    if value.get('verifierade_tillagg') != []:
        raise Verifieringsfel('Tillägg upphöjs först när separat tilläggsproveniens är verifierad')
    return value


def make_verifierare(client, task_id, worker_id, provkorare):
    """Compatible with the worker's review callback; never buys an AI opinion.

    Explicit opt-in by trusted executor code. No automatic legacy switch occurs
    until a real verification-plan/test-runner source has been connected.
    """
    if not _uuid(task_id) or not _uuid(worker_id):
        raise Verifieringsfel('Verifieraren kräver uppdrag och worker som fullständiga UUID')
    if not callable(provkorare):
        raise Verifieringsfel('Betrodd provkörare och kriteriemappning saknas')

    def verifiera(lev, sha, filer, tester, mapp=None):
        source = client.rpc('zeus_intern_verifiering_underlag', {
            'p_task': task_id, 'p_worker': worker_id}).execute().data
        source = validate_underlag(source, task_id)
        # --no-renames includes both sides of a move. A protected source cannot
        # disappear by being renamed to an innocuous destination.
        if (not isinstance(sha, str) or not kvalitet.SHA.fullmatch(sha)
                or not isinstance(getattr(lev, 'base', None), str)
                or not kvalitet.SHA.fullmatch(lev.base) or not callable(getattr(lev, 'git', None))):
            raise Verifieringsfel('Betrodd, versionsbunden Git-diff saknas')
        names = lev.git('diff', '--no-renames', '--name-only', '-z', lev.base, sha)
        if not isinstance(names, str) or not names.endswith('\0'):
            raise Verifieringsfel('Fullständig ändrad filslista kunde inte läsas')
        actual_files = names[:-1].split('\0')
        # The callback receives no credentials or client; the DB rereads live
        # task/claim/requirements under its own lock before accepting anything.
        proof = provkorare(lev, sha, tuple(actual_files), dict(tester), json.loads(json.dumps(source)))
        proof = validate_manifest(proof, source, sha, actual_files)
        result = client.rpc('zeus_intern_verifiering_spara', {
            'p_task': task_id, 'p_worker': worker_id, 'p_commit': sha,
            'p_bevis': proof, 'p_kravversion': source.get('kravversion'),
            'p_kravhash': source.get('kravhash')}).execute().data
        if (not isinstance(result, dict) or not _uuid(result.get('granskning_id'))
                or result.get('verifieringssatt') != 'intern' or result.get('oberoende') is not False
                or result.get('godkand') is not True):
            raise Verifieringsfel('Databasen lämnade inget giltigt internt verifieringskvitto')
        return result
    return verifiera
