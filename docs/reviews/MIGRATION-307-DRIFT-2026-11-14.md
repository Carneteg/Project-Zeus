# Kvitto: 307 i drift (2026-11-14)

**Beslut:** Tobias ja för 307 står i `supabase/migrations/DRIFT_JA.json` (2026-11-13: "#802 ja, 307 drift ja"). GitHub Actions run 43570947591 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/307_aterstart_aterstaller_fas.sql` |
| Filens sha256 (godkänd) | `3c22ff3cb6338f7fb9d1d31549429c9fc09680ea96ffb6b4f261b336c30eb295` |
| main | `efb542bc986cf48734ee33102e0cf0ee96e3efe7` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261114072505` |
| Namn | `307_aterstart_aterstaller_fas` |
| Installationstid | 2026-11-14 07:25:05 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '307 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 43570947591', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 1 *** 0 *** / zeus_selftest_aterstart_fas_307 6/6 |
| Lagrad md5 = md5 av körtexten (`8a5c9c964e1b20495adab002a9c27137`), en sats | lika |
| Självtest i drift | zeus_selftest_aterstart_fas_307 6/6 |
| DDL-vakt | 2 rader med markören, 2 räknade som incident, 0 andra |
| Advisors före → efter | 20/0/159/1 → 20/0/159/1 |
| Ja på drift_migration i beslutskön | inget |

## Avläsning i drift (2026-11-14 ca 08:30 UTC, Claude, bara SELECT och självtest som rullas tillbaka)

| Kontroll | Utfall |
|---|---|
| `supabase_migrations.schema_migrations` | `20261114072505 307_aterstart_aterstaller_fas` |
| `zeus_projekt_pausa(uuid,boolean)` | md5 av prosrc `d9686efc574df5d3cfe5138fe7858e0b` (inte längre 081:s `b50e1af9…`) |
| Rättigheter | `{postgres=X/postgres,authenticated=X/postgres}`, som i 081 |
| `zeus_selftest_aterstart_fas_307()` | 6/6 |
| Advisors (security) | 20/0/159/1, oförändrade |
| Aktiva projekt med fasen Pausat | 1: Zeus egen cell (`afd516a2`), sedan 2026-11-03, ingen rad i `zeus_projekt_paus`. 307 rättar inga befintliga rader; frågan om fasen tas separat med Tobias. |

## Känt brus: incidentärende

253:s DDL-vakt godtar en körning med markören bara när Tobias ja på `drift_migration` för numret är högst 24 timmar gammalt. Det fanns inte, så körningen blev ett incidentärende (`zeus_arende`, källa `ddl_vakt`). Tobias ja i `supabase/migrations/DRIFT_JA.json` är beviset; ärendet stängs med hänvisning till det här kvittot. Följduppgift: en kvittotyp för körningar med ja i listan (docs/zeus/DRIFT.md).

## Väntande larm efter körningen

- ärende 5dc57298 ddl_vakt (1 gånger): Migration 284 kördes utan ägarens ja
- ärende f8e55134 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #730
- ärende 3c7caf2f ddl_vakt (1 gånger): Migration 268 kördes utan ägarens ja
- ärende 71f67e3d merge_vakt (1 gånger): Merge utan leveranskvitto: PR #733
- ärende 119afd9f ddl_vakt (1 gånger): Migration 285 kördes utan ägarens ja
- ärende 5ecdad0d ddl_vakt (8 gånger): Migration 271 kördes utan ägarens ja
- ärende fc956515 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #732
- ärende cf87eb73 ddl_vakt (4 gånger): Migration 292 kördes utan ägarens ja
- ärende bdb79599 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #738
- ärende df151a25 ddl_vakt (3 gånger): Migration 287 kördes utan ägarens ja
- ärende b30d1a36 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #734
- ärende 0f8fc352 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #555
- ärende d2661b40 ddl_vakt (6 gånger): Migration 270 kördes utan ägarens ja
- ärende 7af66a9c merge_vakt (1 gånger): Merge utan leveranskvitto: PR #737
- ärende fa21d066 ddl_vakt (1 gånger): Migration 294 kördes utan ägarens ja
- ärende ab895bde ddl_vakt (5 gånger): Migration 295 kördes utan ägarens ja
- ärende 48b4daf2 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #744
- ärende 334a7794 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #741
- ärende 62302570 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #747
- ärende 7bfbb8dd ddl_vakt (1 gånger): Migration 297 kördes utan ägarens ja

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-14T07:25:05Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "efb542bc986cf48734ee33102e0cf0ee96e3efe7",
  "migration_ledger": [
    {
      "version": "20261114072505",
      "name": "307_aterstart_aterstaller_fas",
      "checksum_md5": "8a5c9c964e1b20495adab002a9c27137",
      "sha256": "e97ed0a2f64904d364f68931100d6efa9e5c7a2deb4b9c93570069c0e4b185c7",
      "checksum_avser": "markörraden plus supabase/migrations/307_aterstart_aterstaller_fas.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_aterstart_fas_307 6/6"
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
      "utfall": "20/0/159/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 43570947591",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-13: \"#802 ja, 307 drift ja\"",
    "supabase_migrations.schema_migrations 20261114072505"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
