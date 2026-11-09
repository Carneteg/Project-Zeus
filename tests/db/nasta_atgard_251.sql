-- 251: nästa åtgärd efter fel (Tobias 2026-11-06). Självtestet zeus_selftest_nasta_atgard_251 ska vara grönt i alla
-- fjorton delar, och 245:s (zeus_selftest_korningstak_245) och 229:s (zeus_selftest_byggorder_budget_229) ska också vara
-- gröna. Mutationsproven tar bort det 251 lägger till (inaktuella bevis, utredningsordern, gränsen en per plandel,
-- leverantörsbytet, antalet, undantaget för miljöfel, gaffeln nyckel, frågan när utredningen misslyckats, CI-bevisen,
-- granskningens utredningsorder, backfillens vakter och skäl, uppdraget som avslutas, väntans nivå och urvalet för en
-- utredning som väntar, rättigheterna); varje mutation ska
-- ge rött i rätt prov (selftest.sh skriver ut antalet). Varje mutation görs i en egen transaktion och rullas tillbaka.
\set ON_ERROR_STOP on
begin;
do $$
declare
  r record; fel text := ''; n int := 0; t text; fore text; efter text;
begin
  select md5(coalesce((select string_agg(x.id::text || x.kostnad_sek || x.skapad_at, '|' order by x.id) from zeus_forsok x), '')
          || coalesce((select count(*)::text from agent_events), '') || coalesce((select count(*)::text from zeus_agarbeslut), '')
          || coalesce((select count(*)::text from zeus_sjalvandring), '')
          || coalesce((select string_agg(x.id::text || x.budget_sek || x.status, '|' order by x.id) from zeus_byggorder x), ''))
    into fore;
  for r in select * from zeus_selftest_nasta_atgard_251() loop
    n := n + 1;
    if r.ok is not true then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  foreach t in array array['zeus_selftest_korningstak_245', 'zeus_selftest_byggorder_budget_229'] loop
    for r in execute format('select * from %I()', t) loop
      if r.ok is not true then fel := fel || t || ': ' || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
    end loop;
  end loop;
  select md5(coalesce((select string_agg(x.id::text || x.kostnad_sek || x.skapad_at, '|' order by x.id) from zeus_forsok x), '')
          || coalesce((select count(*)::text from agent_events), '') || coalesce((select count(*)::text from zeus_agarbeslut), '')
          || coalesce((select count(*)::text from zeus_sjalvandring), '')
          || coalesce((select string_agg(x.id::text || x.budget_sek || x.status, '|' order by x.id) from zeus_byggorder x), ''))
    into efter;
  if fel <> '' then raise exception '251: självtestet är rött: %', fel; end if;
  if n <> 14 then raise exception '251: självtestet gav % rader, väntade 14', n; end if;
  if fore <> efter then raise exception '251: självtestet lämnade försök, händelser, frågor, självändringar eller ordrar efter sig'; end if;
end $$;
rollback;

-- Backfillen är idempotent: en andra körning i drift startar inget och loggar inget.
begin;
do $$
declare n int := (select count(*) from agent_events where event_type = 'nasta_atgard_backfill_251'); r jsonb;
begin
  r := zeus_nasta_atgard_backfill_251();
  if jsonb_array_length(r -> 'startade') <> 0 or (select count(*) from agent_events where event_type = 'nasta_atgard_backfill_251') <> n then
    raise exception '251: backfillen startade eller loggade något andra gången: %', r;
  end if;
end $$;
rollback;

create function pg_temp.rott(p_mutation text, p_fall int[]) returns text language plpgsql as $$
declare v_rott int[];
begin
  select array_agg(n::int order by n) into v_rott
    from zeus_selftest_nasta_atgard_251() with ordinality t(test, ok, detalj, n) where ok is not true;
  if v_rott is null or not (v_rott @> p_fall) then
    raise exception '251: mutationen (%) fångades inte: röda fall %, väntade %', p_mutation, coalesce(v_rott::text, 'inga'), p_fall;
  end if;
  return p_mutation || ' fångas av ' || p_fall::text;
end $$;
create function pg_temp.mutera251(p_fn regprocedure, p_gammal text, p_ny text, p_fall int[], p_namn text) returns text
language plpgsql as $$
declare v_def text := pg_get_functiondef(p_fn);
begin
  if position(p_gammal in v_def) = 0 then raise exception 'mutationen (%) hittar inte texten', p_namn; end if;
  execute replace(v_def, p_gammal, p_ny);
  return pg_temp.rott(p_namn, p_fall);
end $$;

-- A. Inga inaktuella bevis (stopp före 245 räknas som samma fel): prov 1 och 12 röda.
begin;
select pg_temp.mutera251('zeus_forsok_gammalt_bevis(text,timestamptz)',
  'or coalesce(p_felsignatur = ''kostnadstak'' and p_skapad < zeus_korningstak_245_fran(), false)', '', array[1, 12], 'inga inaktuella bevis');
rollback;
-- B. Förbedömningen läser regeln med alla försök (som före 251): prov 1 rött.
begin;
select pg_temp.mutera251('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'and not zeus_forsok_gammalt_bevis(felsignatur, skapad_at)  -- 251', '', array[1], 'regeln med inaktuella bevis');
rollback;
-- C. Ingen gräns per plandel: prov 4 och 7 röda.
begin;
select pg_temp.mutera251('zeus_nasta_atgard_tillaten(uuid)',
  '< least(greatest(coalesce((zeus_installning(''bygge.utredning_max'') #>> ''{}'')::int, 1), 0), 1)', '< 1000',
  array[4, 7], 'ingen gräns');
rollback;
-- D. Ingen utredning (samma fel stoppar som före 251): prov 2 rött.
begin;
select pg_temp.mutera251('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'v_utr := case when v_samma then ''samma_fel'' else ''trappan'' end;', 'v_utr := null;', array[2], 'ingen utredning');
rollback;
-- E. Kedjans misslyckade leverantörer räknas inte: prov 3 rött.
begin;
select pg_temp.mutera251('zeus_nasta_atgard_leverantorer(uuid)', 'where f.order_id = any(zeus_nasta_atgard_kedja(p_order))',
  'where false and f.order_id = any(zeus_nasta_atgard_kedja(p_order))', array[3], 'inget leverantörsbyte');
rollback;
-- F. Antalet räknar bara granskningens utredningsordrar (förbedömningens räknas inte): prov 2 och 4 röda.
begin;
select pg_temp.mutera251('zeus_nasta_atgard_antal(uuid)', 'where s.vad = ''nasta_atgard'' and s.nyckel like ''utredning:%''',
  'where s.vad = ''nasta_atgard'' and s.nyckel like ''utredning:%'' and s.bevis ->> ''typ'' = ''order''', array[2, 4], 'antalet för smalt');
rollback;
-- G. Miljöfel utreds: prov 5 rött.
begin;
select pg_temp.mutera251('zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'and v_senaste[1].felsignatur is distinct from ''miljo''', '',
  array[5], 'miljöfel utreds');
rollback;
-- H. Ingen prövning av en annan leverantör före utredningsordern: prov 6 rött.
begin;
select pg_temp.mutera251('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'if v_utr in (''samma_fel'', ''trappan'') and not exists (', 'if false and not exists (', array[6], 'utan gaffeln nyckel');
rollback;
-- I. Frågan säger inte att utredningen är gjord: prov 4 rött.
begin;
select pg_temp.mutera251('zeus_nasta_atgard_anvand(uuid)', 'and zeus_nasta_atgard_antal(p_order) >= 1', 'and false',
  array[4], 'utan gaffeln riktning');
rollback;
-- J. Granskningen utan CI-bevis: prov 8 och 9 röda.
begin;
select pg_temp.mutera251('zeus_byggorder_granskad(uuid,boolean,text)', 'v_ci := zeus_nasta_atgard_ci_avsnitt(v_motiv);  -- 251',
  'v_ci := null;', array[8, 9], 'utan CI-bevis');
rollback;
-- K. Förhandsvisningen räknas som projektets prov: prov 8 rött.
begin;
select pg_temp.mutera251('zeus_nasta_atgard_ci_roda(text)', 'and substring(x from ''^(.+): [a-z_]+$'') <> ''forhandsvisning''', '',
  array[8], 'förhandsvisningen räknas');
rollback;
-- L. Granskningens utredningsorder utan gräns: prov 9 rött.
begin;
select pg_temp.mutera251('zeus_byggorder_granskad(uuid,boolean,text)', 'if v_ci is not null and zeus_nasta_atgard_tillaten(o.id) then',
  'if v_ci is not null then', array[9], 'granskningen utan gräns');
rollback;
-- M. Backfillen utan nödstoppet: prov 11 rött.
begin;
select pg_temp.mutera251('zeus_nasta_atgard_backfill_251()',
  'when coalesce((zeus_installning(''nodstopp'') #>> ''{}'')::boolean, false) then ''nödstoppet är på''', '', array[11], 'backfill under nödstopp');
rollback;
-- N. Backfillen utan pausen: prov 11 rött.
begin;
select pg_temp.mutera251('zeus_nasta_atgard_backfill_251()', 'when zeus_projekt_pausar(o.project_id) then ''projektet pausar''', '',
  array[11], 'backfill när projektet pausar');
rollback;
-- O. Backfillen kräver inte ett stopp före 245 för skälet inaktuellt bevis: prov 12 rött.
begin;
select pg_temp.mutera251('zeus_nasta_atgard_backfill_251()', 'and zeus_forsok_gammalt_bevis(f.felsignatur, f.skapad_at) and f.felsignatur = ''kostnadstak'') then',
  'and false) then', array[12], 'backfill utan inaktuellt bevis');
rollback;
-- O2. Backfillen blockeras av en misslyckad fråga (som före granskningen av #587, d464110b): prov 12 rött.
begin;
select pg_temp.mutera251('zeus_nasta_atgard_backfill_251()', 'and (b.status = ''nej''
                            or (b.status in (''ja'', ''verkstalld'') and coalesce(b.rekommendation, '''') not like ''Låt Claude utreda%'')))',
  'and b.status not in (''vantar'', ''inaktuell''))', array[12], 'backfill blockeras av en misslyckad fråga');
rollback;
-- O3. Backfillen bortser från ägarens nej: prov 11 rött.
begin;
select pg_temp.mutera251('zeus_nasta_atgard_backfill_251()', 'and (b.status = ''nej''
                            or (b.status', 'and (false
                            or (b.status', array[11], 'backfill efter ägarens nej');
rollback;
-- O5. Backfillen räknar bara svar på frågor från det senaste stoppet (som före granskningen av #587, P1): prov 11 rött.
begin;
select pg_temp.mutera251('zeus_nasta_atgard_backfill_251()', E'b.forklaring like ''%'' || o.id || ''%''\n                       and (b.status = ''nej''',
  E'b.forklaring like ''%'' || o.id || ''%''\n                       and b.skapad_at >= fb.skapad_at - interval ''1 minute''\n                       and (b.status = ''nej''',
  array[11], 'backfill bortser från ett nej på en äldre fråga');
rollback;
-- O4. Backfillen ser inte att ordern redan öppnats igen: prov 12 rött.
begin;
select pg_temp.mutera251('zeus_nasta_atgard_backfill_251()', E'          or exists (select 1 from zeus_sjalvandring s where s.vad = ''nasta_atgard'' and s.nyckel = ''aterupptagen:'' || o.id)\n          then',
  E'          and false\n          then',
  array[12], 'backfill utan spärren en gång per order');
rollback;
-- R. Utredningsordern prövas mot planens byggbudget (ett småtak, som före 252): prov 2 rött.
begin;
select pg_temp.mutera251('zeus_nasta_atgard_utredningsorder(uuid,uuid,text,text)', '  perform zeus_byggorder_budget_las(o.id);
',
  '  perform zeus_byggorder_budget_las(o.id);
  if o.budget_sek > coalesce(zeus_projekt_bygg_budget(o.project_id), 0) - zeus_projekt_forbrukat(o.project_id) then return null; end if;
', array[2], 'utredningsordern med planens budget som tak');
rollback;
-- S. Ett uppdrag som inte körs ersätts ändå: prov 2 rött.
begin;
select pg_temp.mutera251('zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'if v_uppdrag.id is null or v_uppdrag.status <> ''running'' then',
  'if false then', array[2], 'uppdrag som inte körs ersätts');
rollback;
-- T. CI-bevisen kortas bort ur ett långt mål: prov 8 rött.
begin;
select pg_temp.mutera251('zeus_byggorder_granskad(uuid,boolean,text)', 'left(case when v_ci is null then o.mal else left(o.mal, 3800 - length(v_ci)) end',
  'left(o.mal', array[8], 'CI-bevisen kortas bort');
rollback;
-- P. Det misslyckade uppdraget avslutas inte (eskalerar i stället): prov 2 rött.
begin;
select pg_temp.mutera251('zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'set status = ''cancelled'', completed_at = now(), i_felko = false,',
  'set completed_at = now(),', array[2], 'uppdraget avslutas inte');
rollback;
-- U. Utredningens väntan sparar valets tomma nivå (null, som före granskningen av #587): prov 13 rött.
begin;
select pg_temp.mutera251('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'coalesce(v_vanta_niva, k.niva),  -- 251: utredningens väntan har ingen vald modell (k.niva är null)', 'k.niva,',
  array[13], 'väntan utan nivå');
rollback;
-- V. Urvalet räknar inte kedjans misslyckade leverantörer som upptagna för en utredning: prov 13 rött.
begin;
select pg_temp.mutera251('zeus_byggorder_vantar(uuid)', 'if zeus_nasta_atgard_ar_utredning(p_order) then', 'if false then',
  array[13], 'urvalet släpper för den misslyckade leverantören');
rollback;
-- W. Utredningen väntar fast väntan är av (bygge.vanta_pa): prov 13 rött.
begin;
select pg_temp.mutera251('zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'or not v_vanta_pa)', ')', array[13], 'väntan trots bygge.vanta_pa av');
rollback;
-- Q. Tjänsterollen når utredningsordern: prov 14 rött.
begin;
grant execute on function zeus_nasta_atgard_utredningsorder(uuid, uuid, text, text) to service_role;
select pg_temp.rott('tjänsterollen når utredningsordern', array[14]);
rollback;
