-- 235: Zeus körfält utan penningtak. Självtestet ska ge 9 av 9 gröna, och varje mutation av ett undantag, ett
-- räcke eller turordningen ska göra rätt prov rött. Varje mutation görs i en egen transaktion och rullas tillbaka.
-- Körs av tests/db/selftest.sh.
\set ON_ERROR_STOP 1

begin;
do $$
declare r record; fel text := ''; n int := 0;
begin
  for r in select * from zeus_selftest_korfalt_235() loop
    n := n + 1;
    if not r.ok then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  if n <> 9 then raise exception '235: väntade 9 prov, fick %: %', n, fel; end if;
  if fel <> '' then raise exception '235: självtest rött: %', fel; end if;
  -- Självtesterna som 235 ändrade är gröna.
  if exists (select 1 from zeus_selftest_parallelbygge() where ok is not true)
     or exists (select 1 from zeus_selftest_moln_kokopplad() where ok is not true) then
    raise exception '235: 212:s eller 172:s självtest är rött';
  end if;
end $$;
rollback;

create function pg_temp.mutera(p_fn regprocedure, p_gammal text, p_ny text, p_test text)
returns text language plpgsql as $$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_fall text;
begin
  if position(p_gammal in v_def) = 0 then
    raise exception 'mutationen hittar inte texten i %', p_fn;
  end if;
  execute replace(v_def, p_gammal, p_ny);
  select string_agg(left(test, 4), ',') into v_fall from zeus_selftest_korfalt_235() where ok is not true;
  if v_fall is null or position(p_test in v_fall) = 0 then
    raise exception 'mutationen i % fångades inte av %: röda fall %', p_fn, p_test, coalesce(v_fall, 'inga');
  end if;
  return p_fn::text || ' fångas av ' || p_test;
end $$;

-- Undantagen: växeln, cellens återstod och molnets hinder.
begin;
select pg_temp.mutera('zeus_vaxel_reserve_guard()',
  'v_zeus := zeus_uppdrag_ar_zeus_cell(new.task_id);', 'v_zeus := false;', 'alla');
rollback;
begin;
select pg_temp.mutera('zeus_byggplan_kvar(uuid)',
  'case when zeus_ar_zeus_cell(p_projekt) then zeus_obegransad_sek()', 'case when false then zeus_obegransad_sek()', 'alla');
rollback;
begin;
select pg_temp.mutera('zeus_moln_bygghinder_order(uuid,uuid)',
  'if zeus_ar_zeus_cell((select project_id from zeus_byggorder where id = p_order)) then', 'if false then', 'alla');
rollback;
-- Kapaciteten: 212:s korning_pagar tillbaka i byggets hinder.
begin;
select pg_temp.mutera('zeus_moln_bygghinder_order(uuid,uuid)',
  '  if zeus_ar_zeus_cell((select project_id from zeus_byggorder where id = p_order)) then',
  '  if exists (select 1 from zeus_moln_korningar where status in (''begard'', ''startad'') and byggorder_id is null) then
    return ''korning_pagar'';
  end if;
  if zeus_ar_zeus_cell((select project_id from zeus_byggorder where id = p_order)) then', 'bygg');
rollback;
-- Urvalet: turordningen, körfälten och leverantörsspärren.
begin;
select pg_temp.mutera('zeus_moln_nasta_bygge()',
  '(not k.zeus and k.project_id <= coalesce(', '(false and k.project_id <= coalesce(', 'turo');
rollback;
begin;
select pg_temp.mutera('zeus_moln_nasta_bygge()',
  'where k.status in (''begard'', ''startad'') and not zeus_ar_zeus_cell(b.project_id))',
  'where k.status in (''begard'', ''startad''))', 'Zeus');
rollback;
begin;
select pg_temp.mutera('zeus_moln_nasta_bygge()',
  'and (a.status = ''byggs'' or k.id is not null))', 'and (a.status in (''byggs'', ''granskas'') or k.id is not null))', 'en o');
rollback;
-- Räckena: loop-skyddet, takt-larmet och nödstoppet.
begin;
select pg_temp.mutera('zeus_byggorder_samma_fel(uuid)', 'having count(*) >= coalesce(', 'having count(*) >= 100 + coalesce(', 'loop');
rollback;
begin;
select pg_temp.mutera('zeus_takt_larm()', 'a.skapad_at > now() - interval ''6 hours''', 'a.skapad_at > now() + interval ''1 hour''', 'takt');
rollback;
begin;
select pg_temp.mutera('zeus_moln_bygghinder_order(uuid,uuid)',
  'if coalesce((zeus_installning(''nodstopp'') #>> ''{}'')::boolean, false) then return ''nodstopp''; end if;', '', 'nöds');
rollback;
