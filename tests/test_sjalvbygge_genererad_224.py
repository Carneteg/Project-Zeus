"""224: självbygget bygger om Kommandobryggans genererade sida och tar med den i PR:en.

sites-admin/v3/index.html genereras av node sites-admin/build.mjs ur sites-admin/v3/src/**. Förut körde självbygget
bara build.mjs --check, så en del som ändrade src/ utan att byggaren själv byggde om sidan föll på provet. Nu:
  - prov() kör node sites-admin/build.mjs före --check när en ändring rör sites-admin/ (aldrig annars);
  - projektpr.run_order tar med filen som provet byggde om i commit, prövad mot orderns sökvägar och spärren.
Utan nät och nycklar: samma lokala bare-repo och attrapper som cloud/test_sjalvbygge.py.
"""
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))
from cloud import projektbygge as pb  # noqa: E402
from cloud import sjalvbygge as sb  # noqa: E402
from cloud import test_sjalvbygge as ts  # noqa: E402
from cloud.test_projektbygge import tool  # noqa: E402
from cloud.test_projektpr import FakeGitHub  # noqa: E402

SIDA = 'sites-admin/v3/index.html'
KALLA = 'sites-admin/v3/src/js/a.js'


class ProvetByggerOm(unittest.TestCase):
    def kor(self, paths):
        kor = []

        def sandbox(wt, cmd, **kw):
            kor.append(cmd)
            return 0, 'ok'
        with tempfile.TemporaryDirectory() as tmp:
            sb.prov(tmp, paths, sandbox=sandbox)
        return kor

    def test_sidan_byggs_om_fore_check_nar_sites_admin_andras(self):
        kor = self.kor([KALLA])
        self.assertIn(list(sb.PROV_BYGG), kor)
        self.assertLess(kor.index(list(sb.PROV_BYGG)), kor.index(list(sb.PROV_SIDA)))
        self.assertEqual(sb.PROV_BYGG, ('node', 'sites-admin/build.mjs'))

    def test_ingen_ombyggnad_utan_andring_i_sites_admin(self):
        self.assertEqual(self.kor(['cloud/x.py']), [list(sb.PROV_MOLN)])

    def test_misslyckad_ombyggnad_stoppar(self):
        def sandbox(wt, cmd, **kw):
            return (1, 'fel i src') if list(cmd) == list(sb.PROV_BYGG) else (0, 'ok')
        with tempfile.TemporaryDirectory() as tmp, self.assertRaises(pb.ByggFel):
            sb.prov(tmp, [KALLA], sandbox=sandbox)


class OmbyggdSidaFoljerMed(unittest.TestCase):
    """Hela flödet med självbyggets riktiga prov(); sandlådan står för build.mjs och skriver den genererade sidan."""

    setUp = ts.Flodet.setUp
    tearDown = ts.Flodet.tearDown
    run_git = ts.Flodet.run_git
    token = ts.Flodet.token
    vakt = ts.Flodet.vakt
    kor = ts.Flodet.kor
    branch_files = ts.Flodet.branch_files

    @staticmethod
    def sidprov(wt, paths):
        def sandbox(root, cmd, **kw):
            if list(cmd) == list(sb.PROV_BYGG):
                p = Path(root) / SIDA
                p.parent.mkdir(parents=True, exist_ok=True)
                p.write_text('<!doctype html><p>byggd ur src</p>\n')
            return 0, 'ok'
        return sb.prov(wt, paths, sandbox=sandbox)

    def svar(self):
        return [[tool('write_file', 1, sokvag=KALLA, innehall='export const a = 1;\n')],
                [ts.journal_anrop(2), tool('klar', 12, sammanfattning='Vy A finns.')]]

    def test_ombyggd_sida_kommer_med_i_pr(self):
        o = ts.order(sokvagar=[KALLA, SIDA])
        res, _ = self.kor(self.svar(), FakeGitHub(), prov=self.sidprov, o=o)
        self.assertTrue(res['ok'])
        filer = self.branch_files()
        self.assertIn(SIDA, filer)
        self.assertIn(KALLA, filer)
        # Spärren prövade ändringarna före provet, igen med den ombyggda sidan och den slutliga diffen.
        self.assertEqual(len(self.vakter), 3)
        self.assertIn(SIDA, self.vakter[1])

    def test_ombyggd_sida_utanfor_orderns_sokvagar_pushas_inte(self):
        o = ts.order(sokvagar=[KALLA])
        with self.assertRaises(pb.ByggFel) as cm:
            self.kor(self.svar(), FakeGitHub(), prov=self.sidprov, o=o)
        self.assertIn(SIDA, str(cm.exception))
        self.assertFalse(subprocess.run(['git', '--git-dir', str(self.bare), 'branch', '--list', 'zeus/*'],
                                        capture_output=True, text=True).stdout.strip())


if __name__ == '__main__':
    unittest.main()
