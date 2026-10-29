# Migration 173 i drift (2026-10-28)

**Migration:** `173_moln_rad_filer.sql`. Den gör så att molnet kan spara Rådets filer under `docs/rad/` i `zeus_cloud_files`.

**Källa:** main `ee74828`, som är squash av #302. Codex godkände den granskade headen `af62c60`, och CI var grön. Där körde migrationen och självtestet `zeus_selftest_moln_rad_filer` 3/3 i Postgres 16.

**Fil:** sha256 `926d93ca41154cdeb7689c56fa369f072ec0b01ba0c13671da63c7acabf008ef`.

**Ja:** Tobias svarade 2026-10-28: "302 och 173 är ok".

## Varför

`cloud_runtime.py` sparar sedan 3604b72 (2026-10-26) filer under `docs/cloud/` och `docs/rad/`. Sökvägsregeln `zeus_cloud_files_path_check` från 047 godtog däremot inte `docs/rad/`.

Efter aktiveringen av molnet gav därför varje körning där Rådet skrev en analys `cloud_checkpoint_failed`. Postgres-loggen visar `violates check constraint "zeus_cloud_files_path_check"` 13:46:01, 13:51:13 och 13:55:09 UTC.

## Provkörning

Provkörningen gjordes med `execute_sql` i produktionen och rullades tillbaka. Den bestod av:

1. `begin`
2. filen ordagrant
3. `select … from zeus_selftest_moln_rad_filer()`
4. `rollback`

**Resultat:** 3/3 ok.

## Drift

Migrationen installerades med `apply_migration` och samma text som filen:

- version: `20261028141935`
- namn: `173_moln_rad_filer`

## Kontroll efteråt (2026-10-28, cirka 14:20 UTC)

- **Lagrad SQL-text:** 1 sats och inga CR-tecken. Texten plus filens avslutande nyrad ger sha256 `926d93ca…08ef`, alltså exakt filens.
- **Självtest i drift:** `select * from zeus_selftest_moln_rad_filer()` gav 3/3 ok:
  - Rådets analys i `docs/rad/` sparas;
  - sökvägar utanför de godkända mapparna, dolda filer, hemlighetsnamn och fel filtyp nekas;
  - de tidigare godkända mapparna sparas som förut.
- **Inga rester:** `zeus_cloud_files` har 0 rader, och självtestet rullar tillbaka sina egna rader.
- **Säkerhetsrapport (security advisors):** inga nya fynd. Siffrorna är desamma som efter 172:
  - `rls_enabled_no_policy` 12;
  - `function_search_path_mutable` 2, nämligen 172:s `zeus_moln_timeout_min` och `zeus_moln_omforsokbar`;
  - `authenticated_security_definer_function_executable` 90;
  - `auth_leaked_password_protection` 1.
- **Edge-funktioner:** 173 ändrar ingen edge-funktion.

## Inte ändrat

Varken molnets inställningar, exekverare eller kod ändrades. `exekverare.molnet` är `true` sedan 13:43 UTC enligt kvitto 172. Molnet var tillfälligt avslaget 14:07:05–14:10:49 UTC för förkontrollen på #301, enligt Tobias val "A".
