-- 511: larmen "GitHub-vakten har stannat" och "Timsvepet har stannat" når aldrig ägarens mejl.
-- Felet: zeus_morgonvakt_476 lägger dem som typen vakt. zeus_notis_476 ringer bara för typen akut, och
-- zeus_agarlarm_476 lämnar bara ut akut och om_svarar_inte. Larmen når därför aldrig ägaren.
-- Mejlet skulle dessutom bara säga "Zeus – akut" och ett antal, inte vad som har stannat.
--
-- 511 gör två saker, med källkontroll mot driften före och efter. Morgonvakten lägger de två larmen som akut, och
-- zeus_agarlarm_476 lämnar även ut larmens rubriker (orsaker); Edge-funktionen agarlarm släpper bara igenom kända
-- rubriker. 476:s befintliga väg och tak gäller: högst två akutmejl per dygn, och larm samma morgon samlas i ett.
-- Mejl går först när ägaren har slagit på larmvägen (zeus.agarlarm_aktiv); fram till dess ringer ingenting. Gamla
-- rader av typen vakt rörs inte och mejlas inte. Inga tabeller, triggrar, jobb eller rättigheter ändras.
-- Återställning i en transaktion: supabase/rollback/511_stillestand_larmar.sql. Prov: zeus_selftest_stillestand_511
-- (5 delar) och tests/db/stillestand_511.sql.

do $byt511$
declare
  k text;
  l text;
begin
  if to_regprocedure('public.zeus_morgonvakt_476()') is null
     or to_regprocedure('public.zeus_selftest_githubvakt_507()') is null then
    raise exception '511 kräver 476 och 507';
  end if;
  if to_regprocedure('public.zeus_selftest_stillestand_511()') is not null then
    raise exception '511: redan installerad';
  end if;
  k := pg_get_functiondef('public.zeus_morgonvakt_476()'::regprocedure);
  if md5(k) <> 'f50770062426020eeff5831cad38651d' then
    raise exception '511: oväntad version av zeus_morgonvakt_476';
  end if;
  l := pg_get_functiondef('public.zeus_agarlarm_476(text,uuid)'::regprocedure);
  if md5(l) <> '9b556e69e20be4ca1bd78c2c479dbbac' then
    raise exception '511: oväntad version av zeus_agarlarm_476';
  end if;
  k := replace(k, $a511$gen_random_uuid(),'vakt',$a511$, $b511$gen_random_uuid(),'akut',$b511$);
  execute k;
  if md5(pg_get_functiondef('public.zeus_morgonvakt_476()'::regprocedure)) <> 'f5c2b5785cbf5d284f2c4a4d7cf11bab' then
    raise exception '511: fick inte den förväntade versionen av zeus_morgonvakt_476';
  end if;
  l := replace(l, $c511$  return jsonb_build_object('id',nyckel,'antal',antal);$c511$, $d511$  return jsonb_build_object('id',nyckel,'antal',antal,'orsaker',
    (select coalesce(jsonb_agg(distinct text),'[]'::jsonb) from zeus_agarnotis where bunt_476=nyckel));$d511$);
  execute l;
  if md5(pg_get_functiondef('public.zeus_agarlarm_476(text,uuid)'::regprocedure)) <> 'cf743217f4d8b2a3a3e40f318b3735a5' then
    raise exception '511: fick inte den förväntade versionen av zeus_agarlarm_476';
  end if;
end $byt511$;

create function public.zeus_selftest_stillestand_511()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $prov511$
declare
  k text := pg_get_functiondef('public.zeus_morgonvakt_476()'::regprocedure);
  fore int; efter int;
begin
  return query select '1. GitHub-vaktens larm är akut',
    k like '%zeus_notis_476(gen_random_uuid(),''akut'',''GitHub-vakten har stannat'')%', 'ok';
  return query select '2. Timsvepets larm är akut',
    k like '%zeus_notis_476(gen_random_uuid(),''akut'',''Timsvepet har stannat'')%', 'ok';
  -- Med färska hjärtslag läggs inget larm. Raderna rullas tillbaka och ingenting rings.
  begin
    perform set_config('zeus.agarlarm_aktiv', 'nej', true);
    insert into agent_events(event_type, data) values ('action_puls_476', '{}'), ('vakt_476', '{}');
    select count(*) into fore from zeus_agarnotis where typ in ('akut', 'vakt');
    perform zeus_morgonvakt_476();
    select count(*) into efter from zeus_agarnotis where typ in ('akut', 'vakt');
    raise exception using errcode = 'Z0511';
  exception when sqlstate 'Z0511' then null;
  end;
  return query select '3. Friska vakter ger inget larm', efter = fore, coalesce((efter - fore)::text, 'inget svar');
  return query select '4. Ingen API-roll kör morgonvakten',
    not has_function_privilege('service_role', 'public.zeus_morgonvakt_476()', 'execute')
      and not has_function_privilege('anon', 'public.zeus_morgonvakt_476()', 'execute')
      and not has_function_privilege('authenticated', 'public.zeus_morgonvakt_476()', 'execute')
      and not has_function_privilege('service_role', 'public.zeus_selftest_stillestand_511()', 'execute'), 'ok';
  return query select '5. Larmet lämnar ut rubrikerna, bara till tjänsterollen',
    pg_get_functiondef('public.zeus_agarlarm_476(text,uuid)'::regprocedure) like '%''orsaker''%where bunt_476=nyckel%'
      and has_function_privilege('service_role', 'public.zeus_agarlarm_476(text,uuid)', 'execute')
      and not has_function_privilege('anon', 'public.zeus_agarlarm_476(text,uuid)', 'execute')
      and not has_function_privilege('authenticated', 'public.zeus_agarlarm_476(text,uuid)', 'execute'), 'ok';
end $prov511$;
revoke all on function public.zeus_selftest_stillestand_511() from public, anon, authenticated, service_role;
