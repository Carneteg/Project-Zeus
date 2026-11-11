# Kvitto: 278 i drift (2026-11-10)

**Beslut:** Tobias ja för 278 står i `supabase/migrations/DRIFT_JA.json` (2026-11-10: "gör merge och produktionsinstallation"). GitHub Actions run 42776226861 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/278_moln_byggko_vid_korning.sql` |
| Filens sha256 (godkänd) | `7ede6cde166348468537285e2252ad6c8be196e512de89901fcf7ee9793c9786` |
| main | `b490740ded77ae8cbe01bef7c17b65398af63448` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261110073459` |
| Namn | `278_moln_byggko_vid_korning` |
| Installationstid | 2026-11-10 07:34:59 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '278 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 42776226861', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 3 *** 0 *** / zeus_selftest_drift_scheduler_278 12/12 |
| Lagrad md5 = md5 av körtexten (`06607c9f00e112b134b3c7d8c18afe95`), en sats | lika |
| Självtest i drift | rader: *** 2 *** 0 *** / zeus_selftest_drift_scheduler_278 12/12 |
| DDL-vakt | 1 rader med markören, 1 räknade som incident, 0 andra |
| Advisors före → efter | 20/0/157/1 → 20/0/157/1 |
| Ja på drift_migration i beslutskön | inget |

paket_sha256: `4fe1b3d4e2eee9bf3900a87f4fe8fd051a15fca8f1d87d934e5c5e03be5ec8c8`.
test_sha256: `350809d56ee0bfd11750028468486e44f3646b852712d4dad74815b5ab5401ef`.
## Känt brus: incidentärende

253:s DDL-vakt godtar en körning med markören bara när Tobias ja på `drift_migration` för numret är högst 24 timmar gammalt. Det fanns inte, så körningen blev ett incidentärende (`zeus_arende`, källa `ddl_vakt`). Tobias ja i `supabase/migrations/DRIFT_JA.json` är beviset; ärendet stängs med hänvisning till det här kvittot. Följduppgift: en kvittotyp för körningar med ja i listan (docs/zeus/DRIFT.md).

## Senare nummer i samma körning

- 279 stoppades före apply och är inte installerat: torrkörningen av 279 misslyckades: SQLSTATE okänt: nätverksfel: TimeoutError; inget ändrat.
- Kördes inte: 280, 281.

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
  "verified_at": "2026-11-10T07:34:59Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "b490740ded77ae8cbe01bef7c17b65398af63448",
  "migration_ledger": [
    {
      "version": "20261110073459",
      "name": "278_moln_byggko_vid_korning",
      "checksum_md5": "06607c9f00e112b134b3c7d8c18afe95",
      "sha256": "ee5715f51723f903b71c92741fc4c43e77f25f7d30847dcb3876386015d3b697",
      "checksum_avser": "markörraden plus supabase/migrations/278_moln_byggko_vid_korning.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "rader: *** 2 *** 0 *** / zeus_selftest_drift_scheduler_278 12/12"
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
    "GitHub Actions run 42776226861",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-10: \"gör merge och produktionsinstallation\"",
    "supabase_migrations.schema_migrations 20261110073459"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
