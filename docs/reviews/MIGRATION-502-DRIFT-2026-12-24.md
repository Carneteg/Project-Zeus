# Kvitto: 502 i drift (2026-12-24)

**Beslut:** Tobias ja för 502 står i `supabase/migrations/DRIFT_JA.json` (2026-12-24: "Ja, sätt i drift"). GitHub Actions run 51643959371 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/502_betalningskrav.sql` |
| Filens sha256 (godkänd) | `d438fdae1cc07c3d51155a678b6b863bc2193dc869dd7328dfa1f930913dbe33` |
| main | `3d12499e051cf263f211a61d08138716ab01df94` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261224182935` |
| Namn | `502_betalningskrav` |
| Installationstid | 2026-12-24 18:29:35 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '502 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 51643959371', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_betalningskrav_502 84/84 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`0d218a9cc8eacbd542ed1d71af6f99ec`), en sats | lika |
| Självtest i drift | zeus_selftest_betalningskrav_502 84/84 |
| DDL-vakt | 2 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 47/0/180/1 → 47/0/180/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende 1b016e9f merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1758
- ärende ad523e74 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1767
- ärende 81989ab4 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1731
- ärende 2847956c merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1762

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-24T18:29:35Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "3d12499e051cf263f211a61d08138716ab01df94",
  "migration_ledger": [
    {
      "version": "20261224182935",
      "name": "502_betalningskrav",
      "checksum_md5": "0d218a9cc8eacbd542ed1d71af6f99ec",
      "sha256": "1c9a00ecd64833aceda85cbb5aea09d0972ef4ac084b4c853e88fb338a789a33",
      "checksum_avser": "markörraden plus supabase/migrations/502_betalningskrav.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_betalningskrav_502 84/84"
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
    "GitHub Actions run 51643959371",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-24: \"Ja, sätt i drift\"",
    "supabase_migrations.schema_migrations 20261224182935"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
