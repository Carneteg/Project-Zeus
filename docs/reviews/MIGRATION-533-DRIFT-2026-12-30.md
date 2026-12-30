# Kvitto: 533 i drift (2026-12-30)

**Beslut:** Tobias ja för 533 står i `supabase/migrations/DRIFT_JA.json` (2026-12-29: "Nej, granskat räcker"). GitHub Actions run 52716532428 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/533_granskat_racker.sql` |
| Filens sha256 (godkänd) | `cbc936f86e9348391931d0591a0ac198848890fc555fb3c24ff73b8a5bc2a8a8` |
| main | `682a5f2d3b5e1f9d4b42639cfa8ce70c68d197f5` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261230085936` |
| Namn | `533_granskat_racker` |
| Installationstid | 2026-12-30 08:59:36 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '533 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 52716532428', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_granskat_racker_533 3/3 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`08ca5c04afffb0ac925872e6fd5237d8`), en sats | lika |
| Självtest i drift | zeus_selftest_granskat_racker_533 3/3 |
| DDL-vakt | 6 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 49/0/180/1 → 49/0/180/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende 7116bd14 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1872
- ärende f8e8cbe4 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1873
- ärende 4122d768 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1890
- ärende 5085aa56 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1850

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-30T08:59:36Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "682a5f2d3b5e1f9d4b42639cfa8ce70c68d197f5",
  "migration_ledger": [
    {
      "version": "20261230085936",
      "name": "533_granskat_racker",
      "checksum_md5": "08ca5c04afffb0ac925872e6fd5237d8",
      "sha256": "722c2649c04c224f48af9c4c0a1f7d788648e2ad53679ca1f6b8fc80f462efdf",
      "checksum_avser": "markörraden plus supabase/migrations/533_granskat_racker.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_granskat_racker_533 3/3"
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
      "utfall": "49/0/180/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 52716532428",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-29: \"Nej, granskat räcker\"",
    "supabase_migrations.schema_migrations 20261230085936"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
