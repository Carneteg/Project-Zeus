-- 304: källan för "Pågår nu". I en kastbar kopia av testdatabasen (304 är redan körd i kedjan): omklassningen av
-- befintliga rader vid omkörning, filtret mot installerade migrationer (supabase_migrations läggs här som stubbe),
-- vyn som ägaren, rollbacken (221:s funktion och spärr exakt som före 304, rader tillbaka till annat), en andra
-- rollback och en ny körning. Varje fil körs utan transaktion, som grinden kör dem. Skriver en rad per prov
-- ("ok …" eller "FEL …") och sist "antal N"; selftest.sh kräver att ingen rad börjar med FEL och att alla prov kördes.
-- Variabeln fore304 är fingeravtrycket av 221:s funktion och spärr, läst i kedjan just före 304.
\set ON_ERROR_STOP 1
set client_min_messages = warning;
do $vakt304$ begin
  if current_database() !~ '^zeus_selftest(_|$)' then raise exception '304-prov kräver isolerad testdatabas'; end if;
end $vakt304$;

create temp table utfall (nr int, ok boolean, text text);
create temp table fore (avtryck text);
insert into fore values (:'fore304');

-- Funktionen (text, rättigheter, ägare) och spärren på agent, samma uttryck som selftest.sh läser före 304.
create function pg_temp.avtryck304() returns text language sql as $$
  select md5(pg_get_functiondef(p.oid) || coalesce(p.proacl::text, '') || p.proowner::regrole::text)
         || ':' || (select string_agg(c.conname || '=' || pg_get_constraintdef(c.oid), '|' order by c.conname)
                      from pg_constraint c
                     where c.conrelid = 'zeus_agent_pr'::regclass and c.contype = 'c'
                       and pg_get_constraintdef(c.oid) like '%agent%')
    from pg_proc p where p.oid = 'zeus_agent_pr_rapportera(jsonb)'::regprocedure
$$;
create function pg_temp.sjalvtest(namn text) returns text language plpgsql as $$
declare v text;
begin
  execute format('select count(*) filter (where ok) || ''/'' || count(*)
                    || coalesce('' '' || string_agg(test || '': '' || coalesce(detalj, ''''), '' | '') filter (where ok is not true), '''')
                    from %I()', namn) into v;
  return v;
end $$;
create function pg_temp.agenter() returns text language sql as $$
  select string_agg(pr_nummer || '=' || agent, ',' order by pr_nummer) from zeus_agent_pr where pr_nummer between 9993401 and 9993405
$$;

-- Rader som 221 skrev (kimi/ och zeus-drift-godkand/ blev annat), som i drift före 304.
insert into zeus_agent_pr (pr_nummer, agent, gren, titel, tillstand, skapad_at, uppdaterad_at, rapporterad_at) values
  (9993401, 'annat', 'kimi/prov-304', 'kimi', 'oppen', now() - interval '2 days', now() - interval '1 day', '2026-11-01 10:00+00'),
  (9993402, 'annat', 'zeus-drift-godkand/prov-304', 'kvitto', 'mergad', now() - interval '2 days', now() - interval '1 day', '2026-11-01 10:00+00'),
  (9993403, 'kimi', 'koordinator/prov-304', 'koordinator', 'stangd', now() - interval '2 days', now() - interval '1 day', '2026-11-01 10:00+00'),
  (9993404, 'annat', 'feature/prov-304', 'annat', 'utkast', now() - interval '2 days', now() - interval '1 day', '2026-11-01 10:00+00'),
  (9993405, 'codex', 'codex/prov-304', 'codex', 'oppen', now() - interval '2 days', now() - interval '1 day', '2026-11-01 10:00+00');
create temp table rader_fore as select pr_nummer, gren, titel, tillstand, uppdaterad_at, rapporterad_at from zeus_agent_pr
  where pr_nummer between 9993401 and 9993405;

-- Omkörning av 304 över raderna: omklassning av bara agent.
\ir ../../supabase/migrations/304_pagar_nu.sql
insert into utfall select 1, pg_temp.agenter() = '9993401=kimi,9993402=drift,9993403=kimi,9993404=annat,9993405=codex',
  'omkörningen omklassar kimi/ och zeus-drift-godkand/ (' || pg_temp.agenter() || ')';
insert into utfall select 2, not exists (
    select pr_nummer, gren, titel, tillstand, uppdaterad_at, rapporterad_at from zeus_agent_pr where pr_nummer between 9993401 and 9993405
    except select * from rader_fore),
  'omklassningen ändrar bara agent';
insert into utfall select 3, pg_temp.sjalvtest('zeus_selftest_pagar_nu_304') = '6/6',
  'självtestet efter omkörningen: ' || pg_temp.sjalvtest('zeus_selftest_pagar_nu_304');
insert into utfall select 4, pg_temp.sjalvtest('zeus_selftest_agentaktivitet_221') = '5/5',
  '221:s självtest efter 304: ' || pg_temp.sjalvtest('zeus_selftest_agentaktivitet_221');

-- Filtret mot installerade migrationer, med Supabase-tabellen som stubbe (bara i den här kopian).
create schema supabase_migrations;
create table supabase_migrations.schema_migrations (version text primary key, statements text[], name text);
insert into supabase_migrations.schema_migrations (version, name) values
  ('20261105071337', '221_agentaktivitet'), ('20261112180640', '302_las_vantar_kort');
do $filter304$
declare s jsonb;
begin
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  execute 'set local role service_role';
  s := zeus_drift_vantar_rapportera(jsonb_build_array(
    jsonb_build_object('nummer', '221', 'har_ja', true, 'sql_sha256', repeat('a', 64)),
    jsonb_build_object('nummer', '302', 'har_ja', false),
    jsonb_build_object('nummer', '303', 'har_ja', true, 'sql_sha256', repeat('b', 64)),
    jsonb_build_object('nummer', '304', 'har_ja', false, 'sql_sha256', null)));
  execute 'reset role';
  insert into utfall select 5, s = '{"antal": 2}'::jsonb
    and (select string_agg(nummer, ',' order by nummer) from zeus_drift_vantar) = '303,304',
    'installerade 221 och 302 sparas inte; 303 och 304 väntar (' || s::text || ')';
end $filter304$;
do $vy304$
declare v text;
begin
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com"}', true);
  execute 'set local role authenticated';
  select string_agg(typ || ':' || nummer || ':' || coalesce(agent, '-') || ':' || rubrik, ' | ' order by typ, nummer) into v
    from zeus_pagar_nu where typ = 'drift' or nummer between 9993401 and 9993405;
  execute 'reset role';
  insert into utfall select 6, v = 'drift:303:-:Migration 303 är godkänd och väntar på installation | '
                               || 'drift:304:-:Migration 304 väntar på ditt ja | pr:9993401:kimi:kimi | '
                               || 'pr:9993404:annat:annat | pr:9993405:codex:codex',
    'ägaren ser öppna PR:er, utkast och väntande installationer (' || coalesce(v, 'inga') || ')';
end $vy304$;
insert into utfall select 7, pg_temp.sjalvtest('zeus_selftest_pagar_nu_304') = '6/6',
  'självtestet med supabase_migrations på plats: ' || pg_temp.sjalvtest('zeus_selftest_pagar_nu_304');

-- Rollbacken: 221:s funktion och spärr exakt som före 304, raderna tillbaka till annat, 304:s objekt borta.
\ir ../../supabase/rollback/304_pagar_nu.sql
insert into utfall select 8, pg_temp.avtryck304() = (select avtryck from fore),
  'rollbacken återställer 221:s funktion, rättigheter och spärr exakt';
insert into utfall select 9, pg_temp.agenter() = '9993401=annat,9993402=annat,9993403=kimi,9993404=annat,9993405=codex',
  'rader från kimi/ och zeus-drift-godkand/ har annat igen (' || pg_temp.agenter() || ')';
insert into utfall select 10, to_regclass('zeus_pagar_nu') is null and to_regclass('zeus_drift_vantar') is null
  and to_regprocedure('zeus_drift_vantar_rapportera(jsonb)') is null
  and to_regprocedure('zeus_selftest_pagar_nu_304()') is null,
  'vyn, tabellen, RPC:n och självtestet är borta';
insert into utfall select 11, pg_temp.sjalvtest('zeus_selftest_agentaktivitet_221') = '5/5',
  '221:s självtest efter rollbacken: ' || pg_temp.sjalvtest('zeus_selftest_agentaktivitet_221');

-- En andra rollback ändrar inget.
\ir ../../supabase/rollback/304_pagar_nu.sql
insert into utfall select 12, pg_temp.avtryck304() = (select avtryck from fore)
  and pg_temp.agenter() = '9993401=annat,9993402=annat,9993403=kimi,9993404=annat,9993405=codex',
  'en andra rollback ändrar inget';

-- Och 304 kan läggas igen efter en rollback.
\ir ../../supabase/migrations/304_pagar_nu.sql
insert into utfall select 13, pg_temp.sjalvtest('zeus_selftest_pagar_nu_304') = '6/6'
  and pg_temp.agenter() = '9993401=kimi,9993402=drift,9993403=kimi,9993404=annat,9993405=codex',
  'ny körning efter rollbacken: ' || pg_temp.sjalvtest('zeus_selftest_pagar_nu_304');

select case when ok then 'ok ' else 'FEL ' end || nr || ' ' || text from utfall order by nr;
select 'antal ' || count(*) from utfall;
