# Kvitto: 446 i drift (2026-12-18)

**Beslut:** Tobias ja för 446 står i `supabase/migrations/DRIFT_JA.json` (2026-12-18: "Följ rekommendationen"). GitHub Actions run 50257605385 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/446_gap_steg.sql` |
| Filens sha256 (godkänd) | `0484a4a3d2ea6fc00afaf344cee5a41afae6de00b012cfb9dfdcfabafa9cc337` |
| main | `5e7d807564873160cdb1a2e3c25466d2d594d90b` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261218083233` |
| Namn | `446_gap_steg` |
| Installationstid | 2026-12-18 08:32:33 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '446 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 50257605385', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_gap_steg_446 9/9 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`8e0c74588f6184710caa020c4ff7f792`), en sats | lika |
| Självtest i drift | zeus_selftest_gap_steg_446 9/9 |
| DDL-vakt | 4 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 40/0/176/1 → 40/0/176/1 |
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
- ärende 0bf49788 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1093
- ärende 0cf72db2 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1068
- ärende 8076e085 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1099
- ärende eae9b895 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1086
- ärende 01af0674 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1049
- ärende 22dc1da0 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1098
- ärende 1912dae6 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1106
- ärende ca7838d2 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1102
- ärende f91b6c14 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1200
- ärende 16ed7957 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1239

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-18T08:32:33Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "5e7d807564873160cdb1a2e3c25466d2d594d90b",
  "migration_ledger": [
    {
      "version": "20261218083233",
      "name": "446_gap_steg",
      "checksum_md5": "8e0c74588f6184710caa020c4ff7f792",
      "sha256": "cacac0c218234c580befb70965d893cbe826ee2090910461f76952e725cf904b",
      "checksum_avser": "markörraden plus supabase/migrations/446_gap_steg.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_gap_steg_446 9/9"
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
      "utfall": "40/0/176/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 50257605385",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-18: \"Följ rekommendationen\"",
    "supabase_migrations.schema_migrations 20261218083233"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```

## Efterkontroll (Claude, 2026-12-18 08:39 UTC, SELECT i G0)

- `select * from zeus_selftest_gap_steg_446()`: 9/9 ok.
- `md5(pg_get_functiondef('public.zeus_byggplan_foresla(uuid,jsonb,text,uuid)'))` = `ca9d927dc3df272f2509d06bff1c47cd` (källkontrollens förläge 787405fb… är ersatt).
