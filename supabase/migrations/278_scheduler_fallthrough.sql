-- 278: continue the existing build queue when a queued control-plane task
-- cannot start because a run already exists. Owner decision2026-11-09.
-- Bounded preference after a control run and correction to252's blocked branch; no new queue, no
-- activation and no changed capacity/budget/claim/resource/executor guards.
-- Control/build coexistence still requires separate worker-isolation proof.
-- This migration does not claim full M3 or live M6 acceptance.

create or replace function zeus_moln_begar_intern()
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_hinder text;
  v_task agent_tasks;
  v_id uuid;
begin
  -- Ett byggordersuppdrag som just skapas (zeus_byggorder_uppdrag) begär inget själv.
  if coalesce(current_setting('zeus.moln_bygge_uppdrag', true), '') = '1' then
    return null;
  end if;
  -- Ett lås per transaktion: två samtidiga begäranden ger aldrig två rader.
  perform pg_advisory_xact_lock(hashtext('zeus_moln_begar'));
  select * into v_task from agent_tasks where id = zeus_moln_nasta_uppdrag();
  if not found then
    return zeus_moln_begar_bygge_intern();
  end if;
  -- Inspect eligibility before taking the budget lock: the existing builder
  -- takes its order row first and the same budget lock afterwards. Calling it
  -- with the budget already held would introduce an inverted lock order.
  v_hinder := zeus_moln_hinder();
  if v_hinder = 'korning_pagar' then
    -- A queued blocked control task cannot starve other existing builds.
    return zeus_moln_begar_bygge_intern();
  end if;
  -- After a control request, try the existing guarded build queue once at an
  -- idle boundary. A missing/blocked build does not prevent runnable control.
  if v_hinder is null and exists (select 1 from
       (select byggorder_id from zeus_moln_korningar order by begard_at desc,id desc limit 1) latest
       where latest.byggorder_id is null) then
    v_id := zeus_moln_begar_bygge_intern();
    if v_id is not null then return v_id; end if;
  end if;
  --252's final check remains under the global budget lock, directly before
  -- its reservation. A changed state stops safely; never fall through to an
  -- order-row lock after taking the budget lock.
  perform zeus_budget_globalt_lasa();  -- 252
  v_hinder := zeus_moln_hinder();
  if v_hinder is not null then
    if v_hinder not in ('molnet_av', 'korning_pagar') then
      perform zeus_moln_logga('moln_begaran_nekad', jsonb_build_object('orsak', v_hinder));
    end if;
    return null;
  end if;
  perform set_config('zeus.moln_korning_fn', '1', true);
  insert into zeus_moln_korningar (task_id, forsok) values (v_task.id, v_task.forsok) returning id into v_id;
  perform set_config('zeus.moln_korning_fn', '', true);
  insert into agent_events (task_id, event_type, data)
  values (v_task.id, 'moln_begard', jsonb_build_object('korning_id', v_id));
  perform zeus_moln_dispatch(v_id);
  return v_id;
end $$;
revoke all on function zeus_moln_begar_intern() from public, anon, authenticated, service_role;
