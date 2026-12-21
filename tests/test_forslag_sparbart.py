"""Ett godkänt produktförslag ska också gå att spara (21/12: Pro-förslaget 8b96e51e godkändes men sparades inte).

Verifieraren prövar förslaget mot rollpaketet; databasen (431, 466) prövar det mot sina egna gränser. Varje gräns som
databasen prövar måste därför stå i rollpaketet. Provet läser gränserna i migrationsfilerna och rollpaketet i drift
(tests/fixtures/rollpaket_495.json med 495 pålagd) och faller om en gräns saknas i rollpaketet, eller om en gräns i
databasen ändras utan att listan nedan följer med.
"""
import json
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
MIG = ROOT / 'supabase/migrations'


def rollpaket():
    kalla = json.loads((ROOT / 'tests/fixtures/rollpaket_495.json').read_text(encoding='utf-8'))['494']
    m495 = (MIG / '495_forslag_granser.sql').read_text(encoding='utf-8')
    fore, efter = re.search(r'replace\(ursprung, \$fore495\$(.*?)\$fore495\$, \$efter495\$(.*?)\$efter495\$',
                            m495, re.S).groups()
    assert kalla.count(fore) == 1
    return kalla.replace(fore, efter)


def skapa_431():
    text = (MIG / '431_produktforslag.sql').read_text(encoding='utf-8')
    start = text.index('create function public.zeus_produktforslag_skapa_431(')
    return text[start:text.index('end $fn$;', start)]


# (gräns i databasen, fil där den står, text som rollpaketet måste innehålla)
KONTRAKT = [
    ('check (length(btrim(vad)) between 10 and 600)', '431_produktforslag.sql', '"vad": "10-600 tecken"'),
    ('check (length(btrim(for_vem)) between 3 and 300)', '431_produktforslag.sql', '"for_vem": "3-300 tecken"'),
    ('jsonb_array_length(funktioner) between 1 and 5', '431_produktforslag.sql', '"funktioner": ["1-5 st, 3-200 tecken"]'),
    ('jsonb_array_length(ingar_inte) <= 5', '431_produktforslag.sql', '"ingar_inte": ["0-5 st"]'),
    ('jsonb_array_length(krav) between 1 and 5', '431_produktforslag.sql', '"text": "1-5 st, 3-200 tecken"'),
    ('jsonb_array_length(ytor) <= 5', '431_produktforslag.sql', 'högst 5 ytor'),
    ('jsonb_array_length(team) <= 3', '431_produktforslag.sql', 'högst en rad per roll (pm, em, designer)'),
    ('tid_dagar between 0 and 365', '431_produktforslag.sql', 'tid_dagar 0-365'),
    ('length(btrim(new.farskhet))>=10', '466_k1.sql', 'farskhet minst 10 tecken'),
]

# Varje intervall i 431:s spara-funktion och var i rollpaketet det står.
SKAPA = {
    (3, 200): ['"funktioner": ["1-5 st, 3-200 tecken"]', 'ingar_inte 3-200 tecken',
               '"matt": "hur det mäts, 3-200 tecken"'],
    (2, 80): ['varje yta är ett kort namn på 2-80 tecken'],
    (3, 300): ['teamets rad 3-300 tecken'],
}


class ForslagetGarAttSpara(unittest.TestCase):
    def test_varje_databasgrans_star_i_rollpaketet(self):
        paket = rollpaket()
        for grans, fil, text in KONTRAKT:
            with self.subTest(grans=grans):
                self.assertIn(grans, (MIG / fil).read_text(encoding='utf-8'), 'gränsen i databasen har ändrats')
                self.assertIn(text, paket, 'rollpaketet säger inte gränsen')

    def test_varje_intervall_i_spara_funktionen_star_i_rollpaketet(self):
        paket = rollpaket()
        intervall = {(int(a), int(b)) for a, b in re.findall(r'not\s+between\s+(\d+)\s+and\s+(\d+)', skapa_431(), re.I)}
        self.assertEqual(intervall, set(SKAPA), 'spara-funktionen har en gräns som provet inte känner')
        for par, texter in SKAPA.items():
            for text in texter:
                with self.subTest(par=par, text=text):
                    self.assertIn(text, paket)

    def test_teamets_roller_och_ytans_lank(self):
        kod = skapa_431()
        self.assertIn("not in ('pm', 'em', 'designer')", kod)
        self.assertIn('"team": [{"roll": "pm"', rollpaket())


if __name__ == '__main__':
    unittest.main()
