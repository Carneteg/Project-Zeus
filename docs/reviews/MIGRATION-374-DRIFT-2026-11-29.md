# Kvitto: 374 i drift (2026-11-29)

**Beslut:** Tobias ja för 374 står i `supabase/migrations/DRIFT_JA.json` (2026-11-29: "1157 du mergar, drift-ja ***"). GitHub Actions run 46289251477 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/374_mandat_utan_delat_repo.sql` |
| Filens sha256 (godkänd) | `945366d83b6557a458d6b2a033f76e92f5e4748c357b22970efeac2323215626` |
| main | `98209dd4e74b3ec95aa9b9d562f1b86bbc60a2fb` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261129172324` |
| Namn | `374_mandat_utan_delat_repo` |
| Installationstid | 2026-11-29 17:23:24 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '374 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 46289251477', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_mandat_utan_delat_repo_374 4/4 |
| Lagrad md5 = md5 av körtexten (`36cc410ac83723af5ab7663a47a4d141`), en sats | lika |
| Självtest i drift | zeus_selftest_mandat_utan_delat_repo_374 4/4 |
| DDL-vakt | 23 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 26/0/163/1 → 26/0/163/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende a3f8d3f0 merge_vakt (1 gånger): Push till main utan PR: c305723
- ärende 4f8e5310 ddl_vakt (2 gånger): Schemaändring utanför driftflödet
- ärende 8d232335 ddl_vakt (1 gånger): Schemaändring utanför driftflödet
- ärende e0d1be3a merge_vakt (1 gånger): Merge utan leveranskvitto: PR #901
- ärende ca4a37d6 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #961
- ärende fae6a07f merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1026
- ärende 3a93c2ca merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1048
- ärende 5957a170 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1055
- ärende 0c872b66 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1071
- ärende a5eb9236 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1074
- ärende 0cf72db2 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1068
- ärende 0bf49788 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1093
- ärende 8076e085 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1099
- ärende eae9b895 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1086
- ärende 01af0674 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1049
- ärende 22dc1da0 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1098
- ärende 1912dae6 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1106
- ärende ca7838d2 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1102
- ärende 3cf6b460 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1162
- ärende a71b7602 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1166

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-29T17:23:24Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "98209dd4e74b3ec95aa9b9d562f1b86bbc60a2fb",
  "migration_ledger": [
    {
      "version": "20261129172324",
      "name": "374_mandat_utan_delat_repo",
      "checksum_md5": "36cc410ac83723af5ab7663a47a4d141",
      "sha256": "9765b2d77ad8977bfa06bf7400366a70c0e198660a41f1f9e7dfc493e6c497f2",
      "checksum_avser": "markörraden plus supabase/migrations/374_mandat_utan_delat_repo.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_mandat_utan_delat_repo_374 4/4"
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
      "utfall": "26/0/163/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 46289251477",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-29: \"1157 du mergar, drift-ja ***\"",
    "supabase_migrations.schema_migrations 20261129172324"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
