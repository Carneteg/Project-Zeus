# Autonom lösning före blockerad

Status: granskningsbar kontrollplanskomponent. Inte driftaktiverad och inte i
sig bevis på en obemannad worker.

## Ägarmål

Zeus ska inte ge upp vid första felet. För varje konkret problem ska den:

1. klassificera orsaken och läsa tillgängliga bevis;
2. rangordna registrerade lösningar efter sannolikhet;
3. utföra den bästa tillåtna, reversibla lösningen;
4. verifiera den faktiska efterregeln;
5. prova en annan lösning om den första bevisligen saknade effekt;
6. rapportera blockerad först när ingen tillåten lösning återstår.

`cloud/autonomy_resolver.py` genomför denna beslutskedja utan modellstyrd
behörighetseskalering. Exekveraren och verifieraren injiceras av en betrodd
adapter; fri text får aldrig lägga till en åtgärd i lösningskatalogen.

## Oförhandlingsbara gränser

Full autonomi gäller inom ägarens versionsbundna mandat. Följande är hårda
stopp, inte problem som Zeus får kringgå:

- olaglig eller förbjuden handling;
- säkerhetsgrind eller krav på en ny/rå hemlighet;
- saknad behörighet, nytt köp eller överskriden global budget;
- irreversibel produktionsåtgärd utan det uttryckliga beslut kontraktet kräver;
- osäker extern effekt efter ett försök.

Om en förbjuden kandidat och en säker kandidat finns väljer Zeus den säkra.
Saknas säker kandidat visas den exakta spärren och nästa förutsättning.

## Försök och bevis

- Högst två normala försök per problem/steg.
- Samma lösningsnyckel får aldrig provas två gånger.
- Okänd extern effekt parkeras för avstämning; ingen blind retry.
- Ett lyckat anrop räcker inte. `resolved` kräver separat efterverifiering.
- Varje försök bär lösningsnyckel, känd effekt, verifieringsutfall och bevis.
- Budget kontrolleras före valet och kostnaden dras innan nästa kandidat väljs.

Deterministisk ordning är högst konfidens, lägst kostnad, stabil lösningsnyckel.
Det gör checkpoint/återstart reproducerbar och hindrar en modell från att välja
en mer riskfylld åtgärd genom formulering.

## Införandegrind

Komponenten får kopplas till en runtime först när varje åtgärdstyp har:

- registrerad capability och en skrivägare;
- definierad reversering eller bevisat oförändrat externt tillstånd;
- atomisk budgetreservation när kostnaden är större än noll;
- specifik efterverifiering och beständig attempt/checkpoint;
- oberoende review och grön exakt-head CI.

Det befintliga molnväcknings-, fencing- och publiceringskontraktet gäller
oförändrat. Denna komponent skapar inga nya rättigheter, secrets, scheman eller
produktionsskrivningar.
