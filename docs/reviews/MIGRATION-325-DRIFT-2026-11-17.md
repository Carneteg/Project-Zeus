# Kvitto: 325 i drift (2026-11-17)

**Beslut:** Tobias ja för 325 står i `supabase/migrations/DRIFT_JA.json` (2026-11-17: "det ingår i ditt mandat"). GitHub Actions run 44027104471 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/325_robusta_sjalvtester.sql` |
| Filens sha256 (godkänd) | `120ab79aca17df7499895ef6fc639a54a6c0c55b7de68badcb9a27fb378a102d` |
| main | `9414a2d6589ebcf10e6f4c910de5d11ce3076565` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261117055433` |
| Namn | `325_robusta_sjalvtester` |
| Installationstid | 2026-11-17 05:54:33 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '325 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 44027104471', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_inga_smatak_252 11/11 zeus_selftest_budget 6/6 zeus_selftest_modellval_uppgift 6/6 zeus_selftest_modellval_anropbar 8/8 zeus_selftest_agentaktivitet_221 5/5 zeus_selftest_incidenter_261 16/16 zeus_selftest_beteende_262 19/19 zeus_selftest_reservation_264 9/9 zeus_selftest_styrkontrakt 8/8 zeus_selftest_mistral 5/5 |
| Lagrad md5 = md5 av körtexten (`40572f40b3d8be0c9f662a3a7f41eac9`), en sats | lika |
| Självtest i drift | zeus_selftest_inga_smatak_252 11/11 zeus_selftest_budget 6/6 zeus_selftest_modellval_uppgift 6/6 zeus_selftest_modellval_anropbar 8/8 zeus_selftest_agentaktivitet_221 5/5 zeus_selftest_incidenter_261 16/16 zeus_selftest_beteende_262 19/19 zeus_selftest_reservation_264 9/9 zeus_selftest_styrkontrakt 8/8 zeus_selftest_mistral 5/5 |
| DDL-vakt | 12 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 23/0/160/1 → 23/0/160/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende 5c170ed0 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #811
- ärende f305ecf9 ddl_vakt (2 gånger): Migration 312 kördes utan ägarens ja
- ärende bcbf8b1a merge_vakt (1 gånger): Merge utan leveranskvitto: PR #812
- ärende db81d0f6 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #810
- ärende bc763001 ddl_vakt (2 gånger): Migration 313 kördes utan ägarens ja
- ärende 16b1a283 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #816
- ärende 8a1b189d merge_vakt (1 gånger): Merge utan leveranskvitto: PR #815
- ärende 59614f7a merge_vakt (1 gånger): Merge utan leveranskvitto: PR #814
- ärende cc890fc7 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #823
- ärende 39addc57 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #826
- ärende f592ab55 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #829
- ärende a3f8d3f0 merge_vakt (1 gånger): Push till main utan PR: c305723
- ärende 09b7ef11 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #827
- ärende 62b6748d merge_vakt (1 gånger): Merge utan leveranskvitto: PR #828
- ärende 0585a180 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #833
- ärende 874b9afc merge_vakt (1 gånger): Merge utan leveranskvitto: PR #836
- ärende e660b92f merge_vakt (1 gånger): Merge utan leveranskvitto: PR #799
- ärende d3fe5421 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #832
- ärende 453a3c1d merge_vakt (1 gånger): Merge utan leveranskvitto: PR #838
- ärende 2ce10b60 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #834

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-17T05:54:33Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "9414a2d6589ebcf10e6f4c910de5d11ce3076565",
  "migration_ledger": [
    {
      "version": "20261117055433",
      "name": "325_robusta_sjalvtester",
      "checksum_md5": "40572f40b3d8be0c9f662a3a7f41eac9",
      "sha256": "06d18b3b95de341b727a95c683701f05d422a0a3a6a5c4da3f3e188f22fc04a2",
      "checksum_avser": "markörraden plus supabase/migrations/325_robusta_sjalvtester.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_inga_smatak_252 11/11 zeus_selftest_budget 6/6 zeus_selftest_modellval_uppgift 6/6 zeus_selftest_modellval_anropbar 8/8 zeus_selftest_agentaktivitet_221 5/5 zeus_selftest_incidenter_261 16/16 zeus_selftest_beteende_262 19/19 zeus_selftest_reservation_264 9/9 zeus_selftest_styrkontrakt 8/8 zeus_selftest_mistral 5/5"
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
      "utfall": "23/0/160/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 44027104471",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-17: \"det ingår i ditt mandat\"",
    "supabase_migrations.schema_migrations 20261117055433"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```

## Avläsning i drift (Claude, 2026-11-17 cirka 07:00 CET, bara SELECT och självtester som rullas tillbaka)
- **schema_migrations:** 20261117055433 `325_robusta_sjalvtester`.
- **md5(pg_get_functiondef)** för de tolv funktionerna är exakt 325:s:
  - `zeus_gr_test_anrop` 0422c0cd
  - `zeus_selftest_inga_smatak_252` 6f0ff1c4
  - `zeus_selftest_budget` 830acc72
  - `zeus_selftest_modellval_uppgift` 1ef1b060
  - `zeus_selftest_modellval_anropbar` 51ba0630
  - `zeus_selftest_agentaktivitet_221` 829a1410
  - `zeus_fore261_selftest_beslutsrouting_253` 88d7fd09
  - `zeus_selftest_incidenter_261` e9c7dd8e
  - `zeus_selftest_beteende_262` b3dfc705
  - `zeus_selftest_reservation_264` 79e6336f
  - `zeus_selftest_styrkontrakt` 3d6f6c93
  - `zeus_selftest_mistral` 14f8a16a
- **De femton sviter som var röda i nattpasset 377b8caa är gröna i drift**, provade i delar på under 60 s:

  | Svit | Resultat |
  |---|---|
  | granskning | 6/6 |
  | inga_smatak_252 | 11/11 |
  | projekt_tillagg | 16/16 |
  | projektbygge | 3/3 |
  | budget | 6/6 |
  | modellval_uppgift | 6/6 |
  | modellval_anropbar | 8/8 |
  | agentaktivitet_221 | 5/5 |
  | beslutsrouting_253 | 19/19 |
  | beteende_262 | 19/19 |
  | reservation_264 | 9/9 |
  | styrkontrakt | 8/8 |
  | mistral | 5/5 |
  | incidenter_261 | 16/16 |
  | utredning_till_beslut_269 | 5/5 |

- **las_stor_223:** 6/6, efter att ägaren stämt av provbankens Gemini-kort 2026-11-17.
- **Nästa nattpass** (2026-11-18 02:15 UTC) väntas bli grönt. Efterkontrollen är schemalagd till 03:45 CET.
- **Samlat kvitto per dygn:** samma PR tar med 323 och molnprovet.
