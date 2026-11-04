# Migration 217 i drift (2026-11-04)

Tobias skrev i chatten 2026-11-04 "ja merga 466 och 467, kör 217" och, efter att Supabase-frågan löpt ut, "fortsätt 217". #466 mergades som `59ef167`. Det här är den första migrationen som körts enligt regeln i #467 (`7dee1d7`), med markören `zeus.drift_ja`.

## Vad 217 gör
- **`zeus_ddl_vakt`** är en händelsetrigger på `ddl_command_end`. Den loggar varje schemaändring i `zeus_ddl_logg`, som bara ägaren kan läsa.
  - En ändring som inte går via driftflödet ger en fråga i beslutskön (`fragat_av ddl_vakt`).
  - Driftflödet betyder `application_name` `mgmt-api` och markören `zeus.drift_ja`.
- **Mergevakten:**
  - Tabellen `zeus_merge_rapport` och funktionen `zeus_merge_rapportera`, som bara service_role får anropa.
  - `zeus_merge_vakt()` körs av pg_cron (`zeus-merge-vakt`, var tionde minut). En merge utan ett verkställt `merge_pr` ger en fråga, och det gör också en push till main utan PR.
- **Självtestet** `zeus_selftest_larm_217` har 8 punkter.
- Inga befintliga funktioner eller rader ändras.

## Driftflödet
1. **Filen:** origin/main `59ef167`, 26 583 byte, md5 `74e94d7e032909ed237d4fa5ae4a8c16` med sista radbrytningen.
2. **Körtexten** är markörraden `select set_config('zeus.drift_ja', '217 Tobias ja i chatten 2026-11-04', true);` plus filen utan sista radbrytningen. md5 är `1e94a47c34f83447f428aab9d7be95a1`.
3. **Första torrkörningen** (03:2x UTC) fick inget svar på Supabase-frågan, eftersom texten innehåller `drop`. Inget kördes.
4. **Andra torrkörningen:** md5 kontrollerades, körtexten kördes och självtesterna kördes. Resultat: `TORRKORNING_OK` med larm_217 8/8 och inga fel i agarbeslut, styrkontroller eller mjuk_varning. Händelsetriggern gick att skapa i drift. Allt rullades tillbaka.
5. **Körning:** `apply_migration` med namnet `217_larm_utanfor_flodet` lyckades. Version **20261104055728**.
6. **md5 i `supabase_migrations`:** `1e94a47c…` i en sats, identisk med körtexten.
7. **Självtester i drift:**
   - `zeus_selftest_larm_217` 8/8
   - agarbeslut, styrkontroller och mjuk_varning utan fel
8. **Efter körningen:**
   - händelsetriggern `zeus_ddl_vakt` är på (`O`);
   - cron-jobbet `zeus-merge-vakt` körs `*/10 * * * *`;
   - `zeus_ddl_logg` har 0 rader och det finns 0 väntande `ddl_vakt`-frågor. Migrationens egna ändringar loggades inte, eftersom triggern skapas sist.
9. **Advisors:** 13/0/131/1, oförändrat mot baslinjen.

## Kvar
- **Arbetsflödet `zeus-merge-vakt.yml`** rapporterar pushar till main från och med nu. Det behöver hemligheten `SUPABASE_SERVICE_ROLE_KEY` i miljön `zeus-cloud`, som redan finns för molnflödena.
- **216 står kvar under `ej_i_drift`** på main tills Codex kvitto #465 är klart. Den ändringen ligger i #465 och görs inte här.
- **Larmet är en snubbeltråd och inte ett lås.** Den som känner till markören kan sätta den.
