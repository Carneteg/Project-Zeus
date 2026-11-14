# Strukna migrationer

Filerna här installeras aldrig. `tests/db/selftest.sh` och kontraktstesterna läser bara `supabase/migrations/NNN_*.sql`.

- **129_vaxel_cache_tokens.sql:** installerades aldrig, och det den gör finns redan i drift eller är ersatt. Kolumnerna `cache_las_tokens` och `cache_skriv_tokens` lades till i drift 2026-10-26 som Supabase-migration 20261026051246 (`repair_vaxel_cache_columns_129`); samma satser (utan driftens kommentarsrad) ligger nu i `../129_repair_vaxel_cache_columns.sql`; filen är inte idempotent och ska inte köras igen. `zeus_vaxel_update_guard` från 129 (rad 20–48) är ersatt av 146, 163 och 164, som alla låser de två kolumnerna. Vyn `zeus_vaxel_cache` och `zeus_selftest_vaxel_cache` används inte av någon kod. Att köra filen i dag skulle stoppa på `add column` (kolumnerna finns) och, om den kördes vidare, skriva tillbaka en äldre uppdateringsgrind över 164:s.
- **160_zeus_dialog_tva_forsok.sql:** dialogändringen finns redan i drift under 159; 160 skulle bara ha gett den en egen post.
- **161_kimi_swarm_v1.sql:** Kimi Swarm v1 byggde på Kain, som migration 169 pensionerade 2026-10-27.

- **131_uppdrag_projektformaga.sql:** krävde förmågan `projekt` hos workern för projektuppdrag. Workern i drift (`zeus-cloud`) rapporterar inte förmågan men klarar projektuppdragen; 131 skulle stoppa allt projektarbete.
- **222_byggorder_budget_hoj.sql:** ägarens budgethöjning efter en modellbudget-fråga. Ersatt av 229 (ägaren och Zeus höjer) och 252 (inga småtak).

Tobias beslutade 2026-10-31: "stryk 160 och 161". Avstämningen av 162–170 står i `docs/reviews/MIGRATION-162-170-AVSTAMNING-20261031.md`.

Tobias sa 2026-11-05: "okey, städa migrationerna". 129 ströks då; 039, 126, 128, 130, 131 och 132 stod kvar under `ej_i_drift` eftersom de inte var ersatta (131 ströks sedan 2026-11-14, se nedan).

Tobias sa 2026-11-14: "Stryk båda" (131 och 222).
