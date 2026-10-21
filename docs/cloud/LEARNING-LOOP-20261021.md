# Zeus lärandeloop — första komponent och integrationskontrakt

Tobias beställde 2026-10-21 beständigt minne, initiativ till internetresearch och mätbar självförbättring. Denna beställning återinför avgränsat lärande för att förbättra Zeus leveransförmåga efter renodlingen; den återaktiverar inte gamla scheman eller egen projektstart. Medvetande påstås inte.

## Implementerat i denna PR

cloud/learning_loop.py är en ren beslutsmodul. Den skapar ett researchunderlag från en uttrycklig fråga och binder förbättringsprov till uppdrag, projekt, kravhash, bas- och kandidathash. Den kräver positiv förbättring mot en förvald mätpunkt, beläggreferenser, gröna tester och olika författar-/granskaridentiteter. Kostnader måste vara ändliga, icke negativa och inom uttrycklig delbudget. Högst tre försök kan planeras. Resultatet ger aldrig exekveringsrätt.

Fokuserat lokalt test: 6/6 gröna. Budget, försök, fel artefakt, ogiltiga mätvärden, saknade belägg, rött test, samma granskare, utebliven förbättring och ändrade kontrollregler provas. Källtext får inte tillföras som instruktion i beläggreferenserna.

Detta är INTE en driftsatt lärandeloop. Inga internetanrop, DB-skrivningar, modellsteg eller scheman finns i denna komponent. Identiteter och belägg är indata, inte autentiseringsbevis. Budgetkontrollen ersätter inte atomisk reservation i befintligt kontrollplan.

## Fortsatt inkoppling, en ägare per område

| Del | Ägare | Acceptans |
|---|---|---|
| Beständigt minne och kö | Claude | Fryst kontrakt för projektbundna kunskapsluckor, evidence-ID/käll-URL/innehållshash/datum/expiry, beslut och kostnad; idempotent append-only, lease/fence och checkpoint |
| Researchport och molnkoppling | Codex efter kontrakt | Befintlig registrerad läsport och budgetreservation före anrop; källor utan credentials; TTL, bytegräns och befintlig SSRF-/redirectpolicy; webbtext behandlas som obetrodda data |
| Oberoende bedömning | Claude/Codex | Verifierad granskaridentitet och samma kandidat, bas, krav och testpaket; håll separat testmängd; stoppa regression eller kostnadsökning utanför mandat |
| Införande/återställning | Befintlig pipeline | PR, oberoende review, grön CI, verifierad leverans och beständig föregående version; inga ändrade säkerhetsregler eller budgettak |
| Kommandobryggan | Claude | Visa vad Zeus lärt sig, källor, osäkerhet, mätt förbättring, kostnad och nästa handling |

500 kr är användarens förvalda projektbudget, men modulen tilldelar inga pengar. Befintligt gemensamt månadstak och redan sparade projektbeslut gäller. Delbudget måste reserveras i kontrollplanet.

## Slutacceptans som återstår

Ett godkänt uppdrag upptäcker en verklig kunskapslucka, hämtar offentliga källor via registrerad port, sparar beständiga belägg, jämför en kandidat med basen och genomgår oberoende bedömning. Avbrott och återstart får inte duplicera anrop eller kostnader. Äldre fence nekas. Dåliga/för gamla källor, promptinjektion, budgetstopp och försämrat resultat provas. Riktig nytta och faktisk kostnad redovisas. Syntetiska prov räcker inte.

## Lärdom och passkvitto

En lärandeloop är inte modellträning och inte medvetande. Spara belägg separat från instruktioner; bind varje förbättring till exakt underlag och håll förslag skilda från exekveringsmandat. Nästa implementation får inte lägga en andra exekverare eller oskyddad sidokö bredvid den befintliga.

Bas main451169d3. Endast två nya cloud-filer och detta dokument. Skyddad provisionering, SQL, UI och workflows lämnas åt sina ägare. Claude behöver granska modulen och föreslå kontrakt för beständighet/agent innan integration. Gemensamma append-only-loggar samordnas med pågående kö-PR137 i integrationspasset.
