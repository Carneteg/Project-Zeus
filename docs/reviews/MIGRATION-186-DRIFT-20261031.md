# Migration 186 i drift (2026-10-31)

**Migration:** `186_eget_repo_per_projekt.sql`. Den ger varje projekt med godkänd byggplan ett eget privat repo i en egen GitHub-organisation (steg 1b). Organisationen ligger i inställningen `projekt.github_org`, som är tom tills organisationen och appen "Zeus byggare" finns. Därför skapas inga repon ännu.

**Källa:** main `e53022e` (#372, squash av head `4ecf934`). CI var grön på alla kontroller för `4ecf934`.

**Fil:** md5 `6f71b40dffa956c8da4159d1a56998c5`.

**Ja från Tobias 2026-10-31:**
- "ja 372" i chatten (merge);
- "ja 186" i chatten (drift). Frågan i beslutskön är `2bad3de6`.

## Torrkörning (cirka 17:54 UTC)

Claude körde hela filen och tre självtester i ett DO-block som avslutades med `raise`. Ingenting sparades.

| Självtest | Resultat |
|---|---|
| `zeus_selftest_eget_repo` | 10/10 |
| `zeus_selftest_projekt_infrastruktur` (139, med ändrade kö-funktioner) | 7/7 |
| `zeus_selftest_byggorder` (185, med ändrad `zeus_byggplan_godkann`) | 16/16 |

## Drift

- version: `20261031175512`
- namn: `eget_repo_per_projekt_186`
- installerad med `apply_migration`, med den mergade filen som den är

## Kontroll efteråt

- **Självtester i drift:** samma tre gav 10/10, 7/7 och 16/16.
- **Lagrad SQL-text:** 1 sats på 23 853 tecken med md5 `6f71b40dffa956c8da4159d1a56998c5`. Det är samma värde som filen ger, så den lagrade SQL:en och filen är identiska.
- **Inställningen `projekt.github_org`:** tom. Ingen byggplats har skapats eller ändrats, och `zeus_projekt_infra` har fortfarande 1 rad (det äldre canaryprojektet).
- **Rättigheter:**
  - `anon` och `public` får inte köra någon av de nya eller ändrade funktionerna;
  - `authenticated` får bara köra `zeus_byggplan_godkann`, som nekar allt utom ägaren, precis som i 185;
  - kö-funktionerna kräver fortfarande service_role.
- **Säkerhetsrapport (advisors):** 12/2/98/1, oförändrat från baslinjen efter 185.

## Inte ändrat
- Det äldre flödet för `Carneteg/zeus-produkter` (081/139).
- Publiceringsreglerna.
- Befintliga projekt och uppdrag.
