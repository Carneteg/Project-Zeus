# Kvitto: 531 i drift (2026-12-31)

**Beslut:** Tobias ja för 531 står i `supabase/migrations/DRIFT_JA.json` (2026-12-29: "Ja, Pant förblir pausat"). GitHub Actions run 52908203247 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/531_support_privat_prov.sql` |
| Filens sha256 (godkänd) | `47c8c3bfea13704a6f31510ce03ded05d7594ff91f8c25a60bc6ec6ae24147db` |
| main | `679199744d33197817982d74111453cbfca1c2c1` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261231052536` |
| Namn | `531_support_privat_prov` |
| Installationstid | 2026-12-31 05:25:36 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '531 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 52908203247', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_support_privat_prov_531 3/3 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`70b8f5382a61b77d54a6ed818b4fd694`), en sats | lika |
| Självtest i drift | zeus_selftest_support_privat_prov_531 3/3 |
| DDL-vakt | 19 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 49/0/180/1 → 49/0/180/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende d8382be1 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1901

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-31T05:25:36Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "679199744d33197817982d74111453cbfca1c2c1",
  "migration_ledger": [
    {
      "version": "20261231052536",
      "name": "531_support_privat_prov",
      "checksum_md5": "70b8f5382a61b77d54a6ed818b4fd694",
      "sha256": "1ce4ae748c87f8cc362c556c33d4a95119c1f2e6aac39c6dc1ab95403890e80a",
      "checksum_avser": "markörraden plus supabase/migrations/531_support_privat_prov.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_support_privat_prov_531 3/3"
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
    "GitHub Actions run 52908203247",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-29: \"Ja, Pant förblir pausat\"",
    "supabase_migrations.schema_migrations 20261231052536"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
