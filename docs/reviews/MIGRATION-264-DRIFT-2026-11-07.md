# Kvitto: 264 i drift (2026-11-07)

**Beslut:** Tobias ja för 264 står i `supabase/migrations/DRIFT_JA.json` (2026-11-07: "Yes to 264"). GitHub Actions run 42386439628 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/264_reservationer_slapps.sql` |
| Filens sha256 (godkänd) | `1fb113f422ee5d50b381282e3da2cfc49088007deb06fed5a2790f3469a73479` |
| main | `82531c644ff16de71ff3aac7e3a19657755872cd` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261107152749` |
| Namn | `264_reservationer_slapps` |
| Installationstid | 2026-11-07 15:27:50 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '264 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 42386439628', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 9 *** 0 *** / zeus_selftest_reservation_264 9/9 |
| Lagrad md5 = md5 av körtexten (`d53fb29bf58d22e4f5384c08960d2e81`), en sats | lika |
| Självtest i drift | zeus_selftest_reservation_264 9/9 |
| DDL-vakt | 10 rader med markören, 10 räknade som incident, 0 andra |
| Advisors före → efter | 15/0/152/1 → 15/0/153/1 |
| Ja på drift_migration i beslutskön | inget |

## Känt brus: incidentärende

253:s DDL-vakt godtar en körning med markören bara när Tobias ja på `drift_migration` för numret är högst 24 timmar gammalt. Det fanns inte, så körningen blev ett incidentärende (`zeus_arende`, källa `ddl_vakt`). Tobias ja i `supabase/migrations/DRIFT_JA.json` är beviset; ärendet stängs med hänvisning till det här kvittot. Följduppgift: en kvittotyp för körningar med ja i listan (docs/zeus/DRIFT.md).

## Väntande larm efter körningen

- ärende 6d54abe4 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #614
- ärende 7b4b1044 ddl_vakt (148 gånger): Migration 237 kördes utan ägarens ja
- ärende 240664af merge_vakt (1 gånger): Merge utan leveranskvitto: PR #617
- ärende be61584e merge_vakt (1 gånger): Merge utan leveranskvitto: PR #616
- ärende 7776b13f merge_vakt (1 gånger): Merge utan leveranskvitto: PR #619
- ärende 9fb9adbd merge_vakt (1 gånger): Merge utan leveranskvitto: PR #621
- ärende fd95c922 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #620
- ärende ed18a6a4 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #622
- ärende c4525bba merge_vakt (1 gånger): Merge utan leveranskvitto: PR #623
- ärende ffd3a87a merge_vakt (1 gånger): Merge utan leveranskvitto: PR #624
- ärende 73f9536c merge_vakt (1 gånger): Merge utan leveranskvitto: PR #626
- ärende e1def66e merge_vakt (1 gånger): Merge utan leveranskvitto: PR #627
- ärende 085c0886 ddl_vakt (23 gånger): Migration 240 kördes utan ägarens ja
- ärende 586641b4 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #628
- ärende 61fcd197 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #625
- ärende 01dac68e ddl_vakt (3 gånger): Migration 263 kördes utan ägarens ja
- ärende b3b93cce ddl_vakt (69 gånger): Migration 261 kördes utan ägarens ja
- ärende d9ef8dae merge_vakt (1 gånger): Merge utan leveranskvitto: PR #630
- ärende 0c798ecf merge_vakt (1 gånger): Merge utan leveranskvitto: PR #631
- ärende fa3ca06a ddl_vakt (35 gånger): Migration 262 kördes utan ägarens ja

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-07T15:27:50Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "82531c644ff16de71ff3aac7e3a19657755872cd",
  "migration_ledger": [
    {
      "version": "20261107152749",
      "name": "264_reservationer_slapps",
      "checksum_md5": "d53fb29bf58d22e4f5384c08960d2e81",
      "sha256": "1f73c63ef9e9310082e56a33599288da3be55178fac79e531928e0749e6f6940",
      "checksum_avser": "markörraden plus supabase/migrations/264_reservationer_slapps.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_reservation_264 9/9"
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
      "utfall": "15/0/153/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 42386439628",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-07: \"Yes to 264\"",
    "supabase_migrations.schema_migrations 20261107152749"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
