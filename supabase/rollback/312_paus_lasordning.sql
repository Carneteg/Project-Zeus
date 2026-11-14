-- Återställning av 312: zeus_projekt_paus_slutfor blir 210:s version ordagrant (pausraden låses före projektets rad),
-- med samma rättigheter, och självtestet tas bort. Inga rader ändras.
-- Den installerade källan kontrolleras först (md5 av prosrc): är den 312:s ersätts den med 210:s; är den redan 210:s
-- görs ingen ersättning; annars stannar återställningen och ingenting ändras. Efteråt kontrolleras att källan är 210:s.

do $ater312$
declare
  v text;
  v_gammal text := $gammal312$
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
$gammal312$;
begin
  select md5(prosrc) into v from pg_proc where oid = 'zeus_projekt_paus_slutfor(uuid)'::regprocedure;
  if v = '803feaaccdd5060e7895ff85ea20fefc' then
    raise notice 'återställning 312: zeus_projekt_paus_slutfor är redan 210:s version (md5 %). Ingen ersättning.', v;
    return;
  end if;
  if v is distinct from 'dadd07a1cf6940b5ff8e4e6f5cc0f75a' then
    raise exception 'återställning 312: zeus_projekt_paus_slutfor har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
  execute v_gammal;
end $ater312$;
revoke all on function zeus_projekt_paus_slutfor(uuid) from public, anon, authenticated, service_role;

drop function if exists zeus_selftest_paus_lasordning_312();

do $efter312$
begin
  if (select md5(prosrc) from pg_proc where oid = 'zeus_projekt_paus_slutfor(uuid)'::regprocedure) <> '803feaaccdd5060e7895ff85ea20fefc' then
    raise exception 'återställning 312: zeus_projekt_paus_slutfor är inte 210:s version';
  end if;
end $efter312$;
