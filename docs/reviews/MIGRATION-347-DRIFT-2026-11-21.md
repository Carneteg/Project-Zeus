# Kvitto: 347 i drift (2026-11-21)

**Beslut:** Tobias ja för 347 står i `supabase/migrations/DRIFT_JA.json` (2026-11-21: "ja 347 ebd20d9d"). GitHub Actions run 44922283348 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/347_vaktarenden_belagg.sql` |
| Filens sha256 (godkänd) | `ebd20d9d1bd6da1e4274c6dd0cf426775d35e605a3fe17f8cbb3ee9ba37345bb` |
| main | `19ba82302da6ad0134cfee3250df02d588db1e7b` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261121160240` |
| Namn | `347_vaktarenden_belagg` |
| Installationstid | 2026-11-21 16:02:40 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '347 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 44922283348', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_vaktarenden_347 9/9 |
| Lagrad md5 = md5 av körtexten (`6d72850267274882947a905c5e2908d1`), en sats | lika |
| Självtest i drift | zeus_selftest_vaktarenden_347 9/9 |
| DDL-vakt | 4 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 25/0/162/1 → 25/0/162/1 |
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
  "verified_at": "2026-11-21T16:02:40Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "19ba82302da6ad0134cfee3250df02d588db1e7b",
  "migration_ledger": [
    {
      "version": "20261121160240",
      "name": "347_vaktarenden_belagg",
      "checksum_md5": "6d72850267274882947a905c5e2908d1",
      "sha256": "05acc99480ed476bac54ae1b25284b1373eadb5c6ff32575812635ec4173203c",
      "checksum_avser": "markörraden plus supabase/migrations/347_vaktarenden_belagg.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_vaktarenden_347 9/9"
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
    "GitHub Actions run 44922283348",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-21: \"ja 347 ebd20d9d\"",
    "supabase_migrations.schema_migrations 20261121160240"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
