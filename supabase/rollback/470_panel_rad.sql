-- Kör transaktionellt. Bevara revisionsspår och kostnader från verkliga rundor.
lock table public.zeus_rad in share row exclusive mode;
do $guard$
begin
  if public.zeus_installning('panel.pa') is distinct from 'false'::jsonb or
      exists(select from public.zeus_rad where panel_470) then
    raise exception '470: stäng panelen och bevara historiken, automatisk återställning kräver noll rundor';
  end if;
end $guard$;
do $adapter$
declare
  fn regprocedure := 'public.zeus_vaxel_reservera_324(jsonb,text,text,integer,uuid,boolean)'::regprocedure;
  src text; fore text;
begin
  select prosrc into strict src from pg_proc where oid=fn;
  if md5(src)<>'6578fc43cfbf13f1ba33eb7434bd202c' then raise exception '470: betaladaptern är ändrad'; end if;
  fore:=split_part(src,'exception when raise_exception then',1)||'end ';
  if md5(fore)<>'e518ab3eecaab6adecabdebc39fa4fff' then raise exception '470: fel återställning av 324'; end if;
  execute replace(pg_get_functiondef(fn),src,fore);
end $adapter$;
drop trigger panel_bokfor_470 on public.zeus_vaxel_log;
drop trigger panel_budget_470 on public.zeus_vaxel_log;
drop function public.zeus_panel_bokfor_470();
drop function public.zeus_panel_budget_470();
drop function public.zeus_panel_paus_470(uuid);
drop function public.zeus_panel_maxpris_470(text,int,int);
drop function public.zeus_panel_sok_470(uuid,int);
drop table public.zeus_panel_kostnad_470;
drop table public.zeus_panel_soktal_470;
drop function public.zeus_selftest_panel_470();
drop trigger panel_frys_470 on public.agent_tasks;
drop function public.zeus_panel_frys_470();
drop function public.zeus_panel_kort_470(uuid,text);
drop table public.zeus_panel_kort_470;
drop function public.zeus_panel_head_470(uuid,text);
do $restore$
declare r record;
begin
  for r in select * from public.zeus_panel_fore_470 where efter is not null loop
    if (select md5(pg_get_functiondef(oid)) from pg_proc where proname=r.nyckel
         and pronamespace='public'::regnamespace) is distinct from r.efter then
      raise exception '470: senare ändring av %',r.nyckel;
    end if;
    execute r.fore#>>'{}';
  end loop;
end $restore$;
alter table public.zeus_rad drop column panel_470, drop column panel_projekt_470,
  drop column panel_start_470, drop column panel_head_470, drop column panel_paus_470,
  drop column panel_utfall_470, drop column panel_rapport_470;
update public.zeus_rad_skills s set tillatna_arbetsytor=array(select jsonb_array_elements_text(f.fore))
  from public.zeus_panel_fore_470 f where f.nyckel=s.id;
update public.zeus_rad_skills set tillatna_arbetsytor=array['zeus'] where panel_version_469=1;
update public.zeus_installningar i set varde=f.fore->'varde',standard=f.fore->'standard',
  max=(f.fore->>'max')::int,beskrivning=f.fore->>'beskrivning'
  from public.zeus_panel_fore_470 f where f.nyckel=i.nyckel and i.nyckel='rad.max_skills';
delete from public.zeus_installningar where nyckel in ('panel.pa','panel.tak_kr_per_runda');
drop table public.zeus_panel_fore_470;
