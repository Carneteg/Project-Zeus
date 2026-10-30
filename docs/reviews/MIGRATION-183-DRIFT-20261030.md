# Migration 183 i drift (2026-10-30)

**Migration:** `183_agarbeslut.sql`. Beslutskön: `zeus_agarbeslut` med `zeus_agarbeslut_skapa` (bara exekveraren/SQL), `zeus_agarbeslut_svara` (bara ägaren, en gång), `zeus_agarbeslut_verkstall` (bara efter ett ja) och `zeus_agarbeslut_dispatch` (startar workflowet `zeus-agarbeslut` när ägaren svarar ja på en merge). Se `docs/BESLUTSKO.md`.

**Källa:** main `a594535` (#351). CI var grön på alla obligatoriska kontroller, och migrationsjobbet körde alla självtester.

**Fil:** sha256 `f015226cceb02450b66a1e29ed23dee962c9dac4b47d64492e3e4380e079ae87`, md5 `e4d331ee7ab3ca1d736dbb6f4bec6680`.

**Ja:** Tobias sa 2026-10-30 "ja merga 351 och kör 183".

## Torrkörning

Claude skapade tabellen, index, policyn och funktionerna inom en transaktion som avbröts, ställde en provfråga som exekveraren och svarade ja som ägaren (med anropet till GitHub avstängt). Efter avbrottet fanns ingen tabell.

## Drift

- version: `20261030195848`
- namn: `agarbeslut_183`
- installerad med `apply_migration`, med den mergade filen som den är

## Kontroll efteråt

- **Självtest i drift:** `zeus_selftest_agarbeslut()` 3/3. Provets ändringar rullades tillbaka.
- **Lagrad SQL-text:** 1 sats med md5 `e4d331ee7ab3ca1d736dbb6f4bec6680`, samma värde som filen.
- **Förutsättningar för direktstart:** Vault-token `zeus_github_dispatch` och pg_net finns (samma som molnstarten 172).
- **Säkerhetsrapport (advisors):** "security definer-funktion som `authenticated` kan köra" gick från 94 till 95. Den nya är `zeus_agarbeslut_svara`, avsiktligt: den kräver `is_admin()`. Övriga kategorier oförändrade: 12, 2 och 1.

## Första frågan

Den här kvitto-PR:en är den första frågan i kön (typ `merge_pr`). Tobias svarar i Kommandobryggan; workflowet mergar efter grön CI och skriver resultatet på frågan.
