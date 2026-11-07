# Kvitto: 252 i drift (2026-11-07)

**Beslut:** Tobias ja för 252 står i `supabase/migrations/DRIFT_JA.json` (2026-11-06: "243, 249, 251, 252 nd 253 is yes"). GitHub Actions run 42345766521 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/252_inga_smatak.sql` |
| Filens sha256 (godkänd) | `9bc13cc551fce70c513c29411cfc21fb2e161db5a0029b3e6c3884e31234c9a3` |
| main | `7aabcceb8beb2bb00ad55d98d378e65984339dec` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261107061206` |
| Namn | `252_inga_smatak` |
| Installationstid | 2026-11-07 06:12:07 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '252 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 42345766521', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_byggorder 16/16 zeus_selftest_byggorder_budget_229 26/26 zeus_selftest_flode_224 23/23 zeus_selftest_forbedomning 9/9 zeus_selftest_korningstak_245 11/11 zeus_selftest_modellbudget 5/5 zeus_selftest_moln_bygge 10/10 zeus_selftest_moln_kokopplad 13/13 zeus_selftest_multiprojekt 14/14 zeus_selftest_nasta_steg_230 9/9 zeus_selftest_nycklar 9/9 zeus_selftest_parallelbygge 8/8 zeus_selftest_styrskydd 9/9 zeus_selftest_tak_golv 3/3 zeus_selftest_trappan_227 23/23 zeus_selftest_uppdragsbudget 8/8 zeus_selftest_utforska_226 36/36 zeus_selftest_inga_smatak_252 11/11 |
| Lagrad md5 = md5 av körtexten (`f5034636d7b702b9dd9b3ba414fec6db`), en sats | lika |
| Självtest i drift | zeus_selftest_byggorder 16/16 zeus_selftest_byggorder_budget_229 26/26 zeus_selftest_flode_224 23/23 zeus_selftest_forbedomning 9/9 zeus_selftest_korningstak_245 11/11 zeus_selftest_modellbudget 5/5 zeus_selftest_moln_bygge 10/10 zeus_selftest_moln_kokopplad 13/13 zeus_selftest_multiprojekt 14/14 zeus_selftest_nasta_steg_230 9/9 zeus_selftest_nycklar 9/9 zeus_selftest_parallelbygge 8/8 zeus_selftest_styrskydd 9/9 zeus_selftest_tak_golv 3/3 zeus_selftest_trappan_227 23/23 zeus_selftest_uppdragsbudget 8/8 zeus_selftest_utforska_226 36/36 zeus_selftest_inga_smatak_252 11/11 |
| DDL-vakt | 42 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 15/0/147/1 → 15/0/147/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- fråga 172cfbc1 merge_vakt: Merge utanför verkställaren: PR #604

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-07T06:12:07Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "7aabcceb8beb2bb00ad55d98d378e65984339dec",
  "migration_ledger": [
    {
      "version": "20261107061206",
      "name": "252_inga_smatak",
      "checksum_md5": "f5034636d7b702b9dd9b3ba414fec6db",
      "sha256": "03649335d4c46d7adcc938511cf388ece27c6ef6390753f5d00db2ca565e7266",
      "checksum_avser": "markörraden plus supabase/migrations/252_inga_smatak.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_byggorder 16/16 zeus_selftest_byggorder_budget_229 26/26 zeus_selftest_flode_224 23/23 zeus_selftest_forbedomning 9/9 zeus_selftest_korningstak_245 11/11 zeus_selftest_modellbudget 5/5 zeus_selftest_moln_bygge 10/10 zeus_selftest_moln_kokopplad 13/13 zeus_selftest_multiprojekt 14/14 zeus_selftest_nasta_steg_230 9/9 zeus_selftest_nycklar 9/9 zeus_selftest_parallelbygge 8/8 zeus_selftest_styrskydd 9/9 zeus_selftest_tak_golv 3/3 zeus_selftest_trappan_227 23/23 zeus_selftest_uppdragsbudget 8/8 zeus_selftest_utforska_226 36/36 zeus_selftest_inga_smatak_252 11/11"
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
      "utfall": "15/0/147/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 42345766521",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-06: \"243, 249, 251, 252 nd 253 is yes\"",
    "supabase_migrations.schema_migrations 20261107061206"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
