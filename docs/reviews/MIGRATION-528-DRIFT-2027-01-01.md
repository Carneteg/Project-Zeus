# Kvitto: 528 i drift (2027-01-01)

**Beslut:** Tobias ja för 528 står i `supabase/migrations/DRIFT_JA.json` (2026-12-28: "allt kan sättas i drift med mitt ja"). GitHub Actions run 53165601494 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/528_provbudget.sql` |
| Filens sha256 (godkänd) | `5d3e36577c82ecbffc05d7183c239cb34ad6ae8f888be1fce9081446bc9cb13c` |
| main | `10fba532b6a2c54ae734f9e95cfa4033213dca7f` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20270101162545` |
| Namn | `528_provbudget` |
| Installationstid | 2027-01-01 16:25:45 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '528 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 53165601494', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_provbudget_528 3/3 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`1b184a0ed956a5d81850fc767988597d`), en sats | lika |
| Självtest i drift | rader: inga / zeus_selftest_provbudget_528 3/3 |
| DDL-vakt | 1 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 49/0/180/1 → 49/0/180/1 |
| Ja på drift_migration i beslutskön | inget |

paket_sha256: `630caf5353980d636a8437c945c678422d2130407b2a85354717b706bcf0ceb2`.
test_sha256: `65d3c682cf97dc8c73460de60c8eb93414aab2ce1b83f9bd0ba24e4268e6ff43`.
## Väntande larm efter körningen

- ärende 67c26d58 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1912

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2027-01-01T16:25:45Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "10fba532b6a2c54ae734f9e95cfa4033213dca7f",
  "migration_ledger": [
    {
      "version": "20270101162545",
      "name": "528_provbudget",
      "checksum_md5": "1b184a0ed956a5d81850fc767988597d",
      "sha256": "9d7ad435bb8f37465142153f7396a8c3292580a4b7b3719f2f739c247c55d29d",
      "checksum_avser": "markörraden plus supabase/migrations/528_provbudget.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "rader: inga / zeus_selftest_provbudget_528 3/3"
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
    "GitHub Actions run 53165601494",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-28: \"allt kan sättas i drift med mitt ja\"",
    "supabase_migrations.schema_migrations 20270101162545"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
