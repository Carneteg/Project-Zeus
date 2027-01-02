-- Only loaded by run.py in its existing disposable cluster, after the base tests.
DO $guard$
BEGIN
 IF current_user <> 'fixture1922' OR current_database() <> 'postgres'
    OR current_setting('listen_addresses') <> '' OR to_regclass('lab.effect') IS NULL
 THEN RAISE EXCEPTION 'expected disposable fixture'; END IF;
END $guard$;
SET search_path = public, pg_catalog;
CREATE TABLE board_projects(id uuid PRIMARY KEY, projektklass text, name text);
CREATE TABLE zeus_projekt_import(project_id uuid PRIMARY KEY, publicering_vid_merge boolean);
CREATE TABLE agent_tasks(id uuid PRIMARY KEY, projekt_id uuid, claimed_at timestamptz, completed_at timestamptz);
CREATE TABLE zeus_kod_aterstallningar(project_id uuid, skapad_at timestamptz, klar_at timestamptz);
CREATE TABLE zeus_granskningar(id uuid PRIMARY KEY, task_id uuid, commit_sha text, godkand boolean);
CREATE TABLE zeus_projekt_produktkrav(project_id uuid, version int, sha256 text, PRIMARY KEY(project_id,version));
CREATE TABLE zeus_projektledare_arbete_390(project_id uuid PRIMARY KEY, lage text);
CREATE TABLE zeus_byggplaner(id uuid PRIMARY KEY, project_id uuid, delar jsonb, status text, version int, sha256 text);
CREATE TABLE zeus_byggorder(id uuid PRIMARY KEY, project_id uuid, plan_id uuid, del_nr int,
 status text, forsok int, created_at timestamptz, head_sha text, pr_nummer int, verifierad_sha text, task_id uuid);
CREATE TABLE zeus_projektbyggen(project_id uuid PRIMARY KEY, publicerad_at timestamptz,
 url text, levererad_kravbindning bigint);
CREATE TABLE zeus_moln_korningar(byggorder_id uuid,status text,startad_at timestamptz,
 dispatchad_at timestamptz,begard_at timestamptz);
CREATE TABLE zeus_projekt_leveranskvitton(order_id uuid PRIMARY KEY, project_id uuid,
 last_commit text, mergad_sha text, adress text, besok_id bigint, klar_at timestamptz,
 saknas text[], vercel_status text, korning bigint, status text, pr_nummer int,
 head_sha text, granskad_sha text, projekt_url text, webblasarprov jsonb, created_at timestamptz);

-- Synthetic order input only. No order parsing or model calls.
CREATE FUNCTION public.zeus_order_provkrav_400(uuid) RETURNS jsonb LANGUAGE sql STABLE AS $stub$
 SELECT '{"krav":[{"typ":"sida"}]}'::jsonb
$stub$;
-- PINNED DEFINITIONS

DO $patch437$
DECLARE r record; v_def text;
BEGIN
 IF md5(pg_get_functiondef('public.zeus_leveranskvitto_innehall_400(jsonb)'::regprocedure))
    IS DISTINCT FROM '8c35c080a7d80b77559249866d04644c' THEN RAISE EXCEPTION 'wrong 400'; END IF;
 FOR r IN SELECT * FROM (VALUES
-- PATCH437
END $patch437$;
DO $before517$
BEGIN
 IF md5(pg_get_functiondef('public.zeus_projektslut_kvitton_390(uuid,uuid)'::regprocedure))
    IS DISTINCT FROM 'c0cdce3b80b4cc79e590fe1cf85f9667' THEN RAISE EXCEPTION 'wrong 390'; END IF;
END $before517$;
-- RELEASE517
DO $after517$
BEGIN
 IF md5(pg_get_functiondef('public.zeus_projektslut_kvitton_390(uuid,uuid)'::regprocedure))
    IS DISTINCT FROM 'c9ef83334db2983e9434e6c3f70e1613' THEN RAISE EXCEPTION 'wrong 517'; END IF;
END $after517$;

INSERT INTO board_projects SELECT id,'test','synthetic' FROM lab.project WHERE id=@CELL@;
INSERT INTO zeus_projektledare_arbete_390 VALUES (@CELL@,'redo');
INSERT INTO zeus_projekt_produktkrav SELECT cell,kravversion,kravhash FROM lab.binding143 WHERE cell=@CELL@;
INSERT INTO agent_tasks(id,projekt_id) SELECT task_id,cell FROM lab.binding143 WHERE cell=@CELL@;
-- Overlap prevents a disconnected chain being justified by sequential timing.
INSERT INTO agent_tasks SELECT o,project_id,ready_at-interval '50 seconds',ready_at-lag_time
 FROM lab.work390 CROSS JOIN (VALUES (@ORDER1@::uuid,interval '15 seconds'),
 (@ORDER2@::uuid,interval '0 seconds')) AS timings(o,lag_time) WHERE project_id=@CELL@;
INSERT INTO zeus_granskningar SELECT granskning_id,task_id,commit_sha,true FROM lab.binding143 WHERE cell=@CELL@;
INSERT INTO zeus_projekt_kravbindning(id,task_id,kravversion,kravhash,commit_sha,granskning_id,frusen_at)
 OVERRIDING SYSTEM VALUE SELECT id,task_id,kravversion,kravhash,commit_sha,granskning_id,frusen_at
 FROM lab.binding143 WHERE cell=@CELL@;
INSERT INTO zeus_byggplaner SELECT id,cell,'[{},{}]','klar',1,sha FROM lab.plan WHERE cell=@CELL@;
INSERT INTO zeus_byggorder SELECT @ORDER1@,project_id,id,1,'godkand',1,now(),repeat('1',40),11,repeat('1',40),@ORDER1@
 FROM zeus_byggplaner;
INSERT INTO zeus_byggorder SELECT @ORDER2@,project_id,id,2,'godkand',1,now(),repeat('2',40),12,repeat('2',40),@ORDER2@
 FROM zeus_byggplaner;
INSERT INTO zeus_projektbyggen SELECT project_id,ready_at,'https://fixture.invalid',levererad_kravbindning
 FROM lab.work390 WHERE project_id=@CELL@;
INSERT INTO zeus_projekt_leveranskvitton
 SELECT o.id,o.project_id,CASE o.del_nr WHEN 1 THEN repeat('0',40) ELSE repeat('a',40) END,
 CASE o.del_nr WHEN 1 THEN repeat('a',40) ELSE repeat('d',40) END,
 b.url,o.del_nr,t.completed_at,'{}'::text[],'READY',1,'klar',o.pr_nummer,o.head_sha,o.verifierad_sha,b.url,
 '{"gick":true,"krav":[{"typ":"sida"}],"fakta":{"http_status":200,"text_tecken":333,"konsolfel":0}}',t.completed_at
 FROM zeus_byggorder o JOIN agent_tasks t ON t.id=o.task_id JOIN zeus_projektbyggen b ON b.project_id=o.project_id;

-- Test adapter only. No dispatch, actual publication, budget change or notification.
CREATE FUNCTION lab.integrated(q lab.evidence, at_time timestamptz) RETURNS text
LANGUAGE plpgsql SET search_path=pg_catalog,public AS $$
DECLARE
 p public.zeus_byggplaner;
 k public.zeus_projekt_produktkrav;
 receipt jsonb;
 context466 jsonb;
BEGIN
 IF NOT (q IS NOT NULL) THEN RETURN 'missing'; END IF;
 IF current_setting('transaction_isolation') <> 'read committed' THEN RETURN 'unsupported_isolation'; END IF;
 -- Historical replay remains independent of live work and later plan changes.
 IF EXISTS (SELECT FROM lab.effect WHERE cell=q.cell AND goal=q.goal AND rev=q.rev) THEN
   RETURN lab.finish(q,at_time);
 END IF;
 PERFORM 1 FROM zeus_projektledare_arbete_390 WHERE project_id=q.cell AND lage <> 'inaktiv'
   FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN 'work_busy'; END IF;
 IF NOT zeus_projektledare_las_390(q.cell) THEN RETURN 'project_busy'; END IF;
 SELECT * INTO k FROM zeus_projekt_krav_senaste(q.cell);
 BEGIN
 SELECT * INTO p FROM zeus_byggplaner WHERE project_id=q.cell AND status IN ('godkand','klar')
   ORDER BY version DESC LIMIT 1 FOR UPDATE NOWAIT;
 IF NOT FOUND OR (p.status,p.id,p.sha256) IS DISTINCT FROM ('klar'::text,q.plan_id,q.plan_sha)
   THEN RETURN 'plan'; END IF;
 EXCEPTION WHEN lock_not_available THEN RETURN 'plan_busy';
 END;
 context466 := zeus_projektslut_krav_466(q.cell);
 IF (context466->>'projekt',context466->>'projektklass',context466->>'skugglage')
   IS DISTINCT FROM (q.cell::text,'test'::text,'false'::text) THEN RETURN 'context466'; END IF;
 receipt := zeus_projektslut_kvitton_390(q.cell,p.id);
 IF (receipt->>'slutlig_mergad_sha') IS DISTINCT FROM q.release_sha
    OR receipt->'saknas' IS DISTINCT FROM '[]'::jsonb THEN RETURN 'chain390'; END IF;
 IF EXISTS (SELECT FROM jsonb_array_elements(receipt->'klara') item
    LEFT JOIN zeus_projekt_leveranskvitton c ON c.order_id=(item->>'order_id')::uuid AND c.project_id=q.cell
    WHERE (item->>'mergad_sha'=q.release_sha OR (item->>'ersatt_av') IS DISTINCT FROM q.release_sha)
      AND (zeus_leveranskvitto_innehall_400(c.webblasarprov)->'ok') IS DISTINCT FROM 'true'::jsonb)
 THEN RETURN 'content400'; END IF;
 IF NOT EXISTS (
   SELECT FROM zeus_projektbyggen b
   JOIN zeus_projekt_kravbindning f ON f.id=b.levererad_kravbindning
   JOIN agent_tasks t ON t.id=f.task_id AND t.projekt_id=b.project_id
   JOIN zeus_granskningar g ON g.id=f.granskning_id AND g.task_id=t.id AND g.commit_sha=f.commit_sha
   JOIN lab.binding143 m ON m.id=f.id AND m.cell=b.project_id AND m.plan_id=p.id
   WHERE b.project_id=q.cell AND f.id=q.binding_id AND f.commit_sha=q.release_sha AND g.godkand
     AND (f.kravversion,f.kravhash)=(k.version,k.sha256)
     AND (m.task_id,m.granskning_id,m.kravversion,m.kravhash,m.frusen_at)=
         (f.task_id,f.granskning_id,f.kravversion,f.kravhash,f.frusen_at)
 ) THEN RETURN 'binding143'; END IF;
 RETURN lab.finish(q,at_time);
END $$;
