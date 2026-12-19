# Kvitto: 488 i drift (2026-12-19)

**Beslut:** Tobias ja för 488 står i `supabase/migrations/DRIFT_JA.json` (2026-12-19: "Ja, driftsätt 488"). GitHub Actions run 50527145701 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/488_extern_provbudget.sql` |
| Filens sha256 (godkänd) | `e1859c0d4fe6ca2e1be86d0ade9aa80cf28083559b995fe37550804eddd9a12b` |
| main | `1af7179060c2367d0a121a213acecc2c4d4b5995` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261219190245` |
| Namn | `488_extern_provbudget` |
| Installationstid | 2026-12-19 19:02:45 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '488 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 50527145701', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_extern_budget_488 6/6 definer: 2/2 |
| Lagrad md5 = md5 av körtexten (`510a0c33743182d94389e8258b306981`), en sats | lika |
| Självtest i drift | zeus_selftest_extern_budget_488 6/6 |
| DDL-vakt | 16 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 41/0/176/1 → 43/0/178/1 |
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
- ärende a5eb9236 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1074
- ärende 0c872b66 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1071
- ärende 0cf72db2 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1068
- ärende 0bf49788 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1093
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
  "verified_at": "2026-12-19T19:02:45Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "1af7179060c2367d0a121a213acecc2c4d4b5995",
  "migration_ledger": [
    {
      "version": "20261219190245",
      "name": "488_extern_provbudget",
      "checksum_md5": "510a0c33743182d94389e8258b306981",
      "sha256": "fdce12c21dd940ecfd527390417f82e429c1e8b68f211f7dd5b06e5eed30d6b0",
      "checksum_avser": "markörraden plus supabase/migrations/488_extern_provbudget.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_extern_budget_488 6/6"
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
      "utfall": "43/0/178/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 50527145701",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-19: \"Ja, driftsätt 488\"",
    "supabase_migrations.schema_migrations 20261219190245"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```

## Efterkontroll (Claude, 2026-12-19 19:10 UTC, bara SELECT i G0)

- `zeus_selftest_extern_budget_488()` ger 6/6 ok.
- Tabellerna `zeus_extern_budget_488` och `zeus_extern_anrop_488` har 0 rader. Ingen tilldelning är utfärdad.
- `md5(prosrc)` är `a3584fca…` för `zeus_manad_kostnad` och `d49e8f7b…` för `zeus_budget_reserverat`. Det är samma värden som återställningens lås.
- Rättigheterna stämmer med migrationen. `budget_status`, `anrop_reservera` och `anrop_avrakna` får köras bara av service_role. `budget_skapa` och `budget_avsluta` får köras bara av authenticated och skyddas av ägarkontroll. `auth`, `kostnad` och `reserverat` saknar API-roll.
