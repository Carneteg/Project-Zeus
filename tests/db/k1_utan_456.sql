-- X7:s sidogren. Pröva den faktiska källan och även att återställningen får tillbaka den.
begin;
do $$
begin
  if to_regprocedure('public.zeus_selftest_projektlardomar_456()') is not null then
    raise exception 'X7: 456 finns i grenen utan 456';
  end if;
end $$;
create temp table fore466 as
select oid,md5(pg_get_functiondef(oid)) as summa from pg_proc
where oid in ('public.zeus_selftest_omplanering_baslinje_427()'::regprocedure,
              'public.zeus_selftest_stoppad_omplanering_367()'::regprocedure,
              'public.zeus_selftest_tekniskt_stopp_424()'::regprocedure);
\ir ../../supabase/migrations/466_k1.sql
do $$
begin
  if (select count(*) from fore466 where md5(pg_get_functiondef(oid))<>summa)<>3
     or (select count(*) from zeus_selftest_k1_466() where ok)<>10 then
    raise exception '466 utan 456: saknad följdändring eller rött självtest';
  end if;
end $$;
\ir ../../supabase/rollback/466_k1.sql
do $$
begin
  if exists(select from fore466 where md5(pg_get_functiondef(oid)) is distinct from summa) then
    raise exception '466: återställning ändrade självtestets källa';
  end if;
end $$;
rollback;
