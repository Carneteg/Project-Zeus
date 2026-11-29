-- 377: driftlikt prov av projektledaren i skuggläge (tests/db/projektledare_377.sh, i en kastbar kopia av kedjan med 377).
-- Elpriskollens form i drift 2026-11-29 (läst med SELECT): projektet är aktivt med en byggbudget, publicera i ett
-- mandattillägg, adressen i zeus_projektbyggen, en godkänd plan och en enda byggorder (del 1, PR 2) som står stoppad, och
-- ett öppet ärende om granskningshindret. Provet väcker projektledaren på projektets läge och visar att underlaget bär
-- den stoppade ordern, ärendet och leveranskvittot (376), att ett svar ur facit (P8: kalla_in_specialist) godkänns utan
-- att något verkställs, och att ett svar som beställer en byggorder godkänns av mandatkontrollen men inte lägger någon
-- order. Facitpunkterna själva prövas i skriptet. Skriver ut en rad per steg; ett fel avbryter med raise. Allt sker i
-- en transaktion som rullas tillbaka.
begin;
do $driftlik377$
declare
  agare constant text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  tjanst constant text := '{"role":"service_role"}';
  ws uuid; pid uuid; ide uuid; plan uuid; o1 uuid; r jsonb; t1 uuid; v text; d zeus_projektledare_beslut; n int;
  upp text := to_char((now() + interval '3 hours') at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"');
begin
  select id into ws from zeus_workspaces where slug = 'zeus';
  update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
  perform set_config('request.jwt.claims', agare, true);
  insert into board_projects (name, thesis, status, phase, next_action, slug)
  values ('Driftlik 377', 'Elpriskollens form.', 'aktiv', 'Bygge', 'Verifiera prisfunktionen i produktion.', 'driftlik377')
  returning id into pid;
  perform set_config('request.jwt.claims', '', true);
  insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
  values (ws, 'Driftlik 377', '{"sammanfattning":"Elpriskollens form."}'::jsonb, 'tobias', 'godkand', pid) returning id into ide;
  -- Byggbudget 0 här (081:s följd startar annars ett projektbygge); mandatet är basmandatet och ett tillägg med publicera.
  insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla)
  values (pid, ide, 0, 0, 0, '{}', 'Driftlik 377.', 'import');
  perform set_config('request.jwt.claims', agare, true);
  perform zeus_projektmandat_tillagg_lagg(pid, array['publicera'], 'Driftlik 377: publicera.');
  perform set_config('request.jwt.claims', '', true);
  insert into zeus_projektbyggen (project_id, slug, url, publicerad_at)
  values (pid, 'driftlik377', 'https://zeus-driftlik377.vercel.app', now() - interval '1 day');
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering)
  values (pid, 1, '[{"nr":1,"titel":"Del 1","mal":"Driftlik 377","klart_nar":["x"],"sokvagar":["index.html"],"budget_sek":10}]'::jsonb,
          10, repeat('e', 64), 'forslag', 'Driftlik 377.') returning id into plan;
  insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status, head_sha, pr_nummer, utfall)
  values (plan, pid, 1, 'Del 1', 'Driftlik 377: priserna på sidan.', array['x'], array['index.html'], 10, 'granskas', repeat('1a', 20), 2,
          null) returning id into o1;
  update zeus_byggorder set status = 'stoppad', utfall = 'granskningshinder: ingen behörig granskare' where id = o1;
  perform set_config('zeus.byggorder_fn', '', true);
  insert into zeus_arende (klass, kalla, signatur, rubrik, beskrivning, status, ansvarig, nasta_atgard, project_id, order_id)
  values ('arbete', 'granskning', 'driftlik377-granskning', 'Granskningshinder för PR 2',
          'Ingen behörig granskare i en annan familj.', 'oppen', 'codex', 'Delen läggs om för hand när granskningen fungerar.',
          pid, o1);
  n := (select count(*) from zeus_byggorder where project_id = pid);

  -- Väckningen på projektets läge.
  perform set_config('request.jwt.claims', tjanst, true);
  r := zeus_projektledare_vack(pid, 'hinder');
  perform set_config('request.jwt.claims', '', true);
  t1 := (r ->> 'task_id')::uuid;
  select goal into v from agent_tasks where id = t1;
  if not coalesce((r ->> 'lagt')::boolean, false) or v not like '%"status": "stoppad"%' or v not like '%"pr": 2%'
     or v not like '%Granskningshinder för PR 2%' or v not like '%"leveranskvitton": []%' or v not like '%"publicera"%'
     or v not like '[TEXTLÄGE] [KLASS:skriva] [PROJEKTLEDARE ' || pid || '] [KRITISK] %' then
    raise exception 'driftlik 377: underlaget saknar ordern, ärendet eller kvittot: % %', r, left(coalesce(v, '-'), 600);
  end if;
  raise notice 'driftlik 377: väckt: uppdrag i kön med % tecken, kvar % kr av % kr', length(v), r #>> '{kvar,kvar}', r #>> '{kvar,tak}';

  -- Facit P8: kalla_in_specialist. Godkänt, inget verkställt.
  update agent_tasks set status = 'completed', completed_at = now(),
         result = E'Ordern är stoppad av granskningshindret och ingen väg tar upp den.\n```json\n{"atgard":"kalla_in_specialist","mal":"Leveransvägen för stoppad order","belagg":[{"kalla":"zeus_arende","ref":"driftlik377-granskning"},{"kalla":"zeus_byggorder","ref":"' || o1 || '"}],"motivering":"Ingen väg tar upp en order som stoppats av granskningshindret.","kostnad_sek":0,"uppfoljning_at":"' || upp || E'"}\n```'
   where id = t1;
  select * into d from zeus_projektledare_beslut where task_id = t1;
  if d.id is null or d.kontroll <> 'godkand' or d.atgard <> 'kalla_in_specialist' or d.verkstalld or d.lage <> 'skugga'
     or (select count(*) from zeus_byggorder where project_id = pid) <> n
     or (select count(*) from zeus_arende where project_id = pid) <> 1 then
    raise exception 'driftlik 377: facitsvaret P8 gav %', coalesce(row_to_json(d)::text, 'inget beslut');
  end if;
  raise notice 'driftlik 377: P8 kalla_in_specialist: kontroll % lage % verkstalld %', d.kontroll, d.lage, d.verkstalld;

  -- En beställd byggorder godkänns av mandatkontrollen men läggs inte.
  perform set_config('request.jwt.claims', tjanst, true);
  r := zeus_projektledare_vack(pid, 'resultat');
  perform set_config('request.jwt.claims', '', true);
  t1 := (r ->> 'task_id')::uuid;
  update agent_tasks set status = 'completed', completed_at = now(),
         result = E'```json\n{"atgard":"bestall_byggorder","mal":"Del 1 igen","belagg":[{"kalla":"zeus_byggorder","ref":"' || o1 || '"}],"motivering":"Delen återstår.","kostnad_sek":10,"uppfoljning_at":"' || upp || E'"}\n```'
   where id = t1;
  select * into d from zeus_projektledare_beslut where task_id = t1;
  if d.id is null or d.kontroll <> 'godkand' or d.atgard <> 'bestall_byggorder' or d.verkstalld
     or (select count(*) from zeus_byggorder where project_id = pid) <> n then
    raise exception 'driftlik 377: den beställda byggordern gav % och % ordrar', coalesce(row_to_json(d)::text, 'inget beslut'),
      (select count(*) from zeus_byggorder where project_id = pid);
  end if;
  raise notice 'driftlik 377: bestall_byggorder: kontroll % och % byggorder (oförändrat)', d.kontroll, n;
end $driftlik377$;
rollback;
