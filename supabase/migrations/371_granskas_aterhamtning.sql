-- 371: en byggorder får inte stå obegränsat i granskas.
-- #1140, etapp 2 punkt 2. Körs från det befintliga stopp-svepet; inget nytt cron-jobb.

create or replace function public.zeus_granskas_aterhamta_371()
returns integer language plpgsql security definer set search_path = public as $$
declare
  r record;
  n integer := 0;
  v_sig text;
  v_task_status text;
  v_i_felko boolean;
begin
  for r in
    select o.*
      from zeus_byggorder o
     where o.status = 'granskas'
       and o.uppdaterad_at < now() - interval '60 minutes'
       and not exists (select 1 from zeus_moln_korningar k
                        where k.byggorder_id = o.id and k.status in ('begard','startad'))
     order by o.uppdaterad_at, o.id
     limit 50
     for update of o skip locked
  loop
    -- En reservation kan ha hunnit skrivas efter urvalsfrågans snapshot.
    continue when exists (select 1 from zeus_moln_korningar k
                          where k.byggorder_id = r.id and k.status in ('begard', 'startad'));
    v_task_status := null;
    v_i_felko := null;
    if r.task_id is not null then
      select t.status, t.i_felko into v_task_status, v_i_felko
      from agent_tasks t where t.id = r.task_id for update skip locked;
      continue when not found;
    end if;
    perform set_config('zeus.byggorder_fn', '1', true);
    if v_task_status = 'pending' and not coalesce(v_i_felko, false) then
      update zeus_byggorder
         set status = 'planerad', uppdaterad_at = now(),
             utfall = left('371: granskningen avbröts; ordern återställdes till planerad med samma uppdrag.', 2000)
       where id = r.id and status = 'granskas';
      if found then
        insert into agent_events (task_id, event_type, data)
        values (r.task_id, 'granskas371_aterstalld', jsonb_build_object('order', r.id, 'ansvarig', 'codex'));
        n := n + 1;
      end if;
    else
      update zeus_byggorder
         set status = 'stoppad', uppdaterad_at = now(),
             utfall = left('371: granskningen passerade 60 minuter utan aktiv körning; ärende hos codex.', 2000)
       where id = r.id and status = 'granskas';
      if found then
        v_sig := zeus_stopp_bunt_339(r.plan_id, r.del_nr) || ':' || r.id::text;
        perform zeus_arende_oppna(jsonb_build_object(
          'klass', 'arbete', 'kalla', 'stoppad_del', 'signatur', v_sig, 'ansvarig', 'codex',
          'rubrik', left('Order fastnade i granskning: ' || r.titel, 200),
          'beskrivning', left('Ordern stod i granskas sedan ' || r.uppdaterad_at::text
              || ' utan aktiv körning. Uppdragsstatus: ' || coalesce(v_task_status, 'saknas') || '.', 4000),
          'nasta_atgard', 'Codex: kontrollera inlämnad SHA och granskningskvitto. Återställ ordern först när exakt version är känd.',
          'project_id', r.project_id, 'order_id', r.id,
          'underlag', jsonb_build_object('typ', 'granskas_timeout', 'migration', '371', 'task_id', r.task_id, 'task_status', v_task_status)));
        insert into agent_events (task_id, event_type, data)
        values (r.task_id, 'granskas371_stoppad', jsonb_build_object('order', r.id, 'ansvarig', 'codex', 'signatur', v_sig));
        n := n + 1;
      end if;
    end if;
    perform set_config('zeus.byggorder_fn', '', true);
  end loop;
  return n;
exception when others then
  perform set_config('zeus.byggorder_fn', '', true);
  raise;
end $$;
revoke all on function public.zeus_granskas_aterhamta_371() from public, anon, authenticated, service_role;

do $migration371$
declare
  v text;
  fore constant text := 'a51329f2bcb1bb39077c0ccdb8eeb012';
  efter text;
begin
  v := pg_get_functiondef('public.zeus_stopp_svep_339()'::regprocedure);
  if position('zeus_stopp_omplanera_svep_367' in v) = 0
     or length(v) - length(replace(v, 'return n;', '')) <> length('return n;') then
    raise exception '371: zeus_stopp_svep_339 har inte produktionens form efter 367';
  end if;
  if position('zeus_granskas_aterhamta_371' in v) = 0 then
    if md5(v) <> fore then
      raise exception '371: zeus_stopp_svep_339 har okänd källa';
    end if;
    v := replace(v, 'return n;', E'n := n + zeus_granskas_aterhamta_371();\n  return n;');
    execute v;
    efter := md5(pg_get_functiondef('public.zeus_stopp_svep_339()'::regprocedure));
    v := pg_get_functiondef('public.zeus_selftest_stoppad_omplanering_367()'::regprocedure);
    if length(v) - length(replace(v, fore, '')) <> length(fore) then
      raise exception '371: källvakten i zeus_selftest_stoppad_omplanering_367 har okänd källa';
    end if;
    execute replace(v, fore, efter);
  end if;
end
$migration371$;

create or replace function public.zeus_selftest_granskas_aterhamtning_371()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare v text;
begin
  v := pg_get_functiondef('public.zeus_granskas_aterhamta_371()'::regprocedure);
  test := 'bara granskas äldre än 60 minuter utan aktiv körning';
  ok := position($needle$o.status = 'granskas'$needle$ in v) > 0 and position('60 minutes' in v) > 0
        and position($needle$k.status in ('begard','startad')$needle$ in v) > 0;
  detalj := null; return next;
  test := 'återställning eller stopp med ansvarigt ärende';
  ok := position($needle$status = 'planerad'$needle$ in v) > 0 and position($needle$status = 'stoppad'$needle$ in v) > 0
        and position($needle$'ansvarig', 'codex'$needle$ in v) > 0;
  detalj := null; return next;
  test := 'befintligt svep anropar återhämtningen';
  ok := position('zeus_granskas_aterhamta_371' in pg_get_functiondef('public.zeus_stopp_svep_339()'::regprocedure)) > 0;
  detalj := null; return next;
end $$;
revoke all on function public.zeus_selftest_granskas_aterhamtning_371() from public, anon, authenticated, service_role;
