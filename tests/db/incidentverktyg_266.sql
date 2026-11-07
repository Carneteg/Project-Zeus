-- 266: verktygskompatibelt modellval för incidentutredningar.
\set ON_ERROR_STOP on

begin;
do $$
declare r record; n int := 0; fel text := '';
begin
  for r in select * from zeus_selftest_incidentverktyg_266() loop
    n := n + 1;
    if r.ok is not true then
      fel := fel || r.test || '; ';
    end if;
  end loop;
  if n <> 7 then raise exception '266: självtestet gav % rader, väntade 7', n; end if;
  if fel <> '' then raise exception '266: självtestet är rött: %', fel; end if;
end $$;
rollback;

-- Migrationen är idempotent.
begin;
\ir ../../supabase/migrations/266_incidentverktyg.sql
do $$
begin
  if exists (select 1 from zeus_selftest_incidentverktyg_266() where ok is not true) then
    raise exception '266: självtestet är rött efter en andra körning';
  end if;
end $$;
rollback;

-- Mutation A: alla OpenAI-modeller släpps igenom. De tre blockeringsproven ska bli röda.
begin;
create or replace function zeus_utredning_verktygskompatibel(p_provider text, p_model text)
returns boolean language sql immutable set search_path = public as $$
  select true
$$;
do $$
declare roda int[];
begin
  select array_agg(n::int order by n) into roda
    from zeus_selftest_incidentverktyg_266() with ordinality t(test, ok, detalj, n)
   where ok is not true;
  if roda is null or not (roda @> array[1,2,3]) then
    raise exception '266: mutationen alla modeller fångades inte: %', coalesce(roda::text, 'inga');
  end if;
end $$;
select 'alla OpenAI-modeller fångas av 1,2,3';
rollback;

-- Mutation B: även gpt-6-luna blockeras. Det uttryckliga kompatibilitetsprovet ska bli rött.
begin;
create or replace function zeus_utredning_verktygskompatibel(p_provider text, p_model text)
returns boolean language sql immutable set search_path = public as $$
  select coalesce(p_provider <> 'openai', false)
$$;
do $$
declare roda int[];
begin
  select array_agg(n::int order by n) into roda
    from zeus_selftest_incidentverktyg_266() with ordinality t(test, ok, detalj, n)
   where ok is not true;
  if roda is null or not (roda @> array[4]) then
    raise exception '266: mutationen luna blockerad fångades inte: %', coalesce(roda::text, 'inga');
  end if;
end $$;
select 'blockerad luna fångas av 4';
rollback;
