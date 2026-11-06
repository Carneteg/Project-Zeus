-- 247: Jev bara i klassen typat_beslut (Tobias 2026-11-06: "yes, it is a working key. Yes to production").
-- Självtestet zeus_selftest_jev_247 ska vara grönt i alla elva delar och lämna routning, lås, priser, inställningar,
-- arbetsytor, leverantörer och växelns logg oförändrade; 114:s, 191:s, 223:s, 241:s och 244:s självtest ska också vara
-- gröna. Mutationsproven tar bort det 247 lägger till (klassen, routningen, koden, spärrens delar, taket, anteckningen,
-- projekt, styrkontraktets undantag) eller rubbar det som inte ska ändras (las-stor, kontrollerna); varje mutation ska ge rött i rätt prov
-- (selftest.sh skriver ut antalet). Varje mutation görs i en egen transaktion och rullas tillbaka.
\set ON_ERROR_STOP on
begin;
do $$
declare
  r record; fel text := ''; n int := 0; fore text; efter text; t text;
begin
  select md5(coalesce((select string_agg(x.klass || x.ordning || x.provider || x.model, '|' order by x.klass, x.ordning) from zeus_routing x), '')
          || coalesce((select string_agg(x.workspace_id::text || coalesce(x.klass, '*') || x.provider || x.model, '|' order by x.workspace_id, x.klass) from zeus_model_locks x), '')
          || coalesce((select string_agg(x.provider || x.model || x.aktiv::text || coalesce(x.sek_per_mtok_in::text, '-'), '|' order by x.provider, x.model) from zeus_model_prices x), '')
          || coalesce((select string_agg(x.nyckel || x.varde::text, '|' order by x.nyckel) from zeus_installningar x), '')
          || coalesce((select string_agg(x.slug || x.tillatna_leverantorer::text, '|' order by x.slug) from zeus_workspaces x), '')
          || coalesce((select string_agg(x.id || x.aktiv::text || coalesce(x.anteckning, ''), '|' order by x.id) from zeus_providers x), '')
          || (select count(*)::text from zeus_vaxel_log))
    into fore;
  for r in select * from zeus_selftest_jev_247() loop
    n := n + 1;
    if r.ok is not true then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  foreach t in array array['zeus_selftest_jev_grind', 'zeus_selftest_search_path_konstanter', 'zeus_selftest_las_stor_223',
                           'zeus_selftest_utan_sparr_241', 'zeus_selftest_openai_aistudio_244'] loop
    for r in execute format('select * from %I()', t) loop
      if r.ok is not true then fel := fel || t || ': ' || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
    end loop;
  end loop;
  select md5(coalesce((select string_agg(x.klass || x.ordning || x.provider || x.model, '|' order by x.klass, x.ordning) from zeus_routing x), '')
          || coalesce((select string_agg(x.workspace_id::text || coalesce(x.klass, '*') || x.provider || x.model, '|' order by x.workspace_id, x.klass) from zeus_model_locks x), '')
          || coalesce((select string_agg(x.provider || x.model || x.aktiv::text || coalesce(x.sek_per_mtok_in::text, '-'), '|' order by x.provider, x.model) from zeus_model_prices x), '')
          || coalesce((select string_agg(x.nyckel || x.varde::text, '|' order by x.nyckel) from zeus_installningar x), '')
          || coalesce((select string_agg(x.slug || x.tillatna_leverantorer::text, '|' order by x.slug) from zeus_workspaces x), '')
          || coalesce((select string_agg(x.id || x.aktiv::text || coalesce(x.anteckning, ''), '|' order by x.id) from zeus_providers x), '')
          || (select count(*)::text from zeus_vaxel_log))
    into efter;
  if fel <> '' then raise exception '247: självtestet är rött: %', fel; end if;
  if n <> 11 then raise exception '247: självtestet gav % rader, väntade 11', n; end if;
  if fore <> efter then raise exception '247: självtestet lämnade ändrad routning, lås, pris, inställning, arbetsyta, leverantör eller logg efter sig'; end if;
end $$;
rollback;

-- Migrationen är idempotent: en andra körning ändrar ingenting (routning, klasser, inställningen, leverantören, projekt).
begin;
create temp table fore_247 as
  select md5(coalesce((select string_agg(x.klass || x.ordning || x.provider || x.model, '|' order by x.klass, x.ordning) from zeus_routing x), '')
          || coalesce((select string_agg(row(x.klass, x.beskrivning, x.max_tokens_tak, x.aktiv)::text, '|' order by x.klass) from zeus_klasser x), '')
          || coalesce((select string_agg(row(x.nyckel, x.varde, x.standard, x.min, x.max, x.beskrivning)::text, '|' order by x.nyckel) from zeus_installningar x), '')
          || coalesce((select string_agg(x.id || coalesce(x.anteckning, ''), '|' order by x.id) from zeus_providers x), '')
          || coalesce((select string_agg(x.slug || x.tillatna_leverantorer::text, '|' order by x.slug) from zeus_workspaces x), '')) as h;
\ir ../../supabase/migrations/247_jev_typade_beslut.sql
do $$
begin
  if (select h from fore_247) <> md5(coalesce((select string_agg(x.klass || x.ordning || x.provider || x.model, '|' order by x.klass, x.ordning) from zeus_routing x), '')
          || coalesce((select string_agg(row(x.klass, x.beskrivning, x.max_tokens_tak, x.aktiv)::text, '|' order by x.klass) from zeus_klasser x), '')
          || coalesce((select string_agg(row(x.nyckel, x.varde, x.standard, x.min, x.max, x.beskrivning)::text, '|' order by x.nyckel) from zeus_installningar x), '')
          || coalesce((select string_agg(x.id || coalesce(x.anteckning, ''), '|' order by x.id) from zeus_providers x), '')
          || coalesce((select string_agg(x.slug || x.tillatna_leverantorer::text, '|' order by x.slug) from zeus_workspaces x), '')) then
    raise exception '247: en andra körning av migrationen ändrade routning, klasser, inställningar, leverantören eller arbetsytorna';
  end if;
end $$;
rollback;

create function pg_temp.rott(p_mutation text, p_fall int[]) returns text language plpgsql as $$
declare v_rott int[];
begin
  select array_agg(n::int order by n) into v_rott
    from zeus_selftest_jev_247() with ordinality t(test, ok, detalj, n) where ok is not true;
  if v_rott is null or not (v_rott @> p_fall) then
    raise exception '247: mutationen (%) fångades inte: röda fall %, väntade %', p_mutation, coalesce(v_rott::text, 'inga'), p_fall;
  end if;
  return p_mutation || ' fångas av ' || p_fall::text;
end $$;
create function pg_temp.mutera247(p_fn regprocedure, p_gammal text, p_ny text, p_fall int[], p_namn text) returns text
language plpgsql as $$
declare v_def text := pg_get_functiondef(p_fn);
begin
  if position(p_gammal in v_def) = 0 then raise exception 'mutationen (%) hittar inte texten', p_namn; end if;
  execute replace(v_def, p_gammal, p_ny);
  return pg_temp.rott(p_namn, p_fall);
end $$;

-- A. Växelns lista utan jev (som före 247): prov 3 rött.
begin;
select pg_temp.mutera247('zeus_vaxel_implementerade()', '''mistral'', ''jev'', ', '''mistral'', ', array[3], 'jev saknas i zeus_vaxel_implementerade');
rollback;
-- B. Klassen avstängd: prov 1 rött.
begin;
update zeus_klasser set aktiv = false where klass = 'typat_beslut';
select pg_temp.rott('typat_beslut avstängd', array[1]);
rollback;
-- C. Routningen saknar jev: prov 2 och 4 (motprovet) röda.
begin;
delete from zeus_routing where klass = 'typat_beslut';
select pg_temp.rott('typat_beslut utan routning', array[2, 4]);
rollback;
-- D. Spärren släpper jev i andra klasser: prov 4, 5 och 6 röda.
begin;
select pg_temp.mutera247('zeus_jev_typat_beslut_guard()', 'if new.provider = ''jev'' and new.klass is distinct from ''typat_beslut'' then',
                         'if false then', array[4, 5, 6], 'jev tillåten i andra klasser');
rollback;
-- E. Spärren släpper andra leverantörer i typat_beslut: prov 4, 5 och 6 röda.
begin;
select pg_temp.mutera247('zeus_jev_typat_beslut_guard()', 'if new.klass = ''typat_beslut'' and new.provider is distinct from ''jev'' then',
                         'if false then', array[4, 5, 6], 'typat_beslut till andra leverantörer');
rollback;
-- F. Spärren kräver inte schemats avtryck: prov 6 rött.
begin;
select pg_temp.mutera247('zeus_jev_typat_beslut_guard()', 'and (to_jsonb(new) ->> ''beslutsschema_sha256'') is null', 'and false',
                         array[6], 'typat_beslut utan schema');
rollback;
-- G. Spärren saknas i zeus_routing: prov 4 rött.
begin;
drop trigger zeus_routing_jev_typat_beslut on zeus_routing;
select pg_temp.rott('ingen spärr i zeus_routing', array[4]);
rollback;
-- H. Spärren saknas i zeus_model_locks: prov 5 rött.
begin;
drop trigger zeus_model_locks_jev_typat_beslut on zeus_model_locks;
select pg_temp.rott('ingen spärr i zeus_model_locks', array[5]);
rollback;
-- I. Spärren saknas i växelns logg: prov 6 rött.
begin;
drop trigger zeus_vaxel_log_jev_typat_beslut on zeus_vaxel_log;
select pg_temp.rott('ingen spärr i zeus_vaxel_log', array[6]);
rollback;
-- J. Spärren nekar också hoppade rader (växeln kan inte logga sin vägran): prov 6 rött.
begin;
drop trigger zeus_vaxel_log_jev_typat_beslut on zeus_vaxel_log;
create trigger zeus_vaxel_log_jev_typat_beslut before insert or update on zeus_vaxel_log
  for each row execute function zeus_jev_typat_beslut_guard();
select pg_temp.rott('hoppade jev-rader nekas', array[6]);
rollback;
-- K. Dygnstaket som före 247 (max 5, standard 1): prov 7 rött.
begin;
update zeus_installningar set varde = '1', standard = '1', max = 5 where nyckel = 'jev.prov_per_dygn';
select pg_temp.rott('jev.prov_per_dygn som före 247', array[7]);
rollback;
-- L. Klasskontrollen i växelns logg utan typat_beslut: prov 6 och 8 röda.
begin;
alter table zeus_vaxel_log drop constraint zeus_vaxel_log_klass_check;
alter table zeus_vaxel_log add constraint zeus_vaxel_log_klass_check
  check (klass in ('klassa', 'sammanfatta', 'skriva', 'koda-liten', 'koda-stor', 'granska', 'research', 'bild/media', 'las-stor')) not valid;
select pg_temp.rott('zeus_vaxel_log_klass_check utan typat_beslut', array[6, 8]);
rollback;
-- M. las-stor rubbad: prov 8 rött.
begin;
alter table zeus_routing disable trigger zeus_routing_las_stor;
insert into zeus_routing (klass, ordning, provider, model)
select 'las-stor', 70, provider, model from zeus_model_prices where provider not in ('gemini_vertex_eu', 'jev') order by provider, model limit 1;
select pg_temp.rott('las-stor utanför Vertex EU', array[8]);
rollback;
-- N. Anteckningen som före 247: prov 9 rött.
begin;
update zeus_providers set anteckning = 'Beslutslagret är pausat enligt 0.2. Nyckeln kan sparas men växeln anropar inte Jev.' where id = 'jev';
select pg_temp.rott('jev-anteckningen utan rollen', array[9]);
rollback;
-- O. Projekt utan jev: prov 9 rött.
begin;
update zeus_workspaces set tillatna_leverantorer = array_remove(tillatna_leverantorer, 'jev') where slug = 'projekt';
select pg_temp.rott('projekt utan jev', array[9]);
rollback;
-- P. Jev får en förmåga i trappan (kan väljas som byggare): prov 9 rött.
begin;
insert into zeus_modell_formaga (provider, model, niva, vag, anteckning) values ('jev', 'jev-1.13.0', 1, 'api', 'mutationsprov 247');
select pg_temp.rott('jev i trappan', array[9]);
rollback;
-- Q. Spärren körbar för service_role: prov 10 rött.
begin;
grant execute on function zeus_jev_typat_beslut_guard() to service_role;
select pg_temp.rott('spärren körbar för service_role', array[10]);
rollback;
-- R. Styrkontraktets spärr utan undantaget (växelns Jev-rad nekas): prov 11 rött.
begin;
select pg_temp.mutera247('zeus_vaxel_styrkontrakt_guard()', 'if new.styrkontrakt_undantag = ''jev_typat_beslut'' and new.provider = ''jev''',
                         'if false and new.provider = ''jev''', array[11], 'spärren utan Jevs undantag');
rollback;
-- S. Undantaget gäller varje rad utan stämpel: prov 11 rött.
begin;
select pg_temp.mutera247('zeus_vaxel_styrkontrakt_guard()',
                         'new.styrkontrakt_undantag = ''jev_typat_beslut'' and new.provider = ''jev'' and new.klass = ''typat_beslut''',
                         'true', array[11], 'undantaget för alla rader utan stämpel');
rollback;
-- T. Kontrollen av undantaget saknas: prov 11 rött.
begin;
alter table zeus_vaxel_log drop constraint zeus_vaxel_log_styrkontrakt_undantag_check;
select pg_temp.rott('ingen kontroll av undantaget', array[11]);
rollback;
-- U. Undantaget godtas men krävs inte för Jev: prov 11 rött.
begin;
alter table zeus_vaxel_log drop constraint zeus_vaxel_log_styrkontrakt_undantag_check;
alter table zeus_vaxel_log add constraint zeus_vaxel_log_styrkontrakt_undantag_check
  check (styrkontrakt_undantag is null
         or (styrkontrakt_undantag = 'jev_typat_beslut' and provider = 'jev' and klass = 'typat_beslut'
             and styrkontrakt_version is null and styrkontrakt_sha256 is null));
select pg_temp.rott('undantaget krävs inte för jev i typat_beslut', array[11]);
rollback;
-- V. Undantaget godtas med stämpeln: prov 11 rött.
begin;
alter table zeus_vaxel_log drop constraint zeus_vaxel_log_styrkontrakt_undantag_check;
alter table zeus_vaxel_log add constraint zeus_vaxel_log_styrkontrakt_undantag_check
  check ((styrkontrakt_undantag is not null) = (provider = 'jev' and klass = 'typat_beslut')
         and (styrkontrakt_undantag is null or styrkontrakt_undantag = 'jev_typat_beslut'));
select pg_temp.rott('undantaget med stämpeln', array[11]);
rollback;
-- W. Undantaget prövar inte uppdraget bakom raden: prov 11 rött.
begin;
select pg_temp.mutera247('zeus_vaxel_styrkontrakt_guard()', 'if new.task_id is not null and not exists (',
                         'if false and not exists (', array[11], 'undantaget utan uppdragets styrkontrakt');
rollback;
