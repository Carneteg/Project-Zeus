-- Mutationsprov för 239: slås en av spärrarna ut ska zeus_selftest_edge_skydd_239() eller ägarens väg
-- (tests/db/edge_agare_239.sql, session_user authenticator) bli rött i rätt prov.
-- Varje mutation görs i en egen transaktion och rullas tillbaka. Körs av tests/db/selftest.sh efter självtesterna,
-- som superuser (ägarens väg kräver SET SESSION AUTHORIZATION).
-- Prövas inte: rollkontrollen i zeus_edge_fraga_skapa (triggern nekar samma sak med samma funktion,
-- zeus_edge_direkt_sql, som prövas i mutation 20 och 21).
\set ON_ERROR_STOP 1
\ir edge_agare_239.sql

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
  select string_agg(test, ' | ') into v_fall
    from (select test, ok from zeus_selftest_edge_skydd_239()
          union all select test, ok from pg_temp.edge_agarvag_239()) x
   where ok is not true;
  if v_fall is null or position(p_test in v_fall) = 0 then
    raise exception 'mutationen "%" i % fångades inte av "%": röda prov %', p_gammal, p_fn, p_test, coalesce(v_fall, 'inga');
  end if;
  return p_fn::text || ': ' || p_gammal || ' fångas av ' || p_test;
end $$;

-- Utan mutation är allt grönt.
do $$ begin
  if exists (select 1 from zeus_selftest_edge_skydd_239() where ok is not true)
     or exists (select 1 from pg_temp.edge_agarvag_239() where ok is not true) then
    raise exception '239: proven är röda utan mutation';
  end if;
end $$;

-- 1
begin;
select pg_temp.mutera('zeus_agarbeslut_svarsgrind()',
  E'if not zeus_edge_direkt_sql() then\n        raise exception \'zeus_spärr: frågor från edge-deploy skapas',
  E'if false then\n        raise exception \'zeus_spärr: frågor från edge-deploy skapas', 'bindning och rubrik');
rollback;
-- 2
begin;
select pg_temp.mutera('zeus_agarbeslut_svarsgrind()',
  'if new.status <> ''vantar'' or new.besvarad_at is not null',
  'if false and new.besvarad_at is not null', 'falskt ja');
rollback;
-- 3
begin;
select pg_temp.mutera('zeus_agarbeslut_svarsgrind()',
  'or not (btrim(new.rubrik) = any (zeus_edge_rubrik(new.bindning))))',
  ')', 'bindning och rubrik');
rollback;
-- 4: flaggan räcker ensam
begin;
select pg_temp.mutera('zeus_agarbeslut_svarsgrind()',
  ' = old.id::text and zeus_agarens_session();', ' = old.id::text;', 'falskt ja');
rollback;
-- 5: flaggan för vilken rad som helst
begin;
select pg_temp.mutera('zeus_agarbeslut_svarsgrind()',
  'coalesce(current_setting(''zeus.agarbeslut_svar'', true), '''') = old.id::text and ', '', 'flaggan');
rollback;
-- 6
begin;
select pg_temp.mutera('zeus_agarbeslut_svarsgrind()',
  'if new.status is distinct from old.status and new.status in (''ja'', ''nej'') and not v_svar then',
  'if false then', 'falskt ja');
rollback;
-- 7
begin;
select pg_temp.mutera('zeus_agarbeslut_svarsgrind()',
  'if new.status = ''vantar'' and old.status <> ''vantar'' then',
  'if false then', 'slutgiltigt');
rollback;
-- 8
begin;
select pg_temp.mutera('zeus_agarbeslut_svarsgrind()',
  E'if v_edge then\n      raise exception \'zeus_spärr: en fråga från edge-deploy tas aldrig bort',
  E'if false then\n      raise exception \'zeus_spärr: en fråga från edge-deploy tas aldrig bort', 'slutgiltigt');
rollback;
-- 9
begin;
select pg_temp.mutera('zeus_agarbeslut_svarsgrind()',
  'if v_edge or new.fragat_av = ''edge-deploy'' or new.bindning is not null then',
  'if false then', 'slutgiltigt');
rollback;
-- 10
begin;
select pg_temp.mutera('zeus_agarbeslut_svarsgrind()',
  E'if new.besvarad_via is not null then\n      raise exception',
  E'if false then\n      raise exception', 'falskt ja');
rollback;
-- 11
begin;
select pg_temp.mutera('zeus_agarbeslut_svarsgrind()',
  E'elsif new.besvarad_via is distinct from old.besvarad_via then\n    raise exception',
  E'elsif false then\n    raise exception', 'andra frågor');
rollback;
-- 12
begin;
select pg_temp.mutera('zeus_agarbeslut_svarsgrind()',
  'new.besvarad_via := old.besvarad_via;', 'new.besvarad_via := null;', 'ägarens väg');
rollback;
-- 13
begin;
select pg_temp.mutera('zeus_agarbeslut_svarsgrind()',
  'if new.besvarad_at is distinct from old.besvarad_at and not (v_svar and old.besvarad_at is null) then',
  'if false then', 'falskt ja');
rollback;
-- 14: P2-A, alla kolumner utom svaret och resultatet
begin;
select pg_temp.mutera('zeus_agarbeslut_svarsgrind()',
  'if (to_jsonb(new) - array', 'if false and (to_jsonb(new) - array', 'låst');
rollback;
-- 15: P2-A, kommentaren (och 253:s svar och svar_av, som bara ägarens svar skriver)
begin;
select pg_temp.mutera('zeus_agarbeslut_svarsgrind()',
  'if (new.kommentar is distinct from old.kommentar', 'if false and (new.kommentar is distinct from old.kommentar', 'låst');
rollback;
-- 16: P2-A, resultatet
begin;
select pg_temp.mutera('zeus_agarbeslut_svarsgrind()',
  'and not (new.status is distinct from old.status and new.status in (''verkstalld'', ''misslyckad'', ''inaktuell'')) then',
  'and false then', 'låst');
rollback;
-- 17
begin;
select pg_temp.mutera('zeus_agarbeslut_svara(uuid,text,text)',
  E'perform set_config(\'zeus.agarbeslut_svar\', p_id::text, true);  -- 239', '', 'ägarens väg');
rollback;
-- 18
begin;
select pg_temp.mutera('zeus_agarbeslut_svara(uuid,text,text)',
  E'perform set_config(\'zeus.agarbeslut_svar\', \'\', true);  -- 239', '', 'ägarens väg');
rollback;
-- 19: P1-A, session_user authenticator
begin;
select pg_temp.mutera('zeus_agarens_session()',
  'session_user::text = ''authenticator'' and ', '', 'falskt ja');
rollback;
-- 20: P1-A, claims-rollen authenticated
begin;
select pg_temp.mutera('zeus_agarens_session()',
  'zeus_request_role() = ''authenticated'' and ', '', 'ägarens session');
rollback;
-- 21: P1-A, is_admin
begin;
select pg_temp.mutera('zeus_agarens_session()',
  ' and public.is_admin()', '', 'ägarens session');
rollback;
-- 22: workflowets väg, aldrig genom PostgREST
begin;
select pg_temp.mutera('zeus_edge_direkt_sql()',
  'session_user::text <> ''authenticator'' and ', '', 'workflowets väg');
rollback;
-- 23: workflowets väg, ingen roll i claims
begin;
select pg_temp.mutera('zeus_edge_direkt_sql()',
  ' and zeus_request_role() = ''''', '', 'bindning och rubrik');
rollback;
-- 24
begin;
select pg_temp.mutera('zeus_edge_kvitto_skydd()',
  'if tg_op = ''INSERT'' and coalesce(current_setting(''zeus.edge_kvitto'', true), '''') = ''1'' then',
  'if true then', 'kvitton');
rollback;
-- 25
begin;
select pg_temp.mutera('zeus_edge_kvittera(jsonb)',
  E'if not zeus_edge_direkt_sql() then\n    raise exception \'zeus_spärr: bara workflowet skriver ett kvitto',
  E'if false then\n    raise exception \'zeus_spärr: bara workflowet skriver ett kvitto', 'kvitton');
rollback;
