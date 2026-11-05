# Migration 219 i drift (2026-11-05)

Tobias skrev i chatten 2026-11-05: ”ja merga 488 och kör 219”. #488 rättade självtestet så att testprojekten skapas som `pausad` och därmed inte slår i platstaket i drift. Claude mergade #488 och körde driftflödet. Ingen annan kod eller policy ändrades i passet.

## Versionskedja

| Bevis | Värde |
|---|---|
| PR | #488 |
| Sluthead | `2d5dac2` (CI: alla fem kontroller gröna) |
| Merge | `0d259cd` |
| Migrationsblob | `4499eda8625c5fba8d01970cb7a88c8bdf87dd0b` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261105060503` |
| Namn | `219_prognos_och_export` |
| Installationstid | 2026-11-05 06:05:03 UTC (07:05:03 svensk tid) |

## Körtext och verifiering

Körtexten är följande rad, en radbrytning och den oförändrade migrationsfilen från merge-SHA ovan, inklusive filens sista radbrytning:

```sql
select set_config('zeus.drift_ja', '219 Tobias i chatten 2026-11-05: ja merga 488 och kör 219', true);
```

| Kontroll | Utfall |
|---|---|
| Körtext md5, lokalt och lagrat | `ad47c942cc5e34475032893c74e984d9` |
| Körtext sha256, lokalt | `3b32c3286196aab72ec11bb89026a42ff3766c257d002f65d698c61fbb6947ce` |
| Torrkörning | Markör → migration → självtest 3/3 → avslutande exception (rollback) |
| Rollback bekräftad | `to_regclass('public.zeus_prognos_utfall')` och `to_regprocedure('public.zeus_projekt_export(uuid)')`: null efter torrprovet |
| Installation | `apply_migration`: success |
| Självtest i drift | `zeus_selftest_paritet_219`: 3/3 |
| DDL-vakt | `zeus_ddl_vakt` på (`evtenabled=O`); 3 loggrader med driftmarkören, 0 utanför flödet |

## Advisors före och efter

| Rapport | Före | Efter |
|---|---:|---:|
| RLS enabled, no policy (INFO) | 13 | 13 |
| Security ERROR | 0 | 0 |
| Authenticated security-definer executable (WARN) | 132 | 132 |
| Leaked password protection (WARN) | 1 | 1 |
| Performance: unindexed FK (INFO) | 117 | 117 |
| Performance: unused index (INFO) | 14 | 14 |
| Performance: auth connections (INFO) | 1 | 1 |

Inga nya fynd. Det stämmer med migrationen: vyn och exporten är security invoker, och självtestet är inte exekverbart av app-roller.

## Kvar

- Självtesterna `zeus_selftest_aterstallning` och `zeus_selftest_leveranssteg` faller fortfarande på platstaket i drift av samma skäl som 219 gjorde före #488. De behöver en egen rättning och en egen migration med eget ja.
