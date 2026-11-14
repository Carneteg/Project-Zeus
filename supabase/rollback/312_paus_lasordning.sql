-- Återställning av 312: zeus_projekt_paus_slutfor blir 210:s version ordagrant (pausraden låses före projektets rad),
-- med samma rättigheter, och självtestet tas bort. Inga rader ändras. Efteråt kontrolleras att källan är 210:s (md5).

create or replace function zeus_projekt_paus_slutfor(p_projekt uuid)
returns text language plpgsql security definer set search_path = public as $$
declare
  z zeus_projekt_paus;
begin
  select * into z from zeus_projekt_paus where project_id = p_projekt for update;
  if z.lage is distinct from 'pausar' then
    return z.lage;
  end if;
  if zeus_projekt_pagar(p_projekt) then
    return 'pausar';
  end if;
  update board_projects set status = 'pausad' where id = p_projekt and status = 'aktiv';
  perform set_config('zeus.paus_fn', '1', true);
  update zeus_projekt_paus set lage = 'pausad', pausad_at = now() where project_id = p_projekt;
  perform set_config('zeus.paus_fn', '', true);
  perform zeus_overstyrning_kvitto(z.overstyrning_id, jsonb_build_object(
    'status', 'pausad', 'pausad_at', now(),
    'checkpoint', (select jsonb_build_object('order_id', o.id, 'del_nr', o.del_nr, 'status', o.status)
                     from zeus_byggorder o where o.project_id = p_projekt order by o.uppdaterad_at desc, o.created_at desc limit 1)));
  insert into agent_events (event_type, data)
  values ('projekt_pausat_checkpoint', jsonb_build_object('project_id', p_projekt, 'overstyrning', z.overstyrning_id));
  return 'pausad';
end $$;
revoke all on function zeus_projekt_paus_slutfor(uuid) from public, anon, authenticated, service_role;

drop function if exists zeus_selftest_paus_lasordning_312();

do $efter312$
begin
  if (select md5(prosrc) from pg_proc where oid = 'zeus_projekt_paus_slutfor(uuid)'::regprocedure) <> '803feaaccdd5060e7895ff85ea20fefc' then
    raise exception 'återställning 312: zeus_projekt_paus_slutfor är inte 210:s version';
  end if;
end $efter312$;
