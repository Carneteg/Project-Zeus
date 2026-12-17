-- Kör efter 470:s återställning.
do $$ begin
  if to_regclass('public.zeus_panel_kort_470') is not null then
    raise exception 'Återställ 470 först';
  end if;
end $$;
delete from public.zeus_rad_skills where panel_version_469=1;
alter table public.zeus_rad_skills drop column panel_version_469, drop column panel_kallsha_469;
drop function public.zeus_panel_bedom_469(jsonb);
drop function public.zeus_panel_objekt_469();
