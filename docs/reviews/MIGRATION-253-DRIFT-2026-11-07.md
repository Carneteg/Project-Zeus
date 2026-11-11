# Kvitto: 253 i drift (2026-11-07)

**Beslut:** Tobias ja för 253 står i `supabase/migrations/DRIFT_JA.json` (2026-11-06: "243, 249, 251, 252 nd 253 is yes"). GitHub Actions run 42347422400 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/253_beslutsrouting.sql` |
| Filens sha256 (godkänd) | `a62d95c69d4653783d4290067a2f21864e81b2b145286aa9e26c2dd704f5d23c` |
| main | `64bb05f47bba5403f4b9e47bac4e7625aebd5724` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261107063225` |
| Namn | `253_beslutsrouting` |
| Installationstid | 2026-11-07 06:32:25 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '253 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 42347422400', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 116 *** 0 *** *** 4 *** 0 *** / zeus_selftest_larm_217 8/8 zeus_selftest_merge_auto_246 6/6 zeus_selftest_beslutsko_ekonomi 5/5 zeus_selftest_beslutsloop 10/10 zeus_selftest_byggorder 16/16 zeus_selftest_forbedomning 9/9 zeus_selftest_korningstak_245 11/11 zeus_selftest_projektregel 4/4 zeus_selftest_sjalvlakning 6/6 zeus_selftest_start_utan_schema 5/5 zeus_selftest_styrskydd 9/9 zeus_selftest_beslutsrouting_253 19/19 |
| Lagrad md5 = md5 av körtexten (`f0d7bd70d5ca817a1295155e30fe9493`), en sats | lika |
| Självtest i drift | zeus_selftest_larm_217 8/8 zeus_selftest_merge_auto_246 6/6 zeus_selftest_beslutsko_ekonomi 5/5 zeus_selftest_beslutsloop 10/10 zeus_selftest_byggorder 16/16 zeus_selftest_forbedomning 9/9 zeus_selftest_korningstak_245 11/11 zeus_selftest_projektregel 4/4 zeus_selftest_sjalvlakning 6/6 zeus_selftest_start_utan_schema 5/5 zeus_selftest_styrskydd 9/9 zeus_selftest_beslutsrouting_253 19/19 |
| DDL-vakt | 93 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 15/0/147/1 → 15/0/148/1 |
| Ja på drift_migration i beslutskön | 21ec8498 |

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-07T06:32:25Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "64bb05f47bba5403f4b9e47bac4e7625aebd5724",
  "migration_ledger": [
    {
      "version": "20261107063225",
      "name": "253_beslutsrouting",
      "checksum_md5": "f0d7bd70d5ca817a1295155e30fe9493",
      "sha256": "fb3be43ec909f7e1079fdabdb8d5b249286ad75afb3077ab28e8c5cd9dfbf733",
      "checksum_avser": "markörraden plus supabase/migrations/253_beslutsrouting.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_larm_217 8/8 zeus_selftest_merge_auto_246 6/6 zeus_selftest_beslutsko_ekonomi 5/5 zeus_selftest_beslutsloop 10/10 zeus_selftest_byggorder 16/16 zeus_selftest_forbedomning 9/9 zeus_selftest_korningstak_245 11/11 zeus_selftest_projektregel 4/4 zeus_selftest_sjalvlakning 6/6 zeus_selftest_start_utan_schema 5/5 zeus_selftest_styrskydd 9/9 zeus_selftest_beslutsrouting_253 19/19"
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
      "utfall": "15/0/148/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 42347422400",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-06: \"243, 249, 251, 252 nd 253 is yes\"",
    "supabase_migrations.schema_migrations 20261107063225"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
