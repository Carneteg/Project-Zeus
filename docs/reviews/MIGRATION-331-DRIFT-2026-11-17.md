# Kvitto: 331 i drift (2026-11-17)

**Beslut:** Tobias ja för 331 står i `supabase/migrations/DRIFT_JA.json` (2026-11-17: "kör enligt ditt förslag"). GitHub Actions run 44084232069 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/331_baslinje_nekad_utfall.sql` |
| Filens sha256 (godkänd) | `f84b5f12c719dae9ef6bd9752fbd98bd3e8a9fa2354dd5d44ee185119904fc4d` |
| main | `ce6a1a16995f4867d03adda39419b3b24fc7e293` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261117123408` |
| Namn | `331_baslinje_nekad_utfall` |
| Installationstid | 2026-11-17 12:34:08 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '331 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 44084232069', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 2 *** 0 *** *** 1 *** 0 *** / zeus_selftest_baslinje_utfall_331 5/5 |
| Lagrad md5 = md5 av körtexten (`3c4d15f6af15ec6dc94783edf9a0ed95`), en sats | lika |
| Självtest i drift | zeus_selftest_baslinje_utfall_331 5/5 |
| DDL-vakt | 3 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 23/0/160/1 → 23/0/160/1 |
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
  "verified_at": "2026-11-17T12:34:08Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "ce6a1a16995f4867d03adda39419b3b24fc7e293",
  "migration_ledger": [
    {
      "version": "20261117123408",
      "name": "331_baslinje_nekad_utfall",
      "checksum_md5": "3c4d15f6af15ec6dc94783edf9a0ed95",
      "sha256": "c5f0e5aa1ffb900d967aa1f8cc666959689d77f35ca37006d792de90efb80219",
      "checksum_avser": "markörraden plus supabase/migrations/331_baslinje_nekad_utfall.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_baslinje_utfall_331 5/5"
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
    "GitHub Actions run 44084232069",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-17: \"kör enligt ditt förslag\"",
    "supabase_migrations.schema_migrations 20261117123408"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```

## Avläsning i drift (2026-11-17)

- `zeus-drift-godkand` körning 68 (run 44084232069).
- `supabase_migrations.schema_migrations`: 20261117123408 `331_baslinje_nekad_utfall`.
- Självtest:
  - `zeus_selftest_baslinje_utfall_331()`: 5/5
- Advisors: 23/0/160/1, oförändrat.
