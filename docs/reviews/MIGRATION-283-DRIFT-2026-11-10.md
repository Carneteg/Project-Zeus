# Kvitto: 283 i drift (2026-11-10)

**Beslut:** Tobias ja för 283 står i `supabase/migrations/DRIFT_JA.json` (2026-11-10: "DRIFT_JA för SQL 283 med hash 53eee75e…14ac, med torrkörning, efterprov och advisors enligt grinden. I samma pass: uppdatera instruktionen i den befintliga 18-rapporttasken så att den skriver rånamnet"). GitHub Actions run 42791190888 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/283_audit_kallidentitet.sql` |
| Filens sha256 (godkänd) | `53eee75e5f0d7540ea81e54708ffd72b65585daba4ed878e4c3c88583d8b14ac` |
| main | `e5414bff3c7efb60439c649b8215974a9dc67300` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261110093031` |
| Namn | `283_audit_kallidentitet` |
| Installationstid | 2026-11-10 09:30:32 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '283 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 42791190888', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 1 *** 0 *** / zeus_selftest_roadmap_audit 4/4 |
| Lagrad md5 = md5 av körtexten (`a2107645d6af0b75025047fee555bfb1`), en sats | lika |
| Självtest i drift | zeus_selftest_roadmap_audit 4/4 |
| DDL-vakt | 2 rader med markören, 2 räknade som incident, 0 andra |
| Advisors före → efter | 20/0/157/1 → 20/0/157/1 |
| Ja på drift_migration i beslutskön | inget |

## Känt brus: incidentärende

253:s DDL-vakt godtar en körning med markören bara när Tobias ja på `drift_migration` för numret är högst 24 timmar gammalt. Det fanns inte, så körningen blev ett incidentärende (`zeus_arende`, källa `ddl_vakt`). Tobias ja i `supabase/migrations/DRIFT_JA.json` är beviset; ärendet stängs med hänvisning till det här kvittot. Följduppgift: en kvittotyp för körningar med ja i listan (docs/zeus/DRIFT.md).

## Väntande larm efter körningen

- ärende 6d54abe4 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #614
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
- ärende 586641b4 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #628
- ärende 61fcd197 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #625
- ärende d9ef8dae merge_vakt (1 gånger): Merge utan leveranskvitto: PR #630
- ärende 0c798ecf merge_vakt (1 gånger): Merge utan leveranskvitto: PR #631
- ärende 7f0d1659 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #632
- ärende ba1b56de merge_vakt (1 gånger): Merge utan leveranskvitto: PR #629
- ärende 0660c59d merge_vakt (1 gånger): Merge utan leveranskvitto: PR #635
- ärende 5c1db8e9 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #633
- ärende e678e6ba merge_vakt (1 gånger): Merge utan leveranskvitto: PR #636

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-10T09:30:32Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "e5414bff3c7efb60439c649b8215974a9dc67300",
  "migration_ledger": [
    {
      "version": "20261110093031",
      "name": "283_audit_kallidentitet",
      "checksum_md5": "a2107645d6af0b75025047fee555bfb1",
      "sha256": "d802010370b893621dd4841d269b9a664216d1bd2820ad2123b7ab78809c946d",
      "checksum_avser": "markörraden plus supabase/migrations/283_audit_kallidentitet.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_roadmap_audit 4/4"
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
    "GitHub Actions run 42791190888",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-10: \"DRIFT_JA för SQL 283 med hash 53eee75e…14ac, med torrkörning, efterprov och advisors enligt grinden. I samma pass: uppdatera instruktionen i den befintliga 18-rapporttasken så att den skriver rånamnet\"",
    "supabase_migrations.schema_migrations 20261110093031"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
