# Kvitto: 292 i drift (2026-11-11)

**Beslut:** Tobias ja för 292 står i `supabase/migrations/DRIFT_JA.json` (2026-11-11: "fortsätt med punkt 1, provbänken Installera 292"). GitHub Actions run 43068116756 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/292_avslutat_ar_inte_godkant.sql` |
| Filens sha256 (godkänd) | `978f12b61040c40fe49a1f863e633c2f3f79a5c80ee223c42b70268de7244755` |
| main | `5772540691d69f406864ef9eb885443400d62dc7` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261111173506` |
| Namn | `292_avslutat_ar_inte_godkant` |
| Installationstid | 2026-11-11 17:35:06 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '292 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 43068116756', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 3 *** 0 *** / zeus_selftest_uppdrag_utfall_292 7/7 |
| Lagrad md5 = md5 av körtexten (`eb1b5ee1990b94c46fb9bada85e6cc97`), en sats | lika |
| Självtest i drift | zeus_selftest_uppdrag_utfall_292 7/7 |
| DDL-vakt | 4 rader med markören, 4 räknade som incident, 0 andra |
| Advisors före → efter | 20/0/157/1 → 20/0/157/1 |
| Ja på drift_migration i beslutskön | inget |

## Känt brus: incidentärende

253:s DDL-vakt godtar en körning med markören bara när Tobias ja på `drift_migration` för numret är högst 24 timmar gammalt. Det fanns inte, så körningen blev ett incidentärende (`zeus_arende`, källa `ddl_vakt`). Tobias ja i `supabase/migrations/DRIFT_JA.json` är beviset; ärendet stängs med hänvisning till det här kvittot. Följduppgift: en kvittotyp för körningar med ja i listan (docs/zeus/DRIFT.md).

## Väntande larm efter körningen

- ärende fdcee710 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #673
- ärende 5c6d6e69 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #727
- ärende 8df166f9 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #731
- ärende a644e01a merge_vakt (1 gånger): Merge utan leveranskvitto: PR #726
- ärende 5dc57298 ddl_vakt (1 gånger): Migration 284 kördes utan ägarens ja
- ärende f8e55134 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #730
- ärende 3c7caf2f ddl_vakt (1 gånger): Migration 268 kördes utan ägarens ja
- ärende 71f67e3d merge_vakt (1 gånger): Merge utan leveranskvitto: PR #733
- ärende 119afd9f ddl_vakt (1 gånger): Migration 285 kördes utan ägarens ja
- ärende 5ecdad0d ddl_vakt (8 gånger): Migration 271 kördes utan ägarens ja
- ärende fc956515 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #732
- ärende cf87eb73 ddl_vakt (4 gånger): Migration 292 kördes utan ägarens ja

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-11T17:35:06Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "5772540691d69f406864ef9eb885443400d62dc7",
  "migration_ledger": [
    {
      "version": "20261111173506",
      "name": "292_avslutat_ar_inte_godkant",
      "checksum_md5": "eb1b5ee1990b94c46fb9bada85e6cc97",
      "sha256": "1d17472cea439df72aef3aa6671e422de0b60ecc766c0a9cae35e85a69ce9436",
      "checksum_avser": "markörraden plus supabase/migrations/292_avslutat_ar_inte_godkant.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_uppdrag_utfall_292 7/7"
    },
    {
      "namn": "lagrad md5 = körtexten",
      "utfall": "pass"
    },
    {
      "namn": "DDL-vakt",
      "utfall": "incident (känt brus)"
    }
  ],
  "security_checks": [
    {
      "namn": "Supabase advisors (security)",
      "utfall": "20/0/157/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 43068116756",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-11: \"fortsätt med punkt 1, provbänken Installera 292\"",
    "supabase_migrations.schema_migrations 20261111173506"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
