# Kvitto: 319 i drift (2026-11-16)

**Beslut:** Tobias ja för 319 står i `supabase/migrations/DRIFT_JA.json` (2026-11-16: "Ja, driftsätt 319"). GitHub Actions run 43813846772 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/319_rapport_uppfoljning.sql` |
| Filens sha256 (godkänd) | `f1cc407519799d06ea496d623da541132f88e0d6edef2e59b79033c9f889abf6` |
| main | `41d403776ee6f3b82091ef6d4ab26f69d1c6c746` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261116060100` |
| Namn | `319_rapport_uppfoljning` |
| Installationstid | 2026-11-16 06:01:00 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '319 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 43813846772', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_rapport_uppfoljning_319 11/11 |
| Lagrad md5 = md5 av körtexten (`dabcd3e1b4d842db747f7d62473c20e2`), en sats | lika |
| Självtest i drift | zeus_selftest_rapport_uppfoljning_319 11/11 |
| DDL-vakt | 21 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 20/0/160/1 → 20/0/160/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende 5c170ed0 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #811
- ärende f305ecf9 ddl_vakt (2 gånger): Migration 312 kördes utan ägarens ja
- ärende bcbf8b1a merge_vakt (1 gånger): Merge utan leveranskvitto: PR #812
- ärende db81d0f6 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #810
- ärende bc763001 ddl_vakt (2 gånger): Migration 313 kördes utan ägarens ja
- ärende 16b1a283 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #816
- ärende 8a1b189d merge_vakt (1 gånger): Merge utan leveranskvitto: PR #815
- ärende 59614f7a merge_vakt (1 gånger): Merge utan leveranskvitto: PR #814
- ärende cc890fc7 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #823
- ärende 39addc57 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #826
- ärende f592ab55 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #829
- ärende a3f8d3f0 merge_vakt (1 gånger): Push till main utan PR: c305723
- ärende 09b7ef11 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #827
- ärende 62b6748d merge_vakt (1 gånger): Merge utan leveranskvitto: PR #828
- ärende 0585a180 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #833
- ärende 874b9afc merge_vakt (1 gånger): Merge utan leveranskvitto: PR #836
- ärende e660b92f merge_vakt (1 gånger): Merge utan leveranskvitto: PR #799
- ärende d3fe5421 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #832

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-16T06:01:00Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "41d403776ee6f3b82091ef6d4ab26f69d1c6c746",
  "migration_ledger": [
    {
      "version": "20261116060100",
      "name": "319_rapport_uppfoljning",
      "checksum_md5": "dabcd3e1b4d842db747f7d62473c20e2",
      "sha256": "5d7f69bb7be4df4e85989191b7cf6ee87348cfbb6abe61a7a5a4cdf371b1a923",
      "checksum_avser": "markörraden plus supabase/migrations/319_rapport_uppfoljning.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_rapport_uppfoljning_319 11/11"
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
      "utfall": "20/0/160/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 43813846772",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-16: \"Ja, driftsätt 319\"",
    "supabase_migrations.schema_migrations 20261116060100"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```

## Avläsning i drift (Claude, 2026-11-16 07:08 CET)

Läst med SELECT mot produktionen efter körning 43813846772:

- `schema_migrations`: `20261116060100 319_rapport_uppfoljning`.
- md5(prosrc), första 8 tecken, lika med 319 på main:
  - `zeus_projektanalys_delsvar_spara(p_task uuid, p_text text, p_worker uuid)` `8db0bd2a`. Signaturen med två argument finns inte längre.
  - `zeus_selftest_rapport_uppfoljning_319` `db51a100`
  - `zeus_selftest_rapport_loppande_318` `d41d96d2`, alltså 318:s självtest i 319:s version.
- Tabellen `zeus_projektanalys_fortsattning` har RLS på och indexen `_pkey` och `_project_id_idx`.
- Triggern `zeus_projektanalys_ur_uppdrag_z319` finns på `agent_tasks`.
- `zeus_selftest_rapport_uppfoljning_319()`: 11/11 ok.

Driftregel: vid en återställning av 319 rullas workern tillbaka först. Molnet är av, och workern med tre argument är inte införd.
