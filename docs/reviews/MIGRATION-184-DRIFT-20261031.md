# Migration 184 i drift (2026-10-31)

**Migration:** `184_underlag_budget.sql`. Den lägger till inställningen `ide.underlag_budget_sek` med värdet 25 kr. Den lägger också till triggern `zeus_uppdrag_budget_ideunderlag`, som körs efter `zeus_uppdrag_budget_guard`. Triggern ger budgeten till nya `[IDÉUNDERLAG]`-uppdrag, och bara när de skapas av `zeus_ide_underlag_skicka`, det vill säga med flaggan `zeus.ideunderlag_fn` satt. Alla andra uppdrag behåller standardbudgeten på 10 kr.

**Källa:** main `507ad76` (#362, squash av head `347c127`). CI var grön på alla kontroller för `347c127`, och migrationsjobbet körde självtestet.

**Fil:** sha256 `1b59fac44d9a1a761864530a9a348c8845fa9f0add192e4f257881243c6d0535`, md5 `e384bcdf0764ba154f1bc2cb5f13b5d5`.

**Ja:** Tobias 2026-10-31:
- "ja, gör egen budget för underlag";
- ja i beslutskön till mergen av #362 (`84c7ce48`);
- ja i beslutskön till driften av 184 (`b4ad61e7`, 12:05:24 UTC).

## Varför

Analysen av polymorphic_spec läste originalet och fem kompletteringar. Den stoppades av standardbudgeten på 10 kr efter 7,22 kr, eftersom nästa anrop skulle kosta upp till 2,78 kr. Ett omförsök hade samma budget. Uppdraget höjdes till 25 kr med knappen från #361 och skapade då idékortet `546e0909` (11:58 UTC). Med 184 får nya analyser 25 kr från början.

## Torrkörning (12:06 UTC)

Claude körde hela filen och självtestet i ett DO-block som avslutades med `raise`, så ingenting sparades. Självtestet gav 4/4.

## Drift

- version: `20261031120733`
- namn: `underlag_budget_184`
- installerad med `apply_migration`, med den mergade filen som den är

## Kontroll efteråt (12:08 UTC)

- **Självtest i drift:** `zeus_selftest_underlag_budget()` gav 4/4. Provet rullar tillbaka sina egna rader:
  - ett underlag från `zeus_ide_underlag_skicka` får 25 kr;
  - ett annat uppdrag i samma transaktion behåller 10 kr;
  - en budget som ägaren själv har satt (40 kr) ändras inte;
  - utan flaggan nekas `[IDÉUNDERLAG]` som förut.
- **Värde:** `ide.underlag_budget_sek` = 25. Triggern finns.
- **Lagrad SQL-text:** 1 sats på 5 918 tecken med md5 `e384bcdf0764ba154f1bc2cb5f13b5d5`. Det är samma värde som filen ger, så den lagrade SQL:en och filen är identiska.
- **Rättigheter:** `anon` och `authenticated` får inte köra varken triggerfunktionen eller självtestet.
- **Säkerhetsrapport (advisors):** inga nya fynd. Antalet per kategori är detsamma som baslinjen: 12, 2, 95 och 1.

## Inte ändrat

- Standardbudgeten per uppdrag (10 kr).
- `zeus_uppdrag_budget_guard` och `zeus_uppdrag_ideunderlag_guard`.
- Befintliga uppdrag. Uppdraget för polymorphic_spec hade redan höjts till 25 kr för hand.
