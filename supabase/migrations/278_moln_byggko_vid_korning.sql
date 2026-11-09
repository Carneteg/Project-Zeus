-- 278: Lediga byggplatser får prövas när kontrollkön väntar på en annan körning.
-- Ägaruppdrag #688, samordning #143. Endast isolerad utveckling godkänd.
-- Ingen ny kö, dispatchväg, inställning eller behörighet. 4/2-gränser, filkonflikter,
-- kontrollplanets ensamhet och global budget kontrolleras av befintliga funktioner.
-- Befintliga migrationer skrivs inte om. Ingen produktionsinstallation här.
-- Låsordning: schedulerlås -> orderrad -> global budget i byggvägen.
-- En tävling som uppstår efter förkontrollen får konservativt vänta till nästa svep.

DO $krav$
BEGIN
  IF to_regprocedure('public.zeus_moln_begar_bygge_intern()') IS NULL
     OR to_regprocedure('public.zeus_budget_globalt_lasa()') IS NULL THEN
    RAISE EXCEPTION '278 kräver befintlig byggbegäran och global budgetgrind (252)';
  END IF;
END $krav$;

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
  -- 278: Pröva byggkön FÖRE budgetlåset. Bygghjälparen tar orderns radlås
  -- före budgetlåset; ett anrop efter budgetlåset skulle invertera den ordningen.
  -- Den befintliga bygggrinden avgör ensam om ett oberoende bygge får starta.
  if zeus_moln_hinder() = 'korning_pagar' then
    return zeus_moln_begar_bygge_intern();
  end if;
  perform zeus_budget_globalt_lasa();  -- 252
  -- Obligatorisk ny kontroll efter låset: förkontrollen ger inget startmandat.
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

