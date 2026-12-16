-- Anpassa endast fixturerna i tidigare prov. Krav och räknare är oförändrade.
do $$
declare src text;
begin
  src:=pg_get_functiondef('public.zeus_selftest_fordelning()'::regprocedure);
  if md5(src)<>'2a84d43139b3a689fec77974e0f6cebd' then raise exception '480: okänd källa zeus_selftest_fordelning'; end if;
  src:=replace(src,$a$zeus_prov_utkast_480(null, 'Boarden godkänner provet.', f1)$a$,$b$zeus_fordelning_besluta(f1, 'godkand', null, 'Boarden godkänner provet.')$b$);
  src:=replace(src,$a$zeus_prov_utkast_480($a$,$b$zeus_fordelning_spara_forslag('[]'::jsonb, $b$);
  if md5(src)<>'c67b98ebb649463c1ad9931f122b2497' then raise exception '480: fel byte zeus_selftest_fordelning'; end if;
  execute src;
  src:=pg_get_functiondef('public.zeus_selftest_grundstabilitet_472()'::regprocedure);
  if md5(src)<>'e002e883a94fd356d79e90cc1b8334df' then raise exception '480: okänd källa zeus_selftest_grundstabilitet_472'; end if;
  src:=replace(src,$a$    perform zeus_prov_event_480(b);
    update agent_tasks set status='completed',verifierad_bild=b where id=t;
    prov:=array_append(prov,(select count(*)=1 from zeus_fordelning_beslut$a$,$b$    update agent_tasks set status='completed',verifierad_bild=b where id=t;
    prov:=array_append(prov,(select count(*)=1 from zeus_fordelning_beslut$b$);
  src:=replace(src,$a$        perform zeus_prov_event_480(b);
        begin
          update agent_tasks set status='completed',verifierad_bild=b$a$,$b$        begin
          update agent_tasks set status='completed',verifierad_bild=b$b$);
  src:=replace(src,$a$where id=f and status='underkand' and avslag_480 is not null)
          and not$a$,$b$where id=f and status='utkast')
          and not$b$);
  if md5(src)<>'e6b177f2afd243447717591ad19e8230' then raise exception '480: fel byte zeus_selftest_grundstabilitet_472'; end if;
  execute src;
end $$;
drop trigger avslag_480 on public.agent_tasks;
drop trigger beslut_480 on public.zeus_fordelning_beslut;
drop trigger forslag_480 on public.zeus_fordelning_forslag;
drop index public.en_bekraftad_480;
drop function public.zeus_selftest_fordelning_grind_480(), public.zeus_prov_utkast_480(text,text,uuid,boolean),
  public.zeus_prov_event_480(uuid,text), public.zeus_avslag_480(), public.zeus_beslutsgrind_480(),
  public.zeus_forslagsgrind_480(), public.zeus_kvitto_480(uuid,uuid);

-- Bevara historiken om nya tillstånd har hunnit användas. Återbekräfta aldrig ett avslag.
alter table public.zeus_fordelning_forslag alter column status set default 'bekraftad';
do $$
begin
  if not exists(select from public.zeus_fordelning_forslag
    where status in ('underkand','ersatt') or (status='utkast' and bild_id is null)) then
    alter table public.zeus_fordelning_forslag
      drop constraint fordelning_status_480, drop column avslag_480,
      add constraint zeus_fordelning_forslag_check check
        (status in ('utkast','bekraftad') and (status='bekraftad' or bild_id is not null));
  else
    raise notice '480: behåller utökad status och avslag för historiken';
  end if;
end $$;

do $$
declare src text:=pg_get_functiondef('public.zeus_fordelning_utkast_472(uuid,text,jsonb)'::regprocedure);
begin
  if md5(src)<>'fda2574f00ea5ca086215b9280600416' then raise exception '480: okänd källa 472'; end if;
  src:=replace(src,'v_id := zeus_fordelning_spara_480(b.id,p_data','v_id := zeus_fordelning_spara_forslag(p_data');
  if md5(src)<>'5febda86ec93cbad8d0447bbff1da44e' then raise exception '480: fel byte 472'; end if;
  execute src;
end $$;
drop function public.zeus_fordelning_spara_480(uuid,jsonb,text,text);
