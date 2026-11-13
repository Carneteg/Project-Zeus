# Kvitto: 305 i drift (2026-11-13)

**Beslut:** Tobias ja för 305 står i `supabase/migrations/DRIFT_JA.json` (2026-11-13: "305 ja"). GitHub Actions run 43382616339 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/305_pagar_nu_rapport.sql` |
| Filens sha256 (godkänd) | `436f0b1704a655dcf866db12acdcb20a5bd33e07d8467726c411c46050b6cf3d` |
| main | `9b45616e10ffa65ee265ac66ca4c3255f4d6606a` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261113070106` |
| Namn | `305_pagar_nu_rapport` |
| Installationstid | 2026-11-13 07:01:06 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '305 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 43382616339', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 6 *** 0 *** / zeus_selftest_pagar_nu_305 3/3 |
| Lagrad md5 = md5 av körtexten (`db190074f4c9d3be95cf3454950026f9`), en sats | lika |
| Självtest i drift | zeus_selftest_pagar_nu_305 3/3 |
| DDL-vakt | 7 rader med markören, 7 räknade som incident, 0 andra |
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
- ärende 0f8fc352 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #555
- ärende b30d1a36 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #734
- ärende d2661b40 ddl_vakt (6 gånger): Migration 270 kördes utan ägarens ja
- ärende 7af66a9c merge_vakt (1 gånger): Merge utan leveranskvitto: PR #737
- ärende fa21d066 ddl_vakt (1 gånger): Migration 294 kördes utan ägarens ja
- ärende ab895bde ddl_vakt (5 gånger): Migration 295 kördes utan ägarens ja

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-13T07:01:06Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "9b45616e10ffa65ee265ac66ca4c3255f4d6606a",
  "migration_ledger": [
    {
      "version": "20261113070106",
      "name": "305_pagar_nu_rapport",
      "checksum_md5": "db190074f4c9d3be95cf3454950026f9",
      "sha256": "92f5d3494c906d644848bcfddebf1b0a5cc2019cdd8d0a8ac1d8c73797f696e4",
      "checksum_avser": "markörraden plus supabase/migrations/305_pagar_nu_rapport.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_pagar_nu_305 3/3"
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
    "GitHub Actions run 43382616339",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-13: \"305 ja\"",
    "supabase_migrations.schema_migrations 20261113070106"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```

## Avläsning i drift (Claude Code, 2026-11-13 08:05 CET, bara SELECT)

- `supabase_migrations.schema_migrations`: `20261113070106` / `305_pagar_nu_rapport` (efter `20261113051559` / `304_pagar_nu`).
- `zeus_selftest_pagar_nu_305()`: 3 av 3 delar ok. `zeus_selftest_pagar_nu_304()`: 6 av 6 delar ok.
- `zeus_agent_pr_rapport_klar()` finns; bara service_role får köra den (authenticated och anon nekas).
- `zeus_agent_pr_rapport.senast_at` = 2026-11-13 08:01:31 CET. Agentaktivitetens körning efter mergen anropade alltså `zeus_agent_pr_rapport_klar()` efter sista omgången.
- `zeus_pagar_nu`: 3 PR-rader (#775 codex, #778 codex, #782 claude_code) med `kalla_at` 08:01 (= `senast_at`), och 4 driftrader (131, 222, 269 väntar på ja; 282 godkänd och väntar på installation).
- Supabase advisors (security): 20 INFO / 0 ERROR / 159 WARN (authenticated_security_definer_function_executable) / 1 WARN (auth_leaked_password_protection), oförändrat.
