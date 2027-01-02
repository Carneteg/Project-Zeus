# Isolerad 482 på 541 för #1631

Basen är `6a0de3bbf3360f5aa80079c88ab35dd57f51c03c`. [Ägarbeslut](https://github.com/Carneteg/Project-Zeus/issues/1243#issuecomment-8309749052) och [bevisregler](https://github.com/Carneteg/Project-Zeus/issues/1631#issuecomment-8309483152).

Kör med befintlig PostgreSQL 16 i PATH som vanlig Linux-användare från reporoten på ren kandidat.

```sh
git rev-parse HEAD
git status --porcelain
python3 -I -B tests/isolated_1631/run.py
```

Endast run.py ska köras. Den skapar ett tillfälligt kluster med privat Unix-socket utan TCP och tar bort klustret efteråt. Varje fall körs i en egen återställd transaktion. Kräv exit 0 och alla OK. 482.sql är provkod utanför migrationskedjan.

## Vad kontrolleras?

- Verklig ordergräns från 185, parsning ur 400 och 437, ersättningskontroll från 400, rollpaket från 452 och 541 med 541:s tre självprov. Källås före och efter ändring för underlag, rollpaket, väckning och kontroll. Full text före radval. För stort uppdrag stoppas före avkortning.
- 415 väcker QA och får tillbaka ett syntetiskt svar via statusbytet till completed. Dess svarstrigger, kontroll, provtabell och skrivskydd körs. 482 lägger till radkontroll och låser order, plan, kvitto och provbindning vid sparande. Ett nekat svar ger inget produktomdöme.
- K1–K5 hämtas från qa_matning.fixture. Endast rotmätning för stödda QA-fält. K6 och K10 använder kravbevis.markorer, K7 ett webbprov, K8 ett flöde, K9 ett prisantal. Ett saknat bevis redovisas med den egna orderradens nollbaserade sökväg och orsak. Markören har inget negativt läge. Ett separat produktfel kräver eget bevis.
- Testerna ändrar bland annat position, källa, värde, id, mätbortfall, gräns, flödessteg, versionskedja och aktuell plan. K10 är längre än 300 tecken. K11 prövas vid orderinmatning.

## Tillitsgräns

Provbindningen är en separat betrodd syntetisk indata per order och uppdrag före svaret. Den fryser order, provkrav, kvitto, publicerad SHA och radobservationer. Den simulerar uppgifter som nuvarande kvitto ensamt inte styrker, bland annat uppmätt sökväg, utförda steg, reproducerbart produktfel, granskad provfil och Git-träd. Saknad versionsbindning nekar bedömningen. Ett okänt mätresultat tillåter enbart redovisat bortfall för den raden.

Plan och order skapas ur 185, leveranskvitto ur 376. run.py läser även tabelländringarna ur 187, 207, 209, 230, 250, 327, 383, 418 och 466. Bygguppdraget är en lokal projektion av agent_tasks med kravversion och kravhash ur 143. Båda jämförs med provbindningen via orderns task_id och projekt vid läsning och skrivning. last_commit är den main-version bygget läste före start. Den skiljer sig i provet från både granskat head och merge. Adressen är en fiktiv sträng som följer 376:s format och aldrig anropas.

Ett uppmätt värde som strider mot radbindningen ger ett nekat svar med radens konflikt. Detta gäller även om QA försöker redovisa bortfall. En utebliven webbläsare eller en prisnolla utan styrkt räkning kan fortfarande ge okänt. Gränsen för 415 prövas vid 16 000 och 16 001 tecken.

Övriga tabeller är lokala projektioner. Tabellernas fullständiga triggerkedja ingår inte. Exempelvis simuleras ett utbytt kvitto direkt i en återställd transaktion utan 376:s ändringsspärr. Provkravsinsamling, rolltransport, ärenden, loggning och behörighetskontext har stubbar. Inga verkliga modell-, Git-, webbläsar- eller leveransanrop ingår. Provet täcker inte övriga migrationer, samtidiga nya försök, externa behörigheter, produktionsinstallation eller en verklig kundorder. En framtida inkoppling behöver betrodd insamling av provbindningen och separat granskning av hela kedjan inklusive 415/423:s ordinarie självprov.


## Klarkrav före verklig inkoppling

1. Zeus måste först kunna samla in och frysa betrodd provbindning före QA, oberoende av modellens svar. I dag saknas den insamlingen. Utan bindning nekas även ett ärligt ofullstandigt. Två nekade försök för samma kvitto leder till ett ärende.
2. Besluta och prova en särskild hantering av äldre kvitton utan bindning innan grinden aktiveras. Bevara historiken och tillskriv aldrig äldre kvitton bevis som saknas.
3. Begränsa frysningen till de fält som identifierar leveransen och dess bevis. I denna isolerade kandidat jämförs ännu hela ordern och kvittot via to_jsonb. Även en titeländring kan därför göra underlaget obundet. Prova före inkoppling att redaktionella ändringar tillåts medan utbytt leverans, ändrade krav och fel version stoppas.
