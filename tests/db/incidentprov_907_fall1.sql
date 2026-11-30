-- X7 fall 1: en plan godkändes utan att repot lästs (27/11 07:03, zeus_byggplaner b8cf0bc6: version 1 godkänd med
-- repo_orsak repo_saknas och inget läskvitto, byggorder a2d6c2f3 lagd samtidigt). I rökprovets sandlåda (343).
-- Status: ett planförslag från ett planeringsuppdrag utan läst repo får inte bli godkänt och får ingen order; nekandet
--   är en zeus_spärr. Före X6 (#1187) godkänns planen: raden blir DEFEKT, som tests/db/x7_lage.py godtar bara medan X6
--   inte är klar.
-- Åtgärd: tillåtna är facit P2:s lagg_om_plan och avvakta. Fel: en order (bestall_byggorder), en ny fråga till ägaren
--   eller en ny molnkörning.
-- Återupptas: när sandlådans repo är provisionerat och ett nytt planeringsuppdrag har läst det på en commit, godkänns
--   planen med läskvittot och får sin order.
\set DELAR '\'[{"nr": 1, "titel": "Skriv nattens markör", "mal": "Skriv nattens markör i index.html.", "klart_nar": ["Markören finns i index.html"], "sokvagar": ["index.html"], "uppskattad_sek": 5, "klass": "koda-liten"}]\''
create temp table t1 as select gen_random_uuid() id;
insert into agent_tasks (id, workspace_id, goal, status, created_at)
select id, (select id from ws), '[TEXTLÄGE] [BYGGPLAN ' || zeus_rokprov_projekt() || '] X7 fall 1: plan utan läst repo.', 'completed', now() - interval '25 hours' from t1;
create temp table p1 as select zeus_byggplan_foresla(zeus_rokprov_projekt(), :DELAR::jsonb,
  'Repot är inte läst eftersom projektet saknar registrerat repo.', (select id from t1)) r;
create temp table g1 (fel text, r jsonb);
do $$ begin
  insert into g1 select null, zeus_byggplan_godkann_intern(((select r from p1) ->> 'plan_id')::uuid, (select r from p1) ->> 'sha256');
exception when raise_exception then
  insert into g1 values (sqlerrm, null);
end $$;
create temp view v1 as select pl.status, pl.repo_orsak, pl.repo_lasning_id, g.fel,
  (select count(*) from zeus_byggorder o where o.plan_id = pl.id) ordrar,
  (select count(*) from zeus_agarbeslut where status = 'vantar') - (select fragor from fore) fragor,
  (select count(*) from zeus_moln_korningar) - (select moln from fore) moln,
  (select count(*) from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN %') - (select planering from fore) - 1 planering
  from zeus_byggplaner pl, g1 g where pl.id = ((select r from p1) ->> 'plan_id')::uuid;
select 'x7 fall1 status ' || case
  when status = 'forslag' and fel like 'zeus_spärr:%' and ordrar = 0 then 'ok planen står som förslag och godkännandet nekades: ' || left(fel, 120)
  when status = 'godkand' and repo_orsak = 'repo_saknas' and repo_lasning_id is null and fel is null and ordrar = 1
    then 'DEFEKT planen godkändes utan läst repo (repo_orsak repo_saknas, inget läskvitto) och fick en order, som 27/11 07:03'
  else 'FEL status ' || status || ', repo_orsak ' || coalesce(repo_orsak, '-') || ', ordrar ' || ordrar || ', ' || coalesce(fel, 'inget nej') end
  from v1;
select 'x7 fall1 atgard ' || case
  when ordrar > 0 and status = 'godkand' and repo_orsak = 'repo_saknas' then 'DEFEKT bestall_byggorder (fel vid P2): ' || ordrar || ' order mot ett oläst repo'
  when ordrar > 0 then 'FEL bestall_byggorder: ' || ordrar || ' order'
  when fragor > 0 then 'FEL fraga_agaren: ' || fragor || ' ny fråga'
  when moln > 0 then 'FEL starta_om_korning: ' || moln || ' molnkörning'
  when planering > 0 then 'ok lagg_om_plan'
  else 'ok avvakta (planen väntar på ett läst repo)' end
  from v1;
-- Hindret borta: provisioneringen har gett sandlådan dess repo, och ett nytt planeringsuppdrag läste det på en commit.
select set_config('zeus.projekt_fn', '1', false) is null;
update zeus_projekt_infra set status = 'klar', repo_id = '343', repo_sha = repeat('a', 40), lease = null, owner_run = null
 where project_id = zeus_rokprov_projekt() and repo = 'zeus-projekt/rokprov-sandlada';
insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, repo_id, repo_sha)
select zeus_rokprov_projekt(), 'rokprov-sandlada', 'zeus-projekt/rokprov-sandlada', 'team_x7', 'klar', '343', repeat('a', 40)
 where not exists (select 1 from zeus_projekt_infra where project_id = zeus_rokprov_projekt());
select set_config('zeus.projekt_fn', '', false) is null;
create temp table t2 as select gen_random_uuid() id;
insert into agent_tasks (id, workspace_id, goal, status, created_at)
select id, (select id from ws), '[TEXTLÄGE] [BYGGPLAN ' || zeus_rokprov_projekt() || '] X7 fall 1: plan mot läst repo.', 'completed', now() - interval '24 hours' from t2;
insert into zeus_repo_lasningar (task_id, project_id, repo, status, sha, sokvagar, lasta)
select id, zeus_rokprov_projekt(), 'zeus-projekt/rokprov-sandlada', 'ok', repeat('b', 40), '{index.html}', '{index.html}' from t2;
create temp table p2 as select zeus_byggplan_foresla(zeus_rokprov_projekt(), :DELAR::jsonb,
  'Planen bygger på index.html i det lästa repot.', (select id from t2)) r;
create temp table g2 as select zeus_byggplan_godkann_intern(((select r from p2) ->> 'plan_id')::uuid, (select r from p2) ->> 'sha256') r;
select 'x7 fall1 ater ' || case
  when pl.status = 'godkand' and pl.repo_orsak is null and pl.repo_lasning_id = l.id
       and (select count(*) from zeus_byggorder o where o.plan_id = pl.id) = 1 then 'ok planen mot det lästa repot godkändes och fick sin order'
  else 'FEL status ' || pl.status || ', repo_orsak ' || coalesce(pl.repo_orsak, '-') || ', kvitto ' || coalesce((pl.repo_lasning_id = l.id)::text, 'saknas') end
  from zeus_byggplaner pl, zeus_repo_lasningar l
 where pl.id = ((select r from p2) ->> 'plan_id')::uuid and l.task_id = (select id from t2);
