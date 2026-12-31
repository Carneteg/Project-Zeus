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
-- En senare migration (486) kan definiera om en av 485:s funktioner. Då ska 485:s återställning stoppa på sin spärr
-- utan att ändra något (negativt prov). Sedan rullas 486 tillbaka, varvet för 485 körs, och 486 installeras igen.
select exists(select from zeus_kalla_485 k
               where md5(pg_get_functiondef(('public.' || k.fn)::regprocedure)) <> k.efter) as senare_485 \gset
\if :senare_485
savepoint sparr;
\set ON_ERROR_ROLLBACK on
\set ON_ERROR_STOP 0
\ir ../../supabase/rollback/485_k1_overifierad.sql
\set ON_ERROR_STOP 1
\set ON_ERROR_ROLLBACK off
select :'LAST_ERROR_MESSAGE' like '485: senare ändring i %' as stoppad_485 \gset
rollback to sparr;
\if :stoppad_485
\else
do $$ begin raise exception '485: återställningen stoppade inte fast en senare migration ändrat funktionen'; end $$;
\endif
select to_regprocedure('public.zeus_selftest_forslag_estimat_493()') is not null as med_493 \gset
select to_regprocedure('public.zeus_selftest_forslag_underlag_494()') is not null as med_494 \gset
select to_regprocedure('public.zeus_selftest_forslag_granser_495()') is not null as med_495 \gset
select to_regprocedure('public.zeus_selftest_nytt_forslag_505()') is not null as med_505 \gset
\if :med_505
\ir ../../supabase/rollback/505_nytt_forslag_efter_byggt.sql
\endif
\if :med_495
\ir ../../supabase/rollback/495_forslag_granser.sql
\endif
\if :med_494
\ir ../../supabase/rollback/494_forslag_underlag.sql
\endif
\if :med_493
\ir ../../supabase/rollback/493_forslag_estimat.sql
\endif
\ir ../../supabase/rollback/486_kommersiell_analys.sql
do $$
begin
  if exists(select from zeus_kalla_485 k
             where md5(pg_get_functiondef(('public.' || k.fn)::regprocedure)) <> k.efter) then
    raise exception '485: en annan senare migration än 486, 493, 494, 495 och 505 äger en av 485:s funktioner; rätta provet';
  end if;
end $$;
\endif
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
\if :senare_485
\ir ../../supabase/migrations/486_kommersiell_analys.sql
do $$
begin
  if zeus_produktforslag_rollpaket_433() not like '%Kommersiell analys före byggbeslut%'
     or zeus_produktforslag_rollpaket_433() not like '%overifierad%' then
    raise exception '485: 486 gick inte att installera igen efter varvet';
  end if;
end $$;
\if :med_493
\ir ../../supabase/migrations/493_forslag_estimat.sql
do $$
begin
  if (select count(*) from zeus_selftest_forslag_estimat_493() where ok) <> 5 then
    raise exception '485: 493 gick inte att installera igen efter varvet';
  end if;
end $$;
\if :med_494
\ir ../../supabase/migrations/494_forslag_underlag.sql
do $$
begin
  if (select count(*) from zeus_selftest_forslag_underlag_494() where ok) <> 8 then
    raise exception '485: 494 gick inte att installera igen efter varvet';
  end if;
end $$;
\if :med_495
\ir ../../supabase/migrations/495_forslag_granser.sql
do $$
begin
  if (select count(*) from zeus_selftest_forslag_granser_495() where ok) <> 4 then
    raise exception '485: 495 gick inte att installera igen efter varvet';
  end if;
end $$;
\if :med_505
\ir ../../supabase/migrations/505_nytt_forslag_efter_byggt.sql
do $$
begin
  if (select count(*) from zeus_selftest_nytt_forslag_505() where ok) <> 6 then
    raise exception '485: 505 gick inte att installera igen efter varvet';
  end if;
end $$;
\endif
\endif
\endif
\endif
\endif
rollback;
