# Migration 177 i drift (2026-10-30)

**Migration:** `177_budget_2500.sql`. Den höjer det gemensamma månadstaket `budget.manadstak_totalt_sek` från 500 till 2 500 kr. Arbetsytan `zeus` höjs till minst 1 500 kr och arbetsytan `projekt` till minst 1 000 kr. Taken höjs bara, aldrig ned.

**Källa:** main `071d2d1` (#322, squash av head `26da954`). CI var grön på alla fyra obligatoriska kontroller för `26da954`. Den automatiska Codex-granskningen hittade inga fynd.

**Fil:** sha256 `0a38967b78cb6e2286aac0019a8ae0adce3ef3f647adda53083a9fac9ad4dbd1`. Filen i main är identisk med den i PR:en.

**Ja och undantag:**
- Tobias beslutade taken 2026-10-29 och sa "ja merga #322 och kör 177 i drift när Codex godkänt".
- Tobias bekräftade samma ja i #322 2026-10-30.
- Codex-agenten svarade inte. Tobias sa därför 2026-10-30 "ja, waiva Codex för #322 när CI är grön". Codex skriftliga ACK saknas alltså, och det är beslutat.

## Varför

Den läsande driftkontrollen 2026-10-29 visade att 152,52 kr av taket på 500 kr redan var förbrukade i oktober. Ett end-to-end-test med Rådet kostar 20–25 kr per idé, och idébevakningen kostar 8–10 kr per morgon. Standardbudgeten per uppdrag (10 kr) ändras inte här. Höjningen till 50 kr krockar med pilotens antagande i 167 och tas i en egen migration.

## Torrkörning (2026-10-30, 07:04 UTC)

Claude körde hela filen i drift inom `begin … rollback` med `execute_sql`:
- `zeus_selftest_budget_2500()` gav 3/3 ok.
- Efter rollback var taket fortfarande 500, `zeus` 500 och `projekt` 600, och självtestfunktionen fanns inte.

## Drift

- version: `20261030070503`
- namn: `budget_2500_177`
- installerad med `apply_migration`, med den mergade filen som den är

## Kontroll efteråt (07:05 UTC)

- **Självtest i drift:** `select * from zeus_selftest_budget_2500()` gav 3/3 ok:
  - det gemensamma månadstaket är 2 500 kr;
  - arbetsytan `zeus` har minst 1 500 kr;
  - arbetsytan `projekt` har minst 1 000 kr.
- **Värden:** `budget.manadstak_totalt_sek` = 2500, `zeus` = 1500 och `projekt` = 1000.
- **Logg:** `zeus_installning_logg` har rad nr 10304 för `budget.manadstak_totalt_sek` med 500 före ändringen.
- **Lagrad SQL-text:** 1 sats på 2 908 tecken med md5 `c83dadb38610f54be82b3ececcb736bb`. Det är samma värde som filen ger byte för byte, inklusive kommentarer och sista radbrytningen. Lagrad SQL och fil är alltså identiska.
- **Rättigheter:** `anon` och `authenticated` får inte köra `zeus_selftest_budget_2500()`.
- **Säkerhetsrapport (advisors):** inga fynd för 177. Självtestfunktionen förekommer inte. Övriga fynd fanns före migrationen och rörs inte här: tabeller med RLS men utan policy, två funktioner utan fast `search_path` och de ägarfunktioner som `authenticated` kan anropa.

## Inte ändrat

- Standardbudgeten per uppdrag (`uppdrag.standardbudget_sek`, 10 kr).
- 500 kr per köp och spärrarna i triggrarna.
- Molnets runnertak, routningen och övriga inställningar.

Ändringarna loggas i `zeus_installning_logg` och i arbetsytornas logg (038) och kan ångras där.
