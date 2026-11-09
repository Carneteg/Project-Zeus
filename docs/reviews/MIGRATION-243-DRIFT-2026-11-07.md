# Kvitto: 243 i drift (2026-11-07)

**Beslut:** Tobias ja för 243 står i `supabase/migrations/DRIFT_JA.json` (2026-11-06: "243, 249, 251, 252 nd 253 is
yes"). GitHub Actions run 42331634676 (`zeus-drift-godkand`) körde från main `8d366739` med den fil och den sha256
som jobbet `forbered` visade, installerade migrationen och klarade alla kontroller utom advisors. Advisors blev
13/0/145/1, och flödet väntade sig oförändrat 13/0/137/1, eftersom driftordningen för 243 inte angav något värde.
Körningen stoppade därför och skrev ett STOPP-kvitto (`docs/reviews/MIGRATION-243-DRIFT-STOPP-2026-11-07.md`, PR
#602). Det här kvittot godtar de 8 nya fynden som avsedda och för in 243 i `i_drift`.

**Förhållandet till PR #602:** #602 innehåller bara STOPP-kvittot, som jobbet `kvitto` pushade (PR:en kunde inte
skapas av workflowets token, HTTP 403). Den här PR:en innehåller samma STOPP-kvitto byte för byte (blob
`07ee80af`), så att historiken finns på main även om #602 stängs. #602 kan stängas utan merge när den här PR:en är
mergad; mergas den ändå först, ger samma fil ingen konflikt.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/243_projektkanvas.sql` |
| Filens sha256 (godkänd) | `4d9046cfd66107c4ceb3ed58b8111a4049c3f548865f883736e2e1905e32ae9a` |
| main | `8d366739f51fb71ebafd23f4e2ee405bae10465c` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261107025707` |
| Namn | `243_projektkanvas` |
| Installationstid | 2026-11-07 02:57:08 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '243 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 42331634676', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_kanvas_243 22/22 |
| Lagrad md5 = md5 av körtexten (`088740bbf787dc0d479d65f912902fde`), en sats | lika |
| Självtest i drift | zeus_selftest_kanvas_243 22/22 |
| DDL-vakt | 108 rader med markören, 0 räknade som incident eller utanför flödet, 0 andra |
| Advisors före → efter | 13/0/137/1 → 13/0/145/1 (+8, godtas nedan; övriga 0 → 0) |
| Ja på drift_migration i beslutskön | inget |

Läst igen 2026-11-07 med enbart `select` (Supabase MCP, ingen ändring i drift):

- `supabase_migrations.schema_migrations`: version `20261107025707`, namn `243_projektkanvas`, en sats, md5
  `088740bbf787dc0d479d65f912902fde`, sha256 `889ba7e07a2e56adbeb605f44588b4d1d3c02e1e2373d02dd3585cff7c81fe53`,
  146 919 tecken; den senaste versionen i tabellen. Samma md5 och sha256 räknas lokalt ur filen på `8d366739` med
  `korttext` i `scripts/zeus_drift_godkand.py`.
- `zeus_ddl_logg`: 108 rader med körningens markör, 0 med `utanfor_flodet`.
- Advisors (security): `rls_enabled_no_policy` INFO 13, `authenticated_security_definer_function_executable` WARN
  145, `auth_leaked_password_protection` WARN 1, inga andra (13/0/145/1, övriga 0).

## Advisors: de 8 nya fynden är avsedda

Alla 8 är `authenticated_security_definer_function_executable` för ägarens kanvasfunktioner. I drift (läst ur
`pg_proc`): `prosecdef` sant, ACL `{postgres=X/postgres,authenticated=X/postgres}`, inte körbar för `anon`. Var och
en avbryter för den som inte är ägaren, antingen själv med `is_admin()` eller genom `zeus_kanvas_las`, som börjar med
`if not public.is_admin() then` (rad 411 i filen) och inte är körbar för någon API-roll.

| Funktion | Grind (rad i `243_projektkanvas.sql`) |
|---|---|
| `zeus_kanvas_angra(bigint)` | `if not public.is_admin() then` (1443) |
| `zeus_kanvas_ateruppta(uuid, integer, text)` | `zeus_kanvas_las(p_kort, p_version)` (1074) |
| `zeus_kanvas_flytta(uuid, integer, text, text, integer)` | `zeus_kanvas_las(p_kort, p_version)` (1118) |
| `zeus_kanvas_forslag_svara(uuid, text, integer, text)` | `if not public.is_admin() then` (1377) |
| `zeus_kanvas_fraga(uuid, text)` | `if not public.is_admin() then` (1224) |
| `zeus_kanvas_omdirigera(uuid, integer, text)` | `zeus_kanvas_las(p_kort, p_version)` (1281) |
| `zeus_kanvas_pausa(uuid, integer, text)` | `zeus_kanvas_las(p_kort, p_version)` (1049) |
| `zeus_kanvas_stoppa(uuid, integer, text)` | `zeus_kanvas_las(p_kort, p_version)` (1095) |

Det är samma klass som de 137 som redan godtagits (ägarens RPC:er, till exempel `zeus_projekt_pausa`,
`zeus_ide_besluta` och `zeus_secret_save`): körbara för `authenticated` för att webbsidan anropar dem som ägaren,
med ägarkontrollen i funktionen. Inga andra hinkar ändrades: inga nya tabeller utan policy, inga ERROR, ingen
funktion utan `search_path` och ingen security definer för `anon`.

En lokal körning (Postgres 16, `tests/db/supabase_stubs.sql`, migrationerna i `i_drift` i STATUS-ordning) ger
exakt samma 8 nya funktioner, och samma räkning före och efter som i drift (137 → 145).

## Varför flödet inte godtog det själv

`scripts/zeus_drift_godkand.py` hade baslinjen 13/0/137/1 i koden, och utan "Advisors väntas bli" i
driftordningen väntade det sig oförändrat. Det var rätt beteende: en ändring som inte stod i repot stoppade. Den
här PR:en gör baslinjen till det värde som STATUS.json har registrerat för den senaste migrationen i `i_drift`
(nu 243: 13/0/145/1), och anger värdet före och efter för varje migration som återstår.

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-07T02:57:08Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "8d366739f51fb71ebafd23f4e2ee405bae10465c",
  "migration_ledger": [
    {
      "version": "20261107025707",
      "name": "243_projektkanvas",
      "checksum_md5": "088740bbf787dc0d479d65f912902fde",
      "sha256": "889ba7e07a2e56adbeb605f44588b4d1d3c02e1e2373d02dd3585cff7c81fe53",
      "checksum_avser": "markörraden plus supabase/migrations/243_projektkanvas.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_kanvas_243 22/22"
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
      "utfall": "13/0/145/1, +8 authenticated_security_definer_function_executable (zeus_kanvas_angra, _ateruppta, _flytta, _forslag_svara, _fraga, _omdirigera, _pausa, _stoppa), alla med is_admin(); godtas som avsedda"
    }
  ],
  "drift": "expected",
  "evidence_refs": [
    "GitHub Actions run 42331634676",
    "PR #602 (STOPP-kvittot från körningen)",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-06: \"243, 249, 251, 252 nd 253 is yes\"",
    "supabase_migrations.schema_migrations 20261107025707"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json); Claude som byggare (läsning i drift och det här kvittot); oberoende granskare: koordinatorns granskning av PR:en"
}
```
