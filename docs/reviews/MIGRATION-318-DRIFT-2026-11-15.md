# Kvitto: 318 i drift (2026-11-15)

**Beslut:** Tobias ja för 318 står i `supabase/migrations/DRIFT_JA.json` (2026-11-15: "318 merge ja och drift ja"). GitHub Actions run 43698753208 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/318_rapport_loppande.sql` |
| Filens sha256 (godkänd) | `9bc7d1ff4fdc8711a7ba2c9843f7a21ff9c2573a092e72bcb3524e7e64ea0524` |
| main | `91fde006c99d2da437b0749a63e12fa7085efa4c` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261115092104` |
| Namn | `318_rapport_loppande` |
| Installationstid | 2026-11-15 09:21:04 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '318 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 43698753208', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_rapport_loppande_318 19/19 |
| Lagrad md5 = md5 av körtexten (`d8acbf5714000dc3dddf1391d3cfceee`), en sats | lika |
| Självtest i drift | zeus_selftest_rapport_loppande_318 19/19 |
| DDL-vakt | 22 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 20/0/160/1 → 20/0/160/1 |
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

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-15T09:21:04Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "91fde006c99d2da437b0749a63e12fa7085efa4c",
  "migration_ledger": [
    {
      "version": "20261115092104",
      "name": "318_rapport_loppande",
      "checksum_md5": "d8acbf5714000dc3dddf1391d3cfceee",
      "sha256": "30540e0b147971236819bc5a49ace1523ba8b082a8ab2c835649af32c3b6eba2",
      "checksum_avser": "markörraden plus supabase/migrations/318_rapport_loppande.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_rapport_loppande_318 19/19"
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
      "utfall": "20/0/160/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 43698753208",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-15: \"318 merge ja och drift ja\"",
    "supabase_migrations.schema_migrations 20261115092104"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
