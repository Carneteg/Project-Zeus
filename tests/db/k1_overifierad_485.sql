-- 485 i X7:s driftlika bas (efter 466 och 481). Allt rullas tillbaka.
begin;
do $$
declare fel text;
begin
  select string_agg(test, ', ') filter (where ok is not true) into fel from zeus_selftest_k1_overifierad_485();
  if fel is not null or (select count(*) from zeus_selftest_k1_overifierad_485()) <> 12 then
    raise exception '485 föll: %', fel;
  end if;
  if (select count(*) from zeus_selftest_k1_466() where ok is not true) <> 0 then
    raise exception '485 bröt 466:s självtest';
  end if;
end $$;
-- Mutation: 466:s gamla källkontroll tillbaka ger rött i prov 9.
savepoint mutation;
do $m$ begin
  execute replace(pg_get_functiondef('public.zeus_forslagskrav_466()'::regprocedure),
    'if zeus_forslagsrad_ok_485(rad) is not true then', 'if (rad->>''kalla'' ~ ''^https://'') is not true then');
end $m$;
do $$
begin
  if exists(select from zeus_selftest_k1_overifierad_485() where test like '9.%' and ok) then
    raise exception '485: mutationen i triggern fångades inte';
  end if;
end $$;
rollback to mutation;
\ir ../../supabase/rollback/485_k1_overifierad.sql
do $$
begin
  if to_regclass('public.zeus_kalla_485') is not null
     or pg_get_functiondef('public.zeus_forslagskrav_466()'::regprocedure) like '%485%'
     or zeus_produktforslag_rollpaket_433() like '%overifierad%' then
    raise exception '485: återställningen lämnade kvar 485';
  end if;
  if (select count(*) from zeus_selftest_k1_466() where ok is not true) <> 0 then
    raise exception '485: 466 föll efter återställningen';
  end if;
end $$;
\ir ../../supabase/migrations/485_k1_overifierad.sql
do $$
begin
  if (select count(*) from zeus_selftest_k1_overifierad_485() where ok) <> 12 then
    raise exception '485: ominstallationen föll';
  end if;
end $$;
rollback;
