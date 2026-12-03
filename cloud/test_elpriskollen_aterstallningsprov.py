"""C8:s läsprov med riktiga lokala Git-objekt och syntetiska 1218-observationer."""
import contextlib
from io import StringIO
import json
from pathlib import Path
import subprocess
import tempfile
import unittest

from cloud import test_elpriskollen_helhetsprov as exempel
from scripts import elpriskollen_aterstallningsprov as prov


class Aterstallningsprov(unittest.TestCase):
    def setUp(self):
        area = tempfile.TemporaryDirectory()
        self.addCleanup(area.cleanup)
        self.root = Path(area.name)
        self.repo = self.root / 'repo'
        self.repo.mkdir()
        self.git('init', '-q')
        self.git('remote', 'add', 'origin', 'https://github.com/zeus-projekt/elpriskollen.git')
        self.commits = [self.commit(text) for text in ('ursprung', 'ändring ett', 'ändring två', 'ändring ett')]
        self.dirs = []
        for i, stage in enumerate(prov.STEG):
            directory = self.root / stage
            directory.mkdir()
            self.dirs.append(directory)
            self.release(i, self.commits[i])

    def git(self, *args):
        return subprocess.check_output(['git', '-C', str(self.repo), *args], text=True,
                                       stderr=subprocess.DEVNULL).strip()

    def commit(self, text):
        (self.repo / 'produkt.txt').write_text(text, encoding='utf-8')
        self.git('add', 'produkt.txt')
        self.git('-c', 'user.name=Prov', '-c', 'user.email=prov@example.invalid',
                 'commit', '-qm', text)
        return self.git('rev-parse', 'HEAD')

    def release(self, i, sha, *, identity=None, hour=None, team='team_fixture', browser_fail=False):
        identity = i if identity is None else identity
        hour = i if hour is None else hour
        tider = [f'2026-12-01T{hour:02d}:00:0{s}.000000Z' for s in range(4)]
        obs = {**exempel.observation(), 'sha': sha, 'team_id': team,
               'deployment_id': f'dpl_test{identity}', 'deployment_url': f'https://release-{identity}.vercel.app'}
        gemensam = {'schema_version': 1, 'project_requirements_verified': False, 'observation': obs}
        browser = exempel.results(exempel.cli.BROWSER_KEYS)
        if browser_fail:
            browser['dagens_priser'] = {'status': 'fail', 'detail': 'Timpriser saknas.'}
        dokument = {
            'before': {**gemensam, 'status': 'observed', 'observed_at': tider[0]},
            'probe': {**gemensam, 'status': 'probed', 'before_observed_at': tider[0],
                      'started_at': tider[1], 'finished_at': tider[2],
                      'source': exempel.results(exempel.cli.SOURCE_KEYS), 'browser': browser},
            'after': {**gemensam, 'status': 'same_release', 'before_observed_at': tider[0],
                      'observed_at': tider[3]},
        }
        for namn, innehall in dokument.items():
            (self.dirs[i] / (namn + '.json')).write_text(json.dumps(innehall), encoding='utf-8')

    def kor(self, mal=None):
        args = ['--checkout', str(self.repo), '--mal-sha', mal or self.commits[1]]
        for steg, katalog in zip(prov.STEG, self.dirs):
            args.extend(['--' + steg.replace('_', '-'), str(katalog)])
        svar = StringIO()
        with contextlib.redirect_stdout(svar):
            code = prov.main(args)
        return code, json.loads(svar.getvalue())

    def test_ny_commit_med_precis_malets_trad_och_fem_krav(self):
        code, resultat = self.kor()
        self.assertEqual((code, resultat['source_comparison'], resultat['restored_to']), (0, 'pass', 'andring_1'))
        self.assertNotEqual(self.commits[1], self.commits[3])
        self.assertEqual(resultat['stages'][1]['tree'], resultat['stages'][3]['tree'])
        self.assertFalse(resultat['project_requirements_verified'])
        self.assertEqual([s['criteria']['K4'] for s in resultat['stages']], ['unknown'] * 4)

    def test_atergang_till_samma_fasta_deployment(self):
        self.release(3, self.commits[1], identity=1)
        self.assertEqual(self.kor()[0], 0)

    def test_produktfel_stannar_kvar_vid_korrekt_kodaterstallning(self):
        self.release(3, self.commits[3], browser_fail=True)
        code, resultat = self.kor()
        self.assertEqual((code, resultat['stages'][-1]['product_status']), (0, 'fail'))
        self.assertFalse(resultat['project_requirements_verified'])

    def test_fel_trad_och_fel_mal(self):
        self.assertEqual(self.kor(self.commits[0])[1]['code'], 'restored_tree_differs')
        self.assertEqual(self.kor(self.commits[2])[1]['code'], 'target_not_previously_observed')

    def test_samma_kod_två_ganger_ar_inte_tva_andringar(self):
        self.release(2, self.commits[1])
        self.assertEqual(self.kor()[1]['code'], 'two_distinct_changes_missing')

    def test_overlappande_tid_och_frammande_team(self):
        self.release(2, self.commits[2], hour=1)
        self.assertEqual(self.kor()[1]['code'], 'overlapping_observations')
        self.release(2, self.commits[2], team='team_other')
        self.assertEqual(self.kor()[1]['code'], 'team_changed')

    def test_deploymentid_kan_inte_byta_commit(self):
        self.release(3, self.commits[3], identity=1)
        self.assertEqual(self.kor()[1]['code'], 'deployment_identity_changed')

    def test_fristående_commit_med_rätt_träd_är_inte_210s_återställning(self):
        tree = self.git('rev-parse', self.commits[1] + '^{tree}')
        fristaende = self.git('-c', 'user.name=Prov', '-c', 'user.email=prov@example.invalid',
                             'commit-tree', tree, '-m', 'Fristående historik')
        self.release(3, fristaende)
        self.assertNotEqual(self.kor()[0], 0)
        self.assertNotEqual(self.kor(mal=fristaende)[0], 0)
        (self.repo / '.git/info/grafts').write_text(f'{fristaende} {self.commits[2]}\n', encoding='utf-8')
        self.assertNotEqual(self.kor()[0], 0)
        # 210 kan använda en verifierad PR-head före squash som mål för en ny återställningscommit.
        self.release(3, self.commits[3])
        self.assertEqual(self.kor(mal=fristaende)[0], 0)

    def test_frammande_repo_och_saknad_observation(self):
        (self.dirs[1] / 'after.json').unlink()
        self.assertEqual(self.kor()[1]['code'], 'invalid_after_observation')
        self.git('remote', 'set-url', 'origin', 'https://github.com/example/annat.git')
        self.assertEqual(self.kor()[1]['code'], 'wrong_repository')
