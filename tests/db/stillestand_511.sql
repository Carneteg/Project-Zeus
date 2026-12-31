-- 511 på den driftlika basen: felet återskapas, rättas, taket hålls, mutationer fälls och återställningen är exakt.
\set ON_ERROR_STOP on
begin;
-- Bara i den kastbara provbasen: ringningen räknas i stället för att gå ut på nätet.
create temp table ringt_511(n int);
create or replace function public.zeus_ring_476() returns void language plpgsql security definer
  set search_path = public, pg_temp as $$ begin insert into ringt_511 values (1); end $$;
update agent_events set event_type = 'gammal_511' where event_type in ('action_puls_476', 'vakt_476');
select set_config('zeus.produktforslag_fn', '1', true);
update zeus_agarnotis set bunt_476 = id where typ = 'akut' and bunt_476 is null;
update zeus_agarnotis set larmdag_476 = larmdag_476 - 1000 where larmdag_476 is not null;
select set_config('zeus.produktforslag_fn', '', true);
savepoint fore;
do $$ begin
  perform zeus_morgonvakt_476();
  if (select count(*) from zeus_agarnotis where typ = 'vakt' and skapad_at = now()) <> 2
     or exists (select from ringt_511) or zeus_agarlarm_476('akut') is not null then
    raise exception '511: felet gick inte att återskapa';
  end if;
end $$;
rollback to fore;
\ir ../../supabase/migrations/511_stillestand_larmar.sql
do $$
declare k text := pg_get_functiondef('public.zeus_morgonvakt_476()'::regprocedure); m text; svar jsonb; i int;
begin
  if (select count(*) filter (where ok) from zeus_selftest_stillestand_511()) <> 5 then raise exception '511: självtest'; end if;
  if exists (select from ringt_511) then raise exception '511: självtestet ringde'; end if;
  foreach m in array array[
    replace(k, '''akut'',''GitHub-vakten', '''vakt'',''GitHub-vakten'),
    replace(k, '''akut'',''Timsvepet', '''vakt'',''Timsvepet'),
    replace(k, '(rapport->>''larm'')::boolean', 'true')] loop
    if m = k then raise exception '511: mutationen ändrade ingenting'; end if;
    execute m;
    if not exists (select from zeus_selftest_stillestand_511() where not ok) then raise exception '511: mutant överlevde'; end if;
    execute k;
  end loop;
  -- Båda larmen samma morgon blir ett mejl. Ett omförsök före kvittot får samma nyckel, så att Resend inte skickar två.
  perform zeus_morgonvakt_476();
  if (select count(*) from ringt_511) <> 2 then raise exception '511: larmen ringde inte'; end if;
  svar := zeus_agarlarm_476('akut');
  if (svar ->> 'antal')::int is distinct from 2 or zeus_agarlarm_476('akut') is distinct from svar then
    raise exception '511: larmen samlades inte: %', svar;
  end if;
  if svar -> 'orsaker' is distinct from '["GitHub-vakten har stannat", "Timsvepet har stannat"]'::jsonb then
    raise exception '511: larmet säger inte vad som har stannat: %', svar;
  end if;
  perform zeus_agarlarm_476('akut', (svar ->> 'id')::uuid);
  if zeus_agarlarm_476('akut') is not null then raise exception '511: samma larm mejlas igen'; end if;
  -- Taket är två mejl per dygn, gemensamt med övriga akutlarm.
  for i in 2..3 loop
    perform zeus_morgonvakt_476();
    svar := zeus_agarlarm_476('akut');
    if (svar is null) <> (i = 3) then raise exception '511: taket håller inte, mejl %', i; end if;
    if i = 2 and not svar ? 'orsaker' then raise exception '511: orsaker saknas'; end if;
    if svar is not null then perform zeus_agarlarm_476('akut', (svar ->> 'id')::uuid); end if;
  end loop;
end $$;
\ir ../../supabase/rollback/511_stillestand_larmar.sql
do $$ begin
  if md5(pg_get_functiondef('public.zeus_morgonvakt_476()'::regprocedure)) <> 'f50770062426020eeff5831cad38651d'
     or md5(pg_get_functiondef('public.zeus_agarlarm_476(text,uuid)'::regprocedure)) <> '9b556e69e20be4ca1bd78c2c479dbbac'
     or to_regprocedure('public.zeus_selftest_stillestand_511()') is not null then
    raise exception '511: återställningen är inte exakt';
  end if;
end $$;
\ir ../../supabase/rollback/511_stillestand_larmar.sql
rollback;
\echo '511 OK: felet återskapat, självtest 5/5, ett samlat mejl, rubrikerna med, tak två per dygn, 3 mutationer, exakt återställning'
