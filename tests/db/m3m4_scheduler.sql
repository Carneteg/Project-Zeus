-- 278 fixture: ONLY a disposable clone named zeus_m4a_278, never Supabase/prod.
-- Real scheduler, build selector/helper, budget lock, run/parallel guards/indexes.
-- Synthetic model eligibility/context and existing task mapping; dispatch is a
-- local durable sink. No network, provider, workflow or model is started.
\set ON_ERROR_STOP on
DO $$ BEGIN
  IF current_database() <> 'zeus_m4a_278' THEN
    RAISE EXCEPTION '278 fixture requires disposable database zeus_m4a_278';
  END IF;
END $$;
CREATE TABLE IF NOT EXISTS m4a_dispatch (run_id uuid PRIMARY KEY, calls int NOT NULL DEFAULT 1);
CREATE TABLE IF NOT EXISTS m4a_observations (name text PRIMARY KEY, value text);
-- Fixture seeding only. Restore origin BEFORE invoking any system under test.
SET session_replication_role = replica;
TRUNCATE zeus_moln_korningar, zeus_byggorder, zeus_byggplaner, zeus_projekt_infra, board_projects CASCADE;
DELETE FROM agent_tasks;
UPDATE agent_workers SET enabled = (name = 'zeus-cloud');
INSERT INTO agent_workers(name,enabled,capabilities)
SELECT 'zeus-cloud',true,ARRAY['board','cloud','github_context'] WHERE NOT EXISTS (SELECT FROM agent_workers WHERE name='zeus-cloud');
UPDATE agent_workers SET capabilities=ARRAY['board','cloud','github_context'] WHERE name='zeus-cloud';
UPDATE zeus_installningar SET varde='true' WHERE nyckel IN ('exekverare.molnet','exekverare.via_vaxel','bygge.molnet');
UPDATE zeus_installningar SET varde='false' WHERE nyckel='nodstopp';
UPDATE zeus_installningar SET varde='5000' WHERE nyckel='budget.manadstak_totalt_sek';
UPDATE zeus_installningar SET varde='8' WHERE nyckel='moln.ore_per_minut';
UPDATE zeus_installningar SET varde='2' WHERE nyckel='bygge.max_parallel_per_project';
UPDATE zeus_installningar SET varde='4' WHERE nyckel='bygge.max_parallel_globalt';
UPDATE zeus_installningar SET varde='"zeus-projekt-prov"' WHERE nyckel='projekt.github_org';
UPDATE zeus_workspaces SET status='aktiv' WHERE slug IN ('zeus','projekt');
INSERT INTO board_projects(id,name) SELECT ('27800000-0000-4000-8000-'||lpad(n::text,12,'0'))::uuid,'278 synthetic '||n FROM generate_series(1,3) n;
INSERT INTO zeus_projekt_infra(project_id,slug,repo,team_id,status)
SELECT id,'m4a-'||right(id::text,1),'zeus-projekt-prov/m4a-'||right(id::text,1),'synthetic','klar' FROM board_projects;
INSERT INTO zeus_byggplaner(id,project_id,version,delar,total_sek,sha256,status,motivering)
SELECT id,id,1,'[]',100,repeat('a',64),'godkand','278 isolated scheduler fixture' FROM board_projects;
INSERT INTO agent_tasks(id,goal,workspace_id,styrkontrakt_version,styrkontrakt_sha256)
SELECT ('27810000-0000-4000-8000-'||lpad(n::text,12,'0'))::uuid,'278 synthetic task '||n,
 (SELECT id FROM zeus_workspaces WHERE slug=CASE WHEN n=0 THEN 'zeus' ELSE 'projekt' END),k.version,k.sha256
FROM generate_series(0,6) n CROSS JOIN LATERAL (SELECT version,sha256 FROM zeus_styrkontrakt ORDER BY skapad DESC LIMIT 1) k;
INSERT INTO zeus_byggorder(id,plan_id,project_id,del_nr,titel,mal,klart_nar,sokvagar,budget_sek,task_id,bygg_leverantor,bygg_modell,created_at)
SELECT ('27820000-0000-4000-8000-'||lpad(n::text,12,'0'))::uuid,p,p,n,'278 part '||n,'278 independent synthetic part',ARRAY['verified artifact'],ARRAY['src/part'||n||'.py'],5,
 ('27810000-0000-4000-8000-'||lpad(n::text,12,'0'))::uuid,'synthetic-'||n,'fixture',now()+n*interval '1 second'
FROM generate_series(1,6) n CROSS JOIN LATERAL (SELECT ('27800000-0000-4000-8000-'||lpad((CASE WHEN n<=3 THEN 1 WHEN n<=5 THEN 2 ELSE 3 END)::text,12,'0'))::uuid p) x;
SET session_replication_role = origin;

-- Limit fixture doubles to non-scheduler dependencies. They are NOT evidence
-- that a real provider/project/baseline is authorized or available.
CREATE OR REPLACE FUNCTION zeus_byggorder_byggare(p_order uuid) RETURNS jsonb LANGUAGE sql STABLE AS $$
 SELECT jsonb_build_object('leverantor',bygg_leverantor,'modell',bygg_modell) FROM zeus_byggorder WHERE id=$1
$$;
CREATE OR REPLACE FUNCTION zeus_projekt_baslinje_godkand(p uuid) RETURNS boolean LANGUAGE sql STABLE AS $$SELECT true$$;
CREATE OR REPLACE FUNCTION zeus_projekt_pausar(p_projekt uuid) RETURNS boolean LANGUAGE sql STABLE AS $$SELECT false$$;
CREATE OR REPLACE FUNCTION zeus_byggplan_kvar(p_projekt uuid) RETURNS numeric LANGUAGE sql STABLE AS $$SELECT 100::numeric$$;
CREATE OR REPLACE FUNCTION zeus_byggorder_vantar(p_order uuid) RETURNS boolean LANGUAGE sql STABLE AS $$SELECT false$$;
CREATE OR REPLACE FUNCTION zeus_byggorder_agarval(p_order uuid) RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT NULL::jsonb$$;
CREATE OR REPLACE FUNCTION zeus_byggorder_uppdrag(p_order uuid) RETURNS uuid LANGUAGE sql AS $$SELECT task_id FROM zeus_byggorder WHERE id=p_order$$;
CREATE OR REPLACE FUNCTION zeus_moln_dispatch(p_korning uuid) RETURNS boolean LANGUAGE plpgsql AS $$
BEGIN INSERT INTO m4a_dispatch(run_id) VALUES(p_korning)
 ON CONFLICT(run_id) DO UPDATE SET calls=m4a_dispatch.calls+1; RETURN true; END $$;
-- Only the ordinary queue's input is deterministic. Its result still depends
-- on durable real run rows; no preprogrammed scheduler answer.
CREATE OR REPLACE FUNCTION zeus_moln_nasta_uppdrag() RETURNS uuid LANGUAGE sql STABLE AS $$
 SELECT id FROM agent_tasks WHERE id='27810000-0000-4000-8000-000000000000' AND status='pending'
 AND NOT EXISTS(SELECT FROM zeus_moln_korningar WHERE task_id=agent_tasks.id)
$$;
TRUNCATE m4a_dispatch,m4a_observations;
