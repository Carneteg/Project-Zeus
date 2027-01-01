"""Mätningen av provkörningen mot avgjorda ordrar (scripts/provkor_historik.py), med ett påhittat projekt."""
from pathlib import Path
import subprocess
import tempfile
import unittest

from scripts import provkor_historik as ph

ORDER = {'slug': 'prov', 'plan': 'abcd-1', 'titel': 'Del', 'mal': 'Ett mål som är långt nog.', 'sok': ['app.js'],
         'klart': ['Sidan byggs'], 'forsok': 0}


def order(nr, status, skapad, **mer):
    return ORDER | {'del': nr, 'status': status, 'skapad': skapad, 'uppd': skapad} | mer


class Historik(unittest.TestCase):
    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.repo = Path(t.name) / 'prov'
        git = ['git', '-C', str(self.repo), '-c', 'user.name=p', '-c', 'user.email=p@example.invalid']
        subprocess.run(['git', 'init', '-q', '-b', 'main', str(self.repo)], check=True)
        (self.repo / 'app.js').write_text('1')
        subprocess.run([*git, 'add', '.'], check=True)
        subprocess.run([*git, 'commit', '-qm', 'x'], check=True,
                       env={'PATH': '/usr/bin:/bin', 'GIT_COMMITTER_DATE': '2026-12-01T00:00:00Z'})
        subprocess.run([*git, 'update-ref', 'refs/remotes/origin/HEAD', 'HEAD'], check=True)
        delar = [{'nr': n, 'titel': 'Planens text', 'mal': 'Visa postadress på sidan.', 'klart_nar': ['x'],
                  'sokvagar': ['app.js'], 'uppskattad_sek': 1} for n in (1, 2)]
        self.underlag = {'plan': {'id': 'abcd-1', 'version': 1, 'status': 'klar', 'delar': delar},
                         'projekt': {'slug': 'prov'}, 'krav': [], 'db': []}

    def prova(self, o, ordrar=()):
        return ph.prova((self.underlag, o, list(ordrar) or [o], self.repo))

    def test_orderns_text_galler_och_inte_planens(self):
        self.assertEqual(self.prova(order(1, 'godkand', '2026-12-10'))['stopp'], [])
        rad = self.prova(order(1, 'stoppad', '2026-12-10', mal='Visa postadress på sidan.'))
        self.assertEqual(len(rad['stopp']), 1)

    def test_klara_delar_raknas_nar_ordern_skapades(self):
        ordrar = [order(1, 'godkand', '2026-12-05'), order(2, 'godkand', '2026-12-10', uppd='2026-12-11')]
        self.assertEqual(ph.underlag_da(self.underlag, ordrar[1], ordrar)[1], [1])
        self.assertEqual(ph.underlag_da(self.underlag, ordrar[0] | {'skapad': '2026-12-04'}, ordrar)[1], [])

    def test_order_fore_repot_mats_inte(self):
        tidig = self.prova(order(1, 'stoppad', '2026-11-01'))
        self.assertIsNone(tidig['stopp'])
        svar = ph.summera([tidig, {'order': 'a', 'status': 'godkand', 'stopp': ['x']},
                           {'order': 'b', 'status': 'underkand', 'stopp': ['x']},
                           {'order': 'c', 'status': 'underkand', 'stopp': []}])
        self.assertEqual((svar['matta'], svar['utan_repo'], svar['falska_stopp'], svar['fangade'], svar['misslyckade']),
                         (3, 1, ['a'], ['b'], 2))


if __name__ == '__main__':
    unittest.main()
