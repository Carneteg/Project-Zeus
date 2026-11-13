-- Återställning av 307: zeus_projekt_pausa blir 081:s version ordagrant (samma rättigheter), självtestet tas bort.
-- Rader som 307 har skrivit i zeus_projekt_paus står kvar som historik. 081:s återstart läser dem inte; ett projekt
-- med status aktiv räknas inte som pausat av zeus_projekt_pausar (210) även om raden står kvar som pausad.

create or replace function zeus_projekt_pausa(p_projekt uuid, p_pausa boolean)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  st text;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren pausar eller återstartar ett projekt';
  end if;
  select status into st from board_projects where id = p_projekt for update;
  if not found or not exists (select 1 from zeus_projektmandat where project_id = p_projekt) then
    raise exception 'zeus_spärr: projektet finns inte eller har inget mandat';
  end if;
  if (p_pausa and st <> 'aktiv') or (not p_pausa and st <> 'pausad') then
    raise exception 'zeus_spärr: projektet kan inte % nu', case when p_pausa then 'pausas' else 'återstartas' end;
  end if;
  update board_projects set status = case when p_pausa then 'pausad' else 'aktiv' end where id = p_projekt;
  if p_pausa then
    update agent_tasks set status = 'cancelled' where projekt_id = p_projekt and status = 'pending';
  end if;
  return jsonb_build_object('project_id', p_projekt, 'status', case when p_pausa then 'pausad' else 'aktiv' end);
end $$;
revoke execute on function zeus_projekt_pausa(uuid, boolean) from public, anon, service_role;
grant execute on function zeus_projekt_pausa(uuid, boolean) to authenticated;

drop function if exists zeus_selftest_aterstart_fas_307();

do $efter307$
begin
  if (select md5(prosrc) from pg_proc where oid = 'zeus_projekt_pausa(uuid,boolean)'::regprocedure) <> 'b50e1af9a1a4bbf80d859f90403ea813' then
    raise exception 'återställning 307: zeus_projekt_pausa är inte 081:s version';
  end if;
end $efter307$;
