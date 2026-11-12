-- 297: del 2 i zeus_selftest_startvag_paus_294 mot en låtsad cron.job, i en transaktion som rullas tillbaka.
-- Testkedjan har ingen pg_cron, så tabellen skapas här. Fyra lägen: pausat, aktivt med 295:s kommando, aktivt med
-- 287:s direkta anrop, och inget jobb alls.
\set ON_ERROR_STOP on
begin;
create table cron.job (jobid bigint, jobname text, active boolean, command text);
create function pg_temp.del2() returns text language sql as
  $$ select ok::text || ':' || detalj from zeus_selftest_startvag_paus_294() where test like '2.%' $$;
do $$
declare v text; k text;
begin
  v := pg_temp.del2();
  if v <> 'true:jobbet finns inte' then raise exception '297: utan jobb gav %', v; end if;
  insert into cron.job values (1, 'zeus-kvitto-startvag-287', false, 'select public.zeus_kvitto_startvag_287()');
  v := pg_temp.del2();
  if v <> 'true:pausat' then raise exception '297: pausat jobb gav %', v; end if;
  update cron.job set active = true;
  v := pg_temp.del2();
  if v <> 'false:jobbet är aktivt med ett annat kommando än det molnvillkorade anropet' then raise exception '297: aktivt direktanrop gav %', v; end if;
  -- Kommandon som bara nämner det skyddade anropet, eller gör mer än det, är röda (Codex P2 på #746).
  foreach k in array array[
    'select public.zeus_kvitto_startvag_287(); -- zeus_kvitto_startvag_schemalagd_295',
    'select public.zeus_kvitto_startvag_schemalagd_295(); select public.zeus_kvitto_startvag_287();',
    'select other_schema.zeus_kvitto_startvag_schemalagd_295()',
    'select zeus_kvitto_startvag_schemalagd_295()',
    'select public.zeus_kvitto_startvag_schemalagd_295(''zeus'')'] loop
    update cron.job set command = k;
    v := pg_temp.del2();
    if v not like 'false:%' then raise exception '297: kommandot "%" godtogs (%)', k, v; end if;
  end loop;
  -- Skiftläge, blanktecken och ett avslutande semikolon spelar ingen roll.
  foreach k in array array[
    'SELECT public.zeus_kvitto_startvag_schemalagd_295();',
    '  select   public.zeus_kvitto_startvag_schemalagd_295( )  '] loop
    update cron.job set command = k;
    v := pg_temp.del2();
    if v <> 'true:aktivt med molnvillkoret från 295' then raise exception '297: kommandot "%" nekades (%)', k, v; end if;
  end loop;
  update cron.job set command = 'select public.zeus_kvitto_startvag_schemalagd_295()';
  v := pg_temp.del2();
  if v <> 'true:aktivt med molnvillkoret från 295' then raise exception '297: aktivt med 295:s kommando gav %', v; end if;
  if (select count(*) filter (where ok) from zeus_selftest_startvag_paus_294()) <> 3 then
    raise exception '297: självtestet är inte 3/3 i det avsedda läget';
  end if;
end $$;
rollback;
select '297: prov klart' as utfall;
