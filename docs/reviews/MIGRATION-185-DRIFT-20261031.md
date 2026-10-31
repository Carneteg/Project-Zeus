# Migration 185 i drift (2026-10-31)

**Migration:** `185_byggplan_byggorder.sql`. Den gör att Zeus styr bygget med byggplan och byggorder:
- tabellerna `zeus_byggplaner` och `zeus_byggorder`;
- funktionerna för förslag, ägarens godkännande, ordrarnas gång och läget för Kommandobryggan.

Inga uppdrag skapas och ingen körning startar förrän steg 2 (186) finns.

**Källa:** main `d060eaa` (#370, squash av head `6f58ba3`). CI var grön på alla kontroller för `6f58ba3`.

**Fil:** md5 `4603185ae24fd09071d0cd41f2673eb1`.

**Ja från Tobias 2026-10-31:**
- ja i beslutskön till mergen av #370 (`f509a4bd`), mergad av workflowet;
- "klart, svarade ja i beslutskön" i chatten om driften. Svaret syntes inte i kön (`9e9882af` stod på `vantar`), så Claude räknade chattsvaret som ja.

## Torrkörning (cirka 17:06 UTC)

Claude körde hela filen och självtestet i ett DO-block som avslutades med `raise`. Ingenting sparades. Självtestet gav 16/16 i produktionsdatabasen.

## Drift

- version: `20261031170717`
- namn: `byggplan_byggorder_185`
- installerad med `apply_migration`, med den mergade filen som den är

## Kontroll efteråt

- **Självtest i drift:** `zeus_selftest_byggorder()` gav 16/16. Provet rullar tillbaka sina egna rader.
- **Lagrad SQL-text:** 1 sats på 31 492 tecken med md5 `4603185ae24fd09071d0cd41f2673eb1`. Det är samma värde som filen ger, så den lagrade SQL:en och filen är identiska.
- **Rader:** 0 i `zeus_byggplaner` och 0 i `zeus_byggorder`. Ingenting har skapats.
- **Rättigheter:** `anon` och `public` får inte köra någon av de nya funktionerna. `authenticated` får bara köra `zeus_byggplan_godkann`, `zeus_byggplan_avsla` och `zeus_byggplan_lage`, och alla tre nekar allt utom ägaren (`is_admin`). Förslag och ordrarnas gång kräver service_role.
- **Säkerhetsrapport (advisors):**
  - `rls_enabled_no_policy`: 12, oförändrat;
  - `function_search_path_mutable`: 2, oförändrat;
  - `auth_leaked_password_protection`: 1, oförändrat;
  - `authenticated_security_definer_function_executable`: 95 → 98. Ökningen är de tre ägarfunktionerna ovan. Det är avsiktligt och samma mönster som övriga ägar-RPC:er, eftersom Kommandobryggan anropar dem som inloggad ägare.

  Den nya baslinjen är 12/2/98/1.

## Inte ändrat

- Befintliga projekt, mandat och uppdrag.
- `zeus_projekt_uppdrag` och publiceringsreglerna (081 och 085).
