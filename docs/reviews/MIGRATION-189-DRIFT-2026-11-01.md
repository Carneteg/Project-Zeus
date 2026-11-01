# Migration 189 i drift (2026-11-01)

**Migration:** `189_beslutsloop_larande.sql`. Den ger Zeus beslutsloop och lärande för byggen:
- planeringsuppdrag för byggplaner;
- godkännande av en byggplan direkt från ett ja i beslutskön;
- automatiskt modellval för nya byggordrar;
- återkoppling till växeln;
- lärdomar i ordrar och planering.

**Källa:** main `5ff3ea4` (#378, squash av head `8b42012`). CI var grön på alla kontroller för `8b42012`.

**Fil:** md5 `a0673fa96ffef2d96b19afe4b2d31ed0`.

**Ja från Tobias 2026-11-01:**
- "ja 378" i chatten (merge);
- "ja 189" i chatten (drift). Frågan i beslutskön är `66cec79f`.

## Torrkörning (cirka 07:15 UTC)

Claude körde migrationens alla funktioner, triggrar, inställningar, kolumner, schemaläggning och rättigheter i ett DO-block som avslutades med `raise`. Ingenting sparades.
- 185:s `zeus_selftest_byggorder` kördes i samma transaktion, med 189:s automatiska modellval på: 16/16.
- De två självtestfunktionerna i filen ingick inte i torrkörningen. De ändrar inga data, och de kördes direkt efter driften.

## Drift

- version: `20261101071601`
- namn: `189_beslutsloop_larande`
- installerad med `apply_migration`, med den mergade filen som den är

## Kontroll efteråt

- **Självtester i drift:**

  | Självtest | Resultat |
  |---|---|
  | `zeus_selftest_beslutsloop` | 10/10 |
  | `zeus_selftest_modellval` (187, ersatt) | 8/8 |
  | `zeus_selftest_byggorder` (185) | 16/16 |
  | `zeus_selftest_moln_bygge` (188) | 10/10 |
  | `zeus_selftest_agarbeslut` (183) | 3/3 |

  I drift valde det automatiska valet `anthropic/claude-sonnet-5-5` som byggare enligt växelns ordning, eftersom det ännu inte finns underlag. Granskaren kom från `openai`.
- **Lagrad SQL-text:** 1 sats på 42 653 tecken med md5 `a0673fa96ffef2d96b19afe4b2d31ed0`. Det är samma värde som filen ger, så den lagrade SQL:en och filen är identiska.
- **Läge:**
  - `bygge.planera_auto` = false, `bygge.modellval_auto` = true och `bygge.molnet` = false;
  - cron-jobbet `zeus-byggplan-planera` finns, men gör ingenting medan planeringen är av;
  - 0 planeringsuppdrag.
- **Säkerhetsrapport (advisors):** 12/2/99/1, oförändrat från baslinjen efter 188.

## Inte ändrat
- Befintliga projekt, planer, ordrar och uppdrag.
- Budgettak, nödstopp och publiceringsregler.
- Inga modellanrop görs förrän `bygge.planera_auto` slås på, och det kräver ett eget ja.
