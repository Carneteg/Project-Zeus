# Migration 187 i drift (2026-10-31)

**Migration:** `187_modellval_per_order.sql`. Zeus väljer byggare och granskare ur växelns routning för varje byggorder, med en loggad motivering (steg 1c). Granskaren kommer från en annan leverantör än byggaren. En order kan inte starta utan modellval. Underlaget för valet är vyn `zeus_modell_effektivitet` och funktionen `zeus_modell_forslag`.

**Källa:** main `df712b8` (#374, squash av head `d57f20c`). CI var grön på alla kontroller för `d57f20c`.

**Fil:** md5 `65cd3d2bac8ca84e9da4d3f5810600eb`.

**Ja från Tobias 2026-10-31:**
- "ja 374" i chatten (merge);
- "ja 187" i chatten (drift). Frågan i beslutskön är `ef520a05`.

## Torrkörning (cirka 18:29 UTC)

Claude körde hela filen och två självtester i ett DO-block som avslutades med `raise`. Ingenting sparades.

| Självtest | Resultat |
|---|---|
| `zeus_selftest_modellval` | 8/8 |
| `zeus_selftest_byggorder` (185, väljer nu modell före start) | 16/16 |

## Drift

- version: `20261031183014`
- namn: `187_modellval_per_order`
- installerad med `apply_migration`, med den mergade filen som den är

## Kontroll efteråt

- **Självtester i drift:** modellval 8/8, byggorder 16/16, eget_repo 10/10 och projekt_infrastruktur 7/7.
- **Lagrad SQL-text:** 1 sats på 27 510 tecken med md5 `65cd3d2bac8ca84e9da4d3f5810600eb`. Det är samma värde som filen ger, så den lagrade SQL:en och filen är identiska.
- **Rättigheter:**
  - `zeus_byggorder_valj_modell` och `zeus_byggorder_starta` kan bara köras av service_role;
  - `zeus_modell_valbar` kan inte köras av `anon`, `public` eller `authenticated`;
  - `zeus_modell_forslag` och vyn `zeus_modell_effektivitet` kan läsas av `authenticated`, men ger bara svar till ägaren (`is_admin()`) och till Zeus.
- **Säkerhetsrapport (advisors):** 12/2/99/1, en mer än baslinjen 12/2/98/1. Den nya posten är `authenticated_security_definer_function_executable` för `zeus_modell_forslag`. Det är avsiktligt, eftersom Kommandobryggan ska kunna visa förslagen för ägaren. Funktionen nekar alla andra, på samma sätt som `zeus_modell_jamforelse` och `zeus_modell_rekommendation`. Ny baslinje: 12/2/99/1.

## Inte ändrat
- Befintliga byggordrar. Inga fanns före 187.
- Växelns routning, budgettak och publiceringsregler.
- Ingen order startas och ingen modell anropas av migrationen.
