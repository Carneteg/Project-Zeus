# Kvitto: 247 i drift (2026-11-07)

**Beslut:** Tobias ja för 247 står i `supabase/migrations/DRIFT_JA.json` (2026-11-06: "Tobias ja i chatten 2026-11-06: drift för 247, 248, 250 och importen (237)"). GitHub Actions run 42335172157 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/247_jev_typade_beslut.sql` |
| Filens sha256 (godkänd) | `098dc3405764bf81653cb69df2bfbba68218447e6dedf515bfc57587d9e479f9` |
| main | `90c5379649caa201540509a3164c18611444c096` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261107034231` |
| Namn | `247_jev_typade_beslut` |
| Installationstid | 2026-11-07 03:42:32 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '247 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 42335172157', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 1 *** 0 *** *** 1 *** 0 *** / zeus_selftest_search_path_konstanter 2/2 zeus_selftest_openai_aistudio_244 7/7 zeus_selftest_jev_grind 3/3 zeus_selftest_jev_247 11/11 |
| Lagrad md5 = md5 av körtexten (`b79c3c8bdb0b02b59b8ac3ac38ce44da`), en sats | lika |
| Självtest i drift | zeus_selftest_search_path_konstanter 2/2 zeus_selftest_openai_aistudio_244 7/7 zeus_selftest_jev_grind 3/3 zeus_selftest_jev_247 11/11 |
| DDL-vakt | 29 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 13/0/145/1 → 13/0/145/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- fråga b5c656b6 merge_vakt: Merge utanför verkställaren: PR #601

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-07T03:42:32Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "90c5379649caa201540509a3164c18611444c096",
  "migration_ledger": [
    {
      "version": "20261107034231",
      "name": "247_jev_typade_beslut",
      "checksum_md5": "b79c3c8bdb0b02b59b8ac3ac38ce44da",
      "sha256": "49d92561633ed5299af3ec01967d7209bfcbdfaf8b386fb4e58ef729d513d170",
      "checksum_avser": "markörraden plus supabase/migrations/247_jev_typade_beslut.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_search_path_konstanter 2/2 zeus_selftest_openai_aistudio_244 7/7 zeus_selftest_jev_grind 3/3 zeus_selftest_jev_247 11/11"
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
      "utfall": "13/0/145/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 42335172157",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-06: \"Tobias ja i chatten 2026-11-06: drift för 247, 248, 250 och importen (237)\"",
    "supabase_migrations.schema_migrations 20261107034231"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
