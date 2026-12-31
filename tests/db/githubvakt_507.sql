-- 507 på den driftlika basen: felet återskapas, rättas, mutationer fälls och återställningen är exakt.
\set ON_ERROR_STOP on
begin;
create function pg_temp.larm(p_alder interval) returns boolean language plpgsql as $$
declare v boolean;
begin
  begin
    -- Bara i den kastbara provbasen: äldre hjärtslag får inte skymma provets.
    update agent_events set event_type = 'gammal_puls_507' where event_type = 'action_puls_476';
    if p_alder is not null then
      insert into agent_events(event_type, data, created_at) values ('action_puls_476', '{}', now() - p_alder);
    end if;
    v := (zeus_morgonrapport_476() ->> 'action_larm')::boolean;
    raise exception using errcode = 'Z0508';
  exception when sqlstate 'Z0508' then return v;
  end;
end $$;
do $$ begin
  if pg_temp.larm('10 hours') is not true then raise exception '507: felet gick inte att återskapa'; end if;
end $$;
\ir ../../supabase/migrations/507_githubvakt_tolv_timmar.sql
do $$
declare k text := pg_get_functiondef('public.zeus_morgonrapport_476()'::regprocedure); m text;
begin
  if (select count(*) filter (where ok) from zeus_selftest_githubvakt_507()) <> 4 then raise exception '507: självtest'; end if;
  if pg_temp.larm('10 hours') is not false then raise exception '507: falskt larm efter tio timmar'; end if;
  if pg_temp.larm('11 hours 59 minutes') is not false then raise exception '507: larm före gränsen'; end if;
  if pg_temp.larm('12 hours') is not true then raise exception '507: tyst vid gränsen'; end if;
  if pg_temp.larm('3 days') is not true then raise exception '507: tyst när vakten står still'; end if;
  if pg_temp.larm(null) is not true then raise exception '507: tyst utan hjärtslag'; end if;
  foreach m in array array[replace(k, '12 hours', '2 hours'), replace(k, '''2 hours''', '''12 hours''')] loop
    if m = k then raise exception '507: mutationen ändrade ingenting'; end if;
    execute m;
    if not exists (select from zeus_selftest_githubvakt_507() where not ok) then raise exception '507: mutant överlevde'; end if;
    execute k;
  end loop;
end $$;
\ir ../../supabase/rollback/507_githubvakt_tolv_timmar.sql
do $$ begin
  if md5(pg_get_functiondef('public.zeus_morgonrapport_476()'::regprocedure)) <> 'd96b60d55f01ae5d87a4e06bbaed576a'
     or to_regprocedure('public.zeus_selftest_githubvakt_507()') is not null
     or pg_temp.larm('10 hours') is not true then
    raise exception '507: återställningen är inte exakt';
  end if;
end $$;
\ir ../../supabase/rollback/507_githubvakt_tolv_timmar.sql
rollback;
\echo '507 OK: felet återskapat, självtest 4/4, gränsen 12 timmar, 2 mutationer, exakt återställning'
