-- 507: larmet "GitHub-vakten har stannat" gick varje dag fast vakten levde.
-- Felet: zeus_morgonrapport_476 larmar när GitHub-vaktens senaste hjärtslag är minst två timmar gammalt. Schemat säger
-- två körningar i timmen, men GitHub kör det bara några gånger per dygn. Uppmätta luckor 18–24 december är upp till tio
-- timmar, så larmet var falskt varje morgon och varje schemalagd körning blev röd.
--
-- 507 gör en sak: gränsen för GitHub-vakten blir tolv timmar, med källkontroll mot driften före och efter. Gränsen för
-- Zeus eget timsvep (vakt_476, pg_cron) är kvar på två timmar. En vakt som verkligen står still larmar nästa morgon.
-- Inga rader, tabeller, triggrar, jobb eller rättigheter ändras. Återställning i en transaktion:
-- supabase/rollback/507_githubvakt_tolv_timmar.sql. Prov: zeus_selftest_githubvakt_507 (4 delar) och
-- tests/db/githubvakt_507.sql.

do $byt507$
declare
  k text;
begin
  if to_regprocedure('public.zeus_morgonrapport_476()') is null then
    raise exception '507 kräver 476';
  end if;
  if to_regprocedure('public.zeus_selftest_githubvakt_507()') is not null then
    raise exception '507: redan installerad';
  end if;
  k := pg_get_functiondef('public.zeus_morgonrapport_476()'::regprocedure);
  if md5(k) <> 'd96b60d55f01ae5d87a4e06bbaed576a' then
    raise exception '507: oväntad version av zeus_morgonrapport_476';
  end if;
  k := replace(k, $a507$event_type='action_puls_476')<=now()-interval '2 hours'$a507$, $b507$event_type='action_puls_476')<=now()-interval '12 hours'$b507$);
  execute k;
  if md5(pg_get_functiondef('public.zeus_morgonrapport_476()'::regprocedure)) <> '57d1cbb26b53d1c63a8b53d597dc70fc' then
    raise exception '507: fick inte den förväntade versionen av zeus_morgonrapport_476';
  end if;
end $byt507$;

create function public.zeus_selftest_githubvakt_507()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $prov507$
declare
  k text := pg_get_functiondef('public.zeus_morgonrapport_476()'::regprocedure);
  v_larm boolean;
begin
  return query select '1. GitHub-vakten larmar efter tolv timmar',
    k like '%event_type=''action_puls_476'')<=now()-interval ''12 hours'',true)%', 'ok';
  return query select '2. Timsvepet larmar fortfarande efter två timmar',
    k like '%event_type=''vakt_476'')<=now()-interval ''2 hours'',true)%', 'ok';
  -- Ett färskt hjärtslag ger aldrig larm. Raden rullas tillbaka.
  begin
    insert into agent_events(event_type, data) values ('action_puls_476', '{}');
    v_larm := (zeus_morgonrapport_476() ->> 'action_larm')::boolean;
    raise exception using errcode = 'Z0507';
  exception when sqlstate 'Z0507' then null;
  end;
  return query select '3. Ett färskt hjärtslag ger inget larm', v_larm is false, coalesce(v_larm::text, 'inget svar');
  return query select '4. Rättigheterna är oförändrade',
    has_function_privilege('service_role', 'public.zeus_morgonrapport_476()', 'execute')
      and not has_function_privilege('anon', 'public.zeus_morgonrapport_476()', 'execute')
      and not has_function_privilege('authenticated', 'public.zeus_morgonrapport_476()', 'execute')
      and not has_function_privilege('service_role', 'public.zeus_selftest_githubvakt_507()', 'execute'), 'ok';
end $prov507$;
revoke all on function public.zeus_selftest_githubvakt_507() from public, anon, authenticated, service_role;
