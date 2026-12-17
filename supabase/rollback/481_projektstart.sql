drop trigger zeus_e_start_481 on public.agent_tasks;
drop trigger a001_start_481 on public.zeus_byggorder;
drop trigger start_481 on public.board_projects;
drop function public.zeus_selftest_projektstart_481(),public.zeus_projektstart_grind_481();
drop view public.zeus_projektstarthinder_481,public.zeus_projektstart_481;
drop table public.zeus_redan_i_drift_481;
-- Arkivera verkliga ägarbeslut utan API-rättigheter.
do $$
begin
  if exists(select from public.zeus_kartbeslut_481) then
    revoke all (karta_id) on public.zeus_kartbeslut_481 from authenticated;
    revoke all on public.zeus_kartbeslut_481 from authenticated;
    alter table public.zeus_kartbeslut_481 rename to zeus_kartbeslut_481_arkiv;
  else
    drop table public.zeus_kartbeslut_481;
  end if;
end $$;
