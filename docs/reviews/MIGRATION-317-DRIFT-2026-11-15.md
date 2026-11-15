# Kvitto: 317 i drift (2026-11-15)

**Beslut:** Tobias ja för 317 står i `supabase/migrations/DRIFT_JA.json` (2026-11-15: "driftsätt 827 och 828"). GitHub Actions run 43737328802 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/317_frys_agarbeslut.sql` |
| Filens sha256 (godkänd) | `2583e547aa4014f0a2bb23f7372fc465c60937271b49939d1b2f4b7531256a72` |
| main | `ce5e1586a201fe8430f5c6ede25c48961438cd63` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261115164650` |
| Namn | `317_frys_agarbeslut` |
| Installationstid | 2026-11-15 16:46:50 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '317 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 43737328802', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_frys_agarbeslut_317 21/21 |
| Lagrad md5 = md5 av körtexten (`505fb7fcb07b08e9fd3dcdc5655e438d`), en sats | lika |
| Självtest i drift | zeus_selftest_frys_agarbeslut_317 21/21 |
| DDL-vakt | 3 rader med markören, 0 räknade som incident, 0 andra |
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

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-15T16:46:50Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "ce5e1586a201fe8430f5c6ede25c48961438cd63",
  "migration_ledger": [
    {
      "version": "20261115164650",
      "name": "317_frys_agarbeslut",
      "checksum_md5": "505fb7fcb07b08e9fd3dcdc5655e438d",
      "sha256": "fc70617beed24d2a724ead418bb031a79659003ab272630c2ec5635f80feedeb",
      "checksum_avser": "markörraden plus supabase/migrations/317_frys_agarbeslut.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_frys_agarbeslut_317 21/21"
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
    "GitHub Actions run 43737328802",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-15: \"driftsätt 827 och 828\"",
    "supabase_migrations.schema_migrations 20261115164650"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```

## Avläsning i drift (Claude, 2026-11-15 17:53 CET)

Läst med SELECT mot produktionen efter körning 43737328802:

- `schema_migrations`: `20261115164650 317_frys_agarbeslut`.
- md5(prosrc), första 8 tecken, lika med 317 på main:
  - `zeus_agarbeslut_frys_317` `01dc8c40`
  - `zeus_selftest_frys_agarbeslut_317` `06cc58d0`
- Triggern `zeus_agarbeslut_frys_317` är exakt 317:s (constraint trigger, deferrable initially deferred, `when (old.svar is not null)`).
- `zeus_selftest_frys_agarbeslut_317()`: 21/21 ok.
