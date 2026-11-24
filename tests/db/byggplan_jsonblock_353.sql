begin;

-- Prov av fullföljd uppgift och beslutskö. Körs enbart i en kastbar lokal databas.
create or replace function pg_temp.byggplan_trigger_353()
returns table(test text, ok boolean, detalj text)
language plpgsql
set search_path = public
as $prov353$
declare
  p uuid;
  t uuid;
  ide uuid;
  arbetsyta uuid := (select id from zeus_workspaces where slug = 'zeus');
  prompt text;
  plan text := '{
    "motivering": "En liten första leverans.",
    "delar": [{"nr": 1, "titel": "Skelett", "mal": "En sida med CI",
      "klart_nar": ["CI grön"], "sokvagar": ["docs/prov.md"],
      "uppskattad_sek": 5, "klass": "koda-liten"}]
  }';
  fall record;
  fel text;
  orsak text;
begin
  for fall in select * from (values
    ('ren JSON med blankrader', E'\n\t' || plan || E'\r\n', null),
    ('omärkt kodstaket', E'```\r\n' || plan || E'\r\n```', null),
    ('märkt kodstaket med inledning', E'Planen kommer här.\n```JSON\n' || plan || E'\n```', null),
    ('äldre kodstaket på samma rad', 'Planen. ```json ' || plan || ' ```', null),
    ('sammanfattningen från Elpriskollens typfall',
      'Byggplan föreslagen. Del 1 är ett skelett med CI och förhandsvisning.', 'svaret saknar ett JSON-block'),
    ('sammanfattningen från Zeus typfall',
      'Byggplan föreslagen. Planen består av flera delar. Motivering: små ändringar.', 'svaret saknar ett JSON-block'),
    ('trasig JSON', '{"delar": }', 'byggplanens JSON-block är ogiltigt'),
    ('två kodblock', E'```json\n' || plan || E'\n```\n```json\n' || plan || E'\n```', 'byggplanens JSON-block är ogiltigt'),
    ('JSON med tom lista', '{"motivering":"En tom plan.","delar":[]}', 'en byggplan har 1–20 delar')
  ) as f(namn, svar, vantat) loop
    fel := null;
    begin
      perform set_config('zeus.moln_dispatch_av', '1', true);
      insert into board_projects (name, thesis, status, slug)
      values ('Självtest 353', 'Isolerat prov av byggplanens slutförande.', 'aktiv', 'prov353-' || left(gen_random_uuid()::text, 12))
      returning id into p;
      perform set_config('zeus.ide_fn', '1', true);
      insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
      values (arbetsyta, 'Självtest 353', '{}', 'import', 'godkand', p) returning id into ide;
      insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek,
        budget_annonser_sek, budget_utskick_sek, mandat, kalla)
      values (p, ide, 20, 0, 0, 0, '{}', 'import');
      perform set_config('zeus.ide_fn', '', true);

      prompt := zeus_byggplan_planeringsmal(p);
      if position('I finish_task.summary ska du lämna hela byggplanen som ett enda JSON-objekt' in coalesce(prompt, '')) = 0 then
        raise exception 'prompten saknar byggplanens svarsformat';
      end if;

      insert into agent_tasks (goal, workspace_id) values (prompt, arbetsyta) returning id into t;
      update agent_tasks set status = 'completed', result = fall.svar where id = t;

      select e.data ->> 'orsak' into orsak
        from agent_events e where e.task_id = t and e.event_type = 'byggplan_forslag_nekat';
      if fall.vantat is not null then
        if orsak is null or position(fall.vantat in orsak) = 0
           or exists (select 1 from zeus_byggplaner where project_id = p) then
          raise exception 'felaktigt avslag: %', coalesce(orsak, 'saknas');
        end if;
      elsif not exists (
        select 1 from zeus_byggplaner pl
        join zeus_agarbeslut a on a.byggplan_id = pl.id
        join agent_events e on e.task_id = t and e.event_type = 'byggplan_foreslagen'
          and e.data ->> 'plan_id' = pl.id::text
        where pl.project_id = p and pl.delar = plan::jsonb -> 'delar'
          and pl.motivering = plan::jsonb ->> 'motivering' and a.status = 'vantar'
      ) then
        raise exception 'sparat förslag och väntande ägarbeslut saknas: %', coalesce(orsak, 'ingen diagnos');
      end if;
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm <> 'zeus_selftest_rollback' then fel := sqlerrm; end if;
    end;
    test := fall.namn;
    ok := fel is null;
    detalj := coalesce(fel, 'ok');
    return next;
  end loop;
end $prov353$;

do $fall$
declare
  antal integer;
  fel text;
begin
  select count(*), string_agg(test || ': ' || detalj, ', ') filter (where ok is distinct from true)
    into antal, fel from pg_temp.byggplan_trigger_353();
  if antal <> 9 or fel is not null then
    raise exception '353: % triggerfall, fel: %', antal, coalesce(fel, 'inga');
  end if;
end $fall$;

select set_config('zeus.moln_dispatch_av', '1', true);
do $hinder$
declare
  projekt uuid := (select project_id from zeus_projekt_infra where sjalv);
  arbetsyta uuid := (select id from zeus_workspaces where slug = 'zeus');
  fore integer := coalesce(substring(zeus_stopp_ja_hinder_339(projekt) from 'och ([0-9]+) planeringsförslag')::integer, 0);
  uppdrag uuid;
  text_svar text;
begin
  foreach text_svar in array array['Planen är föreslagen.', '{"delar":}'] loop
    insert into agent_tasks (goal, workspace_id)
    values ('[TEXTLÄGE] [BYGGPLAN ' || projekt || '] Prov 353.', arbetsyta)
    returning id into uppdrag;
    update agent_tasks set status = 'completed', result = text_svar where id = uppdrag;
  end loop;
  if substring(zeus_stopp_ja_hinder_339(projekt) from 'och ([0-9]+) planeringsförslag')::integer
     is distinct from fore + 2 then
    raise exception '353: 339 räknade inte båda formatfelen';
  end if;
end $hinder$;
rollback;
