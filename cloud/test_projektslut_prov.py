"""Revisions-, krav- och processgränser för projektslutets produktprov."""

import hashlib
import json
from pathlib import Path
import subprocess
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch

from cloud import projektslut_prov as prov
from scripts import elpriskollen_helhetsprov as produkt


PLAN = '11111111-1111-4111-8111-111111111111'
TEAM = 'team_Product'
SHA = 'a' * 40
TIDER = tuple(f'2026-12-01T10:00:0{sekund}.000000Z' for sekund in range(4))
KNOWN_CRITERIA = [text for _, text, _ in produkt.CRITERIA]
PASS = {'status': 'pass', 'detail': 'Observerad i isolerat prov.'}


def postgres_sha(value):
    canonical = json.dumps(value, ensure_ascii=False, separators=(', ', ': '))
    return hashlib.sha256(canonical.encode('utf-8')).hexdigest()


def case(version=0):
    plan_sha = 'd' * 64
    mandat = KNOWN_CRITERIA.copy()
    kravhash = None
    underlag = {
        'projekt_id': prov.PROJECT_ID,
        'plan_id': PLAN,
        'plan_sha': plan_sha,
        'kravversion': version,
        'krav_id': None,
        'kravhash': None,
        'repo': 'zeus-projekt/elpriskollen',
        'repo_id': 1474406672,
        'vercel_projekt': produkt.PROJECT_ID,
        'produktionsadress': f'https://{produkt.ALIAS}',
        'slutlig_mergad_sha': SHA,
        'produktkrav': None,
    }
    canonical_mandat = mandat
    if version:
        kravhash = 'e' * 64
        mandat = KNOWN_CRITERIA[:3]
        designreferens = 'https://example.org/design'
        canonical_mandat = {'designreferens': designreferens, 'acceptanskriterier': mandat}
        underlag.update(krav_id=4,
                         kravhash=kravhash, designreferens=designreferens,
                         produktkrav={'version': version, 'sha256': kravhash,
                                      'bestallda': KNOWN_CRITERIA[3:4], 'acceptans': KNOWN_CRITERIA[4:],
                                      'tillagg': []})
    mandat_hash = postgres_sha(canonical_mandat)
    underlag.update(mandat_acceptanskriterier=mandat, mandat_kriteriehash=mandat_hash)
    return underlag, f'{PLAN}:{postgres_sha([plan_sha, version, kravhash, mandat_hash])}'


def fixture_grind(observation, checkout, krav):
    """392 har en simulerad release och inget renderbart projekt."""
    assert observation['alias'] == produkt.ALIAS
    assert krav['namn'] == produkt.ALIAS.split('.')[0].removeprefix('zeus-')
    return {'godkand': True, 'fel': []}


class LocalRunner:
    def __init__(self):
        self.calls = []
        self.after_change = False
        self.forge_pass = False
        self.browser_failure = None
        self.release = {
            'alias': produkt.ALIAS, 'team_id': TEAM, 'project_id': produkt.PROJECT_ID,
            'repo_id': produkt.REPO_ID, 'sha': SHA, 'deployment_id': 'dpl_First',
            'deployment_url': 'https://elpriskollen-fixture.vercel.app', 'alias_id': 'alias1',
            'alias_updated_at': 7, 'rolling_release_revision': None,
        }

    @staticmethod
    def _output(script, status, code=0, **fields):
        document = produkt._document(status, **fields)
        return subprocess.CompletedProcess(script, code, json.dumps(document).encode('utf-8'))

    def __call__(self, script, args, env):
        self.calls.append((script, args.copy(), env.copy()))
        if args[0] == 'before':
            return self._output(script, 'observed', observation=self.release, observed_at=TIDER[0])
        if args[0] == 'after':
            observation = self.release | ({'deployment_id': 'dpl_Changed'} if self.after_change else {})
            return self._output(script, 'same_release', observation=observation,
                                observed_at=TIDER[3], before_observed_at=TIDER[0])
        if args[0] == 'probe':
            browser = dict.fromkeys(produkt.BROWSER_KEYS, PASS)
            if self.browser_failure:
                criterion, status = self.browser_failure
                browser[criterion] = {'status': status, 'detail': 'Isolerat negativt prov.'}
            return self._output(script, 'probed', observation=self.release, before_observed_at=TIDER[0],
                                started_at=TIDER[1], finished_at=TIDER[2], browser=browser,
                                source=dict.fromkeys(produkt.SOURCE_KEYS, PASS))
        args = SimpleNamespace(**{key.removeprefix('--').replace('-', '_'): Path(value)
                                  for key, value in zip(args[1::2], args[2::2])})
        report = produkt._report(args)
        if self.forge_pass:
            report['criteria'][3]['status'] = 'pass'
        return subprocess.CompletedProcess(script, 1, json.dumps(report).encode('utf-8'))


class ProjektslutProvTest(unittest.TestCase):
    def setUp(self):
        self.underlag, self.signatur = case()
        self.runner = LocalRunner()

    def run_case(self):
        return prov.run_case(self.underlag, Path('/prov/produkt'), TEAM,
                             signatur=self.signatur, invoke=self.runner,
                             grind=fixture_grind)

    def test_saknad_playwright_stoppar_ordinarie_grind(self):
        with tempfile.TemporaryDirectory() as katalog, patch.dict(
                'os.environ', {'ZEUS_KVITTON': katalog}, clear=True), patch.dict(
                'sys.modules', {'playwright.sync_api': None}):
            svar = prov.run_case(self.underlag, Path('/prov/produkt'), TEAM,
                                 signatur=self.signatur, invoke=self.runner, receipt_scope=True)
            self.assertEqual(svar['code'], 'provkorning_ofullstandig')
            self.assertIn('Playwright', svar['nasta'])
            self.assertNotIn('_mottagarscope', svar)
            kvitto, = Path(katalog).glob('*/kvitto.json')
            self.assertIs(json.loads(kvitto.read_text())['godkand'], False)

    def test_k1_stoppar_aven_vid_samma_release(self):
        svar = prov.run_case(self.underlag, Path('/prov/produkt'), TEAM, signatur=self.signatur,
                             invoke=self.runner, grind=lambda *_: {'godkand': False, 'fel': ['målytor']})
        self.assertEqual(svar['code'], 'provkorning_ofullstandig')
        self.assertIn('målytor', svar['nasta'])
        self.assertNotIn('_mottagarscope', svar)

    def test_release_scope_and_separate_process_environment(self):
        with patch.dict('os.environ', {
            'VERCEL_READ_TOKEN': 'vercel-läsning', 'SUPABASE_KEY': 'db-fixtur', 'GH_TOKEN': 'git-fixtur',
        }, clear=True):
            result = self.run_case()
        self.assertEqual('mottagarkvitto_saknas', result['code'])
        self.assertEqual(['pass', 'pass', 'pass', 'unknown', 'pass'],
                         [row['status'] for row in result['fynd']])
        self.assertEqual({
            'deployment_id': 'dpl_First', 'sha': SHA, 'before_at': TIDER[0], 'after_at': TIDER[3],
            'alias': produkt.ALIAS, 'project_id': produkt.PROJECT_ID, 'repo_id': produkt.REPO_ID,
            'team_id': TEAM, 'deployment_url': 'https://elpriskollen-fixture.vercel.app',
        }, result['release'])
        self.assertEqual(self.signatur, result['bindning']['signatur'])
        self.assertEqual(['before', 'probe', 'after', 'report'],
                         [args[0] for _, args, _ in self.runner.calls])
        for _, args, env in self.runner.calls:
            self.assertNotIn('SUPABASE_KEY', env)
            self.assertNotIn('GH_TOKEN', env)
            self.assertNotIn('vercel-läsning', args)
            if args[0] in ('before', 'after'):
                self.assertEqual('vercel-läsning', env['VERCEL_READ_TOKEN'])
                self.assertEqual(SHA, args[args.index('--git-sha') + 1])
                self.assertEqual(TEAM, args[args.index('--team-id') + 1])
            else:
                self.assertNotIn('VERCEL_READ_TOKEN', env)

    def test_release_changed_before_after_rejects_all_findings(self):
        self.runner.after_change = True
        result = self.run_case()
        self.assertEqual('releasebindning_avviker', result['code'])
        self.assertEqual([], result['fynd'])
        self.assertEqual(3, len(self.runner.calls))

    def test_missing_revision_and_wrong_case_never_run_a_probe(self):
        self.underlag['slutlig_mergad_sha'] = None
        self.assertEqual('slutlig_revision_saknas', self.run_case()['code'])
        self.underlag['repo_id'] = '99'
        self.assertEqual('projekt_eller_repobindning_saknas', self.run_case()['code'])
        self.assertFalse(self.runner.calls)

    def test_legacy_criteria_must_match_text_order_and_signature(self):
        self.underlag['plan_sha'] = 'f' * 64
        self.assertEqual('arendesignatur_ogiltig', self.run_case()['code'])
        self.underlag['mandat_acceptanskriterier'].reverse()
        self.assertEqual('kravprofil_saknas', self.run_case()['code'])
        self.assertFalse(self.runner.calls)

    def test_version_140_matches_entire_sequence_or_stops(self):
        self.underlag, self.signatur = case(3)
        self.assertEqual('mottagarkvitto_saknas', self.run_case()['code'])
        self.assertEqual(4, len(self.runner.calls))
        self.underlag['produktkrav']['bestallda'].append('Ett ytterligare beslutat krav.')
        self.assertEqual('kravprofil_saknas', self.run_case()['code'])
        self.assertEqual(4, len(self.runner.calls))

    def test_version_140_rejects_invalid_database_ids_before_probing(self):
        self.underlag, self.signatur = case(1)
        for invalid_id in (None, True, 0, -1, 2**63, 4.0, '4', PLAN):
            with self.subTest(krav_id=invalid_id):
                self.underlag['krav_id'] = invalid_id
                self.assertEqual('arendeunderlag_ogiltigt', self.run_case()['code'])
        self.assertFalse(self.runner.calls)

    def test_local_k4_success_cannot_be_substituted_for_a_server_receipt(self):
        self.runner.forge_pass = True
        result = self.run_case()
        self.assertEqual('provkorning_ofullstandig', result['code'])
        self.assertEqual([], result['fynd'])

    def test_browser_unknown_and_functional_failure_retain_findings(self):
        self.runner.browser_failure = ('dagens_priser', 'unknown')
        result = self.run_case()
        self.assertEqual('produktprov_ofullstandigt', result['code'])
        self.assertEqual('unknown', result['fynd'][0]['status'])
        self.runner.browser_failure = ('felhantering', 'fail')
        result = self.run_case()
        self.assertEqual('produktkrav_underkant', result['code'])
        self.assertEqual('fail', result['fynd'][2]['status'])


if __name__ == '__main__':
    unittest.main()
