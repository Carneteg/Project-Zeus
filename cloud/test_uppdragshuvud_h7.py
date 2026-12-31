"""H7 (a) i docs/zeus/HARNESS-PLAN.md: torrkörning utan modell av varje uppdragshuvud.

Produktförslagsfasen föll 12 av 12 gånger. Den första orsaken (#1484) var att molnadaptern inte kände igen
rollhuvudet [ROLL:pm <projekt>] och gav uppdraget Zeus-briefen ("arbeta endast med Zeus-noter i docs/cloud/") i
stället för avgränsningen till projektet. Det här provet hade fångat det utan något modellanrop.

Provet gör två saker:
1. Det letar upp varje uppdragshuvud som migrationerna kan skriva efter [TEXTLÄGE] (efter eventuella [KLASS:x] och
   [KRITISK]) och kräver att det står i HUVUDEN med sin sort. Ett nytt huvud utan rad här faller, så att den som lägger
   till en uppdragstyp måste bestämma vilken avgränsning och vilket leveranssätt den ska ha.
2. För varje huvud bygger det uppdragets tillägg med samma funktion som molnadaptern (cloud_runtime.zeus_kontext) och
   kontrollerar avgränsningen och leveranssättet:
   - projekt: avgränsningen till projektet, med projektets id, och leverans via uppdragets verktyg;
   - roll: rollavgränsningen, med projektets id, och leverans i finish_task med ett JSON-block, inga filer;
   - zeus: Zeus-briefen och skrivbeskedet för Zeus-noter, ingen projektavgränsning.
"""
import importlib.util
import re
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('cloud_runtime_h7', REPO / 'cloud_runtime.py')
rt = importlib.util.module_from_spec(spec)
spec.loader.exec_module(rt)

PID = '34892b56-0000-4000-8000-0000000000aa'

# Huvudets första ord efter [TEXTLÄGE] (och eventuella [KLASS:x] och [KRITISK]) -> sort.
# projekt: uppdraget gäller ett projekt eller en idé och får avgränsningen. roll: rolluppdrag från 415.
# zeus: Zeus eget uppdrag med Zeus-briefen. Ett huvud som får ett id efter sig i drift står med "id".
HUVUDEN = {
    'BYGGPLAN': ('projekt', 'id'),
    'OMPLANERA': ('projekt', 'id'),
    'PROJEKTANALYS': ('projekt', 'id'),
    'PROJEKTLEDARE': ('projekt', 'id'),
    'SYSTEMKARTA': ('projekt', 'id-utan-hakparentes'),
    'ROLL': ('roll', 'id'),
    'UTREDNING': ('zeus', 'id'),
    'UTSKICK': ('zeus', None),
    'PROJEKT': ('zeus', None),
    'KRAVSAMMANSLAGNING': ('zeus', None),
    'IDÉBEVAKNING': ('zeus', None),
    'IDÉUNDERLAG': ('zeus', None),
    'FORDELNING': ('zeus', None),
    'FORDELNING-BESLUT': ('zeus', None),
    # Vilande: funktionerna finns i G0 (zeus_kanvas_fraga, zeus_kanvas_omdirigera, zeus_miljo_undersok) men inget
    # sådant uppdrag har någonsin lagts (läst 2026-12-12). De får Zeus-briefen fast de gäller en kanvas eller en
    # byggorder, alltså samma mönster som rollfelet i #1484. Gör H7 (b), ett provanrop, före första bruk.
    'KANVASFRÅGA': ('zeus', 'id'),
    'KANVASOMDIRIGERA': ('zeus', 'id'),
    'MILJÖFEL': ('zeus', 'id'),
}
VILANDE = {'KANVASFRÅGA', 'KANVASOMDIRIGERA', 'MILJÖFEL'}
# Roller som migrationerna väcker genom 415:s rollväg. En ny roll ska läggas till här (och prövas nedan).
ROLLER = {'qa', 'radslag', 'supportagent', 'supportchef', 'pm', 'forslagsprov', 'forslagspanel', 'marknadsforare'}

HUVUD_I_SQL = re.compile(
    r"\[TEXTLÄGE\] (?:\[(?:KLASS:(?:[a-z%x-]+|' \|\| \w+ \|\| ')|KRITISK)\] )*\[(ROLL:[a-z]+|[A-ZÅÄÖÉ][A-ZÅÄÖÉ_-]+)")


def huvuden_i_migrationerna():
    hittade = {}
    for fil in sorted((REPO / 'supabase/migrations').glob('[0-9][0-9][0-9]_*.sql')):
        # Kommentarsrader (-- ...) beskriver huvuden med platshållare som <klass>; bara koden räknas.
        kod = re.sub(r'--[^\n]*', '', fil.read_text(encoding='utf-8'))
        for m in HUVUD_I_SQL.finditer(kod):
            hittade.setdefault(m.group(1), fil.name)
    return hittade


def mal(huvud, klass=None, kritisk=False):
    sort, idform = HUVUDEN[huvud.split(':')[0]]
    delar = ['[TEXTLÄGE]']
    if klass:
        delar.append(f'[KLASS:{klass}]')
    if kritisk:
        delar.append('[KRITISK]')
    if idform == 'id':
        delar.append(f'[{huvud} {PID}]')
    elif idform == 'id-utan-hakparentes':
        delar.append(f'[{huvud}] {PID}')
    else:
        delar.append(f'[{huvud}]')
    return ' '.join(delar) + ' Uppdragstext.'


class UppdragshuvudH7(unittest.TestCase):
    def test_varje_huvud_i_migrationerna_har_en_sort(self):
        okanda = {}
        for token, fil in huvuden_i_migrationerna().items():
            if token.startswith('ROLL:'):
                if token.split(':', 1)[1] not in ROLLER:
                    okanda[token] = fil
            elif token not in HUVUDEN:
                okanda[token] = fil
        self.assertEqual(okanda, {}, 'Nytt uppdragshuvud utan sort i cloud/test_uppdragshuvud_h7.py (H7): '
                                     'bestäm avgränsning och leveranssätt och lägg till en rad i HUVUDEN eller ROLLER.')

    def test_provet_hittar_de_kanda_huvudena(self):
        # Skydd mot att sökningen slutar hitta något (då vore provet ovan tomt och alltid grönt).
        hittade = huvuden_i_migrationerna()
        for token in ('BYGGPLAN', 'PROJEKTANALYS', 'PROJEKTLEDARE', 'OMPLANERA', 'UTREDNING', 'ROLL:qa', 'ROLL:pm'):
            self.assertIn(token, hittade)

    def kontrollera(self, goal, sort):
        tillagg = rt.zeus_kontext(goal, 'ZEUS-BRIEF', 'text')
        if sort == 'zeus':
            self.assertIn('=== ZEUS CONTEXT ===', tillagg, goal)
            self.assertIn('ZEUS-BRIEF', tillagg, goal)
            self.assertIn(rt.ZEUS_WRITE_SCOPE['text'], tillagg, goal)
            self.assertNotIn('=== AVGRÄNSNING ===', tillagg, goal)
            return
        self.assertIn('=== AVGRÄNSNING ===', tillagg, goal)
        self.assertIn(PID, tillagg, goal)
        self.assertNotIn('ZEUS-BRIEF', tillagg, goal)
        self.assertNotIn(rt.ZEUS_WRITE_SCOPE['text'], tillagg, goal)
        if sort == 'roll':
            self.assertIn('finish_task', tillagg, goal)
            self.assertIn('```json', tillagg, goal)
            self.assertIn('Skriv inga filer', tillagg, goal)
            self.assertNotIn('leverera via uppdragets verktyg', tillagg, goal)
        else:
            self.assertIn('leverera via uppdragets verktyg', tillagg, goal)

    def test_avgransning_och_leveranssatt_per_huvud(self):
        for huvud, (sort, _) in HUVUDEN.items():
            if huvud == 'ROLL':
                continue
            for klass, kritisk in ((None, False), ('skriva', False), ('skriva', True)):
                with self.subTest(huvud=huvud, klass=klass, kritisk=kritisk):
                    self.kontrollera(mal(huvud, klass, kritisk), sort)

    def test_varje_roll_far_rollavgransningen(self):
        for roll in sorted(ROLLER):
            for klass in ('skriva', 'granska'):
                with self.subTest(roll=roll, klass=klass):
                    self.kontrollera(mal(f'ROLL:{roll}', klass), 'roll')

    def test_ett_annat_huvud_forst_behaller_zeus_briefen(self):
        # Ett annat slags uppdrag först (till exempel [UTREDNING x] [BYGGPLAN y]) ska inte bli projektbundet.
        goal = f'[TEXTLÄGE] [KLASS:skriva] [UTREDNING {PID}] [BYGGPLAN {PID}] Uppdragstext.'
        self.kontrollera(goal, 'zeus')


if __name__ == '__main__':
    unittest.main()
