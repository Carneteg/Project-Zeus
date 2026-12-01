#!/usr/bin/env python3
"""Koppla Elpriskollens fem produktprov till samma observerade release."""

import argparse
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import re
import stat
import sys

ROOT = str(Path(__file__).resolve().parents[1])
if ROOT not in sys.path:
    sys.path.insert(0, ROOT)

from cloud.deployment_lookup import _canonical_url, _matches  # noqa: E402


VERSION = 1
MAX_INPUT_BYTES = 64_000
PROJECT_ID = 'prj_CXVTv4RCVyMjOCkLPvnYz3BI41M7'
REPO_ID = '1474406672'
ALIAS = 'zeus-elpriskollen.vercel.app'
OBSERVATION_FIELDS = {
    'alias', 'team_id', 'project_id', 'repo_id', 'sha', 'deployment_id', 'deployment_url',
    'alias_id', 'alias_updated_at', 'rolling_release_revision',
}
SOURCE_KEYS = ('static_template', 'npm_tests', 'no_external_libraries')
BROWSER_KEYS = ('dagens_priser', 'priser_och_markeringar', 'felhantering', 'beacon_och_kalla', 'mobil_och_resurser')
CRITERIA = (
    ('K1', 'Statisk sida utan ramverk enligt projektmallen visar timpris i öre/kWh i dag och i morgon för valt '
           'elområde SE1–SE4 (SE3 förval, valet sparas), data från elprisetjustnu.se hämtad i webbläsaren.',
     ('static_template', 'dagens_priser')),
    ('K2', 'De tre billigaste timmarna och det billigaste sammanhängande 3-timmarsfönstret framhävs, aktuell timme '
           'markeras; 15-minutersvärden slås ihop till timmedel.', ('priser_och_markeringar',)),
    ('K3', 'Alla fel vid hämtning fångas och visas som ett vänligt meddelande; saknas morgondagens priser visas '
           'att de kommer efter kl. 13. Inga ohanterade promise-fel.', ('felhantering',)),
    ('K4', 'Varje sidvisning registreras med sendBeacon till Zeus besok-funktion, utan cookies och personuppgifter; '
           'källan anges i sidfoten.', ('beacon_och_kalla',)),
    ('K5', 'npm test går igenom med prov för timmedel, billigaste timmar och billigaste fönster; sidan fungerar '
           'på mobil (360 px) utan externa bibliotek.', ('npm_tests', 'no_external_libraries', 'mobil_och_resurser')),
)
STATUS = {'pass', 'fail', 'unknown'}


class ProofError(ValueError):
    """Maskinläsbar orsak som inte innehåller input eller providerdata."""


class Arguments(argparse.ArgumentParser):
    def error(self, message):
        raise ProofError('invalid_arguments')


def _arguments(argv):
    parser = Arguments(description=__doc__, allow_abbrev=False)
    modes = parser.add_subparsers(dest='mode', required=True)
    probe = modes.add_parser('probe', allow_abbrev=False, help='Kör delproven mot före-filens fasta URL och SHA.')
    probe.add_argument('--before-file', type=Path, required=True)
    probe.add_argument('--checkout', type=Path, required=True)
    probe.add_argument('--profile', type=Path, help='Valfri schema 1-profil med git_sha och selectors.')
    report = modes.add_parser('report', allow_abbrev=False, help='Kontrollera bindningen och sammanställ kriterierna.')
    report.add_argument('--before-file', type=Path, required=True)
    report.add_argument('--probe-file', type=Path, required=True)
    report.add_argument('--after-file', type=Path, required=True)
    return parser.parse_args(argv)


def _unique_pairs(pairs):
    fields = {}
    for key, value in pairs:
        if key in fields:
            raise ValueError('duplicate key')
        fields[key] = value
    return fields


def _read_document(path, code):
    try:
        flags = os.O_RDONLY | getattr(os, 'O_NONBLOCK', 0) | getattr(os, 'O_NOFOLLOW', 0)
        with os.fdopen(os.open(path, flags), 'rb') as source:
            if not stat.S_ISREG(os.fstat(source.fileno()).st_mode):
                raise ValueError('regular file required')
            raw = source.read(MAX_INPUT_BYTES + 1)
        if len(raw) > MAX_INPUT_BYTES:
            raise ValueError('file too large')
        value = json.loads(raw.decode('utf-8'), object_pairs_hook=_unique_pairs)
        if not isinstance(value, dict):
            raise ValueError('JSON object required')
        return value
    except (OSError, ValueError, RecursionError):
        raise ProofError(code) from None


def _schema(value, fields, status):
    return (set(value) == fields | {'schema_version', 'status', 'project_requirements_verified'}
            and type(value['schema_version']) is int and value['schema_version'] == VERSION
            and value['status'] == status and value['project_requirements_verified'] is False)


def _timestamp(value):
    if not isinstance(value, str) or not re.fullmatch(r'\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{6}Z', value):
        raise ValueError('canonical UTC timestamp required')
    return datetime.fromisoformat(value[:-1] + '+00:00')


def _now():
    return datetime.now(timezone.utc).isoformat(timespec='microseconds').removesuffix('+00:00') + 'Z'


def _observation(value):
    if (not isinstance(value, dict) or set(value) != OBSERVATION_FIELDS
            or value['alias'] != ALIAS or value['project_id'] != PROJECT_ID or value['repo_id'] != REPO_ID
            or not _matches(r'team_[A-Za-z0-9]{1,120}', value['team_id'])
            or not _matches(r'dpl_[A-Za-z0-9]{1,120}', value['deployment_id'])
            or not _matches(r'[A-Za-z0-9_-]{1,128}', value['alias_id'])
            or not _matches(r'[0-9a-f]{40}', value['sha'])
            or type(value['alias_updated_at']) is not int or not 0 < value['alias_updated_at'] <= 2**53 - 1):
        raise ValueError('release scope')
    revision = value['rolling_release_revision']
    if revision is not None:
        match = re.fullmatch(r'(?:ABORTED|COMPLETE):([1-9][0-9]{0,15}):([1-9][0-9]{0,15})', revision) \
            if isinstance(revision, str) else None
        if not match or not 0 < int(match[1]) <= int(match[2]) <= 2**53 - 1:
            raise ValueError('rolling release revision')
    url = value['deployment_url']
    if not isinstance(url, str) or not url.startswith('https://'):
        raise ValueError('deployment URL')
    host = url.removeprefix('https://')
    if host == ALIAS or _canonical_url(host) != url:
        raise ValueError('pinned Vercel deployment required')
    return value


def _release(path, *, before):
    code = 'invalid_before_observation' if before else 'invalid_after_observation'
    value = _read_document(path, code)
    fields = {'observation', 'observed_at'}
    if not before:
        fields.add('before_observed_at')
    try:
        if not _schema(value, fields, 'observed' if before else 'same_release'):
            raise ValueError('release document')
        _observation(value['observation'])
        _timestamp(value['observed_at'])
        if not before:
            _timestamp(value['before_observed_at'])
    except ValueError:
        raise ProofError(code) from None
    return value


def _profile(path, sha):
    if path is None:
        return None
    profile = _read_document(path, 'invalid_profile')
    if (set(profile) != {'schema_version', 'git_sha', 'selectors'}
            or type(profile['schema_version']) is not int or profile['schema_version'] != VERSION
            or profile['git_sha'] != sha or not isinstance(profile['selectors'], dict)):
        raise ProofError('invalid_profile')
    return profile['selectors']


def _result(value):
    return (isinstance(value, dict) and set(value) == {'status', 'detail'}
            and isinstance(value['status'], str) and value['status'] in STATUS
            and isinstance(value['detail'], str) and 0 < len(value['detail'].strip()) <= 2000)


def _safe_probe(probe, args, keys):
    try:
        results = probe(*args)
    except Exception:
        results = None
    if not isinstance(results, dict):
        results = {}
    return {key: results[key] if key in results and _result(results[key])
            else {'status': 'unknown', 'detail': 'Delprovet gav inget giltigt utfall.'} for key in keys}


def _source_probe(checkout, sha):
    from cloud.elpriskollen_source import probe_source

    return probe_source(checkout, sha)


def _browser_probe(url, profile):
    from cloud.elpriskollen_browser import probe_browser

    return probe_browser(url, profile)


def _document(status, **fields):
    return {'schema_version': VERSION, 'status': status, 'project_requirements_verified': False, **fields}


def _probe(args):
    if os.environ.get('VERCEL_READ_TOKEN'):
        raise ProofError('token_in_probe_environment')
    before = _release(args.before_file, before=True)
    release = before['observation']
    profile = _profile(args.profile, release['sha'])
    start = _now()
    if _timestamp(before['observed_at']) > _timestamp(start):
        raise ProofError('invalid_observation_order')
    source = _safe_probe(_source_probe, (args.checkout, release['sha']), SOURCE_KEYS)
    browser = _safe_probe(_browser_probe, (release['deployment_url'], profile), BROWSER_KEYS)
    return _document('probed', observation=release, before_observed_at=before['observed_at'],
                     started_at=start, finished_at=_now(), source=source, browser=browser)


def _criterion_list(results):
    criteria = []
    for criterion_id, text, keys in CRITERIA:
        parts = [results[key] for key in keys]
        statuses = {part['status'] for part in parts}
        status = 'fail' if 'fail' in statuses else 'unknown' if 'unknown' in statuses else 'pass'
        detail = ' '.join(part['detail'] for part in parts)
        if criterion_id == 'K4' and status == 'pass':
            status = 'unknown'
            detail += (' Provet fångade beacon men stoppade POST före mottagaren.'
                       ' Ett betrott läskvitto för en sidvisning i samma verifieringssession saknas.')
        criteria.append({'id': criterion_id, 'text': text, 'status': status, 'detail': detail})
    return criteria


def _probe_document(path):
    code = 'invalid_probe_file'
    value = _read_document(path, code)
    fields = {'observation', 'before_observed_at', 'started_at', 'finished_at', 'source', 'browser'}
    try:
        if not _schema(value, fields, 'probed'):
            raise ValueError('probe document')
        _observation(value['observation'])
        for field in ('before_observed_at', 'started_at', 'finished_at'):
            _timestamp(value[field])
        for name, keys in (('source', SOURCE_KEYS), ('browser', BROWSER_KEYS)):
            parts = value[name]
            if not isinstance(parts, dict) or set(parts) != set(keys) or not all(map(_result, parts.values())):
                raise ValueError('incomplete probe results')
    except ValueError:
        raise ProofError(code) from None
    return value


def _report(args):
    before = _release(args.before_file, before=True)
    after = _release(args.after_file, before=False)
    probe = _probe_document(args.probe_file)
    if not before['observation'] == probe['observation'] == after['observation']:
        raise ProofError('release_changed')
    if not before['observed_at'] == probe['before_observed_at'] == after['before_observed_at']:
        raise ProofError('observation_mismatch')
    timings = [before['observed_at'], probe['started_at'], probe['finished_at'], after['observed_at']]
    if timings != sorted(timings):
        raise ProofError('invalid_observation_order')
    criteria = _criterion_list(probe['source'] | probe['browser'])
    status = 'fail' if any(part['status'] == 'fail' for part in criteria) else 'unknown'
    return _document(status, observation=before['observation'], before_observed_at=timings[0],
                     started_at=timings[1], finished_at=timings[2], after_observed_at=timings[3],
                     criteria=criteria, source=probe['source'], browser=probe['browser'])


def main(argv=None):
    try:
        args = _arguments(argv)
        result = _probe(args) if args.mode == 'probe' else _report(args)
        code = 0 if args.mode == 'probe' else 1
    except ProofError as error:
        reason = str(error)
        code = 2 if reason in {'invalid_arguments', 'token_in_probe_environment'} else 1
        status = 'configuration_error' if code == 2 else 'inconclusive'
        result = _document(status, code=reason)
    print(json.dumps(result, ensure_ascii=False, separators=(',', ':')))
    return code


if __name__ == '__main__':
    raise SystemExit(main())
