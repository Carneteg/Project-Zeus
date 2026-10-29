-- 174: ett uppdrag som ägaren kör igen från felkön kan begäras i molnet igen.
--
-- zeus_felko_atgard(..., 'kor_igen') (042) nollställer forsok till 0. Urvalet i 172
-- (zeus_moln_nasta_uppdrag) hoppar över ett uppdrag som redan har en molnkörning med samma forsok,
-- utom när orsaken går att försöka om (start_uteblev med flera). Ett uppdrag som hade körts i molnet
-- på försök 0 och sedan gick till felkön blev därför aldrig valt igen efter Kör igen: det stod som
-- pending utan att molnet begärde det. Upptäckt 2026-10-28 16:10 UTC för fem Råd-uppdrag som kördes
-- igen 15:48 efter rättningarna i #301 och 173.
--
-- Rättning: en molnkörning som begärdes före ägarens senaste Kör igen räknas inte. Ägarens åtgärd
-- loggas alltid som agent_events 'felko_kor_igen' i samma transaktion som nollställningen (042), så
-- händelsen är en säker gräns. Allt annat i urvalet är oförändrat. Ett litet delindex gör att svepet
-- (varje minut) inte läser hela agent_events.

create index if not exists agent_events_felko_kor_igen on agent_events (task_id, created_at)
  where event_type = 'felko_kor_igen';

create or replace function zeus_moln_nasta_uppdrag()
returns uuid language sql stable security definer set search_path = public as $$
  select t.id
  from agent_tasks t
  join zeus_workspaces w on w.id = t.workspace_id
  cross join lateral (select id from agent_workers where name = 'zeus-cloud' and enabled limit 1) x
  where (t.status = 'pending' or zeus_parkerat_klart(t.id))
    and not coalesce(t.i_felko, false)
    and (t.nasta_forsok_at is null or t.nasta_forsok_at <= now())
    and w.slug = 'zeus'
    and w.status = 'aktiv'
    and not (t.rad_roll is not distinct from 'domare' and zeus_rad_domaren_vantar(t.rad_id))
    and not (t.rad_roll is not distinct from 'board' and zeus_rad_board_vantar(t.rad_id))
    and not (t.vantar_pa is not null and zeus_uppdrag_vantar(t.id))
    and not zeus_uppdrag_formaga_saknas(t.source, t.bygg_godkannande_id is not null or t.projekt_id is not null, x.id)
    and (zeus_parkerat_klart(t.id)
         or not exists (select 1 from zeus_moln_korningar k
                         where k.task_id = t.id and k.forsok = t.forsok and not zeus_moln_omforsokbar(k.orsak)
                           and k.begard_at > coalesce((select max(e.created_at) from agent_events e
                                                        where e.task_id = t.id and e.event_type = 'felko_kor_igen'),
                                                       '-infinity'::timestamptz)))
  order by t.created_at
  limit 1
$$;
revoke all on function zeus_moln_nasta_uppdrag() from public, anon, authenticated, service_role;

-- ================================================================ självtest

-- Hjälp för självtestet: en avslutad, misslyckad molnkörning som går den vanliga vägen
-- begard -> startad -> misslyckad genom vakten i 172 (inget tas förbi den).
create or replace function zeus_prov174_misslyckad(p_task uuid, p_begard timestamptz)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_k uuid;
begin
  perform set_config('zeus.moln_korning_fn', '1', true);
  insert into zeus_moln_korningar (task_id, forsok, begard_at)
  values (p_task, (select forsok from agent_tasks where id = p_task), p_begard) returning id into v_k;
  update zeus_moln_korningar set status = 'startad', github_run_id = 1, startad_at = p_begard where id = v_k;
  update zeus_moln_korningar set status = 'misslyckad', klar_at = p_begard, sekunder = 60, ore_per_minut = 8,
                                 kostnad_sek = 0.08, orsak = 'runtime_fel' where id = v_k;
  perform set_config('zeus.moln_korning_fn', '', true);
  return v_k;
end $$;
revoke all on function zeus_prov174_misslyckad(uuid, timestamptz) from public, anon, authenticated, service_role;

-- Kör: select * from zeus_selftest_moln_kor_igen();  Allt rullas tillbaka.
create or replace function zeus_selftest_moln_kor_igen()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  v_ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  v_moln uuid;
  v_task uuid;
  v_ut uuid;
  v_k uuid;
  msg text;
begin
  -- Utgångsläge: bara självtestets uppdrag kan väljas (äldst), molnexekveraren finns och är på.
  -- Som i 172: inget anrop till GitHub, och exekverare.molnet av i transaktionen, så att triggern
  -- zeus_moln_uppdrag_vantar inte beställer en körning för självtestets uppdrag (urvalet prövas direkt).
  perform set_config('zeus.moln_dispatch_av', '1', true);
  update zeus_installningar set varde = 'false' where nyckel = 'exekverare.molnet';
  perform set_config('request.jwt.claims', '', true);
  select id into v_moln from agent_workers where name = 'zeus-cloud';
  if v_moln is null then
    insert into agent_workers (name, enabled, capabilities) values ('zeus-cloud', true, array['board', 'cloud'])
    returning id into v_moln;
  else
    update agent_workers set enabled = true where id = v_moln;
  end if;
  insert into agent_tasks (goal, workspace_id, created_at) values ('[TEXTLÄGE] självtest 174', v_ws, '2000-01-01')
  returning id into v_task;

  -- 1. Utan tidigare molnkörning väljs uppdraget (som förut).
  v_ut := zeus_moln_nasta_uppdrag();
  test := 'ett nytt uppdrag väljs'; ok := v_ut = v_task;
  detalj := case when ok then null else 'fick ' || coalesce(v_ut::text, 'inget') end; return next;

  -- 2. En misslyckad molnkörning på samma försök spärrar (som förut i 172). Uppdraget har gått till
  --    felkön och står failed, så Kör igen går att pröva i steg 3.
  v_k := zeus_prov174_misslyckad(v_task, now() - interval '2 hours');
  perform set_config('zeus.uppdrag_fn', '1', true);
  update agent_tasks set status = 'pending' where id = v_task;
  perform set_config('zeus.uppdrag_fn', '', true);
  v_ut := zeus_moln_nasta_uppdrag();
  test := 'misslyckad molnkörning på samma försök spärrar utan Kör igen';
  ok := v_ut is distinct from v_task;
  detalj := case when ok then null else 'uppdraget valdes ändå' end; return next;

  -- 3. Ägarens Kör igen (042) efter körningen gör uppdraget valbart igen.
  perform set_config('zeus.uppdrag_fn', '1', true);
  update agent_tasks set status = 'failed', i_felko = true, felko_at = now(), felko_orsak = 'självtest 174' where id = v_task;
  perform set_config('zeus.uppdrag_fn', '', true);
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_felko_atgard(v_task, 'kor_igen');
  exception when others then msg := sqlerrm;
  end;
  perform set_config('request.jwt.claims', '', true);
  v_ut := zeus_moln_nasta_uppdrag();
  test := 'efter ägarens Kör igen väljs uppdraget igen';
  ok := msg is null and v_ut = v_task;
  detalj := case when ok then null else coalesce(msg, 'fick ' || coalesce(v_ut::text, 'inget')) end; return next;

  -- 4. En ny misslyckad körning efter Kör igen spärrar igen: ingen oändlig omstart.
  v_k := zeus_prov174_misslyckad(v_task, now() + interval '1 second');
  v_ut := zeus_moln_nasta_uppdrag();
  test := 'en ny misslyckad körning efter Kör igen spärrar igen';
  ok := v_ut is distinct from v_task;
  detalj := case when ok then null else 'uppdraget valdes ändå' end; return next;

  raise exception 'zeus_selftest_rollback';
exception when others then
  if sqlerrm <> 'zeus_selftest_rollback' then
    test := 'självtestet avbröts'; ok := false; detalj := sqlerrm; return next;
  end if;
end $$;
revoke all on function zeus_selftest_moln_kor_igen() from public, anon, authenticated, service_role;
