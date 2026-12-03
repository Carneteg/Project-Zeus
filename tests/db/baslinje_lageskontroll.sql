-- Kör i den tomma provdatabasen enligt överlämningen. :kontroll är den oförändrade SELECT-filen.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF current_database() !~ '^zeus_baslinje_lagesprov(_[0-9]+)?$' OR to_regclass('public.agent_tasks') IS NOT NULL THEN
    RAISE EXCEPTION 'Provet kräver en tom lokal databas med namnet zeus_baslinje_lagesprov, eventuellt följt av ett numeriskt process-id';
  END IF;
END $$;
CREATE TABLE public.agent_tasks (id int PRIMARY KEY, goal text, status text, created_at timestamptz DEFAULT now());
CREATE TABLE public.agent_events (task_id int, event_type text, data jsonb);
CREATE TABLE public.zeus_arende (id int, project_id uuid, task_id int, underlag jsonb, skapad_at timestamptz DEFAULT now(), kalla text, migration text, status text);
CREATE TABLE public.zeus_projekt_underlag_ko (project_id uuid, omgang int);
CREATE TABLE public.zeus_projektanalys (id int, project_id uuid, omgang int, skapad_at timestamptz DEFAULT now());
CREATE TABLE projektion (project_id uuid, station text DEFAULT 'baslinje', lage text);
CREATE FUNCTION public.zeus_projektens_lage() RETURNS jsonb LANGUAGE sql STABLE AS $$
  SELECT coalesce(jsonb_agg(to_jsonb(p)), '[]'::jsonb) FROM projektion p
$$;
CREATE TEMP TABLE fall (nr int PRIMARY KEY, projekt uuid DEFAULT gen_random_uuid(), vantat text);
INSERT INTO fall(nr, vantat) VALUES
  (1,'larm_visar_aktiv_baslinje'), (2,'overlamnat_for_rattning'), (3,'analys_pending'),
  (4,'analys_running'), (5,'analys_waiting_approval'), (6,'rapport_sparad'), (7,'aldre_omgang'),
  (8,'okant_underlag'), (9,'okant_underlag'), (10,'larm_visar_aktiv_baslinje'), (11,NULL),
  (12,'okant_underlag'), (13,'analys_claimed'), (14,'okant_underlag'), (15,'okant_underlag'),
  (16,'okant_underlag'), (17,'okant_underlag');
INSERT INTO public.zeus_arende (id, project_id, task_id, underlag, kalla, migration, status)
SELECT nr,projekt,nr,'{"omgang":1}','baslinje_omforsok','386',
       CASE WHEN nr=11 THEN 'lost' ELSE 'oppen' END FROM fall;
INSERT INTO projektion(project_id,lage)
SELECT projekt,CASE WHEN nr=2 THEN 'blockerad' ELSE 'zeus_arbetar' END FROM fall WHERE nr<>12;
UPDATE projektion SET station=NULL WHERE project_id=(SELECT projekt FROM fall WHERE nr=14);
UPDATE projektion SET station='ny_station' WHERE project_id=(SELECT projekt FROM fall WHERE nr=15);
UPDATE projektion SET lage=NULL WHERE project_id=(SELECT projekt FROM fall WHERE nr=16);
UPDATE projektion SET lage='ny_status' WHERE project_id=(SELECT projekt FROM fall WHERE nr=17);
INSERT INTO public.zeus_projekt_underlag_ko SELECT projekt,CASE WHEN nr=7 THEN 2 ELSE 1 END FROM fall WHERE nr<>8;
INSERT INTO public.agent_tasks(id,status) SELECT nr,'failed' FROM fall;
INSERT INTO public.agent_events
SELECT nr,'baslinje_omforsok_386_arende',jsonb_build_object('project_id',projekt,'omgang',1) FROM fall WHERE nr<>9;
INSERT INTO public.agent_tasks(id,goal,status)
SELECT nr+100,'[TEXTLÄGE] [PROJEKTANALYS '||projekt||'] omgång '||CASE WHEN nr=10 THEN '10' ELSE '1' END||' jämlikt ordinarie kö',
       CASE nr WHEN 3 THEN 'pending' WHEN 5 THEN 'waiting_approval' WHEN 13 THEN 'claimed' ELSE 'running' END
FROM fall WHERE nr IN (3,4,5,10,13);
INSERT INTO public.zeus_projektanalys(id,project_id,omgang)
SELECT nr,projekt,CASE WHEN nr=1 THEN 10 ELSE 1 END FROM fall WHERE nr IN (1,6);

CREATE TEMP TABLE utfall AS :kontroll;
DO $$ DECLARE fel text; BEGIN
  SELECT string_agg(format('%s förväntat %s, fick %s',nr, vantat, u.utfall), ', ' ORDER BY nr) INTO fel
  FROM fall f FULL JOIN utfall u ON u.arende_id=f.nr
  WHERE u.utfall IS DISTINCT FROM f.vantat OR f.nr IS NULL;
  IF fel IS NOT NULL OR (SELECT count(*) FROM utfall) <> 16 THEN
    RAISE EXCEPTION 'Fel utfall i lägeskontrollen: %', coalesce(fel, 'fel antal rader');
  END IF;
END $$;
SELECT '17 provfall godkända' AS prov;
ROLLBACK;
