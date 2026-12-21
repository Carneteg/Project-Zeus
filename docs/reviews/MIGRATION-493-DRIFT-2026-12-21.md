# Kvitto: 493 i drift (2026-12-21)

**Beslut:** Tobias ja för 493 står i `supabase/migrations/DRIFT_JA.json` (2026-12-21: "Ja, driftsätt när grön"). GitHub Actions run 50788511864 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/493_forslag_estimat.sql` |
| Filens sha256 (godkänd) | `89159cf3ebd0fa7e667f02d235737cab7158e2a642a85bcb92eca148c9295050` |
| main | `cbfd434679cca85ff3e15d17b5824ea257dc3e2a` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261221111658` |
| Namn | `493_forslag_estimat` |
| Installationstid | 2026-12-21 11:16:58 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '493 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 50788511864', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_forslag_estimat_493 5/5 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`d0ebf9ff7d08e6961c3dea0b4fef3897`), en sats | lika |
| Självtest i drift | zeus_selftest_forslag_estimat_493 5/5 |
| DDL-vakt | 2 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 43/0/179/1 → 43/0/179/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende add75db4 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1595
- ärende f0a6f913 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1596
- ärende e7b44217 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1597
- ärende 03d6ed40 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1598
- ärende f20247fb merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1599
- ärende ca945505 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1627
- ärende 59b3b665 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1686
- ärende 341b1105 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1695
- ärende 7f1f0480 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1700

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-21T11:16:58Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "cbfd434679cca85ff3e15d17b5824ea257dc3e2a",
  "migration_ledger": [
    {
      "version": "20261221111658",
      "name": "493_forslag_estimat",
      "checksum_md5": "d0ebf9ff7d08e6961c3dea0b4fef3897",
      "sha256": "df6e82e6f64db986aa8385a203cde2b3d5cc768ac6b06d3ea3aa0c877e8cf8e8",
      "checksum_avser": "markörraden plus supabase/migrations/493_forslag_estimat.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_forslag_estimat_493 5/5"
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
      "utfall": "43/0/179/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 50788511864",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-21: \"Ja, driftsätt när grön\"",
    "supabase_migrations.schema_migrations 20261221111658"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
