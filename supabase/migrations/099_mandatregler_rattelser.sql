-- 099: Rättelser av 093 och 096 efter ChatGPT:s granskning (2026-10-17).
-- 093–096 är körda i drift och ändras inte; det här är uppföljningen.
--
--   1. Prefixen jämförs bokstavligt. 093 använde LIKE, så _ och % i ägarens
--      prefix blev jokertecken: 'foo_' släppte igenom 'fooX/...' och '%' allt.
--      Nu gäller starts_with: ett kommando matchar när det är prefixet eller
--      börjar med prefixet följt av ett mellanslag (ordgräns), en sökväg när den
--      börjar med prefixet (som alltid slutar med /).
--   2. Taket per dygn hålls även vid samtidiga anrop. Den valda regeln låses
--      (for update) innan aktiv, version och tak kontrolleras igen och beslutet
--      loggas, i samma transaktion. Ett anrop som väntar på låset ser de beslut
--      som redan loggats och en regel som stängts under tiden.
--   3. 096:s självtest uppdaterade befintliga exekverare och anropade claim, vilket
--      kunde hålla rader låsta för den skarpa workern medan testet körde.
--      Villkoret för parkerade uppdrag ligger nu i zeus_parkerat_klart, som
--      claim och självtestet använder; självtestet rör inte agent_workers.
--
-- Bara nya versioner av funktioner; inga data tas bort eller skrivs över.
-- Självtestet zeus_selftest_mandatregel_rattelser ligger i 100.

create or replace function zeus_regel_matchar(p_handling text, p_varde text, p_prefix text)
returns boolean language sql immutable set search_path = public as $$
  select case p_handling
    when 'run_shell' then p_varde = p_prefix or starts_with(p_varde, p_prefix || ' ')
    when 'write_file' then right(p_prefix, 1) = '/' and starts_with(p_varde, p_prefix)
    else false end
$$;

-- 093:s beslut, med bokstavlig matchning och låst regel.
create or replace function zeus_regel_besluta(p_task uuid, p_handling text, p_input jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks;
  v_projekt uuid;
  v_omfattas boolean := false;
  v_varde text;
  r zeus_mandatregler;
  v_skal text[] := '{}';
  v_tillat boolean := false;
  v_regel zeus_mandatregler;
  v_vald uuid;
  p text;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren frågar mandatreglerna';
  end if;
  select * into t from agent_tasks where id = p_task;
  if not found or t.status not in ('claimed', 'running', 'waiting_approval') then
    raise exception 'zeus_spärr: beslutet gäller ett pågående uppdrag';
  end if;
  v_varde := btrim(coalesce(p_input ->> case p_handling when 'run_shell' then 'command' else 'path' end, ''));

  if t.projekt_id is not null then
    v_projekt := t.projekt_id;
    v_omfattas := exists (select 1 from board_projects b join zeus_projektmandat m on m.project_id = b.id
                          where b.id = v_projekt and b.status = 'aktiv');
    if not v_omfattas then v_skal := array_append(v_skal, 'projektet är inte aktivt eller saknar mandat'); end if;
  elsif t.bygg_godkannande_id is not null and t.source = 'bygge' then
    v_omfattas := exists (select 1 from zeus_bygggodkannanden where id = t.bygg_godkannande_id and status = 'giltig');
    if not v_omfattas then v_skal := array_append(v_skal, 'byggets godkännande är inte giltigt'); end if;
  else
    v_skal := array_append(v_skal, 'uppdraget omfattas inte av mandatregler (bara projektuppdrag och godkända byggen)');
  end if;

  if v_omfattas then
    if p_handling is null or p_handling not in ('run_shell', 'write_file') then
      v_skal := array_append(v_skal, 'ingen regel kan gälla ' || coalesce(p_handling, 'okänd handling'));
    elsif v_varde = '' or length(v_varde) > 1000 then
      v_skal := array_append(v_skal, 'åtgärden saknar kommando eller sökväg');
    elsif p_handling = 'run_shell' and v_varde ~ '[;&|<>`$\n\r]|\.\.' then
      v_skal := array_append(v_skal, 'kedjade kommandon, omdirigering, variabler och .. godkänns aldrig av en regel');
    elsif p_handling = 'write_file' and v_varde ~ '(^/|^[A-Za-z]:|\.\.|\\)' then
      v_skal := array_append(v_skal, 'sökvägen ska vara relativ till arbetskopian, utan ..');
    else
      -- Första aktiva regeln (äldst först) med ett bokstavligt matchande prefix.
      for r in select * from zeus_mandatregler
               where aktiv and handling = p_handling and project_id is not distinct from v_projekt
               order by created_at, id loop
        for p in select jsonb_array_elements_text(r.villkor -> 'prefix') loop
          if zeus_regel_matchar(p_handling, v_varde, p) then
            v_vald := r.id;
            exit;
          end if;
        end loop;
        exit when v_vald is not null;
      end loop;
      if v_vald is not null then
        -- Låset håller taket vid samtidiga anrop; regeln kan ha stängts medan vi väntade.
        select * into v_regel from zeus_mandatregler where id = v_vald for update;
      end if;
      if v_vald is null then
        v_skal := array_append(v_skal, 'ingen aktiv regel matchar');
      elsif not v_regel.aktiv then
        v_skal := array_append(v_skal, 'regeln stängdes medan beslutet väntade');
      elsif (select count(*) from zeus_beslutslogg where regel_id = v_regel.id and tillat
             and created_at > now() - interval '1 day') >= v_regel.tak_per_dygn then
        v_skal := array_append(v_skal, 'regelns tak på ' || v_regel.tak_per_dygn || ' per dygn är nått');
      else
        v_tillat := true;
        v_skal := array_append(v_skal, 'regel version ' || v_regel.version || ': ' || v_regel.motivering);
      end if;
    end if;
  end if;

  perform set_config('zeus.regel_fn', '1', true);
  insert into zeus_beslutslogg (task_id, project_id, handling, input, tillat, regel_id, regel_version, skal)
  values (p_task, v_projekt, coalesce(p_handling, '?'), jsonb_build_object('varde', zeus_regel_maskera(v_varde)),
          v_tillat, case when v_tillat then v_regel.id end, case when v_tillat then v_regel.version end, v_skal);
  perform set_config('zeus.regel_fn', '', true);
  return jsonb_build_object('tillat', v_tillat, 'regel_id', case when v_tillat then v_regel.id end, 'skal', to_jsonb(v_skal));
end $$;

-- 095:s villkor för ett parkerat uppdrag, i en egen funktion.
create or replace function zeus_parkerat_klart(p_task uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from agent_tasks t where t.id = p_task and t.status = 'waiting_approval' and t.claimed_by is null)
     and not exists (select 1 from agent_approvals a where a.task_id = p_task and a.status = 'pending'
                     and (a.deadline is null or a.deadline > now()))
$$;

-- 095:s claim, med villkoret ovan.
create or replace function claim_next_task_ws(p_worker_id uuid, p_workspaces text[])
returns setof agent_tasks
language plpgsql security definer set search_path = public as $$
declare
  v_task agent_tasks;
begin
  if p_workspaces is null or cardinality(p_workspaces) = 0 then
    raise exception 'zeus_spärr: exekveraren måste ange sina arbetsytor';
  end if;
  if not exists (select 1 from agent_workers where id = p_worker_id and enabled) then
    return;
  end if;
  if exists (select 1 from agent_workers
             where id <> p_worker_id and enabled
               and last_seen_at > now() - interval '2 minutes') then
    raise exception 'zeus_spärr: en annan exekverare är igång; det får bara finnas en';
  end if;
  if not zeus_exekverare_las_ta(p_worker_id) then
    raise exception 'zeus_spärr: en annan exekverare håller låset';
  end if;

  select t.* into v_task
  from agent_tasks t
  join zeus_workspaces w on w.id = t.workspace_id
  where (t.status = 'pending' or zeus_parkerat_klart(t.id))
    and (t.nasta_forsok_at is null or t.nasta_forsok_at <= now())
    and w.slug = any(p_workspaces)
    and w.status = 'aktiv'
    and not (t.rad_roll is not distinct from 'domare' and zeus_rad_domaren_vantar(t.rad_id))
    and not (t.rad_roll is not distinct from 'board' and zeus_rad_board_vantar(t.rad_id))
  order by t.created_at
  limit 1
  for update of t skip locked;

  if not found then
    return;
  end if;

  update agent_approvals set status = 'expired', decided_at = now()
   where task_id = v_task.id and status = 'pending' and deadline is not null and deadline <= now();
  update agent_tasks
  set status = 'claimed', claimed_by = p_worker_id, claimed_at = now()
  where id = v_task.id;

  return query select * from agent_tasks where id = v_task.id;
end $$;

-- 096:s självtest, utan agent_workers och utan claim: villkoret prövas direkt.
create or replace function zeus_selftest_godkannanden()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  agent_claims text := '{"role":"service_role"}';
  h1 text := repeat('a', 64);
  h2 text := repeat('b', 64);
  msg text;
  svar jsonb;
  tid uuid;
  g1 uuid;
begin
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into agent_tasks (goal, workspace_id, source, status)
    values ('[TEXTLÄGE] RESEARCH självtest godkännande', (select id from zeus_workspaces where slug = 'zeus'), 'manual', 'running')
    returning id into tid;
    perform set_config('request.jwt.claims', agent_claims, true);
    svar := zeus_godkannande_begar(tid, 'run_shell', 'npm test', h1);
    g1 := (svar ->> 'id')::uuid;
    if (svar ->> 'ny')::boolean is not true or (select deadline from agent_approvals where id = g1) <= now() + interval '23 hours' then
      msg := 'den första frågan saknar tidsgräns: ' || svar::text;
    elsif (zeus_godkannande_begar(tid, 'run_shell', 'npm test', h1) ->> 'id')::uuid <> g1 then
      msg := 'samma åtgärd gav en ny fråga';
    elsif (zeus_godkannande_begar(tid, 'write_file', 'x', h2) ->> 'ny')::boolean is not true then
      msg := 'en annan åtgärd fick ingen egen fråga';
    end if;
    if msg is null then
      perform zeus_godkannande_parkera(tid);
      if (select claimed_by from agent_tasks where id = tid) is not null then msg := 'parkeringen släppte inte uppdraget'; end if;
      if msg is null and zeus_parkerat_klart(tid) then msg := 'ett uppdrag med väntande frågor kunde tas'; end if;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', '', true);
      update agent_approvals set status = 'approved', decided_at = now() where task_id = tid and atgard_hash = h1;
      if zeus_parkerat_klart(tid) then msg := 'en fråga väntar kvar men uppdraget kunde tas'; end if;
      update agent_approvals set status = 'rejected', decided_at = now() where task_id = tid and atgard_hash = h2;
      if msg is null and not zeus_parkerat_klart(tid) then msg := 'det besvarade uppdraget kunde inte tas'; end if;
    end if;
    if msg is null then
      update agent_tasks set status = 'running' where id = tid;
      perform set_config('request.jwt.claims', agent_claims, true);
      if zeus_godkannande_begar(tid, 'run_shell', 'npm test', h1) ->> 'status' <> 'approved'
         or zeus_godkannande_begar(tid, 'write_file', 'x', h2) ->> 'status' <> 'rejected' then
        msg := 'beslutet användes inte igen';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'godkännanden: samma åtgärd en fråga, parkering släpper uppdraget, beslutet används igen';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into agent_tasks (goal, workspace_id, source, status)
    values ('[TEXTLÄGE] RESEARCH självtest tidsgräns', (select id from zeus_workspaces where slug = 'zeus'), 'manual', 'running')
    returning id into tid;
    perform set_config('request.jwt.claims', agent_claims, true);
    g1 := (zeus_godkannande_begar(tid, 'run_shell', 'npm test', h1) ->> 'id')::uuid;
    perform zeus_godkannande_parkera(tid);
    perform set_config('request.jwt.claims', '', true);
    update agent_approvals set deadline = now() - interval '1 minute' where id = g1;
    if not zeus_parkerat_klart(tid) then msg := 'en utgången fråga släppte inte uppdraget'; end if;
    if msg is null then
      update agent_tasks set status = 'running' where id = tid;
      perform set_config('request.jwt.claims', agent_claims, true);
      svar := zeus_godkannande_begar(tid, 'run_shell', 'npm test', h1);
      if (svar ->> 'ny')::boolean is not true
         or (select status from agent_approvals where id = g1) <> 'expired' then
        msg := 'efter en utgången fråga ställdes ingen ny: ' || coalesce(svar::text,'-') || ' g1 ' || coalesce((select status from agent_approvals where id = g1),'-');
      end if;
    end if;
    if msg is null then
      update agent_approvals set status = 'rejected', decided_at = now() where task_id = tid and status = 'pending';
      begin
        perform zeus_godkannande_parkera(tid);
        msg := 'ett uppdrag utan väntande fråga parkerades';
      exception when others then if sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'tidsgräns: en utgången fråga är ett nej och släpper uppdraget; parkering kräver en väntande fråga';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'rättigheter och claim: bara exekveraren begär och parkerar; claim använder villkoret';
  ok := has_function_privilege('service_role', 'zeus_godkannande_begar(uuid,text,text,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_godkannande_begar(uuid,text,text,text)', 'execute')
    and not has_function_privilege('anon', 'zeus_godkannande_parkera(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_godkannande_parkera(uuid)', 'execute')
    and pg_get_functiondef('claim_next_task_ws(uuid, text[])'::regprocedure) like '%zeus_parkerat_klart(t.id)%'
    and pg_get_functiondef('claim_next_task_ws(uuid, text[])'::regprocedure) like '%zeus_rad_domaren_vantar(t.rad_id)%';
  detalj := case when ok then 'ok' else 'en rättighet är öppen eller claim saknar villkoret' end; return next;
end $$;

revoke execute on function zeus_regel_matchar(text, text, text) from public, anon, authenticated, service_role;
revoke execute on function zeus_regel_besluta(uuid, text, jsonb) from public, anon, authenticated;
grant execute on function zeus_regel_besluta(uuid, text, jsonb) to service_role;
revoke execute on function zeus_parkerat_klart(uuid) from public, anon, authenticated, service_role;
revoke execute on function claim_next_task_ws(uuid, text[]) from public, anon, authenticated;
grant execute on function claim_next_task_ws(uuid, text[]) to service_role;
revoke execute on function zeus_selftest_godkannanden() from public, anon, authenticated;
grant execute on function zeus_selftest_godkannanden() to service_role;
