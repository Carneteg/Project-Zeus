-- Återställ 407: de fyra cron-jobben tillbaka med exakt samma namn, schema och kommando (pg_cron ger dem nya jobbid),
-- de två jobben som körde vidare bort, 262:s prov 17 tillbaka till sin källa (md5 4519614a2573d0013ade1e62d7651a22),
-- 388:s självtest tillbaka till sin källa (md5 611a670f8a51bef907b4ee59e3140c1b) och 407:s självtest bort. 407 ändrade
-- ingen annan funktion, tabell, trigger eller rad, så inget annat återställs. Ärenden, frågor och loggar bevaras.
-- Kan köras igen.
do $cron407$
declare
  r record;
begin
  if to_regclass('cron.job') is null then
    return;
  end if;
  if exists (select 1 from cron.job where jobname = 'zeus-reservation-slapp-407' and username = current_user) then
    perform cron.unschedule('zeus-reservation-slapp-407');
  end if;
  if exists (select 1 from cron.job where jobname = 'zeus-fraga-stada-407' and username = current_user) then
    perform cron.unschedule('zeus-fraga-stada-407');
  end if;
  for r in select * from (values
      ('zeus-fasgrind-svep', '41 * * * *',
       'select set_config(''request.jwt.claims'', '''', false); select zeus_fasgrind_svep(); select zeus_beteendevakt_kor()'),
      ('zeus-takt-larm', '*/10 * * * *', 'select zeus_takt_larm()'),
      ('zeus-underlag-larm', '23 * * * *',
       'select set_config(''request.jwt.claims'', '''', false); select zeus_underlag_larm_306()'),
      ('zeus-halsa-svep', '53 * * * *', 'select set_config(''request.jwt.claims'', '''', false); select zeus_halsa_kor()'))
      j(namn, tid, kommando) loop
    if not exists (select 1 from cron.job where jobname = r.namn) then
      perform cron.schedule(r.namn, r.tid, r.kommando);
    end if;
  end loop;
end $cron407$;

do $prov262$
declare
  v_def text := pg_get_functiondef('public.zeus_selftest_beteende_262()'::regprocedure);
  v_gammal text := $gammal$    execute $q$select not exists (select 1 from cron.job where jobname = 'zeus-fasgrind-svep'
                                    and command like '%zeus_beteendevakt_kor()%' and command like '%zeus_fasgrind_svep()%')$q$ into ok;
    if ok then msg := 'zeus-fasgrind-svep kör inte vakten'; end if;
  end if;
  test := '17. bara Zeus kör vakten och starten, ägaren läser vyn, och vakten körs från zeus-fasgrind-svep';
$gammal$;
  v_ny text := $ny$    -- 407 (Tobias 2026-12-04, "kör borttagning 1–4"): vakten och fasgrinden körs inte längre från pg_cron.
    execute $q$select exists (select 1 from cron.job where command like '%zeus_beteendevakt_kor(%'
                                                       or command like '%zeus_fasgrind_svep(%')$q$ into ok;
    if ok then msg := 'ett cron-jobb kör fortfarande vakten eller fasgrinden (407)'; end if;
  end if;
  test := '17. bara Zeus kör vakten och starten, ägaren läser vyn, och vakten och fasgrinden körs inte från pg_cron (407)';
$ny$;
  v text;
begin
  if strpos(v_def, v_ny) > 0 then
    execute replace(v_def, v_ny, v_gammal);
  end if;
  select md5(prosrc) into v from pg_proc where oid = 'public.zeus_selftest_beteende_262()'::regprocedure;
  if v is distinct from '4519614a2573d0013ade1e62d7651a22' then
    raise exception 'återställning 407: zeus_selftest_beteende_262 har inte 262:s källa (md5 %)', v;
  end if;
end $prov262$;

do $prov388$
declare
  v_def text := pg_get_functiondef('public.zeus_selftest_g0_388()'::regprocedure);
  v text;
begin
  execute replace(v_def,
    $b$to_regprocedure('public.zeus_selftest_beteende_262()')) = '4ea231d6975bfd20d4bad95bf005ae52'$b$,
    $a$to_regprocedure('public.zeus_selftest_beteende_262()')) = '4519614a2573d0013ade1e62d7651a22'$a$);
  select md5(prosrc) into v from pg_proc where oid = 'public.zeus_selftest_g0_388()'::regprocedure;
  if v is distinct from '611a670f8a51bef907b4ee59e3140c1b' then
    raise exception 'återställning 407: zeus_selftest_g0_388 har inte 388:s källa (md5 %)', v;
  end if;
end $prov388$;

drop function if exists public.zeus_selftest_borttagning_407();
