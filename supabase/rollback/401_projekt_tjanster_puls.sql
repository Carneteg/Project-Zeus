-- Återställ 401: cron-jobbet, triggern på zeus_agarbeslut, tjänsteregistret och 401:s funktioner bort. 401 ersatte
-- ingen befintlig funktion, så inget återställs till en tidigare källa. Kan köras igen.
-- Ärenden (kalla projektpuls), ägarfrågor (bunt projektpuls:*), händelser och avstämningar som redan gjorts bevaras som
-- historik. OBS: tjänsteregistrets rader (vilka nycklar som är kopplade till vilka projekt) försvinner med tabellen;
-- hemligheterna själva ligger kvar i Vault och zeus_secrets. Miljövariabler som redan satts i projektens Vercel-projekt
-- tas inte bort (de tas bort i Vercel om det behövs).
do $cron401$
begin
  if to_regclass('cron.job') is not null then
    if exists (select 1 from cron.job where jobname = 'zeus-projektpuls') then
      perform cron.unschedule('zeus-projektpuls');
    end if;
  end if;
end $cron401$;

drop trigger if exists zeus_projektpuls_svar_401 on public.zeus_agarbeslut;
drop function if exists public.zeus_selftest_projektpuls_401();
drop function if exists public.zeus_projektpuls_svar_401();
drop function if exists public.zeus_projektpuls_401();
drop function if exists public.zeus_projekt_tjanst_auto_401(uuid);
drop function if exists public.zeus_projektpuls_oppna_401(jsonb);
drop function if exists public.zeus_projektpuls_livstecken_401(uuid, interval);
drop function if exists public.zeus_projektpuls_aktivt_401(uuid);
drop function if exists public.zeus_projektpuls_projekt_401(uuid, uuid, text);
drop function if exists public.zeus_avstamning_agare_401(uuid, numeric, boolean);
drop function if exists public.zeus_projekt_tjanst_resultat_401(uuid, uuid, bigint, jsonb);
drop function if exists public.zeus_projekt_tjanst_varde_401(uuid, uuid, bigint);
drop function if exists public.zeus_projekt_tjanst_nyckel_401(uuid, uuid, bigint);
drop function if exists public.zeus_projekt_tjanst_lease_401(uuid, uuid, bigint);
drop function if exists public.zeus_projekt_tjanst_ta_401(bigint);
drop function if exists public.zeus_projekt_tjanst_koppla_401(uuid, uuid);
drop function if exists public.zeus_projekt_tjanster_fraga_401(uuid);
drop function if exists public.zeus_projekt_tjanst_begar_401(uuid, text, text, text);
drop function if exists public.zeus_projekt_tjanst_krav_401(uuid);
drop function if exists public.zeus_projekt_tjanst_varden_401(jsonb);
drop function if exists public.zeus_projekt_tjanst_traff_401(text, text);
drop function if exists public.zeus_projekt_tjanst_slag_401(text);
drop function if exists public.zeus_projekt_tjanst_json_401(text);
drop function if exists public.zeus_projekt_tjanst_etikett_401(uuid, text, text);
drop function if exists public.zeus_projekt_tjanst_zeusnyckel_401(uuid);
drop function if exists public.zeus_projekt_tjanst_lagg_401(uuid, text, text, text, text);
drop table if exists public.zeus_projekt_tjanst;
drop function if exists public.zeus_projekt_tjanst_text_401(text);
drop function if exists public.zeus_projekt_tjanst_env_401(text, text);
drop function if exists public.zeus_projekt_tjanst_kostnad_401(text);
drop function if exists public.zeus_projekt_tjanst_guard_401();
