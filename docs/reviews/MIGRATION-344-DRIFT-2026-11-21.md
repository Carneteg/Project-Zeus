# Kvitto: 344 i drift (2026-11-21)

**Beslut:** Tobias ja för 344 står i `supabase/migrations/DRIFT_JA.json` (2026-11-21: "ja 344 96bb2a34"). GitHub Actions run 44878380689 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/344_giltighet_text.sql` |
| Filens sha256 (godkänd) | `96bb2a341259617856a6503b5f4ab9be529be22f190eaa84e93d75fea31f2e29` |
| main | `a4c983415cbf068ad7c943a964591fe76182c18f` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261121070445` |
| Namn | `344_giltighet_text` |
| Installationstid | 2026-11-21 07:05:20 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '344 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 44878380689', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 2 *** 0 *** *** 25 *** 0 *** *** 66 *** 0 *** *** 1 *** 0 *** *** 1 *** 0 *** *** 13 *** 0 *** *** 24 *** 0 *** *** 38 *** 0 *** *** 1 *** 0 *** / zeus_selftest_giltighet_text_344 5/5 |
| Lagrad md5 = md5 av körtexten (`11b691e6917df799f96bc2765cf1ba84`), en sats | lika |
| Självtest i drift | zeus_selftest_giltighet_text_344 5/5 |
| DDL-vakt | 5 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 25/0/162/1 (+2 övriga) → 25/0/162/1 |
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
  "verified_at": "2026-11-21T07:05:20Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "a4c983415cbf068ad7c943a964591fe76182c18f",
  "migration_ledger": [
    {
      "version": "20261121070445",
      "name": "344_giltighet_text",
      "checksum_md5": "11b691e6917df799f96bc2765cf1ba84",
      "sha256": "3f4c69e846d4f5d8b8948811ab6f4f4111f7286c5d31ef0436d664c6070f4dc0",
      "checksum_avser": "markörraden plus supabase/migrations/344_giltighet_text.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_giltighet_text_344 5/5"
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
      "utfall": "25/0/162/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 44878380689",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-21: \"ja 344 96bb2a34\"",
    "supabase_migrations.schema_migrations 20261121070445"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
