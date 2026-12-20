# Separat månadstilldelning för företagsradar

Gren: `codex/kommunradar-month-budget-20261220`. Byggare Codex/OpenAI. Risk: budgetspärr, C-lista. Inga driftändringar, hemligheter, tilldelningar eller betalda anrop ingår i denna kodändring.

490 återanvänder 488:s privata liggare och globala bokföring. Ett separat ändamål skiljer månadskörningen från engångsprov. En unik projekt/månad-post kan inte återställas genom återkallelse, stängning eller ny begäransnyckel. Stockholms månadsskifte ger utgångstid. Okänd kostnad behåller reservationen även efter utgång. Edge får inte utfärda en tilldelning; bara ägaren får det. Ingen automatisk förnyelse byggs. Återställningen vägrar efter första månadsrad och tar aldrig bort revisionsdata.

Privat ägarunderlag: [Zeus-private #15](https://github.com/Carneteg/Zeus-private/pull/15), ännu inte mergat. Det konkreta beloppet är ett beslutsförslag, inte ett fabricerat ägarcitat. Ägarprotokoll, versionsbunden oberoende granskning, CI, G0 och drift-ja krävs innan aktivering. Ingen DRIFT_JA-post skapas här.

Verifiering hittills: 202 Pythonprov, varav ett befintligt miljöberoende prov överhoppat; 299 Site-prov godkända och Site-bygge godkänt. Isolerad riktig PostgreSQL 16.16: 488 och 490 SQL-fixturer samt två samtidiga anslutningar godkända. Verktygsmiljön saknade systemets PostgreSQL-klienter; tillfällig psycopg-klient drev oförändrad SQL mot portabel PG16.16. Standardverktygen psql/createdb/dropdb används i CI, som ska verifiera samma filer innan merge. Testfixturer är syntetiska, aldrig skarpa leveransbevis.

Site-kandidat: källcommit `b5e2b33` (ej publicerad). Den verifierar `foretagsradar` för kön och `foretagsprov` för manuellt företagsprov, även om kopplingen skulle ändras mellan kökontroll och anrop. Lokal kostnadsreservation och status följer samma månad som tilldelningen. Kostnadstaket 0 visas som stoppad betald AI. Befintliga anropsgränser ändras inte.

Nästa steg, Codex: oberoende granskning på exakt sluthead, CI-kvitto, faktisk verifiering av befintligt separat Simployer-prov. Claude granskar budgetrisk och driftsätter först efter grön kedja och Tobias versionsbundna ja. Tobias äger beloppsbeslutet och drift-ja. Även efter godkännande måste en riktig reservation utfärdas och läsas tillbaka innan Site-aktivering.
