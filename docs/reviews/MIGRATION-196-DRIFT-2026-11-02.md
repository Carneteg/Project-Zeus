# Migration 196 i drift (2026-11-02)

**Migration:** `196_arbetsrum_tradar.sql` (Kommandobryggan v3 skiva 5, cellens Arbetsrum).
- Nya tabeller: `zeus_tradar` och `zeus_meddelanden`. RLS är på, och bara ägaren läser. Meddelandets `project_id` följer tråden genom en sammansatt främmande nyckel.
- Nya vyer med `security_invoker`: `zeus_trad_meddelanden`, `zeus_trad_korningar` (kostnad per körning ur `agent_tasks`, `zeus_vaxel_log` och `zeus_moln_korningar`) och `zeus_trad_status`.
- Nya RPC:er:
  - Bara ägaren: `zeus_trad_skapa` och `zeus_trad_skicka` (Beställ går genom 143:s `zeus_projekt_lagg_till`, Planera skapar 189:s planeringsuppdrag för cellen, Fråga och Felsök sparar en fråga).
  - Bara agenter: `zeus_trad_svara` (Zeus-dialogens svar i tråden).
- Ingen ny kö, ingen ny kolumn i `zeus_agarbeslut` och inga befintliga data ändras.

**Källa:** main `123cd68` (#407). CI var grön.

**Fil:** md5 `65989d84d1ee17394f80d95a734122f3`.

**Ja från Tobias 2026-11-02, i chatten:** "ja 196 och ja zeus-dialog", sedan "kör 196 först". Beslutsköns rader d2d5ac52 (migrationen) och 43bcbed8 (zeus-dialog).

## Torrkörning

Claude körde tabellerna, index, RLS och de tre vyerna mot produktionen med `execute_sql`. Anropet avslutades med `raise`, så ingenting sparades. Vyerna gick att läsa (`zeus_trad_status` gav 0 rader), och efteråt fanns varken tabellerna eller vyerna kvar.

Alla beroenden finns i drift: `zeus_projekt_krav_senaste`, `zeus_byggplan_kvar`, `zeus_byggplan_planeringsmal`, `zeus_installning`, `zeus_projekt_lagg_till`, `zeus_projekt_tillagg_handelse`, `zeus_projekt_tillagg_handelser`, `zeus_milstolpar` och de kolumner som vyerna läser.

## Drift

- version: `20261102061522`
- namn: `arbetsrum_tradar`
- installerad med `apply_migration`, med den mergade filen som den är

## Kontroll efteråt

- **Självtest i drift:** `zeus_selftest_arbetsrum` gav 4/4. Allt rullades tillbaka.
  - ägaren öppnar tråd och frågar; bara Zeus svarar, en gång per fråga; svarets kostnad syns; någon annan och agenter skriver inte som ägaren
  - Beställ ger ett tillägg (143) vars uppdrag och kostnad syns; Planera ger 189:s planeringsuppdrag; länkar och trådar stannar i sin cell
  - provet rullas tillbaka
  - rättigheterna stämmer
- **Lagrad SQL-text:** md5 `a9466c9b1c9692da9d21b3241ef349b7`. Det är filen utan sista radbrytningen, som `apply_migration` tar bort. Innehållet är identiskt.
- **Säkerhetsrapport (advisors):** 12/0/110/1.
  - Den enda ökningen är 2 rader under `authenticated_security_definer_function_executable`, för `zeus_trad_skapa` och `zeus_trad_skicka`.
  - Den ökningen är väntad. Båda anropas av ägaren från Kommandobryggan och kontrollerar själva vem som anropar. `zeus_trad_svara` är bara körbar för `service_role`.
  - INFO och övriga WARN är oförändrade.
  - **Ny baslinje: 12/0/110/1.**

## Zeus-dialog

Edge Function `zeus-dialog` driftsattes efter migrationen från main `123cd68` (`index.ts` och `core.ts`), som version 2 med `verify_jwt` på. Den driftsatta koden är identisk med main. Utan `project_id` och `trad_id` beter den sig som förut; med dem läser den cellens kontext och trådens historik och lägger in svaret med `zeus_trad_svara`.

## Inte ändrat
- Befintliga data, rättigheter, inställningar och övriga vyer och funktioner.
