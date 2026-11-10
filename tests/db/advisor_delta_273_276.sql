-- #692: reproduce the security advisor catalog delta in a real isolated
-- installation of the entire release. Nothing here runs against production.
begin;
create temporary view advisor_catalog_692 as
select
  (select count(*) from pg_class c join pg_namespace n on n.oid=c.relnamespace
   where n.nspname='public' and c.relrowsecurity
     and not exists(select 1 from pg_policy p where p.polrelid=c.oid)) as rls_no_policy,
  (select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace
   where n.nspname='public' and p.prosecdef
     and has_function_privilege('authenticated',p.oid,'execute')) as auth_definer;
create temporary table advisor_before_692 as select * from advisor_catalog_692;
\ir ../../supabase/migrations/273_modellanslutning_aterprov.sql
do $test$
begin
  if not exists(select 1 from advisor_catalog_692 a,advisor_before_692 b
                where a.rls_no_policy=b.rls_no_policy+5 and a.auth_definer=b.auth_definer+2) then
    raise exception '692: migration273 advisor delta differs from +5 RLS INFO/+2 authenticated definer WARN';
  end if;
end $test$;
\ir ../../supabase/migrations/274_riskbaserad_kvalitet.sql
\ir ../../supabase/migrations/275_intern_verifiering.sql
\ir ../../supabase/migrations/276_granskare_valfri_fore_bygge.sql
do $test$
begin
  if not exists(select 1 from advisor_catalog_692 a,advisor_before_692 b
                where a.rls_no_policy=b.rls_no_policy+5 and a.auth_definer=b.auth_definer+2) then
    raise exception '692: combined273-276 advisor catalog changed unexpectedly';
  end if;
end $test$;
rollback;
\echo 692: actual isolated273-276 advisor catalog delta +5 INFO/+2 WARN verified and rolled back
