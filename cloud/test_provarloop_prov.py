"""514: det handstartade provet av provarloopen på rökprovets sandlåda. Databasen, Växeln och provet är attrapper."""
import contextlib
import io
import unittest
from pathlib import Path
from types import SimpleNamespace

from cloud import provarloop_prov as pl

ROOT = Path(__file__).resolve().parents[1]
ENV = {'SUPABASE_URL': 'https://x.supabase.co', 'SUPABASE_SERVICE_ROLE_KEY': 'k'}
RADER = {
    'zeus_byggorder': [{'id': 'o1', 'plan_id': 'p1', 'del_nr': 1, 'titel': 'Markör', 'mal': 'Skriv markören.', 'forsok': 0,
                        'klart_nar': ['Markören syns'], 'task_id': 't1', 'bygg_leverantor': 'anthropic'}],
    'zeus_byggplaner': [{'delar': [{'nr': 1, 'titel': 'Markör', 'klart_nar': ['Markören syns'], 'sokvagar': ['index.html']}]}],
    'zeus_routing': [{'provider': 'anthropic'}, {'provider': 'openai'}, {'provider': 'openai'}],
    'zeus_installningar': [{'varde': 100}],
}


class Tabell:
    """Bara läsning: insert, update, delete och rpc finns inte och ger AttributeError."""

    def __init__(self, namn, fragor):
        self.namn, self.fragor = namn, fragor

    def _led(self, *a, **k):
        self.fragor.append((self.namn, *a))
        return self
    select = eq = order = limit = _led

    def execute(self):
        return SimpleNamespace(data=RADER[self.namn])


class Provkorningen(unittest.TestCase):
    def kor(self, **u):
        svar = {'utfall': 'godkand', 'motivering': 'gick bra', 'rapport': 'rad\n::error::x', 'fynd': [], 'modell': 'openai/m',
                'varv': 4, 'sekunder': 9, 'kostnad_sek': 0.5, **u}
        self.fragor, self.anrop, ut = [], [], io.StringIO()

        def provning(*a):
            self.anrop.append(a)
            return svar
        with contextlib.redirect_stdout(ut):
            kod = pl.main(ENV, make_client=lambda: SimpleNamespace(table=lambda n: Tabell(n, self.fragor)), provning=provning)
        return kod, ut.getvalue()

    def test_provar_sandladans_senaste_godkanda_order_utan_att_skriva(self):
        kod, _ = self.kor()
        order, krav, vaxel, familjer, url, kostnad = self.anrop[0]
        self.assertEqual((kod, order['order_id'], familjer, url, kostnad),
                         (0, 'o1', ['openai'], 'https://zeus-rokprov-sandlada.vercel.app', 95.0))
        self.assertEqual(krav, {'hela': True, 'delar': [{'nr': 1, 'titel': 'Markör', 'klart_nar': ['Markören syns']}]})
        kropp = vaxel.body({})
        self.assertEqual((kropp['klass'], kropp['task_id']), ('koda-liten', None))
        self.assertIn(('zeus_byggorder', 'project_id', pl.ROKPROV), self.fragor)
        self.assertIn(('zeus_byggorder', 'status', 'godkand'), self.fragor)
        self.assertNotIn(('zeus_installningar', 'nyckel', 'provarloop.aktiv'), self.fragor)

    def test_text_utifran_blir_inget_kommando_i_loggen(self):
        _, ut = self.kor(fynd=[{'typ': 'bevis_saknas', 'text': '::add-mask::y'}])
        self.assertIn('  | ::error::x', ut)
        self.assertFalse([r for r in ut.splitlines() if r.startswith('::')])
        _, ut = self.kor(rapport='abc ##[add-mask]kr\r::error::z')
        self.assertNotIn('##[', ut)
        self.assertIn('  | ::error::z', ut)

    def test_vaxelns_feltext_stannar_utanfor_loggen(self):
        _, ut = self.kor(utfall='hinder', modell=None, rapport=None,
                         motivering='openai: växeln HTTP 409 budget_spärr: förbrukat 12 av 13 kr')
        self.assertIn('växeln HTTP 409 budget_spärr', ut)
        self.assertNotIn('förbrukat', ut)

    def test_bara_ett_hinder_gor_korningen_rod(self):
        self.assertEqual(self.kor(utfall='underkand')[0], 0)
        self.assertEqual(self.kor(utfall='hinder', modell=None, rapport=None)[0], 1)

    def test_arbetsflodet_startas_bara_for_hand_fran_main(self):
        text = (ROOT / '.github/workflows/zeus-provarloop-prov.yml').read_text(encoding='utf-8')
        self.assertIn("on:\n  workflow_dispatch:\npermissions:\n  contents: read\n", text)
        self.assertIn("if: github.ref == 'refs/heads/main' && github.run_attempt == 1", text)
        self.assertEqual(text.count('secrets.'), 1)
        self.assertNotIn('inputs.', text)


if __name__ == '__main__':
    unittest.main()
