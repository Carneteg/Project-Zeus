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
- En osäker katalogpost som aldrig körts blockeras med tydlig avvisningsorsak;
  den parkeras inte eftersom ingen extern effekt behöver stämmas av.
- Ett lyckat anrop räcker inte. `resolved` kräver separat efterverifiering.
- Varje försök bär lösningsnyckel, känd effekt, verifieringsutfall och bevis.
- Budget kontrolleras före valet och kostnaden dras före exekveringscallbacken.
- Ett undantag från exekveraren blir ett enda parkerat försök med okänd effekt.
  Ett undantag från verifieraren blir känt men overifierat; inget undantag får
  bli en osynlig blind retry.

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

## 2026-10-22: samordningsgranskning och replay-rättning

Den aktuella stoppregeln prövas före historiskt lyckat försök. Både aktuell
och tidigare oklar extern effekt hindrar `resolved`, även om ett annat
försök har lyckats. Ett verifierat försök måste ha lyckats, ha känd effekt
och icke-tomt bevis. Kostnad, budget och konfidens måste vara ändliga
Decimal-värden; Infinity, NaN, saknat värde och fel typ nekas före callbacks.

Fokuserat red/green-bevis: originalet på `fc1b4b9f` klarade sina 16 prov.
Åtta nya testmetoder gav 16 assertionfel och 12 typ-/decimalfel på originalet
(flera negativa subfall per metod); efter rättningen är samtliga 24 gröna.
Nollbudget med nollkostnad och exakt kostnadsgräns förblir tillåtna.

Detta är inte full runtimeacceptans. Följande kvarstår som blockerare för
inkoppling, och får inte döljas av komponentens gröna tester:

- `Attempt` binder ännu inte projekt, problemversion, kravhash, mandatversion,
  run/attempt och aktuell lease/fence. Betrodd adapter måste kontrollera
  denna tuple före återbruk; en fri `verified`-flagga är inte ett kvitto.
- `remaining_budget_sek` är bara ett lokalt urvalsunderlag, inte en atomisk
  reservation. Befintlig DB-port måste reservera före en betald callback,
  binda reservationen till försöket och avstämma faktiskt utfall efteråt.
- Exekveringsavsikt måste journalföras före effekt. Timeout, processavbrott
  och undantag i execute/verify måste ge beständig avstämning, aldrig blind
  omstart. Den rena komponenten fångar callback-undantag fail-closed men
  implementerar inte en beständig journal.
- Efter misslyckad verifiering kan en extern effekt redan finnas. Införande
  kräver separat bevis om effektfrihet eller verifierad reversering innan
  nästa kandidat; `succeeded=False` ensamt är inte det beviset.
- Nuvarande katalogval är inte behovsstyrd research, uppfinning av nya
  lösningar eller bevisat kalibrerade sannolikheter. Kandidatgenerering och
  experiment kopplas senare via befintligt lärandekontrakt, med fryst benchmark.

Se [samlad integrationskö](../build-orders/ZEUS-AUTONOMI-INTEGRATION-20261022.md).


