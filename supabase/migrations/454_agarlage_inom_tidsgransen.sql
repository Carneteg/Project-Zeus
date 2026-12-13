-- 454: ägarläget (420) blir klart inom API:ts tidsgräns igen. Samma svar, färre läsningar.
--
-- Läget i drift (läst med SELECT 2026-12-13 16:20–16:40 UTC): rpc/zeus_agarlage svarar 500 efter 8,0 s (rollen
-- authenticator har statement_timeout 8 s) i varje anrop sedan minst 2026-12-12 02:00 UTC (edge-loggen). Kommandobryggan
-- visar därför projektens läge, felkön, hälsan och månadens kostnad som "okänt" på Idag, i Zeus-vyn och på projektsidorna.
-- Orsak, uppmätt i drift:
--   * zeus_halsa tar cirka 4,1 s, varav regeln hjarta cirka 3,0 s. Den läser cron.job_run_details (243 373 rader sedan
--     2026-08-23, 55 MB) med två delfrågor per cron-jobb (45 jobb). Tabellen har bara primärnyckeln (runid), så varje
--     delfråga söker igenom hela tabellen. Ett index går inte att lägga: tabellen ägs av supabase_admin.
--   * zeus_agarlage läser vyn zeus_halsa i sex delfrågor (regler, roda, jobb_utan_puls, kanda_fel, roda_regler, natt),
--     alltså sex gånger 4 s.
--
-- 454 gör, och inget annat:
--   1. zeus_halsa_cron_jobb(timestamptz) (exakt textersättning, källkontroll före): cron.job_run_details läses i två
--      grupperade frågor för alla jobb i stället för två delfrågor per jobb. Samma kolumner och samma värden: senaste
--      lyckade körning (max av end_time/start_time för status succeeded och start_time <= p_nu) och senaste körning
--      (högsta start_time <= p_nu) med status. I drift 2026-12-13: samma 45 rader, ingen skillnad åt något håll, 332 ms
--      i stället för 3 098 ms. Provvägen (zeus.halsa_prov_cron utan JWT) är orörd.
--   2. zeus_agarlage() (exakt textersättning, källkontroll före): zeus_halsa läses en gång per anrop till en jsonb-lista,
--      och de sex delfrågorna läser listan (jsonb_populate_recordset med vyns radtyp). Samma svar, samma ordning.
--   3. zeus_selftest_agarlage_tid_454() (3 delar, ingen API-roll).
-- Ägare, ACL, security definer, volatilitet och search_path för båda funktionerna oförändrade (create or replace med
-- samma huvud). Inga nya tabeller, kolumner, index, triggrar, RLS-policyer, inställningar, rättigheter för API-roller eller
-- cron-jobb. Inga rader skrivs, inga rader raderas (cron.job_run_details rörs inte). Kräver 341 och 420 i drift.
-- Prov: tests/db/agarlage_tid_454.sh (slutprov 454) och tests/test_migration_454.py.
-- Återställning: supabase/rollback/454_agarlage_inom_tidsgransen.sql (341:s och 420:s källor ordagrant, självtestet bort).

-- ================================================================ kontroll överst (inget ändras vid ett stopp)
do $kontroll454$
begin
  if to_regprocedure('public.zeus_selftest_agarlage_tid_454()') is not null then
    raise exception 'zeus_spärr: 454: redan installerad; ingenting ändrat.';
  end if;
  if to_regprocedure('public.zeus_agarlage()') is null or to_regprocedure('public.zeus_halsa_cron_jobb(timestamptz)') is null
     or to_regprocedure('public.zeus_selftest_agarlage_420()') is null or to_regclass('public.zeus_halsa') is null then
    raise exception 'zeus_spärr: 454: kräver 341 och 420 i drift; ingenting ändrat.';
  end if;
  if md5(pg_get_functiondef('public.zeus_agarlage()'::regprocedure)) is distinct from 'b734c67536f0f4a54980de8d74054b32'
     or md5(pg_get_functiondef('public.zeus_halsa_cron_jobb(timestamptz)'::regprocedure)) is distinct from 'f52421ff73148375b7c29200e783503b' then
    raise exception 'zeus_spärr: 454: zeus_agarlage eller zeus_halsa_cron_jobb är inte 420:s respektive 341:s källa (md5 % och %); ingenting ändrat.',
      md5(pg_get_functiondef('public.zeus_agarlage()'::regprocedure)),
      md5(pg_get_functiondef('public.zeus_halsa_cron_jobb(timestamptz)'::regprocedure));
  end if;
end $kontroll454$;

-- ================================================================ 1. cron-loggen läses en gång för alla jobb
do $cron454$
declare
  f constant regprocedure := 'public.zeus_halsa_cron_jobb(timestamptz)'::regprocedure;
  s text := pg_get_functiondef(f);
  g1 constant text := $g1$    select j.jobname::text, j.schedule::text, j.active,
           (select max(coalesce(d.end_time, d.start_time)) from cron.job_run_details d
             where d.jobid = j.jobid and d.status = 'succeeded' and d.start_time <= $1),
           s.start_time, s.status::text
      from cron.job j
      left join lateral (select d.start_time, d.status from cron.job_run_details d
                          where d.jobid = j.jobid and d.start_time <= $1
                          order by d.start_time desc limit 1) s on true $q$ using p_nu;$g1$;
  n1 constant text := $n1$    -- 454: loggen läses i två grupperade frågor för alla jobb, inte två delfrågor per jobb (tabellen har bara
    -- primärnyckeln, så varje delfråga sökte igenom hela loggen). Samma kolumner och värden.
    with ok as (select d.jobid, max(coalesce(d.end_time, d.start_time)) as senast_ok from cron.job_run_details d
                 where d.status = 'succeeded' and d.start_time <= $1 group by d.jobid),
         s as (select distinct on (d.jobid) d.jobid, d.start_time, d.status from cron.job_run_details d
                where d.start_time <= $1 order by d.jobid, d.start_time desc)
    select j.jobname::text, j.schedule::text, j.active, ok.senast_ok, s.start_time, s.status::text
      from cron.job j
      left join ok on ok.jobid = j.jobid
      left join s on s.jobid = j.jobid $q$ using p_nu;$n1$;
begin
  if (length(s) - length(replace(s, g1, ''))) / length(g1) <> 1 then
    raise exception 'zeus_spärr: 454: hittar inte cron-frågan exakt en gång i %', f;
  end if;
  execute replace(s, g1, n1);
end $cron454$;

-- ================================================================ 2. ägarläget läser hälsan en gång
do $agarlage454$
declare
  f constant regprocedure := 'public.zeus_agarlage()'::regprocedure;
  s text := pg_get_functiondef(f);
  g1 constant text := 'from zeus_halsa h';
  n1 constant text := 'from jsonb_populate_recordset(null::zeus_halsa, v_halsa454) h';
  g2 constant text := $g2$  v_tek record;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren läser ägarläget';
  end if;
$g2$;
  n2 constant text := $n2$  v_tek record;
  v_halsa454 jsonb;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren läser ägarläget';
  end if;

  -- 454: hälsan räknas en gång per anrop (cirka 1 s i drift); de sex delfrågorna nedan läser listan.
  select coalesce(jsonb_agg(to_jsonb(h)), '[]'::jsonb) into v_halsa454 from zeus_halsa h;
$n2$;
begin
  if (length(s) - length(replace(s, g1, ''))) / length(g1) <> 6 then
    raise exception 'zeus_spärr: 454: hittar inte de sex läsningarna av zeus_halsa i %', f;
  end if;
  s := replace(s, g1, n1);
  if (length(s) - length(replace(s, g2, ''))) / length(g2) <> 1 then
    raise exception 'zeus_spärr: 454: hittar inte ägarkontrollen exakt en gång i %', f;
  end if;
  execute replace(s, g2, n2);
end $agarlage454$;

-- ================================================================ 3. självtestet
create function public.zeus_selftest_agarlage_tid_454()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  namn constant text[] := array['1. cron-loggen en gång', '2. hälsan en gång', '3. 420 och rättigheterna oförändrade'];
  fel text[] := array[null, null, null]::text[];
  t timestamptz;
  a bigint;
  b bigint;
  n bigint;
  s text;
  st record;
  j int;
begin
  -- 1. Samma rader som 341:s fråga (två delfrågor per jobb), nu och för ett dygn sedan, när pg_cron:s tabeller finns.
  --    Provvägen stängs av lokalt. Oavsett tabellerna: funktionen läser inte längre loggen per jobb.
  begin
    if to_regclass('cron.job') is null or to_regclass('cron.job_run_details') is null then
      -- Utan pg_cron (provbaser med Supabase-stubbar, t.ex. scripts/g0_mandat.sh) finns inget att jämföra med; 341:s
      -- funktion stoppar då själv. Källkontrollen nedan görs ändå. I drift finns båda tabellerna, så jämförelsen körs.
      null;
    else
      perform set_config('zeus.halsa_prov_cron', '', true);
      foreach t in array array[now(), now() - interval '1 day'] loop
        execute $q$
          with gammal as (
            select j.jobname::text as jobname, j.schedule::text as schedule, j.active,
                   (select max(coalesce(d.end_time, d.start_time)) from cron.job_run_details d
                     where d.jobid = j.jobid and d.status = 'succeeded' and d.start_time <= $1) as senast_ok,
                   s.start_time as senast, s.status::text as senast_status
              from cron.job j
              left join lateral (select d.start_time, d.status from cron.job_run_details d
                                  where d.jobid = j.jobid and d.start_time <= $1
                                  order by d.start_time desc limit 1) s on true),
          ny as (select * from public.zeus_halsa_cron_jobb($1))
          select (select count(*) from (select * from gammal except all select * from ny) x),
                 (select count(*) from (select * from ny except all select * from gammal) x),
                 (select count(*) from ny)$q$ into a, b, n using t;
        if a <> 0 or b <> 0 then
          fel[1] := coalesce(fel[1] || '; ', '') || 'vid ' || t || ': ' || a || ' rader bara i 341:s fråga, ' || b || ' bara i 454:s';
        end if;
      end loop;
    end if;
    if position('cron.job_run_details d
             where d.jobid = j.jobid' in pg_get_functiondef('public.zeus_halsa_cron_jobb(timestamptz)'::regprocedure)) > 0
       or position('left join lateral' in pg_get_functiondef('public.zeus_halsa_cron_jobb(timestamptz)'::regprocedure)) > 0
       or position('group by d.jobid' in pg_get_functiondef('public.zeus_halsa_cron_jobb(timestamptz)'::regprocedure)) = 0 then
      fel[1] := coalesce(fel[1] || '; ', '') || 'zeus_halsa_cron_jobb läser fortfarande loggen per jobb';
    end if;
  exception when others then fel[1] := coalesce(fel[1], sqlerrm);
  end;
  -- 2. zeus_agarlage läser vyn zeus_halsa exakt en gång och listan sex gånger.
  begin
    s := pg_get_functiondef('public.zeus_agarlage()'::regprocedure);
    if (length(s) - length(replace(s, 'from zeus_halsa h', ''))) / length('from zeus_halsa h') <> 1
       or (length(s) - length(replace(s, 'from jsonb_populate_recordset(null::zeus_halsa, v_halsa454) h', '')))
          / length('from jsonb_populate_recordset(null::zeus_halsa, v_halsa454) h') <> 6 then
      fel[2] := 'zeus_agarlage läser inte zeus_halsa exakt en gång';
    end if;
  exception when others then fel[2] := coalesce(fel[2], sqlerrm);
  end;
  -- 3. 420:s självtest är grönt, och ingen API-roll har fått nya rättigheter.
  begin
    select count(*) filter (where x.ok is true) as gron, count(*) as alla,
           string_agg(x.test || ': ' || x.detalj, '; ') filter (where x.ok is not true) as roda
      into st from public.zeus_selftest_agarlage_420() x;
    if st.alla <> 5 or st.gron <> 5 then
      fel[3] := '420:s självtest ' || st.gron || '/' || st.alla || ': ' || coalesce(st.roda, '');
    end if;
    if (select coalesce(p.proacl::text, '') from pg_proc p where p.oid = 'public.zeus_agarlage()'::regprocedure)
         is distinct from '{postgres=X/postgres,authenticated=X/postgres}' then
      fel[3] := coalesce(fel[3] || '; ', '') || 'zeus_agarlage har ändrade rättigheter';
    end if;
    foreach s in array array['public.zeus_halsa_cron_jobb(timestamptz)', 'public.zeus_selftest_agarlage_tid_454()'] loop
      if (select coalesce(p.proacl::text, '') from pg_proc p where p.oid = to_regprocedure(s)) is distinct from '{postgres=X/postgres}' then
        fel[3] := coalesce(fel[3] || '; ', '') || s || ' kan köras av en API-roll';
      end if;
    end loop;
  exception when others then fel[3] := coalesce(fel[3], sqlerrm);
  end;
  for j in 1 .. 3 loop
    test := namn[j]; ok := fel[j] is null; detalj := coalesce(fel[j], 'ok'); return next;
  end loop;
end $$;
revoke all on function public.zeus_selftest_agarlage_tid_454() from public, anon, authenticated, service_role;

-- ================================================================ kontroll efteråt: självtestet
do $efter454$
declare
  st record;
begin
  select count(*) filter (where s.ok is true) as gron, count(*) as alla,
         string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true) as roda
    into st from public.zeus_selftest_agarlage_tid_454() s;
  if st.alla <> 3 or st.gron <> 3 then
    raise exception 'zeus_spärr: 454: självtestet är inte 3/3 (%/%): %', st.gron, st.alla, coalesce(st.roda, '');
  end if;
end $efter454$;
