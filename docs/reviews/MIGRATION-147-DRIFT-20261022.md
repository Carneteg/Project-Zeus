# Migration 147 — driftkvitto 2026-10-22

### Installation

| | |
|---|---|
| Projekt | zxxxmxrhvhxpvgqebqhb |
| Migration | `147_arbetslage`, version `20261022135623` |
| Källa | `supabase/migrations/147_arbetslage.sql` på main, mergad via #158 (head `41611ef2e068d80d13e887527a8ebfb7c422b3be`, mergecommit `1023d7765b31241a038389c81efddf7bac2e8b82`), 12 000 byte |
| Textkontroll | md5 `72cab35a756ba64a3749b518eccd375e`, samma som `md5sum` på filen i repot; kontrollerad i databasen tillsammans med längden före `execute`, och `md5(statements[1])` i `supabase_migrations.schema_migrations` är samma värde |
| Väg | `147_steg2_drift.sql` v2 (sha256 `bd56d918342dd10c0eff307e906ddc225465262d006d6d51e956ae76ebe9278e`) kördes en gång i SQL Editor av Tobias efter hans uttryckliga ja. Ett `DO`-block: migrationen, självtestet (avbryter vid fel) och historikraden i samma transaktion. |

Claudes Supabase-anslutning kunde inte skicka 147: anropet avbröts efter 60 s utan att nå Postgres, som med 143 (147:s synkfunktion innehåller en `delete from`-rad). Kontroll direkt efteråt: ingen tabell, inga funktioner och ingen historikrad. Claude lämnade därför över filer.

### Textfel i första torrkörningsfilen (inget kördes)

Den första filen bäddade in migrationstexten ordagrant. I SQL Editor gav den `TEXTFEL_147`: på vägen dit hade varje radbrytning blivit CRLF (md5 över texten med `\n` ersatt av `\r\n` är exakt det värde som rapporterades). Kontrollen stoppade körningen före `execute`, som avsett.

Version 2 bär migrationen base64-kodad (`convert_from(decode(…, 'base64'), 'UTF8')`); Postgres hoppar över radbrytningar i base64, så LF/CRLF påverkar inte innehållet. Migrationstexten är oförändrad, byte för byte. Prövat lokalt mot en kopia av drift: LF- och CRLF-varianten gav båda `TORRKORNING_147_KLAR arbetslage_fel=0 av 2`, en ändrad byte gav `TEXTFEL_147`, och drift-filen (CRLF, i en tillbakarullad transaktion) gav självtest 2/2 och historikrad med md5 `72cab35a…`.

### Före drift

Torrkörning v2 i SQL Editor (Tobias): `TORRKORNING_147_KLAR arbetslage_fel=0 av 2`, allt tillbakarullat.

### Efter drift (Claude, läsfrågor mot drift)

| Kontroll | Resultat |
|---|---|
| Historik | en rad `147_arbetslage`, version `20261022135623`, en sats, `md5(statements[1])` = `72cab35a756ba64a3749b518eccd375e` |
| Självtest | `zeus_selftest_arbetslage` 2/2 |
| Tabell | `zeus_arbetslage` finns, RLS på, en policy (`zeus_arbetslage_agare`, select, authenticated, `is_admin()`), 0 rader |
| Funktioner | `zeus_arbetslage_guard()` (invoker), `zeus_arbetslage_synk(text,jsonb)` (definer), `zeus_selftest_arbetslage()` (invoker) |
| Triggrar | `zeus_arbetslage_guard`, `zeus_arbetslage_trunc` |
| Rättigheter | synken: service_role ja, authenticated nej; anon får inte läsa tabellen |

### Databasgranskaren (säkerhet), jämfört med kvittot för 143

Oförändrad: `rls_enabled_no_policy` 5, `authenticated_security_definer_function_executable` 78. `zeus_arbetslage` har en policy, och synkfunktionen är bara körbar för service_role, så 147 ger inget nytt fynd.

### Inte gjort

**Synken är inte aktiverad.** Ingen workflow kör `scripts/arbetslage_synk.py` i denna PR, och tabellen är tom. C2 R2 (#160): skriptet hämtade bara de 50 senast ändrade PR:erna. Det hämtar nu alla öppna PR:er sida för sida och stängda tills sjudygnsgränsen passerats; blir bilden större än 200 rader, eller fler än 20 sidor per lista, skrivs ingenting. Proven ligger i `tests/test_arbetslage_synk.py` (klassen `Paginering`).

Tabellen fylls först när synkjobbet för arbetsläget (`scripts/arbetslage_synk.py`, schemalagt workflow) är på plats; workflowen är Codex scope och beställd i #143. Ingen budget, inget mandat, ingen flagga och ingen produktstart har ändrats.
