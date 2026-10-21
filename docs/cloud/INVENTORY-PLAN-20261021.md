# Kodläsaren, del 1: begränsad plan från Git-metadata

Datum: 2026-10-21. Bas: `451169d38e7002c88768b20542c277c5079c7bce`.
Scope: två nya Pythonfiler; inga befintliga runtimefiler ändras.

`cloud/inventory_plan.py` är första deterministiska komponenten i Kodläsaren.
Den väljer vilka manifest, låsfiler, CI-, infra- och dokumentfiler en senare
behörig adapter kan behöva läsa. Den läser inte innehållet och är inte en
färdig projektinventering. Se helhetsplanens B06a och PR141 för målet.

## Byggkontrakt och separata roller

Root tog fram avgränsningen och en separat Codex-validerare läste hela
arkitekturunderlaget före byggstart. En annan Codex-byggare fick endast
`cloud/inventory_plan.py` och `cloud/test_inventory_plan.py` och kvitterade
start/bas och skrivslut. En separat slutgranskare granskar implementationen.
Detta är verkligt separata utvecklingsuppgifter, **inte ett bevis att Zeus
runtime redan verifierar sådana roller** och inte Claude-körning.

Funktionen använder endast standardbibliotek. Inga fil-, nät-, process-,
modell-, DB- eller credentialanrop. Ingen connector/dispatcher/runtime är
inkopplad. Betrodd adapter måste i nästa steg bevisa repo-ID/commit/tree,
åtkomst och budget. Hashen i planen är integritetsmetadata, inte behörighet.

## Vad komponenten upprätthåller

- Strikt metadata/typ/SHA-validering, inga bool som heltal.
- Normaliserade relativa paths, inga länkar/undermoduler, traversal,
  kontrolltecken eller tvetydiga namn-/casekollisioner.
- Hårda gränser:10000 poster,512 pathtecken/16 segment,40 filer,
  128KiB per fil och512KiB totalt. Trunkerat/för stort träd blockeras.
- Stabilt urval och kanonisk SHA256; indata muteras inte.
- Fasta fel och utelämningsräknare, inga råa avvisade värden i feltexten.
- Metadataurval är inte innehållsfiltrering. En fil som heter README kan
  fortfarande innehålla hemligheter eller promptinjektion. Pathnamn kan
  också innehålla fri text; behandla dem som data även efter formatkontroll.
- `execution_authorized` och `inventory_complete` är alltid `false`.
  `selection_complete=true` betyder bara att alla tillåtna metadatafiler
  rymdes inom policyn, aldrig att alla projektkrav eller filinnehåll lästs.

## Verifiering på verkliga repo-metadata

GitHubanslutningen bekräftade privat repo `Carneteg/Project-Zeus`,
repo-ID `1342799409`, main-basen ovan och tree
`3e6cd8ace65bb49a6cbf146df89b8011add6cfbb`. Den icke-trunkerade rekursiva
metadatahämtningen innehöll803 poster. Råträdet används bara som lokal
provindata och committas inte som ännu en repo-kopia.

| Observation | Utfall |
|---|---|
| Status | planned |
| Valda filer / deklarerade byte |26 /161907 |
| Uteslutna katalogposter |90 |
| Uteslutna genererade/beroendeposter |5 |
| Uteslutna känsliga filnamn |8 |
| Övriga ej tillåtna namn |674 |
| Urval komplett inom policyn |true |
| Färdig inventering / exekveringsrätt |false / false |
| Plan-SHA256 |`01c0bb2cb1d050b07f254e3af7ac93a280a35380fae2f002d37d49a4065eb9ce` |

Ingen vald fil hämtades av komponenten. De deklarerade161907 byten är därför
inte verifierad läsvolym. Urvalet innehåller även historiska manifests/README;
en framtida innehållstolkning måste skilja historik från aktiv konfiguration.
Inget om faktisk stack, sårbarheter, konton eller drift härleds i detta prov.

## Tester

Byggaren och root körde separat från komponentkatalogen:

```text
python3 -m unittest cloud.test_inventory_plan -v
Ran 35 tests
OK
```

Gränserna testas på båda sidor, inklusive faktisk lista med10000/10001 poster,
40/41 filer och128KiB/512KiB. Negativa paths/typer, bortval av känsliga namn,
länkar, binärsuffix och dependencies, stabil omordning, hashbindning,
oförändrade indata och frånvaro av I/O-importer täcks.

| Fil | SHA256 |
|---|---|
| cloud/inventory_plan.py |`41b6150a2640e1eb0a3902a35962dcfb436746793d9cf2ac241e212c1c7de20d` |
| cloud/test_inventory_plan.py |`1e94de4389820e4d03217505ef9a1acb460a08f3ef4338d4980787988a958ba6` |

Separat Codex-slutgranskare körde35/35 på samma två filhashar och fann inga
blockerare inom komponentens scope. Följande isolerade minnesmutationer
fångades utan ändring av källfiler:

| Mutant | Avsedda assertionsfel / errors |
|---|---|
| Borttagen pathguard |15 /0 |
| Borttagen sensitive_name-spärr |1 /0 |
| Borttagen symlink-spärr |1 /0 |
| Filstorlekstak höjt en byte |1 /0 |
| Antalstak höjt en fil |1 /0 |
| Totalstorlekstak höjt en byte |1 /0 |
| Trädposttak höjt en post |1 /0 |
| execution_authorized satt till true |4 /0 |

Aktuell PR-CI och Claude-områdeskvitto återstår före merge. Full lokal
repo-/DB-/Docker-/UI-svit har inte körts av detta pass.

## Nästa avgränsade steg

1. Oberoende review och CI på slut-SHA; Claude får exakt diff, inte ett påstått
   startkvitto. Bevara pågående cloud/DB/UI-filscope i andra PR:er.
2. Claude levererar det redan beställda kontrollkontraktet i egen PR. Återbruk
   av103/105 och befintliga budget/leaseportar prövas; inget dubbelt minne eller
   separat reservationssystem byggs.
3. Efter fryst kontrakt: adapter som verifierar repo/commit/tree, läser med
   faktiska bytegränser, kontrollerar blobhash och filtrerar innehåll före
   modell/logg. Ingen install/script/extern URL får följa av repo-innehåll.
4. Lås nulägeskvitto/riskevidens till arkitektpaketets identitet. Verklig
   runtimeacceptans krävs; detta komponentprov räcker inte.

Inga Zeus-modell-/researchköp, hemlighetsläsningar, SQL-installationer,
workflow-/flaggs-/budgetändringar eller nya produktstarter utfördes.
Utvecklingsplattformens och CI:s faktiska kostnad är inte uppmätt här.
