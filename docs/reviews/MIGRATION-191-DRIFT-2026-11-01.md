# Migration 191 i drift (2026-11-01)

**Migration:** `191_search_path_konstanter.sql`. Den ger tre konstantfunktioner ett tomt `search_path` och rättar därmed säkerhetsrapportens varningar `function_search_path_mutable`:
- `zeus_vaxel_implementerade()` (från 190);
- `zeus_moln_timeout_min()`;
- `zeus_moln_omforsokbar(text)`.

Inga resultat, data eller rättigheter ändras.

**Källa:** main `7cd2ff1` (#385). CI var grön på alla kontroller.

**Fil:** md5 `11d89ffa2ba8f0c4eb2512e8e254b9e2`.

**Ja från Tobias 2026-11-01:** "ja 385 och ja 191" i chatten. Merge-frågan i beslutskön är `304d25b0`.

## Torrkörning (cirka 14:57 UTC)

Claude körde de tre `alter function` i ett DO-block som avslutades med `raise`. Ingenting sparades.
- Alla tre fick `search_path=""`.
- Resultaten var oförändrade: växelns lista, timeout 30 minuter, och vilka avbrottsorsaker som får försökas igen.
- Självtestfunktionen ingick inte i torrkörningen. Den ändrar inga data och kördes direkt efter driften.

## Drift

- version: `20261101152204`
- namn: `191_search_path_konstanter`
- installerad med `apply_migration`, med den mergade filen som den är

## Kontroll efteråt

- **Självtest i drift:** `zeus_selftest_search_path_konstanter` gav 2/2.
- **Lagrad SQL-text:** md5 `11d89ffa2ba8f0c4eb2512e8e254b9e2`, samma som filen.
- **Säkerhetsrapport (advisors):** 12/**0**/99/1, mot 12/3/99/1 efter 190. Varningstypen `function_search_path_mutable` är borta. Ny baslinje är 12/0/99/1.

## Inte ändrat
- Data, rättigheter, inställningar och övriga funktioner.
