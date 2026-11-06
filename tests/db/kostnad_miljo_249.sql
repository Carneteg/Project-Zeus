-- 249: en orders kostnad är summan av alla försök, och miljöfel räknas inte mot modellen. Självtestet
-- zeus_selftest_kostnad_miljo_249 ska vara grönt i alla tretton delar och lämna försök, ordrar och händelser oförändrade;
-- de äldre självtesterna som läser felsignaturen, underkänt, inlämningen, återkopplingen och effektiviteten (185, 187,
-- 189, 203, 209, 226, 227) ska också vara gröna. Mutationsproven tar bort det 249 lägger till (CI-raden, miljöjobben,
-- spärren mot kortad text, molnets början, underkänt med miljöfel, effektiviteten, summan, inlämningen, återkopplingen,
-- omkörningen efter ett miljöfel och undersökningen vid det andra, bakåtfyllnaden, rättigheterna) eller rubbar det som ska gälla (provuppgifter, aldrig lägre); varje mutation ska ge
-- rött i rätt prov (selftest.sh skriver ut antalet). Varje mutation görs i en egen transaktion och rullas tillbaka.
\set ON_ERROR_STOP on
begin;
do $$
declare
  r record; fel text := ''; n int := 0; t text; fore text; efter text;
begin
  select md5(coalesce((select string_agg(x.id::text || coalesce(x.kostnad_sek::text, '-') || coalesce(x.felsignatur, '-'), '|' order by x.id) from zeus_forsok x), '')
          || coalesce((select count(*)::text from agent_events), '')
          || coalesce((select string_agg(x.id::text || coalesce(x.kostnad_sek::text, '-') || x.status, '|' order by x.id) from zeus_byggorder x), ''))
    into fore;
  for r in select * from zeus_selftest_kostnad_miljo_249() loop
    n := n + 1;
    if r.ok is not true then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  foreach t in array array['zeus_selftest_byggorder', 'zeus_selftest_modellval', 'zeus_selftest_beslutsloop', 'zeus_selftest_forbedomning',
                           'zeus_selftest_utforska_226', 'zeus_selftest_trappan_227', 'zeus_selftest_tidslinje'] loop
    for r in execute format('select * from %I()', t) loop
      if r.ok is not true then fel := fel || t || ': ' || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
    end loop;
  end loop;
  select md5(coalesce((select string_agg(x.id::text || coalesce(x.kostnad_sek::text, '-') || coalesce(x.felsignatur, '-'), '|' order by x.id) from zeus_forsok x), '')
          || coalesce((select count(*)::text from agent_events), '')
          || coalesce((select string_agg(x.id::text || coalesce(x.kostnad_sek::text, '-') || x.status, '|' order by x.id) from zeus_byggorder x), ''))
    into efter;
  if fel <> '' then raise exception '249: självtestet är rött: %', fel; end if;
  if n <> 13 then raise exception '249: självtestet gav % rader, väntade 13', n; end if;
  if fore <> efter then raise exception '249: självtestet lämnade försök, händelser eller ordrar efter sig'; end if;
end $$;
rollback;

-- Migrationen är idempotent: en andra körning ändrar inga rader och loggar ingen ny händelse.
begin;
create temp table fore_249 as
  select md5(coalesce((select string_agg(x.id::text || coalesce(x.kostnad_sek::text, '-') || coalesce(x.felsignatur, '-'), '|' order by x.id) from zeus_forsok x), '')
          || coalesce((select count(*)::text from agent_events), '')
          || coalesce((select string_agg(x.id::text || coalesce(x.kostnad_sek::text, '-'), '|' order by x.id) from zeus_byggorder x), '')) as h;
\ir ../../supabase/migrations/249_kostnad_och_miljofel.sql
do $$
begin
  if (select h from fore_249) <> md5(coalesce((select string_agg(x.id::text || coalesce(x.kostnad_sek::text, '-') || coalesce(x.felsignatur, '-'), '|' order by x.id) from zeus_forsok x), '')
          || coalesce((select count(*)::text from agent_events), '')
          || coalesce((select string_agg(x.id::text || coalesce(x.kostnad_sek::text, '-'), '|' order by x.id) from zeus_byggorder x), '')) then
    raise exception '249: en andra körning av migrationen ändrade försök, ordrar eller händelser';
  end if;
end $$;
rollback;

create function pg_temp.rott(p_mutation text, p_fall int[]) returns text language plpgsql as $$
declare v_rott int[];
begin
  select array_agg(n::int order by n) into v_rott
    from zeus_selftest_kostnad_miljo_249() with ordinality t(test, ok, detalj, n) where ok is not true;
  if v_rott is null or not (v_rott @> p_fall) then
    raise exception '249: mutationen (%) fångades inte: röda fall %, väntade %', p_mutation, coalesce(v_rott::text, 'inga'), p_fall;
  end if;
  return p_mutation || ' fångas av ' || p_fall::text;
end $$;
create function pg_temp.mutera249(p_fn regprocedure, p_gammal text, p_ny text, p_fall int[], p_namn text) returns text
language plpgsql as $$
declare v_def text := pg_get_functiondef(p_fn);
begin
  if position(p_gammal in v_def) = 0 then raise exception 'mutationen (%) hittar inte texten', p_namn; end if;
  execute replace(v_def, p_gammal, p_ny);
  return pg_temp.rott(p_namn, p_fall);
end $$;

-- A. CI-raden som före 249 (alltid ci_rod): prov 1 och 5 röda.
begin;
select pg_temp.mutera249('zeus_felsignatur(text)', 'then case when zeus_ci_bara_miljo(p_fel) then ''miljo'' else ''ci_rod'' end', 'then ''ci_rod''',
                         array[1, 5], 'CI-raden alltid ci_rod');
rollback;
-- B. Inga miljöjobb: prov 1 rött.
begin;
select pg_temp.mutera249('zeus_ci_miljojobb()', 'array[''forhandsvisning'']::text[]', 'array[]::text[]', array[1], 'inga miljöjobb');
rollback;
-- C. Kortad text klassas: prov 1 rött.
begin;
select pg_temp.mutera249('zeus_ci_bara_miljo(text)', 'where length(substring(p_text from ''^CI är röd: (.*)$'')) < 1800', 'where true',
                         array[1], 'kortad text klassas');
rollback;
-- D. En okänd rad räknas som grön: prov 1 rött.
begin;
select pg_temp.mutera249('zeus_ci_bara_miljo(text)', 'else ''fel'' end as k', 'else ''ok'' end as k', array[1], 'okänd rad grön');
rollback;
-- E. CI som inte kunde läsas är inte miljö: prov 1 rött.
begin;
select pg_temp.mutera249('zeus_ci_bara_miljo(text)', 'when x = ''CI kunde inte läsas'' then ''miljo''', 'when x = ''CI kunde inte läsas'' then ''fel''',
                         array[1], 'oläst CI inte miljö');
rollback;
-- F. startup_failure räknas som miljö för alla jobb (även byggarens arbetsflöde): prov 1 rött.
begin;
select pg_temp.mutera249('zeus_ci_bara_miljo(text)', 'and substring(x from ''^(.+): [a-z_]+$'') = any (zeus_ci_miljojobb()) then ''miljo''',
                         'and (substring(x from ''^(.+): [a-z_]+$'') = any (zeus_ci_miljojobb()) or substring(x from '': ([a-z_]+)$'') = ''startup_failure'') then ''miljo''',
                         array[1], 'startup_failure för alla jobb');
rollback;
-- G. Miljömönstren utan molnets början (granskarens text blir miljo): prov 2 rött.
begin;
select pg_temp.mutera249('zeus_felsignatur(text)', 'when p_fel ~ ''^(Bygget stoppades: |Körningen avbröts av GitHub|Oväntat fel i byggflödet|Godkänd men )''
         and (', 'when (', array[2], 'miljö utan molnets början');
rollback;
-- H. Miljömönstren som i 203 (utan 404, GitHub, kommandon, nyckel): prov 2 rött.
begin;
select pg_temp.mutera249('zeus_felsignatur(text)', 'HTTP 40[134]|kunde inte läsas|GitHub svarade inte|kommandot saknas|command not found|slutkod 127|Permission denied|git (push|clone|fetch) (misslyckades|tog för lång tid)',
                         'HTTP 40[13]|kunde inte läsas', array[2], '203:s miljömönster');
rollback;
-- I. Underkänt räknas alltid (som före 249): prov 3 och 7 röda.
begin;
select pg_temp.mutera249('zeus_forsok_underkant(text,text)', '(p_resultat = ''underkand'' and coalesce(p_felsignatur, '''') <> ''miljo'')',
                         'p_resultat = ''underkand''', array[3, 7], 'underkänt alltid');
rollback;
-- J. Effektiviteten som i 187 (miljöfel räknas): prov 7 rött.
begin;
create or replace view zeus_modell_effektivitet with (security_invoker = true) as
select o.klass, o.bygg_leverantor as leverantor, o.bygg_modell as modell,
       count(*) as ordrar,
       count(*) filter (where o.status = 'godkand') as godkanda,
       round(100.0 * count(*) filter (where o.status = 'godkand') / count(*), 1) as andel_godkanda,
       round(avg(o.forsok)::numeric, 2) as snitt_rattning,
       round(sum(coalesce(o.kostnad_sek, 0)) / nullif(count(*) filter (where o.status = 'godkand'), 0), 2)
         as kostnad_per_godkand_sek,
       percentile_cont(0.5) within group (order by extract(epoch from (o.uppdaterad_at - o.created_at)))
         as median_sekunder
from zeus_byggorder o
where o.status in ('godkand', 'underkand', 'stoppad') and o.bygg_modell is not null
  and (public.is_admin() or zeus_request_role() in ('service_role', ''))
group by o.klass, o.bygg_leverantor, o.bygg_modell;
select pg_temp.rott('effektiviteten räknar miljöfel', array[7]);
rollback;
-- K. Triggern skriver inte summan: prov 4 rött.
begin;
select pg_temp.mutera249('zeus_forsok_byggorder_kostnad()', 'update zeus_byggorder set kostnad_sek = v_summa where',
                         'update zeus_byggorder set kostnad_sek = kostnad_sek where', array[4], 'triggern utan summa');
rollback;
-- L. Provuppgifter räknas i summan: prov 4 rött.
begin;
select pg_temp.mutera249('zeus_byggorder_forsok_kostnad(uuid)', 'where f.order_id = p_order and not f.testfall', 'where f.order_id = p_order',
                         array[4], 'provuppgifter räknas');
rollback;
-- M. Inlämningen som i 185 (bara det sista försöket): prov 4 rött.
begin;
select pg_temp.mutera249('zeus_byggorder_inlamnad(uuid,numeric)',
                         'kostnad_sek = greatest(coalesce(kostnad_sek, 0), zeus_byggorder_forsok_kostnad(p_order) + p_kostnad_sek)',
                         'kostnad_sek = p_kostnad_sek', array[4], 'inlämningen som i 185');
rollback;
-- N. Återkopplingen ger omdöme vid miljöfel (som i 189): prov 5 rött.
begin;
select pg_temp.mutera249('zeus_byggorder_aterkoppla()', 'if not v_miljo then', 'if true then', array[5], 'omdöme vid miljöfel');
rollback;
-- O. Delens vy utan kedjan (bara den första ordern): prov 6 rött.
begin;
create or replace view zeus_byggorder_delkostnad with (security_invoker = true) as
select r.project_id, r.plan_id, r.del_nr, r.id as rot_order, r.id as senaste_order, r.status as senaste_status, 1 as ordrar,
       0 as forsok, 0 as miljo_forsok, round(r.budget_sek, 2) as budget_sek, round(coalesce(r.kostnad_sek, 0), 4) as kostnad_sek,
       round(0::numeric, 4) as miljo_kostnad_sek
  from zeus_byggorder r where r.foregaende is null;
select pg_temp.rott('delen utan kedjan', array[6]);
rollback;
-- P. Bakåtfyllnaden sänker en högre kostnad: prov 8 rött.
begin;
select pg_temp.mutera249('zeus_kostnad_miljo_backfill_249()', 'and coalesce(s.fore, 0) < s.efter', 'and coalesce(s.fore, 0) <> s.efter',
                         array[8], 'bakåt sänker');
rollback;
-- Q. Bakåtfyllnaden klassar en kortad motivering: prov 8 rött.
begin;
select pg_temp.mutera249('zeus_kostnad_miljo_backfill_249()', 'and length(f.sammanfattning) < 500 and zeus_ci_bara_miljo(f.sammanfattning)',
                         'and zeus_ci_bara_miljo(f.sammanfattning)', array[8], 'bakåt kortad');
rollback;
-- R. Bakåtfyllnaden loggar inte: prov 8 rött.
begin;
select pg_temp.mutera249('zeus_kostnad_miljo_backfill_249()', 'if v_ordrar is not null or v_forsok is not null then', 'if false then',
                         array[8], 'bakåt utan händelse');
rollback;
-- S. Bakåtfyllnaden loggar varje gång (inte idempotent): prov 8 rött.
begin;
select pg_temp.mutera249('zeus_kostnad_miljo_backfill_249()', 'if v_ordrar is not null or v_forsok is not null then', 'if true then',
                         array[8], 'bakåt loggar varje gång');
rollback;
-- T. Rättigheter: service_role når bakåtfyllnaden, anon läser vyn, service_role når svepet: prov 13 rött.
begin;
grant execute on function zeus_kostnad_miljo_backfill_249() to service_role;
select pg_temp.rott('service_role når bakåtfyllnaden', array[13]);
rollback;
begin;
grant select on zeus_byggorder_delkostnad to anon;
select pg_temp.rott('anon läser delens vy', array[13]);
rollback;
begin;
grant execute on function zeus_miljo_omforsok_svep() to service_role;
select pg_temp.rott('service_role når svepet', array[13]);
rollback;
-- U. Granskningen utan miljögrenen (rättningsorder som före 249): prov 5 rött.
begin;
select pg_temp.mutera249('zeus_byggorder_granskad(uuid,boolean,text)', 'if zeus_felsignatur(v_motiv) = ''miljo'' then', 'if false then',
                         array[5], 'granskningen utan miljögren');
rollback;
-- V. Granskningen kör om varje gång (ingen gräns): prov 5 rött.
begin;
select pg_temp.mutera249('zeus_byggorder_granskad(uuid,boolean,text)', 'if not zeus_miljo_omforsok_anvand(o.id) then', 'if true then',
                         array[5], 'omkörning utan gräns');
rollback;
-- W. Svepet väntar inte på en pågående körning: prov 5 rött.
begin;
select pg_temp.mutera249('zeus_miljo_omforsok_svep()', 'or t.status in (''claimed'', ''running'', ''waiting_approval'')', '',
                         array[5], 'svepet väntar inte');
rollback;
-- X. Svepet kör under nödstoppet: prov 5 rött.
begin;
select pg_temp.mutera249('zeus_miljo_omforsok_svep()', 'if coalesce((zeus_installning(''nodstopp'') #>> ''{}'')::boolean, false) then', 'if false then',
                         array[5], 'svepet under nödstopp');
rollback;
-- Y. Omkörningen loggas inte som självändringen omforsok: prov 5 och 9 röda.
begin;
select pg_temp.mutera249('zeus_miljo_omforsok_svep()', 'values (''omforsok'', o.project_id', 'values (''budget'', o.project_id',
                         array[5, 9], 'omkörning utan självändring');
rollback;
-- Z. Svepet startar inte om uppdraget: prov 5 och 9 röda.
begin;
select pg_temp.mutera249('zeus_miljo_omforsok_svep()', 'where id = t.id and status in (''completed'', ''failed'');', 'where id = t.id and false;',
                         array[5, 9], 'uppdraget startas inte om');
rollback;
-- AA. Det andra miljöfelet frågar ägaren: prov 5 rött.
begin;
select pg_temp.mutera249('zeus_miljo_undersok(uuid,text)', E'if v_uppdrag is null then\n    v_fraga := zeus_miljo_stoppa_fraga', E'if true then\n    v_fraga := zeus_miljo_stoppa_fraga',
                         array[5], 'andra miljöfelet frågar');
rollback;
-- AB. Ett nytt undersökningsuppdrag varje gång: prov 5 rött.
begin;
select pg_temp.mutera249('zeus_miljo_undersok(uuid,text)', 'and x.status in (''pending'', ''claimed'', ''running'', ''waiting_approval'')', 'and false',
                         array[5], 'undersökning varje gång');
rollback;
-- AC. Bakåtfyllnaden för omkörningen är inte idempotent: prov 9 rött.
begin;
select pg_temp.mutera249('zeus_miljo_omforsok_backfill_249()', 'e.event_type in (''miljo_omforsok_vantar'', ''miljo_omforsok'')', 'e.event_type in (''miljo_omforsok'')',
                         array[9], 'omkörningens bakåtfyllnad inte idempotent');
rollback;
-- AD. Bakåtfyllnaden för omkörningen hittar inte en stoppad order i en godkänd plan: prov 9 rött.
begin;
select pg_temp.mutera249('zeus_miljo_omforsok_backfill_249()', 'join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = ''godkand''',
                         'join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = ''-''', array[9], 'bakåt kräver en annan plan');
rollback;
-- AE. Ett fel i omstarten är slutgiltigt (som före granskningen av #586): prov 10 rött.
begin;
select pg_temp.mutera249('zeus_miljo_omforsok_svep()', 'values (''miljo_omforsok_fel'', jsonb_build_object(''order'', e.order_id, ''fel''',
                         'values (''miljo_omforsok_klar'', jsonb_build_object(''order'', e.order_id, ''fel''', array[10], 'fel slutgiltigt');
rollback;
-- AF. Inget stopp efter tre fel (ordern blir stående planerad): prov 10 rött.
begin;
select pg_temp.mutera249('zeus_miljo_omforsok_svep()', 'if v_fel >= 3 then', 'if false then', array[10], 'inget stopp efter tre fel');
rollback;
-- AG. Underlaget behåller kontrolltecken och backticks: prov 12 rött.
begin;
select pg_temp.mutera249('zeus_miljo_underlag(text)', '''[[:cntrl:]`]+'', '' '', ''g'')', '''^$'', '' '', ''g'')', array[12], 'underlaget otvättat');
rollback;
-- AH. Underlaget kortas inte: prov 12 rött.
begin;
select pg_temp.mutera249('zeus_miljo_underlag(text)', ', 1500)', ', 100000)', array[12], 'underlaget okortat');
rollback;
-- AI. Blockets markörer tas inte bort ur texten: prov 12 rött.
begin;
select pg_temp.mutera249('zeus_miljo_underlag(text)', 'replace(replace(coalesce(p_text, ''''), ''<<<'', '' ''), ''>>>'', '' '')', 'coalesce(p_text, '''')',
                         array[12], 'markörerna kvar');
rollback;
-- AJ. Undersökningsuppdraget får motiveringen rå, utan block: prov 5 rött.
begin;
select pg_temp.mutera249('zeus_miljo_undersok(uuid,text)', '|| zeus_miljo_underlag(p_motiv);', '|| '' Senaste granskningen: '' || p_motiv;',
                         array[5], 'motiveringen rå i uppdraget');
rollback;
-- AK. Försökstriggern utan bevis (en CI-rad vid grön CI behåller miljo): prov 11 rött.
begin;
select pg_temp.mutera249('zeus_forsok_miljo_bevis()', 'new.felsignatur := ''ci_rod'';', 'null;', array[11], 'miljo utan bevis');
rollback;
-- AL. Försökstriggern borta: prov 11 rött.
begin;
drop trigger zeus_forsok_miljo_bevis on zeus_forsok;
select pg_temp.rott('försökstriggern borta', array[11]);
rollback;
-- AM. CI-raden utan krav på molnets början (granskningen med granskarens prefix ger en omkörning): prov 11 rött.
begin;
select pg_temp.mutera249('zeus_ci_bara_miljo(text)', 'substring(p_text from ''^CI är röd: (.*)$'')',
                         'substring(p_text from ''CI är röd: (.*)$'')', array[11], 'CI-raden var som helst');
rollback;
-- AN. Byggarens prov kan bli miljö: prov 2 rött.
begin;
select pg_temp.mutera249('zeus_felsignatur(text)', 'when p_fel ~ ''^Bygget stoppades: provet '' then ''ovrigt''', 'when false then ''ovrigt''',
                         array[2], 'provet kan bli miljö');
rollback;
