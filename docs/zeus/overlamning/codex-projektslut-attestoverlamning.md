# Projektets överlämning till releasegranskning

När 392/393 registrerar ett aktuellt `produktprov_klart` skapas ett granskningsuppdrag i `agent_tasks`. Både produktprovets exakta digest och den oförändrade 390-bindningen identifierar uppdraget. En gammal positiv sparning kan hämtas upp av samma ordinarie verifierare genom ett idempotent köanrop. 394 kontrollerar det aktuella projektets pilot, plan, mandat, nödstoppsläge och registrering för mottagarbevis vid överlämning och igen vid mottagarkvittens.

Ordinarie uppdragskö lämnar arbetet till en worker med den särskilda granskarkapaciteten och den befintliga lästoken `VERCEL_READ_TOKEN`. Mottagaren tar i en annan uppgift en ny, direkt läsobservation av aktuellt team, projekt, repo, commit och deployment. Tjänstrollen är samma betrodda behörighetsnivå som i 392/393. Den faktiska kön, claim-identiteten och claim-tiden skiljer mottagning från tidigare produktkörning. Leveransdata eller browserhändelser från den gamla provrapporten räcker inte som observation i mottagaren.

Granskningsuppdraget har noll modellbudget. En tillfälligt otillgänglig leverantör eller bindning går tillbaka till ordinarie kö med avgränsad väntetid. Efter tre försök, eller om observationen tydligt inte kan styrka releasen, får uppdraget ett synligt hinder. Processavbrott kan fångas upp av workerns befintliga startåterhämtning. En gammal claim kan inte slutföra arbetet. Kvitto och uppdragsstatus sparas tillsammans, så ett tappat svar kan spelas om.

En positiv releasegranskning lämnar produktens öppna 390-ärende kvar. Den skapar ingen rad i `zeus_granskningar`, fryst kravbindning, kvittens eller status för faktisk leverans. För redan publicerade molnprojekt återstår en egen uppgift som binder oberoende produktgranskning och faktisk publiceringsproveniens till 143:s gällande slutgrind. Äldre order-PR-råd, tom byggarlogg och självattest kan inte användas där.

Det kastbara provet använder den riktiga positiva 393-rapporten, 394:s verkliga trigger och den vanliga PostgreSQL-kön. Extern releaseobservation är en namngiven fixtur i provet. Python-provet prövar mottagaradaptern utan produktionsanrop. 394:s rollback tar bort mottagartriggrarna, återställer den ordinarie förmågegrinden ordagrant och arkiverar 394:s eventuella uppgiftsrapporter. Triggerns egna oavslutade uppgifter stoppas i kön. Ingen drift eller skarp produktionsobservation ingår.

[#1229](https://github.com/Carneteg/Project-Zeus/pull/1229) · [#1222](https://github.com/Carneteg/Project-Zeus/pull/1222)

Synken med #1229 på `fce35233` bevarar registreringen av 394 tillsammans med 399 och 400. I en lokal PostgreSQL 16-databas med båda installerade gav 393:s mottagarkvitto ett riktigt 394-granskningsuppdrag. Ordinarie kö, omtag, stopp, byte av release och återspelning passerade utan att skapa en leveransattest.
