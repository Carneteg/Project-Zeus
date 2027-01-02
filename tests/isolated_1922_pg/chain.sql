-- Loaded only after the three baseline PASS lines in the temporary cluster.
DO $guard$
BEGIN
 IF current_user <> 'fixture1922' OR current_database() <> 'postgres'
    OR current_setting('listen_addresses') <> '' OR (SELECT count(*) FROM lab.effect) <> 3
 THEN RAISE EXCEPTION 'expected disposable baseline'; END IF;
END $guard$;
SET search_path=public,pg_catalog;
-- Reset only the synthetic bridge inputs. Preserve all decisions, effects and events.
TRUNCATE board_projects,agent_tasks,zeus_granskningar,zeus_projekt_kravbindning,
 zeus_projekt_produktkrav,zeus_projektledare_arbete_390,zeus_byggplaner,zeus_byggorder,
 zeus_projektbyggen,zeus_projekt_leveranskvitton;
-- CELL7 SEED

ALTER TABLE board_projects ADD status text DEFAULT 'aktiv';
CREATE TABLE zeus_projektmandat(project_id uuid PRIMARY KEY, acceptanskriterier jsonb);
INSERT INTO zeus_projektmandat VALUES (@CELL@,'["Visa svar"]');
ALTER TABLE zeus_projekt_produktkrav ADD id bigint DEFAULT 1, ADD bestallda jsonb DEFAULT '[]',
 ADD acceptans jsonb DEFAULT '[]', ADD created_at timestamptz DEFAULT '2027-01-02 12:01+00';
ALTER TABLE zeus_byggplaner ADD created_at timestamptz DEFAULT '2027-01-02 12:02+00',
 ADD beslutad_at timestamptz DEFAULT '2027-01-02 12:02+00', ADD klar_at timestamptz DEFAULT '2027-01-02 12:04+00',
 ADD repo_lasning_id uuid DEFAULT @REPO@, ADD repo_orsak text;
UPDATE zeus_byggplaner SET delar='[{"nr":1,"mal":"Visa start"},{"nr":2,"mal":"Visa svar"}]';
ALTER TABLE zeus_byggorder ADD uppdaterad_at timestamptz;
CREATE TABLE zeus_repo_lasningar(id uuid PRIMARY KEY, project_id uuid, status text, repo text);
INSERT INTO zeus_repo_lasningar VALUES (@REPO@,@CELL@,'ok','fixture/local');
ALTER TABLE zeus_projektbyggen ADD status text DEFAULT 'klar', ADD senaste_commit text DEFAULT repeat('d',40),
 ADD klar_at timestamptz DEFAULT '2027-01-02 12:04+00';
ALTER TABLE agent_tasks ADD kravversion integer DEFAULT 1, ADD kravhash text DEFAULT repeat('b',64);
ALTER TABLE zeus_granskningar ADD kravversion integer DEFAULT 1, ADD kravhash text DEFAULT repeat('b',64),
 ADD typ text DEFAULT 'projekt', ADD blockerande jsonb DEFAULT '[]', ADD verifieringssatt text DEFAULT 'ai',
 ADD oberoende boolean DEFAULT true, ADD verifierare_version text, ADD bevis_digest text, ADD verifieringsbevis jsonb,
 ADD kriterier jsonb DEFAULT '[{"kriterium":"Visa svar","uppfyllt":true,"belagg":"synthetic"}]';
CREATE TABLE zeus_projektledare_beslut(id bigint, atgard text, kontroll jsonb, uppfoljning_at timestamptz,
 svar jsonb, created_at timestamptz, belagg jsonb, task_id uuid);
CREATE TABLE zeus_arende(id uuid PRIMARY KEY,status text);
CREATE TABLE zeus_agarbeslut(id uuid PRIMARY KEY, project_id uuid, status text, beslutsklass text,
 byggplan_id uuid, kategori text, rubrik text, skapad_at timestamptz, forfaller_at timestamptz);
CREATE TABLE agent_events(id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, task_id uuid,event_type text,data jsonb);
CREATE TABLE lab.controls(stopped boolean NOT NULL,paused boolean NOT NULL);
INSERT INTO lab.controls VALUES(false,false);
CREATE FUNCTION zeus_maskera(text) RETURNS text LANGUAGE sql AS $f$ SELECT $1 $f$;
CREATE FUNCTION zeus_installning(text) RETURNS jsonb LANGUAGE sql AS $f$
 SELECT CASE WHEN $1='nodstopp' THEN to_jsonb(stopped) END FROM lab.controls $f$;
CREATE FUNCTION zeus_projekt_pausar(uuid) RETURNS boolean LANGUAGE sql AS $f$
 SELECT paused FROM lab.controls $f$;
CREATE FUNCTION zeus_projekt_kallrepo(uuid) RETURNS text LANGUAGE sql AS $f$ SELECT 'fixture/local'::text $f$;
CREATE FUNCTION zeus_projektledare_hinder_stang_410(uuid) RETURNS void LANGUAGE plpgsql AS $f$
 BEGIN RETURN; END $f$;
CREATE FUNCTION zeus_projektledare_hinder_satt_410(uuid,text,text,text,text,timestamptz,text,text,jsonb)
 RETURNS void LANGUAGE plpgsql AS $f$ BEGIN RETURN; END $f$;
-- Stop before any remedial action. No queue, dispatch or notification exists.
CREATE FUNCTION zeus_projektslut_atgard_390(uuid,uuid) RETURNS jsonb LANGUAGE sql AS $f$
 SELECT '{"orsak":"fixture_no_delivery"}'::jsonb $f$;
CREATE FUNCTION zeus_projektledare_slutbevis_hinder_410(uuid,uuid,text,timestamptz,uuid)
 RETURNS void LANGUAGE plpgsql AS $f$ BEGIN RETURN; END $f$;

DROP TABLE zeus_projektledare_arbete_390;
-- CHAIN SOURCES
INSERT INTO zeus_projektledare_arbete_390(project_id) VALUES (@CELL@);
UPDATE lab.work390 SET verified390=false WHERE project_id=@CELL@;
CREATE ROLE reviewer1922 NOLOGIN;
CREATE ROLE other1922 NOLOGIN;
CREATE TABLE lab.scope1922(who name PRIMARY KEY, reviewer uuid NOT NULL, project uuid NOT NULL);
INSERT INTO lab.scope1922 VALUES ('reviewer1922',@REVIEWER@,@CELL@),('other1922',@REVIEWER@,@OTHER@);
CREATE TABLE lab.receipts1922(id uuid PRIMARY KEY, version int NOT NULL, proof lab.evidence NOT NULL);
CREATE TRIGGER frozen BEFORE UPDATE OR DELETE OR TRUNCATE ON lab.receipts1922
 FOR EACH STATEMENT EXECUTE FUNCTION lab.immutable();

CREATE TABLE lab.step_link(
 cell uuid, goal uuid, rev integer, ticket uuid UNIQUE NOT NULL REFERENCES lab.receipts1922,
 step_id bigint UNIQUE NOT NULL REFERENCES public.agent_events,
 PRIMARY KEY(cell,goal,rev), FOREIGN KEY(cell,goal,rev) REFERENCES lab.event);
CREATE TRIGGER frozen BEFORE UPDATE OR DELETE OR TRUNCATE ON lab.step_link
 FOR EACH STATEMENT EXECUTE FUNCTION lab.immutable();

-- Test-only entry. A caller supplies only the receipt key. The clock is fixed for the fixture.
CREATE FUNCTION lab.accept1922(ticket uuid) RETURNS text LANGUAGE plpgsql SECURITY DEFINER
 SET search_path=pg_catalog,lab,public,pg_temp AS $accept$
DECLARE
 q lab.evidence;
 state390 jsonb;
 outcome text;
BEGIN
 IF current_setting('transaction_isolation') <> 'read committed' THEN RETURN 'unsupported_isolation'; END IF;
 SELECT (r.proof).* INTO q FROM lab.receipts1922 r JOIN lab.scope1922 s
   ON s.who=session_user AND s.project=(r.proof).cell AND s.reviewer=(r.proof).reviewer
   WHERE r.id=ticket AND r.version=1 AND (r.proof).observation=ticket;
 IF NOT FOUND OR NOT (q IS NOT NULL) THEN RETURN 'denied'; END IF;
 IF EXISTS (SELECT FROM lab.effect WHERE cell=q.cell AND goal=q.goal AND rev=q.rev) THEN
   RETURN lab.finish(q,'2027-01-02 12:06+00');
 END IF;
 BEGIN
   state390 := public.zeus_projektledare_steg_390(q.cell);
   IF state390->>'lage'='vantar_slutbevis' AND state390->>'orsak'='fixture_no_delivery' THEN
     outcome := 'no_delivery';
   ELSIF state390->>'orsak'='projekt_pausat_mandat_saknas_eller_nodstopp' THEN outcome := 'paused';
   ELSIF state390->>'lage'='vantar_agare' THEN outcome := 'owner';
   ELSIF (state390->>'lage',state390->>'orsak',state390->>'plan_id',state390->>'plan_sha')
        IS DISTINCT FROM ('klar'::text,'aktuell_kravbindning_verifierad'::text,q.plan_id::text,q.plan_sha)
     THEN RAISE EXCEPTION 'unexpected step %',state390;
   ELSIF NOT EXISTS (
     SELECT FROM public.zeus_byggorder o JOIN public.zeus_projekt_leveranskvitton c ON c.order_id=o.id
      WHERE o.project_id=q.cell AND o.plan_id=q.plan_id AND c.mergad_sha=q.release_sha
      AND c.project_id=q.cell AND o.status='godkand'
      AND public.zeus_provkrav_order_509(o.id) @> '{"hela":true,"passiva":["Visa start","Visa svar"]}'::jsonb)
     THEN outcome := 'order_scope';
   ELSE
     UPDATE lab.work390 SET verified390=true WHERE project_id=q.cell
       AND kravversion=(state390->>'kravversion')::int AND kravhash=state390->>'kravhash';
     IF NOT FOUND THEN RAISE EXCEPTION 'missing bound work'; END IF;
     outcome := lab.integrated(q,'2027-01-02 12:06+00');
     IF outcome='new' THEN
       INSERT INTO lab.step_link VALUES(q.cell,q.goal,q.rev,ticket,
        (SELECT id FROM public.agent_events WHERE event_type='projektledare_steg_390'
          AND data->>'project_id'=q.cell::text AND data->>'plan_id'=q.plan_id::text
          AND data->>'plan_sha'=q.plan_sha AND data->>'lage'='klar'
          AND data->>'kravhash'=state390->>'kravhash'
          AND data->>'kravversion'=state390->>'kravversion'
          AND data->>'orsak'='aktuell_kravbindning_verifierad'));
       RETURN outcome;
     END IF;
   END IF;
   -- Undo the step, including its event, for every refused new proof.
   RAISE EXCEPTION 'refused' USING ERRCODE='P1925';
 EXCEPTION WHEN SQLSTATE 'P1925' THEN RETURN outcome;
 END;
END $accept$;
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public,lab FROM PUBLIC;
GRANT USAGE ON SCHEMA lab TO reviewer1922,other1922;
GRANT EXECUTE ON FUNCTION lab.accept1922(uuid) TO reviewer1922,other1922;
