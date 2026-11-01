# Migration 193 i drift (2026-11-01)

**Migration:** `193_cellbudget_fran_plan.sql`.
- Ändringen gäller budgeten i `zeus_cell_ekonomi`, kolumnen `budget_sek`. Den hämtas från mandatet (`zeus_projekt_forlopp`) när det finns. Annars används projektets godkända byggplan (`total_sek`).
- Bara vyn ersätts. Kolumner, rättigheter och alla andra värden är desamma.

**Källa:** main `4d7bc16` (#391). CI var grön på alla kontroller.

**Fil:** md5 `1384cc1ebc5599c444cf5c3cdeaa9dcc`.

**Ja från Tobias 2026-11-01, i chatten:**
- "ja 193" gällde driften.
- "ja 391" gällde merge.

## Torrkörning (cirka 16:31 UTC)

Claude körde hela filen med `execute` i ett DO-block. Därefter kördes `zeus_selftest_cell_budget()`, och blocket avslutades med `raise`. Ingenting sparades.

- **Självtest:** 3/3.
- **Polymorphic:** budgeten blev 230 kr. Före ändringen var den tom.

## Drift

- version: `20261101163226`
- namn: `193_cellbudget_fran_plan`
- installerad med `apply_migration`, med den mergade filen som den är

## Kontroll efteråt

- **Självtest i drift:**
  - `zeus_selftest_cell_budget` gav 3/3.
  - `zeus_selftest_beslutsko_ekonomi` (192) gav fortfarande 5/5.
  - `zeus_selftest_vyrattigheter` gav 2/2.
- **Lagrad SQL-text:** md5 `1384cc1ebc5599c444cf5c3cdeaa9dcc`, samma som filen.
- **Säkerhetsrapport (advisors):** 12/0/100/1. Det är oförändrat mot baslinjen efter 192.
- **I drift:** Polymorphic har budget 230 kr i `zeus_cell_ekonomi`.

## Inte ändrat
- Data, rättigheter, inställningar och övriga vyer och funktioner.
