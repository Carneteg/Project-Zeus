#!/bin/sh
# Kör bara mot en isolerad lokal bas med 433. Rulla alltid tillbaka.
set -eu
case "${PGDATABASE:-}" in zeus_selftest_*) ;; *) exit 2;; esac
case "${PGHOST:-}" in ""|/*|localhost|127.0.0.1) ;; *) exit 2;; esac
cd "$(dirname "$0")/../.."
psql -X -v ON_ERROR_STOP=1 <<'SQL'
begin;
do $$
declare p uuid;
begin
  if exists(select from zeus_projekt_import where lower(repo)='carneteg/mingle') then
    raise exception 'Behöver ren lokal bas'; end if;
  -- Lokala roller utan inloggning. Hela provet, även rollerna, rullas tillbaka.
  create role zeus_namn_las_466 nologin noinherit;
  create role zeus_namn_spara_466 nologin noinherit;
  perform set_config('zeus.forstaelse_fn','1',true);
  insert into board_projects(name,thesis,status,slug) values ('Prov 466','Prov av återställning','aktiv','prov-466') returning id into p;
  insert into zeus_projekt_import(project_id,repo,las_forst,bkb_kategorier,mandat_text,motivering)
    values(p,'Carneteg/Mingle',array['README.md'],array['publicering'],'Lokalt importprov.','Återställningsprov.');
end $$;
\i supabase/migrations/466_k1.sql
do $$
declare s text; fel text; antal int;
begin
  if to_regprocedure('public.zeus_selftest_k1_466()') is null then
    raise exception '466 installerades inte i 433-kedjan';
  end if;
  foreach s in array array['zeus_namn_las_466','zeus_namn_spara_466'] loop
    if has_function_privilege(s,'public.zeus_namnko_466()','execute') <> (s='zeus_namn_las_466')
       or has_function_privilege(s,'public.zeus_namnresultat_466(uuid,jsonb)','execute') <> (s='zeus_namn_spara_466')
       or has_function_privilege(s,'public.zeus_namnkvittens_466(uuid,jsonb)','execute')
       or has_table_privilege(s,'public.zeus_namnkvitto_466','select,insert,update,delete') then
      raise exception 'Fel behörighet för %',s;
    end if;
  end loop;
  foreach s in array array['k1_466','produktforslag_431','produktforslag_433','forslagsstopp_448','leveranskvitto_376','projektpuls_401'] loop
    if s='forslagsstopp_448' and to_regprocedure('zeus_selftest_forslagsstopp_448()') is null then continue; end if;
    execute format('select count(*),string_agg(test::text,'', '') filter(where ok is not true) from public.%I()', 'zeus_selftest_'||s) into antal,fel;
    if antal=0 or (s='k1_466' and antal<>10) then raise exception '%: oväntat antal prov %',s,antal; end if;
    if fel is not null then raise exception '%: %',s,fel; end if;
    raise notice 'Godkänd %',s;
  end loop;
end $$;
\i supabase/rollback/466_k1.sql
do $$
begin
  if not exists(select from zeus_projekt_import where repo='Carneteg/Mingle' and not publicering_vid_merge)
    or (select count(*) from agent_events where event_type='importhistorik_466')<>2 then
    raise exception 'Återställning tappade historik eller öppnade publicering'; end if;
end $$;
\i supabase/rollback/466_k1.sql
\i supabase/migrations/466_k1.sql
rollback;
SQL
