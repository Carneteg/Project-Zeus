-- 244: OpenAI och Gemini via AI Studio som byggare (Tobias 2026-11-06: "bygg så att open ai och ai studio också kan
-- bygga"). Självtestet zeus_selftest_openai_aistudio_244 ska vara grönt i alla sju delar och lämna routning, priser,
-- nycklar, arbetsytor och leverantörer oförändrade; 225:s självtest (DeepSeek och MiMo sist) och 191:s lista ska också
-- vara gröna. Mutationsproven tar bort det 244 lägger till (priset, cacheskrivningen, routningen, förmågan, koden) eller
-- rubbar det som inte ska ändras (DeepSeek sist, ingen ny först, las-stor, nyckelkravet); varje mutation ska ge rött i
-- rätt prov (selftest.sh skriver ut antalet). Varje mutation görs i en egen transaktion och rullas tillbaka.
\set ON_ERROR_STOP on
begin;
do $$
declare
  r record; fel text := ''; n int := 0; fore text; efter text; t text;
begin
  select md5(coalesce((select string_agg(x.klass || x.ordning || x.provider || x.model, '|' order by x.klass, x.ordning) from zeus_routing x), '')
          || coalesce((select string_agg(x.provider || x.model || x.aktiv::text || coalesce(x.sek_per_mtok_in::text, '-'), '|' order by x.provider, x.model) from zeus_model_prices x), '')
          || coalesce((select string_agg(x.id::text || x.aktiv::text, '|' order by x.id) from zeus_secrets x), '')
          || coalesce((select string_agg(x.slug || x.tillatna_leverantorer::text, '|' order by x.slug) from zeus_workspaces x), '')
          || coalesce((select string_agg(x.id || x.aktiv::text, '|' order by x.id) from zeus_providers x), ''))
    into fore;
  for r in select * from zeus_selftest_openai_aistudio_244() loop
    n := n + 1;
    if r.ok is not true then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  foreach t in array array['zeus_selftest_nya_leverantorer_225', 'zeus_selftest_search_path_konstanter'] loop
    for r in execute format('select * from %I()', t) loop
      if r.ok is not true then fel := fel || t || ': ' || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
    end loop;
  end loop;
  select md5(coalesce((select string_agg(x.klass || x.ordning || x.provider || x.model, '|' order by x.klass, x.ordning) from zeus_routing x), '')
          || coalesce((select string_agg(x.provider || x.model || x.aktiv::text || coalesce(x.sek_per_mtok_in::text, '-'), '|' order by x.provider, x.model) from zeus_model_prices x), '')
          || coalesce((select string_agg(x.id::text || x.aktiv::text, '|' order by x.id) from zeus_secrets x), '')
          || coalesce((select string_agg(x.slug || x.tillatna_leverantorer::text, '|' order by x.slug) from zeus_workspaces x), '')
          || coalesce((select string_agg(x.id || x.aktiv::text, '|' order by x.id) from zeus_providers x), ''))
    into efter;
  if fel <> '' then raise exception '244: självtestet är rött: %', fel; end if;
  if n <> 7 then raise exception '244: självtestet gav % rader, väntade 7', n; end if;
  if fore <> efter then raise exception '244: självtestet lämnade ändrad routning, pris, nyckel, arbetsyta eller leverantör efter sig'; end if;
  -- Ingen av de nya står först i en byggarklass, och förstahanden i koda-liten och koda-stor är densamma som före 244.
  if exists (select 1 from zeus_routing x where x.klass in ('koda-liten', 'koda-stor') and x.provider in ('openai', 'gemini_aistudio')
              and x.ordning = (select min(y.ordning) from zeus_routing y where y.klass = x.klass)) then
    raise exception '244: en ny modell står först i en byggarklass';
  end if;
end $$;
rollback;

-- Migrationen är idempotent: en andra körning ändrar ingenting (routning, priser, förmåga).
begin;
create temp table fore_244 as
  select md5(coalesce((select string_agg(x.klass || x.ordning || x.provider || x.model, '|' order by x.klass, x.ordning) from zeus_routing x), '')
          || coalesce((select string_agg(row(x.*)::text, '|' order by x.provider, x.model) from (select provider, model, tier, aktiv, sek_per_mtok_in,
                         sek_per_mtok_out, sek_per_mtok_cache_las, sek_per_mtok_cache_skriv, kalla from zeus_model_prices) x), '')
          || coalesce((select string_agg(row(x.provider, x.model, x.niva, x.vag, x.anteckning)::text, '|' order by x.provider, x.model) from zeus_modell_formaga x), '')) as h;
\ir ../../supabase/migrations/244_openai_aistudio_byggare.sql
do $$
begin
  if (select h from fore_244) <> md5(coalesce((select string_agg(x.klass || x.ordning || x.provider || x.model, '|' order by x.klass, x.ordning) from zeus_routing x), '')
          || coalesce((select string_agg(row(x.*)::text, '|' order by x.provider, x.model) from (select provider, model, tier, aktiv, sek_per_mtok_in,
                         sek_per_mtok_out, sek_per_mtok_cache_las, sek_per_mtok_cache_skriv, kalla from zeus_model_prices) x), '')
          || coalesce((select string_agg(row(x.provider, x.model, x.niva, x.vag, x.anteckning)::text, '|' order by x.provider, x.model) from zeus_modell_formaga x), '')) then
    raise exception '244: en andra körning av migrationen ändrade routning, pris eller förmåga';
  end if;
end $$;
-- Ett pris som ägaren satt skrivs inte över av en ny körning.
update zeus_model_prices set sek_per_mtok_in = 99, sek_per_mtok_out = 999 where provider = 'openai' and model = 'gpt-6-luna';
\ir ../../supabase/migrations/244_openai_aistudio_byggare.sql
do $$
begin
  if (select sek_per_mtok_in from zeus_model_prices where provider = 'openai' and model = 'gpt-6-luna') <> 99 then
    raise exception '244: migrationen skrev över ägarens pris';
  end if;
end $$;
rollback;

create function pg_temp.rott(p_mutation text, p_fall int[]) returns text language plpgsql as $$
declare v_rott int[];
begin
  select array_agg(n::int order by n) into v_rott
    from zeus_selftest_openai_aistudio_244() with ordinality t(test, ok, detalj, n) where ok is not true;
  if v_rott is null or not (v_rott @> p_fall) then
    raise exception '244: mutationen (%) fångades inte: röda fall %, väntade %', p_mutation, coalesce(v_rott::text, 'inga'), p_fall;
  end if;
  return p_mutation || ' fångas av ' || p_fall::text;
end $$;
create function pg_temp.mutera244(p_fn regprocedure, p_gammal text, p_ny text, p_fall int[], p_namn text) returns text
language plpgsql as $$
declare v_def text := pg_get_functiondef(p_fn);
begin
  if position(p_gammal in v_def) = 0 then raise exception 'mutationen (%) hittar inte texten', p_namn; end if;
  execute replace(v_def, p_gammal, p_ny);
  return pg_temp.rott(p_namn, p_fall);
end $$;

-- A. Växelns lista utan openai (som före 244): prov 1 och 7 röda.
begin;
select pg_temp.mutera244('zeus_vaxel_implementerade()', '''anthropic'', ''openai'', ', '''anthropic'', ', array[1, 7], 'openai saknas i zeus_vaxel_implementerade');
rollback;
-- B. Priset för gpt-6.1-sol inaktivt (som före 244): prov 2 och 7 röda.
begin;
update zeus_model_prices set aktiv = false where provider = 'openai' and model = 'gpt-6.1-sol';
select pg_temp.rott('gpt-6.1-sol utan aktivt pris', array[2, 7]);
rollback;
-- C. Cacheskrivningen saknas för gpt-6-astra: prov 2 rött.
begin;
update zeus_model_prices set sek_per_mtok_cache_skriv = null where provider = 'openai' and model = 'gpt-6-astra';
select pg_temp.rott('gpt-6-astra utan pris för cacheskrivning', array[2]);
rollback;
-- D. Faktorn för långt underlag saknas för gpt-6-luna: prov 2 rött.
begin;
update zeus_model_prices set lang_kontext_faktor = null, lang_kontext_troskel = null where provider = 'openai' and model = 'gpt-6-luna';
select pg_temp.rott('gpt-6-luna utan faktor för långt underlag', array[2]);
rollback;
-- E. AI Studio utan cacheträff: prov 2 rött. Självtestet läser dagens pris, och från 2027-01-01 kommer det ur
-- zeus_model_price_schedule (038). Mutationen tömmer därför båda källorna och kontrollerar att dagens pris saknas.
begin;
update zeus_model_prices set sek_per_mtok_cache_las = null where provider = 'gemini_aistudio' and model = 'gemini-3.8-flash';
update zeus_model_price_schedule set sek_per_mtok_cache_las = null where provider = 'gemini_aistudio' and model = 'gemini-3.8-flash';
do $$
begin
  if (select count(*) from zeus_model_prices_idag where provider = 'gemini_aistudio' and model = 'gemini-3.8-flash'
       and sek_per_mtok_cache_las is null) <> 1 then
    raise exception '244: mutationen tömde inte dagens pris för cacheträffen';
  end if;
end $$;
select pg_temp.rott('gemini-3.8-flash utan cacheträff', array[2]);
rollback;
-- F. Routningen saknar AI Studio i koda-stor (återrullat): prov 3 och 7 röda.
begin;
delete from zeus_routing where klass = 'koda-stor' and provider = 'gemini_aistudio' and model = 'gemini-3.8-flash';
select pg_temp.rott('gemini-3.8-flash saknas i koda-stor', array[3, 7]);
rollback;
-- G. DeepSeek står inte längre sist i koda-liten (den nya lades efter): prov 3 rött.
begin;
update zeus_routing set ordning = 90 where klass = 'koda-liten' and provider = 'gemini_aistudio' and model = 'gemini-3.8-flash';
select pg_temp.rott('deepseek inte sist i koda-liten', array[3]);
rollback;
-- H. En ny modell står först i koda-stor: prov 3 rött.
begin;
update zeus_routing set ordning = ordning + 100 where klass = 'koda-stor' and not (provider = 'openai' and model = 'gpt-6-astra');
select pg_temp.rott('gpt-6-astra först i koda-stor', array[3]);
rollback;
-- I. las-stor får OpenAI (spärren av): prov 4 rött.
begin;
alter table zeus_routing disable trigger zeus_routing_las_stor;
insert into zeus_routing (klass, ordning, provider, model) values ('las-stor', 60, 'openai', 'gpt-6.1-sol');
select pg_temp.rott('openai i las-stor', array[4]);
rollback;
-- J. Förmågan: gpt-6-astra på nivå 2 i stället för 3: prov 5 och 7 (trappan nivå 3) röda.
begin;
update zeus_modell_formaga set niva = 2 where provider = 'openai' and model = 'gpt-6-astra';
select pg_temp.rott('gpt-6-astra på fel nivå', array[5, 7]);
rollback;
-- K. AI Studio-modellen utan förmåga (trappan ser den inte): prov 5 rött.
begin;
delete from zeus_modell_formaga where provider = 'gemini_aistudio' and model = 'gemini-3.8-flash';
select pg_temp.rott('gemini-3.8-flash saknar förmåga', array[5]);
rollback;
-- L. Anropbarhetskontrollen utan nyckelkravet (en annan leverantörs nyckel räcker): prov 6 rött.
begin;
select set_config('zeus.secret_fn', '1', true);
insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
select gen_random_uuid(), id, 'anthropic', 'mutationsprov 244', gen_random_uuid(), 'mmmm', 'fungerar' from zeus_workspaces where slug = 'projekt';
select pg_temp.mutera244('zeus_modell_anropbar(text,text)', 'and s.kind = p_provider and s.aktiv', 'and s.aktiv', array[6],
                         'anropbar utan egen nyckel');
rollback;
-- M. Anropbarhetskontrollen släpper igenom abonnemang: prov 7 rött.
begin;
update zeus_model_prices set sek_per_mtok_in = 1, sek_per_mtok_out = 1, aktiv = true where provider = 'openai' and model = 'codex';
select pg_temp.mutera244('zeus_modell_anropbar(text,text)', 'and coalesce(m.tier, '''') <> ''abonnemang''', '', array[7],
                         'abonnemangsagenter anropbara');
rollback;
