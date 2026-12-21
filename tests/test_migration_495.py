"""495: projektkortet räknar ägarens obesvarade frågor om produktförslaget (Kommunradar, 21/12)."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
MIG = (ROOT / 'supabase/migrations/495_lage_k1_fraga.sql').read_text(encoding='utf-8')
ATER = (ROOT / 'supabase/rollback/495_lage_k1_fraga.sql').read_text(encoding='utf-8')
M313 = (ROOT / 'supabase/migrations/313_projektlage_kantfall.sql').read_text(encoding='utf-8')


def byte():
    fore, efter = re.search(r'replace\(fore, \$fore495\$(.*?)\$fore495\$, \$efter495\$(.*?)\$efter495\$',
                            MIG, re.S).groups()
    return fore, efter


class LageFraga495(unittest.TestCase):
    def test_ankaret_finns_en_gang_i_lagets_kalla(self):
        fore, _ = byte()
        kropp = re.search(r'create or replace function (?:public\.)?zeus_projektens_lage\(\).*?\$\$(.*?)\$\$', M313,
                          re.S | re.I)
        self.assertIsNotNone(kropp)
        self.assertEqual(kropp.group(1).count(fore), 1)

    def test_bytet_lagger_bara_till_obesvarade_fragor(self):
        fore, efter = byte()
        self.assertTrue(efter.endswith(fore))
        tillagg = efter[:-len(fore)]
        self.assertIn('from zeus_produktforslag_fraga pf', tillagg)
        self.assertIn('pf.project_id = bp.id and pf.svar is null', tillagg)
        self.assertTrue(tillagg.rstrip().endswith('union all'))
        # Självtestets prov 5 tar bort exakt tillägget och jämför med originalet.
        prov5 = re.search(r'replace\(kalla, \$e\$(.*?)\$e\$', MIG, re.S).group(1)
        self.assertEqual(prov5, tillagg)

    def test_sparrar_och_aterstallning(self):
        self.assertIn("raise exception '495: redan installerad'", MIG)
        self.assertIn("raise exception '495: fel träffantal i zeus_projektens_lage()'", MIG)
        self.assertIn('revoke all on public.zeus_kalla_495 from public, anon, authenticated, service_role', MIG)
        self.assertIn('revoke all on function public.zeus_selftest_lage_fraga_495() from public, anon, authenticated, service_role', MIG)
        self.assertIn("raise exception '495: senare ändring i %, återställ den först'", ATER)
        self.assertIn('execute r.fore', ATER)
        self.assertIn('drop table if exists public.zeus_kalla_495', ATER)
        # Inga rader i ägarens tabeller skrivs vid installationen.
        self.assertIn("'zeus_selftest_stoppad_omplanering_367()', 'zeus_selftest_tekniskt_stopp_424()'", MIG)
        self.assertIn("'zeus_selftest_omplanering_baslinje_427()'", MIG)
        kod = "\n".join(r for r in MIG.splitlines() if not r.lstrip().startswith("--"))
        for ord in ('update ', 'delete ', 'truncate '):
            self.assertNotIn(ord, kod.lower(), ord)


if __name__ == '__main__':
    unittest.main()
