-- 264: stillastående reservationer i växeln släpps som osaker. Självtestet zeus_selftest_reservation_264 ska vara grönt i
-- alla nio delar och lämna inget efter sig, migrationen ska tåla en andra körning, och varje mutation ska ge rött i rätt
-- prov: klockan, gränsen, beloppet och statusen, loggen, idempotensen, omfånget, svepet, ångra, rättigheterna och
-- vaktens enda tid för släppet och kontrollerna.
-- Låset (for update skip locked) prövas med två sessioner i reservation_las_264.sh. selftest.sh räknar mutationerna.
-- Varje mutation görs i en egen transaktion och rullas tillbaka. Körs med cd tests/db (\ir).
\set ON_ERROR_STOP on
begin;
do $$
declare
  r record; fel text := ''; n int := 0; fore text; efter text;
begin
  select md5(coalesce((select count(*)::text from zeus_vaxel_log), '') || coalesce((select count(*)::text from agent_events), '')
          || coalesce((select count(*)::text from zeus_sjalvandring), '') || coalesce((select count(*)::text from zeus_arende), '')
          || coalesce((select count(*)::text from agent_tasks), '') || coalesce((select count(*)::text from zeus_beteendevakt_logg), '')
          || coalesce((select string_agg(x.id::text || x.status || x.kostnad_sek, '|' order by x.id) from zeus_vaxel_log x), ''))
    into fore;
  for r in select * from zeus_selftest_reservation_264() loop
    n := n + 1;
    if r.ok is not true then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  select md5(coalesce((select count(*)::text from zeus_vaxel_log), '') || coalesce((select count(*)::text from agent_events), '')
          || coalesce((select count(*)::text from zeus_sjalvandring), '') || coalesce((select count(*)::text from zeus_arende), '')
          || coalesce((select count(*)::text from agent_tasks), '') || coalesce((select count(*)::text from zeus_beteendevakt_logg), '')
          || coalesce((select string_agg(x.id::text || x.status || x.kostnad_sek, '|' order by x.id) from zeus_vaxel_log x), ''))
    into efter;
  if fel <> '' then raise exception '264: självtestet är rött: %', fel; end if;
  if n <> 9 then raise exception '264: självtestet gav % rader, väntade 9', n; end if;
  if fore <> efter then raise exception '264: självtestet lämnade växelrader, händelser, självändringar, ärenden eller uppdrag efter sig'; end if;
end $$;
rollback;

-- Migrationen är idempotent: en andra körning ändrar inga rader eller villkor, och självtestet är grönt efteråt
-- (DDL-vaktens ärende och självändring för själva körningen, 253, räknas inte).
begin;
create temp table fore_264 as
  select (select count(*) from zeus_sjalvandring where vad <> 'arende') as sj, (select count(*) from zeus_vaxel_log where status = 'reserverad') as res,
         (select pg_get_constraintdef(oid) from pg_constraint where conname = 'zeus_sjalvandring_vad_check') as vad,
         (select pg_get_constraintdef(oid) from pg_constraint where conname = 'zeus_vaxel_avstam_context_target_status_check') as mal;
\ir ../../supabase/migrations/264_reservationer_slapps.sql
do $$
begin
  if (select (sj, res, vad, mal) from fore_264)
     is distinct from ((select count(*) from zeus_sjalvandring where vad <> 'arende'), (select count(*) from zeus_vaxel_log where status = 'reserverad'),
                       (select pg_get_constraintdef(oid) from pg_constraint where conname = 'zeus_sjalvandring_vad_check'),
                       (select pg_get_constraintdef(oid) from pg_constraint where conname = 'zeus_vaxel_avstam_context_target_status_check')) then
    raise exception '264: en andra körning av migrationen ändrade rader eller villkor';
  end if;
  if (select count(*) from zeus_selftest_reservation_264() where ok is not true) <> 0 then
    raise exception '264: självtestet är rött efter en andra körning';
  end if;
end $$;
rollback;

create function pg_temp.rott(p_mutation text, p_fall int[]) returns text language plpgsql as $$
declare v_rott int[];
begin
  select array_agg(n::int order by n) into v_rott
    from zeus_selftest_reservation_264() with ordinality t(test, ok, detalj, n) where ok is not true;
  if v_rott is null or not (v_rott @> p_fall) then
    raise exception '264: mutationen (%) fångades inte: röda fall %, väntade %', p_mutation, coalesce(v_rott::text, 'inga'), p_fall;
  end if;
  return p_mutation || ' fångas av ' || p_fall::text;
end $$;
create function pg_temp.mutera264(p_fn regprocedure, p_gammal text, p_ny text, p_fall int[], p_namn text) returns text
language plpgsql as $$
declare v_def text := pg_get_functiondef(p_fn);
begin
  if position(p_gammal in v_def) = 0 then raise exception 'mutationen (%) hittar inte texten', p_namn; end if;
  execute replace(v_def, p_gammal, p_ny);
  return pg_temp.rott(p_namn, p_fall);
end $$;

-- A. Ett nu i framtiden godtas av alla (ingen klämning till databasens klocka): prov 1 och 9 röda.
begin;
select pg_temp.mutera264('zeus_reservation_nu(timestamptz)', 'least(coalesce(p_nu, now()), now())', 'coalesce(p_nu, now())',
  array[1, 9], 'nu utan klämning');
rollback;
-- A2. Släppet räknar med det råa nu i stället för zeus_reservation_nu: prov 1 rött.
begin;
select pg_temp.mutera264('zeus_reservation_slapp(uuid[],timestamptz)', 'v_nu timestamptz := zeus_reservation_nu(p_nu);',
  'v_nu timestamptz := coalesce(p_nu, now());', array[1], 'släppet utan klämning');
rollback;
-- A3. Provflaggan gäller även för service_role (rollvillkoret borta): prov 9 rött.
begin;
select pg_temp.mutera264('zeus_reservation_nu(timestamptz)', 'select case when zeus_request_role() = ''''', 'select case when true',
  array[9], 'provflaggan utan rollvillkor');
rollback;
-- B. Gränsen tar det minsta värdet i stället för det största: prov 2 rött.
begin;
select pg_temp.mutera264('zeus_reservation_grans_min()', 'select greatest(', 'select least(', array[2], 'gränsen med least');
rollback;
-- C. Gränsen bortser från vaxel.timeout_s: prov 2 rött.
begin;
select pg_temp.mutera264('zeus_reservation_grans_min()', 'ceil(2 * greatest(', 'ceil(0 * greatest(', array[2], 'gränsen utan timeout');
rollback;
-- D. Gränsen utan golvet på 60 minuter: prov 2 rött.
begin;
select pg_temp.mutera264('zeus_reservation_grans_min()', E'    60,\n', E'    1,\n', array[2], 'gränsen utan golv');
rollback;
-- E. Gränsen jämförs inte (allt släpps direkt): prov 1 och 2 röda.
begin;
select pg_temp.mutera264('zeus_reservation_slapp(uuid[],timestamptz)', 'and x.created_at < v_nu - make_interval(mins => v_grans)', '',
  array[1, 2], 'ingen ålder');
rollback;
-- F. Släppet sätter klar i stället för osaker (en påhittad kostnad): prov 3 rött.
begin;
select pg_temp.mutera264('zeus_reservation_slapp(uuid[],timestamptz)', 'set status = ''osaker'', fel = v_fel', 'set status = ''klar'', fel = v_fel',
  array[2, 3], 'klar i stället för osaker');
rollback;
-- G. Släppet nollar beloppet: grinden (164) nekar, raden släpps inte, prov 3 rött.
begin;
select pg_temp.mutera264('zeus_reservation_slapp(uuid[],timestamptz)', 'set status = ''osaker'', fel = v_fel',
  'set status = ''osaker'', kostnad_sek = 0, fel = v_fel', array[3], 'beloppet nollas');
rollback;
-- H. Felet får ingen rad om släppet: prov 3 rött.
begin;
select pg_temp.mutera264('zeus_reservation_slapp(uuid[],timestamptz)', 'set status = ''osaker'', fel = v_fel', 'set status = ''osaker''',
  array[3], 'ingen rad i fel');
rollback;
-- I. Släppet loggas under en annan nyckel i zeus_sjalvandring: prov 3 och 6 röda.
begin;
select pg_temp.mutera264('zeus_reservation_slapp(uuid[],timestamptz)', 'values (''reservation'', v_proj, ''vaxel:'' || l.id,',
  'values (''reservation'', v_proj, ''x:'' || l.id,', array[3, 6], 'loggen utan nyckel');
rollback;
-- J. Ingen händelse vaxel_reservation_slappt: prov 3 rött.
begin;
select pg_temp.mutera264('zeus_reservation_slapp(uuid[],timestamptz)', 'values (l.task_id, ''vaxel_reservation_slappt'',',
  'values (l.task_id, ''vaxel_reservation_x'',', array[3], 'ingen händelse');
rollback;
-- L. Omfånget gäller inte: prov 4 rött.
begin;
select pg_temp.mutera264('zeus_reservation_slapp(uuid[],timestamptz)', 'and (p_omfang is null or x.task_id = any (p_omfang)',
  'and (true or x.task_id = any (p_omfang)', array[4], 'utan omfång');
rollback;
-- L2. Omfånget räknar board_project_id (som före granskningen), till skillnad från 262:s kontroll: prov 4 rött.
begin;
select pg_temp.mutera264('zeus_reservation_slapp(uuid[],timestamptz)', 'and t.projekt_id = any (p_omfang)))',
  'and (t.projekt_id = any (p_omfang) or t.board_project_id = any (p_omfang))))', array[4], 'omfånget med board_project_id');
rollback;
-- L3. Uppdragets status gäller inte (ett pågående uppdrags reservation släpps, som före granskningen): prov 4 rött.
begin;
select pg_temp.mutera264('zeus_reservation_slapp(uuid[],timestamptz)', 't.status in (''completed'', ''failed'', ''cancelled'', ''done_test'')',
  't.status is not null', array[4], 'pågående uppdrag släpps');
rollback;
-- L4. done_test räknas inte som avslutat (som före granskningen): prov 4 rött.
begin;
select pg_temp.mutera264('zeus_reservation_slapp(uuid[],timestamptz)', 't.status in (''completed'', ''failed'', ''cancelled'', ''done_test'')',
  't.status in (''completed'', ''failed'', ''cancelled'')', array[4], 'done_test släpps inte');
rollback;
-- M. Ett ångrat släpp släpps igen: prov 6 rött.
begin;
select pg_temp.mutera264('zeus_reservation_slapp(uuid[],timestamptz)', 'and s.angrad_at is not null', 'and false', array[6], 'ångrat släpps igen');
rollback;
-- N. Vem som helst släpper (rollspärren borta): prov 8 rött.
begin;
select pg_temp.mutera264('zeus_reservation_slapp(uuid[],timestamptz)', 'if zeus_request_role() not in (''service_role'', '''') then',
  'if false then', array[8], 'släppet utan rollspärr');
rollback;
-- O. Svepet släpper inte före kontrollerna (som före 264): prov 7 rött.
begin;
select pg_temp.mutera264('zeus_beteendevakt_kor(uuid[],timestamptz)', 'perform zeus_reservation_slapp(p_omfang, v_nu);  -- 264', 'null;',
  array[7], 'vakten utan släpp');
rollback;
-- O2. Kontrollerna får det råa nu (som före granskningen) medan släppet får den klämda tiden: prov 9 rött.
begin;
select pg_temp.mutera264('zeus_beteendevakt_kor(uuid[],timestamptz)', 'into r using p_omfang, v_nu;  -- 264', 'into r using p_omfang, p_nu;',
  array[9], 'kontrollerna med det råa nu');
rollback;
-- O3. Vakten loggar kord_at med det råa nu: prov 9 rött.
begin;
select pg_temp.mutera264('zeus_beteendevakt_kor(uuid[],timestamptz)', 'v_arende, v_nu);  -- 264', 'v_arende, p_nu);',
  array[9], 'kord_at med det råa nu');
rollback;
-- O4. Vakten klämmer inte alls (v_nu är det råa nu): prov 9 rött.
begin;
select pg_temp.mutera264('zeus_beteendevakt_kor(uuid[],timestamptz)', 'v_nu := zeus_reservation_nu(p_nu);  -- 264', 'v_nu := p_nu;',
  array[9], 'vakten utan klämning');
rollback;
-- P. Ångra utan ägarspärren: prov 6 rött.
begin;
select pg_temp.mutera264('zeus_reservation_angra(bigint)', 'if not public.is_admin() then', 'if false then', array[6], 'ångra utan is_admin');
rollback;
-- Q. Ångra återställer inte felet före släppet: prov 6 rött.
begin;
select pg_temp.mutera264('zeus_reservation_angra(bigint)', 'fel = s.bevis ->> ''fel_fore''', 'fel = fel', array[6], 'ångra utan felet före');
rollback;
-- R. Ångra sätter inte angrad_at: prov 6 rött.
begin;
select pg_temp.mutera264('zeus_reservation_angra(bigint)', 'update zeus_sjalvandring set angrad_at = now() where id = s.id;', '',
  array[6], 'ångra utan angrad_at');
rollback;
-- S. 163:s engångsbehörighet utan målet reserverad (som före 264): ångra nekas, prov 6 och 8 röda.
begin;
alter table zeus_vaxel_avstam_context drop constraint zeus_vaxel_avstam_context_target_status_check;
alter table zeus_vaxel_avstam_context add constraint zeus_vaxel_avstam_context_target_status_check check (target_status in ('klar', 'fel'));
select pg_temp.rott('engångsbehörigheten utan reserverad', array[6, 8]);
rollback;
-- T. service_role får släppa direkt: prov 8 rött.
begin;
grant execute on function zeus_reservation_slapp(uuid[], timestamptz) to service_role;
select pg_temp.rott('service_role släpper', array[8]);
rollback;
-- U. anon får ångra: prov 8 rött.
begin;
grant execute on function zeus_reservation_angra(bigint) to anon;
select pg_temp.rott('anon ångrar', array[8]);
rollback;
-- V. service_role får anropa zeus_reservation_nu: prov 8 rött.
begin;
grant execute on function zeus_reservation_nu(timestamptz) to service_role;
select pg_temp.rott('service_role läser nu', array[8]);
rollback;
