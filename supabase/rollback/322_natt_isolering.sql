-- Återställning av 322 (nattkörningens isolering). Körs bara på ägarens beslut, genom det vanliga flödet.
--   1. Cronjobbet zeus-sjalvtester får tillbaka exakt det kommando det hade före bytet (select
--      public.zeus_kor_sjalvtester_natt()). Jobbets id, schema, aktivering, databas och användare ska vara oförändrade
--      sedan bytet, kommandot ska vara 322:s, den gamla nattfunktionen ska ha md5 73347d9a394fb224628ca28965f41eab och
--      ingen körning får pågå; annars stannar återställningen innan något ändras. Utan pg_cron (testkedjan) hoppas
--      steget över.
--   2. zeus_selftest_installningar blir den version som var i drift före 322 ordagrant (md5 aaaca1c1…), med samma
--      ägare, rättigheter och inställningar.
--   3. Har 322 skrivit passkontroller (zeus_natt_pass) läggs en ny, avslutande rad till (ok, orsak
--      nightly_runner_rolled_back), så att zeus_audit och Sites inte visar den sista röda kontrollen för alltid.
--      Tidigare rader står kvar oförändrade; röda kontroller från samma dag håller dygnet rött.
--   4. Självtestet zeus_selftest_natt_isolering_322 och schemat zeus_natt tas bort.
-- DESTRUKTIVT i steg 4: schemat zeus_natt tas bort med sina tabeller, alltså passjournalen (zeus_natt.pass),
-- svitkvittona (zeus_natt.result) och bytets kvitto (zeus_natt.installation). Raderna i zeus_selftest_logg
-- (svitraderna och passkontrollerna zeus_natt_pass) står kvar. Läs ut tabellerna före återställningen om de ska sparas.

do $ater322$ begin
  if to_regnamespace('zeus_natt') is null or to_regprocedure('public.zeus_selftest_natt_isolering_322()') is null then
    raise exception '322 är inte installerad; ingenting ändrat';
  end if;
end $ater322$;

-- ===== rollback.sql =====
do $rollback$
declare i zeus_natt.installation; j record;
begin
  if to_regclass('cron.job') is null then
    if exists(select 1 from pg_extension where extname='pg_cron') then
      raise exception 'nightly_rollback_cron_job_table_missing';
    end if;
    raise notice 'nightly_rollback_skipped_without_pg_cron';
    return;
  end if;
  if not exists(select 1 from pg_proc where oid=to_regprocedure('public.zeus_kor_sjalvtester_natt()')
      and md5(prosrc)='73347d9a394fb224628ca28965f41eab' and not prosecdef) then
    raise exception 'nightly_rollback_legacy_source_changed';
  end if;
  -- Gemini on #844: without exactly one installation receipt the original
  -- command is unknown. Continue only when provably nothing is to be restored:
  -- no receipt, no job runs zeus_natt and the legacy job is untouched.
  if (select count(*) from zeus_natt.installation)<>1 then
    if not exists(select 1 from zeus_natt.installation)
       and not exists(select 1 from cron.job where command like '%zeus_natt.%')
       and exists(select 1 from cron.job where jobname='zeus-sjalvtester'
                  and command='select public.zeus_kor_sjalvtester_natt()') then
      raise notice 'nightly_rollback_nothing_to_restore';
      return;
    end if;
    raise exception 'nightly_rollback_installation_receipt_missing';
  end if;
  select * into strict i from zeus_natt.installation;
  -- No row lock: postgres only has SELECT on cron.job in Supabase.
  perform pg_advisory_xact_lock(hashtextextended('zeus-nightly-cutover-v1',0));
  select * into strict j from cron.job where jobid=i.jobid;
  if to_jsonb(j)-'command' is distinct from i.before_job-'command'
     or j.command<>i.after_command then
    raise exception 'nightly_rollback_job_changed';
  end if;
  if exists(select 1 from cron.job_run_details where jobid=j.jobid and status in ('starting','running','sending','connecting')) then
    raise exception 'nightly_rollback_active_run';
  end if;
  perform cron.alter_job(j.jobid,command=>i.before_job->>'command');
end $rollback$;
-- Then run settings-rollback.sql. No run history or legacy log rows are deleted.

-- 322: zeus_selftest_installningar tillbaka till versionen före 322 (md5 aaaca1c1…). Den gamla kroppen återskapas ur
-- den installerade 322-versionen med tre exakta textbyten (322 lade bara till sekvensmärket och loggradens villkor),
-- så att filen inte bär testets syntetiska nyckelvärde. Ägare, rättigheter och inställningar bevaras (create or replace);
-- md5 före och efter kontrolleras. Redan återställd: ingenting görs.
do $installningar_ater322$
declare
  f regprocedure := to_regprocedure('public.zeus_selftest_installningar()');
  d text;
begin
  if not exists (select 1 from pg_proc p where p.oid = f and p.prosecdef
                   and pg_get_userbyid(p.proowner) = 'postgres' and p.proconfig = array['search_path=public']
                   and p.proacl::text = '{postgres=X/postgres,service_role=X/postgres}'
                   and md5(p.prosrc) in ('aaaca1c16a374ade5a82d0802f488652', 'c0c1057407068866b6b9fb58eea6bb21')) then
    raise exception 'nightly_settings_unknown_source_or_metadata';
  end if;
  if (select md5(prosrc) from pg_proc where oid = f) = 'aaaca1c16a374ade5a82d0802f488652' then
    return;
  end if;
  d := pg_get_functiondef(f);
  d := replace(d, $r$  logg_before bigint; msg text;$r$, $r$  msg text;$r$);
  d := replace(d, $r$    select coalesce(max(nr),0) into logg_before from zeus_installning_logg where transaktion=txid_current();
$r$, '');
  d := replace(d, $r$ and transaktion = txid_current()
      and nyckel=jsonb_build_object('nyckel','kaskad.underkannanden_fore_topp')
      and handling='update' and nr>logg_before order by nr desc limit 1;
    if lid is null$r$, $r$ and transaktion = txid_current() limit 1;
    if lid is null$r$);
  d := replace(d, $r$
      and nyckel=jsonb_build_object('nyckel','kaskad.underkannanden_fore_topp')
      and handling='update' and nr>logg_before order by nr desc limit 1;$r$, $r$
      order by nr desc limit 1;$r$);
  execute d;
  if (select md5(prosrc) from pg_proc where oid = f) is distinct from 'aaaca1c16a374ade5a82d0802f488652' then
    raise exception 'nightly_settings_rollback_source_mismatch';
  end if;
end $installningar_ater322$;

-- 322: avslutande passkontroll. Utan den visar zeus_audit och Sites (senaste raden per funktion) den sista röda
-- passkontrollen för alltid. En ny rad (inget raderas eller skrivs över) säger att kontrollen är avvecklad; den gamla
-- nattfunktionens svitrader avgör därefter. Tidigare dagars röda kontroller står kvar.
insert into public.zeus_selftest_logg (kord_at, funktion, ok, totalt, fel)
  select clock_timestamp(), 'zeus_natt_pass', 1, 1,
         '[{"control": "nightly_pass", "reason": "nightly_runner_rolled_back"}]'::jsonb
   where exists (select 1 from public.zeus_selftest_logg where funktion = 'zeus_natt_pass');

-- 322: självtestet och schemat (med passjournal, svitkvitton och bytets kvitto) tas bort. zeus_selftest_logg står kvar.
drop function public.zeus_selftest_natt_isolering_322();
drop schema zeus_natt cascade;

do $efter_ater322$ begin
  if to_regnamespace('zeus_natt') is not null
     or not exists (select 1 from pg_proc p where p.oid = to_regprocedure('public.zeus_selftest_installningar()')
                     and md5(p.prosrc) = 'aaaca1c16a374ade5a82d0802f488652') then
    raise exception '322: återställningen blev inte fullständig';
  end if;
end $efter_ater322$;
