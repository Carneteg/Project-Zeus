# Kvitto: 512 i drift (2026-12-25)

**Beslut:** Tobias ja för 512 står i `supabase/migrations/DRIFT_JA.json` (2026-12-25: "Ja, när allt är grönt"). GitHub Actions run 51785968961 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/512_hela_gapet.sql` |
| Filens sha256 (godkänd) | `66f7b8b99de440104367a70ddcef39ffc942c1b319bc3bc8a08ae7441a8822f8` |
| main | `5a1d82a61682e9800a5a750d69781601a25d8414` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261225123620` |
| Namn | `512_hela_gapet` |
| Installationstid | 2026-12-25 12:36:20 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '512 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 51785968961', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_hela_gapet_512 5/5 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`6f4ed53b35a9b914d8aa19d748fd3614`), en sats | lika |
| Självtest i drift | zeus_selftest_hela_gapet_512 5/5 |
| DDL-vakt | 3 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 47/0/180/1 → 47/0/180/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende 1b016e9f merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1758
- ärende ad523e74 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1767
- ärende 0b2f109d merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1769
- ärende d80afba0 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1790

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-25T12:36:20Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "5a1d82a61682e9800a5a750d69781601a25d8414",
  "migration_ledger": [
    {
      "version": "20261225123620",
      "name": "512_hela_gapet",
      "checksum_md5": "6f4ed53b35a9b914d8aa19d748fd3614",
      "sha256": "2b8d10340f264aed434711dcbe1adb0c4bd07136c43f9821b5f6f5aaab7af44a",
      "checksum_avser": "markörraden plus supabase/migrations/512_hela_gapet.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_hela_gapet_512 5/5"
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
    "GitHub Actions run 51785968961",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-25: \"Ja, när allt är grönt\"",
    "supabase_migrations.schema_migrations 20261225123620"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
