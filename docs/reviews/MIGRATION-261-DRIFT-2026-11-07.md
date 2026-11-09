# Kvitto: 261 i drift (2026-11-07)

**Beslut:** Tobias ja för 261 står i `supabase/migrations/DRIFT_JA.json` (2026-11-07: "merge 628 and 625 and yes to 261."). GitHub Actions run 42370918870 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/261_incidenter_utreds.sql` |
| Filens sha256 (godkänd) | `7a526ad89cc7c4487e80d9ad21a584da8d934c20abf7c14d59928f11673c4378` |
| main | `b074a14c04686b6a0195822b3b1d25c5f1756d85` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261107120617` |
| Namn | `261_incidenter_utreds` |
| Installationstid | 2026-11-07 12:06:17 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '261 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 42370918870', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 68 *** 0 *** / zeus_selftest_nasta_atgard_251 14/14 zeus_selftest_beslutsrouting_253 19/19 zeus_selftest_incidenter_261 16/16 |
| Lagrad md5 = md5 av körtexten (`2afe643d5f54c51666a3a64e33c3da5c`), en sats | lika |
| Självtest i drift | zeus_selftest_nasta_atgard_251 14/14 zeus_selftest_beslutsrouting_253 19/19 zeus_selftest_incidenter_261 16/16 |
| DDL-vakt | 69 rader med markören, 69 räknade som incident, 0 andra |
| Advisors före → efter | 15/0/152/1 → 15/0/152/1 |
| Ja på drift_migration i beslutskön | inget |

## Känt brus: incidentärende

253:s DDL-vakt godtar en körning med markören bara när Tobias ja på `drift_migration` för numret är högst 24 timmar gammalt. Det fanns inte, så körningen blev ett incidentärende (`zeus_arende`, källa `ddl_vakt`). Tobias ja i `supabase/migrations/DRIFT_JA.json` är beviset; ärendet stängs med hänvisning till det här kvittot. Följduppgift: en kvittotyp för körningar med ja i listan (docs/zeus/DRIFT.md).

## Väntande larm efter körningen

- ärende 6d54abe4 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #614
- ärende 7b4b1044 ddl_vakt (148 gånger): Migration 237 kördes utan ägarens ja
- ärende 240664af merge_vakt (1 gånger): Merge utan leveranskvitto: PR #617
- ärende be61584e merge_vakt (1 gånger): Merge utan leveranskvitto: PR #616
- ärende 7776b13f merge_vakt (1 gånger): Merge utan leveranskvitto: PR #619
- ärende 9fb9adbd merge_vakt (1 gånger): Merge utan leveranskvitto: PR #621
- ärende fd95c922 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #620
- ärende ed18a6a4 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #622
- ärende c4525bba merge_vakt (1 gånger): Merge utan leveranskvitto: PR #623
- ärende ffd3a87a merge_vakt (1 gånger): Merge utan leveranskvitto: PR #624
- ärende 73f9536c merge_vakt (1 gånger): Merge utan leveranskvitto: PR #626
- ärende e1def66e merge_vakt (1 gånger): Merge utan leveranskvitto: PR #627
- ärende 085c0886 ddl_vakt (23 gånger): Migration 240 kördes utan ägarens ja
- ärende 586641b4 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #628
- ärende 61fcd197 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #625
- ärende 01dac68e ddl_vakt (3 gånger): Migration 263 kördes utan ägarens ja
- ärende b3b93cce ddl_vakt (69 gånger): Migration 261 kördes utan ägarens ja

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-07T12:06:17Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "b074a14c04686b6a0195822b3b1d25c5f1756d85",
  "migration_ledger": [
    {
      "version": "20261107120617",
      "name": "261_incidenter_utreds",
      "checksum_md5": "2afe643d5f54c51666a3a64e33c3da5c",
      "sha256": "9d5536da294705228b21da72cc6bc848024f1d3c9c9ed82f77559236c03d0c37",
      "checksum_avser": "markörraden plus supabase/migrations/261_incidenter_utreds.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_nasta_atgard_251 14/14 zeus_selftest_beslutsrouting_253 19/19 zeus_selftest_incidenter_261 16/16"
    },
    {
      "namn": "lagrad md5 = körtexten",
      "utfall": "pass"
    },
    {
      "namn": "DDL-vakt",
      "utfall": "incident (känt brus)"
    }
  ],
  "security_checks": [
    {
      "namn": "Supabase advisors (security)",
      "utfall": "15/0/152/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 42370918870",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-07: \"merge 628 and 625 and yes to 261.\"",
    "supabase_migrations.schema_migrations 20261107120617"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
