# Kvitto: 523 i drift (2026-12-29)

**Beslut:** Tobias ja för 523 står i `supabase/migrations/DRIFT_JA.json` (2026-12-28: "allt kan sättas i drift med mitt ja"). GitHub Actions run 52473310935 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/523_provarstopp.sql` |
| Filens sha256 (godkänd) | `9c527c296bb6ceaa699847ef058aa44aed71c8cf65be0e7119a676fc0471cff0` |
| main | `d9deb84eb37d538a0300c68fab3b6bbd3a2a6761` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261229073113` |
| Namn | `523_provarstopp` |
| Installationstid | 2026-12-29 07:31:14 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '523 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 52473310935', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 1 *** 0 *** / zeus_selftest_provarstopp_523 3/3 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`4a2494df89c8be46e462395384374464`), en sats | lika |
| Självtest i drift | zeus_selftest_provarstopp_523 3/3 |
| DDL-vakt | 13 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 48/0/180/1 → 48/0/180/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende 84749bb4 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1853
- ärende 7a6f900d merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1854

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-29T07:31:14Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "d9deb84eb37d538a0300c68fab3b6bbd3a2a6761",
  "migration_ledger": [
    {
      "version": "20261229073113",
      "name": "523_provarstopp",
      "checksum_md5": "4a2494df89c8be46e462395384374464",
      "sha256": "6a83ef60b3918f4bd30092d09db80ed2a1d6270f21a13428c0dfc3849777736b",
      "checksum_avser": "markörraden plus supabase/migrations/523_provarstopp.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_provarstopp_523 3/3"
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
    "GitHub Actions run 52473310935",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-28: \"allt kan sättas i drift med mitt ja\"",
    "supabase_migrations.schema_migrations 20261229073113"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
