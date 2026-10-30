# Migration 180 i drift (2026-10-30)

**Migration:** `180_fordelaren.sql`. Den lägger till fördelaren enligt designen i #337:
- förslag (`zeus_fordelning_forslag`)
- boardens beslut (`zeus_fordelning_beslut`)
- begäran om mer pengar (`zeus_budgetbegaran`)
- utfall (`zeus_fordelning_utfall`)
- tre inställningar (`fordelning.lage`, `fordelning.skugga_till`, `fordelning.begaran_max_sek`)

`zeus_boardos_tal('boardos.manadstak_sek')` ger nu boardens tak plus månadens beviljade belopp. Spärrarna läser det effektiva taket utan att skrivas om.

**Källa:** main `5b14a9a` (#338). CI var grön på alla obligatoriska kontroller, och migrationsjobbet körde alla självtester.

**Fil:** sha256 `26aee83ad757ad182dc191bf0a33e0c52fcc94eae38fe6b03e123f51ce81f7b2`, md5 `67c7780b1b0cfedc2644dbd5a12c4012`.

**Ja:** Tobias sa 2026-10-30 "ja merga #338 och kör 180 i drift" och sedan "kör" för själva installationen.

## Torrkörning (cirka 16:20 UTC)

Claude körde hela filen inom en transaktion som avbröts:
- `zeus_selftest_fordelning()` gav 10/10. Läget var skugga, och det effektiva taket var 1 000 kr.
- Efter avbrottet fanns varken tabellerna eller inställningarna, och taket var oförändrat 1 000 kr.

## Drift

- version: `20261030163007`
- namn: `fordelaren_180`
- installerad med `apply_migration`, med den mergade filen som den är

## Kontroll efteråt

- **Självtest i drift:** `zeus_selftest_fordelning()` gav 10/10. Provets ändringar rullades tillbaka.
- **Lagrad SQL-text:** 1 sats med md5 `67c7780b1b0cfedc2644dbd5a12c4012`, samma värde som filen. Den lagrade SQL:en och filen är alltså identiska.
- **Läge och tak:**
  - `zeus_fordelning_lage()` = `skugga`.
  - `fordelning.skugga_till` = `2026-11-27`. Skuggperioden på 28 dagar börjar i dag.
  - `boardos.manadstak_sek` = 1 000, och det effektiva taket är 1 000 kr, eftersom inget har beviljats.
  - Tabellerna är tomma.
- **Säkerhetsrapport (advisors):**
  - Kategorin "security definer-funktion som `authenticated` kan köra" gick från 90 till 93. De tre nya är avsiktliga:
    - `zeus_fordelning_lage()` returnerar bara läget;
    - `zeus_budget_besluta` och `zeus_budget_sank` kontrollerar `zeus_is_owner_or_sql()`.
  - Övriga kategorier är oförändrade: 12, 2 och 1. Inga nya tabeller saknar policy.
- **Prestanda:** två nya INFO-fynd om främmande nycklar utan index (`zeus_budgetbegaran.forslag_id` och `zeus_fordelning_utfall.project_id`). Tabellerna får några rader per månad, så inget index behövs nu.

## Inte ändrat

- Det gemensamma taket `budget.manadstak_totalt_sek` (146) och spärrarna i 044 och 051.
- Inga pengar flyttas av förslagen. Skarpt läge byggs i ett senare steg och kräver Tobias beslut efter skuggperioden.
