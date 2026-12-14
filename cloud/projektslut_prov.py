"""Kör Elpriskollens publicerade produktprov för ett fryst 390-ärende.

Utfallet beskriver observationer. 143:s ordinarie leveransgrind kräver ett
separat betrott verifieringsuppdrag och registrerad mottagning för K4.
"""

import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
from uuid import UUID

from cloud.elpriskollen_source import PROBE_CONTAINER
from scripts import elpriskollen_helhetsprov as produkt
from scripts.projekt_releaseobservation import publiceringsprov
from scripts.publiceringsgrind import strategi


PROJECT_ID = '34892b56-244f-4bb0-b2f0-b39827af8644'
PRODUCT_REPO = 'zeus-projekt/elpriskollen'
ROOT = Path(__file__).resolve().parents[1]
OBSERVATOR = 'projekt_releaseobservation.py'
PROVKORARE = 'elpriskollen_helhetsprov.py'
PROV_MILJO = ('PATH', 'HOME', 'LANG', 'LC_ALL', 'TMPDIR', 'XDG_CACHE_HOME', 'PLAYWRIGHT_BROWSERS_PATH')
TOKEN = 'VERCEL_READ_TOKEN'
KRAV = tuple((kod, text) for kod, text, _ in produkt.CRITERIA)


def _sha(value, length):
    return isinstance(value, str) and re.fullmatch(r'[0-9a-f]{%d}' % length, value) is not None


def _uuid(value):
    try:
        return isinstance(value, str) and str(UUID(value)) == value
    except ValueError:
        return False


def _digest(value):
    # Samma blanksteg och UTF-8 som jsonb::text för de här arrayerna och två fasta objektsfälten.
    return hashlib.sha256(json.dumps(value, ensure_ascii=False).encode('utf-8')).hexdigest()


def _bind(underlag, signatur):
    if not isinstance(underlag, dict):
        return None, 'arendeunderlag_ogiltigt'
    if (underlag.get('projekt_id') != PROJECT_ID
            or underlag.get('repo') != PRODUCT_REPO
            or str(underlag.get('repo_id')) != produkt.REPO_ID
            or underlag.get('vercel_projekt') != produkt.PROJECT_ID
            or underlag.get('produktionsadress') != f'https://{produkt.ALIAS}'):
        return None, 'projekt_eller_repobindning_saknas'
    plan_id = underlag.get('plan_id')
    plan_sha = underlag.get('plan_sha')
    version = underlag.get('kravversion')
    kravhash = underlag.get('kravhash')
    mandat = underlag.get('mandat_acceptanskriterier')
    mandat_hash = underlag.get('mandat_kriteriehash')
    if (not _uuid(plan_id) or not _sha(plan_sha, 64) or type(version) is not int or version < 0
            or not isinstance(mandat, list) or not _sha(mandat_hash, 64)):
        return None, 'arendeunderlag_ogiltigt'

    if version == 0:
        if ('kravhash' not in underlag or kravhash is not None or underlag.get('krav_id') is not None
                or underlag.get('produktkrav') is not None):
            return None, 'arendeunderlag_ogiltigt'
        krav = mandat
        mandat_data = mandat
    else:
        aktuella = underlag.get('produktkrav')
        krav_id = underlag.get('krav_id')
        if (type(krav_id) is not int or not 1 <= krav_id <= 2**63 - 1 or not _sha(kravhash, 64)
                or not isinstance(aktuella, dict) or type(aktuella.get('version')) is not int
                or aktuella['version'] != version or aktuella.get('sha256') != kravhash):
            return None, 'arendeunderlag_ogiltigt'
        bestallda = aktuella.get('bestallda')
        acceptans = aktuella.get('acceptans')
        if not isinstance(bestallda, list) or not isinstance(acceptans, list) or aktuella.get('tillagg') != []:
            return None, 'kravprofil_saknas'
        krav = mandat + bestallda + acceptans
        design = underlag.get('designreferens')
        if design is not None and not isinstance(design, str):
            return None, 'arendeunderlag_ogiltigt'
        mandat_data = {'designreferens': design, 'acceptanskriterier': mandat}

    if krav != [text for _, text in KRAV]:
        return None, 'kravprofil_saknas'
    try:
        giltig_signatur = (mandat_hash == _digest(mandat_data)
                           and signatur == f'{plan_id}:{_digest([plan_sha, version, kravhash, mandat_hash])}')
    except (UnicodeError, RecursionError, ValueError):
        giltig_signatur = False
    if not giltig_signatur:
        return None, 'arendesignatur_ogiltig'
    sha = underlag.get('slutlig_mergad_sha')
    if not _sha(sha, 40):
        return None, 'slutlig_revision_saknas'
    return {
        'projekt_id': PROJECT_ID,
        'plan_id': plan_id,
        'plan_sha': plan_sha,
        'kravversion': version,
        'kravhash': kravhash,
        'mandat_kriteriehash': mandat_hash,
        'signatur': signatur,
        'slutlig_mergad_sha': sha,
    }, None


def _invoke(script, args, env):
    return subprocess.run(
        [sys.executable, str(ROOT / 'scripts' / script), *args],
        cwd=ROOT, env=env, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL, timeout=300, check=False,
    )


def _stage(invoke, script, args, env, destination, exit_codes):
    result = invoke(script, args, env)
    if (result.returncode not in exit_codes or not isinstance(result.stdout, bytes)
            or len(result.stdout) > produkt.MAX_INPUT_BYTES):
        raise ValueError('ogiltigt provresultat')
    destination.write_bytes(result.stdout)
    return produkt._read_document(destination, 'ogiltigt_provresultat')


def _fynd(report):
    rows = report.get('criteria')
    if not isinstance(rows, list) or len(rows) != len(KRAV):
        raise ValueError('ofullständiga kriterier')
    findings = []
    for row, (code, text) in zip(rows, KRAV):
        if (not isinstance(row, dict) or row.get('id') != code or row.get('text') != text
                or not produkt._result({'status': row.get('status'), 'detail': row.get('detail')})
                or (code == 'K4' and row['status'] == 'pass')):
            raise ValueError('ogiltigt kriterium')
        findings.append({key: row[key] for key in ('id', 'text', 'status', 'detail')})
    expected_status = 'fail' if any(row['status'] == 'fail' for row in findings) else 'unknown'
    if report.get('status') != expected_status or report.get('project_requirements_verified') is not False:
        raise ValueError('ogiltig resultatstatus')
    return findings


def _outcome(code, fynd, nasta, bindning=None, release=None):
    return {'code': code, 'fynd': fynd, 'nasta': nasta, 'bindning': bindning, 'release': release}


def run_case(underlag, checkout, team_id, *, signatur, profile=None, invoke=None, receipt_scope=False, grind=publiceringsprov, projektkrav=None):
    """Pröva ett betrott ärendeunderlag utan att skriva en attest eller ett besök."""

    bindning, fel = _bind(underlag, signatur)
    if fel:
        return _outcome(fel, [], 'Återläs ärendets aktuella plan, krav och slutrevision.')
    if not isinstance(team_id, str) or not re.fullmatch(r'team_[A-Za-z0-9]{1,120}', team_id):
        return _outcome('vercel_team_saknas', [], 'Använd projektets registrerade Vercel-team.')
    env = {key: os.environ[key] for key in PROV_MILJO if key in os.environ}
    observer_env = env | {TOKEN: os.environ.get(TOKEN, '')}
    if PROBE_CONTAINER in os.environ:
        env[PROBE_CONTAINER] = os.environ[PROBE_CONTAINER]
    invoke = _invoke if invoke is None else invoke
    scope = [
        '--team-id', team_id, '--project-id', produkt.PROJECT_ID, '--repo-id', produkt.REPO_ID,
        '--git-sha', bindning['slutlig_mergad_sha'], '--alias', produkt.ALIAS,
    ]
    nasta = 'Upprepa provet efter att samma registrerade release kan styrkas.'
    try:
        with tempfile.TemporaryDirectory(prefix='zeus-projektslut-') as katalog:
            before, run, after, final = (Path(katalog) / name for name in ('fore.json', 'prov.json', 'efter.json', 'slut.json'))
            fore = _stage(invoke, OBSERVATOR, ['before', *scope], observer_env, before, (0, 1, 2))
            if fore.get('status') != 'observed':
                if fore.get('code') in ('missing_read_token', 'provider_denied'):
                    nasta = 'Kör releaseavläsningen med projektets befintliga Vercel-läsbehörighet.'
                return _outcome('release_fore_okand', [], nasta, bindning)
            observation = produkt._release(before, before=True)['observation']
            if observation['team_id'] != team_id or observation['sha'] != bindning['slutlig_mergad_sha']:
                return _outcome('releasebindning_avviker', [], nasta, bindning)
            probe_args = ['probe', '--before-file', str(before), '--checkout', str(checkout)]
            if profile is not None:
                probe_args.extend(['--profile', str(profile)])
            _stage(invoke, PROVKORARE, probe_args, env, run, (0,))
            krav466 = strategi(produkt.ALIAS.split('.')[0].removeprefix('zeus-')) | (projektkrav or {})
            k1 = grind(observation, checkout, krav466)
            observer_env['ZEUS_K1_KRAV'] = json.dumps(krav466)
            if 'ZEUS_KVITTON' in os.environ:
                observer_env['ZEUS_KVITTON'] = os.environ['ZEUS_KVITTON']
            efter = _stage(invoke, OBSERVATOR, ['after', *scope, '--before-file', str(before)], observer_env, after, (0, 1, 2))
            if efter.get('code') == 'publiceringsgrind':
                return _outcome('provkorning_ofullstandig', [],
                                ('K1 stoppar publik sida. ' + ', '.join(efter['fel']))[:900], bindning)
            if efter.get('status') != 'same_release':
                return _outcome('release_efter_okand', [], nasta, bindning)
            if produkt._release(after, before=False)['observation'] != observation:
                return _outcome('releasebindning_avviker', [], nasta, bindning)
            report = _stage(invoke, PROVKORARE,
                            ['report', '--before-file', str(before), '--probe-file', str(run), '--after-file', str(after)],
                            env, final, (1,))
            if (report.get('observation') != observation
                    or report.get('before_observed_at') != fore['observed_at']
                    or report.get('after_observed_at') != efter['observed_at']):
                return _outcome('releasebindning_avviker', [], nasta, bindning)
            fynd = _fynd(report)
            if k1['godkand'] is not True:
                return _outcome('provkorning_ofullstandig', [],
                                ('K1 stoppar bygget. ' + ', '.join(k1['fel']))[:900], bindning)
    except (OSError, ValueError, subprocess.SubprocessError):
        return _outcome('provkorning_ofullstandig', [], nasta, bindning)

    release = {field: observation[field] for field in (
        'deployment_id', 'sha', 'alias', 'project_id', 'repo_id', 'team_id', 'deployment_url',
    )}
    release.update(before_at=report['before_observed_at'], after_at=report['after_observed_at'])
    if any(row['status'] == 'fail' for row in fynd):
        return _outcome('produktkrav_underkant', fynd,
                        'Rätta de underkända kriterierna och pröva den nya releasen.', bindning, release)
    if any(row['status'] == 'unknown' and row['id'] != 'K4' for row in fynd):
        return _outcome('produktprov_ofullstandigt', fynd,
                        'Ordna den saknade provmiljön och upprepa de ofullständiga proven.', bindning, release)
    result = _outcome('mottagarkvitto_saknas', fynd,
                      'Verifiera en faktiskt mottagen sidvisning från den bundna releasen.',
                      bindning, release)
    if (receipt_scope and report.get('browser', {}).get('beacon_och_kalla', {}).get('status') == 'pass'
            and all(row['status'] == 'pass' or row['id'] == 'K4' for row in fynd)):
        result['_mottagarscope'] = observation
    return result
