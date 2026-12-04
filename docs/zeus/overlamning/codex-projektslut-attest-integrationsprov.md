# C7 Integrationsprov från 397 till 143

## Ägare och revision

Codex bygger provet och Claude är reserv. Grenen `codex/projektslut-attest-integrationsprov` är staplad på #1257 `13c62caa32fef59115d3fc27b4ee62cf92da1019`. [Öppen reservation](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-7343726811) · [Ägaruppdrag #1243](https://github.com/Carneteg/Project-Zeus/issues/1243)

## Körning

Provet använder samma lokala PostgreSQL 16-bas, frysta 390-beroende och startkommando som för #1257. När basen saknar 390:s källor används det befintliga `ZEUS_390_DEPENDENCY_ROOT` med de hashvärden som 392-provet kräver. Leverantörssvar och granskarens omdöme är syntetiska. Modeller och externa tjänster anropas aldrig från provet.

```sh
sh tests/db/projektslut_verifierare_392.sh "$ZEUS_TEST_DB"
ZEUS_C7_KRAV_KONSUMENT=1 sh tests/db/projektslut_verifierare_392.sh "$ZEUS_TEST_DB"
```

393-köraren provar först en ogiltig fixturmarkering i en egen session på samma kastbara databas. PostgreSQL stoppar före provtransaktionen med `C7_143_PROVBAS` och psql ger en felkod. Samma skydd gäller vid fel databasnamn, saknad fixturmarkering eller en befintlig Supabase-migrationshistorik.

För det beställda projektet hämtar provet 394:s tidigare releaseobservation genom 397-uppgiftens främmande nyckel. Det jämför 397:s projekt, ärende, granskningsuppgift, bindning, provdigest och hela releaseobjektet med 394:s kvitto. Avvikelsen stoppar före den syntetiska granskningsuppgiften med `C7_143_RELEASEBINDNING`.

Ordinarie körning kontrollerar leveransgränsen och skriver ut öppna förvillkor med namn. Den verkliga 397-raden innehåller fem frysta kriterier, två byggarfamiljer och samma release-SHA i Git- och releasebeviset. 143 avvisar både granskning och frysning på det färdiga underlagsuppdraget. Den ordinarie 143-sparfunktionen godkänner syntetisk referens med annan familj och fem bedömda kriterier på en separat, lokalt tagen uppgift. Projektets leveransläge och alla granskningsrader återställs efter provet.

Konsumentläget ska ge felkoden `C7_143_KONSUMENT_SAKNAS` så länge de två förvillkoren reproduceras. `C7_143_BYGGARFAMILJ` visar att 143:s sparfunktion endast jämför den egna uppgiftens leverantörer. `C7_143_KRAVTACKNING` visar att samma databasfunktion inte kontrollerar att varje fryst kriterium är uppfyllt. Den äldre Python-vägen har en separat kriteriekontroll. Resultatet gäller den saknade konsumenten mellan uppgifterna. En syntetisk referens visar vad 143:s databasfunktion lagrar, och lämnar produktens sakkrav och leverans öppna. [143:s sparfunktion](https://github.com/Carneteg/Project-Zeus/blob/5bc82bded2ab5d138514791a3a0d432e2b6a399f/supabase/migrations/143_projekt_tillagg.sql#L905-L935) · [Pythonkontrollen](https://github.com/Carneteg/Project-Zeus/blob/5bc82bded2ab5d138514791a3a0d432e2b6a399f/granskning.py#L174-L196)

## Följande leverans

Codex bygger den separata 143-konsumenten enligt överlämningen i #1257. Den behöver styrkt byggproveniens och avslutat granskarbevis från annan normaliserad familj, samma 397-bevis och aktuella arbetsanspråk, oförändrad release samt fullständigt observerade kriterier. Fortsätt med ett prov genom den faktiska konsumenten där samma eller okänd familj, ändrad release, gammal claim och ofullständiga krav lämnar 143 oförändrad. Ett styrkt fall med annan familj ska kunna nå den ordinarie attesten på samma release. Det nya arbetet behöver egen reservation för de berörda databas- och produktionsfilerna. [Handledning för nästa byggare](https://github.com/Carneteg/Project-Zeus/pull/1257#issuecomment-7343516871) · [397-överlämningen](https://github.com/Carneteg/Project-Zeus/blob/5bc82bded2ab5d138514791a3a0d432e2b6a399f/docs/zeus/overlamning/codex-projektslut-kravunderlag.md#L15)

Senast uppdaterad 2026-12-02 av Codex. Den historiska andelen byggorder godkända på första försöket var 8 av 35 i Tobias protokoll den 28 november. Detta lokala prov mäter ingen aktuell andel. [Ägarprotokoll](https://github.com/Carneteg/Project-Zeus/blob/5bc82bded2ab5d138514791a3a0d432e2b6a399f/docs/zeus/AGARBESLUT.md#L177)

## Integration den 4 december

#1257:s fristående granskade `13c62caa32fef59115d3fc27b4ee62cf92da1019` är integrerad. Den ordinarie provwrappern sammanfördes utan konflikt och behåller den tidigare granskade testlogiken. Utöver denna överlämning är PR:ns tre filer byteidentiska med tidigare godkända `f85e33397d2697c1c89763302d1d0a8adb822875`. Lokala riktade Pythonprov och skalsyntaxkontroll har körts; ny native PostgreSQL-körning görs inte här och full obligatorisk CI krävs på slutrevisionen. Fristående granskning följs på exakt head. Bas och utkast behålls tills #1257 är verifierat mergad. Inga produktionsobjekt skrivs eller aktiveras.
