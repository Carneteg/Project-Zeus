begin;
do $$
begin
  if (select count(*) from zeus_selftest_krav_sokvagar_474() where ok)<>6 or
     (select count(*) from zeus_selftest_byggbarhet_436() where ok)<>7 or
     (select count(*) from zeus_selftest_kravprov_olast_441() where ok)<>6 then
    raise exception '474 eller regression i 436/441';
  end if;
  raise notice '474 6/6, 436 7/7, 441 6/6';
end $$;
savepoint regel;
do $$
begin
  execute replace(pg_get_functiondef('zeus_byggdel_obyggbar_regler_436(jsonb)'::regprocedure),
    'where rad ~*','where false and rad ~*');
  if not exists(select from zeus_selftest_krav_sokvagar_474() where test='Pant K3' and not ok)
    then raise exception '474 missade borttagen regel d'; end if;
end $$;
rollback to regel;
\ir ../../supabase/rollback/474_krav_sokvagar.sql
do $$
begin
  if md5(pg_get_functiondef('zeus_byggdel_obyggbar_regler_436(jsonb)'::regprocedure))<>'a180a68b32712769153ce5b3b7a268b0'
    or to_regprocedure('zeus_selftest_krav_sokvagar_474()') is not null then raise exception '474 rollback'; end if;
end $$;
rollback;
