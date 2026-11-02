# Migration 201 i drift (2026-11-02)

**Migration:** `201_budget_per_modell.sql`. Zeus känner budgeten per AI-modell.
- **Prognos per modell.** `zeus_modell_prognos_sek` räknar fram vad en körning väntas kosta. Underlaget är tokenåtgången i växelns logg, som standardvärde om det finns färre än 3 körningar. Prognosen räknar 70 % av indata till cachepris och lägger på 25 % marginal.
- **Månadstak per modell.** Taket lagras i `zeus_modell_budget`. Ägaren sätter det med `zeus_modell_budget_satt`, och förbrukningen räknas per kalendermånad i Stockholmstid.
- **Modellvalet.** `zeus_byggorder_valj_auto` väljer bara modeller vars prognos ryms i orderns återstående budget och i modellens månadstak. Ryms ingen modell får ägaren en fråga i beslutskön med prognosen per modell (`fragat_av` 'modellbudget'), högst en gång per order och dag.
- **Vyn `zeus_modell_budget_status`.** Kommandobryggan visar den under Växeln, med formuläret för månadstaket.

**Källa:** main `dba6d78` (#417), med grön CI.

**Fil:** md5 `af46c110dae26961eafc521f5c2dbf06`.

**Ja från Tobias 2026-11-02, i chatten:** "ja 416, ja 417 och ja 201", och efter Supabase-instruktionerna "kör 201".

## Torrkörning

Claude körde hela filtexten och sedan de tre självtesterna i en transaktion som avslutades med `raise`, så ingenting sparades.
- `zeus_selftest_modellbudget` gav 5/5.
- `zeus_selftest_modellval_anropbar` (190) gav 8/8.
- `zeus_selftest_modellval_uppgift` (199/200) gav 6/6.

För en stor del var prognosen för Fable 5.1 108,90 kr. Opus 5.5 låg lägre och Sonnet 5.5 lägst, så ordningen följer priset.

Lokalt gav `tests/db/selftest.sh` exit 0. Mutationsprovet utan budgetkontrollen i modellvalet gav 3/5.

## Drift

- version: `20261102100449`
- namn: `budget_per_modell`
- installerad med `apply_migration`, med den mergade filen som den är

## Kontroll efteråt

- **Självtester i drift:** 5/5, 8/8 och 6/6. Allt rullades tillbaka.
- **Lagrad SQL-text:** md5 `af46c110dae26961eafc521f5c2dbf06`. Den är identisk med filen.
- **Säkerhetsrapport (advisors):** 13/0/112/1. Siffran 112 var 111 före migrationen; den nya raden är `zeus_modell_budget_satt`. Det är ägarens RPC för månadstaket och ska kunna anropas av `authenticated`. Funktionen kontrollerar `is_admin()` och är inte körbar för `anon` och `service_role`.
- **Ny baslinje:** 13/0/112/1.

## Efter driften

- Inga tak är satta. Ägaren sätter dem under Växeln → Budget per modell.
- Nästa byggorder väljer modell bland dem vars prognos ryms.

## I samma PR

- `STATUS.json` flyttar 201 till `i_drift`.
- `KARTA.migration` är nu `'201'`.
