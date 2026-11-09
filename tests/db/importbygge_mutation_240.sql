-- Mutationsprov för 240: slås ett av villkoren ut ska zeus_selftest_importbygge_240() bli rött i rätt prov.
-- Varje mutation görs i en egen transaktion och rullas tillbaka. Självtestet körs med ägarens session (session_user
-- authenticator, som PostgREST). Körs av tests/db/selftest.sh efter självtesterna; varje fångad mutation skriver en rad
-- "... fångas av ...", och antalet ska vara lika många som anropen i filen.
\set ON_ERROR_STOP 1

create function pg_temp.kor240(p_test text, p_vad text)
returns text language plpgsql as $$
declare
  v_fall text;
begin
  grant execute on function zeus_selftest_importbygge_240() to authenticator;
  execute 'set local session authorization authenticator';
  select string_agg(test, ' | ') into v_fall from zeus_selftest_importbygge_240() where ok is not true;
  execute 'reset session authorization';
  if v_fall is null or position(p_test in v_fall) = 0 then
    raise exception 'mutationen "%" fångades inte av "%": röda prov %', p_vad, p_test, coalesce(v_fall, 'inga');
  end if;
  return p_vad || ' fångas av ' || p_test;
end $$;

create function pg_temp.mutera240(p_fn regprocedure, p_gammal text, p_ny text, p_test text)
returns text language plpgsql as $$
declare
  v_def text := pg_get_functiondef(p_fn);
begin
  if (length(v_def) - length(replace(v_def, p_gammal, ''))) / length(p_gammal) <> 1 then
    raise exception 'mutationen hittar inte texten exakt en gång i %: %', p_fn, p_gammal;
  end if;
  execute replace(v_def, p_gammal, p_ny);
  return pg_temp.kor240(p_test, p_fn::text || ': ' || p_gammal);
end $$;

-- Kontrollen: utan mutation är självtestet grönt med ägarens session.
begin;
grant execute on function zeus_selftest_importbygge_240() to authenticator;
set local session authorization authenticator;
do $$ begin
  if exists (select 1 from zeus_selftest_importbygge_240() where ok is not true or detalj <> 'ok') then
    raise exception 'självtestet 240 är rött utan mutation';
  end if;
end $$;
reset session authorization;
rollback;

begin;
select pg_temp.mutera240('zeus_import_bygg_hinder(uuid)',
  '  if m.id is null then',
  '  if false then',
  'före Proceed väljs ingen order');
rollback;

begin;
select pg_temp.mutera240('zeus_moln_nasta_bygge()',
  'or (i.importerad and not i.sjalv and zeus_import_bygg_hinder(o.id) is null)',
  'or (i.importerad and not i.sjalv)',
  'importen måste vara verifierad');
rollback;

begin;
select pg_temp.mutera240('zeus_moln_nasta_bygge()',
  'or (i.importerad and not i.sjalv and zeus_import_bygg_hinder(o.id) is null)',
  'or (false and zeus_import_bygg_hinder(o.id) is null)',
  'efter Proceed väljs ordern');
rollback;

begin;
select pg_temp.mutera240('zeus_import_bygg_hinder(uuid)',
  'if i.status <> ''klar'' or i.repo_id is null or i.repo_sha is null then',
  'if i.status <> ''klar'' then',
  'importen måste vara verifierad');
rollback;

begin;
select pg_temp.mutera240('zeus_import_bygg_hinder(uuid)',
  'if strpos(coalesce(pl.motivering',
  'if false and strpos(coalesce(pl.motivering',
  'planen spårar till baslinjen och gapet');
rollback;

begin;
select pg_temp.mutera240('zeus_import_bygg_hinder(uuid)',
  'and coalesce(s ->> ''typ'', ''bygg'') <> ''agare'') then',
  ') then',
  'planen spårar till baslinjen och gapet');
rollback;

begin;
select pg_temp.mutera240('zeus_import_bygg_hinder(uuid)',
  ' or lower(i.repo) <> lower(imp.repo) then',
  ' then',
  'projektorganisationens fall är oförändrat');
rollback;

begin;
select pg_temp.mutera240('zeus_byggorder_import_guard()',
  'and coalesce(current_setting(''zeus.importbygge_ja_fn'', true), '''') <> ''1''',
  'and false',
  'ingen automatisk merge: granskarens ja blir ägarens fråga');
rollback;

begin;
select pg_temp.mutera240('zeus_import_granskad(uuid,integer,text,text,text[],text)',
  'where zeus_sokvag_skyddad(f, x);',
  'where false;',
  'skyddade sökvägar nekas, och en träff i PR:en blir ägarens fråga');
rollback;

begin;
select pg_temp.mutera240('zeus_import_granskad(uuid,integer,text,text,text[],text)',
  'case when v_forsta then ''import_merge_forsta'' else ''import_merge'' end)',
  '''import_merge'')',
  'första merge per projekt är BK-B, sedan ägaråtgärd');
rollback;

begin;
select pg_temp.mutera240('zeus_import_granskad(uuid,integer,text,text,text[],text)',
  'if p_ci is null or p_ci not in (''gron'', ''ingen'') then',
  'if p_ci is null then',
  'ingen automatisk merge: granskarens ja blir ägarens fråga');
rollback;

begin;
select pg_temp.mutera240('zeus_import_granskad(uuid,integer,text,text,text[],text)',
  'if zeus_request_role() not in (''service_role'', '''') then',
  'if false then',
  'bara molnet granskar och bara ägaren svarar');
rollback;

begin;
select pg_temp.mutera240('zeus_importbygge_svar()',
  'if not zeus_agarens_session() then',
  'if false then',
  'bara molnet granskar och bara ägaren svarar');
rollback;

begin;
select pg_temp.mutera240('zeus_importbygge_svar()',
  'set status = ''godkand'', pr_nummer = s.pr_nummer',
  'set status = ''granskas'', pr_nummer = s.pr_nummer',
  'ägarens ja godkänner delen, nej ger en rättning');
rollback;

begin;
select pg_temp.mutera240('zeus_importbygge_svar()',
  'if o.forsok < v_max and',
  'if false and',
  'ägarens ja godkänner delen, nej ger en rättning');
rollback;

begin;
select pg_temp.mutera240('zeus_aterstall_kontroll(uuid,text,text)',
  'when exists (select 1 from zeus_projekt_infra x where x.project_id = p_projekt and x.importerad)',
  'when false',
  'återställning av kod i ett importerat repo blir en revert-PR');
rollback;

begin;
select pg_temp.mutera240('zeus_import_byggkontext(uuid)',
  '''lax $.**.kallor[*]''',
  '''lax $.kallor[*]''',
  'bygget får importens sammanhang');
rollback;

begin;
select pg_temp.mutera240('zeus_import_byggkontext(uuid)',
  '''skyddade_sokvagar'', to_jsonb(imp.skyddade_sokvagar)',
  '''skyddade_sokvagar'', ''[]''::jsonb',
  'bygget får importens sammanhang');
rollback;

begin;
select pg_temp.mutera240('zeus_import_bygg_hinder(uuid)',
  '  if m.analys_id is null then',
  '  if false then',
  'en målprofil utan baslinje bygger inte');
rollback;

begin;
select pg_temp.mutera240('zeus_aterstall_kontroll(uuid,text,text)',
  'when coalesce(zeus_projekt_bygg_budget(p_projekt), 0) <= 0 then',
  'when not exists (select 1 from zeus_projektmandat x where x.project_id = p_projekt and x.budget_bygge_sek > 0) then',
  'en ersatt plan återaktiveras med budget från ägarens höjningar');
rollback;

-- Regeln i beslutskön (253): den första mergefrågan per projekt är ett affärsbeslut.
begin;
update zeus_beslut_regel set klass = 'agaratgard' where prioritet = 48;
select pg_temp.kor240('första merge per projekt är BK-B, sedan ägaråtgärd', 'zeus_beslut_regel 48: klass agaratgard');
rollback;
