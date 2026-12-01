# Felrapport 385: G0 stannade vid idéintaget

Datum: 2026-12-01. Rättning: migration 385 och `worker_v1_2.py` på grenen `claude/g0-agaruppdrag-en-mening`.

## Vad hände

Tobias lämnade en idé på en mening via Kommandobryggan → Idéer → Ny idé (`egen_ide.txt`, 100 byte): "Bygg en sida som visar dagens vattenstånd och badtemperatur vid tre svenska badplatser, med prov." Underlaget blev `ofullstandigt` med saknas = {efterfragan, intaktsmodell, konkurrenter, kostnad, risker, stoppvillkor}, fast agenten själv skrev utkast för alla sex fälten. Inget idékort skapades, ingen fråga kom i beslutskön, och G0 stod still.

## Varför

Tre ställen krävde belagd efterfrågan för ägarens eget uppdrag, i strid med ägarbesluten 2026-11-24 och 2026-11-28:

1. Uppdragets mål (`zeus_ide_underlag_skicka`, 110) sa att agenten skulle anropa `idea_incomplete` när belägg saknades.
2. Workerns `UTKAST_INSTRUKTION` sa samma sak.
3. Idékortsgrinden `zeus_ide_kort_fel` (126), som `zeus_ide_skapa` (148) använder, nekade en tom efterfrågan. Även vägen `[KOR_ANDA]` ("efterfragan får vara en tom lista") nekades därför av databasen.

Granskningen av rättningen hittade två följdfel till: kontraktet `zeus_ide_status.row` krävde minst en efterfrågan. Ett kort med tom efterfrågan hade därför gjort att Kommandobryggan inte kunde läsa idéflödet alls. Dessutom sa frågan till rådet (`zeus_ide_fraga`) "rekommendera inte KÖR" för ett sådant kort.

## Varför det inte upptäcktes tidigare

- Ägarbesluten 2026-11-24 rättades i fasgrinden (357) men inte i idéintaget. Ingen genomgång gjordes av alla ställen där efterfrågebevis krävs.
- Proven för idéintaget (111, 113, 122 och 182 samt `tests/test_ideunderlag.py`) prövade att ett kort *utan* belägg nekas och att ofullständigt fungerar. Det var det gamla, avsiktliga beteendet. Inget prov körde ägarens väg hela vägen, från en mening till beslutskön.
- `[KOR_ANDA]`-instruktionen och databasens kortkrav provades var för sig, aldrig tillsammans, så motsägelsen syntes inte.
- Klientproven använde bara kort med minst ett belägg, så kontraktets `minItems: 1` prövades aldrig mot ett kort som databasen kan skapa.

## Vilka prov som nu fångar det

- `tests/db/agaruppdrag_385.sh` och `tests/db/agaruppdrag_385.sql` (slutprov 385 i `tests/db/selftest.sh`) kör ägarens underlag på en mening genom de riktiga funktionerna. Kortet skapas med Zeus antagande, underlaget blir `ide_skapad`, och rådslaget får frågan med ägarbeslutet och antagandena. Idén hamnar i `vantar_godkannande` utan projekt, mandat eller ny ägarfråga. Bevakningen, ägarens formulär och kort utan nyckeln efterfragan nekas som förut. Gröna självtester förblir gröna, och återställningen ger före-lägets schema.
- `zeus_selftest_agaruppdrag_385()` (8 delar) i drift.
- `tests/test_ideunderlag.py`: ett underlag med bara saknade affärsfält blir inte ofullständigt, och en tom efterfrågan skickas som `[]`. Före 385 markeras underlaget som förut.
- `sites-admin/test-ideas.cjs` och `sites-admin/test-v3-ideer.cjs`: en rad med tom efterfrågan och `antaganden.efterfragan` följer kontraktet och visas under Belagd efterfrågan.
- `tests/test_migration_385.py`: de ersatta funktionerna är ordagranna utom de angivna raderna, och återställningen ger 148, 110 och 126 tillbaka.
