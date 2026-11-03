# Migration 211 i drift (2026-11-03)

Tobias svarade 2026-11-03 på frågan i sessionen: "Installerad, kör 211". ZEUS_BYGGARE är alltså installerad på Carneteg/Project-Zeus. Tidigare hade han sagt "Ja merge 448", och PR #448 mergades som `bb6b798`.

## Vad 211 gör
- **Självbygget (steg 2):** Zeus bygger små ändringar i sin egen kod som en PR, och ägaren mergar alltid själv via beslutskön (`merge_pr`). Designen finns i `docs/plan/SJALVBYGGE.md`.
- **Ny kolumn och ny cell:** kolumnen `zeus_projekt_infra.sjalv` och Zeus egen cell `board_projects` "Zeus". Cellen har slug `project-zeus` och status **pausad**, och en infrarad med `sjalv` och status `klar`.
- **Inställningar:** `sjalvbygge.pa` är **av**. `sjalvbygge.budget_sek` är 500 kr.
- **Projektvägen är oförändrad:** `zeus_projekt_repo_giltigt` nekar fortfarande Zeus repo.
- **Fyra funktioner är kopierade i sin helhet, var och en med ett tillägg:**
  - `zeus_projekt_bygg_budget` (133)
  - `zeus_byggplan_foresla` (185)
  - `zeus_moln_nasta_bygge` (210)
  - `zeus_moln_workflow` (188)
- **Nytt:**
  - tabellen `zeus_sjalvbygge_pr`;
  - funktionerna `zeus_sjalv_granskad` och `zeus_sjalv_mergad` (bara `service_role`);
  - triggrarna `zeus_byggorder_sjalv_guard` och `zeus_sjalv_svar`;
  - självtestet `zeus_selftest_sjalvbygge`.
- Inga befintliga rader ändrades.

## Driftflödet
1. **Filen:** `supabase/migrations/211_sjalvbygge.sql` från origin/main (`bb6b798`) har md5 `23f61cd60b237c8610b1993b37b5ab41`. Utan sista radbrytningen är md5 `ed634073cdc6a761af7a98bed0aaf08f`.
2. **Kontroll före körningen:** Ingen cell `project-zeus` fanns. Ingen infrarad pekade på Carneteg/Project-Zeus, och inga `sjalvbygge.*`-inställningar fanns.
3. **Torrkörning:** filtexten kördes i ett DO-block med md5-kontroll först. Resultatet blev `TORRKORNING_OK sjalvbygge 7/7; styrkontroller 9/9`, och allt rullades tillbaka.
4. **Körningen:** `apply_migration` med namnet `211_sjalvbygge` och exakt samma text lyckades. Version **20261103150404**.
5. **Lagrad md5:** `md5(array_to_string(statements,';'))` = `ed634073cdc6a761af7a98bed0aaf08f`, alltså samma som filen utan sista radbrytningen.
6. **Självtester i drift:**
   - `zeus_selftest_sjalvbygge` 7/7
   - `zeus_selftest_styrkontroller` 9/9
   - `zeus_selftest_tidslinje` 6/6
7. **Läge efter körningen:** cellen är `pausad`, infraraden är `klar` och `sjalvbygge.pa` är `false`.
8. **Advisors (säkerhet):** 13/0/131/1 (INFO/ERROR/DEF-WARN/övriga WARN). Det är oförändrat mot baslinjen, eftersom de nya funktionerna inte kan köras av `authenticated`.

## Kvar (vart och ett med ägarens ja)
1. Ägaren aktiverar Zeus cell och godkänner en byggplan för piloten med 3–5 små delar.
2. Ägaren slår på `sjalvbygge.pa`.
3. Varje PR från självbygget granskas av Claude, och ägaren mergar i beslutskön.

GitHubs schemalagda körningar i repot har stått still sedan 11:22 UTC, och `zeus-agarbeslut.yml` är en av dem. Den behövs för att verkställa ägarens ja till merge. Det följs upp innan piloten startar.
