-- 526: det dagliga utskicksuppdraget skapas bara när en kampanj väntar på arbete (idékö 19).
--
-- Schemat "Utskick (daglig)" skapade ett uppdrag varje dag fast det aldrig har funnits en kampanj. Nu hoppas scheman med
-- [UTSKICK] över när varken ett utkast eller en aktiv, godkänd kampanj finns i ett aktivt projekt. Aktiva kampanjer väljs
-- som i zeus_utskick_lage. För utkast är urvalet något vidare; mandat och idé prövas i uppdraget. Ett överhoppat schema
-- markeras inte som kört, så en kampanj som kommer senare på dagen tas samma dag.
-- Schemat är fortfarande på. Övriga scheman, utskickens spärrar, mandat och tak är oförändrade.
-- Drift och repo skiljer sig bara i en kommentar i dispatch_due_schedules (utan den 6b2f…, med den 4225…); båda godtas.
-- Byter en funktion med md5-kontroll före och efter. Två nya funktioner utan API-roll.
-- Återställning: supabase/rollback/526_utskick_bara_med_kampanj.sql. Prov: tests/db/utskick_bara_med_kampanj_526.sql. Kör i en transaktion.

do $fore526$
begin
  if (select md5(prosrc) from pg_proc where oid = 'public.dispatch_due_schedules()'::regprocedure) not in ('6b2f057bb7af50ac53ad63ba3873c659', '4225c67f9e7e1d0ffb66a1737fda3dbc') then
    raise exception '526: okänd dispatch_due_schedules före bytet';
  end if;
end $fore526$;

create function public.zeus_utskick_har_arbete_526() returns boolean
language sql stable security definer set search_path = public, pg_temp as $fn$
  select exists (select 1 from zeus_utskick_kampanjer k join board_projects p on p.id = k.project_id
                  where p.status = 'aktiv' and (k.status = 'utkast' or zeus_utskick_kampanj_ok(k.id)))
$fn$;
revoke all on function public.zeus_utskick_har_arbete_526() from public, anon, authenticated, service_role;

create or replace function public.dispatch_due_schedules() returns void
language plpgsql security definer set search_path = public as $function$
declare
  s record; today date; now_t time; today_dow int; today_dom int;
  over_budget boolean; have_cap boolean;
begin
  today := (now() at time zone 'Europe/Stockholm')::date;
  now_t := (now() at time zone 'Europe/Stockholm')::time;
  today_dow := extract(dow from today)::int;
  today_dom := extract(day from today)::int;
  select blocked into over_budget from public.board_budget_status();

  for s in
    select * from agent_schedules
    where enabled and run_at <= now_t
      and (last_run_on is null or last_run_on < today)
      and (run_dow is null or run_dow = today_dow)
      and (run_dom is null or run_dom = today_dom)
      and (not budget_gated or not over_budget)
      and (position('[UTSKICK]' in goal) = 0 or zeus_utskick_har_arbete_526())
  loop
    -- Stale worker code: wait rather than start something that would die
    -- mid-run. No last_run_on stamp, so it fires on the next tick after
    -- the restart.
    if s.requires_capability is not null then
      select exists (
        select 1 from agent_workers w
        where w.enabled and s.requires_capability = any(w.capabilities)
      ) into have_cap;
      if not have_cap then
        continue;
      end if;
    end if;

    if not exists (
      select 1 from agent_tasks t
      where t.schedule_id = s.id
        and t.status in ('pending','claimed','running','waiting_approval')
    ) then
      insert into agent_tasks (goal, schedule_id, workspace_id)
      values (s.goal, s.id, s.workspace_id);
    end if;

    update agent_schedules set last_run_on = today, last_run_at = now() where id = s.id;
  end loop;
end; $function$;
revoke all on function public.dispatch_due_schedules() from public, anon, authenticated;

do $efter526$
begin
  if (select md5(prosrc) from pg_proc where oid = 'public.dispatch_due_schedules()'::regprocedure) <> 'b37fd7dbb209dd763c1ceac9f66a62f7' then
    raise exception '526: okänd dispatch_due_schedules efter bytet';
  end if;
end $efter526$;

-- Kör schemaläggaren på två provscheman och rullar tillbaka allt.
create function public.zeus_selftest_utskick_kampanj_526() returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  ws uuid; su uuid; sa uuid; arbete boolean := zeus_utskick_har_arbete_526(); utskick boolean; annat boolean; kord boolean; fel text;
begin
  begin
    perform set_config('zeus.moln_dispatch_av', '1', true);
    select workspace_id into ws from agent_schedules where name = 'Utskick (daglig)';
    insert into agent_schedules (name, goal, run_at, enabled, budget_gated, workspace_id)
    values ('selftest-526-utskick', '[TEXTLÄGE] [UTSKICK] selftest 526', '00:00', true, false, ws) returning id into su;
    insert into agent_schedules (name, goal, run_at, enabled, budget_gated, workspace_id)
    values ('selftest-526-annat', '[TEXTLÄGE] selftest 526', '00:00', true, false, ws) returning id into sa;
    perform dispatch_due_schedules();
    utskick := exists (select 1 from agent_tasks where schedule_id = su);
    annat := exists (select 1 from agent_tasks where schedule_id = sa);
    kord := (select last_run_on is not null from agent_schedules where id = su);
    raise exception 'rulla_tillbaka_526';
  exception when others then
    if sqlerrm <> 'rulla_tillbaka_526' then fel := sqlerrm; end if;
  end;
  test := '1 utskick skapas bara när en kampanj väntar';
  ok := (utskick = arbete and kord = arbete) is true;
  detalj := coalesce(fel, format('kampanj %s, uppdrag %s', arbete, utskick)); return next;
  test := '2 andra scheman skapas som förut';
  ok := annat is true; detalj := coalesce(fel, format('uppdrag %s', annat)); return next;
end $fn$;
revoke all on function public.zeus_selftest_utskick_kampanj_526() from public, anon, authenticated, service_role;
