# Kvitto: 352 i drift (2026-11-24)

**Beslut:** Tobias ja för 352 står i `supabase/migrations/DRIFT_JA.json` (2026-11-24: "ja 352 - du mergar och drift ja"). GitHub Actions run 45474495533 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/352_underlag_godkand_ide.sql` |
| Filens sha256 (godkänd) | `090eaeb99bd6153d3ae45ff6233371e6750fa194bf9b0b71bfa1a2b9d7b441a8` |
| main | `4a08d8c69042dc61735e0cfca9e282d0f9a31c76` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261124195148` |
| Namn | `352_underlag_godkand_ide` |
| Installationstid | 2026-11-24 19:51:51 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '352 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 45474495533', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 2 *** 0 *** *** 1 *** 0 *** *** 3 *** 0 *** *** 13 *** 0 *** *** 2 *** 0 *** *** 6 *** 0 *** *** 10 *** 0 *** *** 1 *** 0 *** *** 2 *** 0 *** / zeus_selftest_rokprov_baslinje_350 5/5 zeus_selftest_projektimport_237 22/22 zeus_selftest_underlag_ide_352 7/7 |
| Lagrad md5 = md5 av körtexten (`3edeab75f998cfd55790d079d994ea08`), en sats | lika |
| Självtest i drift | zeus_selftest_rokprov_baslinje_350 5/5 zeus_selftest_projektimport_237 22/22 zeus_selftest_underlag_ide_352 7/7 |
| DDL-vakt | 12 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 26/0/162/1 → 26/0/162/1 |
| Ja på drift_migration i beslutskön | inget |

## Avläsning efter drift (Claude, 2026-11-24 cirka 19:55 UTC)

Läst med SELECT och självtester i ett DO-block som avslutas med raise (inget sparas):

| Kontroll | Utfall |
|---|---|
| `supabase_migrations.schema_migrations` | `20261124195148` / `352_underlag_godkand_ide` finns, efter `20261124192526` / `355_sjalvtest_platstak` |
| `zeus_selftest_underlag_ide_352` | 7/7 |
| `zeus_selftest_rokprov_baslinje_350` | 5/5 (installationsvakten som stoppade 352 före 355) |

## Väntande larm efter körningen

- ärende a3f8d3f0 merge_vakt (1 gånger): Push till main utan PR: c305723
- ärende 4f8e5310 ddl_vakt (2 gånger): Schemaändring utanför driftflödet
- ärende 8d232335 ddl_vakt (1 gånger): Schemaändring utanför driftflödet
- ärende e0d1be3a merge_vakt (1 gånger): Merge utan leveranskvitto: PR #901
- ärende ca4a37d6 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #961
- ärende fae6a07f merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1026
- ärende b39e8e5e merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1040
- ärende 08e2ad4a merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1032
- ärende d934763e merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1037
- ärende e10d0407 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1044
- ärende 2b9dd43b merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1041
- ärende 3a93c2ca merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1048

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-24T19:51:51Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "4a08d8c69042dc61735e0cfca9e282d0f9a31c76",
  "migration_ledger": [
    {
      "version": "20261124195148",
      "name": "352_underlag_godkand_ide",
      "checksum_md5": "3edeab75f998cfd55790d079d994ea08",
      "sha256": "d79aae86257f30f9bbccfa87c941cbd6cdf991a748ef831bbad48d44b6f0881b",
      "checksum_avser": "markörraden plus supabase/migrations/352_underlag_godkand_ide.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_rokprov_baslinje_350 5/5 zeus_selftest_projektimport_237 22/22 zeus_selftest_underlag_ide_352 7/7"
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
      "utfall": "26/0/162/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 45474495533",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-24: \"ja 352 - du mergar och drift ja\"",
    "supabase_migrations.schema_migrations 20261124195148"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
