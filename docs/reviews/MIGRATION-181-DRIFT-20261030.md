# Migration 181 i drift (2026-10-30)

**Migration:** `181_matning_sjalvtest_tak.sql`. `zeus_selftest_matning()` sätter provets tak (`boardos.manadstak_sek`, `budget.manadstak_totalt_sek` och arbetsytans månadsbudget) till det som redan är förbrukat plus 500 kr, minst 1 000 kr, innan det bokför något. Förr slog fallet "månadsnettot räknar …" falskt rött när månaden närmade sig taket (natten till 2026-10-30: 322 kr förbrukat av 500 kr). Allt rullas tillbaka; de riktiga taken ändras inte.

**Källa:** main `47cc308` (#344). CI var grön på alla obligatoriska kontroller.

**Fil:** sha256 `87f066b9d889e27f268f575ffbf0ee94df52ae21992f7dd7fb7e7f97014be183`, md5 `9f7f50929ee65215da873dc31d435210`.

**Ja:** Tobias sa 2026-10-30 "ja, merga #344 och kör 181 i drift".

## Torrkörning

Claude körde hela filen inom en transaktion som avbröts. `zeus_selftest_matning()` gav 7/7. Efter avbrottet var funktionen oförändrad.

## Drift

- version: `20261030175627`
- namn: `matning_sjalvtest_tak_181`
- installerad med `apply_migration`, med den mergade filen som den är

## Kontroll efteråt

- **Självtest i drift:** `zeus_selftest_matning()` gav 7/7.
- **Lagrad SQL-text:** 1 sats med md5 `9f7f50929ee65215da873dc31d435210`, samma värde som filen.
- **Taken efteråt:** `boardos.manadstak_sek` = 1 000, oförändrat. `zeus_selftest_matning()` kan inte köras av `authenticated`.
- **Säkerhetsrapport (advisors):** oförändrad mot baslinjen efter 180: 12, 2, 93 och 1.

## Inte ändrat

Övriga sex fall i självtestet, mätfunktionerna och spärrarna.
