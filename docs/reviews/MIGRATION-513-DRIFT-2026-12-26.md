# Kvitto: 513 i drift (2026-12-26)

**Beslut:** Tobias ja för 513 står i `supabase/migrations/DRIFT_JA.json` (2026-12-26: "Ja, sätt i drift"). GitHub Actions run 51908144323 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/513_omstart_av_stoppad_del.sql` |
| Filens sha256 (godkänd) | `1ef657d4892377efded9a8a666a215b5ce21d6fa79ecffbd76a37f1a4b45e47d` |
| main | `b85fd67529a86bda2cfc9eb283e3a6ff043af523` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261226061900` |
| Namn | `513_omstart_av_stoppad_del` |
| Installationstid | 2026-12-26 06:19:00 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '513 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 51908144323', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_omstart_513 5/5 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`3362c2a1e4623346b6b2e3008e7ffb98`), en sats | lika |
| Självtest i drift | zeus_selftest_omstart_513 5/5 |
| DDL-vakt | 16 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 48/0/180/1 → 48/0/180/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende 1b016e9f merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1758
- ärende ad523e74 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1767
- ärende b96dad18 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1803
- ärende a1e0f7b5 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1802

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-26T06:19:00Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "b85fd67529a86bda2cfc9eb283e3a6ff043af523",
  "migration_ledger": [
    {
      "version": "20261226061900",
      "name": "513_omstart_av_stoppad_del",
      "checksum_md5": "3362c2a1e4623346b6b2e3008e7ffb98",
      "sha256": "97558609b1fbd7395a22768525a77307855233ff5e399735cc0c2b0bef3d68f2",
      "checksum_avser": "markörraden plus supabase/migrations/513_omstart_av_stoppad_del.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_omstart_513 5/5"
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
    "GitHub Actions run 51908144323",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-26: \"Ja, sätt i drift\"",
    "supabase_migrations.schema_migrations 20261226061900"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
