"""Z019: bevis per orderrad. Fel version, rött prov och saknat bevis får aldrig ge en markör."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
from unittest import mock

from cloud import kravbevis as kb
from cloud import projektpr as pp
from cloud import test_projektpr as tp

PROV = 'tests/a.test.js'


def tap(tester=(('ok', 'summan stämmer'),), fail=0, skip=0, todo=0, cancelled=0):
    return ('TAP version 13\n' + ''.join(f'{s} {i} - {n}\n' for i, (s, n) in enumerate(tester, 1))
            + f'1..{len(tester)}\n# tests {len(tester)}\n# suites 0\n# pass {sum(s == "ok" for s, _ in tester)}\n'
            f'# fail {fail}\n# cancelled {cancelled}\n# skipped {skip}\n# todo {todo}\n# duration_ms 1\n')


def svar(rad=1, visat=True, prov=PROV):
    return {'rad': rad, 'visat': visat, 'prov': prov}


class Tolkningen(unittest.TestCase):
    ORDER = {'klart_nar': ['ett', 'två', 'tre']}

    def tolka(self, *s, andrade=(PROV,)):
        return kb.tolka(list(s), self.ORDER, set(andrade))

    def test_bara_visade_rader_med_provfil_i_andringen(self):
        self.assertEqual(self.tolka(svar(), svar(2, visat=False), svar(3, prov='')), {1: PROV})
        self.assertEqual(self.tolka(svar(prov='tests/gammal.test.js')), {})

    def test_fel_form_ger_inget_bevis(self):
        for s in (svar(0), svar(4), svar(True), svar('1'), svar(visat='true'), svar(visat=1), svar(prov=None), 'x', None):
            self.assertEqual(self.tolka(s), {}, s)
        for s in (None, {}, 'x', 7):
            self.assertEqual(kb.tolka(s, self.ORDER, {PROV}), {})
        self.assertEqual(kb.tolka([svar()], {'klart_nar': None}, {PROV}), {})

    def test_bara_vanliga_provfiler(self):
        for p in ('index.html', 'package.json', '../a.test.js', '/a.test.js', '-e.test.js', 'a b.test.js', 'tests/a.test.js\n'):
            self.assertEqual(self.tolka(svar(prov=p), andrade=(p,)), {}, p)

    def test_dubbla_svar_om_samma_rad_raknas_inte(self):
        self.assertEqual(self.tolka(svar(), svar(), svar()), {})


class Utskriften(unittest.TestCase):
    def test_bara_helt_gront_raknas(self):
        self.assertTrue(kb.gron(PROV, 0, tap()))
        for namn, kod, ut in (('kod', 1, tap()), ('rött', 0, tap([('not ok', 'a')], fail=1)),
                              ('rött dolt i summeringen', 0, tap([('ok', 'a'), ('not ok', 'b')])),
                              ('överhoppat', 0, tap(skip=1)), ('todo', 0, tap(todo=1)), ('avbrutet', 0, tap(cancelled=1)),
                              ('utan test', 0, tap([])), ('filen själv', 0, tap([('ok', PROV)])),
                              ('två summeringar', 0, tap() + tap()), ('tomt', 0, ''), ('inget', 0, None)):
            with self.subTest(namn):
                self.assertFalse(kb.gron(PROV, kod, ut))


class Korningen(unittest.TestCase):
    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.wt = Path(t.name) / 'wt'
        (self.wt / 'tests').mkdir(parents=True)
        (self.wt / PROV).write_text('x')
        self.kommandon = []

    def lada(self, root, cmd, timeout, **k):
        self.kommandon.append(cmd)
        return 0, tap()

    def test_gront_prov_kors_en_gang_for_flera_rader(self):
        self.assertEqual(kb.prova(self.wt, {1: PROV, 3: PROV}, self.lada, lambda: True), {1: PROV, 3: PROV})
        self.assertEqual(self.kommandon, [['node', '--test', '--test-reporter=tap', PROV]])

    def test_andrad_arbetskatalog_ger_inget_bevis(self):
        self.assertEqual(kb.prova(self.wt, {1: PROV}, self.lada, lambda: False), {})
        self.assertEqual(self.kommandon, [])
        lage = iter([True, False])  # provet ändrade en fil
        self.assertEqual(kb.prova(self.wt, {1: PROV}, self.lada, lambda: next(lage)), {})

    def test_lank_eller_saknad_fil_kors_inte(self):
        utanfor = self.wt.parent / 'annan.test.js'
        utanfor.write_text('x')
        os.symlink(utanfor, self.wt / 'tests/l.test.js')
        os.symlink(self.wt / 'tests', self.wt / 'katalog')
        pekat = {1: 'tests/l.test.js', 2: 'tests/saknas.test.js', 3: 'katalog/a.test.js', 4: 'tests'}
        self.assertEqual(kb.prova(self.wt, pekat, self.lada, lambda: True), {})
        self.assertEqual(self.kommandon, [])

    def test_tiden_tar_slut(self):
        (self.wt / 'tests/b.test.js').write_text('x')
        tid, grans = iter([30, 0]), []

        def lada(root, cmd, timeout):
            grans.append(timeout)
            return 0, tap()
        ut = kb.prova(self.wt, {1: PROV, 2: 'tests/b.test.js'}, lada, lambda: True, lambda: next(tid))
        self.assertEqual((ut, grans), ({1: PROV}, [30]))

    def test_hogst_atta_filer(self):
        for i in range(10):
            (self.wt / f'tests/p{i}.test.js').write_text('x')
        ut = kb.prova(self.wt, {i + 1: f'tests/p{i}.test.js' for i in range(10)}, self.lada, lambda: True)
        self.assertEqual((len(ut), len(self.kommandon)), (kb.MAX_FILER, kb.MAX_FILER))

    @unittest.skipUnless(shutil.which('node'), 'node saknas')
    def test_mot_riktiga_node(self):
        def lada(root, cmd, timeout, **k):
            r = subprocess.run(cmd, cwd=root, capture_output=True, text=True, timeout=timeout,
                               env={'PATH': os.environ['PATH']})
            return r.returncode, r.stdout + r.stderr
        huvud = "const {test}=require('node:test');const a=require('node:assert');"
        for namn, kod, vantat in (('grönt', huvud + "test('a',()=>a.equal(1,1))", True),
                                  ('rött', huvud + "test('a',()=>a.equal(1,2))", False),
                                  ('överhoppat', huvud + "test.skip('a',()=>{})", False),
                                  ('utan test', 'console.log("ok 1 - a")', False),
                                  ('avslutar', huvud + "test('a',()=>process.exit(0))", False),
                                  ('syntaxfel', 'const', False)):
            with self.subTest(namn):
                (self.wt / PROV).write_text(kod)
                self.assertEqual(kb.prova(self.wt, {1: PROV}, lada, lambda: True), {1: PROV} if vantat else {})


class Versionen(unittest.TestCase):
    def jamfor(self, *svar):
        class GH:
            def call(self, method, path):
                return s.pop(0)
        s = list(svar)
        return kb.samma_innehall(GH(), 'a' * 40, 'b' * 40)

    def test_bara_samma_trad_raknas(self):
        def v(t, status=200):
            return status, {'tree': {'sha': t}}
        self.assertTrue(self.jamfor(v('1' * 40), v('1' * 40)))
        for par in ((v('1' * 40), v('2' * 40)), (v('1' * 40, 404), v('1' * 40, 404)), (v(None), v(None)),
                    (v('1'), v('1')), ((200, None), (200, None)), ((200, {'tree': 'x'}), (200, {'tree': 'x'}))):
            self.assertFalse(self.jamfor(*par), par)


class Kopian(unittest.TestCase):
    """bevisa() mot ett riktigt git-repo."""

    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.wt, self.gitdir = Path(t.name) / 'w', Path(t.name) / 'git'
        (self.wt / 'tests').mkdir(parents=True)
        (self.wt / PROV).write_text('x')
        (self.wt / '.gitignore').write_text('node_modules/\ntests/hemlig.json\n')
        self.git(self.wt, 'init', '-q', '-b', 'main')
        self.incheckat()
        self.anrop = []

    def git(self, rot, *a):
        return pp.git(self.gitdir, rot, *a)

    def incheckat(self):
        self.git(self.wt, 'add', '-A')
        self.git(self.wt, '-c', 'user.name=t', '-c', 'user.email=t@t', 'commit', '-q', '-m', 'x')
        self.head = self.git(self.wt, 'rev-parse', 'HEAD').strip()

    def bevisa(self, gor=lambda rot, cmd: None, kod=0, **kw):
        def lada(rot, cmd, *, timeout, network=False):
            self.anrop.append((cmd[0], network))
            self.assertNotEqual(Path(rot), self.wt)
            gor(Path(rot), cmd)
            return (kod if cmd[0] == 'npm' else 0), tap()
        return kb.bevisa({1: PROV}, self.head, self.git, lada, ('npm', 'ci'), **kw)

    def test_gront_i_kopian(self):
        self.assertEqual(self.bevisa(), {1: PROV})
        self.assertEqual(self.anrop, [('node', False)])

    def test_byggytans_ovriga_filer_finns_inte_i_kopian(self):
        (self.wt / 'tests/hemlig.json').write_text('7')
        sag = []
        self.bevisa(lambda rot, cmd: sag.append((rot / 'tests/hemlig.json').exists()))
        self.assertEqual(sag, [False])

    def test_provet_som_skriver_far_inget_bevis_och_ror_inte_byggytan(self):
        for fil in ('tests/ut.json', 'tests/hemlig.json', PROV):  # ny, ignorerad och ändrad
            with self.subTest(fil):
                self.assertEqual(self.bevisa(lambda rot, cmd: (rot / fil).write_text('ändrat')), {})
                self.assertEqual((self.wt / PROV).read_text(), 'x')
                self.assertEqual(self.git(self.wt, 'status', '--porcelain', '--ignored').strip(), '')

    def test_lasfilen_installeras_och_bara_node_modules_far_tillkomma(self):
        (self.wt / 'package-lock.json').write_text('{}')
        self.incheckat()

        def npm(rot, cmd):
            if cmd[0] == 'npm':
                (rot / 'node_modules').mkdir()
                (rot / 'node_modules/a').write_text('x')
        self.assertEqual(self.bevisa(npm), {1: PROV})
        self.assertEqual(self.anrop, [('npm', True), ('node', False)])
        self.assertEqual(self.bevisa(npm, kod=1), {})

    def test_utan_tid_kors_inget(self):
        self.assertEqual(self.bevisa(tid_s=0), {})
        self.assertEqual(self.anrop, [])


class Markorerna(unittest.TestCase):
    def test_sidan_kan_aldrig_skriva_ett_bevis(self):
        sidans = {'zeus-bevis-k1': 'visat', 'ZEUS-BEVIS-K2': 'visat', ' zeus-bevis-k3 ': 'x', 'zeus-bevis-': 'x', 'matvarde': '7'}
        self.assertEqual(kb.markorer(sidans, {}), {'matvarde': '7'})
        self.assertEqual(set(kb.markorer(sidans, {2: PROV})), {'matvarde', 'zeus-bevis-k2'})

    def test_hogst_tjugo_och_sidans_forst(self):
        ut = kb.markorer({f's{i}': 'x' for i in range(18)}, {n: PROV for n in range(1, 6)})
        self.assertEqual(len(ut), 20)
        self.assertEqual([k for k in ut if k.startswith('zeus-')], ['zeus-bevis-k1', 'zeus-bevis-k2'])

    def test_beviset_ar_aldrig_ett_varde_pa_sidan(self):
        """400 räknar en markör med siffra som "sidan visar ett värde"; filnamnet väljs av byggaren."""
        v = kb.markorer(None, {1: 'tests/del2.test.js'})['zeus-bevis-k1']
        self.assertNotRegex(v, r'[0-9]')
        self.assertLessEqual(len(v), 80)  # 400 kortar där
        self.assertEqual(kb.markorer('x', None), {})


class GitHubMedTrad(tp.FakeGitHub):
    def __init__(self, mergat='1' * 40, **kw):
        super().__init__(**kw)
        self.mergat = mergat

    def __call__(self, method, path, headers, body, maximum):
        if method == 'GET' and '/git/commits/' in path:
            if self.mergat is None:
                raise OSError('nätet')
            sha = self.mergat if path.endswith('f' * 40) else '1' * 40
            return 200, json.dumps({'tree': {'sha': sha}}).encode()
        return super().__call__(method, path, headers, body, maximum)


class Kedjan(tp.Flodet):
    """Hela vägen: granskarens svar, provet på den granskade versionen, mergen och det publiceringen får."""
    BYGG = [[tp.tool('write_file', 1, sokvag='index.html', innehall='<h1>Hej</h1>'),
             tp.tool('write_file', 3, sokvag=PROV, innehall='// prov')],
            [tp.journal_anrop(2), tp.tool('klar', 12, sammanfattning='Sidan finns.')]]

    def kedja(self, krav_bevis=(svar(),), *, gh=None, utskrift=(0, None), lage=None, riktig=False, provning=None, **utl):
        fick = {}

        def lada(root, cmd, **k):
            if cmd[:2] != ['node', '--test'] or cmd[-1] != PROV:
                return 0, 'ok'
            if lage:
                lage(Path(root))
            kod, ut = utskrift
            if isinstance(kod, Exception):
                raise kod
            return kod, tap() if ut is None else ut
        self.gh, self.db = gh or GitHubMedTrad(), tp.KvittoDb400(besok_efter=1) if riktig else tp.FakeDb()

        def publicering(order, db, gh, sha, *, sleep):
            fick['bevis'] = order.get('_kravbevis') or None
            return {'klar': True, 'text': 'klar'}

        u = tp.utlatande(**utl)
        if krav_bevis is not None:
            u[0]['input']['krav_bevis'] = list(krav_bevis) if isinstance(krav_bevis, tuple) else krav_bevis
        self.granskare = tp.FakeGranskare([u], 'anthropic/x')
        fabrik = {'koda-liten': tp.FakeVaxel(self.BYGG), 'granska': self.granskare}
        o = tp.order(sokvagar=['index.html', 'tests/'], klart_nar=['rubriken syns', 'inget annat ändras'])
        self.res = pp.run_order(o, db=self.db, tokens=self.token, vaxel_factory=lambda klass, pv: fabrik[klass],
                                workroot=self.work / 'r', run_id=123, request=self.gh, sandbox=lada,
                                run=self.run_git, sleep=lambda s: None, granskarfamiljer=self.FAMILJER,
                                granskning_typad=True, **({'provning': provning} if provning else {}),
                                publicering=pp.registrera_publicering if riktig else publicering)
        return fick.get('bevis')

    def test_gront_prov_pa_samma_version_ger_bevis(self):
        self.assertEqual(self.kedja(), {1: PROV})
        self.assertTrue(self.res['ok'], self.res)
        fraga = self.granskare.anrop[0]
        self.assertIn('1. rubriken syns\n2. inget annat ändras', fraga['messages'][0]['content'])
        self.assertIn('krav_bevis', fraga['tools'][0]['input_schema']['properties'])
        self.assertNotIn('krav_bevis', fraga['tools'][0]['input_schema']['required'])
        self.assertNotIn('krav_bevis', pp.GRANSKA_TOOL_TYPAD['input_schema']['properties'])  # mallen är orörd

    def test_utan_bevis_gar_delen_igenom_som_forut(self):
        def skriv(wt):
            (wt / 'index.html').write_text('ändrad av provet')
        for namn, kw in (('saknat svar', {'krav_bevis': None}), ('fel form', {'krav_bevis': 'skräp'}),
                         ('inte visat', {'krav_bevis': (svar(visat=False),)}), ('rött prov', {'utskrift': (1, None)}),
                         ('provet kraschar', {'utskrift': (RuntimeError('docker'), None)}),
                         ('provet ändrar koden', {'lage': skriv}),
                         ('annan version mergad', {'gh': GitHubMedTrad(mergat='2' * 40)}),
                         ('versionen kan inte läsas', {'gh': GitHubMedTrad(mergat=None)})):
            with self.subTest(namn):
                self.tearDown()
                self.setUp()
                self.assertIsNone(self.kedja(**kw))
                self.assertTrue(self.res['ok'], self.res)

    def test_samma_utfall_med_och_utan_bevis_genom_riktig_publicering(self):
        """K1, mergen och databasens anrop är desamma, också när provet skriver filer."""
        def skriv(wt):
            (wt / 'tests/ut.json').write_text('1')
        utfall = []
        for kw in ({'krav_bevis': None}, {}, {'lage': skriv}):
            self.tearDown()
            self.setUp()
            gh = GitHubMedTrad()
            gh.sha_statuses[tp.MERGE_SHA] = [tp.vercel('success')]
            std = {**pp.registrera_publicering.__kwdefaults__, 'prov': tp.fakta_prov()}
            with mock.patch.object(pp.registrera_publicering, '__kwdefaults__', std), \
                    mock.patch.object(pp, 'k1_krav', lambda *a: {}), \
                    mock.patch.object(pp.k1, 'granska', lambda *a, **k: {'godkand': True, 'brister': []}):
                self.kedja(gh=gh, riktig=True, **kw)
            utfall.append((self.res['ok'], len(self.merges(gh)), [n for n, _ in self.db.rpcs]))
        self.assertEqual(utfall[0][:2], (True, 1), self.res)
        self.assertEqual(utfall[1:], [utfall[0]] * 2)

    def test_ingen_tid_kvar_ger_inget_bevis(self):
        klocka = [0]
        p = pp.Provning(None, {'ZEUS_TIMEOUT_MIN': '30'}, now=lambda: klocka[0])
        self.assertEqual(p.bevistid(), (30 - pp.JOBBSTART_MIN - pp.EFTER_PROVET_MIN) * 60)
        klocka[0] = 30 * 60
        self.assertLess(p.bevistid(), 0)
        self.assertEqual(kb.bevisa({1: PROV}, 'x', None, None, (), p.bevistid()), {})

    def test_tiden_lases_efter_github_anropen(self):
        """Långsamma svar från GitHub tar av bevisens tid, aldrig av kvittots."""
        klocka = [0]

        class Trog(GitHubMedTrad):
            def __call__(self, method, path, *a):
                if '/git/commits/' in path:
                    klocka[0] += 30 * 60
                return super().__call__(method, path, *a)
        p = pp.Provning(None, {'ZEUS_TIMEOUT_MIN': '30'}, now=lambda: klocka[0])
        with mock.patch.object(pp, 'provarunderlag', lambda *a, **k: None):
            self.assertEqual(self.kedja(provning=p), {1: PROV})
            self.tearDown()
            self.setUp()
            self.assertIsNone(self.kedja(provning=p, gh=Trog()))
        self.assertTrue(self.res['ok'], self.res)

    def test_underkand_del_ger_inget_bevis(self):
        self.assertIsNone(self.kedja(fynd=[('sakfel', 'index.html: fel rubrik')]))
        self.assertFalse(self.res['ok'])


class Kvittot(tp.Publiceringen400):
    def kvitto(self, bevis):
        gh = tp.FakeGitHub()
        gh.sha_statuses[tp.MERGE_SHA] = [tp.vercel('success')]
        db = tp.KvittoDb400(besok_efter=1)
        bas = tp.fakta_prov()

        def prov(url, krav=None):
            self.order['_kravbevis'] = bevis
            return {**bas(url, krav), 'markorer': {'matvarde': '7', 'zeus-bevis-k2': 'visat av sidan'}}
        self.kor_pub(gh, prov=prov, db=db)
        return self.anrop(db, 'zeus_projekt_innehallsprov_moln_400')[0]['p_fakta']['markorer']

    def test_beviset_nar_kvittot_och_sidans_forfalskning_tas_bort(self):
        self.assertEqual(self.kvitto({1: PROV}),
                         {'matvarde': '7', 'zeus-bevis-k1': kb.VARDE})

    def test_utan_bevis_bara_sidans_egna(self):
        self.assertEqual(self.kvitto(None), {'matvarde': '7'})


# De ärvda testen körs redan i test_projektpr.
for _klass in (Kedjan, Kvittot):
    for _namn in dir(_klass):
        if _namn.startswith('test_') and _namn not in vars(_klass):
            setattr(_klass, _namn, None)


if __name__ == '__main__':
    unittest.main()
