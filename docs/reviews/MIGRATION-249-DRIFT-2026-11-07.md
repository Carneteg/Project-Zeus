# Kvitto: 249 i drift (2026-11-07)

**Beslut:** Tobias ja för 249 står i `supabase/migrations/DRIFT_JA.json` (2026-11-06: "243, 249, 251, 252 nd 253 is yes"). GitHub Actions run 42345766521 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/249_kostnad_och_miljofel.sql` |
| Filens sha256 (godkänd) | `cd01126cecb0dc28b636442642bf0e24995b9112f67e8272601cb02260bd6dac` |
| main | `7aabcceb8beb2bb00ad55d98d378e65984339dec` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261107061031` |
| Namn | `249_kostnad_och_miljofel` |
| Installationstid | 2026-11-07 06:10:31 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '249 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 42345766521', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 14 *** 0 *** *** 3 *** 0 *** / zeus_selftest_tidslinje 6/6 zeus_selftest_kostnad_miljo_249 13/13 |
| Lagrad md5 = md5 av körtexten (`eb251bc849bb9d788a48fb9791c893ce`), en sats | lika |
| Självtest i drift | zeus_selftest_tidslinje 6/6 zeus_selftest_kostnad_miljo_249 13/13 |
| DDL-vakt | 28 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 13/0/147/1 → 13/0/147/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- fråga 172cfbc1 merge_vakt: Merge utanför verkställaren: PR #604

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-07T06:10:31Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "7aabcceb8beb2bb00ad55d98d378e65984339dec",
  "migration_ledger": [
    {
      "version": "20261107061031",
      "name": "249_kostnad_och_miljofel",
      "checksum_md5": "eb251bc849bb9d788a48fb9791c893ce",
      "sha256": "8ce178d0e125caf1d280dc1530fc9906685789d3bfdd04cdd278baa32dfa0ba6",
      "checksum_avser": "markörraden plus supabase/migrations/249_kostnad_och_miljofel.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_tidslinje 6/6 zeus_selftest_kostnad_miljo_249 13/13"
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
      "utfall": "13/0/147/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 42345766521",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-06: \"243, 249, 251, 252 nd 253 is yes\"",
    "supabase_migrations.schema_migrations 20261107061031"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
