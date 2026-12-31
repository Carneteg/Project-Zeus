# Kvitto: 532 i drift (2026-12-31)

**Beslut:** Tobias ja för 532 står i `supabase/migrations/DRIFT_JA.json` (2026-12-29: "Ja, bygg båda"). GitHub Actions run 52908203247 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/532_farre_onodiga_fragor.sql` |
| Filens sha256 (godkänd) | `ba5102f9b4b5fcdb7bfc60ff4e33d063cdd653239c9d3010f75ef5f29ae0bdbf` |
| main | `679199744d33197817982d74111453cbfca1c2c1` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261231052604` |
| Namn | `532_farre_onodiga_fragor` |
| Installationstid | 2026-12-31 05:26:04 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '532 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 52908203247', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_farre_fragor_532 4/4 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`7734e6da1f4f08a759ff499dfa4b2e02`), en sats | lika |
| Självtest i drift | zeus_selftest_farre_fragor_532 4/4 |
| DDL-vakt | 17 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 49/0/180/1 → 49/0/180/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende d8382be1 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1901

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-31T05:26:04Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "679199744d33197817982d74111453cbfca1c2c1",
  "migration_ledger": [
    {
      "version": "20261231052604",
      "name": "532_farre_onodiga_fragor",
      "checksum_md5": "7734e6da1f4f08a759ff499dfa4b2e02",
      "sha256": "900116eb1306bc314ac7b3b8087baa1848eb5021a5bf80d27c7f0cdec04a6b22",
      "checksum_avser": "markörraden plus supabase/migrations/532_farre_onodiga_fragor.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_farre_fragor_532 4/4"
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
    "GitHub Actions run 52908203247",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-29: \"Ja, bygg båda\"",
    "supabase_migrations.schema_migrations 20261231052604"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
