-- Återställningspaketet för 295 (supabase/rollback/295_startvag_las.sql) mot en kastbar kopia efter 295.
-- Testkedjan har ingen pg_cron: cron.job och cron.alter_job låtsas här, och cron.schedule stannar om den anropas, så
-- att paketet bevisligen inte schemalägger om jobbet. Definitionerna jämförs med dem före 295 (psql-variablerna
-- fore_vakt och fore_start, satta av selftest.sh). Paketet körs två gånger.
\set ON_ERROR_STOP on
create schema if not exists cron;
create table cron.job (jobid bigint, jobname text, active boolean, command text);
insert into cron.job values (7, 'zeus-kvitto-startvag-287', true, 'select public.zeus_kvitto_startvag_schemalagd_295()');
create or replace function cron.alter_job(job_id bigint, schedule text default null, command text default null,
  database text default null, username text default null, active boolean default null)
returns void language sql as $$ update cron.job j set active = coalesce(alter_job.active, j.active) where j.jobid = job_id $$;
create or replace function cron.schedule(a text, b text, c text) returns bigint language plpgsql as
  $$ begin raise exception 'återställningen får inte schemalägga jobbet'; end $$;
select set_config('zeus.fore_vakt', :'fore_vakt', false), set_config('zeus.fore_start', :'fore_start', false);
\i :paket
\i :paket
do $$
declare v text;
begin
  if (select active from cron.job where jobid = 7) is not false then raise exception '295 åter: jobbet är inte pausat'; end if;
  if (select command from cron.job where jobid = 7) <> 'select public.zeus_kvitto_startvag_schemalagd_295()' then
    raise exception '295 åter: jobbets kommando ändrades'; end if;
  if to_regprocedure('zeus_kvitto_startvag_schemalagd_295(text)') is not null
     or to_regprocedure('zeus_selftest_startvag_las_295()') is not null
     or to_regprocedure('zeus_modellanslutning_parlas_295(uuid,text,text)') is not null then
    raise exception '295 åter: en funktion från 295 finns kvar'; end if;
  select md5(pg_get_functiondef(p.oid) || coalesce(p.proacl::text, '') || p.proowner::regrole::text) into v
    from pg_proc p where p.oid = 'zeus_modellanslutning_reserve_guard()'::regprocedure;
  if v <> current_setting('zeus.fore_vakt') then raise exception '295 åter: reservationsvakten skiljer sig från före 295'; end if;
  select md5(pg_get_functiondef(p.oid) || coalesce(p.proacl::text, '') || p.proowner::regrole::text) into v
    from pg_proc p where p.oid = 'zeus_kvitto_startvag_287(text,timestamptz)'::regprocedure;
  if v <> current_setting('zeus.fore_start') then raise exception '295 åter: startvägen skiljer sig från före 295'; end if;
end $$;
select '295 åter: ' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_kvitto_startvag_287();
select '273 åter: ' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_modellanslutning_273();
select '295 åter: prov klart';
