-- 072: Gemini via Vertex AI i EU får priser och rätt region (Tobias beslut 2026-10-16).
--
-- Kontrollerat mot Googles prissida och modellsidor 2026-10-16:
--   gemini-3.8-flash       GA. Finns bara globalt och i multiregionerna us och eu,
--                          inte i europe-west4. Icke-globalt pris till och med
--                          2026-12-31: 0,825 / 4,125 USD per miljon tokens in/ut,
--                          cachad läsning 0,0825 USD; samma över 200K tokens.
--                          Från 2027-01-01: 1,65 / 8,25 / 0,165 USD.
--   gemini-3.8-flash-lite  finns inte som textmodell (bara TTS). Tobias valde
--   gemini-3.5-flash-lite  i stället: GA, global/us/eu, icke-globalt
--                          0,33 / 2,75 / 0,033 USD.
-- Omräknat med tabellens kurs 11 kr/USD, avrundat till ören.
--
--   zeus_installningar     leverantor.gemini_vertex_eu.region blir multiregionen
--                          "eu" (aiplatform.eu.rep.googleapis.com). Mönstret i 038
--                          godtar redan värdet; växeln och nyckelkontrollen bygger
--                          adressen i _shared/vertex.ts.
--   zeus_model_prices      3.8 Flash och 3.5 Flash-Lite på Vertex blir aktiva med
--                          pris; 3.8 Flash-Lite förblir inaktiv med orsaken.
--   zeus_model_price_schedule  prishöjningen 2027-01-01 för 3.8 Flash på Vertex.
--   zeus_routing           Vertex-raderna i klassa och sammanfatta pekar på 3.5
--                          Flash-Lite. AI Studio-raderna ändras inte.
-- Ändringarna loggas av zeus_installning_logga och kan ångras därifrån.

update zeus_installningar
   set varde = '"eu"', standard = '"eu"',
       beskrivning = 'Region för Gemini via Vertex AI: en EU-region eller multiregionen eu (0.8). gemini-3.8-flash och gemini-3.5-flash-lite finns bara i eu (072).'
 where nyckel = 'leverantor.gemini_vertex_eu.region';

update zeus_model_prices
   set sek_per_mtok_in = 9.08, sek_per_mtok_out = 45.38, sek_per_mtok_cache_las = 0.91, aktiv = true,
       kalla = 'Google Vertex AI, icke-globalt introduktionspris 0,825/4,125 USD, cache 0,0825 USD × 11 kr/USD (cloud.google.com pricing, 2026-10-16); fördubblas 2027-01-01 (zeus_model_price_schedule)',
       kontrollerad_den = '2026-10-16'
 where provider = 'gemini_vertex_eu' and model = 'gemini-3.8-flash';

insert into zeus_model_prices (provider, model, tier, sek_per_mtok_in, sek_per_mtok_out, sek_per_mtok_cache_las,
                               aktiv, kalla, kontrollerad_den)
values ('gemini_vertex_eu', 'gemini-3.5-flash-lite', 'billig', 3.63, 30.25, 0.36, true,
        'Google Vertex AI, icke-globalt pris 0,33/2,75 USD, cache 0,033 USD × 11 kr/USD (cloud.google.com pricing, 2026-10-16)',
        '2026-10-16')
on conflict (provider, model) do update
   set tier = excluded.tier, sek_per_mtok_in = excluded.sek_per_mtok_in, sek_per_mtok_out = excluded.sek_per_mtok_out,
       sek_per_mtok_cache_las = excluded.sek_per_mtok_cache_las, aktiv = excluded.aktiv, kalla = excluded.kalla,
       kontrollerad_den = excluded.kontrollerad_den;

update zeus_model_prices
   set aktiv = false,
       kalla = 'Finns inte som textmodell på Vertex (bara TTS, kontrollerat 2026-10-16); ersatt av gemini-3.5-flash-lite'
 where provider = 'gemini_vertex_eu' and model = 'gemini-3.8-flash-lite';

insert into zeus_model_price_schedule (provider, model, giltig_fran, sek_per_mtok_in, sek_per_mtok_out,
                                       sek_per_mtok_cache_las, kalla)
values ('gemini_vertex_eu', 'gemini-3.8-flash', '2027-01-01', 18.15, 90.75, 1.82,
        'Google Vertex AI, icke-globalt standardpris 1,65/8,25 USD, cache 0,165 USD × 11 kr/USD från 2027-01-01')
on conflict (provider, model, giltig_fran) do update
   set sek_per_mtok_in = excluded.sek_per_mtok_in, sek_per_mtok_out = excluded.sek_per_mtok_out,
       sek_per_mtok_cache_las = excluded.sek_per_mtok_cache_las, kalla = excluded.kalla;

update zeus_routing
   set model = 'gemini-3.5-flash-lite'
 where provider = 'gemini_vertex_eu' and model = 'gemini-3.8-flash-lite' and klass in ('klassa', 'sammanfatta');

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_vertex_eu();
create or replace function zeus_selftest_vertex_eu()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
begin
  test := 'Vertex går till multiregionen eu';
  ok := (select varde #>> '{}' from zeus_installningar where nyckel = 'leverantor.gemini_vertex_eu.region') = 'eu';
  detalj := case when ok then 'ok' else 'regionen är inte eu' end; return next;

  test := 'varje Vertex-modell i routningen har ett aktivt pris med cachepris';
  ok := exists (select 1 from zeus_routing where provider = 'gemini_vertex_eu')
    and not exists (select 1 from zeus_routing r left join zeus_model_prices p using (provider, model)
                    where r.provider = 'gemini_vertex_eu'
                      and (p.aktiv is not true or p.sek_per_mtok_in is null or p.sek_per_mtok_out is null
                           or p.sek_per_mtok_cache_las is null));
  detalj := case when ok then 'ok' else 'en Vertex-modell i routningen saknar aktivt pris' end; return next;

  test := 'gemini-3.8-flash-lite (finns inte) är inaktiv och används inte på Vertex';
  ok := not exists (select 1 from zeus_model_prices
                     where provider = 'gemini_vertex_eu' and model = 'gemini-3.8-flash-lite' and aktiv)
    and not exists (select 1 from zeus_routing where provider = 'gemini_vertex_eu' and model = 'gemini-3.8-flash-lite');
  detalj := case when ok then 'ok' else 'gemini-3.8-flash-lite används på Vertex' end; return next;

  test := 'prishöjningen 2027-01-01 för gemini-3.8-flash på Vertex finns';
  ok := exists (select 1 from zeus_model_price_schedule
                 where provider = 'gemini_vertex_eu' and model = 'gemini-3.8-flash' and giltig_fran = '2027-01-01');
  detalj := case when ok then 'ok' else 'prishöjningen saknas' end; return next;
end $$;

revoke execute on function zeus_selftest_vertex_eu() from public, anon, authenticated;
grant execute on function zeus_selftest_vertex_eu() to service_role;
