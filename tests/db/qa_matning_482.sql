begin;
do $$
begin
  if (select count(*) from zeus_selftest_qa_matning_482() where ok)<>25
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
savepoint fyllnad;
do $$
begin
  execute replace(pg_get_functiondef('zeus_qa_matfel_482(jsonb,jsonb)'::regprocedure),
    $a$1..jsonb_array_length(u->'krav')$a$,$b$1..greatest(5,jsonb_array_length(u->'krav'))$b$);
  if not exists(select from zeus_selftest_qa_matning_482() where test='två krav' and detalj='båda uppmätta' and not ok)
    then raise exception 'missade utfyllnad till fem krav'; end if;
end $$;
rollback to fyllnad;
select pg_get_functiondef('zeus_selftest_qa_matning_482()'::regprocedure) as prov \gset
\ir ../../supabase/rollback/482_qa_matning.sql
do $$
begin
  if exists(select from pg_proc where pronamespace='public'::regnamespace and proname<>'zeus_qa_matfel_482'
      and prosrc like '%zeus_qa_matfel_482%')
    then raise exception 'återställningen lämnade kvar ett anrop till zeus_qa_matfel_482'; end if;
end $$;
-- Självtestet anropar kontrollfunktionen direkt, och återställningen har tagit bort den. Stubben hittar inga fel.
create function zeus_qa_matfel_482(jsonb,jsonb) returns text[] language sql as $$select '{}'::text[]$$;
:prov;
do $$
begin
  if (select count(*) from zeus_selftest_qa_matning_482()
      where detalj in ('saknat värde','saknad orsak') and not ok)<>10
    then raise exception 'missade gamla kontrollen'; end if;
  raise notice '482 25/25, mutationer och tidigare kontroll prövade';
end $$;
rollback;
