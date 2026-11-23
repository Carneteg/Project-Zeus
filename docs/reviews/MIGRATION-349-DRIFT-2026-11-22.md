# Kvitto: 349 i drift (2026-11-22)

**Beslut:** Tobias ja för 349 står i `supabase/migrations/DRIFT_JA.json` (2026-11-22: "ja 349 1b1400fc"). GitHub Actions run 45016188973 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/349_moln_dispatch_timeout.sql` |
| Filens sha256 (godkänd) | `1b1400fc661b74992c961f765eef7f3eb4ddd35afb8d74b777aed63960bc0a22` |
| main | `ab2b0579dc480504d69726d48d208453e024eb23` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261122111322` |
| Namn | `349_moln_dispatch_timeout` |
| Installationstid | 2026-11-22 11:13:23 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '349 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 45016188973', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 6 *** 0 *** *** 1 *** 0 *** / zeus_selftest_moln_dispatch_timeout_349 5/5 |
| Lagrad md5 = md5 av körtexten (`679cb8af4cdb803fe788bd8d8cece80e`), en sats | lika |
| Självtest i drift | zeus_selftest_moln_dispatch_timeout_349 5/5 |
| DDL-vakt | 3 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 26/0/162/1 → 26/0/162/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende a3f8d3f0 merge_vakt (1 gånger): Push till main utan PR: c305723
- ärende 4f8e5310 ddl_vakt (2 gånger): Schemaändring utanför driftflödet
- ärende 8d232335 ddl_vakt (1 gånger): Schemaändring utanför driftflödet
- ärende e0d1be3a merge_vakt (1 gånger): Merge utan leveranskvitto: PR #901
- ärende ca4a37d6 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #961
- ärende 298b3692 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1000
- ärende 2049755d merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1010

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-22T11:13:23Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "ab2b0579dc480504d69726d48d208453e024eb23",
  "migration_ledger": [
    {
      "version": "20261122111322",
      "name": "349_moln_dispatch_timeout",
      "checksum_md5": "679cb8af4cdb803fe788bd8d8cece80e",
      "sha256": "2e768546f2e1bdfce4dd826d8219d5aa28c5c17b6a43741666aa5a17adeab70b",
      "checksum_avser": "markörraden plus supabase/migrations/349_moln_dispatch_timeout.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_moln_dispatch_timeout_349 5/5"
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
    "GitHub Actions run 45016188973",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-22: \"ja 349 1b1400fc\"",
    "supabase_migrations.schema_migrations 20261122111322"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
