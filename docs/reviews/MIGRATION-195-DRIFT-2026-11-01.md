# Migration 195 i drift (2026-11-01)

**Migration:** `195_styrning_fasgrind.sql` (Kommandobryggan v3 skiva 4, Styrningens fasgrind).
- Nya tabeller: `zeus_initiativ`, `zeus_milstolpar`, `zeus_fasgrind` och `zeus_steg_begaran`. RLS är på, och bara ägaren läser.
- `zeus_fasgrind` får sex standardkrav (steg 1–5 och "inga utlösta kill-kriterier").
- Nya vyer med `security_invoker`: `zeus_milstolpar_status`, `zeus_fasgrind_status` och `zeus_cell_styrning`.
- Nya RPC:er:
  - Bara ägaren: `zeus_initiativ_skapa`, `zeus_milstolpe_skapa`, `zeus_fasgrind_krav_lagg_till`, `zeus_steg_begar` och `zeus_steg_verkstall`.
  - Ägaren och agenter: `zeus_milstolpe_markera`, `zeus_efterfragebevis_lagg_till` och `zeus_fasgrind_krav_uppfyll`.
- Steget är `board_projects.phase` (Idé 0 … Skala 5). Ingen ny kolumn. Inga befintliga data, värden eller rättigheter ändras.

**Källa:** main `8d0a870` (#404). CI var grön på alla fem kontrollerna.

**Fil:** md5 `2a0a83db62570fdafb2ff69df52da984`.

**Ja från Tobias 2026-11-01, i chatten:** "ja 404", sedan "ja 195" och "kör 195 nu". Beslutsköns rad 02ca062d.

## Torrkörning

Claude körde tabellerna, standardkraven och vyerna mot produktionen med `execute_sql`. Anropet avslutades med `raise`, så ingenting sparades.

Resultat:
- 6 standardkrav skapades.
- Grindvyn gav rader för den enda aktiva cellen, som står på steg 0.
- Alla beroenden finns i drift: `zeus_projekt_status`, `zeus_byggplaner`, `zeus_byggorder`, `zeus_projekt_mal`, `zeus_boardos_tal`, `zeus_request_role` och `board_phase_log`.
- `zeus_agarbeslut` godtar typen `ovrigt`, prioriteten `normal`, statusen `inaktuell` och avsändaren `fasgrind`.

Hela filen inklusive självtestet kördes lokalt i Postgres 16 med Supabase-stubbar. Både `tests/db/selftest.sh` och CI var gröna.

## Drift

- version: `20261101192946`
- namn: `styrning_fasgrind`
- installerad med `apply_migration`, med den mergade filen som den är

## Kontroll efteråt

- **Självtest i drift:** `zeus_selftest_fasgrind` gav 4/4. Allt rullades tillbaka.
  - ägaren skapar initiativ, milstolpar, bevis och krav; någon annan och agenter nekas
  - begäran nekas utan bevis och skapar ett beslut med bevis; steget höjs inte före ja eller efter nej, men höjs ett steg efter ja
  - utlösta kill-kriterier syns och stänger grinden; ett ja med röd grind höjer inget
  - rättigheterna stämmer
- **Lagrad SQL-text:** md5 `a1b645ceb1ff6e0ca4349eb1299ab074`. Det är filen utan sista radbrytningen, som `apply_migration` tar bort. Innehållet är identiskt.
- **Säkerhetsrapport (advisors):** 12/0/108/1.
  - Den enda ökningen är 8 rader under `authenticated_security_definer_function_executable`, en för var och en av de nya RPC:erna.
  - Den ökningen är väntad. Funktionerna anropas av ägaren eller en agent från Kommandobryggan, och var och en kontrollerar själv vem som anropar.
  - INFO och övriga WARN är oförändrade.
  - **Ny baslinje: 12/0/108/1.**

## Inte ändrat
- Befintliga data, rättigheter, inställningar och övriga vyer och funktioner.
- Ägaren kan fortfarande ändra `board_projects.phase` direkt, som sedan 025. Grinden styr flödet i Styrning, inte kolumnen.
