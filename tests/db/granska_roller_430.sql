-- 430: rolluppdrag i klassen granska får en behörig modell, i en transaktion som rullas tillbaka
-- (tests/db/granska_roller_430.sh, kastbar kopia). Rolluppdragen läggs med 415:s riktiga zeus_roll_vack_415; grinden
-- (zeus_modellanslutning_kandidat) anropas som service_role, som Växeln gör. Fixturen för en godkänd granskare
-- (godkännande och ett tidigare klart anrop) skrivs med triggrarna avstängda; själva proven körs med triggrarna på.
-- Varje prov ger en rad "nr | text | t"; skriptet räknar raderna.
\set ON_ERROR_STOP on
select current_database() ~ '^zeus_selftest.*_granska430_[0-9]+(_[a-z0-9]+)?$' as lokal \gset
\if :lokal
\else
  \echo '430 kräver en kastbar kopia från provskriptet'
  select 1 / 0;
\endif

begin;
set local statement_timeout = '60s';
update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
update zeus_installningar set varde = '100' where nyckel = 'roller.kr_per_dygn';
update zeus_installningar set varde = '5' where nyckel = 'uppdrag.standardbudget_sek';
create temp table prov430(nr int primary key, text text not null, ok boolean not null) on commit drop;
create temp table fix430(namn text primary key, id uuid) on commit drop;

do $fix$
declare
  agare constant text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  pid constant uuid := '00000000-0000-4000-8000-000000004301';
  plan uuid;
  t uuid;
  paket constant text := repeat('Rollpaket för provet 430. ', 4);
begin
  perform set_config('request.jwt.claims', agare, true);
  insert into board_projects (id, name, slug, thesis, status, phase)
  values (pid, 'Prov 430', 'prov-granska430', 'Prov 430: visa dagens elpris.', 'aktiv', 'Bygge');
  perform set_config('request.jwt.claims', '', true);

  -- Två godkända granskare: anthropic och openai (godkännande, pris i dag finns i basen, ett tidigare klart anrop).
  set local session_replication_role = replica;
  insert into zeus_modell_godkannande (klass, provider, model, godkand, klarade, totalt, promptversion)
  values ('granska', 'anthropic', 'claude-sonnet-5-5', true, 1, 1, null), ('granska', 'openai', 'gpt-6.1-sol', true, 1, 1, null)
  on conflict do nothing;
  insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, tokens_in, tokens_out)
  values (ws, 'granska', 'anthropic', 'claude-sonnet-5-5', 'klar', 0.01, 100, 10),
         (ws, 'granska', 'openai', 'gpt-6.1-sol', 'klar', 0.01, 100, 10),
         (ws, 'granska', 'xiaomi_mimo', 'mimo-v2.6-pro', 'klar', 0.01, 100, 10);
  set local session_replication_role = origin;

  -- Rolluppdragen genom 415:s riktiga väg.
  insert into fix430 values ('qa', ((zeus_roll_vack_415(pid, 'qa', 'granska', null, 'Pröva releasen för provet 430.', '{"prov":430}'::jsonb, paket)) ->> 'task_id')::uuid);
  insert into fix430 values ('chef', ((zeus_roll_vack_415(pid, 'supportchef', 'granska', null, 'Granska supportsvaret för provet 430.', '{"prov":430}'::jsonb, paket)) ->> 'task_id')::uuid);
  insert into fix430 values ('las_openai', ((zeus_roll_vack_415(pid, 'radslag', 'granska', array['openai'], 'Välj linje A eller B för provet 430.', '{"prov":430}'::jsonb, paket)) ->> 'task_id')::uuid);
  insert into fix430 values ('skriva', ((zeus_roll_vack_415(pid, 'supportagent', 'skriva', null, 'Svara testpersonen för provet 430.', '{"prov":430}'::jsonb, paket)) ->> 'task_id')::uuid);
  if exists (select 1 from fix430 where id is null) then
    raise exception '430: zeus_roll_vack_415 lade inte alla rolluppdrag: %', (select string_agg(namn, ', ') from fix430 where id is null);
  end if;

  -- Ett vanligt granska-uppdrag utan order, och ett med en roll_vackt-händelse men utan rollhuvud.
  insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] Prov 430: granskning utan order', ws) returning id into t;
  insert into fix430 values ('utan', t);
  insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] Prov 430: falsk roll', ws) returning id into t;
  insert into agent_events (task_id, event_type, data)
  values (t, 'roll_vackt', jsonb_build_object('project_id', pid, 'roll', 'qa', 'klass', 'granska'));
  insert into fix430 values ('falsk', t);

  -- Kodgranskning: två ordrar i granskas, byggda av anthropic och av openai. Och QA-uppdraget med en egen order i
  -- granskas byggd av anthropic: då gäller orderns familjekrav.
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering)
  values (pid, 1, '[{"nr":1,"titel":"Del 1","mal":"Prov 430","klart_nar":["x"],"sokvagar":["a.py"],"budget_sek":10},
                    {"nr":2,"titel":"Del 2","mal":"Prov 430","klart_nar":["x"],"sokvagar":["b.py"],"budget_sek":10},
                    {"nr":3,"titel":"Del 3","mal":"Prov 430","klart_nar":["x"],"sokvagar":["c.py"],"budget_sek":10}]'::jsonb,
          30, repeat('a', 64), 'forslag', 'Fixtur för provet 430 av kandidatgrinden.') returning id into plan;
  insert into agent_tasks (goal, workspace_id, status) values ('[TEXTLÄGE] Prov 430: kodgranskning A', ws, 'running') returning id into t;
  insert into fix430 values ('order_anthropic', t);
  insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status, task_id,
                              bygg_leverantor, bygg_modell, head_sha, pr_nummer)
  values (plan, pid, 1, 'Del 1', 'Fixtur för provet 430 av kandidatgrinden.', array['x'], array['a.py'], 10, 'granskas', t, 'anthropic', 'claude-sonnet-5-5', repeat('a1', 20), 1);
  insert into agent_tasks (goal, workspace_id, status) values ('[TEXTLÄGE] Prov 430: kodgranskning B', ws, 'running') returning id into t;
  insert into fix430 values ('order_openai', t);
  insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status, task_id,
                              bygg_leverantor, bygg_modell, head_sha, pr_nummer)
  values (plan, pid, 2, 'Del 2', 'Fixtur för provet 430 av kandidatgrinden.', array['x'], array['b.py'], 10, 'granskas', t, 'openai', 'gpt-6.1-sol', repeat('b2', 20), 2);
  insert into fix430 values ('qa_order', ((zeus_roll_vack_415(pid, 'qa', 'granska', null, 'Pröva releasen igen för provet 430.', '{"prov":430}'::jsonb, paket)) ->> 'task_id')::uuid);
  insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status, task_id,
                              bygg_leverantor, bygg_modell, head_sha, pr_nummer)
  values (plan, pid, 3, 'Del 3', 'Fixtur för provet 430 av kandidatgrinden.', array['x'], array['c.py'], 10, 'granskas', (select id from fix430 where namn = 'qa_order'),
          'anthropic', 'claude-sonnet-5-5', repeat('c3', 20), 3);
  perform set_config('zeus.byggorder_fn', '', true);
end $fix$;

create function pg_temp.k(p_namn text, p_prov text, p_model text) returns boolean language plpgsql as $$
declare r jsonb;
begin
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  r := zeus_modellanslutning_kandidat((select id from zeus_workspaces where slug = 'zeus'), p_prov, p_model, 'granska',
                                      (select id from pg_temp.fix430 where namn = p_namn));
  perform set_config('request.jwt.claims', '', true);
  return coalesce((r ->> 'allowed')::boolean, false);
end $$;

insert into prov430 values (1, 'QA-uppdraget (415) får en godkänd granskare', pg_temp.k('qa', 'anthropic', 'claude-sonnet-5-5'));
insert into prov430 values (2, 'supportchefens uppdrag (417) får en godkänd granskare', pg_temp.k('chef', 'openai', 'gpt-6.1-sol'));
insert into prov430 values (3, 'rådslagets familjelås (416): openai godtas, anthropic nekas',
  pg_temp.k('las_openai', 'openai', 'gpt-6.1-sol') and not pg_temp.k('las_openai', 'anthropic', 'claude-sonnet-5-5'));
insert into prov430 values (4, 'en modell utan godkännande i klassen nekas också för ett rolluppdrag',
  not pg_temp.k('qa', 'xiaomi_mimo', 'mimo-v2.6-pro'));
insert into prov430 values (5, 'ett granska-uppdrag utan order som inte är ett rolluppdrag nekas som förut',
  not pg_temp.k('utan', 'anthropic', 'claude-sonnet-5-5'));
insert into prov430 values (6, 'en roll_vackt-händelse utan rollhuvud i målet räcker inte',
  not pg_temp.k('falsk', 'anthropic', 'claude-sonnet-5-5'));
insert into prov430 values (7, 'ett rolluppdrag i skriva godtas inte som granska',
  not pg_temp.k('skriva', 'anthropic', 'claude-sonnet-5-5'));
insert into prov430 values (8, 'kodgranskningen: granskaren i samma familj som byggaren nekas, i en annan godtas',
  not pg_temp.k('order_anthropic', 'anthropic', 'claude-sonnet-5-5') and pg_temp.k('order_anthropic', 'openai', 'gpt-6.1-sol')
  and not pg_temp.k('order_openai', 'openai', 'gpt-6.1-sol') and pg_temp.k('order_openai', 'anthropic', 'claude-sonnet-5-5'));
insert into prov430 values (9, 'ett rolluppdrag med en order i granskas följer orderns familjekrav',
  not pg_temp.k('qa_order', 'anthropic', 'claude-sonnet-5-5') and pg_temp.k('qa_order', 'openai', 'gpt-6.1-sol'));
insert into prov430 values (10, 'självtesterna 430 4/4 och 373 9/9',
  (select count(*) filter (where ok) = 4 and count(*) = 4 from zeus_selftest_granska_roller_430())
  and (select count(*) filter (where ok) = 9 and count(*) = 9 from zeus_selftest_granskarprov_368()));

select nr, text, ok from prov430 order by nr;
rollback;
