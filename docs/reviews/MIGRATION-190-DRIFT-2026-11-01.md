# Migration 190 i drift (2026-11-01)

**Migration:** `190_modellval_anropbar.sql`. Zeus väljer bara modeller som växeln faktiskt kan anropa för arbetsytan projekt:
- `zeus_modell_anropbar`: kod i växeln, aktiv leverantör, aktivt pris utan abonnemang, tillåten i projekt och en fungerande nyckel i projekt;
- granskare ur `zeus_granskare_kandidater`, även ur andra klassers routning;
- omval av planerade ordrar med ogiltigt val (`zeus_byggorder_omval`, pg_cron `47 * * * *`);
- molnets urval tar bara ordrar vars båda modeller är anropbara.

**Källa:** main `65665e7` (#382). CI var grön.

**Fil:** md5 `1ad9fea4584407ec85986bdd0bb252b4`.

**Ja från Tobias 2026-11-01:**
- "Ja 382" i chatten (merge);
- "Ja 190" i chatten (drift), tillsammans med "det är redan installerat modell nycklar i zeus. Använd dem".

## Torrkörning (cirka 11:15 UTC)

Claude körde migrationens funktioner, schemaläggning, rättigheter, omval och den nya självtesten i ett DO-block som avslutades med `raise`. Ingenting sparades.
- `zeus_selftest_modellval_anropbar` gav 8/8 i torrkörningen.
- Före driften hade ordern 1414d1d3 granskaren `openai/gpt-6.1-sol`, som inte går att anropa.
- **Undantag:** de fyra ersatta äldre självtesterna och hjälpfunktionen `zeus_testhjalp_projekt_nycklar` ingick inte i torrkörningen. De var gröna lokalt och i CI, och de kördes i drift direkt efteråt (se nedan).

## Drift

- version: `20261101112123`
- namn: `190_modellval_anropbar`
- installerad med `apply_migration`, med den mergade filen som den är

## Kontroll efteråt

- **Självtester i drift:** 69/69.

  | Självtest | Resultat |
  |---|---|
  | `zeus_selftest_modellval_anropbar` | 8/8 |
  | `zeus_selftest_byggorder` (185, ersatt) | 16/16 |
  | `zeus_selftest_modellval` (189, ersatt) | 8/8 |
  | `zeus_selftest_beslutsloop` (189, ersatt) | 10/10 |
  | `zeus_selftest_moln_bygge` (188, ersatt) | 10/10 |
  | `zeus_selftest_moln_kokopplad` | 13/13 |
  | `zeus_selftest_moln_kor_igen` | 4/4 |
- **Lagrad SQL-text:** 1 sats med md5 `1ad9fea4584407ec85986bdd0bb252b4`. Det är samma värde som filen ger, så den lagrade SQL:en och filen är identiska.
- **Omval vid driften:** inga nycklar fanns ännu i projekt, så ordern väntade med en händelse.
- **Säkerhetsrapport (advisors):** 12/**3**/99/1 mot baslinjen 12/2/99/1. Den nya posten är `function_search_path_mutable` för `zeus_vaxel_implementerade`.
  - Funktionen är `immutable` och returnerar en konstant lista.
  - Den läser inga tabeller, är inte `security definer`, och API-rollerna saknar körrätt.
  - Rättningen (`set search_path = ''`) föreslås i en egen migration och kräver ett eget ja.

## Efter driften, med Tobias ja ("Använd dem")

- **Nycklar till projekt:** anthropic, moonshot och gemini_vertex_eu kopierades till projekt med `zeus_secret_save`, under ägarens roll.
  - Värdet hämtades ur Vault inuti SQL och visades aldrig.
  - Raderna i zeus rördes inte. De har en egen nyckelgrupp och har kvar status `fungerar`.
  - Projektraderna har status `okontrollerad`.
  - Mistral ingår inte, eftersom den inte är tillåten i projekt.
- **Omval:** `zeus_byggorder_omval()` gav 1 omval. Ordern 1414d1d3 har nu följande val:
  - byggare `anthropic/claude-sonnet-5-5`;
  - granskare `gemini_vertex_eu/gemini-3.5-flash-lite`, ur routningen för klassen sammanfatta;
  - båda går att anropa.

## Inte ändrat
- Flaggor, routning, budgettak och nödstopp.
- Andra ordrar än planerade ordrar som saknade ett giltigt val.
