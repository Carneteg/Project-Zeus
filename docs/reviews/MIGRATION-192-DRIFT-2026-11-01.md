# Migration 192 i drift (2026-11-01)

**Migration:** `192_beslutsko_cellekonomi.sql`. Det här är backenden för Kommandobryggan v3 skiva 1:
- `zeus_agarbeslut` får tre nya kolumner: `project_id`, `forfaller_at` och `prioritet`.
- Triggern `zeus_agarbeslut_projekt_fran_plan` ger en fråga om en byggplan planens projekt.
- `zeus_agarbeslut_markera` kan bara anropas av agenter.
- `zeus_pilot_kostnader()` hämtar pilotkostnader.
- Fyra nya vyer, alla med `security_invoker`: `zeus_beslutsko`, `zeus_kostnadsposter`, `zeus_cell_ekonomi` och `zeus_handelselogg`.

Inga värden ändras och inga data tas bort.

**Källa:** main `660a876` (#389). CI var grön på alla kontroller.

**Fil:** md5 `a5305ec7b541f068690f5e19475710f0`.

**Ja från Tobias 2026-11-01, i chatten:**
- "ja 192" gällde driften.
- "ja 389" gällde merge.

## Torrkörning (cirka 16:16 UTC)

Claude körde hela filen med `execute` i ett DO-block. Därefter kördes `zeus_selftest_beslutsko_ekonomi()` mot driftens data, och blocket avslutades med `raise`. Ingenting sparades.

Resultatet blev 5/5:
- markera, nivå och logg;
- planens projekt;
- kostnadsposterna mot `zeus_manad_kostnad`, totalt och per arbetsyta;
- cellerna mot totalen och taket;
- rättigheter.

## Drift

- version: `20261101161708`
- namn: `192_beslutsko_cellekonomi`
- installerad med `apply_migration`, med den mergade filen som den är

## Kontroll efteråt

- **Självtest i drift:**
  - `zeus_selftest_beslutsko_ekonomi` gav 5/5.
  - `zeus_selftest_vyrattigheter` gav 2/2.
- **Lagrad SQL-text:** md5 `a5305ec7b541f068690f5e19475710f0`, samma som filen.
- **Säkerhetsrapport (advisors):** 12/0/**100**/1, mot 12/0/99/1 efter 191.
  - Den nya varningen är `authenticated_security_definer_function_executable` för `zeus_pilot_kostnader()`, och den är avsiktlig.
  - Funktionen ger bara fyra kostnadsfält och svarar bara ägaren (`is_admin()`) eller Zeus. Annars får den inloggade ingenting.
  - Den finns för att `zeus_kostnadsposter` ska kunna räkna pilotkostnaderna utan att ägarens webbläsare får läsa `zeus_v5_piloter`.
  - Det är samma mönster som de 99 läsfunktionerna som redan finns.
  - Ny baslinje är 12/0/100/1.
- **Läget i drift efter installationen:**

  | Rad | Förbrukat i november | GitHub | Budget |
  |---|---|---|---|
  | Hela Zeus | 131,30 kr | 3,60 kr | taket 2 500 kr |
  | Polymorphic | 115,67 kr | 2,64 kr | saknas (se nedan) |
  | Zeus | 15,63 kr | 0,96 kr | 1 500 kr |
  | Utan projekt | 0 kr | – | – |

  Beslutskön visar 1 väntande fråga, "Byggorder stoppad".

## Att följa upp i skiva 1 (UI)

- **Polymorphics budget saknas i `zeus_cell_ekonomi`.**
  - Orsak: projektet har ingen rad i `zeus_projekt_forlopp`, eftersom budgeten där kommer ur idéns mandat.
  - Projektets godkända byggplan har 230 kr.
  - Förslag: låt vyn använda den godkända byggplanens `total_sek` när mandatets budget saknas. Det kräver en ny migration och därmed ett eget ja.
- **Frågan "Byggorder stoppad" (`23271151`) står under Zeus i stället för projektet.**
  - Den skapades före 192 utan `byggplan_id`.
  - `zeus_agarbeslut_markera` kan flytta den till Polymorphic. Det görs inte utan Tobias ja.
  - Tobias har rekommenderats att svara nej, eftersom del 1 är godkänd.

## Inte ändrat
- Värden i inställningarna (taket och trappan), övriga funktioner och befintliga data.
- Det enda undantaget är `project_id`, som fylls i för frågor om en byggplan. I drift gällde det 3 frågor, de besvarade frågorna om byggplanerna för Polymorphic.
