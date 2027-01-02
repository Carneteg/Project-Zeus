# Kvitto: 540 i drift (2027-01-02)

**Beslut:** Tobias ja för 540 står i `supabase/migrations/DRIFT_JA.json` (2027-01-01: "nej, bygg 48 men lägg till detta i ide kön"). GitHub Actions run 53244020971 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/540_forslagspanel_pm.sql` |
| Filens sha256 (godkänd) | `5f94cd6b22ded5cb73c152ad1b9fc3f428600c0887d9d52ca7d6ef87b2ff7fec` |
| main | `0d3d0a7d9b5d7cc583c4100cee37593fbe2b49b3` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20270102034813` |
| Namn | `540_forslagspanel_pm` |
| Installationstid | 2027-01-02 03:48:23 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '540 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 53244020971', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 22 *** 0 *** *** 0 *** 1 *** *** 16 *** 0 *** *** 26 *** 0 *** *** 11 *** 0 *** *** 1 *** 0 *** *** 18 *** 0 *** / zeus_selftest_forslagspanel_540 8/8 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`92b16b4ba7d0108238b86d53c7c3b702`), en sats | lika |
| Självtest i drift | zeus_selftest_forslagspanel_540 8/8 |
| DDL-vakt | 19 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 49/0/180/1 → 49/0/180/1 |
| Ja på drift_migration i beslutskön | inget |

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2027-01-02T03:48:23Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "0d3d0a7d9b5d7cc583c4100cee37593fbe2b49b3",
  "migration_ledger": [
    {
      "version": "20270102034813",
      "name": "540_forslagspanel_pm",
      "checksum_md5": "92b16b4ba7d0108238b86d53c7c3b702",
      "sha256": "d7c05ccc127b76c2e1b7871dcd263ce79ae940518c4f7a0b9594fa8172f3808c",
      "checksum_avser": "markörraden plus supabase/migrations/540_forslagspanel_pm.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_forslagspanel_540 8/8"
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
      "utfall": "49/0/180/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 53244020971",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2027-01-01: \"nej, bygg 48 men lägg till detta i ide kön\"",
    "supabase_migrations.schema_migrations 20270102034813"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
