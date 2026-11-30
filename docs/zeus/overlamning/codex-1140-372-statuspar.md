# Överlämning: #1140 / migration 372

- Mål: skilda fakta för teknisk körstatus och accepterat resultat i fyra steg-tabeller.
- Gren: `codex/1140-372-statuspar`
- Bas: `935ed200c786a9e1ba079d21802383b8d2ed59b9`
- Gjort: schema, sammanställare, läsvy och statiska prov för de fyra falskt gröna fallen.
- Nästa: PG16 med produktionens baslinjerad/triggers, fristående granskning, CI, drift-ja med sha256.
- Beroende: installeras efter 370 och 371.

- Senaste main intagen. Provkedjan behåller 373 och kör 372 med driftlik bas efter 367.

- 30 november: `main` intagen med båda provvägarna för 370 och 372. PostgreSQL 16 med 370 och 371 gav självtest 2/2 samt grönt beteende- och återställningsprov för 372. SQL-filen är oförändrad. Fristående granskning och GitHub CI återstår.

- Efter att 382 mergades togs main in igen. Driftposterna för 382 och 372 finns kvar, och den isolerade provbasen använder main:s definition av migrationsordningen. 372 väntar på 371 för drift.

- Fristående granskning av `e5ce6943`: baslinjen följer nu beslutsordningen från 331, slutordern kan godtas med komplett aktuellt 376-kvitto, och det isolerade provet kräver 371 först. PostgreSQL 16 med den rättade 371 och 376 gav 2/2, grönt beteendeprov och återställning. SQL ändrades och behöver nytt drift-ja efter granskning och CI.

- Omgranskningen fångade adress med avslutande snedstreck. Vyn jämför nu normaliserade adresser och PostgreSQL 16-provet prövar en sådan adress med 376:s faktiska kvittobedömning. Beteendeprovet, självtestet och återställningen gick igenom.

- 371 är mergad. Synken med main behåller både 371:s beteendeprov och 372:s statusprov i samma driftlika kedja. 372:s migrations- och återställningsfiler är oförändrade vid synken.

- 30 november: tog in main på `b524bbd7` med merge-commit. 375:s historiska bas hoppar över 372, som behöver 376. Hela `rollogg_375.sh` gick igenom lokalt på PostgreSQL 16, inklusive nattpass, 34 mutationer och återställning. Båda 372-filerna matchar fortfarande drift-ja:s SHA-256.
