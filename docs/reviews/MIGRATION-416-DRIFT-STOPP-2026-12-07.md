# STOPP: migration 416 installerad men inte godkänd (2026-12-07)

**Det här kvittot är inget godkännande och ska inte mergas som ett lyckat kvitto.** `zeus-drift-godkand` installerade migrationen, men en kontroll efter installationen höll inte: advisors kunde inte läsas (HTTP 502): SQLSTATE okänt: error code: 502.

- Numret står kvar under `ej_i_drift` i `STATUS.json`. Senare nummer i samma körning kördes inte.
- Claude utreder och föreslår rättning eller återställning i en egen PR.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/416_radslag.sql` |
| Filens sha256 (godkänd) | `ab21fb9475b4f7b3a0bcbf3f9aad60eea2c5f690b1a5febe161a2863a900c8d2` |
| main | `8cd30b7596a455984b20a5419977943968e296d7` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261207083442` |
| Namn | `416_radslag` |
| Installationstid | 2026-12-07 08:34:44 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '416 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 47781505663', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 8 *** 0 *** *** 1 *** 0 *** *** 8 *** 0 *** *** 9 *** 0 *** / zeus_selftest_radslag_416 6/6 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`41dc86b09e26a528a9322bd799e0b100`), en sats | lika |
| Självtest i drift | zeus_selftest_radslag_416 6/6 |
| DDL-vakt | 19 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 26/0/169/1 → **inte godkänd** |
| Ja på drift_migration i beslutskön | inget |

## Senare nummer i samma körning

- Kördes inte: 421.

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-07T08:34:44Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "8cd30b7596a455984b20a5419977943968e296d7",
  "migration_ledger": [
    {
      "version": "20261207083442",
      "name": "416_radslag",
      "checksum_md5": "41dc86b09e26a528a9322bd799e0b100",
      "sha256": "6368cd9728f2b421edd33f600f0fd3c6d3559553d909b76bfb216925b85a5800",
      "checksum_avser": "markörraden plus supabase/migrations/416_radslag.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_radslag_416 6/6"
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
      "utfall": "fail"
    }
  ],
  "drift": "unexpected",
  "evidence_refs": [
    "GitHub Actions run 47781505663",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-07: \"Ja, driftsätt 415–417\"",
    "supabase_migrations.schema_migrations 20261207083442"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```

## Efterkontroll (Claude, 2026-12-07 08:36–08:45 UTC)

Stoppet kom från Supabase (HTTP 502 när advisors lästes efter installationen). Det var samma fel som 06:06 för 415, och då gick en ny körning igenom. Installationen, md5, självtestet och DDL-vakten var gröna. Advisors efter installationen lästes med `get_advisors` (security) och SELECT i drift:

| Kontroll | Utfall |
|---|---|
| Advisors efter | 26 INFO rls_enabled_no_policy / 0 ERROR / 169 WARN authenticated_security_definer_function_executable / 1 WARN auth_leaked_password_protection = 26/0/169/1, samma som före. Inget fynd nämner radslag |
| `zeus_selftest_radslag_416()` | 6/6 |
| md5 för `zeus_radslag_avgor_416` och `zeus_selftest_radslag_416` | `8fae86ca…`, `2fc2def7…` (det som 421:s kontroll kräver) |
| ACL, security och search_path | `{postgres=X/postgres}`, definer, `public, pg_temp` |
| `select count(*) from zeus_radslag` | 0 |
| 421 | inte installerad |

416 räknas därför som i drift. Det gör ingenting innan 417 finns, eftersom `zeus_radslag_starta` bara kan anropas av `service_role` och bara 417 anropar den. Nästa steg är 421 i en egen körning och sedan 417 efter kontroll.
