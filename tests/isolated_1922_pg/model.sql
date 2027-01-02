-- Disposable cluster only. No public-schema changes or actual Zeus data.
DO $guard$
BEGIN
  IF current_database() <> 'postgres' OR current_user <> 'fixture1922'
     OR current_setting('listen_addresses') <> '' THEN
    RAISE EXCEPTION 'expected disposable 1922 cluster';
  END IF;
END $guard$;
CREATE SCHEMA lab;
SET search_path = lab, pg_catalog;
CREATE ROLE observer1922 NOLOGIN;
GRANT USAGE ON SCHEMA lab TO observer1922;

-- Projections, not production migrations. One mutable work row per cell.
CREATE TABLE project (id uuid PRIMARY KEY);
CREATE TABLE decision (
  cell uuid REFERENCES project, goal uuid, rev integer CHECK (rev > 0),
  approval uuid UNIQUE NOT NULL, approved_at timestamptz NOT NULL CHECK (isfinite(approved_at)),
  active boolean NOT NULL, source text NOT NULL CHECK (btrim(source) <> ''),
  criterion text NOT NULL CHECK (criterion ~ '^[0-9a-f]{64}$'),
  kravversion integer NOT NULL CHECK (kravversion > 0),
  kravhash text NOT NULL CHECK (kravhash ~ '^[0-9a-f]{64}$'),
  ttl_seconds integer NOT NULL CHECK (ttl_seconds > 0),
  PRIMARY KEY(cell,goal,rev)
);
CREATE TABLE plan (
  id uuid PRIMARY KEY, cell uuid NOT NULL, goal uuid NOT NULL, rev integer NOT NULL,
  sha text NOT NULL CHECK (sha ~ '^[0-9a-f]{64}$'), decided_at timestamptz NOT NULL,
  FOREIGN KEY(cell,goal,rev) REFERENCES decision
);
CREATE TABLE binding143 (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  task_id uuid NOT NULL, granskning_id uuid NOT NULL,
  cell uuid NOT NULL REFERENCES project, plan_id uuid NOT NULL REFERENCES plan,
  kravversion integer NOT NULL, kravhash text NOT NULL,
  commit_sha text NOT NULL CHECK (commit_sha ~ '^[0-9a-f]{40}$'),
  frusen_at timestamptz NOT NULL, builder uuid NOT NULL
);
CREATE TABLE work390 (
  project_id uuid PRIMARY KEY REFERENCES project,
  plan_id uuid NOT NULL REFERENCES plan, plan_sha text NOT NULL,
  kravversion integer NOT NULL, kravhash text NOT NULL,
  levererad_kravbindning bigint NOT NULL REFERENCES binding143,
  reviewed_sha text NOT NULL, merged_sha text NOT NULL,
  ready_at timestamptz NOT NULL, verified390 boolean NOT NULL
);
CREATE TYPE evidence AS (
  cell uuid, goal uuid, rev integer, approval uuid, source text, criterion text,
  plan_id uuid, plan_sha text, binding_id bigint, release_sha text,
  observation uuid, measured_at timestamptz, reviewer uuid, passed boolean
);
CREATE TABLE effect (
  cell uuid, goal uuid, rev integer, proof evidence NOT NULL CHECK (proof IS NOT NULL),
  PRIMARY KEY(cell,goal,rev), FOREIGN KEY(cell,goal,rev) REFERENCES decision,
  CHECK ((cell,goal,rev) = ((proof).cell,(proof).goal,(proof).rev))
);
CREATE TABLE event (
  cell uuid, goal uuid, rev integer,
  PRIMARY KEY(cell,goal,rev), FOREIGN KEY(cell,goal,rev) REFERENCES effect
);

CREATE FUNCTION immutable() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  RAISE EXCEPTION 'frozen %', TG_TABLE_NAME USING ERRCODE='P1922';
END $$;
DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['decision','effect','event','binding143','plan'] LOOP
    EXECUTE format('CREATE TRIGGER frozen BEFORE UPDATE OR DELETE OR TRUNCATE ON %I
                    FOR EACH STATEMENT EXECUTE FUNCTION immutable()', t);
  END LOOP;
END $$;

-- No mutable revision pointer. Revocation is a new inactive decision.
CREATE FUNCTION advance() RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,lab AS $$
DECLARE prior lab.decision;
BEGIN
  PERFORM pg_advisory_xact_lock(hashtext('zeus_byggorder_budget'),hashtext(NEW.cell::text));
  PERFORM 1 FROM project WHERE id=NEW.cell FOR UPDATE;
  SELECT * INTO prior FROM decision WHERE cell=NEW.cell AND goal=NEW.goal
    ORDER BY rev DESC LIMIT 1;
  IF NEW.rev <> coalesce(prior.rev,0)+1 OR NEW.approved_at < prior.approved_at THEN
    RAISE EXCEPTION 'invalid revision' USING ERRCODE='P1923';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER sequence_guard BEFORE INSERT ON decision FOR EACH ROW EXECUTE FUNCTION advance();

-- Input represents an independently checked fixture. No privilege elevation.
-- timestamptz equality compares instants, independent of display time zone.
CREATE FUNCTION finish(q evidence, at_time timestamptz) RETURNS text
LANGUAGE plpgsql SET search_path=pg_catalog,lab AS $$
DECLARE
  saved lab.effect;
  d lab.decision;
  w lab.work390;
  p lab.plan;
  b lab.binding143;
BEGIN
  IF NOT (q IS NOT NULL) THEN RETURN 'missing'; END IF;
  SELECT * INTO w FROM work390 WHERE project_id=q.cell FOR UPDATE;
  PERFORM pg_advisory_xact_lock(hashtext('zeus_byggorder_budget'),hashtext(q.cell::text));
  -- Wait on the same revision lock at both levels. Reject an old snapshot
  -- before reading the current decision, replaying or recording any effect.
  IF current_setting('transaction_isolation') IS DISTINCT FROM 'read committed' THEN
    RETURN 'unsupported_isolation';
  END IF;
  PERFORM 1 FROM project WHERE id=q.cell FOR UPDATE;
  SELECT * INTO saved FROM effect WHERE cell=q.cell AND goal=q.goal AND rev=q.rev;
  IF FOUND THEN
    IF saved.proof IS NOT DISTINCT FROM q THEN RETURN 'replay'; END IF;
    RETURN 'conflict';
  END IF;
  SELECT * INTO d FROM decision WHERE cell=q.cell AND goal=q.goal ORDER BY rev DESC LIMIT 1;
  IF NOT FOUND OR NOT d.active OR (d.rev,d.approval,d.source,d.criterion)
     IS DISTINCT FROM (q.rev,q.approval,q.source,q.criterion) THEN RETURN 'stale'; END IF;
  SELECT * INTO p FROM plan WHERE id=w.plan_id FOR UPDATE;
  IF NOT FOUND OR (p.cell,p.goal,p.rev,p.id,p.sha) IS DISTINCT FROM
    (q.cell,q.goal,q.rev,q.plan_id,q.plan_sha) OR w.plan_sha<>p.sha THEN RETURN 'plan'; END IF;
  SELECT * INTO b FROM binding143 WHERE id=w.levererad_kravbindning;
  IF NOT FOUND OR NOT w.verified390 OR b.cell<>q.cell OR b.plan_id<>p.id OR b.id<>q.binding_id
     OR (b.kravversion,b.kravhash) IS DISTINCT FROM (d.kravversion,d.kravhash)
     OR (w.kravversion,w.kravhash) IS DISTINCT FROM (d.kravversion,d.kravhash)
     OR b.commit_sha<>q.release_sha OR w.merged_sha<>b.commit_sha
     OR w.reviewed_sha<>b.commit_sha THEN RETURN 'delivery'; END IF;
  IF NOT q.passed OR q.reviewer=b.builder THEN RETURN 'unverified'; END IF;
  IF at_time IS NULL OR NOT isfinite(at_time) OR NOT isfinite(q.measured_at)
     OR p.decided_at<d.approved_at OR b.frusen_at<p.decided_at OR w.ready_at<b.frusen_at
     OR q.measured_at<w.ready_at OR q.measured_at>at_time
     OR at_time-q.measured_at > d.ttl_seconds * interval '1 second' THEN RETURN 'time'; END IF;
  INSERT INTO effect VALUES(q.cell,q.goal,q.rev,q);
  INSERT INTO event VALUES(q.cell,q.goal,q.rev);
  RETURN 'new';
END $$;
REVOKE ALL ON ALL TABLES IN SCHEMA lab FROM PUBLIC,observer1922;
GRANT SELECT ON ALL TABLES IN SCHEMA lab TO observer1922;
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA lab FROM PUBLIC,observer1922;
CREATE VIEW current_status AS
SELECT DISTINCT ON (d.cell,d.goal) d.cell,d.goal,d.rev,
  CASE WHEN NOT d.active THEN 'revoked' WHEN e.rev IS NULL THEN 'no_effect'
       ELSE 'achieved' END AS state
FROM decision d LEFT JOIN effect e USING(cell,goal,rev)
ORDER BY d.cell,d.goal,d.rev DESC;
