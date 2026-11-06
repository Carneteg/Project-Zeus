-- 246: mergevakten frågar inte om en BK-A-merge (Tobias 2026-11-06: "yes, build 246"). Självtestet
-- zeus_selftest_merge_auto_246 ska vara grönt i alla sex delar, och 217:s självtest (zeus_selftest_larm_217) ska
-- vara grönt efter 246. Migrationen är idempotent. Mutationsproven tar bort det 246 lägger till eller försvagar
-- spärrarna; varje mutation ska ge rött i rätt prov (selftest.sh skriver ut antalet). Varje mutation görs i en egen
-- transaktion och rullas tillbaka.
\set ON_ERROR_STOP on
begin;
do $$
declare r record; fel text := ''; n int := 0;
begin
  for r in select * from zeus_selftest_merge_auto_246() loop
    n := n + 1;
    if r.ok is not true then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  for r in select * from zeus_selftest_larm_217() loop
    if r.ok is not true then fel := fel || '217: ' || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  if fel <> '' then raise exception '246: självtestet är rött: %', fel; end if;
  if n <> 6 then raise exception '246: självtestet gav % rader, väntade 6', n; end if;
end $$;
rollback;

-- Migrationen är idempotent: en andra körning ändrar varken definitionerna, kolumnerna eller checken.
begin;
create temp table fore_246 as
  select md5(pg_get_functiondef('zeus_merge_vakt()'::regprocedure)
             || pg_get_functiondef('zeus_merge_rapportera(text,int,text,jsonb)'::regprocedure)
             || pg_get_functiondef('zeus_merge_rapportera(text,int,text)'::regprocedure)
             || (select pg_get_constraintdef(oid) from pg_constraint where conname = 'zeus_sjalvandring_vad_check')
             || (select string_agg(column_name || data_type, ',' order by column_name) from information_schema.columns
                  where table_name = 'zeus_merge_rapport')) as h;
\ir ../../supabase/migrations/246_mergevakt_bk_a.sql
do $$
begin
  if (select h from fore_246) <> md5(pg_get_functiondef('zeus_merge_vakt()'::regprocedure)
             || pg_get_functiondef('zeus_merge_rapportera(text,int,text,jsonb)'::regprocedure)
             || pg_get_functiondef('zeus_merge_rapportera(text,int,text)'::regprocedure)
             || (select pg_get_constraintdef(oid) from pg_constraint where conname = 'zeus_sjalvandring_vad_check')
             || (select string_agg(column_name || data_type, ',' order by column_name) from information_schema.columns
                  where table_name = 'zeus_merge_rapport')) then
    raise exception '246: en andra körning av migrationen ändrade något';
  end if;
end $$;
rollback;

-- Ett värde som en annan migration lagt till i zeus_sjalvandring_vad_check behålls.
begin;
alter table zeus_sjalvandring drop constraint zeus_sjalvandring_vad_check;
alter table zeus_sjalvandring add constraint zeus_sjalvandring_vad_check
  check (vad in ('autonomi', 'modellval', 'prognos', 'delning', 'kontext', 'budget', 'fas', 'prov_annan'));
\ir ../../supabase/migrations/246_mergevakt_bk_a.sql
do $$
begin
  if (select pg_get_constraintdef(oid) from pg_constraint where conname = 'zeus_sjalvandring_vad_check') not like '%''prov_annan''%''merge''%' then
    raise exception '246: ett värde i zeus_sjalvandring_vad_check försvann';
  end if;
end $$;
rollback;

create function pg_temp.rott(p_mutation text, p_fall int[]) returns text language plpgsql as $$
declare v_rott int[];
begin
  select array_agg(n::int order by n) into v_rott
    from zeus_selftest_merge_auto_246() with ordinality t(test, ok, detalj, n) where ok is not true;
  if v_rott is null or not (v_rott @> p_fall) then
    raise exception '246: mutationen (%) fångades inte: röda fall %, väntade %', p_mutation, coalesce(v_rott::text, 'inga'), p_fall;
  end if;
  return p_mutation || ' fångas av ' || p_fall::text;
end $$;
create function pg_temp.mutera246(p_fn regprocedure, p_gammal text, p_ny text, p_fall int[], p_namn text) returns text
language plpgsql as $$
declare v_def text := pg_get_functiondef(p_fn);
begin
  if position(p_gammal in v_def) = 0 then raise exception 'mutationen (%) hittar inte texten', p_namn; end if;
  execute replace(v_def, p_gammal, p_ny);
  return pg_temp.rott(p_namn, p_fall);
end $$;

-- A. Mergevakten ignorerar auto (som 217): prov 2 rött.
begin;
select pg_temp.mutera246('zeus_merge_vakt()', 'r.auto_godkand is true', 'false', array[2], 'mergevakten utan BK-A');
rollback;
-- B. Mergevakten litar på auto också utan PR: prov 4 rött (push utan PR loggas som BK-A).
begin;
select pg_temp.mutera246('zeus_merge_vakt()', 'if not v_via and r.pr_nummer is not null and r.auto_godkand is true then',
                         'if not v_via and r.auto_godkand is true then', array[4], 'BK-A utan PR');
rollback;
-- C. Rapporten prövar inte ACK för samma head: prov 4 rött.
begin;
select pg_temp.mutera246('zeus_merge_rapportera(text,int,text,jsonb)', 'and v_bevis ->> ''ack_sha'' = v_bevis ->> ''head_sha''', '',
                         array[4], 'ACK för annan head godtas');
rollback;
-- D. Rapporten prövar inte C-listan: prov 4 rött.
begin;
select pg_temp.mutera246('zeus_merge_rapportera(text,int,text,jsonb)', 'and v_bevis -> ''c_lista'' = ''[]''::jsonb', '',
                         array[4], 'C-listan prövas inte');
rollback;
-- E. Rapporten prövar inte CI: prov 4 rött.
begin;
select pg_temp.mutera246('zeus_merge_rapportera(text,int,text,jsonb)', 'and v_bevis ->> ''ci'' = ''gron''', '',
                         array[4], 'CI prövas inte');
rollback;
-- F. Rapporten prövar inte squash: prov 4 rött.
begin;
select pg_temp.mutera246('zeus_merge_rapportera(text,int,text,jsonb)', 'and v_bevis -> ''squash'' = ''true''::jsonb', '',
                         array[4], 'squash prövas inte');
rollback;
-- G. En senare rapport skriver över den första: prov 5 rött.
begin;
select pg_temp.mutera246('zeus_merge_rapportera(text,int,text,jsonb)', 'on conflict (sha) do nothing',
                         'on conflict (sha) do update set auto_godkand = excluded.auto_godkand, auto_bevis = excluded.auto_bevis',
                         array[5], 'samma sha skriver över');
rollback;
-- H. Vem som helst rapporterar: prov 6 rött.
begin;
select pg_temp.mutera246('zeus_merge_rapportera(text,int,text,jsonb)', 'if zeus_request_role() <> ''service_role'' then',
                         'if false then', array[6], 'rollspärren borta');
rollback;
-- I. anon får köra den nya rapportfunktionen: prov 6 rött.
begin;
grant execute on function zeus_merge_rapportera(text, int, text, jsonb) to anon;
select pg_temp.rott('anon kör zeus_merge_rapportera', array[6]);
rollback;
-- J. authenticated får skriva rapporten: prov 6 rött.
begin;
grant update (auto_godkand) on zeus_merge_rapport to authenticated;
select pg_temp.rott('authenticated skriver auto_godkand', array[6]);
rollback;
-- K. Självändringen merge saknas: prov 1 och 2 röda.
begin;
alter table zeus_sjalvandring drop constraint zeus_sjalvandring_vad_check;
alter table zeus_sjalvandring add constraint zeus_sjalvandring_vad_check
  check (vad in ('autonomi', 'modellval', 'prognos', 'delning', 'kontext', 'budget', 'fas'));
select pg_temp.rott('vad merge saknas', array[1, 2]);
rollback;
-- L. Rapporten utan bedömning loggas som BK-A (null räknas som sant): prov 3 rött.
begin;
select pg_temp.mutera246('zeus_merge_vakt()', 'r.auto_godkand is true', 'r.auto_godkand is not false', array[3], 'null räknas som BK-A');
rollback;
