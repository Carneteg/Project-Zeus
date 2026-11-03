# Migration 214 i drift (2026-11-03)

Tobias skrev i chatten 2026-11-03: "ja merga 454 och kör 214". PR #454 mergades som `7b5d3c0`. Den versionen innehåller Tobias granskning: en gräns för hur många gånger reserven startar om, en logg och en fråga i beslutskön när något går fel.

## Vad 214 gör
- **`zeus_workflow_dispatch(workflow, orsak, ref)`** startar bara `zeus-agarbeslut.yml` och `zeus-aterstall.yml`.
  - Den använder samma Vault-token, pg_net och brytare (`zeus.moln_dispatch_av`) som 172/183.
  - Varje start loggas i `zeus_start_logg` med pg_nets anrops-id. GitHubs svar fylls i i efterhand.
- **Triggern `zeus_kod_aterstallning_starta`** startar återställningen direkt när en ny begäran kommer in.
- **Reserven `zeus_start_reserv`** körs av pg_cron (`zeus-start-reserv`, `*/10 * * * *`).
  - Den startar verkställaren för ett ja på en merge som har väntat mellan 5 minuter och 24 timmar.
  - Den startar återställningen för en begäran som har väntat mer än 2 minuter, eller som har fastnat som `pagar` i mer än 30 minuter.
  - Den gör högst 3 reservstarter per fråga eller begäran. Därefter lägger den en fråga i beslutskön (`fragat_av` start_reserv).
  - Den lägger också en fråga i beslutskön om GitHub svarar med något annat än 2xx eller om nyckeln saknas.
  - När kön är tom startas inget. GitHubs schema finns kvar som reserv.
- Inga befintliga funktioner har ändrats.

## Driftflödet
1. **Filen:** origin/main `7b5d3c0`. md5 är `638f622f…` med sista radbrytningen och `0527c14a21fc4741bab93d9a5a01aad3` utan den.
2. **Torrkörning:** md5 kontrollerades först, sedan kördes filtexten och självtestet. Resultat: `TORRKORNING_OK start_utan_schema 5/5`. Allt rullades tillbaka.
3. **Körning:** `apply_migration` med namnet `214_start_utan_schema` lyckades. Version **20261103162604**.
4. **md5 i `supabase_migrations`:** `0527c14a…`, identisk med filen utan sista radbrytningen.
5. **Självtester i drift:**
   - `zeus_selftest_start_utan_schema` 5/5
   - `zeus_selftest_agarbeslut` 3/3
   - `zeus_selftest_styrkontroller` 9/9
6. **pg_cron:** jobbet `zeus-start-reserv` med schemat `*/10 * * * *` finns. `zeus_start_logg` är tom från start.
7. **Advisors:** 13/0/131/1, oförändrat. De nya funktionerna kan inte köras av `authenticated`.
