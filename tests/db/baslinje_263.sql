-- 263: baslinjen ryms (mallen projekt_baseline v2). Självtestet zeus_selftest_baslinje_263 ska vara grönt i alla sex
-- delar och inte lämna något efter sig, och en andra körning av migrationen ska inte ändra något. Mutationsproven tar
-- tillbaka v1:s beteende (den äldsta mallen, textsvaret i svansen, en fast mall 1, ingen mallversion i analysen,
-- ingen citatprövning, en ny mall som säger inga verktyg, 237:s fasta mall 1); varje mutation ska ge rött i rätt prov
-- (selftest.sh skriver ut antalet). Varje mutation görs i en egen transaktion och rullas tillbaka.
-- Körs med cd tests/db (\ir till migrationen).
\set ON_ERROR_STOP on
begin;
do $$
declare
  r record; fel text := ''; n int := 0; fore text; efter text;
begin
  select md5(coalesce((select count(*)::text from agent_events), '') || coalesce((select count(*)::text from agent_tasks), '')
          || coalesce((select count(*)::text from zeus_agarbeslut), '') || coalesce((select count(*)::text from zeus_projektanalys), '')
          || coalesce((select count(*)::text from board_projects), '')
          || coalesce((select string_agg(x.nyckel || x.varde::text, '|' order by x.nyckel) from zeus_installningar x), ''))
    into fore;
  for r in select * from zeus_selftest_baslinje_263() loop
    n := n + 1;
    if r.ok is not true then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  select md5(coalesce((select count(*)::text from agent_events), '') || coalesce((select count(*)::text from agent_tasks), '')
          || coalesce((select count(*)::text from zeus_agarbeslut), '') || coalesce((select count(*)::text from zeus_projektanalys), '')
          || coalesce((select count(*)::text from board_projects), '')
          || coalesce((select string_agg(x.nyckel || x.varde::text, '|' order by x.nyckel) from zeus_installningar x), ''))
    into efter;
  if fel <> '' then raise exception '263: självtestet är rött: %', fel; end if;
  if n <> 6 then raise exception '263: självtestet gav % rader, väntade 6', n; end if;
  if fore <> efter then raise exception '263: självtestet lämnade händelser, uppdrag, frågor, analyser, projekt eller inställningar efter sig'; end if;
end $$;
rollback;

-- Migrationen är idempotent: en andra körning ger ingen ny mallrad och ändrar inte v2.
begin;
create temp table fore_263 as
  select md5(string_agg(namn || version || sha256 || kalla, '|' order by namn, version)) as h from zeus_promptmallar;
\ir ../../supabase/migrations/263_baslinje_ryms.sql
-- 265 ersätter 263:s zeus_projektanalys_begar och självtest och omsluter 237:s självtest; körs 263 igen ska 265 köras
-- efter den, som i driftordningen.
\ir ../../supabase/migrations/265_agarens_avsikt.sql
do $$
begin
  if (select h from fore_263) <> (select md5(string_agg(namn || version || sha256 || kalla, '|' order by namn, version)) from zeus_promptmallar) then
    raise exception '263: en andra körning av migrationen ändrade mallarna';
  end if;
  if exists (select 1 from zeus_selftest_baslinje_263() where ok is not true) then
    raise exception '263: självtestet är rött efter en andra körning';
  end if;
end $$;
rollback;

create function pg_temp.rott(p_mutation text, p_fall int[]) returns text language plpgsql as $$
declare v_rott int[];
begin
  select array_agg(n::int order by n) into v_rott
    from zeus_selftest_baslinje_263() with ordinality t(test, ok, detalj, n) where ok is not true;
  if v_rott is null or not (v_rott @> p_fall) then
    raise exception '263: mutationen (%) fångades inte: röda fall %, väntade %', p_mutation, coalesce(v_rott::text, 'inga'), p_fall;
  end if;
  return p_mutation || ' fångas av ' || p_fall::text;
end $$;
create function pg_temp.mutera263(p_fn regprocedure, p_gammal text, p_ny text, p_fall int[], p_namn text) returns text
language plpgsql as $$
declare v_def text := pg_get_functiondef(p_fn);
begin
  if (length(v_def) - length(replace(v_def, p_gammal, ''))) / length(p_gammal) <> 1 then
    raise exception 'mutationen (%) hittar inte texten exakt en gång', p_namn;
  end if;
  execute replace(v_def, p_gammal, p_ny);
  return pg_temp.rott(p_namn, p_fall);
end $$;
-- 237:s självtest: provet för analysuppdraget (nr 7) ska bli rött.
create function pg_temp.mutera237(p_fn regprocedure, p_gammal text, p_ny text, p_namn text) returns text
language plpgsql as $$
declare v_def text := pg_get_functiondef(p_fn); v_fall text;
begin
  if (length(v_def) - length(replace(v_def, p_gammal, ''))) / length(p_gammal) <> 1 then
    raise exception 'mutationen (%) hittar inte texten exakt en gång', p_namn;
  end if;
  execute replace(v_def, p_gammal, p_ny);
  select string_agg(test, ' | ') into v_fall from zeus_selftest_projektimport_237() where ok is not true;
  if v_fall is null or position('underlaget ger ett analysuppdrag med mallen' in v_fall) = 0 then
    raise exception '263: mutationen (%) fångades inte av 237:s prov 7: röda prov %', p_namn, coalesce(v_fall, 'inga');
  end if;
  return p_namn || ' fångas av 237:s prov 7';
end $$;

-- A. Den äldsta mallen väljs (v1 som förut): prov 1, 2 och 3 röda.
begin;
select pg_temp.mutera263('zeus_promptmall(text)', 'order by version desc', 'order by version asc', array[1, 2, 3], 'den äldsta mallen');
rollback;
-- B. Svansen ber om ett textsvar som i v1: prov 3 rött.
begin;
select pg_temp.mutera263('zeus_projektanalys_begar(uuid,text)',
  'Lämna svaret med finish_task i ditt första steg: skriv i finish_task.summary en kort motivering ',
  'Svara med en kort motivering ', array[3], 'textsvaret i svansen');
rollback;
-- C. Uppdraget får en fast mall 1: prov 3 och 5 röda (mall_version 1 i stället för 2).
begin;
select pg_temp.mutera263('zeus_projektanalys_begar(uuid,text)', '|| '' mall '' || mall.version', '|| '' mall 1''', array[3, 5], 'en fast mall 1');
rollback;
-- D. Analysen sparar inte uppdragets mallversion: prov 5 rött.
begin;
select pg_temp.mutera263('zeus_projektanalys_ur_uppdrag()', 'coalesce(v_mall, 1)', '1', array[5], 'ingen mallversion i analysen');
rollback;
-- E. Ett uppdrag med mall 1 godtas inte längre: prov 4 rött.
begin;
select pg_temp.mutera263('zeus_projektanalys_ur_uppdrag()', 'if p is null or v_omg is null or j is null then',
  'if p is null or v_omg is null or j is null or v_mall < 2 then', array[4], 'mall 1 nekas');
rollback;
-- F. Citatet prövas inte mot utdragen: prov 6 rött.
begin;
select pg_temp.mutera263('zeus_pastaende_kontroll(uuid,integer,text,jsonb,boolean)',
  'and strpos(zeus_citat_norm(u.text), c) > 0', '', array[6], 'ingen citatprövning');
rollback;
-- G. 265 lägger version 3, och 263:s självtest ser högst version 2 (flaggan zeus.fore265_prov). Utan den spärren är
-- version 3 aktiv i testet: prov 1 och 3 röda. En nyare mall som säger "Du har inga verktyg" (version 4) som testet ser:
-- prov 1 och 2 röda.
begin;
select pg_temp.mutera263('zeus_promptmall(text)', 'or namn <> ''projekt_baseline'' or version <= 2)', 'or true)', array[1, 3], 'spärren före 265 borta');
rollback;
begin;
insert into zeus_promptmallar (namn, version, text, sha256, kalla)
select 'projekt_baseline', 4, t, encode(sha256(convert_to(t, 'UTF8')), 'hex'), 'mutationsprov 263'
  from (select 'Du har inga verktyg. Lämna svaret i finish_task.summary i första steget. Svara aldrig med bara text.'::text as t) x;
select pg_temp.mutera263('zeus_promptmall(text)', 'or namn <> ''projekt_baseline'' or version <= 2)', 'or namn <> ''projekt_baseline'' or version <> 2)',
                         array[1, 2], 'en ny mall som säger inga verktyg');
rollback;
-- H. Uppdraget utan mallens text: prov 3 rött.
begin;
select pg_temp.mutera263('zeus_projektanalys_begar(uuid,text)', '|| E''\n\n'' || mall.text', '', array[3], 'uppdraget utan mallen');
rollback;
-- I. 237:s självtest söker en fast mall 1 som före 263: 237:s prov 7 rött.
begin;
select pg_temp.mutera237('zeus_fore265_selftest_projektimport_237()',
  '|| (zeus_promptmall(''projekt_baseline'')).version || '' %''', '|| ''1 %''', '237 söker mall 1');
rollback;
