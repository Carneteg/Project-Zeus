# Kvitto: 539 i drift (2027-01-02)

**Beslut:** Tobias ja för 539 står i `supabase/migrations/DRIFT_JA.json` (2027-01-01: "Ja, bygg och simulera"). GitHub Actions run 53291307101 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/539_projektminne.sql` |
| Filens sha256 (godkänd) | `8975cb8aa09117e582d84ee6997082e8933523b5ef995aff4e1cec0763c17d13` |
| main | `acc1642c9d524aad6d6b4e07ca00ec9a31bb9382` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20270102113232` |
| Namn | `539_projektminne` |
| Installationstid | 2027-01-02 11:32:32 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '539 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 53291307101', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_projektminne_539 4/4 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`68ea6018cd86fd592ec90819988ba02a`), en sats | lika |
| Självtest i drift | zeus_selftest_projektminne_539 4/4 |
| DDL-vakt | 13 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 49/0/180/1 → 49/0/180/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende d01c5d8c merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1936
- ärende 23614ad6 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1938
- ärende 365d2020 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1944

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2027-01-02T11:32:32Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "acc1642c9d524aad6d6b4e07ca00ec9a31bb9382",
  "migration_ledger": [
    {
      "version": "20270102113232",
      "name": "539_projektminne",
      "checksum_md5": "68ea6018cd86fd592ec90819988ba02a",
      "sha256": "62df4ed21d76f165b64b8ebafccd60f619724ff4472a007fbe587144d6dc5582",
      "checksum_avser": "markörraden plus supabase/migrations/539_projektminne.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_projektminne_539 4/4"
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
    "GitHub Actions run 53291307101",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2027-01-01: \"Ja, bygg och simulera\"",
    "supabase_migrations.schema_migrations 20270102113232"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
