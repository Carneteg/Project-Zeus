-- Mutationsprov för 239: slås en av spärrarna ut ska zeus_selftest_edge_skydd_239() bli rött i rätt prov.
-- Varje mutation görs i en egen transaktion och rullas tillbaka. Körs av tests/db/selftest.sh efter självtesterna.
-- Prövas inte: rollkontrollen i zeus_edge_fraga_skapa (triggern nekar samma sak, prövat i mutation 1).
\set ON_ERROR_STOP 1

create function pg_temp.mutera(p_fn regprocedure, p_gammal text, p_ny text, p_test text)
returns text language plpgsql as $$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_fall text;
begin
  if (length(v_def) - length(replace(v_def, p_gammal, ''))) / length(p_gammal) <> 1 then
    raise exception 'mutationen hittar inte texten exakt en gång i %: %', p_fn, p_gammal;
  end if;
  execute replace(v_def, p_gammal, p_ny);
  select string_agg(test, ' | ') into v_fall from zeus_selftest_edge_skydd_239() where ok is not true;
  if v_fall is null or position(p_test in v_fall) = 0 then
    raise exception 'mutationen "%" i % fångades inte av "%": röda prov %', p_gammal, p_fn, p_test, coalesce(v_fall, 'inga');
  end if;
  return p_fn::text || ': ' || p_gammal || ' fångas av ' || p_test;
end $$;

-- Utan mutation är allt grönt.
do $$ begin
  if exists (select 1 from zeus_selftest_edge_skydd_239() where ok is not true) then
    raise exception '239: självtestet är rött utan mutation';
  end if;
end $$;

begin;
select pg_temp.mutera('zeus_agarbeslut_svarsgrind()',
  E'if zeus_request_role() <> \'\' then\n        raise exception \'zeus_spärr: frågor från edge-deploy skapas',
  E'if false then\n        raise exception \'zeus_spärr: frågor från edge-deploy skapas', 'bindning och rubrik');
rollback;
begin;
select pg_temp.mutera('zeus_agarbeslut_svarsgrind()',
  'if new.status <> ''vantar'' or new.besvarad_at is not null',
  'if false and new.besvarad_at is not null', 'falskt ja');
rollback;
begin;
select pg_temp.mutera('zeus_agarbeslut_svarsgrind()',
  'or not (btrim(new.rubrik) = any (zeus_edge_rubrik(new.bindning))))',
  ')', 'bindning och rubrik');
rollback;
begin;
select pg_temp.mutera('zeus_agarbeslut_svarsgrind()',
  ' = ''1'' and public.is_admin();', ' = ''1'';', 'falskt ja');
rollback;
begin;
select pg_temp.mutera('zeus_agarbeslut_svarsgrind()',
  'if new.status is distinct from old.status and new.status in (''ja'', ''nej'') and not v_svar then',
  'if false then', 'falskt ja');
rollback;
begin;
select pg_temp.mutera('zeus_agarbeslut_svarsgrind()',
  'if new.status = ''vantar'' and old.status <> ''vantar'' then',
  'if false then', 'ägarens svar ger besvarad_via');
rollback;
begin;
select pg_temp.mutera('zeus_agarbeslut_svarsgrind()',
  E'if v_edge then\n      raise exception \'zeus_spärr: en fråga från edge-deploy tas aldrig bort',
  E'if false then\n      raise exception \'zeus_spärr: en fråga från edge-deploy tas aldrig bort', 'ägarens svar ger besvarad_via');
rollback;
begin;
select pg_temp.mutera('zeus_agarbeslut_svarsgrind()',
  'if v_edge or new.fragat_av = ''edge-deploy'' or new.bindning is not null then',
  'if false then', 'ägarens svar ger besvarad_via');
rollback;
begin;
select pg_temp.mutera('zeus_agarbeslut_svarsgrind()',
  E'if new.besvarad_via is not null then\n      raise exception',
  E'if false then\n      raise exception', 'falskt ja');
rollback;
begin;
select pg_temp.mutera('zeus_agarbeslut_svarsgrind()',
  E'elsif new.besvarad_via is distinct from old.besvarad_via then\n    raise exception',
  E'elsif false then\n    raise exception', 'andra frågor');
rollback;
begin;
select pg_temp.mutera('zeus_agarbeslut_svarsgrind()',
  'new.besvarad_via := old.besvarad_via;', 'new.besvarad_via := null;', 'ägarens svar ger besvarad_via');
rollback;
begin;
select pg_temp.mutera('zeus_agarbeslut_svarsgrind()',
  'if new.besvarad_at is distinct from old.besvarad_at and not (v_svar and old.besvarad_at is null) then',
  'if false then', 'falskt ja');
rollback;
begin;
select pg_temp.mutera('zeus_agarbeslut_svara(uuid,text,text)',
  E'perform set_config(\'zeus.agarbeslut_svar\', \'1\', true);  -- 239', '', 'ägarens svar ger besvarad_via');
rollback;
begin;
select pg_temp.mutera('zeus_agarbeslut_svara(uuid,text,text)',
  E'perform set_config(\'zeus.agarbeslut_svar\', \'\', true);  -- 239', '', 'ägarens svar ger besvarad_via');
rollback;
begin;
select pg_temp.mutera('zeus_edge_kvitto_skydd()',
  'if tg_op = ''INSERT'' and coalesce(current_setting(''zeus.edge_kvitto'', true), '''') = ''1'' then',
  'if true then', 'kvitton');
rollback;
begin;
select pg_temp.mutera('zeus_edge_kvittera(jsonb)',
  E'if zeus_request_role() <> \'\' then\n    raise exception \'zeus_spärr: bara workflowet skriver ett kvitto',
  E'if false then\n    raise exception \'zeus_spärr: bara workflowet skriver ett kvitto', 'kvitton');
rollback;
