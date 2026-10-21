---
name: felsokning
description: Systematisk felsökning när ett test, en CI-kontroll, ett självtest eller en driftsättning är röd i Project Zeus. Använd före varje rättning av ett fel, även små. Reproducera, isolera, minsta rättning, samma kontroll grön, hela kedjan grön. Hoppa aldrig över, inaktivera eller skriv om ett test för att bli grön.
---

# Systematisk felsökning

Tobias beslut 2026-10-18, efter TikTok-researchen
(`docs/research/2026-10-18-tiktok.md`, punkt 2). Principen finns redan i
granskningen (085), stegkontrollerna (101) och main-skyddet. Den här
skillen gör ordningen uttalad.

Byggvägens rättningsuppdrag (`agent_tasks.ratt_av`) får samma ordning i
målet, via `FELSOKNING_BLOCK` i `worker_v1_2.py`.

## Ordningen

1. **Reproducera.** Kör exakt den kontroll som är röd, med samma kommando,
   commit och data. Ett fel du inte har sett själv är en gissning.
2. **Isolera.** Läs felutskriften och koden. Skriv ned vilken rad som
   orsakar felet och varför. Är det fel i testet, i koden eller i miljön?
   Ett självtest som beror på driftens data är fel i testet: sätt det
   testet prövar inom det rullade blocket (112, 113).
3. **Minsta rättning.** Rätta orsaken, inte symptomet. Vidga inte
   ändringen; det som är fel någon annanstans blir en egen punkt.
4. **Samma kontroll grön.** Kör den kontroll som var röd och visa att den
   är grön.
5. **Hela kedjan grön.** Kör allt som CI kör innan du pushar:
   - `python3 -m unittest discover -s tests` och `-s cloud`;
   - `node sites-admin/build.mjs --check` och `node sites-admin/test-keys.cjs`;
   - `sh tests/db/selftest.sh`, lokalt som användaren postgres;
   - `deno test --allow-read supabase/functions/vaxel/`, via
     `npx -y deno@2.5.6` om deno saknas.

   Kontrollera kedjan med ett eget steg. Lita inte på `&&` efter en pipe:
   `... | tail` lyckas även när testerna misslyckas (lärdom 2026-10-18).
6. **Redovisa.** Skriv vad som var fel, varför, och vilken kontroll som
   bevisar att det är rättat.

## Aldrig

- Hoppa över, inaktivera eller skriv om ett test för att det ska bli grönt.
- Ändra en historisk migration. Rättningen görs i en ny migration.
- Ändra nattens historiska testlogg för att få grön status.
- Säga "klart" före `zeus_driftstatus()` (OVERLAMNING, regel 4).


## Git-fixturer och flakig städning (2026-10-20)

- Skilj assertionfel från cleanupfel och spara det röda jobbets SHA/logg innan omkörning. Ett äldre grönt jobb på samma SHA ersätter inte felet.
- Vid temporära repon: observera verkliga processer och lås gc.auto=0 samt maintenance.auto=false för varje fetch; underhåll kan leva längre än fetchprocessen.
- Bevisa att varje skyddsflagga behövs med separata mutationer. Ignorera inte cleanupfel, lägg inte till sleep och ändra inte testets riktiga produktassertions.
