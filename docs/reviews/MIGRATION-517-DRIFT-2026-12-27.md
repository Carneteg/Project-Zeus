# Kvitto: 517 i drift (2026-12-27)

**Beslut:** Tobias ja för 517 står i `supabase/migrations/DRIFT_JA.json` (2026-12-27: "Ja, när allt är grönt"). GitHub Actions run 52094498114 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/517_slutrelease.sql` |
| Filens sha256 (godkänd) | `9395b9cdcf60601da0db0010763583a903b8c72f18cbd55f19ce69a40ddc8f11` |
| main | `cbeec6a0d3b2a58fdf14481ea8d7c0de6a10d04e` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261227102511` |
| Namn | `517_slutrelease` |
| Installationstid | 2026-12-27 10:25:13 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '517 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 52094498114', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_slutrelease_517 4/4 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`63a2314b4da9f1a80e8bb98ba3931ef7`), en sats | lika |
| Självtest i drift | zeus_selftest_slutrelease_517 4/4 |
| DDL-vakt | 6 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 48/0/180/1 → 48/0/180/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende 1b016e9f merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1758
- ärende ad523e74 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1767
- ärende 504d3eac merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1823
- ärende f71d1726 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1826

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-27T10:25:13Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "cbeec6a0d3b2a58fdf14481ea8d7c0de6a10d04e",
  "migration_ledger": [
    {
      "version": "20261227102511",
      "name": "517_slutrelease",
      "checksum_md5": "63a2314b4da9f1a80e8bb98ba3931ef7",
      "sha256": "4a698b422e0647ed9920ef2ad8a88976259b3d1f1bcc6ac7509c09a49c5121bf",
      "checksum_avser": "markörraden plus supabase/migrations/517_slutrelease.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_slutrelease_517 4/4"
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
      "utfall": "48/0/180/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 52094498114",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-27: \"Ja, när allt är grönt\"",
    "supabase_migrations.schema_migrations 20261227102511"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
