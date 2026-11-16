# Kvitto: 324 i drift (2026-11-16)

**Beslut:** Tobias ja för 324 står i `supabase/migrations/DRIFT_JA.json` (2026-11-16: "6. Ta över och slutför, granska och drift ja"). GitHub Actions run 43930100291 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/324_vaxel_betaladapter.sql` |
| Filens sha256 (godkänd) | `4ad97c03595835d58d710f820f2b57b2071f53fbad1564a7c083edc0cae0eac5` |
| main | `9948934c116c11d550c8d6775bd4bab7ce49730c` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261116183419` |
| Namn | `324_vaxel_betaladapter` |
| Installationstid | 2026-11-16 18:34:19 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '324 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 43930100291', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_betaladapter_324 6/6 |
| Lagrad md5 = md5 av körtexten (`976ee578041d9b407519697ed57e9365`), en sats | lika |
| Självtest i drift | zeus_selftest_betaladapter_324 6/6 |
| DDL-vakt | 5 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 22/0/160/1 → 23/0/160/1 |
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
- ärende 453a3c1d merge_vakt (1 gånger): Merge utan leveranskvitto: PR #838
- ärende 2ce10b60 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #834

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-16T18:34:19Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "9948934c116c11d550c8d6775bd4bab7ce49730c",
  "migration_ledger": [
    {
      "version": "20261116183419",
      "name": "324_vaxel_betaladapter",
      "checksum_md5": "976ee578041d9b407519697ed57e9365",
      "sha256": "b78b0a401e7535028d816f0f640b0f964cd93c3ad60133e8287fd05b54dcba8f",
      "checksum_avser": "markörraden plus supabase/migrations/324_vaxel_betaladapter.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_betaladapter_324 6/6"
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
      "utfall": "23/0/160/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 43930100291",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-16: \"6. Ta över och slutför, granska och drift ja\"",
    "supabase_migrations.schema_migrations 20261116183419"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```

## Avläsning i drift (Claude, 2026-11-16 cirka 19:36 CET, bara SELECT)
- **schema_migrations:** 20261116183419 `324_vaxel_betaladapter`.
- **md5 (prosrc)** är lika med källkontrollen:
  - `zeus_vaxel_reservera_324` `e518ab3eecaab6adecabdebc39fa4fff`, security definer.
  - `zeus_selftest_betaladapter_324` `b9e6e2e6c79fd9ad9004095c20b7c721`, security definer.
- **`zeus_vaxel_forsok_324`:** RLS på, 0 rader.
- **Självtest:** 6/6 ok.
- **Advisors (security):** 23/0/160/1. `rls_enabled_no_policy` gick från 22 till 23, vilket är väntat för den nya tabellen.
- **Växeln:** nya Växeln publiceras från main 9948934c efter migrationen, enligt driftordningen. Version 32 före.
- Samlat kvitto per dygn (Tobias kostnadsbeslut 2026-11-16): samma PR tar med 310 (#856) och 323.
