-- 503 i X7:s driftlika bas: mandatprovet (334) är grönt med 466:s krav, kraven gäller fortfarande och återställningen
-- ger tillbaka det kända felet. Allt rullas tillbaka.
begin;
create function pg_temp.svit503() returns text language sql as $f$
  select count(*) filter (where ok) || '/' || count(*) from zeus_selftest_mandat_tillagg_334();
$f$;
do $$ begin
  if pg_temp.svit503() <> '10/10' then
    raise exception '503: mandatprovet gav %: %', pg_temp.svit503(),
      (select string_agg(test || ': ' || detalj, '; ') from zeus_selftest_mandat_tillagg_334() where ok is not true);
  end if;
end $$;

-- Negativa fall: samma mandat, men mätkontraktet saknas helt eller saknar en av 466:s sju uppgifter.
create function pg_temp.projekt503(p_namn text, p_kontrakt jsonb) returns uuid language plpgsql as $f$
declare pid uuid; ide uuid;
begin
  insert into board_projects (name, thesis, status) values (p_namn, 'Prov 503.', 'aktiv') returning id into pid;
  perform set_config('zeus.ide_fn', '1', true);
  insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
  values ((select id from zeus_workspaces where slug = 'zeus'), p_namn, '{"problem": "Prov 503."}', 'import', 'godkand', pid)
  returning id into ide;
  update board_projects set projektklass = 'intakt' where id = pid;
  insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek,
                                  budget_utskick_sek, mandat, kommentar, kalla, intakt_modell, primart_matt, mal, matkontrakt)
  values (pid, ide, 0, 0, 0, 0, array['publicera', 'organiskt', 'salja'], 'Prov 503.', 'import', 'abonnemang', 'prov', 'prov',
          p_kontrakt);
  perform set_config('zeus.ide_fn', '', true);
  return pid;
end $f$;
do $$
declare
  helt jsonb := '{"besok":"prov","start":"prov","anmalan":"prov","konto":"prov","aktiv":"prov","utm":"prov","kalla":"prov"}';
  falt text; pid uuid;
begin
  update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
  -- Kontroll: med hela kontraktet är alla tre tillåtna, så ett nej nedan beror på kontraktet.
  pid := pg_temp.projekt503('Prov 503 helt', helt);
  if (zeus_projekt_mandat_tillater(pid, 'publicera') and zeus_projekt_mandat_tillater(pid, 'organiskt')
      and zeus_projekt_mandat_tillater(pid, 'salja')) is not true then
    raise exception '503: helt mätkontrakt nekades';
  end if;
  foreach falt in array array['allt', 'besok', 'start', 'anmalan', 'konto', 'aktiv', 'utm', 'kalla'] loop
    pid := pg_temp.projekt503('Prov 503 utan ' || falt, case when falt = 'allt' then null else helt - falt end);
    if zeus_projekt_mandat_tillater(pid, 'salja') or zeus_projekt_mandat_tillater(pid, 'organiskt') then
      raise exception '503: mandat utan mätkontrakt (%) tilläts', falt;
    end if;
    if zeus_projekt_mandat_tillater(pid, 'publicera') is not true then
      raise exception '503: publicera nekades utan mätkontrakt (%)', falt;
    end if;
  end loop;
end $$;

-- Återställningen ger källan före 503 (rött, 7/10) och ominstallationen 10/10.
\ir ../../supabase/rollback/503_provfixturer_matkontrakt.sql
do $$ begin
  if (select md5(prosrc) from pg_proc where oid = 'public.zeus_selftest_mandat_tillagg_334()'::regprocedure)
       <> '099f3f013e8f4cd27e71d31149f304f5' or pg_temp.svit503() <> '7/10' then
    raise exception '503: återställningen gav %', pg_temp.svit503();
  end if;
end $$;
\ir ../../supabase/migrations/503_provfixturer_matkontrakt.sql
do $$ begin
  if pg_temp.svit503() <> '10/10' then raise exception '503: ominstallationen gav %', pg_temp.svit503(); end if;
end $$;
rollback;
\echo '503 OK: 10/10, mätkontraktet krävs, återställning och ominstallation'
