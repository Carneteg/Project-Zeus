-- Återställ 408: zeus_agarens_session får tillbaka 237:s källa (md5 8c0d04b64dd7f474d4349fc112beb4bd), de tre
-- triggrarna och 408:s funktioner tas bort. Kan köras igen.
-- Det som 408 redan har gjort bevaras som historik: kort som svarades med källan agarkort_408 (svar_av, låst av 317),
-- avsiktsfrågor som lades in som omklassificerade, målprofiler och godkända planer, och händelserna agarkort_408 i
-- agent_events. Inget av det blir en ägarfråga igen av återställningen; nya kort går till ägaren som före 408.
create or replace function public.zeus_agarens_session()
returns boolean language sql stable set search_path = public as $$
  select session_user::text = 'authenticator' and zeus_request_role() = 'authenticated' and public.is_admin()
$$;

drop trigger if exists zeus_projektanalys_agarkort_plan_408 on public.zeus_projektanalys;
drop trigger if exists zeus_projektanalys_agarkort_408 on public.zeus_projektanalys;
drop trigger if exists zeus_agarbeslut_agarkort_plan_408 on public.zeus_agarbeslut;
drop trigger if exists zeus_agarbeslut_s_agarkort_408 on public.zeus_agarbeslut;
drop function if exists public.zeus_selftest_agarkort_408();
drop function if exists public.zeus_agarkort_provplan_408(uuid, uuid, numeric);
drop function if exists public.zeus_agarkort_provprojekt_408(text, numeric, text);
drop function if exists public.zeus_agarkort_ram_408();
drop function if exists public.zeus_agarkort_ramar_408(text);
drop function if exists public.zeus_agarkort_efter_proceed_408();
drop function if exists public.zeus_agarkort_proceed_408();
drop function if exists public.zeus_agarkort_plan_408();
drop function if exists public.zeus_agarkort_avsikt_408();
drop function if exists public.zeus_agarkort_logg_408(uuid, uuid, text, text, text);
drop function if exists public.zeus_agarkort_svara_408(uuid, jsonb);
drop function if exists public.zeus_agarkort_baslinje_hinder_408(uuid);
drop function if exists public.zeus_agarkort_plan_hinder_408(uuid);
drop function if exists public.zeus_agarkort_i_sjalvtest_408(text);
drop function if exists public.zeus_agarkort_kalla_408(jsonb);
drop function if exists public.zeus_agarkort_ide_408(uuid);
