# Kvitto: 322 i drift (2026-11-16)

**Beslut:** Tobias ja för 322 står i `supabase/migrations/DRIFT_JA.json` (2026-11-16: "844 får mitt ja när det är rätt"). GitHub Actions run 43894907678 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/322_natt_isolering.sql` |
| Filens sha256 (godkänd) | `fe7a2ccdd6f92bc5f7f76478157b9a3b93bddfe93e2ca8d206edc3dae8509046` |
| main | `d1ecfebdc4b1f248e79639019fbb5f3ee62345bf` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261116151911` |
| Namn | `322_natt_isolering` |
| Installationstid | 2026-11-16 15:19:11 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '322 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 43894907678', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 1 *** 0 *** / zeus_selftest_installningar 19/19 zeus_selftest_natt_isolering_322 10/10 |
| Lagrad md5 = md5 av körtexten (`543cc304b9fdaa7c05997fb9ce7b3fe3`), en sats | lika |
| Självtest i drift | zeus_selftest_installningar 19/19 zeus_selftest_natt_isolering_322 10/10 |
| DDL-vakt | 24 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 22/0/160/1 → 22/0/160/1 |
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
  "verified_at": "2026-11-16T15:19:11Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "d1ecfebdc4b1f248e79639019fbb5f3ee62345bf",
  "migration_ledger": [
    {
      "version": "20261116151911",
      "name": "322_natt_isolering",
      "checksum_md5": "543cc304b9fdaa7c05997fb9ce7b3fe3",
      "sha256": "fc8ba8ad2c03e198c2d504a76fb76abee6f62f3231318aaa8bdcccba09e0d8af",
      "checksum_avser": "markörraden plus supabase/migrations/322_natt_isolering.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_installningar 19/19 zeus_selftest_natt_isolering_322 10/10"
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
      "utfall": "22/0/160/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 43894907678",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-16: \"844 får mitt ja när det är rätt\"",
    "supabase_migrations.schema_migrations 20261116151911"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```

## Avläsning i drift (Claude, 2026-11-16 16:25 CET, endast SELECT)

- `supabase_migrations.schema_migrations`: senaste är 20261116151911 `322_natt_isolering`, en post.
- Schemat `zeus_natt` finns. `zeus_natt.installation` har 1 installationskvitto.
- Cronjobb 3 `zeus-sjalvtester`: schemat `15 2 * * *` och active=true är oförändrade, användare och databas postgres. Kommandot är 322:s (20 683 tecken, md5 3593a16a52e8ef8561530511fd8ea75f).
- md5(prosrc) `zeus_selftest_installningar`: c0c1057407068866b6b9fb58eea6bb21 (322:s version).
- Självtest:
  - `zeus_selftest_natt_isolering_322()`: 10/10;
  - `zeus_selftest_installningar()`: 19/19.
- Advisors enligt workflowets efterkontroll: 22/0/160/1 → 22/0/160/1, oförändrat.
- **Körningarna 55–57:**
  - Körning 55 (43876320161) och 56 (43880246266) stoppades i grinden innan något kördes. Advisors var 22 från 315 mot baslinjen 20 i STATUS.
  - Körning 57 (43888950558) fastnade i GitHubs kö utan jobb.
  - Installationen gjordes av körning 58 (43894907678).
- **Kvar:**
  - Efterkontroll av den första riktiga natten, 17 november kl. 02:15 UTC. Natten är paused, och därmed röd, så länge molnet är av (M1).
  - Återställningen (`drop schema zeus_natt cascade`) kräver Tobias separata beslut.
- Samma PR tar också med kvittot för 320 (#846, run 43845400141), samlat enligt Tobias kostnadsbeslut 2026-11-16 om ett kvitto per dygn.
