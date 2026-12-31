# Kvitto: 456 i drift (2026-12-24)

**Beslut:** Tobias ja för 456 står i `supabase/migrations/DRIFT_JA.json` (2026-12-23: "ja till drift av 456, förutsatt att grenprov, torrkörning och kontroll av externa anrop går igenom. Ja:et gäller nuvarande filversion."). GitHub Actions run 51589589896 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/456_projektlardomar.sql` |
| Filens sha256 (godkänd) | `74cfdc1dc6d420d496a9dcd5ea86f4e807437f8a28e1c16f4f4a2c2f36465a31` |
| main | `9eea9be20a12c03e293dc69997c4d83c579cd7b1` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261224125820` |
| Namn | `456_projektlardomar` |
| Installationstid | 2026-12-24 12:58:20 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '456 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 51589589896', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 3 *** 0 *** / zeus_selftest_projektlardomar_456 4/4 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`bba0263666334d3696dde535c7795fe4`), en sats | lika |
| Självtest i drift | zeus_selftest_projektlardomar_456 4/4 |
| DDL-vakt | 13 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 47/0/180/1 → 47/0/180/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende 1b016e9f merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1758
- ärende 40b9fe0e merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1760

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-24T12:58:20Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "9eea9be20a12c03e293dc69997c4d83c579cd7b1",
  "migration_ledger": [
    {
      "version": "20261224125820",
      "name": "456_projektlardomar",
      "checksum_md5": "bba0263666334d3696dde535c7795fe4",
      "sha256": "b9b241ca2d312cea201e1bbe9cc4db36fe5f0e8c57200323c47f70713fd99897",
      "checksum_avser": "markörraden plus supabase/migrations/456_projektlardomar.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_projektlardomar_456 4/4"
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
    "GitHub Actions run 51589589896",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-23: \"ja till drift av 456, förutsatt att grenprov, torrkörning och kontroll av externa anrop går igenom. Ja:et gäller nuvarande filversion.\"",
    "supabase_migrations.schema_migrations 20261224125820"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
