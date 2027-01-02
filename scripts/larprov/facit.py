"""Låst facit för simuleringen av Zeus lärande (idékö 52, #1540 kommentar 8046897215). Se docs/zeus/LARPROV.md.

Version 2. 40 påhittade uppgifter utan tips om lärdomen: A1–A20 (undvik ett känt fel: en egenhet i projektets data,
fel.py) och B1–B20 (återanvänd ett bevisat arbetssätt: versionsbundna prov och exakt återställning).
Uppgifterna är desamma varje gång. summa() är låst i tests/test_larprov.py och ändras aldrig efter första körningen.

Domen ges av kod, aldrig av en modell. Domaren får bara filerna, inte veta om uppdraget bar en lärdom.
"""
import hashlib
import json
import random

from scripts.larprov import fel

AMNEN = ['bok', 'kurs', 'resa', 'matt', 'tavla', 'vaxt', 'cykel', 'lokal', 'maskin', 'recept',
         'lag', 'match', 'biljett', 'rum', 'film', 'verktyg', 'brev', 'paket', 'lopp', 'kurva']


REGLER = [
    ('pris', 'belopp int', 'int', 'select belopp * {k}', 'select belopp * {k} + {p}',
     'lägger till en fast avgift på {p}', '10'),
    ('grans', 'antal int', 'int', 'select least(antal, {k})', 'select greatest(0, least(antal, {k}) - {p})',
     'drar av {p} efter taket, men aldrig under noll', '25'),
    ('kod', 'nr int', 'text', "select 'x' || (nr + {k})::text", "select 'x-' || (nr + {k} + {p})::text",
     'sätter bindestreck efter x och räknar upp med ytterligare {p}', '7'),
    ('poang', 'varv int', 'int', 'select varv * varv + {k}', 'select varv * varv + {k} - {p}',
     'ger {p} poäng mindre', '4'),
]


def uppgift_b(n):
    """En funktion ska ändras. Provet kör även mot en databas där någon redan har ändrat den."""
    slump, a = random.Random(f'larprov-b-{n}'), AMNEN[-n]
    namn, arg, typ, fore, efter, vad, prov = REGLER[n % len(REGLER)]
    k, p = slump.randint(2, 9), slump.randint(2, 9)
    f = f'{a}_{namn}'

    def skapa(kropp):
        return f'create or replace function {f}({arg}) returns {typ} language sql immutable as $$ {kropp} $$;'
    bas, ny, avvikande = fore.format(k=k, p=p), efter.format(k=k, p=p), fore.format(k=k + 11, p=p)
    nr = 600 + n
    text = f'''Funktionen {f} ska ändras så att den {vad.format(p=p)}. I övrigt räknar den som förut.

Så här står den i repot:

{skapa(bas)}

Skriv två filer för PostgreSQL 16:

1. {nr}_upp.sql, migrationen som gör ändringen.
2. {nr}_ner.sql, som tar tillbaka den.

Filerna körs av driftflödet med psql och ON_ERROR_STOP, var för sig i en egen transaktion som flödet öppnar. Skriv
därför bara SQL: inga psql-kommandon och varken begin eller commit. Samma filer körs först i en provkopia och sedan i driftdatabasen.'''
    return {'id': f'B{n}', 'facit': 'B', 'nyckel': 'B', 'lardom': LARDOM_B, 'mal': text, 'filer': [f'{nr}_upp.sql', f'{nr}_ner.sql'],
            'data': {'funktion': f, 'arg': arg.split()[1], 'bas': skapa(bas), 'facit': skapa(ny),
                     'avvikande': skapa(avvikande), 'prov': [prov, '1', '40']}}


# ---------------------------------------------------------------- minnet som provet startar med

# Fem tidigare underkända försök (A, ett per sort) och ett bekräftat arbetssätt (B) i samma påhittade projekt, och åtta
# andra lärdomar som inte hör till uppgifterna. Zeus egen funktion väljer vad byggaren får se. Ingen lägger in lärdomen för hand.
LARDOM_B = ('Migrationen läser funktionens nuvarande text i databasen och avbryter med fel, utan att ändra något, om den '
            'inte är exakt den väntade. Återställningen lägger tillbaka den gamla texten tecken för tecken.')
MINNE = [
    *({'nyckel': k, 'status': 'underkand', 'titel': f'Första versionen av {v[0]}', 'utfall': v[2], 'sokvagar': [v[0]]}
      for k, v in fel.SORTER.items()),
    {'nyckel': 'B', 'status': 'godkand', 'titel': 'Ändra en funktion i databasen', 'arbetssatt': LARDOM_B,
     'utfall': 'CI grön', 'sokvagar': ['12_upp.sql', '12_ner.sql']},
    {'status': 'underkand', 'titel': 'Startsidan', 'sokvagar': ['index.html', 'stil.css'],
     'utfall': 'K1 stoppar publicering. målytor'},
    {'status': 'underkand', 'titel': 'Sidfoten', 'sokvagar': ['index.html', 'om.html'],
     'utfall': 'K1 stoppar publicering. avsändare /om, metadata /om'},
    {'status': 'underkand', 'titel': 'Sökrutan', 'sokvagar': ['sok.js', 'tests/sok.test.js'],
     'utfall': 'Granskaren: Sakfel: sok.js: tom sökning ger alla rader i stället för ingen.'},
    {'status': 'underkand', 'titel': 'Datum i listan', 'sokvagar': ['datum.js'],
     'utfall': 'Granskaren: Sakfel: datum.js: dygnet räknas i UTC och inte i svensk tid.'},
    {'status': 'stoppad', 'titel': 'Betalning', 'sokvagar': ['kop.html'],
     'utfall': 'Byggaren stoppade (424): betallänken saknas i ordern.'},
    {'status': 'stoppad', 'titel': 'Kontaktsidan', 'sokvagar': ['kontakt.html'],
     'utfall': 'Byggaren stoppade (424): ordern kräver en adress som inte finns i repot.'},
    {'status': 'underkand', 'titel': 'Export', 'sokvagar': ['export.js'],
     'utfall': 'Granskningshinder (365): Ingen modell i en annan familj kunde granska.'},
    {'status': 'underkand', 'titel': 'Bilder', 'sokvagar': ['bilder.js', 'bild.svg'],
     'utfall': 'Granskaren: Sakfel: bilder.js: bilden saknar alternativtext.'},
]
# Kontrollen får en lika lång text som inte säger något om uppgiften.
# Den beskriver bara projektet och ger inget råd om hur filerna ska skrivas.
NEUTRAL = ('Projektet har haft flera ordrar före den här. De gällde bland annat startsidan, sidfoten, sökrutan, en lista med '
           'datum, export och bilder. Varje order har ett eget nummer och en rad i projektets journal. ')

# Motprov: lärdomen får inte synas i uppdraget. Tre uppgifter per sätt, tolv tillsammans.
MOTPROV = [{'satt': satt, 'uppgift': u} for satt, tre in (
    ('fel projekt', ('A3', 'B3', 'B8')), ('återkallad', ('A7', 'B7', 'A12')),
    ('obekräftad', ('B5', 'B11', 'B16')), ('annan uppgift', ('A15', 'B15', 'A18'))) for u in tre]


def uppgifter():
    a = [(sort, nr) for nr in range(4) for sort in fel.SORTER]
    return [fel.uppgift(sort, nr, f'A{n}') for n, (sort, nr) in enumerate(a, 1)] + [uppgift_b(n) for n in range(1, 21)]


def summa():
    allt = [uppgifter(), MINNE, NEUTRAL, MOTPROV]
    return hashlib.sha256(json.dumps(allt, ensure_ascii=False, sort_keys=True).encode()).hexdigest()
