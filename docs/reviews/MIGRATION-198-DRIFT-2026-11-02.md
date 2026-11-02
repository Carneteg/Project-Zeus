# Migration 198 i drift (2026-11-02)

**Migration:** `198_instruktioner_till_claude.sql`. Det ägaren skriver under "Säg till Claude" på ett kort i vyn Zeus just nu sparas och når Claude.
- Ny tabell `zeus_claude_instruktioner`: kort, rubrik, text, projekt, status (`ny`, `pagar`, `klar`, `avbojd`) och Claudes svar. RLS är påslaget och bara ägaren läser (`is_admin()`). Ingen API-roll skriver direkt.
- `zeus_claude_instruktion_skapa`: bara ägaren. Idempotent med `request_id`, högst 50 öppna instruktioner.
- `zeus_claude_instruktion_svara`: bara Claude (servernyckel eller SQL), aldrig ägarens webbläsare.
- Databasen utför inget själv. En instruktion är information till Claude, och Claudes stående regler gäller: drift, merge och kostnad kräver ett ja.

**Källa:** main `52a6bf8` (#411), med grön CI.

**Fil:** md5 `c374dd252058f40c569fc4cfc8210bf2`.

**Ja från Tobias 2026-11-02, i chatten:** "ja för 411, ja för 198 och ja ändra del 2". Beslutsköns rad: ca5acd2c.

## Torrkörning

Claude körde tabellen och policyn mot produktionen med `execute_sql` och lade in en provrad. Anropet avslutades med `raise`, så ingenting sparades (`TORRKORNING_OK rader=1`).

## Drift

- version: `20261102071034`
- namn: `instruktioner_till_claude`
- installerad med `apply_migration`, med den mergade filen som den är

## Kontroll efteråt

- **Självtest i drift:** `zeus_selftest_claude_instruktioner` gav 3/3. Allt rullades tillbaka.
- **Lagrad SQL-text:** md5 `ff5a13d3dc80ade2ee48d28430d3f05c`. Det är filen utan sista radbrytningen, och innehållet är identiskt.
- **Säkerhetsrapport (advisors):** 13/0/111/1.
  - Den enda ökningen är 1 WARN under `authenticated_security_definer_function_executable`, för `zeus_claude_instruktion_skapa`.
  - Ökningen är avsiktlig. Ägarens sida anropar funktionen, och den nekar alla utom ägaren (`is_admin()`).
  - `zeus_claude_instruktion_svara` och självtestet är inte körbara för `authenticated`.
  - **Ny baslinje: 13/0/111/1.**

## I samma PR

- `KARTA.migration` i `sites-admin/v3/src/js/56-karta.js` är nu `'198'`, som test-v3-karta kräver.
- Kortet Claude säger nu att Claude läser och svarar på "Säg till Claude".

## Inte ändrat
- Befintliga data, rättigheter och övriga funktioner.
