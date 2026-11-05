-- 222: ett ja på en modellbudget-fråga (201) går att verkställa (Tobias 2026-11-05: "ja bygg 222").
--
-- 201 frågar ägaren när ingen modell ryms i en byggorders budget ("Claude höjer orderns budget så att den
-- billigaste lämpliga modellen ryms och kör ordern igen"). Spärren i 185 tillåter bara Zeus funktioner att
-- ändra en byggorder, och det fanns ingen som höjer budgeten. Timpasset 2026-11-05 08:47 fick därför
-- markera två ja som misslyckade (order 26af6684).
--
-- 1. zeus_byggorder_budget_hoj(p_order, p_belopp, p_beslut): bara den som verkställer (service_role eller
--    SQL-editorn, samma regel som zeus_agarbeslut_verkstall i 183). Höjer en planerad orders budget till
--    p_belopp och verkställer ägarens ja i samma transaktion. Spärrar:
--    - ja:et finns, har status ja, kommer från 201 (fragat_av modellbudget), gäller just den här ordern
--      (orderns id i förklaringen) och samma projekt;
--    - ordern är planerad och beloppet är högre än i dag;
--    - beloppet är högst bygge.order_max_sek (212, 100 kr);
--    - det nya beloppet ryms i cellens återstående byggbudget (zeus_byggplan_kvar, 212). En planerad order
--      utan uppdrag är inte reserverad, så hela beloppet räknas; har ordern ett reserverat uppdrag räknas
--      dess budget redan i reservationen och dras av.
--    Händelsen byggorder_budget_hojd loggas. Modellvalet (zeus_byggorder_valj_auto, 201) väljer sedan som
--    vanligt vid nästa körning.
-- 2. zeus_selftest_budget_hoj_222(): 7 prov i en återrullad transaktion.
--
-- Ingen ny security definer som authenticated kan köra. Inga befintliga funktioner, tabeller eller rader ändras.

-- ================================================================ 1. funktionen

create or replace function zeus_byggorder_budget_hoj(p_order uuid, p_belopp numeric, p_beslut uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  b zeus_agarbeslut;
  v_max numeric := coalesce((zeus_installning('bygge.order_max_sek') #>> '{}')::numeric, 100);
  v_reserverat numeric := 0;
  v_kvar numeric;
  v_fran numeric;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara den som verkställer höjer en orders budget (222)';
  end if;
  select * into b from zeus_agarbeslut where id = p_beslut for update;
  if b.id is null then
    raise exception 'zeus_spärr: frågan finns inte';
  end if;
  if b.status <> 'ja' or b.verkstalld_at is not null then
    raise exception 'zeus_spärr: bara ett obesvarat ja verkställs (status %)', b.status;
  end if;
  if b.fragat_av is distinct from 'modellbudget' then
    raise exception 'zeus_spärr: frågan gäller inte en orders modellbudget (fragat_av %)', coalesce(b.fragat_av, 'saknas');
  end if;
  select * into o from zeus_byggorder where id = p_order for update;
  if o.id is null then
    raise exception 'zeus_spärr: ordern finns inte';
  end if;
  if position(o.id::text in coalesce(b.forklaring, '')) = 0 or b.project_id is distinct from o.project_id then
    raise exception 'zeus_spärr: ja:et gäller en annan order';
  end if;
  if o.status <> 'planerad' then
    raise exception 'zeus_spärr: bara en planerad order får ny budget (status %)', o.status;
  end if;
  if p_belopp is null or p_belopp <= o.budget_sek then
    raise exception 'zeus_spärr: budgeten höjs bara (i dag % kr)', o.budget_sek;
  end if;
  if p_belopp > v_max then
    raise exception 'zeus_spärr: högst % kr per order (bygge.order_max_sek)', v_max;
  end if;
  select coalesce(sum(t.budget_sek), 0) into v_reserverat from agent_tasks t
   where t.id = o.task_id and t.status in ('pending', 'claimed', 'running', 'waiting_approval');
  v_kvar := zeus_byggplan_kvar(o.project_id) + v_reserverat;
  if p_belopp > v_kvar then
    raise exception 'zeus_spärr: % kr ryms inte i cellens återstående byggbudget (% kr)', p_belopp, round(v_kvar, 2);
  end if;
  v_fran := o.budget_sek;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set budget_sek = p_belopp, uppdaterad_at = now() where id = o.id;
  perform set_config('zeus.byggorder_fn', '', true);
  insert into agent_events (event_type, data) values ('byggorder_budget_hojd',
    jsonb_build_object('order', o.id, 'fran', v_fran, 'till', p_belopp, 'beslut', b.id));
  perform zeus_agarbeslut_verkstall(b.id, 'verkstalld',
    'Orderns budget ' || v_fran || ' → ' || p_belopp || ' kr (222); modellvalet väljer vid nästa körning.');
  return jsonb_build_object('order', o.id, 'fran', v_fran, 'till', p_belopp);
end $$;

revoke all on function zeus_byggorder_budget_hoj(uuid, numeric, uuid) from public, anon, authenticated;
grant execute on function zeus_byggorder_budget_hoj(uuid, numeric, uuid) to service_role;

-- ================================================================ 2. självtest

-- Kör: select * from zeus_selftest_budget_hoj_222();  Allt rullas tillbaka.
create or replace function zeus_selftest_budget_hoj_222()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; ide uuid; p uuid; o uuid; ja uuid; ja2 uuid; nej uuid; annan uuid; fel text; msg text;
  resultat text[] := array[]::text[];
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('a'), 'sokvagar', jsonb_build_array('src/'), 'uppskattad_sek', 5));
begin
  msg := null;
  begin
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto', 'bygge.modellval_auto');
    update zeus_installningar set varde = '100' where nyckel = 'bygge.order_max_sek';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Budgethöjning självtest 222', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/222')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    -- Cellens byggbudget 60 kr: 40 kr ryms, 100 kr gör det inte.
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          60, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 222: en del.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    if o is null or (select status from zeus_byggorder where id = o) <> 'planerad' then
      raise exception 'provet fick ingen planerad order';
    end if;

    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, status, besvarad_at)
    values ('ovrigt', 'Selftest 222', 'Order ' || o || '. Kvar 5 kr.', 'Höj', 'Vänta', 'modellbudget', p, 'hog', 'ja', now())
    returning id into ja;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, status, besvarad_at)
    values ('ovrigt', 'Selftest 222 nej', 'Order ' || o || '.', 'Höj', 'Vänta', 'modellbudget', p, 'hog', 'nej', now())
    returning id into nej;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, status, besvarad_at)
    values ('ovrigt', 'Selftest 222 annan', 'Order ' || o || '.', 'Gör', 'Vänta', 'stoppvakt', p, 'hog', 'ja', now())
    returning id into annan;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, status, besvarad_at)
    values ('ovrigt', 'Selftest 222 fel order', 'Order ' || gen_random_uuid() || '.', 'Höj', 'Vänta', 'modellbudget', p, 'hog', 'ja', now())
    returning id into ja2;

    -- 2. nej och ett ja från en annan fråga nekas
    fel := null;
    begin perform zeus_byggorder_budget_hoj(o, 40, nej); exception when others then fel := sqlerrm; end;
    resultat := resultat || (case when fel like 'zeus_spärr: bara ett obesvarat ja%' then 'ok' else 'nej nekades inte: ' || coalesce(fel, 'lyckades') end);
    fel := null;
    begin perform zeus_byggorder_budget_hoj(o, 40, annan); exception when others then fel := sqlerrm; end;
    resultat[1] := case when resultat[1] = 'ok' and fel like 'zeus_spärr: frågan gäller inte%' then 'ok'
                        when resultat[1] <> 'ok' then resultat[1] else 'annan fragat_av nekades inte: ' || coalesce(fel, 'lyckades') end;
    -- 3. ett ja för en annan order nekas
    fel := null;
    begin perform zeus_byggorder_budget_hoj(o, 40, ja2); exception when others then fel := sqlerrm; end;
    resultat := resultat || (case when fel like 'zeus_spärr: ja:et gäller en annan order%' then 'ok' else coalesce(fel, 'lyckades') end);
    -- 5. över taket per order och en sänkning nekas
    fel := null;
    begin perform zeus_byggorder_budget_hoj(o, 101, ja); exception when others then fel := sqlerrm; end;
    resultat := resultat || (case when fel like 'zeus_spärr: högst 100 kr per order%' then 'ok' else 'över taket: ' || coalesce(fel, 'lyckades') end);
    fel := null;
    begin perform zeus_byggorder_budget_hoj(o, 4, ja); exception when others then fel := sqlerrm; end;
    resultat[3] := case when resultat[3] = 'ok' and fel like 'zeus_spärr: budgeten höjs bara%' then 'ok'
                        when resultat[3] <> 'ok' then resultat[3] else 'sänkning: ' || coalesce(fel, 'lyckades') end;
    -- 6. mer än cellens återstående budget nekas
    fel := null;
    begin perform zeus_byggorder_budget_hoj(o, 100, ja); exception when others then fel := sqlerrm; end;
    resultat := resultat || (case when fel like 'zeus_spärr: % ryms inte i cellens%' then 'ok' else 'över cellen: ' || coalesce(fel, 'lyckades') end);
    -- 1. giltigt ja höjer och verkställer
    fel := null;
    begin perform zeus_byggorder_budget_hoj(o, 40, ja); exception when others then fel := sqlerrm; end;
    resultat := resultat || (case when fel is null
                                   and (select budget_sek from zeus_byggorder where id = o) = 40
                                   and (select status from zeus_agarbeslut where id = ja) = 'verkstalld'
                                   and exists (select 1 from agent_events where event_type = 'byggorder_budget_hojd' and data ->> 'order' = o::text)
                                  then 'ok' else 'höjningen: ' || coalesce(fel, 'fel budget, status eller händelse') end);
    -- 7. samma ja en gång till nekas
    fel := null;
    begin perform zeus_byggorder_budget_hoj(o, 50, ja); exception when others then fel := sqlerrm; end;
    resultat := resultat || (case when fel like 'zeus_spärr: bara ett obesvarat ja%' then 'ok' else 'andra gången: ' || coalesce(fel, 'lyckades') end);
    -- 4. en order som inte är planerad nekas
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, status, besvarad_at)
    values ('ovrigt', 'Selftest 222 stoppad', 'Order ' || o || '.', 'Höj', 'Vänta', 'modellbudget', p, 'hog', 'ja', now())
    returning id into ja2;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'stoppad' where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    fel := null;
    begin perform zeus_byggorder_budget_hoj(o, 50, ja2); exception when others then fel := sqlerrm; end;
    resultat := resultat || (case when fel like 'zeus_spärr: bara en planerad order%' then 'ok' else 'stoppad order: ' || coalesce(fel, 'lyckades') end);
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  if msg is not null then
    test := 'uppställning'; ok := false; detalj := msg; return next; return;
  end if;
  test := 'nej och ja från en annan fråga nekas'; ok := resultat[1] = 'ok'; detalj := resultat[1]; return next;
  test := 'ja för en annan order nekas'; ok := resultat[2] = 'ok'; detalj := resultat[2]; return next;
  test := 'över 100 kr per order och sänkning nekas'; ok := resultat[3] = 'ok'; detalj := resultat[3]; return next;
  test := 'mer än cellens återstående byggbudget nekas'; ok := resultat[4] = 'ok'; detalj := resultat[4]; return next;
  test := 'giltigt ja höjer budgeten, verkställer ja:et och loggar'; ok := resultat[5] = 'ok'; detalj := resultat[5]; return next;
  test := 'samma ja verkställs inte två gånger'; ok := resultat[6] = 'ok'; detalj := resultat[6]; return next;
  test := 'en order som inte är planerad nekas'; ok := resultat[7] = 'ok'; detalj := resultat[7]; return next;
end $$;

revoke all on function zeus_selftest_budget_hoj_222() from public, anon, authenticated, service_role;
