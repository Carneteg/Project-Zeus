# Kvitto: 515 i drift (2026-12-26)

**Beslut:** Tobias ja för 515 står i `supabase/migrations/DRIFT_JA.json` (2026-12-26: "Ja, när allt är grönt"). GitHub Actions run 51965900271 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/515_omstart_efter_k1.sql` |
| Filens sha256 (godkänd) | `7aa523b2030d49aad5b4bf76d20fb99ca29acfa085201467f9aad0da681ec5f8` |
| main | `0f411b9f8ccbc3ba84c224e1089bade1d9331c43` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261226150958` |
| Namn | `515_omstart_efter_k1` |
| Installationstid | 2026-12-26 15:09:59 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '515 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 51965900271', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 1 *** 0 *** / zeus_selftest_omstart_k1_515 5/5 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`9ef54d3a933a1ded7990b70f82251ba6`), en sats | lika |
| Självtest i drift | zeus_selftest_omstart_k1_515 5/5 |
| DDL-vakt | 10 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 48/0/180/1 → 48/0/180/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende 1b016e9f merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1758
- ärende ad523e74 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1767
- ärende 54f288e6 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1787

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-26T15:09:59Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "0f411b9f8ccbc3ba84c224e1089bade1d9331c43",
  "migration_ledger": [
    {
      "version": "20261226150958",
      "name": "515_omstart_efter_k1",
      "checksum_md5": "9ef54d3a933a1ded7990b70f82251ba6",
      "sha256": "9426d5e4fa178fb66f4ac27c03745c01511a85e07a0f99e98247e58ee41ba28e",
      "checksum_avser": "markörraden plus supabase/migrations/515_omstart_efter_k1.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_omstart_k1_515 5/5"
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
      "utfall": "48/0/180/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 51965900271",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-26: \"Ja, när allt är grönt\"",
    "supabase_migrations.schema_migrations 20261226150958"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
