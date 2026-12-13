-- Återställning av 454: zeus_halsa_cron_jobb och zeus_agarlage får 341:s respektive 420:s källor ordagrant
-- (md5 f52421ff… och b734c675…), och 454:s självtest tas bort. Inga rader ändras. Går att köra igen.
-- Körs före en återställning av 420 eller 341.

do $cron454r$
declare
  f constant regprocedure := 'public.zeus_halsa_cron_jobb(timestamptz)'::regprocedure;
  s text := pg_get_functiondef(f);
  g1 constant text := $g1$    -- 454: loggen läses i två grupperade frågor för alla jobb, inte två delfrågor per jobb (tabellen har bara
    -- primärnyckeln, så varje delfråga sökte igenom hela loggen). Samma kolumner och värden.
    with ok as (select d.jobid, max(coalesce(d.end_time, d.start_time)) as senast_ok from cron.job_run_details d
                 where d.status = 'succeeded' and d.start_time <= $1 group by d.jobid),
         s as (select distinct on (d.jobid) d.jobid, d.start_time, d.status from cron.job_run_details d
                where d.start_time <= $1 order by d.jobid, d.start_time desc)
    select j.jobname::text, j.schedule::text, j.active, ok.senast_ok, s.start_time, s.status::text
      from cron.job j
      left join ok on ok.jobid = j.jobid
      left join s on s.jobid = j.jobid $q$ using p_nu;$g1$;
  n1 constant text := $n1$    select j.jobname::text, j.schedule::text, j.active,
           (select max(coalesce(d.end_time, d.start_time)) from cron.job_run_details d
             where d.jobid = j.jobid and d.status = 'succeeded' and d.start_time <= $1),
           s.start_time, s.status::text
      from cron.job j
      left join lateral (select d.start_time, d.status from cron.job_run_details d
                          where d.jobid = j.jobid and d.start_time <= $1
                          order by d.start_time desc limit 1) s on true $q$ using p_nu;$n1$;
begin
  if position(g1 in s) > 0 then
    if (length(s) - length(replace(s, g1, ''))) / length(g1) <> 1 then
      raise exception '454: återställningen hittar inte 454:s cron-fråga exakt en gång i %', f;
    end if;
    execute replace(s, g1, n1);
  end if;
end $cron454r$;

do $agarlage454r$
declare
  f constant regprocedure := 'public.zeus_agarlage()'::regprocedure;
  s text := pg_get_functiondef(f);
  g1 constant text := 'from jsonb_populate_recordset(null::zeus_halsa, v_halsa454) h';
  n1 constant text := 'from zeus_halsa h';
  g2 constant text := $g2$  v_tek record;
  v_halsa454 jsonb;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren läser ägarläget';
  end if;

  -- 454: hälsan räknas en gång per anrop (cirka 1 s i drift); de sex delfrågorna nedan läser listan.
  select coalesce(jsonb_agg(to_jsonb(h)), '[]'::jsonb) into v_halsa454 from zeus_halsa h;
$g2$;
  n2 constant text := $n2$  v_tek record;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren läser ägarläget';
  end if;
$n2$;
begin
  if position(g2 in s) > 0 then
    if (length(s) - length(replace(s, g2, ''))) / length(g2) <> 1
       or (length(s) - length(replace(s, g1, ''))) / length(g1) <> 6 then
      raise exception '454: återställningen hittar inte 454:s textstycken i %', f;
    end if;
    s := replace(s, g2, n2);
    execute replace(s, g1, n1);
  end if;
end $agarlage454r$;

drop function if exists public.zeus_selftest_agarlage_tid_454();
