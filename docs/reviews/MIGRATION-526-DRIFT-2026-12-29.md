# Kvitto: 526 i drift (2026-12-29)

**Beslut:** Tobias ja för 526 står i `supabase/migrations/DRIFT_JA.json` (2026-12-28: "allt kan sättas i drift med mitt ja"). GitHub Actions run 52483765942 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/526_utskick_bara_med_kampanj.sql` |
| Filens sha256 (godkänd) | `51b1f276371e34be2cd23e2c0f8856930e5753dc2facd6a84e891c63bce4a418` |
| main | `293986a8b3b24cbe24e43d6385d596a5e05a3be2` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261229084353` |
| Namn | `526_utskick_bara_med_kampanj` |
| Installationstid | 2026-12-29 08:43:53 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '526 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 52483765942', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_utskick_kampanj_526 2/2 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`ae04377ae193211ecad0d2d82ec51397`), en sats | lika |
| Självtest i drift | zeus_selftest_utskick_kampanj_526 2/2 |
| DDL-vakt | 3 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 48/0/180/1 → 48/0/180/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende 84749bb4 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1853
- ärende 7a6f900d merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1854
- ärende bb51fd77 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1860
- ärende 960068e7 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1857
- ärende ad562a88 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1858
- ärende d9d11caf merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1870

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-29T08:43:53Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "293986a8b3b24cbe24e43d6385d596a5e05a3be2",
  "migration_ledger": [
    {
      "version": "20261229084353",
      "name": "526_utskick_bara_med_kampanj",
      "checksum_md5": "ae04377ae193211ecad0d2d82ec51397",
      "sha256": "01e927359184bdacf4d6f405e0238828308b05867fd0c999dac195f5b8d8f95c",
      "checksum_avser": "markörraden plus supabase/migrations/526_utskick_bara_med_kampanj.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_utskick_kampanj_526 2/2"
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
      "utfall": "48/0/180/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 52483765942",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-28: \"allt kan sättas i drift med mitt ja\"",
    "supabase_migrations.schema_migrations 20261229084353"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
