"""Läsprov av två ändringar och en återställning av Elpriskollens publicerade kod."""
import argparse
import json
import os
from pathlib import Path
import re
import subprocess
import sys
from types import SimpleNamespace

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from cloud.elpriskollen_source import ORIGINS
from scripts import elpriskollen_helhetsprov as produkt


STEG = ('baslinje', 'andring_1', 'andring_2', 'aterstalld')
SHA = re.compile(r'[0-9a-f]{40}')


def git(repo, *args):
    env = {'PATH': os.defpath, 'GIT_CONFIG_NOSYSTEM': '1', 'GIT_CONFIG_GLOBAL': os.devnull,
           'GIT_GRAFT_FILE': os.devnull,
           'GIT_NO_LAZY_FETCH': '1', 'GIT_ALLOW_PROTOCOL': '', 'GIT_TERMINAL_PROMPT': '0'}
    try:
        return subprocess.check_output(
            ['git', '--no-replace-objects', '-C', str(repo), *args], env=env,
            stderr=subprocess.DEVNULL, timeout=15, text=True,
        ).strip()
    except (OSError, subprocess.SubprocessError, UnicodeError):
        raise produkt.ProofError('git_evidence_unavailable') from None


def las_steg(directory):
    return produkt._report(SimpleNamespace(
        before_file=directory / 'before.json', probe_file=directory / 'probe.json',
        after_file=directory / 'after.json',
    ))


def verifiera(checkout, mal_sha, kataloger):
    if not SHA.fullmatch(mal_sha):
        raise produkt.ProofError('invalid_target_sha')
    if git(checkout, 'config', '--local', '--get', 'remote.origin.url').lower() not in ORIGINS:
        raise produkt.ProofError('wrong_repository')
    prov = [las_steg(katalog) for katalog in kataloger]
    for tidigare, senare in zip(prov, prov[1:]):
        if tidigare['after_observed_at'] >= senare['before_observed_at']:
            raise produkt.ProofError('overlapping_observations')

    observationer = [p['observation'] for p in prov]
    if len({o['team_id'] for o in observationer}) != 1:
        raise produkt.ProofError('team_changed')
    # Samma Vercel-deployment kan observeras igen vid en återställning av aliaset.
    # En deployment och dess fasta adress måste ändå avse samma Git-revision.
    per_id, per_url = {}, {}
    for o in observationer:
        dep, url, sha = o['deployment_id'], o['deployment_url'], o['sha']
        if per_id.setdefault(dep, (url, sha)) != (url, sha) or per_url.setdefault(url, dep) != dep:
            raise produkt.ProofError('deployment_identity_changed')

    commits = [o['sha'] for o in observationer]
    trad = {}
    for sha in dict.fromkeys([*commits, mal_sha]):
        if git(checkout, 'cat-file', '-t', sha) != 'commit':
            raise produkt.ProofError('expected_commit')
        trad[sha] = git(checkout, 'rev-parse', '--verify', sha + '^{tree}')
    if len({trad[sha] for sha in commits[:3]}) != 3:
        raise produkt.ProofError('two_distinct_changes_missing')
    for tidigare, senare in zip(commits[:2], commits[1:3]):
        git(checkout, 'merge-base', '--is-ancestor', tidigare, senare)
    ater_till = next((i for i in (0, 1) if trad[commits[i]] == trad[mal_sha]), None)
    if ater_till is None:
        raise produkt.ProofError('target_not_previously_observed')
    if trad[commits[3]] != trad[mal_sha]:
        raise produkt.ProofError('restored_tree_differs')
    if commits[3] != commits[ater_till]:
        git(checkout, 'merge-base', '--is-ancestor', commits[2], commits[3])

    return {
        'schema_version': 1, 'source_comparison': 'pass', 'target_sha': mal_sha,
        'target_tree': trad[mal_sha], 'restored_to': STEG[ater_till],
        'project_requirements_verified': False,
        'stages': [{
            'stage': steg, 'sha': o['sha'], 'tree': trad[o['sha']], 'deployment_id': o['deployment_id'],
            'observed_from': p['before_observed_at'], 'observed_until': p['after_observed_at'],
            'product_status': p['status'], 'criteria': {c['id']: c['status'] for c in p['criteria']},
        } for steg, o, p in zip(STEG, observationer, prov)],
    }


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument('--checkout', type=Path, required=True)
    parser.add_argument('--mal-sha', required=True, help='Full målcommit från den beslutade återställningen.')
    for steg in STEG:
        parser.add_argument('--' + steg.replace('_', '-'), type=Path, required=True,
                            help='Katalog med before.json, probe.json och after.json från produktprovet.')
    args = parser.parse_args(argv)
    try:
        resultat = verifiera(args.checkout, args.mal_sha, [getattr(args, steg) for steg in STEG])
    except produkt.ProofError as exc:
        resultat = {'schema_version': 1, 'source_comparison': 'inconclusive', 'code': str(exc),
                    'project_requirements_verified': False}
    print(json.dumps(resultat, ensure_ascii=False))
    return 0 if resultat['source_comparison'] == 'pass' else 1


if __name__ == '__main__':
    raise SystemExit(main())
