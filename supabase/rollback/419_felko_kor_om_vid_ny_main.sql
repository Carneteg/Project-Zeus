-- Återställ 419: 419:s fem funktioner tas bort. Ingen befintlig funktion ändrades av 419, så inget annat återställs.
-- Ett uppdrag som 419 redan har startat igen står kvar som det är (det körs eller har kört som efter ett "Kör igen").
-- Bevaras som historik: händelserna felko_omkorning_419, felko_omkorning_nekad_419 och felko_kor_igen med via
-- felko_repo_419. Molnets steg (cloud/felko_repo.py) hittar då inte zeus_felko_repo_kandidater_419 och avslutar utan
-- fel. Kan köras igen.
drop function if exists public.zeus_selftest_felko_omkorning_419();
drop function if exists public.zeus_felko_repo_signal_419(uuid, text, timestamptz);
drop function if exists public.zeus_felko_repo_kandidater_419();
drop function if exists public.zeus_felko_omkorning_hinder_419(uuid);
drop function if exists public.zeus_felko_nattfonster_419(timestamptz);
