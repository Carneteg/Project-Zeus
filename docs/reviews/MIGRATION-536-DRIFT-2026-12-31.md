# Kvitto: 536 i drift (2026-12-31)

**Beslut:** Tobias ja för 536 står i `supabase/migrations/DRIFT_JA.json` (2026-12-31: "Ja, tillståndet räcker"). GitHub Actions run 53034358345 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/536_supportprov_godkannande.sql` |
| Filens sha256 (godkänd) | `1b38afd0611311476e7c8ea4a28facc5dec4019e593b99a64345f80799523956` |
| main | `9890b3371a867cabaf2a77189a67d0c856d1c859` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261231203633` |
| Namn | `536_supportprov_godkannande` |
| Installationstid | 2026-12-31 20:36:33 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '536 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 53034358345', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_supportprov_godkannande_536 4/4 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`06453b1730b58eb613b2a38d624f9ca5`), en sats | lika |
| Självtest i drift | rader: inga / zeus_selftest_supportprov_godkannande_536 4/4 |
| DDL-vakt | 1 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 49/0/180/1 → 49/0/180/1 |
| Ja på drift_migration i beslutskön | inget |

paket_sha256: `96c1854f12f7a5f7778d271787189be3df275cbda0cdd506ecfe307c4a60c812`.
test_sha256: `dba12d301734f28d5821565ee82d6a1fe19e043482f4839de49ca391decbc3da`.
## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-31T20:36:33Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "9890b3371a867cabaf2a77189a67d0c856d1c859",
  "migration_ledger": [
    {
      "version": "20261231203633",
      "name": "536_supportprov_godkannande",
      "checksum_md5": "06453b1730b58eb613b2a38d624f9ca5",
      "sha256": "66bdb5ccb7a59d24bd8903e478acbd2d8acdf4d2ea3944e012e400be80215b3e",
      "checksum_avser": "markörraden plus supabase/migrations/536_supportprov_godkannande.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "rader: inga / zeus_selftest_supportprov_godkannande_536 4/4"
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
    "GitHub Actions run 53034358345",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-31: \"Ja, tillståndet räcker\"",
    "supabase_migrations.schema_migrations 20261231203633"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
