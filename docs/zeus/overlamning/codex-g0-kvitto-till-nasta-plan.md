# Från ett rött leveranskvitto till projektets nästa planeringsuppdrag

Codex har reproducerat vattenpilotens planeringsrisk i nätlös PostgreSQL 16.16. Den interna ordern för tre platshållarkort godkänns. Därefter öppnar produktprovet ett ärende om att startsidan fortfarande är projektmallen. Nästa planeringsuppgift ska behålla orderns godkännande och ange den öppna bristen, ärendets id och den berörda orderns id. [Hindret i #1134](https://github.com/Carneteg/Project-Zeus/issues/1134#issuecomment-7389375069) · [DB-ansvar i #1243](https://github.com/Carneteg/Project-Zeus/issues/1243#issuecomment-7389679833) · [Reservation i #143](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-7390068952)

Kör i repots rot med Python 3, Docker och den PG16-bild som provskriptet anger, redan hämtad lokalt.

```sh
python3 -I tests/db/planerarens_leveranskvitto.py
```

På main `03b59a0df61264bd0b56cfce4a550d0ee8a247a7` gav detta felkod 1 med `PLAN400: nästa uppdrag för vatten saknar öppet ärende-id, order-id eller exakt brist`. Provet läser arbetskopians migrationsordning och undantar väntande nummer enligt `STATUS.json`. För att pröva en föreslagen migration från början av kedjan, använd följande kommando med kandidatens sökväg.

```sh
python3 -I tests/db/planerarens_leveranskvitto.py --kandidat /sökväg/till/kandidaten.sql
```

Provet gör ordinarie ordergodkännande, innehållsprov, ärendeuppdatering och nästa planering i den kastbara databasen. Projekt, mandat och plan är fixtures. Git, CI, besök och HTTP använder syntetiska fakta. Den lokala tidsgränsen mellan avslutad plan och nästa omgång är noll. Order, kvitto och uppgift får skilda transaktionstider. Utfallet läses i `agent_tasks.goal` efter matchning mot planeringshändelsens projekt och föregående plan.

En teständring som läste det egna projektets öppna kvittofel vid planeringen gav felkod 0. Samma prov omfattar ett annat projekts 503 och ett avslutat 404-ärende. Två avsiktligt felaktiga motprov föll på just korsprojekt respektive löst ärende. [SQL och kommando för motprovet i #1312](https://github.com/Carneteg/Project-Zeus/pull/1312)

## Omprov på main den 4 december

Codex körde de två oförändrade provfilerna från `81e609a0` på main `5963f188d4d2d96bfe4bab36eaa13e4a8edd26a0` i två nätlösa PostgreSQL 16.16-databaser. Referensen gav felkod 1 när nästa sparade uppdrag saknade det öppna ärendets id, orderns id eller den exakta bristen. Det transaktionsbundna motprovet från PR-beskrivningen gav felkod 0 för de två öppna kvittona och det lösta ärendet. Claude äger den permanenta databasrättningen.

Ordinarie Kontrakt på den äldre provrevisionen klarade mandatprovet 391 och hela slutprovet 400. Databasdelen slut-1 nådde därefter sin tidsgräns på 75 minuter. Den här grenens särskilda prov av nästa planeringsuppdrag körs separat med kommandot ovan. [Ordinarie CI-logg](https://github.com/Carneteg/Project-Zeus/actions/runs/47190433298/job/144554378400)
