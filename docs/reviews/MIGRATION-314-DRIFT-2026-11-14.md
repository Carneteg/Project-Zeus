# Kvitto: 314 i drift (2026-11-14)

**Beslut:** Tobias ja för 314 står i `supabase/migrations/DRIFT_JA.json` (2026-11-14: "314 - merge merge och drift ja. följ sedan ordningen"). GitHub Actions run 43645254619 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/314_larmvakt_driftflode.sql` |
| Filens sha256 (godkänd) | `cfb245f01c9ef84bee2f591491e9ee4c88eeabda31ed59f04e3c3cda9329826a` |
| main | `ea5def9d7c2dd5b451daa9f708ea041cf3e598e1` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261114215456` |
| Namn | `314_larmvakt_driftflode` |
| Installationstid | 2026-11-14 21:54:56 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '314 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 43645254619', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 1 *** 0 *** / zeus_selftest_larmvakt_314 15/15 |
| Lagrad md5 = md5 av körtexten (`c2fdce321e9b3c81780bed0709a5598a`), en sats | lika |
| Självtest i drift | zeus_selftest_larmvakt_314 15/15 |
| DDL-vakt | 4 rader med markören, 2 räknade som incident, 0 andra |
| Advisors före → efter | 20/0/160/1 → 20/0/160/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntat ärende: 314:s egen installation

Satserna före vaktbytet (kontrollens funktioner) loggades av 253:s DDL-vakt och gav ärendet `ddl:migration:314` (källa `ddl_vakt`). Satserna efter bytet prövades av 314:s kvittokontroll. Ärendet stängs med hänvisning till det här kvittot.

## Väntande larm efter körningen

- ärende 5c170ed0 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #811
- ärende f305ecf9 ddl_vakt (2 gånger): Migration 312 kördes utan ägarens ja
- ärende bcbf8b1a merge_vakt (1 gånger): Merge utan leveranskvitto: PR #812
- ärende db81d0f6 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #810
- ärende bc763001 ddl_vakt (2 gånger): Migration 313 kördes utan ägarens ja
- ärende 16b1a283 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #816
- ärende 8a1b189d merge_vakt (1 gånger): Merge utan leveranskvitto: PR #815
- ärende 59614f7a merge_vakt (1 gånger): Merge utan leveranskvitto: PR #814
- ärende 3984af57 ddl_vakt (2 gånger): Migration 314 kördes utan ägarens ja

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-14T21:54:56Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "ea5def9d7c2dd5b451daa9f708ea041cf3e598e1",
  "migration_ledger": [
    {
      "version": "20261114215456",
      "name": "314_larmvakt_driftflode",
      "checksum_md5": "c2fdce321e9b3c81780bed0709a5598a",
      "sha256": "efce8531287a993545612c59b6f88a6f9101f22c50dd6c1ff2bd7fb98eff9080",
      "checksum_avser": "markörraden plus supabase/migrations/314_larmvakt_driftflode.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_larmvakt_314 15/15"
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
      "utfall": "20/0/160/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 43645254619",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-14: \"314 - merge merge och drift ja. följ sedan ordningen\"",
    "supabase_migrations.schema_migrations 20261114215456"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```

## Avläsning i drift (Claude, 2026-11-14)

Avläst med select efter körningen:

- `supabase_migrations.schema_migrations`: `20261114215456 314_larmvakt_driftflode`.
- `zeus_ddl_vakt()`: md5 av källan (prosrc) `909cff8e867a0ec8a318a84631e88409` = 314:s version enligt källkontrollen i migrationen och återställningen.
- `zeus_ddl_drift_kvitto_314()` `1649c4070ce3c2ee2d77ef19e1117405`, `zeus_ddl_egen_rad_314(xid)` `c0ded0ec700b64234575ad59b62e3b33` och `zeus_selftest_larmvakt_314()` `0354ad92912141407bf233827505583d`, alla = 314:s exakta källor. Självtest i drift 15/15 enligt körningen.
- Constraint-triggern `zeus_ddl_drift_kvitto_314` finns på `zeus_ddl_logg` (1).
- `zeus_ddl_logg` under körningen: 4 rader. 2 ligger utanför flödet, nämligen de två `CREATE FUNCTION` före vaktbytet (`FORSTA_SATSER_314`). 2 ligger i flödet efter vaktbytet, med kvittot godkänt.
  - Det bekräftar i drift det som tidigare bara var härlett: Management API skriver migrationsposten i samma transaktion, och xmin-kontrollen godtar den.
- Ärendet `ddl:migration:314` från `ddl_vakt` är öppet med antal 2. Det är det väntade ärendet från 314:s egen installation, eftersom 253:s vakt gällde fram till bytet. Från och med nu öppnar en drift via zeus-drift-godkand inget ärende.
- Advisors 20/0/160/1 (oförändrade) enligt körningen ovan.
