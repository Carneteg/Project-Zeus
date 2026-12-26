# Kvitto: 510 i drift (2026-12-25)

**Beslut:** Tobias ja för 510 står i `supabase/migrations/DRIFT_JA.json` (2026-12-25: "Ja, prova och installera"). GitHub Actions run 51794608312 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/510_gemensamma_lardomar.sql` |
| Filens sha256 (godkänd) | `0ca205cfecd7c149295c8286d874dcb239d635bd5c49182fb3dfc13dde1614be` |
| main | `ea70adc0965db8ba50d4d7174cd79eb057d6f010` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261225134727` |
| Namn | `510_gemensamma_lardomar` |
| Installationstid | 2026-12-25 13:47:27 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '510 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 51794608312', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_gemensamma_lardomar_510 8/8 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`52db9f95aee715306ee718773423654c`), en sats | lika |
| Självtest i drift | zeus_selftest_gemensamma_lardomar_510 8/8 |
| DDL-vakt | 10 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 47/0/180/1 → 48/0/180/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende 1b016e9f merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1758
- ärende ad523e74 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1767
- ärende 0b2f109d merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1769
- ärende a823c679 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1793
- ärende 179e4e76 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1794
- ärende 871bd1d0 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1791
- ärende 0e995641 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1783
- ärende 645c5c5c merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1784

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-25T13:47:27Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "ea70adc0965db8ba50d4d7174cd79eb057d6f010",
  "migration_ledger": [
    {
      "version": "20261225134727",
      "name": "510_gemensamma_lardomar",
      "checksum_md5": "52db9f95aee715306ee718773423654c",
      "sha256": "4b503662f35f42e8e63fc28a3e0f3ad2bcc365fdbff19c31f36299fb517ad143",
      "checksum_avser": "markörraden plus supabase/migrations/510_gemensamma_lardomar.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_gemensamma_lardomar_510 8/8"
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
    "GitHub Actions run 51794608312",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-25: \"Ja, prova och installera\"",
    "supabase_migrations.schema_migrations 20261225134727"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
