# Nattester: avgränsad stabilisering 2026-10-21

Bas: main `356b531b5a958533cdbb6ba9785d34f02560ec1f`. Produktionslogg: 2026-10-21 02:15 UTC. Endast kod och testförberedelse; ingen installation eller ändring av verkliga projekt.

| Fel | Belagt | Rättning |
|---|---|---|
| Fem rollsviter röda | PostgreSQL nekar SET ROLE under den gamla SECURITY DEFINER-köraren. Direktanropen i CI saknar just denna ram. | Ny cron-entrypoint med SECURITY INVOKER. Den är inte anropbar av public/anon/authenticated/service_role. |
| Besöksprovet: agent_reports.content NULL | Rapporten använder zeus_agare_projekt_forbrukat, som returnerar NULL utan ägar-JWT. SQL-konkatenering gör md NULL. | Läs zeus_projekt_forbrukat inom rapportens redan existerande SECURITY DEFINER-funktion. |
| Budgetprov: uppdrag trots förbrukat | Testet kräver att GLOBAL dispatcher skapar0uppdrag. Andra projekt kan vara körbara. | Kör dispatcher, kontrollera endast det egna projektets pending-uppdrag. Kräv sedan exakt60 i ägarvyn, inte NULL-känslig <>. |

## Avgränsningar

Gamla zeus_kor_sjalvtester och dess workergrants bevaras. Den nya nattfunktionen kopplas endast till befintligt cronjobb vid installation145. Ingen ändring av produktionsbudgetar, modellåtkomst, databasroller, produktkrav, byggkö eller historiska loggar. Befintliga tabell-/funktionsrättigheter består; ny nattfunktion är owner/cron-only.

145 genererades först med Supabase CLI2.121.0 (`migration new nightly_selftests`) och numrerades sedan enligt repots tresiffriga mönster.143/144 i WIP129 rörs inte.

## Verifiering

- Lokalt: shellsyntax och exakta kodförändringar kontrollerade.
- PostgreSQL finns inte lokalt. Ingen lokal databaskörning eller branch/driftkvittens påstås.
- Ny tests/db/nightly_selftests.sql körs automatiskt av befintligt obligatoriskt Postgresjobb efter vanliga självtester.
- Testet skapar en separat projektfixture som får redispatchas och en verklig SECURITY INVOKER-rollprobe.
- Nattens riktiga entrypoint måste köra alla prov och logga utan röda resultat.
- Portfölj, uppdrag, byggen, mandat och inställningar ska vara byte-/JSON-identiska före och efter körningen; samtliga fixtures och nya loggar rullas tillbaka.
- Kontrollera verkligt PostgreSQL16-CI och full regressionssvit på exakt sluthead. Full produktionsportfölj/torrkörning återstår efter merge och enligt SQL-regeln.

## Nästa steg

Claude områdesgranskar exakt head och befintlig budget-/rapportsäkerhet. Efter grön CI och review kan PR mergas. Installation sker först enligt huvudregel för mergade migrationer, med tillåten branch/torrkörning, SQL-hash, självtester och advisorgranskning. Tidigare röda nattloggar skrivs aldrig om.

Ingen riktig produktleverans, kontinuerlig drift eller full pilotacceptans följer av denna rättning.

## Granskning och återställning

Claude godkände SQL och tester på 3d4f5be5872547fd935a5a0bdc32c3803eaf4b7d utan blockerande fynd (PR135, kommentar6307866461). PG16 CI39541628066: nattentrypoint73sviter,462/462testfall. Synken efter #111 ändrar endast dokumentation; SQL och tester är identiska.

Före installation ska SQL-regelns branch/torrkörning, hash och självtester verifieras. Efter installation kontrollera:

```sql
select command from cron.job where jobname = 'zeus-sjalvtester';
```

Kommandot ska vara select public.zeus_kor_sjalvtester_natt(). Kontrollera också SECURITY INVOKER, approllernas nekade EXECUTE och advisorresultat.

Återställning vid fel, som en separat kontrollerad driftåtgärd:

```sql
select cron.schedule('zeus-sjalvtester', '15 2 * * *', 'select zeus_kor_sjalvtester()');
drop function public.zeus_kor_sjalvtester_natt();
```

Återinstallera vid behov endast den tidigare funktionsdefinitionen för zeus_projektrapport_skriv från091 och zeus_selftest_projektbygge från082 med bibehållna signaturer och ACL:er. Kör inte hela historiska migrationer blint. Kontrollera cronkommandot, ACL:er och tidigare självtester igen. Den gamla köraren återinför de tidigare kända nattfelen; återställning är därför en tillfällig reservväg, inte en lösning. Ingen budget, projektdata eller gammal logg ska skrivas om.

Icke blockerande förbättringar från granskningen (separat uppföljning): rapportavrundning till två decimaler och extra RESET ROLE i köraren efter varje svit. Ingen av dessa har smugit in i den granskade SQL-koden.
