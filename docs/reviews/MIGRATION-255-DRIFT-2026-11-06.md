# Kvitto: 255 i drift (totaltaket 10 000 kr i månaden)

**Beslut:** Tobias 2026-11-06 i chatten: "change the cap for zeus to 10 000 kr monthly", förtydligat som totaltaket ("Total cap 10,000"). Merge och drift ingick i hans ja.

**Granskning:** oberoende ACK på 565bde5d831ae2324182322c8d6efcf52ed53295 (#591), grön CI på samma head. Mergad som d9b94b3b.

## Drift
- Torrkörning (DO-block som avslutas med raise): `zeus_selftest_totaltak_255` 1/1, `zeus_selftest_budget_2500` 3/3.
- `apply_migration` 2026-11-06 18:35 UTC, version 20261106183545. Markör: `select set_config('zeus.drift_ja','255 Tobias ja i chatten 2026-11-06 (...)',true);`.
- Lagrad md5 0eed108d690e9da34c0efce4336581e1 = md5 av markörraden plus filen utan sista radbrytning.

## Efter drift
- `budget.manadstak_totalt_sek` = 10000 (var 2500). Ändringen loggas i `zeus_installning_logg` och kan ångras med `zeus_installning_angra`.
- `zeus_selftest_totaltak_255` 1/1, `zeus_selftest_budget_2500` 3/3.
- Inga nya frågor i beslutskön.
- Advisors 13/0/137/1, oförändrat.

## Följdrättningar
- Kartans text "Zeus egna kostnader högst 2 500 kr i månaden" (56-karta.js) säger nu 10 000 kr och 255 (granskarens P2).
- `docs/zeus/UPPDRAG.md:55` säger fortfarande 2 500 kr. Texten är skriven med Tobias röst och lämnas åt honom.
- P3 kvar: standardvärdet i 146 är '500', och gamla kommentarer i 180, 192 och 208 nämner 2 500 kr.
