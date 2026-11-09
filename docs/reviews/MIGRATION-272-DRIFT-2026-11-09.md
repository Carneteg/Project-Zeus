# Kvitto: 272 i drift (2026-11-09)

**Beslut:** Tobias ja för 272 står i `supabase/migrations/DRIFT_JA.json` (2026-11-08: "skippa gemini och pusha till drift idag då det är kvotstopp uppenbarlien, gäller även 665 när det ärklart"). GitHub Actions run 42567985710 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/272_cockpit_atgarder.sql` |
| Filens sha256 (godkänd) | `d41f34da025253c0b92e53bd626a672478276c830b3ac38cc4515342e5c90727` |
| main | `3efbfd2d0a38e5c85bde8609213371917fe34c9d` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261109053404` |
| Namn | `272_cockpit_atgarder` |
| Installationstid | 2026-11-09 05:34:05 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '272 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 42567985710', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 1 *** 0 *** / zeus_selftest_cockpit_atgarder_272 2/2 |
| Lagrad md5 = md5 av körtexten (`724504b47fecba571eedeecfc1305d19`), en sats | lika |
| Självtest i drift | zeus_selftest_cockpit_atgarder_272 2/2 |
| DDL-vakt | 2 rader med markören, 2 räknade som incident, 0 andra |
| Advisors före → efter | 15/0/155/1 → 15/0/155/1 |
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
  "verified_at": "2026-11-09T05:34:05Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "3efbfd2d0a38e5c85bde8609213371917fe34c9d",
  "migration_ledger": [
    {
      "version": "20261109053404",
      "name": "272_cockpit_atgarder",
      "checksum_md5": "724504b47fecba571eedeecfc1305d19",
      "sha256": "0b56e4d0206ce57cddb4c838503bb1f88e591afbbcb0ee5987735c89b9f1e925",
      "checksum_avser": "markörraden plus supabase/migrations/272_cockpit_atgarder.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_cockpit_atgarder_272 2/2"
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
      "utfall": "15/0/155/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 42567985710",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-08: \"skippa gemini och pusha till drift idag då det är kvotstopp uppenbarlien, gäller även 665 när det ärklart\"",
    "supabase_migrations.schema_migrations 20261109053404"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
