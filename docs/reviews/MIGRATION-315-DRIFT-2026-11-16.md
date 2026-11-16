# Kvitto: 315 i drift (2026-11-16)

**Beslut:** Tobias ja för 315 står i `supabase/migrations/DRIFT_JA.json` (2026-11-16: "315 har mitt ja"). GitHub Actions run 43865350729 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/315_github_slutavrakning.sql` |
| Filens sha256 (godkänd) | `e356b6e21e889da96d41977a2fc58df955d215d7ac1b10561133f960b1248fbc` |
| main | `895a445f94107ed91d296eca139df9cf8bdadd45` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261116121912` |
| Namn | `315_github_slutavrakning` |
| Installationstid | 2026-11-16 12:19:13 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '315 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 43865350729', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_github_avrakning_315 5/5 zeus_selftest_moln_kokopplad 13/13 |
| Lagrad md5 = md5 av körtexten (`9108923dcea97e2c076732f3a96d074b`), en sats | lika |
| Självtest i drift | zeus_selftest_github_avrakning_315 5/5 zeus_selftest_moln_kokopplad 13/13 |
| DDL-vakt | 19 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 20/0/160/1 → 22/0/160/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende 5c170ed0 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #811
- ärende f305ecf9 ddl_vakt (2 gånger): Migration 312 kördes utan ägarens ja
- ärende bcbf8b1a merge_vakt (1 gånger): Merge utan leveranskvitto: PR #812
- ärende db81d0f6 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #810
- ärende bc763001 ddl_vakt (2 gånger): Migration 313 kördes utan ägarens ja
- ärende 16b1a283 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #816
- ärende 8a1b189d merge_vakt (1 gånger): Merge utan leveranskvitto: PR #815
- ärende 59614f7a merge_vakt (1 gånger): Merge utan leveranskvitto: PR #814
- ärende cc890fc7 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #823
- ärende 39addc57 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #826
- ärende f592ab55 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #829
- ärende a3f8d3f0 merge_vakt (1 gånger): Push till main utan PR: c305723
- ärende 09b7ef11 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #827
- ärende 62b6748d merge_vakt (1 gånger): Merge utan leveranskvitto: PR #828
- ärende 0585a180 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #833
- ärende 874b9afc merge_vakt (1 gånger): Merge utan leveranskvitto: PR #836
- ärende e660b92f merge_vakt (1 gånger): Merge utan leveranskvitto: PR #799
- ärende d3fe5421 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #832
- ärende 453a3c1d merge_vakt (1 gånger): Merge utan leveranskvitto: PR #838
- ärende 2ce10b60 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #834

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-16T12:19:13Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "895a445f94107ed91d296eca139df9cf8bdadd45",
  "migration_ledger": [
    {
      "version": "20261116121912",
      "name": "315_github_slutavrakning",
      "checksum_md5": "9108923dcea97e2c076732f3a96d074b",
      "sha256": "c09f686f135c8d8a979bd0fe6173580963973563b785a4f5329622555b4219fd",
      "checksum_avser": "markörraden plus supabase/migrations/315_github_slutavrakning.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_github_avrakning_315 5/5 zeus_selftest_moln_kokopplad 13/13"
    },
    {
      "namn": "lagrad md5 = körtexten",
      "utfall": "pass"
    },
    {
      "namn": "DDL-vakt",
      "utfall": "pass"
    }
  ],
  "security_checks": [
    {
      "namn": "Supabase advisors (security)",
      "utfall": "22/0/160/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 43865350729",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-16: \"315 har mitt ja\"",
    "supabase_migrations.schema_migrations 20261116121912"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
