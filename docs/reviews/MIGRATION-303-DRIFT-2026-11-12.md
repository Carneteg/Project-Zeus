# Kvitto: 303 i drift (2026-11-12)

**Beslut:** Tobias ja för 303 står i `supabase/migrations/DRIFT_JA.json` (2026-11-12: "303 ja"). GitHub Actions run 43297874746 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/303_leverantorsborttag_516.sql` |
| Filens sha256 (godkänd) | `f39a98132a0b6b7a0c48e93bc42e6406d84823db1648e505bc760bb0db72f540` |
| main | `592717c6a15d4d15d5254e6ddcdd48fe05508acc` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261112201237` |
| Namn | `303_leverantorsborttag_516` |
| Installationstid | 2026-11-12 20:12:37 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '303 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 43297874746', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 11 *** 0 *** *** 0 *** 2 *** *** 0 *** 2 *** *** 0 *** 2 *** *** 32 *** 4 *** *** 16 *** 0 *** *** 5 *** 0 *** / zeus_selftest_leverantorsborttag_303 9/9 |
| Lagrad md5 = md5 av körtexten (`9cbc9d01c0efa166570f0318a0b07a44`), en sats | lika |
| Självtest i drift | zeus_selftest_leverantorsborttag_303 9/9 |
| DDL-vakt | 12 rader med markören, 12 räknade som incident, 0 andra |
| Advisors före → efter | 20/0/159/1 → 20/0/159/1 |
| Ja på drift_migration i beslutskön | inget |

## Känt brus: incidentärende

253:s DDL-vakt godtar en körning med markören bara när Tobias ja på `drift_migration` för numret är högst 24 timmar gammalt. Det fanns inte, så körningen blev ett incidentärende (`zeus_arende`, källa `ddl_vakt`). Tobias ja i `supabase/migrations/DRIFT_JA.json` är beviset; ärendet stängs med hänvisning till det här kvittot. Följduppgift: en kvittotyp för körningar med ja i listan (docs/zeus/DRIFT.md).

## Väntande larm efter körningen

- ärende fdcee710 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #673
- ärende 5c6d6e69 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #727
- ärende 8df166f9 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #731
- ärende a644e01a merge_vakt (1 gånger): Merge utan leveranskvitto: PR #726
- ärende 5dc57298 ddl_vakt (1 gånger): Migration 284 kördes utan ägarens ja
- ärende f8e55134 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #730
- ärende 3c7caf2f ddl_vakt (1 gånger): Migration 268 kördes utan ägarens ja
- ärende 71f67e3d merge_vakt (1 gånger): Merge utan leveranskvitto: PR #733
- ärende 119afd9f ddl_vakt (1 gånger): Migration 285 kördes utan ägarens ja
- ärende 5ecdad0d ddl_vakt (8 gånger): Migration 271 kördes utan ägarens ja
- ärende fc956515 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #732
- ärende cf87eb73 ddl_vakt (4 gånger): Migration 292 kördes utan ägarens ja
- ärende bdb79599 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #738
- ärende df151a25 ddl_vakt (3 gånger): Migration 287 kördes utan ägarens ja
- ärende b30d1a36 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #734
- ärende 0f8fc352 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #555
- ärende d2661b40 ddl_vakt (6 gånger): Migration 270 kördes utan ägarens ja
- ärende 7af66a9c merge_vakt (1 gånger): Merge utan leveranskvitto: PR #737
- ärende fa21d066 ddl_vakt (1 gånger): Migration 294 kördes utan ägarens ja
- ärende ab895bde ddl_vakt (5 gånger): Migration 295 kördes utan ägarens ja

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-12T20:12:37Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "592717c6a15d4d15d5254e6ddcdd48fe05508acc",
  "migration_ledger": [
    {
      "version": "20261112201237",
      "name": "303_leverantorsborttag_516",
      "checksum_md5": "9cbc9d01c0efa166570f0318a0b07a44",
      "sha256": "8923636f7aec8a7c1f278c5d6691e456ac9f7d6bdfa67cbf3b7dbc7e93db8bfc",
      "checksum_avser": "markörraden plus supabase/migrations/303_leverantorsborttag_516.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_leverantorsborttag_303 9/9"
    },
    {
      "namn": "lagrad md5 = körtexten",
      "utfall": "pass"
    },
    {
      "namn": "DDL-vakt",
      "utfall": "incident (känt brus)"
    }
  ],
  "security_checks": [
    {
      "namn": "Supabase advisors (security)",
      "utfall": "20/0/159/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 43297874746",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-12: \"303 ja\"",
    "supabase_migrations.schema_migrations 20261112201237"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```

## Avläsning i drift (Claude Code, 2026-11-12 21:15 CET, bara SELECT)

- `supabase_migrations.schema_migrations`: senaste rad `20261112201237` / `303_leverantorsborttag_516`.
- `zeus_selftest_leverantorsborttag_303()`: 9 av 9 delar ok.
- `zeus_providers`: anthropic, deepseek, gemini_aistudio, gemini_vertex_eu, jev, mistral, moonshot, openai, xiaomi_mimo (9). deepinfra och nebius finns inte kvar.
- `zeus_routing` och `zeus_model_prices` för deepinfra och nebius: 0 rader.
- Nycklar av typerna deepinfra, nebius, composio, glasser och qodo: 16 rader kvar, 0 aktiva.
- `zeus_secret_audit` för dessa nycklar: 254 rader (238 före migrationen plus 16 loggrader 'inaktiverad'); historiken är orörd.
- `zeus_leverantorsborttag_303` (återställningskopian): 12 rader.
- Supabase advisors (security): 20 INFO / 0 ERROR / 159 WARN (authenticated_security_definer_function_executable) / 1 WARN (auth_leaked_password_protection), oförändrat mot före.
