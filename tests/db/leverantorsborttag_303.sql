-- 303 (#516): borttaget med driftlikt underlag (tests/db/leverantorsborttag_fore_303.sql körs före), idempotens,
-- självtestet och en rollback som återställer exakt. I en kastbar kopia av testdatabasen; varje fil körs utan
-- transaktion, som grinden kör dem. Skriver en rad per prov ("ok …" eller "FEL …") och sist "antal N";
-- selftest.sh kräver att ingen rad börjar med FEL och att alla prov kördes.
\set ON_ERROR_STOP 1
set client_min_messages = warning;
do $vakt303$ begin
  if current_database() !~ '^zeus_selftest(_|$)' then raise exception '303-prov kräver isolerad testdatabas'; end if;
end $vakt303$;

create temp table utfall (nr int, ok boolean, text text);

-- Läget i de tabeller som 303 och rollbacken rör, ett fingeravtryck per tabell. Loggen över nycklar räknas utan
-- 303:s och återställningens egna rader (loggen ändras aldrig bakåt); arbetsytornas updated_at sätts av deras spärr.
create function pg_temp.lage303() returns table (tabell text, avtryck text) language sql as $$
  select 'zeus_providers', md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by x.id), '')) from zeus_providers x
  union all select 'zeus_routing', md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by x.id), '')) from zeus_routing x
  union all select 'zeus_model_prices', md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by x.provider, x.model), '')) from zeus_model_prices x
  union all select 'zeus_model_locks', md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by to_jsonb(x)::text), '')) from zeus_model_locks x
  union all select 'zeus_modell_godkannande', md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by x.klass, x.provider, x.model), '')) from zeus_modell_godkannande x
  union all select 'zeus_model_price_schedule', md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by x.provider, x.model, x.giltig_fran), '')) from zeus_model_price_schedule x
  union all select 'zeus_modell_budget', md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by x.provider, x.model), '')) from zeus_modell_budget x
  union all select 'zeus_modellanslutningar', md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by to_jsonb(x)::text), '')) from zeus_modellanslutningar x
  union all select 'zeus_secrets', md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by x.id), '')) from zeus_secrets x
  union all select 'zeus_secret_audit', md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by x.id), ''))
    from zeus_secret_audit x where x.aktor not in ('migration 303 (#516)', 'återställning 303')
  union all select 'zeus_workspaces', md5(coalesce(string_agg((to_jsonb(x) - 'updated_at')::text, '|' order by x.id), '')) from zeus_workspaces x
  union all select 'zeus_vaxel_log', count(*)::text from zeus_vaxel_log
  union all select 'zeus_provbank_resultat', md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by x.id), '')) from zeus_provbank_resultat x
  union all select 'zeus_modell_formaga', md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by x.provider, x.model, x.niva, x.vag), '')) from zeus_modell_formaga x
  union all select 'spärrar', string_agg(c.conname || ':' || c.convalidated || ':' || pg_get_constraintdef(c.oid), '|' order by c.conname collate "C")
    from pg_constraint c where c.conname in ('zeus_providers_id_check', 'zeus_secrets_kind_check')
  union all select 'anropbar_276', md5(pg_get_functiondef('zeus_selftest_modellval_anropbar()'::regprocedure))
  union all select 'nya_leverantorer_225', md5(pg_get_functiondef('zeus_selftest_nya_leverantorer_225()'::regprocedure))
$$;
create temp table lage303 (steg text, tabell text, avtryck text);
create function pg_temp.skillnad303(a text, b text) returns text language sql as $$
  -- collate "C": listan jämförs med en fast sträng, och CI:s kluster sorterar inte som ett C-kluster.
  select coalesce(string_agg(x.tabell, ', ' order by x.tabell collate "C"), '') from (
    select tabell, avtryck from lage303 where steg = a
    except select tabell, avtryck from lage303 where steg = b) x
$$;
create function pg_temp.sjalvtest303() returns text language plpgsql as $$
begin
  return (select count(*) filter (where ok) || '/' || count(*)
                 || coalesce(' ' || string_agg(test || ': ' || coalesce(detalj, ''), ' | ') filter (where ok is not true), '')
            from zeus_selftest_leverantorsborttag_303());
end $$;
create temp table fore303 as
  select s.id, s.aktiv, s.updated_at from zeus_secrets s where s.kind in ('deepinfra', 'nebius', 'composio', 'glasser', 'qodo');
insert into lage303 select 'före', * from pg_temp.lage303();

insert into utfall select 1, count(*) filter (where aktiv) = 17 and count(*) filter (where not aktiv) = 1,
  'underlaget: 17 aktiva nycklar av de fem typerna och en redan inaktiv' from fore303;

-- Första körningen.
\ir ../../supabase/migrations/303_leverantorsborttag_516.sql
insert into lage303 select 'efter1', * from pg_temp.lage303();
insert into utfall select 2, pg_temp.sjalvtest303() = '9/9', 'självtestet efter första körningen: ' || pg_temp.sjalvtest303();
insert into utfall select 3, (select count(*) from zeus_secrets where kind in ('deepinfra', 'nebius', 'composio', 'glasser', 'qodo')) = 18
  and not exists (select 1 from zeus_secrets where kind in ('deepinfra', 'nebius', 'composio', 'glasser', 'qodo') and aktiv),
  'inga nyckelrader raderas, alla 17 aktiva inaktiveras';
insert into utfall select 4, (select count(*) from zeus_secret_audit a join fore303 f on f.id = a.secret_id and f.aktiv
                                where a.handling = 'inaktiverad' and a.aktor = 'migration 303 (#516)') = 17
  and (select count(*) from zeus_secret_audit where aktor = 'migration 303 (#516)') = 17,
  'en loggrad per inaktiverad nyckel, inga andra';
insert into utfall select 5, exists (select 1 from fore303 f join zeus_secrets s on s.id = f.id
                                      where not f.aktiv and s.updated_at = f.updated_at and not s.aktiv),
  'den redan inaktiva nyckeln är orörd';
insert into utfall select 6, pg_temp.skillnad303('före', 'efter1') = 'anropbar_276, nya_leverantorer_225, spärrar, zeus_model_locks, zeus_model_price_schedule, zeus_model_prices, zeus_modell_budget, zeus_modell_godkannande, zeus_providers, zeus_routing, zeus_secrets, zeus_workspaces',
  'första körningen ändrar bara styrraderna, nycklarna, spärrarna och de två lappade självtesterna (ändrat: '
  || pg_temp.skillnad303('före', 'efter1') || ')';
insert into utfall select 7, (select bool_and(ok) from zeus_selftest_modellval_anropbar())
  and (select bool_and(ok) from zeus_selftest_nya_leverantorer_225()), '276:s och 225:s självtester är gröna efter lappen';
insert into utfall select 8, (select convalidated from pg_constraint where conname = 'zeus_secrets_kind_check') is false,
  'spärren för nyckeltyper är NOT VALID, historiken står kvar';

-- Omkörning: ingenting ändras.
\ir ../../supabase/migrations/303_leverantorsborttag_516.sql
insert into lage303 select 'efter2', * from pg_temp.lage303();
insert into utfall select 9, pg_temp.sjalvtest303() = '9/9' and pg_temp.skillnad303('efter1', 'efter2') = ''
  and (select count(*) from zeus_secret_audit where aktor = 'migration 303 (#516)') = 17,
  'omkörningen ändrar inget (ändrat: ' || pg_temp.skillnad303('efter1', 'efter2') || ')';

-- Rollbacken: allt tillbaka som före, utom loggens egna rader (en återaktivering per nyckel).
\ir ../../supabase/rollback/303_leverantorsborttag_516.sql
insert into lage303 select 'åter', * from pg_temp.lage303();
insert into utfall select 10, pg_temp.skillnad303('före', 'åter') = '' and pg_temp.skillnad303('åter', 'före') = '',
  'rollbacken återställer exakt (avvikande: ' || pg_temp.skillnad303('före', 'åter') || ')';
insert into utfall select 11, (select count(*) from zeus_secret_audit where aktor = 'återställning 303' and handling = 'återaktiverad') = 17,
  'en loggrad per återaktiverad nyckel';
insert into utfall select 12, to_regclass('zeus_leverantorsborttag_303') is null
  and to_regprocedure('zeus_selftest_leverantorsborttag_303()') is null,
  'kopian och självtestet är borta efter rollbacken';

-- Och borttaget kan läggas igen efter en rollback.
\ir ../../supabase/migrations/303_leverantorsborttag_516.sql
insert into utfall select 13, pg_temp.sjalvtest303() = '9/9'
  and not exists (select 1 from zeus_secrets where kind in ('deepinfra', 'nebius', 'composio', 'glasser', 'qodo') and aktiv),
  'tredje körningen efter rollbacken: ' || pg_temp.sjalvtest303();

select case when ok then 'ok ' else 'FEL ' end || nr || ' ' || text from utfall order by nr;
select 'antal ' || count(*) from utfall;
