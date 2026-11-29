# Kvitto: 373 i drift (2026-11-28)

**Beslut:** Tobias ja för 373 står i `supabase/migrations/DRIFT_JA.json` (2026-11-28: "drift-ja 02251183…"). GitHub Actions run 46171720668 körde från main 56f48681. Körningen **stoppade efter apply** på advisorskontrollen (26/0/163/1 mot väntat 26/0/162/1) och lämnade STOPP-utkastet i PR #1159. Tobias godtog läget 2026-11-28 cirka 19:35 CET, ordagrant: "godta 373 med advisors 26/0/163/1, du mergar kvitto-PR:en". Det här kvittot ersätter STOPP-utkastet, och `STATUS.json` flyttar 373 till `i_drift` med den nya baslinjen.

Migrationen är installerad, självtestet går 9/9 i drift och ingen återställning har gjorts.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/373_granskarprov.sql` |
| Filens sha256 (godkänd) | `02251183dfd18bf8a9ea4555f46747d4548da552643c5c3fec61060f16e5e692` |
| Återställningens sha256 | `8a5fb51a509f32195b24b031032a762d6bd474143739338a910769ab52dcd473` |
| main | `56f48681cd7f9ad72520d471c6a0fd20ef41c0a0` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261128174115` |
| Namn | `373_granskarprov` |
| Installationstid | 2026-11-28 17:41:16 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '373 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 46171720668', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 2 *** 0 *** *** 2 *** 0 *** *** 5 *** 0 *** *** 0 *** 1 *** *** 6 *** 0 *** *** 14 *** 0 *** *** 29 *** 0 *** *** 7 *** 0 *** / zeus_selftest_granskarprov_368 9/9 |
| Lagrad md5 = md5 av körtexten (`44c3be2ed0a1c31cec290689b3b4849a`), en sats | lika |
| Självtest i drift | zeus_selftest_granskarprov_368 9/9 |
| DDL-vakt | 5 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 26/0/162/1 → 26/0/163/1 (**godtaget av Tobias**, se nedan) |
| Ja på drift_migration i beslutskön | inget |

## Advisorsdeltat: +1 och varför det är avsiktligt

Driftordningen för 373 saknade en rad om väntade advisors, så kontrollen efter apply jämförde mot baslinjen 26/0/162/1 och stoppade körningen. Deltat är **+1 i hink 3** (`authenticated_security_definer_function_executable`):

```
Function public.zeus_granskarprov_bestall(p_provider text, p_model text) can be executed by the
`authenticated` role as a `SECURITY DEFINER` function via /rest/v1/rpc/zeus_granskarprov_bestall.
```

Det är avsiktligt och ingen ny sorts rättighet:

- `zeus_granskarprov_bestall` **är** ägarens beställningsväg. Den ska kunna anropas från Kommandobryggan, därför `grant execute` till `authenticated`.
- Funktionen prövar själv vem som anropar: ägaren med giltig session (`zeus_agarens_session()`), `service_role`, eller ett anrop helt utan API-roll. Övriga nekas utan ändring.
- Varningen är samma mönster som de 162 övriga i hinken; `supabase/migrations/373_granskarprov.sql` lägger ingen tabell, kolumn, inställning, trigger eller cron.
- Felet var mitt: raden om väntat delta skulle ha stått i driftordningen före körningen. Den bristen ärvdes från 368:s driftordning. Rättat i det här kvittot genom att baslinjen nu är registrerad som 26/0/163/1.

Advisors avlästa igen 2026-11-29 cirka 00:44 UTC: 26 INFO (`rls_enabled_no_policy`), 0 ERROR, 163 WARN (`authenticated_security_definer_function_executable`, `zeus_granskarprov_bestall` med i listan), 1 WARN (`auth_leaked_password_protection`).

## Avläsning i drift efter körningen (bara SELECT)

Funktionerna (md5 och ACL, `pg_get_functiondef`), lika med källkontrollen i driftordningen:

| Funktion | md5 | ACL |
|---|---|---|
| `zeus_modellanslutning_slutfor(uuid,uuid,boolean)` | `a6e715dcecf86d8e011b9e34770890cb` | `{postgres=X/postgres,service_role=X/postgres}` |
| `zeus_modellanslutning_kandidat(uuid,text,text,text,uuid)` | `31099423ff07119f5320d3477c9a141e` | `{postgres=X/postgres,service_role=X/postgres}` |
| `zeus_granskarprov_version(text,text)` | `8decb6b6a6769d2df99c0c1d18d413e6` | `{postgres=X/postgres}` |
| `zeus_granskarprov_bestall(text,text)` | `3e39cba41057168564acac36803e5138` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` |
| `zeus_selftest_granskarprov_368()` | `00da5663bed1c8fdb6caaf423ca8196a` | `{postgres=X/postgres}` |

Alla fem är `security definer` med `search_path=public`.

Övrigt, avläst 2026-11-29 cirka 00:25 CET:

- `select count(*) from zeus_modell_godkannande` → **0**. Väntat: effekten kommer först när Växeln med `recovery.ts` är publicerad och någon kör `zeus_granskarprov_bestall('openai', 'gpt-6.1-sol')`.
- `supabase_migrations.schema_migrations` har version `20261128174115` → 1 rad.
- `select count(*) filter (where ok), count(*) from zeus_selftest_granskarprov_368()` → **9 och 9**.

## Vad som återstår efter kvittot

1. Publicera Växeln (11 filer från main) med granskarprovets `recovery.ts`.
2. Beställa provet: `select zeus_granskarprov_bestall('openai', 'gpt-6.1-sol')`, och läsa utfallet i `zeus_modell_godkannande` med SELECT.
3. PR #1159 (STOPP-utkastet) stängs; det här kvittot är det som gäller.

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-28T17:41:16Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "56f48681cd7f9ad72520d471c6a0fd20ef41c0a0",
  "migration_ledger": [
    {
      "version": "20261128174115",
      "name": "373_granskarprov",
      "checksum_md5": "44c3be2ed0a1c31cec290689b3b4849a",
      "sha256": "16b0b1c057d8c427249539fd7219b2e9b04aa34b0d9690bee373407f72b0418c",
      "checksum_avser": "markörraden plus supabase/migrations/373_granskarprov.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_granskarprov_368 9/9"
    },
    {
      "namn": "lagrad md5 = körtexten",
      "utfall": "pass"
    },
    {
      "namn": "DDL-vakt",
      "utfall": "pass"
    },
    {
      "namn": "funktionernas md5 och ACL i drift mot källkontrollen",
      "utfall": "pass (fem av fem)"
    }
  ],
  "security_checks": [
    {
      "namn": "Supabase advisors (security)",
      "utfall": "26/0/163/1, +1 WARN för zeus_granskarprov_bestall (avsiktligt, godtaget av ägaren 2026-11-28); ny baslinje i STATUS.json"
    }
  ],
  "drift": "expected",
  "evidence_refs": [
    "GitHub Actions run 46171720668",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-28: \"drift-ja ***\"",
    "supabase_migrations.schema_migrations 20261128174115",
    "Tobias i chatten 2026-11-28 cirka 19:35 CET: \"godta 373 med advisors 26/0/163/1, du mergar kvitto-PR:en\"",
    "docs/zeus/AGARBESLUT.md, avsnittet 2026-11-28: 373 godtas i drift"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Claude (avläsning i drift med SELECT); Carneteg (ja i DRIFT_JA.json och godtagande av advisorsdeltat)"
}
```
