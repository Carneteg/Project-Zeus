# BO-ZEUS-04: Automatisk och återhämtningsbar molnexekvering

**Status:** EJ STARTAD. Se [INDEX](INDEX.md).

## Mål

Automatiska steg körs utan dator och utan att någon startar workflowen manuellt.

## Omfattning

1. Händelsestyrd och idempotent dispatch från kön, med högst en molnkörning per uppdrag.
2. Runnerkostnaden bokförs separat inom driftbudgeten och stoppas innan den överskrids.
3. Beständiga checkpoints och återupptagning.
4. En felkö (dead-letter) med begriplig orsak och säker omkörning.
5. Ingen dubbel extern effekt vid omförsök: idempotensnycklar för publicering, utskick, köp och leverans.
6. Övervakning av kötid, körtid, blockerad tid och misslyckanden.

## Beroenden

BO-ZEUS-03 måste vara VERIFIERAD I DRIFT.

## Data- och API-kontrakt

Det här är ett förslag:
- **`zeus_moln_dispatch`:** `task_id` (unik), `run_id`, `status`, `startad`, `avslutad` och `kostnad_sek`.
- Inställningen `moln.runner_tak_sek_manad`.
- En generell `idempotens_nyckel` för externa effekter.
- Vyn `zeus_ko_matt`.

Dispatchen sker via `pg_net` eller en Edge Function som anropar GitHubs `workflow_dispatch` med token från Vault. Underlag finns i `docs/cloud/KOKOPPLAD-START.md`.

## Säkerhetsgrindar

- Unik dispatch per uppdrag.
- Kostnadstaket stoppar dispatchen.
- Nödstoppet stoppar dispatchen.
- PC och moln körs aldrig samtidigt, eftersom låset i 042 gäller.
- En ny GitHub-token och nya scheman kräver Tobias godkännande.

## Tester

- Dubbel händelse ger en enda körning.
- Ett avbrott mitt i körningen återupptas från checkpoint.
- Budgetspärren och nödstoppet prövas.
- Felkön tar emot misslyckade körningar.
- Idempotensnycklarna fungerar för varje typ av extern effekt.

## Exitkriterier

- Tre uppdrag körs i följd med PC:n avstängd.
- Ett simulerat avbrott återupptas utan dubbla resultat eller kostnader.
- Budgetspärren och nödstoppet är prövade.
- Driftvyn visar köad, körs, blockerad och verifierad sanningsenligt.

## Rollback

Stäng av dispatchen med inställningen `moln.dispatch_pa=false`. PC-köragenten kan återaktiveras.

## Ägaråtgärder

Tobias godkänner:
- token och miljö;
- runnerbudget;
- att dispatchen slås på;
- datum då PC-köragenten avvecklas. Den behålls tills exitkriterierna är verifierade.

## Demonstrationsscenario

Tre köade analysuppdrag körs automatiskt med datorn avstängd. Det andra avbryts mitt i och återupptas. Kostnaden syns per körning.

## Leveranskvitto

Tre körnings-id med uppdrag, kostnad och tider, avbrottets checkpoint, utfallet av nödstoppet och en skärmbild av driftvyn.

## Nuläge (2026-10-19)

Ej startad. Designunderlag finns i `docs/cloud/MOLNDRIFT.md` och `docs/cloud/KOKOPPLAD-START.md`.

**Blockerare:** BO-ZEUS-03.
