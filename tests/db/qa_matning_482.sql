begin;
do $$
begin
  if (select count(*) from zeus_selftest_qa_matning_482() where ok)<>21
    or (select count(*) from zeus_selftest_qa_415() where ok)<>6
    or (select count(*) from zeus_selftest_support_rattning_423() where ok)<>5
    or exists(select from zeus_selftest_rolltexter_452() where ok is not true)
    then raise exception '482, 415, 423 eller 452 föll'; end if;
end $$;
savepoint grans;
do $$
begin
  execute replace(pg_get_functiondef('zeus_qa_matfel_482(jsonb,jsonb)'::regprocedure),
    'if klar is distinct from','if false and klar is distinct from');
  if not exists(select from zeus_selftest_qa_matning_482() where detalj='över 360 px' and not ok)
    then raise exception 'missade borttagen gräns'; end if;
end $$;
rollback to grans;
select pg_get_functiondef('zeus_selftest_qa_matning_482()'::regprocedure) as prov \gset
\ir ../../supabase/rollback/482_qa_matning.sql
:prov;
do $$
begin
  if (select count(*) from zeus_selftest_qa_matning_482()
      where detalj in ('saknat värde','saknad orsak') and not ok)<>10
    then raise exception 'missade gamla kontrollen'; end if;
  raise notice '482 21/21, mutationer och tidigare kontroll prövade';
end $$;
rollback;
