-- Återställ 433: förslaget före planen, Zeus godkännande av en plan som följer förslaget, vakten mot 408:s plan-ja och
-- notisen när en uppgift är klar och svepet (funktion och cron-jobb) tas bort. 431:s tabeller, förslag, frågor, notiser och spärr står kvar. Planer som Zeus
-- godkände, svaren och händelserna står kvar som historik. Kan köras igen. Ingen egen transaktion: kör filen med -1
-- (eller i driftflödets transaktion).
do $cron433$
begin
  if to_regclass('cron.job') is not null then
    if exists (select 1 from cron.job where jobname = 'zeus-produktforslag-svep-433') then
      perform cron.unschedule('zeus-produktforslag-svep-433');
    end if;
  end if;
end $cron433$;
drop trigger if exists a433_produktforslag_fore_plan on public.agent_tasks;
drop trigger if exists zeus_produktforslag_ur_uppdrag_433 on public.agent_tasks;
drop trigger if exists zeus_produktforslag_godkant_433 on public.zeus_produktforslag;
drop trigger if exists zeus_agarbeslut_a433_vakt on public.zeus_agarbeslut;
drop trigger if exists zeus_agarbeslut_agarkort_plan_z433 on public.zeus_agarbeslut;
drop trigger if exists zeus_byggorder_notis_433 on public.zeus_byggorder;
drop trigger if exists zeus_byggplan_notis_433 on public.zeus_byggplaner;
drop function if exists public.zeus_selftest_produktforslag_433();
drop function if exists public.zeus_uppgift_klar_notis_433();
drop function if exists public.zeus_produktforslag_svep_433();
drop function if exists public.zeus_agarnotis_uppgift_klar_433(uuid, text, uuid);
drop function if exists public.zeus_produktforslag_godkant_433();
drop function if exists public.zeus_agarbeslut_vakt_433();
drop function if exists public.zeus_produktforslag_plankort_433();
drop function if exists public.zeus_produktforslag_plan_prova_433(uuid, text);
drop function if exists public.zeus_produktforslag_plan_svara_433(uuid, text);
drop function if exists public.zeus_produktforslag_plan_jamfor_433(uuid);
drop function if exists public.zeus_produktforslag_plan_folj_433(jsonb, jsonb, numeric, numeric);
drop function if exists public.zeus_produktforslag_ur_uppdrag_433();
drop function if exists public.zeus_produktforslag_fore_plan_433();
drop function if exists public.zeus_produktforslag_planmal_433(uuid);
drop function if exists public.zeus_produktforslag_planram_433(uuid);
drop function if exists public.zeus_produktforslag_bestall_433(uuid, text);
drop function if exists public.zeus_produktforslag_underlag_433(uuid);
drop function if exists public.zeus_produktforslag_rollpaket_433();
drop function if exists public.zeus_produktforslag_uppdrag_433(uuid);
drop function if exists public.zeus_produktforslag_galler_433(uuid);
drop function if exists public.zeus_produktforslag_i_sjalvtest_433(text);
alter table if exists public.zeus_produktforslag drop constraint if exists zeus_produktforslag_kostnad_tak_433;
