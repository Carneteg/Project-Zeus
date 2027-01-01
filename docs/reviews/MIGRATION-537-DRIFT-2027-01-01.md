# Kvitto: 537 i drift (2027-01-01)

**Beslut:** Tobias ja för 537 står i `supabase/migrations/DRIFT_JA.json` (2027-01-01: "Fast kontroll i koden"). GitHub Actions run 53134942194 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/537_supportprov_svarstext.sql` |
| Filens sha256 (godkänd) | `7b792fba94972260193ea78c4fce3e92e2f6c9ef2531c307a8039da276facb85` |
| main | `3fbe319829b35c0fc965f39052ff72bbaf6188a3` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20270101115638` |
| Namn | `537_supportprov_svarstext` |
| Installationstid | 2027-01-01 11:56:39 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '537 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 53134942194', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_supportprov_svarstext_537 4/4 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`45c8f27c70b450bbed1588e692a0acf2`), en sats | lika |
| Självtest i drift | rader: inga / zeus_selftest_supportprov_svarstext_537 4/4 |
| DDL-vakt | 2 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 49/0/180/1 → 49/0/180/1 |
| Ja på drift_migration i beslutskön | inget |

paket_sha256: `630caf5353980d636a8437c945c678422d2130407b2a85354717b706bcf0ceb2`.
test_sha256: `d5676faee9ea778c447ffad5f3a60cd4c0fced588962fd66c9eb764bb8783d9f`.
## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2027-01-01T11:56:39Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "3fbe319829b35c0fc965f39052ff72bbaf6188a3",
  "migration_ledger": [
    {
      "version": "20270101115638",
      "name": "537_supportprov_svarstext",
      "checksum_md5": "45c8f27c70b450bbed1588e692a0acf2",
      "sha256": "65678f502ce2ffe77bf67d9926ee6f4719f508ef402c048f06be0c6c8a759022",
      "checksum_avser": "markörraden plus supabase/migrations/537_supportprov_svarstext.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "rader: inga / zeus_selftest_supportprov_svarstext_537 4/4"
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
    "GitHub Actions run 53134942194",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2027-01-01: \"Fast kontroll i koden\"",
    "supabase_migrations.schema_migrations 20270101115638"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
