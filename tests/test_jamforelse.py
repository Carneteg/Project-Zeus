"""Jämförelsebygget får inte lämna spår i projektet, kön eller minnet (#1243, steg 4)."""
import hashlib
import inspect
import json
import os
from pathlib import Path
import socket
import subprocess
import tempfile
import unittest
from unittest import mock

from cloud import projektbygge as pb
from cloud.test_projektbygge import FakeVaxel, order as byggorder, tool
from scripts.larprov import jamforelse

LARDOM = '- Granskaren: Sakfel: priset visas i öre, inte i kronor.\n- CI är röd: testet för datum saknas.'
TAK = {'sek': 5, 'min': 10, 'steg': 10}


def regel(plats, monster):
    return {'id': 1, 'namn': 'spärr', 'monster': monster, 'plats': plats, 'utfall': 'blockera'}


def order(**kw):
    return byggorder(**{'mal': 'Visa priset på sidan.\n\nLärdomar från projektet:\n' + LARDOM, **kw})


def bygge(o, *fler):
    return [[tool('write_file', 1, sokvag='index.html', innehall='<h1>Pris</h1>'),
             tool('write_file', 2, sokvag=pb.journal_path(o),
                  innehall=f"# Byggjournal\n\n{pb.journal_rubrik(o)} Pris\nByggt: index.html.\n")], *fler,
            [tool('klar', 9, sammanfattning='klart')]]


def avtryck(rot):
    """Varje fil i mappen, även i .git: innehåll, rättigheter och ändringstid."""
    return {str(p.relative_to(rot)): (p.lstat().st_mode, p.lstat().st_mtime_ns,
                                      hashlib.sha256(p.read_bytes()).hexdigest() if p.is_file() else None)
            for p in sorted(rot.rglob('*'))}


class Jamforelsen(unittest.TestCase):
    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.repo, self.tmp = Path(t.name) / 'repo', Path(t.name) / 'tmp'
        self.repo.mkdir(), self.tmp.mkdir()
        (self.repo / 'index.html').write_text('<h1>Gammal</h1>')
        (self.repo / 'README.md').write_text('Projektet')
        for a in (['init', '-q', '-b', 'main'], ['remote', 'add', 'origin', 'https://github.com/zeus-projekt/polymorphic.git'],
                  ['add', '-A'], ['-c', 'user.name=x', '-c', 'user.email=x@example.invalid', 'commit', '-qm', 'bas']):
            subprocess.run(['git', '-C', str(self.repo), *a], check=True)

    def kor(self, svar, o=None, klient=None, **kw):
        """Kör jämförelsen med nätet avstängt. All egen skrivning hamnar i self.tmp."""
        self.v = klient or FakeVaxel(svar)
        nej = mock.Mock(side_effect=AssertionError('jämförelsen öppnade en anslutning'))
        with mock.patch.object(tempfile, 'tempdir', str(self.tmp)), mock.patch.object(socket.socket, 'connect', nej):
            return jamforelse.jamforelsebygg(o or order(), LARDOM, self.repo, self.v, **{'sandbox': None, 'tak': TAK, 'skyddsregler': [], **kw})

    def test_inga_spar_efter_ett_lyckat_bygge(self):
        fore, o = avtryck(self.repo), order()
        kopia = json.dumps(o, sort_keys=True)
        hemligt = {'SUPABASE_SERVICE_ROLE_KEY': 'hemlig-nyckel-1', 'ZEUS_APP_PRIVATE_KEY': 'hemlig-nyckel-2'}
        with mock.patch.dict(os.environ, hemligt):
            r = self.kor(bygge(o), o)
        self.assertTrue(r['klar'], r)
        self.assertEqual(r['filer']['index.html'], '<h1>Pris</h1>')
        self.assertEqual(avtryck(self.repo), fore)              # projektet: filer, grenar och fjärrepo
        self.assertEqual(json.dumps(o, sort_keys=True), kopia)  # ordern som den vanliga kedjan använder
        self.assertEqual(list(self.tmp.iterdir()), [])          # kopian är borta
        self.assertNotIn('hemlig-nyckel', repr(self.v.anrop) + repr(r))

    def test_inga_spar_nar_bygget_faller(self):
        fore = avtryck(self.repo)
        trasig = mock.Mock(total_sek=0.0, task_id=None, create=mock.Mock(side_effect=pb.ByggFel('växeln svarade inte')))
        with self.assertRaisesRegex(pb.ByggFel, 'växeln svarade inte'):
            self.kor(None, klient=trasig)
        self.assertEqual((avtryck(self.repo), list(self.tmp.iterdir())), (fore, []))

    def test_kopian_har_inget_fjarrepo_och_ingen_git_mapp(self):
        sett = {}

        def sandbox(mapp, kommando, **kw):
            sett['git'] = (Path(mapp) / '.git').exists()
            sett['remote'] = subprocess.run(['git', '--git-dir', str(Path(mapp).parent / 'git'), 'remote'],
                                            capture_output=True, text=True, check=True).stdout
            return 0, 'ok'
        r = self.kor(bygge(order(), [tool('run', 5, kommando='npm test')]), sandbox=sandbox)
        self.assertEqual((r['klar'], sett), (True, {'git': False, 'remote': ''}))

    def test_granssnittet_har_ingen_vag_till_databas_eller_github(self):
        namn = set(inspect.signature(jamforelse.jamforelsebygg).parameters)
        self.assertEqual(namn, {'order', 'lardom', 'underlag', 'klient', 'tak', 'skyddsregler', 'tidigare', 'provkontroll',
                                'sandbox'})

    def test_en_symlankad_orderfil_foljs_inte(self):
        ute = self.repo.parent / 'ute.txt'
        ute.write_text('orörd')
        for mal in (ute, self.repo / 'README.md'):
            with self.subTest(mal.name):
                (self.repo / 'ORDER.md').symlink_to(mal)
                fore = avtryck(self.repo.parent)
                self.assertTrue(self.kor(bygge(order()))['klar'])
                efter = avtryck(self.repo.parent)
                del fore['tmp'], efter['tmp']
                self.assertEqual(efter, fore)
                (self.repo / 'ORDER.md').unlink()

    def test_betallanken_ar_pahittad_och_redovisas(self):
        r = self.kor(bygge(order(), [tool('betallank', 5, namn='Pro', pris_sek=19)]))
        self.assertEqual((r['klar'], r['betallank']), (True, 1))
        self.assertIn('test_0000', repr(self.v.anrop[2]['messages']))

    def test_roda_prov_redovisas(self):
        klar = [tool('klar', 9, sammanfattning='klart')]
        r = self.kor(bygge(order(), klar, klar, klar), provkontroll=lambda m: 'rött: priset saknas', tak={**TAK, 'min': 30})
        self.assertEqual((r['klar'], r['prov_rott'], r['prov_nekad']), (True, 'rött: priset saknas', pb.PROV_NEKAD))

    def test_npm_test_ar_reservprov(self):
        (self.repo / 'package.json').write_text('{"scripts": {"test": "node --test"}}')
        sandbox = mock.Mock(return_value=(0, 'ok'))
        self.assertTrue(self.kor(bygge(order()), sandbox=sandbox)['klar'])
        self.assertEqual(sandbox.call_args.args[1], ['sh', '-c', 'npm test'])

    def test_skyddsreglerna_galler_ordern_kommandon_och_leveransen(self):
        with self.assertRaisesRegex(pb.ByggFel, 'blockerade ordern'):
            self.kor(bygge(order()), skyddsregler=[regel(['input'], 'Visa priset')])
        self.assertEqual(self.v.anrop, [])
        r = self.kor(bygge(order()), skyddsregler=[regel(['output'], '<h1>Pris')])
        self.assertEqual((r['klar'], r['orsak']), (False, 'Skyddsregeln spärr blockerade leveransen'))
        sandbox = mock.Mock(return_value=(0, 'ok'))
        self.kor(bygge(order(), [tool('run', 5, kommando='curl x')]), sandbox=sandbox, skyddsregler=[regel(['verktyg'], 'curl')])
        sandbox.assert_not_called()

    def test_taket_galler(self):
        r = self.kor(bygge(order()), tak={'sek': 0.05, 'min': 10, 'steg': 10})
        self.assertFalse(r['klar'])
        self.assertIn('Stoppad vid kostnadstak', r['orsak'])

    def test_tidigare_forsok_foljer_med_men_inte_lardomen(self):
        self.kor(bygge(order()), tidigare='Byggtiden tog slut.')
        self.assertIn('Byggtiden tog slut.', repr(self.v.anrop[0]['messages']))
        with self.assertRaisesRegex(pb.ByggFel, 'annat ställe'):
            self.kor(bygge(order()), tidigare='Förra gången: ' + LARDOM)

    def test_klient_for_ett_riktigt_uppdrag_nekas(self):
        k = pb.Vaxel('https://x.invalid', 'k', workspace='projekt', task_id='t', klass='koda-liten', prompt_version='p')
        for k.utan_uppdrag in (False, True):
            with self.subTest(k.utan_uppdrag), self.assertRaisesRegex(pb.ByggFel, 'riktigt uppdrag'):
                self.kor(None, klient=k)

    def test_bara_lardomen_skiljer(self):
        o = order(brief={'produkt': 'Prissida'}, kravprov_md='## Krav\n- priset syns')
        self.kor(bygge(o), o)
        utan = self.v.anrop[0]
        med = FakeVaxel(bygge(o))
        with tempfile.TemporaryDirectory() as t:
            ws = pb.Arbetskatalog(t, [*o['sokvagar'], pb.journal_path(o)])
            pb.bygg(o, med, ws, sandbox=None, tak=TAK, brief=o['brief'], journal=pb.journal_path(o),
                    betallank=lambda a: '')     # som run_order i projektvägen
        med = med.anrop[0]
        a, b = (json.dumps(x, ensure_ascii=False, sort_keys=True) for x in (med, utan))
        l, n = (json.dumps(x, ensure_ascii=False)[1:-1] for x in (LARDOM, jamforelse.kor.neutral(len(LARDOM))))
        self.assertEqual(a.count(l), 1)
        self.assertEqual(a.replace(l, n), b)
        self.assertNotIn('Sakfel', b)

    def test_lardomen_maste_sta_exakt_en_gang(self):
        for o in (order(mal='Ingen lärdom här.'), order(mal=LARDOM + '\n' + LARDOM),
                  order(klart_nar=['CI är röd: testet för datum saknas.', LARDOM.split('\n')[0]])):
            with self.subTest(o['mal'][:20]), self.assertRaises(pb.ByggFel):
                self.kor(bygge(o), o)
        with self.assertRaises(pb.ByggFel):
            jamforelse.utan_lardom(order(), ' ')

    def test_samma_dom_som_vanliga_kedjan(self):
        def skriv_utanfor(mapp, kommando, **kw):
            (Path(mapp) / 'README.md').write_text('ändrad')
            return 0, 'ok'
        r = self.kor(bygge(order(), [tool('run', 5, kommando='x')]), sandbox=skriv_utanfor)
        self.assertEqual((r['klar'], r['filer']), (False, {}))
        self.assertIn('README.md: utanför orderns sökvägar', r['orsak'])
        self.assertGreater(r['kostnad_sek'], 0)
        bara_journal = bygge(order())
        del bara_journal[0][0]
        self.assertEqual(self.kor(bara_journal)['orsak'], 'byggaren ändrade inga filer')

    def test_en_fil_som_inte_ar_utf8_ger_ett_svar(self):
        def skriv(mapp, kommando, **kw):
            (Path(mapp) / 'src').mkdir(exist_ok=True)
            (Path(mapp) / 'src/a.js').write_bytes('// pris på öl\n'.encode('latin-1'))
            return 0, 'ok'
        r = self.kor(bygge(order(), [tool('run', 5, kommando='x')]), sandbox=skriv)
        self.assertFalse(r['klar'])
        self.assertGreater(r['kostnad_sek'], 0)

    def test_forsta_orsaken_star_kvar(self):
        def skriv_utanfor(mapp, kommando, **kw):
            (Path(mapp) / 'README.md').write_text('ändrad')
            return 0, 'ok'
        r = self.kor([[tool('run', 5, kommando='x')]] + bygge(order()), sandbox=skriv_utanfor, tak={**TAK, 'sek': 0.05})
        self.assertIn('Stoppad vid kostnadstak', r['orsak'])

    def test_en_kort_rad_i_lardomen_stoppar_inte(self):
        lardom = LARDOM + '\n}'
        o = order(mal='Visa priset.\n' + lardom, klart_nar=['svaret är {"pris": 1}'])
        self.assertNotIn('Sakfel', jamforelse.utan_lardom(o, lardom)['mal'])

    def test_provkontrollen_far_kopian(self):
        mappar = []
        r = self.kor(bygge(order()), provkontroll=lambda m: mappar.append(Path(m)))
        self.assertTrue(r['klar'])
        self.assertEqual(mappar[0].parents[1], self.tmp)


if __name__ == '__main__':
    unittest.main()
