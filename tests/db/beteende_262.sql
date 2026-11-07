-- 262: Zeus beter sig som det är beslutat (beteendegranskningen 2026-11-07). Självtestet zeus_selftest_beteende_262 ska
-- vara grönt i alla nitton delar och lämna inget efter sig, migrationen ska tåla en andra körning, och varje mutation
-- ska ge rött i rätt prov: baslinjens körare (svepet, listan, intervallet, leasen, nödstoppet), fasgrinden (planens
-- mätbara klart när, ingen automatisk Lansering), lärandet (tröskeln, en signatur, system_ci) och var och en av
-- beteendevaktens sju kontroller, ärendet, stängningen och rättigheterna, och insikterna (belägg och eftermätning
-- för lärdomarna ur byggförsöken, äldre lärdomar som förut). selftest.sh räknar mutationerna. Varje
-- mutation görs i en egen transaktion och rullas tillbaka. Körs med cd tests/db (\ir).
\set ON_ERROR_STOP on
begin;
do $$
declare
  r record; fel text := ''; n int := 0; fore text; efter text;
begin
  select md5(coalesce((select count(*)::text from zeus_forsok), '') || coalesce((select count(*)::text from agent_events), '')
          || coalesce((select count(*)::text from zeus_agarbeslut), '') || coalesce((select count(*)::text from zeus_sjalvandring), '')
          || coalesce((select count(*)::text from zeus_arende), '') || coalesce((select count(*)::text from zeus_lardomar), '')
          || coalesce((select count(*)::text from zeus_start_logg), '') || coalesce((select count(*)::text from zeus_beteendevakt_logg), '')
          || coalesce((select string_agg(x.id::text || x.phase, '|' order by x.id) from board_projects x), ''))
    into fore;
  for r in select * from zeus_selftest_beteende_262() loop
    n := n + 1;
    if r.ok is not true then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  select md5(coalesce((select count(*)::text from zeus_forsok), '') || coalesce((select count(*)::text from agent_events), '')
          || coalesce((select count(*)::text from zeus_agarbeslut), '') || coalesce((select count(*)::text from zeus_sjalvandring), '')
          || coalesce((select count(*)::text from zeus_arende), '') || coalesce((select count(*)::text from zeus_lardomar), '')
          || coalesce((select count(*)::text from zeus_start_logg), '') || coalesce((select count(*)::text from zeus_beteendevakt_logg), '')
          || coalesce((select string_agg(x.id::text || x.phase, '|' order by x.id) from board_projects x), ''))
    into efter;
  if fel <> '' then raise exception '262: självtestet är rött: %', fel; end if;
  if n <> 19 then raise exception '262: självtestet gav % rader, väntade 19', n; end if;
  if fore <> efter then raise exception '262: självtestet lämnade försök, händelser, frågor, ärenden, lärdomar, starter eller projekt efter sig'; end if;
end $$;
rollback;

-- Migrationen är idempotent: en andra körning ger inga nya inställningar, ärenden, lärdomar eller starter (DDL-vaktens
-- ärende för själva körningen, 253, räknas inte).
begin;
create temp table fore_262 as
  select (select count(*) from zeus_installningar) as inst, (select count(*) from zeus_arende where kalla <> 'ddl_vakt') as arenden,
         (select count(*) from zeus_lardomar) as lardomar, (select count(*) from zeus_start_logg) as starter;
\ir ../../supabase/migrations/262_beteende.sql
do $$
begin
  if (select (inst, arenden, lardomar, starter) from fore_262)
     is distinct from ((select count(*) from zeus_installningar), (select count(*) from zeus_arende where kalla <> 'ddl_vakt'),
                       (select count(*) from zeus_lardomar), (select count(*) from zeus_start_logg)) then
    raise exception '262: en andra körning av migrationen ändrade inställningar, ärenden, lärdomar eller starter';
  end if;
  if (select count(*) from zeus_selftest_beteende_262() where ok is not true) <> 0 then
    raise exception '262: självtestet är rött efter en andra körning';
  end if;
end $$;
rollback;

create function pg_temp.rott(p_mutation text, p_fall int[]) returns text language plpgsql as $$
declare v_rott int[];
begin
  select array_agg(n::int order by n) into v_rott
    from zeus_selftest_beteende_262() with ordinality t(test, ok, detalj, n) where ok is not true;
  if v_rott is null or not (v_rott @> p_fall) then
    raise exception '262: mutationen (%) fångades inte: röda fall %, väntade %', p_mutation, coalesce(v_rott::text, 'inga'), p_fall;
  end if;
  return p_mutation || ' fångas av ' || p_fall::text;
end $$;
create function pg_temp.mutera262(p_fn regprocedure, p_gammal text, p_ny text, p_fall int[], p_namn text) returns text
language plpgsql as $$
declare v_def text := pg_get_functiondef(p_fn);
begin
  if position(p_gammal in v_def) = 0 then raise exception 'mutationen (%) hittar inte texten', p_namn; end if;
  execute replace(v_def, p_gammal, p_ny);
  return pg_temp.rott(p_namn, p_fall);
end $$;

-- A. Svepet startar inte underlagskön (som före 262): prov 1 rött.
begin;
select pg_temp.mutera262('zeus_moln_svep()', 'perform zeus_underlag_start(''svep'');', 'null;', array[1], 'svepet utan start');
rollback;
-- B. Provisioneringen saknas i listan: prov 1 och 2 röda.
begin;
select pg_temp.mutera262('zeus_workflow_dispatch(text,text,text)', ', ''zeus-project-infrastructure.yml'')', ')',
  array[1, 2], 'provisioneringen utanför listan');
rollback;
-- C. Ingen spärr per intervall: prov 1 rött (två starter).
begin;
select pg_temp.mutera262('zeus_underlag_start(text)', 'and l.skapad_at > now() - make_interval(mins => v_min)', 'and false',
  array[1], 'ingen spärr per intervall');
rollback;
-- D. Ett jobb med en giltig lease räknas som väntande: prov 3 rött.
begin;
select pg_temp.mutera262('zeus_underlag_start_vantar()', 'and (q.lease_until is null or q.lease_until <= clock_timestamp())', '',
  array[3], 'leasen ignoreras');
rollback;
-- E. Nödstoppet stoppar inte starten: prov 3 rött.
begin;
select pg_temp.mutera262('zeus_underlag_start(text)', 'if coalesce((zeus_installning(''nodstopp'') #>> ''{}'')::boolean, false) then',
  'if false then', array[3], 'starten utan nödstopp');
rollback;
-- F. Planens klart när räknas aldrig som mätbart (som före 262): prov 4 och 5 röda.
begin;
select pg_temp.mutera262('zeus_byggplan_klart_nar_matbart(jsonb)', 'select coalesce(jsonb_typeof(p_delar) = ''array''',
  'select coalesce(false and jsonb_typeof(p_delar) = ''array''', array[4, 5], 'planen räknas inte');
rollback;
-- G. En tom klart när-lista räknas som mätbar: prov 4 rött.
begin;
select pg_temp.mutera262('zeus_byggplan_klart_nar_matbart(jsonb)', 'and length(btrim(k #>> ''{}'')) >= 3', '',
  array[4], 'tomt kriterium räknas');
rollback;
-- H. Zeus höjer själv till Lansering: prov 6 rött.
begin;
select pg_temp.mutera262('zeus_steg_auto_max()', 'select 2', 'select 3', array[6], 'automatisk Lansering');
rollback;
-- I. fas_fast: ser aldrig en fas som står still: prov 7 rött.
begin;
select pg_temp.mutera262('zeus_beteende_fas_fast(uuid[],timestamptz)', 'where x.planer > 0', 'where x.planer > 0 and false',
  array[7], 'fas_fast blind');
rollback;
-- J. fas_fast: räknar projekt utan godkänd plan: prov 7 rött.
begin;
select pg_temp.mutera262('zeus_beteende_fas_fast(uuid[],timestamptz)', 'where x.planer > 0', 'where x.planer >= 0',
  array[7], 'fas_fast utan plan');
rollback;
-- K. Lärandet läser inte byggförsöken (som före 262): prov 8 rött.
begin;
select pg_temp.mutera262('zeus_larande_sammanstall()', 'having count(*) >= v_forsok_min', 'having count(*) >= v_forsok_min + 1000',
  array[8], 'lärandet utan byggförsök');
rollback;
-- L. En enda felsignatur ger en lärdom: prov 9 rött.
begin;
select pg_temp.mutera262('zeus_larande_sammanstall()', 'having count(*) >= v_forsok_min', 'having count(*) >= 1',
  array[9], 'en signatur räcker');
rollback;
-- M. 261:s systematiska CI-fel räknas mot byggarna: prov 9 rött.
begin;
select pg_temp.mutera262('zeus_larande_forsok_raknas(text,text)', '(''miljo'', ''system_ci'', ', '(''miljo'', ',
  array[9], 'system_ci räknas');
rollback;
-- N. Fältet systemfel (261) läses inte: prov 9 rött.
begin;
select pg_temp.mutera262('zeus_larande_forsok_raknas(text,text)', 'and coalesce(p_systemfel, '''') = ''''', '',
  array[9], 'systemfel ignoreras');
rollback;
-- O. leverans är alltid ok: prov 10 och 16 röda.
begin;
select pg_temp.mutera262('zeus_beteende_leverans(uuid[],timestamptz)', '''ok'', not (v_godkanda = 0 and v_fel >= v_min)', '''ok'', true',
  array[10, 16], 'leverans blind');
rollback;
-- P. leverans räknar inte misslyckade försök: prov 10 rött.
begin;
select pg_temp.mutera262('zeus_beteende_leverans(uuid[],timestamptz)', 'where f.resultat in (''fel'', ''underkand'')',
  'where f.resultat in (''stoppad'')', array[10], 'leverans utan fel');
rollback;
-- Q. ci_samma räknar miljöjobbet: prov 11 rött.
begin;
select pg_temp.mutera262('zeus_beteende_ci_samma(uuid[],timestamptz)', 'where r.jobb <> all (zeus_ci_miljojobb())', 'where true',
  array[11], 'ci_samma med miljöjobbet');
rollback;
-- R. ci_samma är alltid ok: prov 11 rött.
begin;
select pg_temp.mutera262('zeus_beteende_ci_samma(uuid[],timestamptz)', '''ok'', jsonb_array_length(v_jobb) = 0', '''ok'', true',
  array[11], 'ci_samma blind');
rollback;
-- S. arende_utan_forsok räknar ärenden med försök: prov 12 rött.
begin;
select pg_temp.mutera262('zeus_beteende_arende_utan_forsok(uuid[],timestamptz)', 'and a.forsok = 0 ', 'and a.forsok >= 0 ',
  array[12], 'ärenden med försök räknas');
rollback;
-- T. arende_utan_forsok ser aldrig ett gammalt ärende: prov 12 rött.
begin;
select pg_temp.mutera262('zeus_beteende_arende_utan_forsok(uuid[],timestamptz)', '''ok'', v_antal = 0', '''ok'', true',
  array[12], 'ärenden blind');
rollback;
-- U. teknisk_fraga läser bara den sparade klassen: prov 13 rött.
begin;
select pg_temp.mutera262('zeus_beteende_teknisk_fraga(uuid[],timestamptz)',
  ' or zeus_beslut_klass(b.typ, b.fragat_av, to_jsonb(b)) ->> ''klass'' = ''teknisk''', '', array[13], 'bara sparad klass');
rollback;
-- V. reservation ser fel status: prov 14 rött.
begin;
select pg_temp.mutera262('zeus_beteende_reservation(uuid[],timestamptz)', 'where l.status = ''reserverad''', 'where l.status = ''klar''',
  array[14], 'reservation fel status');
rollback;
-- W. reservation räknar nya reservationer: prov 14 rött.
begin;
select pg_temp.mutera262('zeus_beteende_reservation(uuid[],timestamptz)', 'and l.created_at < p_nu - make_interval(mins => m)', '',
  array[14], 'reservation utan ålder');
rollback;
-- X. cron_utan_resultat: lärandet räknas som klart utan lärdom: prov 15 rött.
begin;
select pg_temp.mutera262('zeus_beteende_cron_utan_resultat(uuid[],timestamptz)', 'where not exists (select 1 from zeus_lardomar l',
  'where exists (select 1 from zeus_lardomar l', array[15], 'lärandets resultat omvänt');
rollback;
-- Y. cron_utan_resultat: fasgrinden prövas aldrig: prov 15 rött.
begin;
select pg_temp.mutera262('zeus_beteende_cron_utan_resultat(uuid[],timestamptz)', 'if v_fas_forra is not null then', 'if false then',
  array[15], 'fasgrinden prövas inte');
rollback;
-- Z. Vakten öppnar ett arbetsärende i stället för en incident: prov 16 rött.
begin;
select pg_temp.mutera262('zeus_beteendevakt_kor(uuid[],timestamptz)', '''klass'', ''incident'', ''kalla'', ''beteendevakt''',
  '''klass'', ''arbete'', ''kalla'', ''beteendevakt''', array[16], 'arbete i stället för incident');
rollback;
-- Å. Vakten stänger inte ett ärende när kontrollen är grön igen: prov 16 rött.
begin;
select pg_temp.mutera262('zeus_beteendevakt_kor(uuid[],timestamptz)', 'perform zeus_arende_uppdatera(a.id, ''lost'',',
  'perform zeus_arende_uppdatera(a.id, ''oppen'',', array[16], 'grönt stänger inte');
rollback;
-- Ä. Loggen (och vyn) visar ok fast kontrollen föll: prov 16 rött.
begin;
select pg_temp.mutera262('zeus_beteendevakt_kor(uuid[],timestamptz)', 'values (k, case when v_ok then ''ok'' else ''fel'' end,',
  'values (k, ''ok'',', array[16], 'loggen visar alltid ok');
rollback;
-- Ö. Ägaren (authenticated) kan köra vakten: prov 17 rött.
begin;
grant execute on function zeus_beteendevakt_kor(uuid[], timestamptz) to authenticated;
select pg_temp.rott('ägaren kör vakten', array[17]);
rollback;
-- AA. Insikterna citerar zeus_utfall för alla lärdomar (som före 262): prov 18 rött.
begin;
select pg_temp.mutera262('zeus_insikter(integer)', 'case when r.steg like ''bygge:%'' then ''zeus_forsok'' else ''zeus_utfall'' end',
  '''zeus_utfall''', array[18], 'insikterna citerar alltid zeus_utfall');
rollback;
-- AB. Insikterna citerar zeus_forsok också för äldre lärdomar: prov 19 rött.
begin;
select pg_temp.mutera262('zeus_insikter(integer)', 'case when r.steg like ''bygge:%'' then ''zeus_forsok'' else ''zeus_utfall'' end',
  '''zeus_forsok''', array[19], 'insikterna citerar alltid zeus_forsok');
rollback;
-- AC. Eftermätningen räknar bara zeus_utfall (som före 262): prov 18 rött.
begin;
select pg_temp.mutera262('zeus_insikter(integer)', '''fel'', case when r.steg like ''bygge:%''', '''fel'', case when false',
  array[18], 'eftermätningen bara i zeus_utfall');
rollback;
-- AD. Eftermätningen räknar zeus_forsok också för äldre lärdomar: prov 19 rött.
begin;
select pg_temp.mutera262('zeus_insikter(integer)', '''fel'', case when r.steg like ''bygge:%''', '''fel'', case when true',
  array[19], 'eftermätningen alltid i zeus_forsok');
rollback;
-- AE. Eftermätningen räknar andra felsignaturer: prov 18 rött.
begin;
select pg_temp.mutera262('zeus_insikter(integer)', 'and fo.felsignatur = r.kategori', '', array[18], 'eftermätningen utan felsignatur');
rollback;
-- AF. Eftermätningen räknar andra uppgiftstyper: prov 18 rött.
begin;
select pg_temp.mutera262('zeus_insikter(integer)', 'and fo.uppgiftstyp = substr(r.steg, 7)', '', array[18], 'eftermätningen utan uppgiftstyp');
rollback;
-- AG. Eftermätningen räknar provfall: prov 18 rött.
begin;
select pg_temp.mutera262('zeus_insikter(integer)', 'and not fo.testfall', '', array[18], 'eftermätningen med provfall');
rollback;
-- AH. Eftermätningen räknar fel före införandet: prov 18 rött.
begin;
select pg_temp.mutera262('zeus_insikter(integer)', 'and fo.skapad_at > r.uppdaterad_at', '', array[18], 'eftermätningen utan tidsgräns');
rollback;
