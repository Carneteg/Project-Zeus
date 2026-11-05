-- 228: personuppgiftsspärren är borttagen för alla leverantörer (Tobias 2026-11-05). Självtestet
-- zeus_selftest_personuppgifter_228 ska vara grönt i alla fyra delar och lämna routning, nycklar och leverantörer
-- oförändrade, och ingen leverantör får ha kvar personuppgifter_ok = false. Mutationsproven visar att det blir rött
-- när flaggan återställs för någon leverantör, när en uteslutning av de två läggs i
-- zeus_modell_anropbar (Qodos fynd: anropbar i databasen men nekad i växeln) och när 223:s las-stor-spärr tas bort.
-- Varje mutation görs i en egen transaktion och rullas tillbaka. Körs av tests/db/selftest.sh.
\set ON_ERROR_STOP on
begin;
do $$
declare
  r record; fel text := ''; n int := 0; fore text; efter text;
begin
  select md5(coalesce((select string_agg(x.klass || x.ordning || x.provider || x.model, '|' order by x.klass, x.ordning) from zeus_routing x), '')
          || coalesce((select string_agg(x.id::text || x.aktiv::text, '|' order by x.id) from zeus_secrets x), '')
          || coalesce((select string_agg(x.id || x.personuppgifter_ok::text || x.anteckning, '|' order by x.id) from zeus_providers x), ''))
    into fore;
  for r in select * from zeus_selftest_personuppgifter_228() loop
    n := n + 1;
    if r.ok is not true then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  select md5(coalesce((select string_agg(x.klass || x.ordning || x.provider || x.model, '|' order by x.klass, x.ordning) from zeus_routing x), '')
          || coalesce((select string_agg(x.id::text || x.aktiv::text, '|' order by x.id) from zeus_secrets x), '')
          || coalesce((select string_agg(x.id || x.personuppgifter_ok::text || x.anteckning, '|' order by x.id) from zeus_providers x), ''))
    into efter;
  if fel <> '' then raise exception '228: självtestet är rött: %', fel; end if;
  if n <> 4 then raise exception '228: självtestet gav % rader, väntade 4', n; end if;
  if fore <> efter then raise exception '228: självtestet lämnade ändrad routning, nyckel eller leverantör efter sig'; end if;
  -- Tobias beslut gäller alla leverantörer: ingen rad har kvar false.
  if exists (select 1 from zeus_providers where not personuppgifter_ok) then
    raise exception '228: personuppgifter_ok är false för %', (select string_agg(id, ', ' order by id) from zeus_providers where not personuppgifter_ok);
  end if;
end $$;
rollback;

create function pg_temp.rott(p_mutation text, p_fall int[]) returns text language plpgsql as $$
declare v_rott int[];
begin
  select array_agg(n::int order by n) into v_rott
    from zeus_selftest_personuppgifter_228() with ordinality t(test, ok, detalj, n) where ok is not true;
  if v_rott is null or not (v_rott @> p_fall) then
    raise exception '228: mutationen (%) fångades inte: röda fall %, väntade %', p_mutation, coalesce(v_rott::text, 'inga'), p_fall;
  end if;
  return p_mutation || ' fångas av ' || p_fall::text;
end $$;

-- A. Flaggan återställd för en leverantör (225:s läge, eller en äldre som moonshot): prov 1 rött.
begin;
update zeus_providers set personuppgifter_ok = false where id = 'xiaomi_mimo';
select pg_temp.rott('personuppgifter_ok = false för xiaomi_mimo', array[1]);
rollback;
begin;
update zeus_providers set personuppgifter_ok = false where id = 'moonshot';
select pg_temp.rott('personuppgifter_ok = false för moonshot', array[1]);
rollback;
-- A2. En gammal spärrmening tillbaka i en anteckning: prov 1 rött.
begin;
update zeus_providers set anteckning = anteckning || ' Inte för personuppgifter (0.8).' where id = 'gemini_aistudio';
select pg_temp.rott('spärrmeningen tillbaka i gemini_aistudio', array[1]);
rollback;

-- A3. Moonshots krav på tillstånd för opublicerat material borttaget ur anteckningen: prov 1 rött.
begin;
update zeus_providers set anteckning = replace(anteckning, '0.6: inget opublicerat material utan Tobias uttryckliga tillstånd.', '') where id = 'moonshot';
select pg_temp.rott('moonshots krav borttaget', array[1]);
rollback;
-- A4. Funktionen tappar kravet för en redigerad anteckning (den gamla replace-raden): prov 1 rött.
begin;
do $$ begin
  execute replace(pg_get_functiondef('zeus_personuppgifter_anteckning_228(text,text)'::regprocedure),
                  'if p_id = ''moonshot'' and position(', 'if false and position(');
  if pg_get_functiondef('zeus_personuppgifter_anteckning_228(text,text)'::regprocedure) not like '%if false and position(%' then
    raise exception 'mutationen hittade inte texten';
  end if;
end $$;
select pg_temp.rott('kravet läggs inte till efter en ägaredit', array[1]);
rollback;

-- A5. Den exakta ursprungliga meningen byts inte längre (gemini_aistudio): prov 1 rött.
begin;
do $$ begin
  execute replace(pg_get_functiondef('zeus_personuppgifter_anteckning_228(text,text)'::regprocedure),
                  'replace(a, ''Inte för personuppgifter (0.8).'', beslut)', 'a');
  if pg_get_functiondef('zeus_personuppgifter_anteckning_228(text,text)'::regprocedure) like '%Inte för personuppgifter (0.8)%' then
    raise exception 'mutationen hittade inte texten';
  end if;
end $$;
select pg_temp.rott('den exakta spärrmeningen byts inte', array[1]);
rollback;
-- A6. En mening som inte är exakt den ursprungliga tas bort (som med 5079405:s mönster): prov 1 rött.
begin;
do $$ begin
  execute replace(pg_get_functiondef('zeus_personuppgifter_anteckning_228(text,text)'::regprocedure),
                  '  if p_id = ''moonshot'' and position(',
                  '  a := replace(a, ''Personuppgifter kräver kryptering. '', '''');' || chr(10) || '  if p_id = ''moonshot'' and position(');
end $$;
select pg_temp.rott('en redigerad mening tas bort', array[1]);
rollback;

-- A7. Kunddatakravet borttaget ur deepseeks anteckning: prov 1 rött.
begin;
update zeus_providers set anteckning = replace(anteckning, 'Aldrig kunddata eller nycklar', 'Aldrig nycklar') where id = 'deepseek';
select pg_temp.rott('kunddatakravet borttaget', array[1]);
rollback;
-- A8. Funktionen lägger inte till kunddatakravet efter en ägaredit: prov 1 rött.
begin;
do $$ begin
  execute replace(pg_get_functiondef('zeus_personuppgifter_anteckning_228(text,text)'::regprocedure),
                  'if p_id in (''deepseek'', ''xiaomi_mimo'') and position(', 'if false and position(');
  if pg_get_functiondef('zeus_personuppgifter_anteckning_228(text,text)'::regprocedure) not like '%if false and position(''aldrig kunddata''%' then
    raise exception 'mutationen hittade inte texten';
  end if;
end $$;
select pg_temp.rott('kunddatakravet läggs inte till', array[1]);
rollback;

-- B. En uteslutning av de två i zeus_modell_anropbar (den spärr Tobias inte vill ha): proven 3 och 4 röda.
begin;
do $$ begin
  execute replace(pg_get_functiondef('zeus_modell_anropbar(text,text)'::regprocedure),
                  'select coalesce(p_provider = any(zeus_vaxel_implementerade()), false)',
                  'select coalesce(p_provider = any(zeus_vaxel_implementerade()), false) and p_provider not in (''deepseek'', ''xiaomi_mimo'')');
  if pg_get_functiondef('zeus_modell_anropbar(text,text)'::regprocedure) not like '%not in (''deepseek'', ''xiaomi_mimo'')%' then
    raise exception 'mutationen hittade inte texten i zeus_modell_anropbar';
  end if;
end $$;
select pg_temp.rott('deepseek och xiaomi_mimo uteslutna i zeus_modell_anropbar', array[3, 4]);
rollback;

-- C. 223:s las-stor-spärr borttagen: prov 2 rött.
begin;
do $$ begin
  execute replace(pg_get_functiondef('zeus_las_stor_guard()'::regprocedure),
                  'raise exception ''zeus_spärr: las-stor går bara till gemini_vertex_eu (223)'';', 'null;');
end $$;
select pg_temp.rott('las-stor-spärren borttagen', array[2]);
rollback;

-- D. Anteckningen utan ägarens beslut: prov 1 rött.
begin;
update zeus_providers set anteckning = replace(anteckning, 'Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).', 'x') where id = 'deepseek';
select pg_temp.rott('anteckningen saknar beslutet', array[1]);
rollback;
