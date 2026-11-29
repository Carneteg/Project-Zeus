-- 275: foundation verifieras utan modelltrafik eller produktion.
-- Körs efter275 i isolerad CI. Funktionernas fixtures och detta prov rullas tillbaka.
\set ON_ERROR_STOP on
begin;
select set_config('zeus.moln_dispatch_av','1',true);
create temp table fore_intern_275 as
  select md5(
    coalesce((select string_agg(to_jsonb(g)::text,'|' order by g.id) from zeus_granskningar g),'')
    ||coalesce((select string_agg(to_jsonb(t)::text,'|' order by t.id) from agent_tasks t),'')
    ||coalesce((select string_agg(to_jsonb(w)::text,'|' order by w.id) from agent_workers w),'')
    ||coalesce((select string_agg(to_jsonb(i)::text,'|' order by i.nyckel) from zeus_installningar i),'')
    ||coalesce((select string_agg(to_jsonb(l)::text,'|' order by l.id) from zeus_vaxel_log l),'')) as hash;
do $prov$
declare r record; n int:=0; efter text;
begin
  for i in 1..2 loop
    for r in select * from zeus_selftest_intern_verifiering_275() loop
      n:=n+1;
      if r.ok is distinct from true then raise exception '275: självtest rött: %:%',r.test,r.detalj;end if;
    end loop;
  end loop;
  if n<>4 then raise exception '275: självtest gav %, väntade fyra rader från två körningar',n;end if;
  select md5(
    coalesce((select string_agg(to_jsonb(g)::text,'|' order by g.id) from zeus_granskningar g),'')
    ||coalesce((select string_agg(to_jsonb(t)::text,'|' order by t.id) from agent_tasks t),'')
    ||coalesce((select string_agg(to_jsonb(w)::text,'|' order by w.id) from agent_workers w),'')
    ||coalesce((select string_agg(to_jsonb(i)::text,'|' order by i.nyckel) from zeus_installningar i),'')
    ||coalesce((select string_agg(to_jsonb(l)::text,'|' order by l.id) from zeus_vaxel_log l),'')) into efter;
  if efter is distinct from (select hash from fore_intern_275) then
    raise exception '275: självtest lämnade kvitton, tasks, workers, inställningar eller AI-metadata';end if;
  if not exists(select 1 from pg_constraint where conrelid='zeus_granskningar'::regclass
    and conname='zeus_granskningar_verifieringssatt_275')
    or to_regclass('zeus_granskningar_uppdrag_utan_version') is null
    or to_regclass('zeus_granskningar_uppdrag_version') is null then
    raise exception '275: metodvillkor eller befintlig unikhet saknas';end if;
  if not exists(select 1 from pg_trigger where tgrelid='zeus_granskningar'::regclass
    and tgname='zeus_granskning_guard' and tgenabled='O') then
    raise exception '275: immutable-grinden saknas';end if;
  raise notice '275: två upprepade självtester, rollback, metadvillkor, ACL och befintlig unikhet godkända';
end $prov$;
rollback;

\if :{?enbart_beteende_275}
\else
-- Återinstallation ändrar inte definitioner, metodvillkor, rättigheter eller historiska utfall.
begin;
create temp table ddl_fore_intern_275 as
  select md5(
    (select string_agg(pg_get_functiondef(p.oid)||coalesce(p.proacl::text,''),'|' order by p.proname)
      from pg_proc p where p.oid in(
        'zeus_intern_verifiering_underlag(uuid,uuid)'::regprocedure,
        'zeus_intern_verifiering_spara(uuid,uuid,text,jsonb,int,text)'::regprocedure,
        'zeus_granskning_for(uuid,text)'::regprocedure,
        'zeus_selftest_intern_verifiering_275()'::regprocedure))
    ||(select pg_get_constraintdef(oid) from pg_constraint where conrelid='zeus_granskningar'::regclass
        and conname='zeus_granskningar_verifieringssatt_275')
    ||coalesce((select string_agg(to_jsonb(g)::text,'|' order by g.id) from zeus_granskningar g),'')) as hash;
\ir ../../supabase/migrations/275_intern_verifiering.sql
do $prov$
declare efter text;
begin
  select md5(
    (select string_agg(pg_get_functiondef(p.oid)||coalesce(p.proacl::text,''),'|' order by p.proname)
      from pg_proc p where p.oid in(
        'zeus_intern_verifiering_underlag(uuid,uuid)'::regprocedure,
        'zeus_intern_verifiering_spara(uuid,uuid,text,jsonb,int,text)'::regprocedure,
        'zeus_granskning_for(uuid,text)'::regprocedure,
        'zeus_selftest_intern_verifiering_275()'::regprocedure))
    ||(select pg_get_constraintdef(oid) from pg_constraint where conrelid='zeus_granskningar'::regclass
        and conname='zeus_granskningar_verifieringssatt_275')
    ||coalesce((select string_agg(to_jsonb(g)::text,'|' order by g.id) from zeus_granskningar g),'')) into efter;
  if efter is distinct from (select hash from ddl_fore_intern_275) then
    raise exception '275: återinstallation ändrade definitioner, rättigheter eller historik';end if;
end $prov$;
rollback;
\endif
