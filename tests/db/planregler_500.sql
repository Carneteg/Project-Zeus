-- 500: beteendeprov med rader för ramens regel (bara byggda delar av ersatta planer räknas). Kastbar minimal bas:
-- tabellerna har bara de kolumner som zeus_produktforslag_planram_433 läser. 185:s och 433:s källor installeras från
-- 500:s återställning (ordagranna), sedan 500. Körs av tests/db/produktforslag_433.sh.
create table zeus_produktforslag (id uuid primary key default gen_random_uuid(), project_id uuid, status text, version int,
  besvarad_at timestamptz, kostnad_sek numeric);
create table zeus_byggplaner (id uuid primary key default gen_random_uuid(), project_id uuid, version int, status text,
  beslutad_at timestamptz, total_sek numeric, delar jsonb);
create table zeus_byggorder (id uuid primary key default gen_random_uuid(), plan_id uuid, del_nr int, status text,
  created_at timestamptz);
create table zeus_agarbeslut (id uuid primary key default gen_random_uuid(), byggplan_id uuid, svar text);

insert into zeus_produktforslag (project_id, status, version, besvarad_at, kostnad_sek)
values ('00000000-0000-0000-0000-0000000000a1', 'godkand', 1, '2026-12-13', 30);
insert into zeus_byggplaner (id, project_id, version, status, beslutad_at, total_sek, delar) values
  -- ersatt med ja: del 1 och 2 byggda (10 + 8), del 3 stoppad
  ('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000a1', 4, 'ersatt', '2026-12-14', 28,
   '[{"nr": 1, "uppskattad_sek": 10}, {"nr": 2, "uppskattad_sek": 8}, {"nr": 3, "uppskattad_sek": 10}]'),
  -- ersatt med ja, inget byggt
  ('00000000-0000-0000-0000-0000000000b2', '00000000-0000-0000-0000-0000000000a1', 5, 'ersatt', '2026-12-15', 5,
   '[{"nr": 1, "uppskattad_sek": 5}]'),
  -- klar: hela summan som förut
  ('00000000-0000-0000-0000-0000000000b3', '00000000-0000-0000-0000-0000000000a1', 6, 'klar', '2026-12-16', 5,
   '[{"nr": 1, "uppskattad_sek": 5}]'),
  -- byggd före förslagets ja men ersatt efter (beslutad_at skrivs om vid ersättning): räknas inte
  ('00000000-0000-0000-0000-0000000000b4', '00000000-0000-0000-0000-0000000000a1', 2, 'ersatt', '2026-12-17', 50,
   '[{"nr": 1, "uppskattad_sek": 50}]');
insert into zeus_byggorder (plan_id, del_nr, status, created_at) values
  ('00000000-0000-0000-0000-0000000000b1', 1, 'godkand', '2026-12-14'),
  ('00000000-0000-0000-0000-0000000000b1', 2, 'underkand', '2026-12-14'),
  ('00000000-0000-0000-0000-0000000000b1', 2, 'godkand', '2026-12-14 01:00'),
  ('00000000-0000-0000-0000-0000000000b1', 2, 'godkand', '2026-12-14 02:00'),
  ('00000000-0000-0000-0000-0000000000b1', 3, 'stoppad', '2026-12-14'),
  ('00000000-0000-0000-0000-0000000000b2', 1, 'underkand', '2026-12-15'),
  ('00000000-0000-0000-0000-0000000000b4', 1, 'godkand', '2026-12-01');
insert into zeus_agarbeslut (byggplan_id, svar) values
  ('00000000-0000-0000-0000-0000000000b1', 'ja'), ('00000000-0000-0000-0000-0000000000b2', 'ja'),
  ('00000000-0000-0000-0000-0000000000b4', 'ja');
