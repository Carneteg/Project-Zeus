-- 512 på den driftlika basen: felet återskapas, rättas, omplaneringens delning (427) håller, mutationer fälls och
-- återställningen är exakt.
\set ON_ERROR_STOP on
begin;
-- Ett projekt vars målprofil trycker ut gapet ur underlaget: lång karaktär, och sista steget är ägarens. Raderna läggs
-- utan triggrar, eftersom vägen dit (analys och ägarens Proceed) inte är det som prövas.
create temp table prov512(p uuid, a uuid);
insert into prov512 values (gen_random_uuid(), gen_random_uuid());
set local session_replication_role = replica;
insert into board_projects (id, name, thesis, status) select p, 'Hela gapet 512', 'Prov för 512.', 'aktiv' from prov512;
insert into zeus_projekt_forstaelse (project_id, kalla) select p, 'svep' from prov512;
insert into zeus_projektanalys (id, project_id, version, omgang, mall_version, kalla, status, rapport, framtid, gap, intakt_db, citat)
  select a, p, 1, 1, 1, 'agare_import', 'godkand',
         '{"nulage":{"finns":[{"text":"En idé."}]},"action_plan":[{"nr":1,"text":"Gammalt steg."},{"nr":3,"text":"Gammalt steg tre."}]}',
         '{}', '[]', '{}', 0 from prov512;
insert into zeus_malprofil (project_id, version, status, profil, gap, intakt_3m_sek, intakt_12m_sek, analys_id, kalla)
  select p, 1, 'gallande', jsonb_build_object('karaktar', repeat('lång karaktär ', 250)),
         '[{"nr":1,"typ":"bygg","steg":"PROV512 databas","klass":"A","utfall":"sparas","flyttar":"validering"},
           {"nr":2,"typ":"agare","steg":"PROV512 bjuder in","klass":"B","utfall":"testat","flyttar":"validering"}]',
         0, 0, a, 'agare' from prov512;
set local session_replication_role = origin;
do $$ begin
  if length(zeus_projekt_kontext_text((select p from prov512), 2200)) is distinct from 2200
     or strpos(zeus_projekt_kontext_text((select p from prov512), 2200), 'PROV512') > 0 then
    raise exception '512: felet gick inte att återskapa';
  end if;
end $$;
\ir ../../supabase/migrations/512_hela_gapet.sql
do $$
declare
  p uuid := (select x.p from prov512 x);
  k text := pg_get_functiondef('public.zeus_kontext_klipp_512(text,text,integer)'::regprocedure);
  t text; mal text; d jsonb; m text; n int;
begin
  select count(*) filter (where ok) into n from zeus_selftest_hela_gapet_512();
  if n <> 5 then raise exception '512: självtest %/5', n; end if;
  foreach n in array array[1500, 2000, 2200] loop
    t := zeus_projekt_kontext_text(p, n);
    if strpos(t, '1. PROV512 databas') = 0 or strpos(t, '2. PROV512 bjuder in') = 0
       or strpos(t, '[ägarens steg i beslutskön, byggs inte]') = 0 or strpos(t, 'PROJEKTETS BASLINJE') <> 1 then
      raise exception '512: gapet saknas vid %: %', n, right(t, 400);
    end if;
  end loop;
  if zeus_projekt_kontext_text(p, 1200) like '%PROV512%' or length(zeus_projekt_kontext_text(p, 1200)) <> 1200 then
    raise exception '512: stoppvaktens korta text ändrades';
  end if;
  -- Hela planeringsmålet bär stegen, och 427 delar och bygger ihop det exakt.
  mal := zeus_planeringsmal_baslinje(p, E'Planera.\n\nRegler: inga.');
  d := zeus_stopp_baslinje_dela_427(p, mal);
  if strpos(mal, '2. PROV512 bjuder in') = 0 or d ->> 'grund' <> E'Planera.\n\nRegler: inga.'
     or zeus_planeringsmal_baslinje(p, d ->> 'grund') <> mal then
    raise exception '512: planeringsmålet går inte att dela';
  end if;
  foreach m in array array[
    replace(k, 'p_huvud || p_gap) <= greatest(p_max, 200)', 'p_huvud || p_gap) <= 100000'),
    replace(k, '< 1500', '< 100'),
    replace(k, 'left(p_huvud, p_max) ||', 'p_huvud ||')] loop
    if m = k then raise exception '512: mutationen ändrade ingenting'; end if;
    execute m;
    if not exists (select from zeus_selftest_hela_gapet_512() where not ok) then raise exception '512: mutant överlevde'; end if;
    execute k;
  end loop;
end $$;
\ir ../../supabase/rollback/512_hela_gapet.sql
do $$ begin
  if md5(pg_get_functiondef('public.zeus_projekt_kontext_text(uuid,integer)'::regprocedure)) <> '34a5ae06fc3d5cec0dbe9dc13251b07b'
     or to_regprocedure('public.zeus_kontext_klipp_512(text,text,integer)') is not null
     or to_regprocedure('public.zeus_selftest_hela_gapet_512()') is not null then
    raise exception '512: återställningen är inte exakt';
  end if;
end $$;
\ir ../../supabase/rollback/512_hela_gapet.sql
rollback;
\echo '512 OK: felet återskapat, självtest 5/5, hela gapet i planering och byggorder, 427 delar målet, 3 mutationer, exakt återställning'
