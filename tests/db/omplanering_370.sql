-- Körs på den kastbara databasen med fixturen från stoppad_omplanering_367.sh.
begin;
do $$
declare
  stopped uuid;
  project uuid;
  provresultat jsonb;
begin
  select o.id, o.project_id into strict stopped, project from zeus_byggorder o
    join board_projects p on p.id = o.project_id
    where p.name = 'Polymorphic 367' and o.status = 'stoppad';
  insert into zeus_installningar(nyckel, varde, standard, typ, min, max, beskrivning)
  values ('bygge.plan_omforsok_max', '1', '3', 'heltal', 0, 5, 'Prov 370.')
  on conflict (nyckel) do update set varde = excluded.varde;
  insert into agent_events (event_type, data)
  values ('stopp367_fel', jsonb_build_object('del', 'lagg', 'order', stopped, 'project_id', project));
  if not zeus_tekniskt_omforsok_370(stopped) then
    raise exception 'Tak 1 tillät inget omförsök';
  end if;
  provresultat := zeus_stopp_omplanera_367(stopped);
  if provresultat ->> 'atgard' is distinct from 'omplanering' then
    raise exception 'Omförsöket lade inget uppdrag: %', provresultat;
  end if;
  if not exists (select 1 from agent_tasks where id = (provresultat ->> 'uppdrag')::uuid) then
    raise exception 'Planeringsuppdraget saknas';
  end if;
  if zeus_tekniskt_omforsok_370(stopped) then
    raise exception 'Ett pågående planeringsuppdrag spärrade inte omförsök';
  end if;
  raise notice '370: ett tekniskt fel gav ett nytt planeringsuppdrag med tak 1';
end $$;
rollback;

begin;
do $$
declare
  stopped uuid;
  project uuid;
  provresultat jsonb;
begin
  select o.id, o.project_id into strict stopped, project from zeus_byggorder o
    join board_projects p on p.id = o.project_id
    where p.name = 'Polymorphic 367' and o.status = 'stoppad';
  insert into zeus_installningar(nyckel, varde, standard, typ, min, max, beskrivning)
  values ('bygge.plan_omforsok_max', '1', '3', 'heltal', 0, 5, 'Prov 370.')
  on conflict (nyckel) do update set varde = excluded.varde;
  insert into agent_events (event_type, data)
  values ('stopp367_fel', jsonb_build_object('del', 'lagg', 'order', stopped, 'project_id', project));
  if not zeus_tekniskt_omforsok_370(stopped) then
    raise exception 'Tak 1 tillät inget omförsök';
  end if;
  insert into agent_events (event_type, data)
  values ('stopp367_fel', jsonb_build_object('del', 'lagg', 'order', stopped, 'project_id', project));
  provresultat := zeus_stopp_omplanera_367(stopped);
  if provresultat ->> 'atgard' is distinct from 'inget' then
    raise exception 'Tak 1 tillät fler försök: %', provresultat;
  end if;
end $$;
rollback;

begin;
do $$
declare
  stopped zeus_byggorder;
  sibling uuid;
  task uuid;
  decision uuid;
  proposal uuid;
  goal_result jsonb;
  owner_claims constant text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  parts constant jsonb := '[{"nr":1,"titel":"Skelett utan CI","mal":"Minsta sida, första halvan av den stoppade delen.","klart_nar":["sidan svarar"],"sokvagar":["ett/a"],"uppskattad_sek":5,"klass":"koda-liten"},{"nr":2,"titel":"CI för skelettet","mal":"CI, andra halvan av den stoppade delen.","klart_nar":["CI är grön"],"sokvagar":["ett/b"],"uppskattad_sek":5,"klass":"koda-liten"}]';
begin
  select o.* into strict stopped from zeus_byggorder o
    join board_projects p on p.id = o.project_id
    where p.name = 'Polymorphic 367' and o.status = 'stoppad';
  if not zeus_projekt_baslinje_godkand(stopped.project_id) then
    raise exception 'Fixturen saknar godkänd baslinje';
  end if;
  perform set_config('zeus.modellbudget_prov', '1', true);
  perform set_config('zeus.moln_dispatch_av', '1', true);
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status, klass)
  values (stopped.plan_id, stopped.project_id, 2, 'Pågående syskon', 'Oberoende ändring.', array['CI'], array['tva/a'], 10, 'byggs', 'koda-liten')
  returning id into sibling;
  perform set_config('zeus.byggorder_fn', '', true);
  goal_result := zeus_stopp_omplanera_367(stopped.id);
  if goal_result ->> 'atgard' is distinct from 'omplanering' then
    raise exception 'Pågående syskon hindrade omplaneringen: %', goal_result;
  end if;
  task := (goal_result ->> 'uppdrag')::uuid;
  update agent_tasks set status = 'completed', result = 'Motivering. ```json ' ||
    jsonb_build_object('motivering', 'Den stoppade delen delas upp i två.', 'delar', parts)::text || ' ```'
    where id = task;
  select id into strict proposal from zeus_byggplaner where foreslagen_av_task = task;
  select id into strict decision from zeus_agarbeslut where byggplan_id = proposal and status = 'vantar';
  perform set_config('request.jwt.claims', owner_claims, true);
  update zeus_agarbeslut set status = 'ja', besvarad_at = now() where id = decision;
  if not exists (select 1 from zeus_agarbeslut where id = decision and status = 'ja' and besvarad_at is not null)
     or not exists (select 1 from zeus_byggorder where id = sibling and status = 'byggs') then
    raise exception 'Beslutet eller det aktiva syskonet ändrades';
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = 'underkand' where id = sibling;
  perform set_config('zeus.byggorder_fn', '', true);
  perform zeus_stoppvakt();
  if not exists (select 1 from zeus_agarbeslut where id = decision and status = 'verkstalld')
     or not exists (select 1 from zeus_byggplaner where id = proposal and status = 'godkand') then
    raise exception 'Samma beslut kunde inte verkställas efter att syskonet avslutats';
  end if;
  raise notice '370: syskonet byggde vidare och samma beslut verkställdes efter avslutat bygge';
end $$;
rollback;

-- Körs på den kastbara databasen med fixturen från stoppad_omplanering_367.sh.
begin;
do $$
declare
  stopped uuid;
  project uuid;
  provresultat jsonb;
begin
  select o.id, o.project_id into strict stopped, project from zeus_byggorder o
    join board_projects p on p.id = o.project_id
    where p.name = 'Polymorphic 367' and o.status = 'stoppad';
  insert into zeus_installningar(nyckel, varde, standard, typ, min, max, beskrivning)
  values ('bygge.plan_omforsok_max', '1', '3', 'heltal', 0, 5, 'Prov 370.')
  on conflict (nyckel) do update set varde = excluded.varde;
  insert into agent_events (event_type, data)
  values ('stopp367_fel', jsonb_build_object('del', 'lagg', 'order', stopped, 'project_id', project));
  update agent_events set created_at = now() - interval '25 hours'
   where event_type = 'stopp367_fel' and data ->> 'order' = stopped::text;
  if zeus_stopp_omplanerbar_367(stopped) is not null then
    raise exception 'Ett gammalt tekniskt fel blockerade omplaneringen';
  end if;
  provresultat := zeus_stopp_omplanera_367(stopped);
  if provresultat ->> 'atgard' is distinct from 'omplanering' then
    raise exception 'Omförsöket lade inget uppdrag: %', provresultat;
  end if;
  if not exists (select 1 from agent_tasks where id = (provresultat ->> 'uppdrag')::uuid) then
    raise exception 'Planeringsuppdraget saknas';
  end if;
  if zeus_tekniskt_omforsok_370(stopped) then
    raise exception 'Ett pågående planeringsuppdrag spärrade inte omförsök';
  end if;
  raise notice '370: ett äldre fel hindrade inte ett nytt planeringsuppdrag';
end $$;
rollback;
