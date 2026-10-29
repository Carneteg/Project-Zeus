# Migration 174 i drift (2026-10-29)

**Migration:** `174_moln_kor_igen.sql`. Den gör att ett uppdrag som ägaren kör igen från felkön kan begäras i molnet igen.

**Källa:** main `a30e6e3`, som är squash av #305. Codex godkände den granskade headen `adbf197` utan blockerande fynd, och CI var grön på samma head. Där körde alla migrationer och självtestet `zeus_selftest_moln_kor_igen` 4/4 i Postgres 16.

**Fil:** sha256 `8c4e850d5d0caa55dc0ba26559deeede91486f3b89767c78da423fa3ffa9cdad`.

**Ja:** Tobias valde "Ja, PR och drift av 174" 2026-10-28.

## Varför

Tobias körde om fem Råd-uppdrag ur felkön 2026-10-28 15:48 UTC: `e9f37ad9`, `e919ba29`, `634a9c72`, `206d9ea2` och `c24b263d`. De blev `pending`, men molnet begärde dem aldrig.

Två regler krockade:
- `zeus_felko_atgard(..., 'kor_igen')` (042) nollställer `forsok` till 0.
- `zeus_moln_nasta_uppdrag` (172) hoppade över varje uppdrag som redan hade en molnkörning på samma `forsok` med en orsak som inte går att försöka om. Här var orsaken `runtime_fel`.

I drift gav `zeus_moln_nasta_uppdrag()` därför `null`, och ingen molnkörning begärdes efter 14:17 UTC.

## Provkörning (2026-10-29, cirka 07:20 UTC)

Provkörningen gjordes med `execute_sql` i produktionen. Den innehöll filen ordagrant, med självtestets skydd från `adbf197`, följd av ett `do`-block. Blocket körde självtestet, läste urvalet och avbröt sedan med `raise`, så att allt rullades tillbaka.

**Resultat:**
- självtestet gav 4/4;
- `zeus_moln_nasta_uppdrag()` gav `e9f37ad9`;
- `zeus_moln_hinder()` gav inget hinder.

**Kontroll efteråt:** definitionen i drift var oförändrad, indexet och självtestfunktionerna fanns inte, `exekverare.molnet` var `true` och det fanns 0 testrader.

Provkörningen visade att självtestet behövde stänga av utskick (`zeus.moln_dispatch_av`) och `exekverare.molnet` i sin egen transaktion, som 172:s självtest gör. Annars beställer triggern `zeus_moln_uppdrag_vantar` en molnkörning för självtestets uppdrag. Rättningen ligger i `adbf197`, före Codex granskning.

## Drift

Migrationen installerades med `apply_migration` och samma text som filen i main:

- version: `20261029075841`
- namn: `174_moln_kor_igen`

## Kontroll efteråt (2026-10-29, cirka 07:59 UTC)

- **Lagrad SQL-text:** sha256 `8c4e850d…cdad`, alltså exakt filens.
- **Självtest i drift:** `select * from zeus_selftest_moln_kor_igen()` gav 4/4 ok:
  - ett nytt uppdrag väljs;
  - en misslyckad molnkörning på samma försök spärrar utan Kör igen;
  - efter ägarens Kör igen väljs uppdraget igen;
  - en ny misslyckad körning efter Kör igen spärrar igen.
- **Inga rester:** 0 testrader, och `exekverare.molnet` är `true`.
- **Säkerhetsrapport (security advisors):** inga nya fynd. Siffrorna är desamma som efter 173:
  - `rls_enabled_no_policy` 12;
  - `function_search_path_mutable` 2, nämligen 172:s `zeus_moln_timeout_min` och `zeus_moln_omforsokbar`;
  - `authenticated_security_definer_function_executable` 90;
  - `auth_leaked_password_protection` 1.

  174:s funktioner har `set search_path = public`, och rättigheterna är återkallade från `public`, `anon`, `authenticated` och `service_role`.
- **Edge-funktioner:** 174 ändrar ingen edge-funktion.

## Första körningen

Svepet begärde `e9f37ad9` (The board, Kravbrev) 07:59:00 UTC, en minut efter installationen. Körningen startade 07:59:40 med GitHub-körning `40838930137`. De övriga fyra uppdragen står som `pending` och begärs en åt gången.

## Inte ändrat

Molnets inställningar, exekverare och kod ändrades inte. Inga data skrevs utöver migrationen.
