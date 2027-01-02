# Kvitto: 529 i drift (2027-01-02)

**Beslut:** Tobias ja för 529 står i `supabase/migrations/DRIFT_JA.json` (2027-01-02: "Sätt 529 och 48 i drift"). GitHub Actions run 53253406182 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/529_utfallsvakt.sql` |
| Filens sha256 (godkänd) | `2d02af59ca14b15fc9f240967aba83d6d139934a96533f4dc3732ef51e315568` |
| main | `4c6db8adb99a6377d592880447ec885cf0ebea59` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20270102052114` |
| Namn | `529_utfallsvakt` |
| Installationstid | 2027-01-02 05:21:24 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '529 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 53253406182', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_utfallsvakt_529 3/3 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`346b9919971abc363a9a3b32fe0887c2`), en sats | lika |
| Självtest i drift | rader: inga / zeus_selftest_utfallsvakt_529 3/3 |
| DDL-vakt | 3 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 49/0/180/1 → 49/0/180/1 |
| Ja på drift_migration i beslutskön | inget |

paket_sha256: `ccbde5b1fddca6a2755cf8d38c1055e7bbd4dd4746b6b2b7a1b9222a091cb2e5`.
test_sha256: `cf59a7a374dd303f804fa59068af1ec812eca6aa0c84b541ca0ffb271dd4cdb6`.
## Väntande larm efter körningen

- ärende d01c5d8c merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1936

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2027-01-02T05:21:24Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "4c6db8adb99a6377d592880447ec885cf0ebea59",
  "migration_ledger": [
    {
      "version": "20270102052114",
      "name": "529_utfallsvakt",
      "checksum_md5": "346b9919971abc363a9a3b32fe0887c2",
      "sha256": "e95fc86b8ce6ebaaff8e688225946b8be8b6a2b95226e734dda72a9aacf00b10",
      "checksum_avser": "markörraden plus supabase/migrations/529_utfallsvakt.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "rader: inga / zeus_selftest_utfallsvakt_529 3/3"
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
    "GitHub Actions run 53253406182",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2027-01-02: \"Sätt 529 och 48 i drift\"",
    "supabase_migrations.schema_migrations 20270102052114"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
