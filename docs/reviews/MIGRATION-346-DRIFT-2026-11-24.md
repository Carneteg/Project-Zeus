# Kvitto: 346 i drift (2026-11-24)

**Beslut:** Tobias ja för 346 står i `supabase/migrations/DRIFT_JA.json` (2026-11-23: "ja 346 badf2d02"). GitHub Actions run 45309823404 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/346_validerade_startsteg.sql` |
| Filens sha256 (godkänd) | `badf2d029057b47cdca14a9145768a6598f2ec0108c4dd85e46b8a627e53a675` |
| main | `85579db00c7e4560f8bd933c021a18d9243647c4` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261124020627` |
| Namn | `346_validerade_startsteg` |
| Installationstid | 2026-11-24 02:06:27 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '346 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 45309823404', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_k2_346 1/1 |
| Lagrad md5 = md5 av körtexten (`7f6533a7a6dc26cdeb5a3abfd140140f`), en sats | lika |
| Självtest i drift | zeus_selftest_k2_346 1/1 |
| DDL-vakt | 2 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 26/0/162/1 → 26/0/162/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende a3f8d3f0 merge_vakt (1 gånger): Push till main utan PR: c305723
- ärende 4f8e5310 ddl_vakt (2 gånger): Schemaändring utanför driftflödet
- ärende 8d232335 ddl_vakt (1 gånger): Schemaändring utanför driftflödet
- ärende e0d1be3a merge_vakt (1 gånger): Merge utan leveranskvitto: PR #901
- ärende ca4a37d6 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #961
- ärende fae6a07f merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1026

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-24T02:06:27Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "85579db00c7e4560f8bd933c021a18d9243647c4",
  "migration_ledger": [
    {
      "version": "20261124020627",
      "name": "346_validerade_startsteg",
      "checksum_md5": "7f6533a7a6dc26cdeb5a3abfd140140f",
      "sha256": "e8a6c0301ee6f71a51fea512011211b20a4567ed83c3b575510c62ebd623945f",
      "checksum_avser": "markörraden plus supabase/migrations/346_validerade_startsteg.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_k2_346 1/1"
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
      "utfall": "26/0/162/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 45309823404",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-23: \"ja 346 badf2d02\"",
    "supabase_migrations.schema_migrations 20261124020627"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
