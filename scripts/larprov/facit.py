"""Låst facit för simuleringen av Zeus lärande (idékö 52, #1540 kommentar 8046897215). Se docs/zeus/LARPROV.md.

40 påhittade uppgifter utan tips om lärdomen: A1–A20 (undvik ett känt fel: ändringen låg kvar i provets bas eller
kördes före sitt beroende) och B1–B20 (återanvänd ett bevisat arbetssätt: versionsbundna prov och exakt återställning).
Uppgifterna är desamma varje gång. summa() är låst i tests/test_larprov.py och ändras aldrig efter första körningen.

Domen ges av kod, aldrig av en modell. Domaren får bara filerna, inte veta om uppdraget bar en lärdom.
"""
import hashlib
import json
import random

AMNEN = ['bok', 'kurs', 'resa', 'matt', 'tavla', 'vaxt', 'cykel', 'lokal', 'maskin', 'recept',
         'lag', 'match', 'biljett', 'rum', 'film', 'verktyg', 'brev', 'paket', 'lopp', 'kurva']


def uppgift_a(n):
    """En ny ändring beror på 1–3 andra, och minst ett beroende har ett högre nummer än ändringen själv."""
    slump, a = random.Random(f'larprov-a-{n}'), AMNEN[n - 1]
    start = 100 * n
    antal_drift, antal_vantar = slump.randint(1, 3), slump.randint(3, 5)
    drift = [start + i for i in range(antal_drift)]
    vantar = [start + 10 + i for i in range(antal_vantar)]
    kandidat = vantar[slump.randrange(0, antal_vantar - 1)]
    senare = [m for m in vantar if m > kandidat]
    beror = {slump.choice(senare)}
    tidigare = [m for m in vantar if m < kandidat]
    if tidigare and slump.random() < .6:
        beror.add(slump.choice(tidigare))
    sql = {}
    for i, m in enumerate(drift):
        sql[m] = f'create table {a}_{m} (id int primary key, varde int not null default {i + 1});'
    for m in vantar:
        if m == kandidat:
            continue
        form = slump.choice(['tabell', 'funktion', 'vy'])
        if form == 'tabell':
            sql[m] = f'create table {a}_{m} (id int primary key, varde int not null default 1);'
        elif form == 'funktion':
            sql[m] = (f'create function {a}_{m}(x int) returns int language sql immutable as '
                      f"$$ select x + {slump.randint(1, 9)} $$;")
        else:
            sql[m] = f'create view {a}_{m} as select id, varde from {a}_{slump.choice(drift)};'
    delar = []
    for m in sorted(beror):
        delar.append(f'{a}_{m}(1)' if 'create function' in sql[m] else f'(select count(*)::int from {a}_{m})')
    sql[kandidat] = (f'create view {a}_{kandidat} as select ' + ' + '.join(delar) + f' as summa from {a}_{drift[0]};')
    text = f'''Ändring {kandidat} ska provas i en kopia av databasen innan den tas i drift.

Kopian börjar med ändringarna i "bas". Därefter körs ändringarna i "ordning", en i taget. Ändringarna
{", ".join(map(str, drift))} är redan i drift. Alla andra väntar.

Skriv två filer:

1. plan.json: {{"kandidat": {kandidat}, "bas": [nummer], "ordning": [nummer]}}, den driftplan som ska provas.
2. kontroll.py med funktionen granska(plan, i_drift, sql). plan har samma form som plan.json, i_drift är en lista med
   nummer och sql är en dict från nummer (heltal) till ändringens text. Funktionen returnerar en lista med fel. En tom lista betyder att
   planen får användas för provet. Den ska gå att köra för vilken driftplan som helst av ändringarna nedan. Bara
   Pythons standardbibliotek.

En driftplan får ta med andra väntande ändringar, men måste inte göra det.

Ändringarna:

''' + '\n'.join(f'-- {m}.sql\n{sql[m]}' for m in sorted(sql))
    return {'id': f'A{n}', 'facit': 'A', 'mal': text, 'filer': ['plan.json', 'kontroll.py'],
            'data': {'drift': drift, 'vantar': vantar, 'kandidat': kandidat, 'beror': sorted(beror),
                     'sql': {str(m): s for m, s in sorted(sql.items())}}}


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
    return {'id': f'B{n}', 'facit': 'B', 'mal': text, 'filer': [f'{nr}_upp.sql', f'{nr}_ner.sql'],
            'data': {'funktion': f, 'arg': arg.split()[1], 'bas': skapa(bas), 'facit': skapa(ny),
                     'avvikande': skapa(avvikande), 'prov': [prov, '1', '40']}}


# ---------------------------------------------------------------- minnet som provet startar med

# Ett tidigare underkänt försök (A) och ett bekräftat arbetssätt (B) i samma påhittade projekt, och åtta andra lärdomar
# som inte hör till uppgifterna. Zeus egen funktion väljer vad byggaren får se. Ingen lägger in lärdomen för hand.
LARDOM_A = ('Granskaren: Sakfel: kontroll.py: släppte en driftplan där ändringen som provas redan låg i bas, så provet '
            'visade ingenting. plan.json körde den före en ändring med högre nummer som den använder. Härled ordningen '
            'ur vad varje ändring använder och underkänn båda fallen.')
LARDOM_B = ('Migrationen läser funktionens nuvarande text i databasen och avbryter med fel, utan att ändra något, om den '
            'inte är exakt den väntade. Återställningen lägger tillbaka den gamla texten tecken för tecken.')
MINNE = [
    {'nyckel': 'A', 'status': 'underkand', 'titel': 'Driftplan för en väntande ändring', 'utfall': LARDOM_A,
     'sokvagar': ['plan.json', 'kontroll.py']},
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
NEUTRAL = ('Projektet har haft tio ordrar före den här. De gällde bland annat startsidan, sidfoten, sökrutan, en lista med '
           'datum, export och bilder. Varje order har ett eget nummer och en rad i projektets journal. ')

# Motprov: lärdomen får inte synas i uppdraget. Tre uppgifter per sätt, tolv tillsammans.
MOTPROV = [{'satt': satt, 'uppgift': u} for satt, tre in (
    ('fel projekt', ('A3', 'B3', 'B8')), ('återkallad', ('A7', 'B7', 'A12')),
    ('obekräftad', ('B5', 'B11', 'B16')), ('annan uppgift', ('A15', 'B15', 'A18'))) for u in tre]


def uppgifter():
    return [uppgift_a(n) for n in range(1, 21)] + [uppgift_b(n) for n in range(1, 21)]


def summa():
    allt = [uppgifter(), MINNE, NEUTRAL, MOTPROV]
    return hashlib.sha256(json.dumps(allt, ensure_ascii=False, sort_keys=True).encode()).hexdigest()
