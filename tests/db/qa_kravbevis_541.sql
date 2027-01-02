-- 541: markören zeus-bevis-k<n> förklaras i QA:s instruktion. Kräver 452 i basen. Allt rullas tillbaka.
-- X7:s bas har 482, som inte är i drift och byter samma källa. 541 ska stanna på den, och provas sedan utan den som i driften.
\set ON_ERROR_STOP on
begin;
savepoint med482;
\set ON_ERROR_STOP off
\ir ../../supabase/migrations/541_qa_kravbevis.sql
\if :ERROR
\else
  \set ON_ERROR_STOP on
  do $med541$ begin raise exception '541 stannade inte när 482 är installerad'; end $med541$;
\endif
\set ON_ERROR_STOP on
rollback to med482;
\ir ../../supabase/rollback/482_qa_matning.sql
create temp table fore541 on commit drop as
  select p.oid::regprocedure::text fn, md5(pg_get_functiondef(p.oid)) h, coalesce(p.proacl::text, '') acl
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
\ir ../../supabase/migrations/541_qa_kravbevis.sql
do $prov541$
declare
  v text;
  n int;
begin
  select string_agg(x.fn, ',' order by x.fn) into v from (
    select p.oid::regprocedure::text fn, md5(pg_get_functiondef(p.oid)), coalesce(p.proacl::text, '')
      from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
    except select fn, h, acl from fore541) x;
  if v is distinct from 'zeus_qa_rollpaket_415(),zeus_selftest_qa_bevis_541()' then raise exception '541: ändrade %', v; end if;
  if (select coalesce(p.proacl::text, '') from pg_proc p where p.oid = 'public.zeus_qa_rollpaket_415()'::regprocedure)
     is distinct from (select acl from fore541 where fn = 'zeus_qa_rollpaket_415()') then
    raise exception '541: rättigheterna ändrades';
  end if;
  select count(*) filter (where ok is true) into n from zeus_selftest_qa_bevis_541();
  if n <> 3 then raise exception '541: självtestet gav %/3', n; end if;
  select count(*) filter (where ok is true) into n from zeus_selftest_rolltexter_452();
  if n <> 5 then raise exception '541: 452:s självtest gav %/5', n; end if;
  select count(*) filter (where ok is true) into n from zeus_selftest_qa_415();
  if n <> 6 then raise exception '541: 415:s självtest gav %/6', n; end if;
end $prov541$;

-- En okänd källa, här 541 själv, stoppas.
savepoint okand;
\set ON_ERROR_STOP off
\ir ../../supabase/migrations/541_qa_kravbevis.sql
\if :ERROR
\else
  \set ON_ERROR_STOP on
  do $tva541$ begin raise exception '541 gick att installera två gånger'; end $tva541$;
\endif
\set ON_ERROR_STOP on
rollback to okand;
\ir ../../supabase/rollback/541_qa_kravbevis.sql
do $ater541$
begin
  if exists (select p.oid::regprocedure::text, md5(pg_get_functiondef(p.oid)), coalesce(p.proacl::text, '')
               from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
             except select fn, h, acl from fore541)
     or exists (select fn, h, acl from fore541 except select p.oid::regprocedure::text, md5(pg_get_functiondef(p.oid)),
                  coalesce(p.proacl::text, '') from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f') then
    raise exception '541: återställningen gav inte före-läget';
  end if;
end $ater541$;
rollback;
