# Kvitto: 506 i drift (2026-12-24)

**Beslut:** Tobias ja för 506 står i `supabase/migrations/DRIFT_JA.json` (2026-12-24: "Ja, när allt är grönt"). GitHub Actions run 51538694774 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/506_felutredning_och_nattprov.sql` |
| Filens sha256 (godkänd) | `f9f3ebf3aadd0072c6c18ce9d6a8aa8c27b6703ca36a7155b04868d43e7cb924` |
| main | `678bff99fb2ce031d7a9128d3d74d9b78a3a2b77` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261224074535` |
| Namn | `506_felutredning_och_nattprov` |
| Installationstid | 2026-12-24 07:45:35 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '506 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 51538694774', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_natt_506 6/6 definer: 1/1 |
| Lagrad md5 = md5 av körtexten (`97046238b197f03a18e333c48c629a36`), en sats | lika |
| Självtest i drift | zeus_selftest_natt_506 6/6 |
| DDL-vakt | 22 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 47/0/179/1 → 47/0/180/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende ca945505 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1627
- ärende 986579c1 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1752
- ärende bc01e5f4 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1756

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-24T07:45:35Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "678bff99fb2ce031d7a9128d3d74d9b78a3a2b77",
  "migration_ledger": [
    {
      "version": "20261224074535",
      "name": "506_felutredning_och_nattprov",
      "checksum_md5": "97046238b197f03a18e333c48c629a36",
      "sha256": "1b512ab1f71ccb0d2383d75dccc65736242c1f09fa0961a4ddcca548dd177d76",
      "checksum_avser": "markörraden plus supabase/migrations/506_felutredning_och_nattprov.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_natt_506 6/6"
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
      "utfall": "47/0/180/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 51538694774",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-24: \"Ja, när allt är grönt\"",
    "supabase_migrations.schema_migrations 20261224074535"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
