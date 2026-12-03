-- Återställning av 400 (G0-kedjan: innehållsprovet, kvittots ärende, kapplöpningen, tekniska fel i planeringen och
-- stoppvaktens ärenden). Ger 376:s bedömning och 356:s planering och zeus_plan_formatfel_356 ordagrant och tar bort
-- 400:s funktioner, triggrar och pg_cron-jobb. Kvitton, deras webbläsarprov (med 400:s fakta och krav) och ärenden
-- bevaras: ett kvitto med 400:s fakta bedöms efter återställningen som i 376 (minst ett pris). Går att köra två gånger.
do $ater400$
declare
  fore text;
  b_gammal constant text := $g$    if k.webblasarprov is null or (k.webblasarprov ->> 'gick') is distinct from 'true'
       or coalesce((k.webblasarprov ->> 'priser')::int, 0) < 1 then$g$;
  b_ny constant text := $n$    if k.webblasarprov is null or (k.webblasarprov ->> 'gick') is distinct from 'true'
       or not coalesce((zeus_leveranskvitto_innehall_400(k.webblasarprov) ->> 'ok')::boolean, false) then  -- 400$n$;
  p_gammal constant text := $g$   where p.status = 'aktiv' and m.budget_bygge_sek > 0$g$;
  p_ny constant text := $n$   where p.status = 'aktiv' and m.budget_bygge_sek > 0
     -- 400: ett nytt projekt utan förståelserad, byggplan och projektbygge väntar på att baslinjen beställs.
     and not (p.created_at > now() - interval '1 hour'
              and not exists (select 1 from zeus_projekt_forstaelse f where f.project_id = p.id)
              and not exists (select 1 from zeus_byggplaner b0 where b0.project_id = p.id)
              and not exists (select 1 from zeus_projektbyggen pb where pb.project_id = p.id))$n$;
begin
  -- Kontroll: varje källa är 400:s eller redan den gamla; annars ändras ingenting.
  if md5(pg_get_functiondef('public.zeus_projekt_leveranskvitto_bedom(uuid)'::regprocedure))
       not in ('ac95395d5ebd60121e4cf078e0b174e0', '350b477923b97dd789dc1d9e5b7b7f9b')
     or md5(pg_get_functiondef('public.zeus_byggplan_planera()'::regprocedure))
       not in ('2c54584a06859209526e56fe1aa4f5ed', '506446cf6c4489d2fe4da3da5fd7a9e5')
     or md5(pg_get_functiondef('public.zeus_plan_formatfel_356(uuid)'::regprocedure))
       not in ('b58d65364e8d19f65960bb5f80698e3f', '0597fd89dfcf76e04550b84a147108d2') then
    raise exception '400 återställning: oväntad källa; ingenting ändrat';
  end if;

  fore := pg_get_functiondef('public.zeus_projekt_leveranskvitto_bedom(uuid)'::regprocedure);
  if strpos(fore, b_ny) > 0 then
    execute replace(fore, b_ny, b_gammal);
  end if;
  fore := pg_get_functiondef('public.zeus_byggplan_planera()'::regprocedure);
  if strpos(fore, p_ny) > 0 then
    execute replace(fore, p_ny, p_gammal);
  end if;
  execute $def$CREATE OR REPLACE FUNCTION public.zeus_plan_formatfel_356(p_task uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p_task is not null
     and exists (select 1 from agent_events e where e.task_id = p_task and e.event_type = 'byggplan_forslag_nekat')
     and exists (select 1 from zeus_vaxel_log l where l.task_id = p_task and l.status = 'klar')
     and not exists (select 1 from agent_events e where e.task_id = p_task and e.event_type = 'repo_lasning_vantar')
$function$$def$;

  if md5(pg_get_functiondef('public.zeus_projekt_leveranskvitto_bedom(uuid)'::regprocedure)) <> '350b477923b97dd789dc1d9e5b7b7f9b'
     or md5(pg_get_functiondef('public.zeus_byggplan_planera()'::regprocedure)) <> '506446cf6c4489d2fe4da3da5fd7a9e5'
     or md5(pg_get_functiondef('public.zeus_plan_formatfel_356(uuid)'::regprocedure)) <> '0597fd89dfcf76e04550b84a147108d2' then
    raise exception '400 återställning: källorna blev inte de gamla';
  end if;

  if to_regclass('cron.job') is not null then
    if exists (select 1 from cron.job where jobname = 'zeus-leveranskvitto-400') then
      perform cron.unschedule('zeus-leveranskvitto-400');
    end if;
  end if;
end $ater400$;

drop trigger if exists zeus_arende_projekt_400 on public.zeus_arende;
drop function if exists public.zeus_selftest_g0_kedja_400();
drop function if exists public.zeus_arende_projekt_400();
drop function if exists public.zeus_plan_tekniskt_fel_400(uuid);
drop function if exists public.zeus_leveranskvitto_svep_400();
drop function if exists public.zeus_projekt_leveranskvitto_arende_400(uuid);
drop function if exists public.zeus_leveranskvitto_arende_intern_400(uuid);
drop function if exists public.zeus_projekt_innehallsprov_moln_400(uuid,text,jsonb);
drop function if exists public.zeus_projekt_provkrav_moln_400(uuid);
drop function if exists public.zeus_leveranskvitto_innehall_400(jsonb);
drop function if exists public.zeus_projekt_provkrav_400(uuid);
drop function if exists public.zeus_provkrav_texter_400(uuid);
drop function if exists public.zeus_provkrav_styrtext_400(text);
