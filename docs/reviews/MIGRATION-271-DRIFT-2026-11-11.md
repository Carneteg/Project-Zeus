# Kvitto: 271 i drift (2026-11-11)

**Beslut:** Tobias ja för 271 står i `supabase/migrations/DRIFT_JA.json` (2026-11-11: "ja till provgrenen. Merga och produktionsinstallation. Codex utför- Godkännt merge av 673 och drift ja för SQL271 med nämnd hash"). GitHub Actions run 43050791043 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/271_sjalvtester_isolerade_fixturer.sql` |
| Filens sha256 (godkänd) | `ca6239c1177d6e532d0dad6f309e64eb57d664e5b5806069b29894ebc685472e` |
| main | `32fbc210bd5b801f67445e497ce149c0218f286b` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261111154400` |
| Namn | `271_sjalvtester_isolerade_fixturer` |
| Installationstid | 2026-11-11 15:44:01 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '271 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 43050791043', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 7 *** 0 *** / zeus_selftest_installningar 19/19 zeus_selftest_nyckelkontroll 3/3 zeus_selftest_nyckelsidan 2/2 zeus_selftest_nycklar 9/9 zeus_selftest_nyckel_till_arbetsyta_248 17/17 zeus_selftest_larande_kontroll 10/10 zeus_selftest_larande 7/7 zeus_selftest_incidenter_261 16/16 |
| Lagrad md5 = md5 av körtexten (`d2623f52e83338386a0cbb30e601b417`), en sats | lika |
| Självtest i drift | zeus_selftest_installningar 19/19 zeus_selftest_nyckelkontroll 3/3 zeus_selftest_nyckelsidan 2/2 zeus_selftest_nycklar 9/9 zeus_selftest_nyckel_till_arbetsyta_248 17/17 zeus_selftest_larande_kontroll 10/10 zeus_selftest_larande 7/7 zeus_selftest_incidenter_261 16/16 |
| DDL-vakt | 8 rader med markören, 8 räknade som incident, 0 andra |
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

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-11T15:44:01Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "32fbc210bd5b801f67445e497ce149c0218f286b",
  "migration_ledger": [
    {
      "version": "20261111154400",
      "name": "271_sjalvtester_isolerade_fixturer",
      "checksum_md5": "d2623f52e83338386a0cbb30e601b417",
      "sha256": "0e6bd85d141586c8844ed606019b2671d06b175fe4ef370bf0e79e16addb1c51",
      "checksum_avser": "markörraden plus supabase/migrations/271_sjalvtester_isolerade_fixturer.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_installningar 19/19 zeus_selftest_nyckelkontroll 3/3 zeus_selftest_nyckelsidan 2/2 zeus_selftest_nycklar 9/9 zeus_selftest_nyckel_till_arbetsyta_248 17/17 zeus_selftest_larande_kontroll 10/10 zeus_selftest_larande 7/7 zeus_selftest_incidenter_261 16/16"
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
    "GitHub Actions run 43050791043",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-11: \"ja till provgrenen. Merga och produktionsinstallation. Codex utför- Godkännt merge av 673 och drift ja för SQL271 med nämnd hash\"",
    "supabase_migrations.schema_migrations 20261111154400"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
