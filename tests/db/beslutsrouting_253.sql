-- 253: beslutskön bara för affärsbeslut och ägaråtgärder (Tobias 2026-11-06). Självtestet
-- zeus_selftest_beslutsrouting_253 ska vara grönt i alla 16 delar, och de ersatta självtesten för 217
-- (zeus_selftest_larm_217) och 246 (zeus_selftest_merge_auto_246) ska också vara gröna. Migrationen är idempotent.
-- Mutationsproven tar bort det 253 lägger till eller försvagar spärrarna (routningen, klassen, reglerna, ärendets
-- dubblettskydd, kvittot och dess oberoende, ersatta head, vakterna, mandatet och ägarens session, svaret,
-- rättigheterna); varje mutation ska ge rött i rätt prov (selftest.sh skriver ut antalet). Varje mutation görs i en egen
-- transaktion och rullas tillbaka.
\set ON_ERROR_STOP on
begin;
do $$
declare
  r record; fel text := ''; n int := 0; t text; fore text; efter text;
begin
  select md5(coalesce((select count(*)::text from zeus_agarbeslut), '') || coalesce((select count(*)::text from zeus_arende), '')
          || coalesce((select count(*)::text from zeus_leveranskvitto), '') || coalesce((select count(*)::text from zeus_mandat), '')
          || coalesce((select string_agg(x.id::text || x.status || coalesce(x.svar, '-'), '|' order by x.id) from zeus_agarbeslut x), ''))
    into fore;
  for r in select * from zeus_selftest_beslutsrouting_253() loop
    n := n + 1;
    if r.ok is not true then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  foreach t in array array['zeus_selftest_larm_217', 'zeus_selftest_merge_auto_246'] loop
    for r in execute format('select * from %I()', t) loop
      if r.ok is not true then fel := fel || t || ': ' || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
    end loop;
  end loop;
  select md5(coalesce((select count(*)::text from zeus_agarbeslut), '') || coalesce((select count(*)::text from zeus_arende), '')
          || coalesce((select count(*)::text from zeus_leveranskvitto), '') || coalesce((select count(*)::text from zeus_mandat), '')
          || coalesce((select string_agg(x.id::text || x.status || coalesce(x.svar, '-'), '|' order by x.id) from zeus_agarbeslut x), ''))
    into efter;
  if fel <> '' then raise exception '253: självtestet är rött: %', fel; end if;
  if n <> 16 then raise exception '253: självtestet gav % rader, väntade 16', n; end if;
  if fore <> efter then raise exception '253: självtestet lämnade frågor, ärenden, kvitton eller mandat efter sig'; end if;
end $$;
rollback;

-- Migrationen är idempotent: en andra körning ändrar inte reglerna, mandatet, definitionerna eller svaren.
begin;
create temp table fore_253 as
  select md5((select string_agg(to_jsonb(g)::text, '|' order by g.prioritet) from zeus_beslut_regel g)
             || (select count(*)::text from zeus_mandat) || (select count(*)::text from zeus_mandat_logg)
             || pg_get_functiondef('zeus_merge_vakt()'::regprocedure) || pg_get_functiondef('zeus_ddl_vakt()'::regprocedure)
             || pg_get_functiondef('zeus_agarbeslut_routning()'::regprocedure)
             || (select pg_get_constraintdef(oid) from pg_constraint where conname = 'zeus_sjalvandring_vad_check')
             || coalesce((select string_agg(x.id::text || coalesce(x.svar, '-') || x.status, '|' order by x.id) from zeus_agarbeslut x), '')) as h;
\ir ../../supabase/migrations/253_beslutsrouting.sql
do $$
begin
  if (select h from fore_253) <> md5((select string_agg(to_jsonb(g)::text, '|' order by g.prioritet) from zeus_beslut_regel g)
             || (select count(*)::text from zeus_mandat) || (select count(*)::text from zeus_mandat_logg)
             || pg_get_functiondef('zeus_merge_vakt()'::regprocedure) || pg_get_functiondef('zeus_ddl_vakt()'::regprocedure)
             || pg_get_functiondef('zeus_agarbeslut_routning()'::regprocedure)
             || (select pg_get_constraintdef(oid) from pg_constraint where conname = 'zeus_sjalvandring_vad_check')
             || coalesce((select string_agg(x.id::text || coalesce(x.svar, '-') || x.status, '|' order by x.id) from zeus_agarbeslut x), '')) then
    raise exception '253: en andra körning av migrationen ändrade något';
  end if;
end $$;
rollback;

create function pg_temp.rott(p_mutation text, p_fall int[]) returns text language plpgsql as $$
declare v_rott int[];
begin
  select array_agg(n::int order by n) into v_rott
    from zeus_selftest_beslutsrouting_253() with ordinality t(test, ok, detalj, n) where ok is not true;
  if v_rott is null or not (v_rott @> p_fall) then
    raise exception '253: mutationen (%) fångades inte: röda fall %, väntade %', p_mutation, coalesce(v_rott::text, 'inga'), p_fall;
  end if;
  return p_mutation || ' fångas av ' || p_fall::text;
end $$;
create function pg_temp.mutera253(p_fn regprocedure, p_gammal text, p_ny text, p_fall int[], p_namn text) returns text
language plpgsql as $$
declare v_def text := pg_get_functiondef(p_fn);
begin
  if position(p_gammal in v_def) = 0 then raise exception 'mutationen (%) hittar inte texten', p_namn; end if;
  execute replace(v_def, p_gammal, p_ny);
  return pg_temp.rott(p_namn, p_fall);
end $$;

-- A. Routningen släpper igenom tekniska frågor (som före 253): prov 2, 3, 4 och 5 röda.
begin;
select pg_temp.mutera253('zeus_agarbeslut_routning()', 'if new.beslutsklass in (''affar'', ''agaratgard'') then', 'if true then',
                         array[2, 3, 4, 5], 'routningen av');
rollback;
-- B. Okänd klass blir en fråga: prov 2 rött.
begin;
select pg_temp.mutera253('zeus_beslut_klass(text,text,jsonb)',
                         'return jsonb_build_object(''klass'', ''teknisk'', ''arende_klass'', ''arbete'', ''kategori'', v_kat, ''regel_id'', null,',
                         'return jsonb_build_object(''klass'', ''affar'', ''arende_klass'', null, ''kategori'', v_kat, ''regel_id'', null,',
                         array[2], 'okänd klass blir en fråga');
rollback;
-- C. Stoppvaktens budget över mandatet blir tekniskt: prov 5 rött.
begin;
update zeus_beslut_regel set klass = 'teknisk', arende_klass = 'arbete', ny_kategori = null where prioritet = 31;
select pg_temp.rott('stoppvaktens budgetfråga leds om', array[5]);
rollback;
-- D. Modellbudgeten blir teknisk: prov 6 rött.
begin;
update zeus_beslut_regel set klass = 'teknisk', arende_klass = 'arbete', ny_kategori = null where prioritet = 30;
select pg_temp.rott('modellbudgeten leds om', array[6]);
rollback;
-- E. Fasgrinden blir teknisk: prov 7 rött (steg_begar kan inte spara begäran utan frågans id).
begin;
update zeus_beslut_regel set klass = 'teknisk', arende_klass = 'arbete', ny_kategori = null where prioritet = 40;
select pg_temp.rott('fasgrinden leds om', array[7]);
rollback;
-- F. Ägarens egen åtgärd blir teknisk: prov 9 rött.
begin;
update zeus_beslut_regel set klass = 'teknisk', arende_klass = 'arbete', ny_kategori = null where prioritet = 41;
select pg_temp.rott('ägarens återställning leds om', array[9]);
rollback;
-- G. Stoppvaktens fel i felkön blir en fråga: prov 5 rött.
begin;
update zeus_beslut_regel set klass = 'affar', arende_klass = null, ny_kategori = 'prov' where prioritet = 33;
select pg_temp.rott('felkön till kön', array[5]);
rollback;
-- H. Ingen arende_id i zeus_stoppvakt: prov 5 rött.
begin;
alter table zeus_stoppvakt disable trigger zeus_stoppvakt_arende;
select pg_temp.rott('stoppvakten utan ärende', array[5]);
rollback;
-- I. Samma incident ger ett nytt ärende varje gång: prov 4 rött.
begin;
select pg_temp.mutera253('zeus_beslut_arende_ur_fraga(jsonb,jsonb)', '|| coalesce(p_rad ->> ''project_id'', '''') || ''|'' || (p_rad ->> ''rubrik'')),',
                         '|| coalesce(p_rad ->> ''project_id'', '''') || ''|'' || (p_rad ->> ''rubrik'') || clock_timestamp()::text),',
                         array[4], 'dubbletten ger ett nytt ärende');
rollback;
-- J. skapa_v2 tappar kategorin: prov 3 rött.
begin;
select pg_temp.mutera253('zeus_agarbeslut_skapa_v2(jsonb)', 'p ->> ''kategori'')  -- 253', 'null)  -- 253', array[3], 'kategorin tappas');
rollback;
-- K. Mergevakten ser inte kvittot: prov 10 rött.
begin;
select pg_temp.mutera253('zeus_merge_vakt()', 'v_kvitto := zeus_leveranskvitto_for_merge(r.sha, r.pr_nummer);', 'v_kvitto := null;',
                         array[10], 'mergevakten utan kvitto');
rollback;
-- L. Ett kvitto med en fil i C-listan räcker: prov 10 rött.
begin;
select pg_temp.mutera253('zeus_leveranskvitto_for_merge(text,int)', 'and cardinality(k.c_lista) = 0 and k.ersatt_at is null',
                         'and k.ersatt_at is null', array[10], 'C-listan prövas inte');
rollback;
-- M. Mergevakten ställer frågan som i 217 i stället för ärendet: prov 10 rött.
begin;
select pg_temp.mutera253('zeus_merge_vakt()', E'      n_arenden := n_arenden + 1;\n',
                         E'      v_fraga := zeus_agarbeslut_skapa(''merge_pr'', ''Merge utanför verkställaren: PR #'' || r.pr_nummer, ''Mutation: frågan som förut.'', ''Känt i efterhand.'', ''Claude utreder.'', r.pr_nummer, null, null, ''merge_vakt'');\n      n_arenden := n_arenden + 1;\n',
                         array[10], 'frågan som förut');
rollback;
-- N. Samma leverantör för byggare och granskare godtas: prov 11 rött.
begin;
alter table zeus_leveranskvitto drop constraint zeus_leveranskvitto_oberoende;
select pg_temp.mutera253('zeus_leveranskvitto_registrera(jsonb)',
                         'if coalesce(p ->> ''byggare_leverantor'', '''') = coalesce(p ->> ''granskare_leverantor'', '''') then',
                         'if false then', array[11], 'oberoendet prövas inte');
rollback;
-- O. CI på en annan sha godtas: prov 11 rött.
begin;
alter table zeus_leveranskvitto drop constraint zeus_leveranskvitto_samma_sha;
select pg_temp.mutera253('zeus_leveranskvitto_registrera(jsonb)',
                         'if lower(coalesce(p ->> ''ci_sha'', '''')) <> v_head or lower(coalesce(p ->> ''granskning_sha'', '''')) <> v_head then',
                         'if false then', array[11], 'CI på annan sha');
rollback;
-- P. Mandatet prövas inte för kvittot: prov 11 rött.
begin;
select pg_temp.mutera253('zeus_leveranskvitto_registrera(jsonb)', E'  if v_atgard not in (''merge'', ''migration'')\n     or not zeus_mandat_giltigt(',
                         E'  if v_atgard not in (''merge'', ''migration'')\n     or false and not zeus_mandat_giltigt(', array[11], 'mandatet prövas inte');
rollback;
-- Q. Vem som helst registrerar ett kvitto: prov 11 rött.
begin;
select pg_temp.mutera253('zeus_leveranskvitto_registrera(jsonb)', 'if zeus_request_role() <> ''service_role'' then', 'if false then',
                         array[11], 'rollspärren för kvittot borta');
rollback;
-- R. En ny head ersätter inte det äldre kvittot: prov 12 rött.
begin;
select pg_temp.mutera253('zeus_leveranskvitto_registrera(jsonb)',
                         'where repo = v_repo and pr_nummer = v_pr and head_sha <> v_head and merge_sha is null and ersatt_at is null;',
                         'where false;', array[12], 'ingen ersatt head');
rollback;
-- S. DDL-vakten ser inte kvittot: prov 13 rött.
begin;
select pg_temp.mutera253('zeus_ddl_vakt()', 'v_kvitto := zeus_leveranskvitto_for_migration(v_nr, v_md5);', 'v_kvitto := null;',
                         array[13], 'DDL-vakten utan kvitto');
rollback;
-- T. Kvittot för migrationen prövar inte filens md5: prov 13 rött.
begin;
select pg_temp.mutera253('zeus_leveranskvitto_for_migration(text,text)', 'and k.migration_md5 = lower(p_md5)', '',
                         array[13], 'md5 prövas inte');
rollback;
-- U. Ett ärende per sats i stället för per migration: prov 13 rött.
begin;
select pg_temp.mutera253('zeus_ddl_vakt()', 'v_signatur := coalesce(''ddl:migration:'' || v_nr,', 'v_signatur := coalesce(''ddl:sats:'' || clock_timestamp() || v_nr,',
                         array[13], 'ett ärende per sats');
rollback;
-- V. Mandatet ändras utan ägarens session: prov 14 rött.
begin;
select pg_temp.mutera253('zeus_mandat_satt(jsonb)', 'if not zeus_agarens_session() then', 'if false then', array[14], 'mandatet utan ägaren');
rollback;
-- W. Direkt SQL räknas som ägarens session: prov 14 rött.
begin;
select pg_temp.mutera253('zeus_agarens_session()', 'select zeus_request_role() = ''authenticated'' and public.is_admin()',
                         'select zeus_request_role() = '''' or public.is_admin()', array[14], 'direkt SQL som ägaren');
rollback;
-- X. Mandatet ändras direkt i tabellen: prov 14 rött.
begin;
alter table zeus_mandat disable trigger zeus_mandat_guard;
select pg_temp.rott('mandatets spärr av', array[14]);
rollback;
-- Y. Svaret kan ändras: prov 15 rött.
begin;
select pg_temp.mutera253('zeus_agarbeslut_svar_spara()', 'if old.svar is not null and (new.svar is distinct from old.svar',
                         'if false and (new.svar is distinct from old.svar', array[15], 'svaret ändras');
rollback;
-- Z. Ett svar sparas utan ägaren: prov 15 rött.
begin;
select pg_temp.mutera253('zeus_agarbeslut_svar_spara()', 'and new.status in (''ja'', ''nej'') and public.is_admin() then',
                         'and new.status in (''ja'', ''nej'') then', array[15], 'svar utan ägaren');
rollback;
-- AA. Ett svar som skrivs in vid insert behålls: prov 15 rött.
begin;
select pg_temp.mutera253('zeus_agarbeslut_svar_spara()', E'    new.svar := null; new.svar_av := null;\n', '', array[15], 'påhittat svar vid insert');
rollback;
-- AB. authenticated registrerar kvitton: prov 16 rött.
begin;
grant execute on function zeus_leveranskvitto_registrera(jsonb) to authenticated;
select pg_temp.rott('authenticated registrerar kvitton', array[16]);
rollback;
-- AC. service_role skriver ärenden direkt: prov 16 rött.
begin;
grant insert on zeus_arende to service_role;
select pg_temp.rott('service_role skriver ärenden', array[16]);
rollback;
-- AD. service_role ändrar mandatet: prov 16 rött.
begin;
grant execute on function zeus_mandat_satt(jsonb) to service_role;
select pg_temp.rott('service_role kör zeus_mandat_satt', array[16]);
rollback;
