-- Prov för 526 efter migrationen, i en transaktion som rullas tillbaka. Fel ger RAISE.
\set ON_ERROR_STOP on
begin;
create temp table p526 as select gen_random_uuid() projekt, gen_random_uuid() kampanj;
-- Fixturerna ändras utan triggrar; schemaläggaren och självtestet körs med dem.
create function pg_temp.kampanj526(p_status text, p_granskad boolean, p_mandat text[], p_projekt text) returns void
language plpgsql as $f$
declare k uuid := (select kampanj from p526); p uuid := (select projekt from p526);
begin
  set local session_replication_role = replica;
  delete from zeus_utskick_kampanjer where id = k;
  delete from zeus_projektmandat where project_id = p;
  delete from board_projects where id = p;
  insert into board_projects (id, name, status) values (p, 'prov526', p_projekt);
  insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, budget_utskick_sek, mandat)
  values (p, gen_random_uuid(), gen_random_uuid(), repeat('a', 64), 1, 0, 0, 1, p_mandat);
  if p_status is not null then
    insert into zeus_utskick_kampanjer (id, project_id, status, granskad_at, avsandare)
    values (k, p, p_status, case when p_granskad then now() end, case when p_granskad then '{"namn": "prov"}'::jsonb end);
  end if;
  set local session_replication_role = origin;
end $f$;
do $p$
declare r record; v text;
begin
  if zeus_utskick_har_arbete_526() then raise exception '526: basen har redan en kampanj'; end if;
  for r in select * from (values
      ('ingen kampanj',                 null,                false, '{utskick}'::text[],   'aktiv',  false),
      ('utkast',                        'utkast',            false, '{utskick}'::text[],   'aktiv',  true),
      ('aktiv, granskad, med mandat',   'aktiv',             true,  '{utskick}'::text[],   'aktiv',  true),
      ('aktiv utan granskning',         'aktiv',             false, '{utskick}'::text[],   'aktiv',  false),
      ('aktiv utan mandat',             'aktiv',             true,  '{publicera}'::text[], 'aktiv',  false),
      ('väntar på ägarens granskning',  'vantar_granskning', true,  '{utskick}'::text[],   'aktiv',  false),
      ('pausad kampanj',                'pausad',            true,  '{utskick}'::text[],   'aktiv',  false),
      ('utkast i ett pausat projekt',   'utkast',            false, '{utskick}'::text[],   'pausad', false)
    ) x(fall, status, granskad, mandat, projekt, arbete) loop
    perform pg_temp.kampanj526(r.status, r.granskad, r.mandat, r.projekt);
    if zeus_utskick_har_arbete_526() is distinct from r.arbete then raise exception '526: %: fel svar', r.fall; end if;
    -- Självtestet kör schemaläggaren på riktigt: uppdrag och körningsdag följer svaret, andra scheman skapas alltid.
    select string_agg(test || ': ' || detalj, '; ') into v from zeus_selftest_utskick_kampanj_526() where ok is not true;
    if v is not null then raise exception '526: %: %', r.fall, v; end if;
    select detalj into v from zeus_selftest_utskick_kampanj_526() limit 1;
    if v is distinct from format('kampanj %s, uppdrag %s', r.arbete, r.arbete) then raise exception '526: %: %', r.fall, v; end if;
  end loop;
  if exists (select 1 from agent_schedules where name like 'selftest-526%') then raise exception '526: självtestet lämnade scheman'; end if;
end $p$;
select 'utskick 526: ok';
rollback;
