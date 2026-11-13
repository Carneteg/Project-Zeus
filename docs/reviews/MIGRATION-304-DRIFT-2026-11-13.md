# Kvitto: 304 i drift (2026-11-13)

**Beslut:** Tobias ja för 304 står i `supabase/migrations/DRIFT_JA.json` (2026-11-13: "merga - ja 777 och 304 ja"). GitHub Actions run 43370823745 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/304_pagar_nu.sql` |
| Filens sha256 (godkänd) | `95e8640915ac9f33eea536014b1e08ca47758bc50a859164df0c517f11b009b5` |
| main | `c2bce1186d6fb413ccddfcfa9d13252c6ec05d2e` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261113051559` |
| Namn | `304_pagar_nu` |
| Installationstid | 2026-11-13 05:16:00 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '304 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 43370823745', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 33 *** 0 *** *** 9 *** 0 *** / zeus_selftest_pagar_nu_304 6/6 |
| Lagrad md5 = md5 av körtexten (`0431d1cb4675efcd3f82c1e0b152dfcf`), en sats | lika |
| Självtest i drift | zeus_selftest_pagar_nu_304 6/6 |
| DDL-vakt | 10 rader med markören, 10 räknade som incident, 0 andra |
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
  "verified_at": "2026-11-13T05:16:00Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "c2bce1186d6fb413ccddfcfa9d13252c6ec05d2e",
  "migration_ledger": [
    {
      "version": "20261113051559",
      "name": "304_pagar_nu",
      "checksum_md5": "0431d1cb4675efcd3f82c1e0b152dfcf",
      "sha256": "81c0f8365fa05084d0a9d2171da2953ba92ef8f9f15447c1d45ccb04013a9c3e",
      "checksum_avser": "markörraden plus supabase/migrations/304_pagar_nu.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_pagar_nu_304 6/6"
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
    "GitHub Actions run 43370823745",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-13: \"merga - ja 777 och 304 ja\"",
    "supabase_migrations.schema_migrations 20261113051559"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```

## Avläsning i drift (Claude Code, 2026-11-13 06:20 CET, bara SELECT)

- `supabase_migrations.schema_migrations`: senaste rad `20261113051559` / `304_pagar_nu`.
- `zeus_selftest_pagar_nu_304()`: 6 av 6 delar ok.
- `zeus_agent_pr` per agent efter omklassningen: claude_code 168, codex 86, drift 29, kimi 17, zeus_byggare 7, annat 3, research 2. Kvittogrenarna (`zeus-drift-godkand/`) och Kimis grenar (`kimi/`) är inte längre `annat`.
- `zeus_agent_pr` senast rapporterad 2026-11-13 05:15:27 UTC: rapporteringen startades av PR-händelsen (pull_request_target) i stället för bara av schemat.
- `zeus_drift_vantar`: 0 rader direkt efter installationen; listan fylls vid nästa rapport.
- Supabase advisors (security): 20 INFO / 0 ERROR / 159 WARN (authenticated_security_definer_function_executable) / 1 WARN (auth_leaked_password_protection), oförändrat.
