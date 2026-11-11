-- 241: DeepSeek och Xiaomi MiMo utan kunddataspärr, och alla leverantörer i arbetsytan projekt (Tobias 2026-11-06: "alla
-- modeller kan hantera polymorphic"). (Tobias 2026-11-06: "jag säger att deepseek och xiao är okey att
-- hantera det hela ändå, så inga begränsningar"). Självtestet zeus_selftest_utan_sparr_241 ska vara grönt i alla sju
-- delar och lämna routning, nycklar, arbetsytor och leverantörer oförändrade; 225:s och 228:s självtest (ersatta av
-- 241) ska också vara gröna. Mutationsproven återinför spärren på varje ställe (flaggan, anteckningen, arbetsytorna,
-- 228:s check, cellbegränsningen i modellvalet) och rubbar det som inte ska ändras (routningens ordning, las-stor);
-- varje mutation ska ge rött i rätt prov (selftest.sh skriver ut antalet). En ägaredit av anteckningen ger inte rött.
-- Varje mutation görs i en egen transaktion och rullas tillbaka. Körs av tests/db/selftest.sh.
\set ON_ERROR_STOP on
begin;
do $$
declare
  r record; fel text := ''; n int := 0; fore text; efter text; t text;
begin
  select md5(coalesce((select string_agg(x.klass || x.ordning || x.provider || x.model, '|' order by x.klass, x.ordning) from zeus_routing x), '')
          || coalesce((select string_agg(x.id::text || x.aktiv::text, '|' order by x.id) from zeus_secrets x), '')
          || coalesce((select string_agg(x.slug || x.tillatna_leverantorer::text, '|' order by x.slug) from zeus_workspaces x), '')
          || coalesce((select string_agg(x.id || x.personuppgifter_ok::text || x.anteckning, '|' order by x.id) from zeus_providers x), ''))
    into fore;
  for r in select * from zeus_selftest_utan_sparr_241() loop
    n := n + 1;
    if r.ok is not true then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  foreach t in array array['zeus_selftest_personuppgifter_228', 'zeus_selftest_nya_leverantorer_225'] loop
    for r in execute format('select * from %I()', t) loop
      if r.ok is not true then fel := fel || t || ': ' || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
    end loop;
  end loop;
  select md5(coalesce((select string_agg(x.klass || x.ordning || x.provider || x.model, '|' order by x.klass, x.ordning) from zeus_routing x), '')
          || coalesce((select string_agg(x.id::text || x.aktiv::text, '|' order by x.id) from zeus_secrets x), '')
          || coalesce((select string_agg(x.slug || x.tillatna_leverantorer::text, '|' order by x.slug) from zeus_workspaces x), '')
          || coalesce((select string_agg(x.id || x.personuppgifter_ok::text || x.anteckning, '|' order by x.id) from zeus_providers x), ''))
    into efter;
  if fel <> '' then raise exception '241: självtestet är rött: %', fel; end if;
  if n <> 7 then raise exception '241: självtestet gav % rader, väntade 7', n; end if;
  if fore <> efter then raise exception '241: självtestet lämnade ändrad routning, nyckel, arbetsyta eller leverantör efter sig'; end if;
  -- Ingen leverantör har false, och ingen av de två står först i en klass.
  if exists (select 1 from zeus_providers where not personuppgifter_ok) then raise exception '241: personuppgifter_ok är false för en leverantör'; end if;
  if exists (select 1 from zeus_routing x where x.provider in ('deepseek', 'xiaomi_mimo')
              and x.ordning = (select min(y.ordning) from zeus_routing y where y.klass = x.klass)) then
    raise exception '241: deepseek eller xiaomi_mimo står först i en klass';
  end if;
end $$;
rollback;

create function pg_temp.rott(p_mutation text, p_fall int[]) returns text language plpgsql as $$
declare v_rott int[];
begin
  select array_agg(n::int order by n) into v_rott
    from zeus_selftest_utan_sparr_241() with ordinality t(test, ok, detalj, n) where ok is not true;
  if v_rott is null or not (v_rott @> p_fall) then
    raise exception '241: mutationen (%) fångades inte: röda fall %, väntade %', p_mutation, coalesce(v_rott::text, 'inga'), p_fall;
  end if;
  return p_mutation || ' fångas av ' || p_fall::text;
end $$;
create function pg_temp.mutera241(p_fn regprocedure, p_gammal text, p_ny text, p_fall int[], p_namn text) returns text
language plpgsql as $$
declare v_def text := pg_get_functiondef(p_fn);
begin
  if position(p_gammal in v_def) = 0 then raise exception 'mutationen (%) hittar inte texten', p_namn; end if;
  execute replace(v_def, p_gammal, p_ny);
  return pg_temp.rott(p_namn, p_fall);
end $$;

-- A. Flaggan tillbaka till false (228:s läge): prov 1 rött.
begin;
update zeus_providers set personuppgifter_ok = false where id = 'xiaomi_mimo';
select pg_temp.rott('personuppgifter_ok = false för xiaomi_mimo', array[1]);
rollback;
-- B. Anteckningen utan beslutet (228:s mening tillbaka): prov 1 rött.
begin;
update zeus_providers set anteckning = replace(anteckning, 'Kunddata och personuppgifter är tillåtna enligt Tobias beslut 2026-11-06 (241). Aldrig nycklar',
                                               'Aldrig kunddata eller nycklar') where id = 'deepseek';
select pg_temp.rott('anteckningen har 228:s kunddatamening', array[1]);
rollback;
-- C. Anteckningsfunktionen byter inte meningen, eller tappar kravet om nycklar: prov 1 rött.
begin;
select pg_temp.mutera241('zeus_kunddata_anteckning_241(text,text)', 'a := replace(a, ''Aldrig kunddata eller nycklar och aldrig las-stor.'', beslut || '' '' || krav);',
                         'null;', array[1], 'funktionen byter inte 228:s mening');
rollback;
begin;
select pg_temp.mutera241('zeus_kunddata_anteckning_241(text,text)', 'if position(''aldrig nycklar'' in lower(a)) = 0 then', 'if false then',
                         array[1], 'funktionen lägger inte till kravet om nycklar');
rollback;

-- D. 228:s spärr tillbaka i arbetsytorna (de två bara i zeus, med checken): proven 2 och 5 röda.
begin;
update zeus_workspaces set tillatna_leverantorer = array_remove(array_remove(tillatna_leverantorer, 'deepseek'), 'xiaomi_mimo')
 where slug <> 'zeus';
alter table zeus_workspaces add constraint zeus_workspaces_kunddata_check
  check (slug = 'zeus' or not (tillatna_leverantorer && array['deepseek', 'xiaomi_mimo']));
select pg_temp.rott('228:s arbetsytespärr tillbaka', array[2, 5]);
rollback;
-- E. Bara checken tillbaka (listorna orörda, en check som inte nekar något i dag): prov 2 rött.
begin;
alter table zeus_workspaces add constraint zeus_workspaces_kunddata_check
  check (slug <> 'ingen' or not (tillatna_leverantorer && array['deepseek', 'xiaomi_mimo']));
select pg_temp.rott('en kunddatacheck på zeus_workspaces', array[2]);
rollback;
-- F. MiMo saknas i mingle, DeepSeek i aurefold: prov 2 rött.
begin;
update zeus_workspaces set tillatna_leverantorer = array_remove(tillatna_leverantorer, 'xiaomi_mimo') where slug = 'mingle';
select pg_temp.rott('xiaomi_mimo saknas i mingle', array[2]);
rollback;
begin;
update zeus_workspaces set tillatna_leverantorer = array_remove(tillatna_leverantorer, 'deepseek') where slug = 'aurefold';
select pg_temp.rott('deepseek saknas i aurefold', array[2]);
rollback;
-- G. Bara projekt utan dem (byggordrarnas arbetsyta): proven 2 och 5 röda.
begin;
update zeus_workspaces set tillatna_leverantorer = array_remove(array_remove(tillatna_leverantorer, 'deepseek'), 'xiaomi_mimo') where slug = 'projekt';
select pg_temp.rott('deepseek och xiaomi_mimo saknas i projekt', array[2, 5]);
rollback;

-- G2. Mistral saknas i projekt, eller openai (tillåten i zeus) saknas där: prov 7 rött.
begin;
update zeus_workspaces set tillatna_leverantorer = array_remove(tillatna_leverantorer, 'mistral') where slug = 'projekt';
select pg_temp.rott('mistral saknas i projekt', array[7]);
rollback;
begin;
update zeus_workspaces set tillatna_leverantorer = array_remove(tillatna_leverantorer, 'openai') where slug = 'projekt';
select pg_temp.rott('openai saknas i projekt', array[7]);
rollback;

-- H. Routningen: DeepSeek flyttas först i klassa (en ordning flyttas fram): prov 3 rött.
begin;
update zeus_routing set ordning = ordning + 100 where klass = 'klassa' and provider <> 'deepseek';
select pg_temp.rott('deepseek först i klassa', array[3]);
rollback;
-- I. 223:s las-stor-spärr borttagen: prov 4 rött.
begin;
do $$ begin
  execute replace(pg_get_functiondef('zeus_las_stor_guard()'::regprocedure),
                  'raise exception ''zeus_spärr: las-stor går bara till gemini_vertex_eu (223)'';', 'null;');
end $$;
select pg_temp.rott('las-stor-spärren borttagen', array[4]);
rollback;

-- J. Cellbegränsningen tillbaka i modellvalet (bara Zeus egen cell får de två): prov 5 rött.
begin;
select pg_temp.mutera241('zeus_modell_anropbar_cell(uuid,text,text)', 'select zeus_modell_anropbar(p_provider, p_model)',
                         'select zeus_modell_anropbar(p_provider, p_model) and (p_provider not in (''deepseek'', ''xiaomi_mimo'') or zeus_order_cellundantag(p_order))',
                         array[5], 'anropbar bara för cellen');
rollback;
begin;
select pg_temp.mutera241('zeus_modell_valbar_cell(uuid,text,text,text)', 'select zeus_modell_valbar(p_klass, p_provider, p_model)',
                         'select zeus_modell_valbar(p_klass, p_provider, p_model) and (p_provider not in (''deepseek'', ''xiaomi_mimo'') or zeus_order_cellundantag(p_order))',
                         array[5], 'valbar bara för cellen');
rollback;
-- K. Datakategorin styr valet igen (ett kunduppdrag nekas de två): prov 5 rött.
begin;
select pg_temp.mutera241('zeus_modell_anropbar_cell(uuid,text,text)', 'select zeus_modell_anropbar(p_provider, p_model)',
                         'select zeus_modell_anropbar(p_provider, p_model) and not (p_provider in (''deepseek'', ''xiaomi_mimo'') and exists (select 1 from zeus_byggorder o join agent_tasks t on t.id = o.task_id where o.id = p_order and t.datakategori = ''kund''))',
                         array[5], 'kunduppdrag nekar de två');
rollback;
-- L. Nyckelkravet borttaget för de två (anropbara utan nyckel): prov 6 rött.
begin;
select pg_temp.mutera241('zeus_modell_anropbar_cell(uuid,text,text)', 'select zeus_modell_anropbar(p_provider, p_model)',
                         'select zeus_modell_anropbar(p_provider, p_model) or p_provider in (''deepseek'', ''xiaomi_mimo'')',
                         array[6], 'anropbara utan nyckel');
rollback;

-- Positivt: en ägaredit av anteckningen (beslutsraden kvar, annan text) ger inte rött.
do $$
declare n int;
begin
  update zeus_providers set anteckning = 'Ägarens egen text. Kunddata och personuppgifter är tillåtna enligt Tobias beslut 2026-11-06 (241).' where id = 'xiaomi_mimo';
  select count(*) into n from zeus_selftest_utan_sparr_241() where ok is not true;
  if n <> 0 then raise exception '241: en redigerad anteckning gav % röda prov', n; end if;
  raise exception 'zeus_selftest_rollback';
exception when others then
  if sqlerrm <> 'zeus_selftest_rollback' then raise; end if;
end $$;
