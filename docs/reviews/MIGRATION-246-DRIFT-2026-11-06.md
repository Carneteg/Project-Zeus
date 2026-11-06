# Migration 246 i drift (2026-11-06)

Tobias svarade "yes 246" i chatten 2026-11-06. PR #578 mergades som 44817030 på Tobias instruktion "merge 584 and 578". PR:en är C-listad.

## Versionskedja

| Steg | Utfall |
|---|---|
| Fil | `supabase/migrations/246_mergevakt_bk_a.sql` @ 44817030, byte för byte lika med den torrkörda filen (25 373 byte) |
| Torrkörning | DO-block som avslutas med raise: `zeus_selftest_merge_auto_246` 6/6. `zeus_selftest_larm_217` gav 7/8; samma fall föll på samma sätt i drift utan 246 (17:43), alltså tidsberoende i 217:s självtest och inte orsakat av 246 |
| Drift | apply_migration 17:51 UTC, version `20261106175102`, markörrad `select set_config('zeus.drift_ja','246 Tobias ja i chatten 2026-11-06 ("yes 246")',true);` plus filen utan sista radbrytning |
| Lagrad md5 | `74ff1b0b4724c2e0e475625540558512` = md5 av markörraden plus filen |

## Verifiering i drift

| Kontroll | Utfall |
|---|---|
| `zeus_selftest_merge_auto_246` | 6/6 |
| `zeus_selftest_larm_217` | 8/8 |
| Advisors | 13/0/137/1, oförändrat |
| DDL-vakten | inget nytt larm från körningen (mgmt-api med markör) |

## Larm runt driftsättningen

- "Merge utanför verkställaren: PR #584" (merge_vakt) kom före 246. #584 är C-listad (styrdokument) och mergades av Claude på Tobias uttryckliga instruktion. Larmet är förklarat; Tobias kan svara Ja.
- Mergen av #578 (44817030) rapporterades också före 246 och är C-listad, så den kan ge samma typ av larm. Även det är förklarat.

## Kvar

- Mergevaktens ACK-bevis kommer från en kommentar på det delade GitHub-kontot (Qodo High på #578). Tobias har accepterat risken. Migration 253 ersätter ACK-texten med ett leveranskvitto i databasen, där byggaren och granskaren måste komma från olika leverantörer.
