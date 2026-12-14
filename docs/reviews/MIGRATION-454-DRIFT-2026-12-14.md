# Kvitto: 454 i drift (2026-12-14)

**Beslut:** Tobias ja för 454 står i `supabase/migrations/DRIFT_JA.json` (2026-12-13: "drift ja 453 och 454 och jag mergar de andra när det är klara för det"). GitHub Actions run 49192632315 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/454_pro_forslag_andra.sql` |
| Filens sha256 (godkänd) | `b64d4da912bb32b944f46a1e181f085bc1bfb9a349ad3ad4f21361f988a3887d` |
| main | `08137c260fa89ed69b3a9de50cb57f72060e4cbb` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261214013534` |
| Namn | `454_pro_forslag_andra` |
| Installationstid | 2026-12-14 01:35:35 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '454 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 49192632315', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 1 *** 0 *** / zeus_selftest_pro_forslag_454 3/3 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`92d114933831a522d22161a1dba19110`), en sats | lika |
| Självtest i drift | rader: inga / zeus_selftest_pro_forslag_454 3/3 |
| DDL-vakt | 0 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 26/0/173/1 → 26/0/173/1 |
| Ja på drift_migration i beslutskön | inget |

paket_sha256: `5a1fa52c7aac86c849ebddb23ec1719ec94ea37b8e58b98ea07b257c136ea5d3`.
test_sha256: `90f08833a7e09fbfaad902c0a1718bfa8aadd7fb56f162bfa42b913c364795b7`.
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
  "verified_at": "2026-12-14T01:35:35Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "08137c260fa89ed69b3a9de50cb57f72060e4cbb",
  "migration_ledger": [
    {
      "version": "20261214013534",
      "name": "454_pro_forslag_andra",
      "checksum_md5": "92d114933831a522d22161a1dba19110",
      "sha256": "ed2ca04f109049c39f94471189fd364866bfa894e58e24b13a173ca8ee4c1b73",
      "checksum_avser": "markörraden plus supabase/migrations/454_pro_forslag_andra.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "rader: inga / zeus_selftest_pro_forslag_454 3/3"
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
      "utfall": "26/0/173/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 49192632315",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-13: \"drift ja 453 och 454 och jag mergar de andra när det är klara för det\"",
    "supabase_migrations.schema_migrations 20261214013534"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
