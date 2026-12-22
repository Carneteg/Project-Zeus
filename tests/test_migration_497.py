"""497 (#1720): tekniska ärenden stannar hos Zeus och varje ägarfråga har ett ja som startar något."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
MIG = (ROOT / 'supabase/migrations/497_tekniskt_hos_zeus.sql').read_text(encoding='utf-8')
ATER = (ROOT / 'supabase/rollback/497_tekniskt_hos_zeus.sql').read_text(encoding='utf-8')
PROV = (ROOT / 'tests/db/tekniskt_hos_zeus_497.sql').read_text(encoding='utf-8')
SVIT = (ROOT / 'tests/db/incidentprov_907.sh').read_text(encoding='utf-8')
KLARTEXT = (ROOT / 'sites-admin/v3/src/js/41a-beslut-klartext.js').read_text(encoding='utf-8')


class TeknisktHosZeus497(unittest.TestCase):
    def test_varje_kalla_har_en_kontrollsumma_och_antalet_stammer(self):
        byten = re.findall(r"^    \(\d+, '(zeus_[a-z0-9_]+)\([^']*\)', '([^']+)',$", MIG, re.M)
        for namn, summa in byten:
            self.assertRegex(summa, r'^[0-9a-f]{32}$', namn)
        self.assertEqual(len({n for n, _ in byten}), 15)
        self.assertIn('count(*) = 15 from zeus_kalla_497', MIG)

    def test_varje_ny_funktion_ar_stangd_for_api_roller_och_tas_bort_vid_aterstallning(self):
        nya = re.findall(r'^create function public\.(zeus_[a-z0-9_]+)\(', MIG, re.M)
        self.assertEqual(len(nya), 13)
        for namn in nya:
            self.assertRegex(MIG, r'revoke all on function public\.' + namn + r'\([^\n]*from public, anon, authenticated, service_role;')
            self.assertIn('drop function if exists public.' + namn + '(', ATER)
        for namn in re.findall(r'^create trigger (\w+)', MIG, re.M):
            self.assertIn('drop trigger if exists ' + namn + ' on', ATER)

    def test_inget_raderas_och_skyddade_vagar_rors_inte(self):
        kod = '\n'.join(r for r in MIG.splitlines() if not r.lstrip().startswith('--')).lower()
        for ord_ in ('delete from', 'truncate', 'drop table', 'drop function', 'grant '):
            self.assertNotIn(ord_, kod)
        for namn in ('zeus_installningar', 'zeus_secrets', 'zeus_projektmandat'):
            self.assertNotIn('update ' + namn, kod)

    def test_kortets_ja_som_visas_ar_det_svaret_gor(self):
        # Texten i Kommandobryggan känner igen databasens nya kort på samma inledning som svarets trigger verkställer.
        for ja in re.findall(r"new\.vid_ja := '([^']+)'", MIG) + re.findall(r"'vid_ja', ?'([^']+)'", MIG.split('-- 4. självtestet')[0]):
            if ja not in ('Följ upp manuellt.', 'Claude föreslår en ny version av planen för delen.'):  # gamla texter som byts ut
                self.assertRegex(ja, r'^Zeus lägger (ärendet|arbetet) hos ')
        self.assertIn('/^Zeus lägger (ärendet|arbetet) hos /', KLARTEXT)

    def test_provet_kors_i_x7(self):
        self.assertIn('tekniskt_hos_zeus_497.sql', SVIT)
        self.assertIn("overlevde", PROV.replace('ö', 'o'))


if __name__ == '__main__':
    unittest.main()
