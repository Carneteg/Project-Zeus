"""K1:s filer, spärrar och de viktigaste negativa proven. Inget nät och ingen drift."""
import importlib.util
import json
import re
from datetime import datetime, timezone
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

from cloud.provision import template_files
from scripts import migrationsstatus, namnkontroll, publiceringsgrind as grind

ROT = Path(__file__).resolve().parents[1]
BAS = 'https://zeus-solen.vercel.app'
KRAV = {'namn': 'solen', 'avsandare': 'Testutgivare', 'projektklass': 'prov'}


class Kontrakt(unittest.TestCase):
    def test_reservation_och_aterstallning(self):
        r = json.loads((ROT/'docs/zeus/reservationer/migrationer/466.json').read_text())
        self.assertEqual((r['nummer'], r['gren']), (466, 'codex/k1-projektmall'))
        self.assertIn('466', migrationsstatus.las()['driftordning'])
        self.assertTrue((ROT/'supabase/rollback/466_k1.sql').is_file())

    def test_466_kraver_464_aven_utan_456(self):
        from scripts import zeus_drift_godkand as drift
        sql = (ROT/'supabase/migrations/466_k1.sql').read_text()
        krav = drift.forutsattningar('466', sql, migrationsstatus.las())
        self.assertIn('464', krav)
        self.assertFalse(set(krav) & {'456', '472', '473', '474'})

    def test_g0_installerar_466_efter_kallorna(self):
        filer = subprocess.check_output(
            [sys.executable, "-I", ROT / "tests/db/x7_lage.py", "ordning", ROT], text=True)
        nummer = [Path(fil).name.split("_")[0] for fil in filer.splitlines()]
        self.assertEqual(nummer.count("466"), 1)
        for nr in ("424", "427", "447", "456", "461", "464"):
            self.assertLess(nummer.index(nr), nummer.index("466"), nr)

    def test_466_kors_i_433_kedjan(self):
        kedja = (ROT/'tests/db/selftest.sh').read_text()
        self.assertIn('433:1', kedja.split('SLUTPROV="', 1)[1].split('"', 1)[0].split())
        self.assertIn('if hoppa 433; then :; elif ! sh "$DIR/produktforslag_433.sh" "$DB"', kedja)
        prov = (ROT/'tests/db/produktforslag_433.sh').read_text()
        start = prov.index('PGDATABASE="$DB" sh "$DIR/k1_466.sh"')
        self.assertLess(prov.index('migrations/448_forslagsstopp.sql'), start)
        self.assertLess(start, prov.index("echo '466 OK:"))
        self.assertLess(prov.index("echo '466 OK:"), prov.index('rollback/448_forslagsstopp.sql'))

    def test_tid_enhet_och_referens(self):
        nu = datetime(2026, 12, 14, tzinfo=timezone.utc)
        register = [{'kalla': 'Station', 'licens': 'CC0', 'maxalder_timmar': 24, 'kallangivelse': True}]
        punkt = dict(tid='2026-08-01T10:00:00Z', kalla='Station', enhet='cm', referens='RH 2000',
                     text='Station CC0 2026-08-01 81 cm RH 2000')
        def fel():
            return grind.datafel(punkt['text'], [punkt], register, nu)
        self.assertEqual(fel(), {'datafärskhet'})
        punkt['text'] += ' · inaktuell'
        self.assertEqual(fel(), set())
        del punkt['referens']
        del punkt['enhet']
        self.assertEqual(fel(), {'enhet', 'referens'})
        self.assertIn('datafärskhet', grind.datafel('Dagens badprov 81 cm', [], [], nu))

    def test_namnkontroll(self):
        def prov(svar):
            return namnkontroll.kontroll('Elpriskollen', 'elpriskollen.se', '',
                                         las=lambda _: svar, sok=lambda *_: ['Träff'])
        kvitto = prov('domain: elpriskollen.se')
        self.assertEqual(kvitto['domän'], 'upptagen')
        self.assertEqual(kvitto['krockar'], ['Elpriskollen'])
        self.assertEqual(kvitto['prv'], ['Träff'])
        self.assertEqual(prov('"elpriskollen.se" not found.')['domän'], 'ledig')
        for svar in ('', 'domain: annan.se', 'rate limit'):
            with self.assertRaises(ValueError):
                prov(svar)

    def test_saknad_avsandare(self):
        self.assertIn('data-avsandare></strong>', dict(template_files('solen', avsandare=''))['index.html'])

    def test_fil_som_inte_publiceras(self):
        with tempfile.TemporaryDirectory() as mapp:
            (Path(mapp)/'vercel.json').write_text('{"cleanUrls":true}')
            (Path(mapp)/'.vercelignore').write_text('/*\n!/index.html\n')
            (Path(mapp)/'om.html').write_text('Finns bara lokalt')
            self.assertEqual(grind.byggd(mapp)(BAS+'/om')[0], 0)

    def test_skydd_mot_sokvagar(self):
        with tempfile.TemporaryDirectory() as mapp:
            (Path(mapp)/'lank').symlink_to(ROT/'README.md')
            las = grind.byggd(mapp)
            for stig in ('/lank','/../README.md','/.git/config'):
                self.assertEqual(las(BAS+stig)[0], 0)


@unittest.skipUnless(importlib.util.find_spec('playwright') and shutil.which('chromium'), 'Kräver Chromium och Playwright')
class Webblasare(unittest.TestCase):
    def setUp(self):
        mapp = tempfile.TemporaryDirectory()
        self.addCleanup(mapp.cleanup)
        self.rot = Path(mapp.name)
        for namn, text in template_files('solen', avsandare=KRAV['avsandare']):
            p = self.rot/namn
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_text(text)

    def prov(self, **extra):
        return grind.granska(BAS, KRAV | extra, self.rot/'kvitto', rot=self.rot,
                              get=lambda url: self.fail('Otillåtet anrop ' + url))

    def test_ny_mall(self):
        kvitto = self.prov()
        self.assertEqual(kvitto['fel'], [])
        self.assertEqual(len(kvitto['bilder']), 8)
        self.assertIn('köpvillkor', kvitto['varningar'])

    def test_sidfel_anger_sidan(self):
        # K1 del 2 (#1668): sidbundna fel bär sidan, så att en del jämförs per sida och inte bara per namn.
        p = self.rot/'om.html'
        p.write_text(re.sub(r'<h1[^>]*>.*?</h1>', '', p.read_text(), count=1, flags=re.S))
        kvitto = self.prov()
        self.assertIn('metadata', kvitto['fel'])
        self.assertEqual({stig for stig, namn in kvitto['sidfel'].items() if 'metadata' in namn}, {'/om'})

    def test_fynd_i_isolerad_fixtur(self):
        (self.rot/'om.html').unlink()
        p = self.rot/'index.html'
        p.write_text(p.read_text().replace('</main>', '''
            <!-- Publicera inte utan ägarbeslut -->
            <p>Dagens badprov från augusti, 81 cm</p>
            <form action="https://example.invalid">
              <input type="email" required><input required><input required><input required>
              <button>OK</button>
            </form></main>'''))
        with (self.rot/'stil.css').open('a') as f:
            f.write('button{min-width:0;min-height:0;width:18px;height:20px;padding:0} h1{color:#777;background:white} p{color:#999;background:white}')
        kvitto = self.prov(projektklass='intakt')
        self.assertFalse(kvitto['godkand'])
        for kod in ('platshållare','spärrmarkering','standardsidor','datafärskhet','referens',
                    'målytor','kontrast','axe color-contrast','mottagare','obligatoriska fält','köpvillkor'):
            self.assertIn(kod, kvitto['fel'])
