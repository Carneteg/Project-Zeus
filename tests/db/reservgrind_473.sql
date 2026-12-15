-- Körs inne i G1-provets transaktion. Återställ 473 innan 472 rullas tillbaka.
do $$
declare n int; l bigint:=(select count(*) from zeus_vaxel_log);
begin
  select count(*) into n from zeus_selftest_reservgrind_473() where ok;
  if n<>7 or l<>(select count(*) from zeus_vaxel_log) then raise exception '473 %/7 eller läckage',n; end if;
  select count(*) into n from zeus_selftest_granskarprov_368() where ok;
  if n<>9 then raise exception '373 %/9',n; end if;
  if (select count(*) from zeus_selftest_grundstabilitet_472() where ok)<>20 then raise exception 'G1'; end if;
  raise notice '473 7/7, 373 9/9, 472 20/20';
end $$;

savepoint reserv;
do $$
begin
  execute replace(pg_get_functiondef('zeus_modellanslutning_kandidat(uuid,text,text,text,uuid,boolean)'::regprocedure),
    '(p_topp or exists','(false or exists');
  if not exists(select from zeus_selftest_reservgrind_473() where test='topp utan kvitto' and not ok)
    then raise exception '473 missade toppmutation'; end if;
end $$;
rollback to reserv;
do $$
begin
  execute replace(pg_get_functiondef('zeus_tillfalligt_fel(text)'::regprocedure),
    'return p_fel ~*','return true or p_fel ~*');
  if not exists(select from zeus_selftest_reservgrind_473() where test like 'Pant%' and not ok)
    then raise exception '473 missade omförsök'; end if;
end $$;
rollback to reserv;
do $$
begin
  execute replace(pg_get_functiondef('zeus_utredning_felko(uuid,boolean)'::regprocedure),
    $x$,'ingen_modell')$x$,')');
  if not exists(select from zeus_selftest_reservgrind_473() where test like 'Pant%' and not ok)
    then raise exception '473 missade utredningens omförsök'; end if;
end $$;
rollback to reserv;
\ir ../../supabase/rollback/473_reservgrind.sql
do $$
begin
  if to_regprocedure('zeus_selftest_reservgrind_473()') is not null or
     to_regprocedure('zeus_modellanslutning_kandidat(uuid,text,text,text,uuid,boolean)') is not null or
     not zeus_tillfalligt_fel('HTTP 409 ingen_modell: 7x policy') then raise exception '473 rollback'; end if;
end $$;
