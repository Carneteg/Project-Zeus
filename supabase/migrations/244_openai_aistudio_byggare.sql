-- 244: OpenAI och Gemini via AI Studio som byggare i växeln. Regelverket: docs/specs/MODELLROLLER.md.
--
-- Tobias 2026-11-06: "bygg så att open ai och ai studio också kan bygga".
--
-- Växeln (supabase/functions/vaxel, samma PR) får kod för openai (Chat Completions på api.openai.com, Bearer) och
-- gemini_aistudio (Googles OpenAI-kompatibla endpoint på generativelanguage.googleapis.com, nyckeln i x-goog-api-key,
-- aldrig i adressen). Den här migrationen gör att databasen säger samma sak och att modellerna kan väljas:
--
-- 1. zeus_vaxel_implementerade(): samma lista som IMPLEMENTERADE i contract.ts (kontraktstestet jämför dem), med
--    191:s fasta search_path; 191:s självtest (zeus_selftest_search_path_konstanter) får den nya listan (som 225).
-- 2. Priserna (kontrollerade 2026-11-06 på leverantörernas egna prissidor) × 11 kr/USD (antagen kurs, samma som övriga):
--      OpenAI (developers.openai.com/api/docs/pricing, Standard, kort kontext <= 272K tokens in):
--        gpt-6-luna   0,10 in / 0,50 ut / 0,01 cacheträff / 0,125 cacheskrivning (30 min) USD
--        gpt-6.1-sol  2,00 / 10,00 / 0,10 / 2,50
--        gpt-6-astra 10,00 / 50,00 / 1,00 / 12,50
--      Över 272K tokens in är inpriset dubbelt och utpriset 1,5 gånger: Zeus räknar faktorn 2 på hela anropet (övre
--      gräns). Cacheskrivning sker som standard (30 min, 1,25 × inpriset) och rapporteras i
--      prompt_tokens_details.cache_write_tokens; växeln räknar den till cachens skrivpris.
--      Gemini AI Studio (aistudio.google.com/docs/pricing, Standard): gemini-3.8-flash 0,75 / 3,75 USD stämmer med
--      priset i drift; cacheträffen 0,075 USD (0,83 kr) läggs till, och 2027-01-01 (0,15 USD, 1,65 kr) i planen.
--      gemini-3.8-flash-lite finns inte som textmodell hos AI Studio (bara TTS) och förblir inaktiv.
--    Ett pris som ägaren redan satt skrivs inte över (bara rader utan pris uppdateras).
-- 3. Förmågan (trappan, zeus_modell_formaga): gpt-6.1-sol nivå 2 (finns), gpt-6-astra nivå 3, AI Studio
--    gemini-3.8-flash nivå 2, alla vag api. Abonnemangsagenterna codex och jules är oförändrade (körs aldrig av växeln).
-- 4. Routningen: byggarklasserna koda-liten och koda-stor får de nya modellerna sist bland de tidigare valen:
--      koda-liten: gemini_aistudio/gemini-3.8-flash (gpt-6.1-sol står redan där)
--      koda-stor:  openai/gpt-6.1-sol, openai/gpt-6-astra, gemini_aistudio/gemini-3.8-flash
--    DeepSeek och MiMo ska stå sist i sina klasser (225, docs/specs/MODELLROLLER.md): står de sist flyttas de ett
--    steg bakåt så att de förblir sist. Ingen modell flyttas fram och ingen rad tas bort. Billigast godkända först
--    (0.9) flyttar fram en ny modell när den klarat provuppgifterna, eller ägaren med Sätt först.
--    Befintliga rader för de nya modellerna i klassa, sammanfatta, skriva, granska och topp blir användbara när
--    priserna är aktiva; de ändras inte.
-- 5. Anropbarhetskontrollen är oförändrad (zeus_modell_anropbar): en modell är valbar som byggare först när den är
--    implementerad, har aktivt pris, leverantören är tillåten och aktiv i arbetsytan projekt och en aktiv nyckel
--    som inte är fel_nyckel eller saldo_slut finns i projekt. Nycklar läggs aldrig in av en migration.
-- 6. zeus_selftest_openai_aistudio_244(): körs av postgres, rullas tillbaka. 190:s självtest
--    (zeus_selftest_modellval_anropbar, 201:s version) använde openai som leverantören utan kod och byter till deepinfra.
--
-- Klassen las-stor (223) är oförändrad: bara Vertex AI i EU. Kräver 225 (spärr överst). Inga data raderas.
-- Växeln (supabase/functions/vaxel) måste driftsättas om efter migrationen.

-- Spärr: 244 bygger på 225:s leverantörer och lista. Saknas de avbryts migrationen här, innan något ändras.
do $$
begin
  if not exists (select 1 from zeus_providers where id = 'deepseek') or not exists (select 1 from zeus_providers where id = 'xiaomi_mimo')
     or not exists (select 1 from zeus_providers where id = 'openai') or not exists (select 1 from zeus_providers where id = 'gemini_aistudio') then
    raise exception '244 kräver 225 (leverantörerna deepseek, xiaomi_mimo, openai och gemini_aistudio ska finnas): kör 225 först';
  end if;
end $$;

-- ================================================================ 1. växelns kod

-- Samma lista som IMPLEMENTERADE i supabase/functions/vaxel/contract.ts (kontraktstestet jämför dem).
-- Fast tomt search_path som i 191 (create or replace tar bort den annars).
create or replace function zeus_vaxel_implementerade()
returns text[] language sql immutable set search_path = '' as $$
  select array['anthropic', 'openai', 'gemini_aistudio', 'gemini_vertex_eu', 'moonshot', 'mistral', 'deepseek', 'xiaomi_mimo']
$$;
revoke all on function zeus_vaxel_implementerade() from public, anon, authenticated;

-- 191:s självtest (225:s version) med den nya listan.
create or replace function zeus_selftest_search_path_konstanter()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
begin
  test := 'de tre konstantfunktionerna har search_path satt';
  ok := (select count(*) from pg_proc p
          where p.pronamespace = 'public'::regnamespace
            and p.proname in ('zeus_vaxel_implementerade', 'zeus_moln_timeout_min', 'zeus_moln_omforsokbar')
            and 'search_path=""' = any(p.proconfig)) = 3;
  detalj := (select string_agg(p.proname || '=' || coalesce(array_to_string(p.proconfig, ','), '-'), '; ' order by p.proname)
               from pg_proc p where p.pronamespace = 'public'::regnamespace
                and p.proname in ('zeus_vaxel_implementerade', 'zeus_moln_timeout_min', 'zeus_moln_omforsokbar'));
  return next;

  test := 'resultaten är oförändrade';
  ok := zeus_vaxel_implementerade() = array['anthropic', 'openai', 'gemini_aistudio', 'gemini_vertex_eu', 'moonshot', 'mistral', 'deepseek', 'xiaomi_mimo']
        and zeus_moln_timeout_min() = 30
        and zeus_moln_omforsokbar('start_uteblev') and zeus_moln_omforsokbar('stoppad_fore_start:order_stoppad')
        and not zeus_moln_omforsokbar('runtime_fel') and not zeus_moln_omforsokbar(null);
  detalj := null;
  return next;
end $$;
revoke all on function zeus_selftest_search_path_konstanter() from public, anon, authenticated, service_role;

-- ================================================================ 2. priserna

-- Nya rader läggs in; en befintlig rad uppdateras bara om den saknar pris (ägarens pris skrivs aldrig över).
insert into zeus_model_prices (provider, model, tier, sek_per_mtok_in, sek_per_mtok_out, sek_per_mtok_cache_las,
                               sek_per_mtok_cache_skriv, lang_kontext_troskel, lang_kontext_faktor, aktiv, kalla, kontrollerad_den) values
  ('openai', 'gpt-6-luna', 'billig', 1.10, 5.50, 0.11, 1.38, 272000, 2.00, true,
   'OpenAI Standard 0,10/0,50 USD, cacheträff 0,01, cacheskrivning 30 min 0,125 USD × 11 kr/USD; över 272K tokens in räknas faktorn 2 (developers.openai.com/api/docs/pricing, 2026-11-06)', '2026-11-06'),
  ('openai', 'gpt-6.1-sol', 'mellan', 22.00, 110.00, 1.10, 27.50, 272000, 2.00, true,
   'OpenAI Standard 2,00/10,00 USD, cacheträff 0,10, cacheskrivning 30 min 2,50 USD × 11 kr/USD; över 272K tokens in räknas faktorn 2 (developers.openai.com/api/docs/pricing, 2026-11-06)', '2026-11-06'),
  ('openai', 'gpt-6-astra', 'topp', 110.00, 550.00, 11.00, 137.50, 272000, 2.00, true,
   'OpenAI Standard 10,00/50,00 USD, cacheträff 1,00, cacheskrivning 30 min 12,50 USD × 11 kr/USD; över 272K tokens in räknas faktorn 2 (developers.openai.com/api/docs/pricing, 2026-11-06)', '2026-11-06')
on conflict (provider, model) do update
   set tier = excluded.tier, sek_per_mtok_in = excluded.sek_per_mtok_in, sek_per_mtok_out = excluded.sek_per_mtok_out,
       sek_per_mtok_cache_las = excluded.sek_per_mtok_cache_las, sek_per_mtok_cache_skriv = excluded.sek_per_mtok_cache_skriv,
       lang_kontext_troskel = excluded.lang_kontext_troskel, lang_kontext_faktor = excluded.lang_kontext_faktor,
       aktiv = true, kalla = excluded.kalla, kontrollerad_den = excluded.kontrollerad_den
 where zeus_model_prices.sek_per_mtok_in is null and zeus_model_prices.sek_per_mtok_out is null;

-- AI Studio: priset i drift stämmer; cacheträffen läggs till där den saknas.
update zeus_model_prices
   set sek_per_mtok_cache_las = 0.83, kontrollerad_den = '2026-11-06',
       kalla = 'Google AI Studio Standard 0,75/3,75 USD, cacheträff 0,075 USD × 11 kr/USD (aistudio.google.com/docs/pricing, 2026-11-06); fördubblas 2027-01-01 (zeus_model_price_schedule)'
 where provider = 'gemini_aistudio' and model = 'gemini-3.8-flash' and sek_per_mtok_cache_las is null;
update zeus_model_price_schedule set sek_per_mtok_cache_las = 1.65
 where provider = 'gemini_aistudio' and model = 'gemini-3.8-flash' and giltig_fran = '2027-01-01' and sek_per_mtok_cache_las is null;
update zeus_model_prices
   set kalla = 'Finns inte som textmodell hos AI Studio (bara gemini-3.8-flash-lite-tts, kontrollerat 2026-11-06)'
 where provider = 'gemini_aistudio' and model = 'gemini-3.8-flash-lite' and not aktiv and kalla = 'Modell-id och pris ej kontrollerade';

-- ================================================================ 3. förmågan (trappan)

update zeus_modell_formaga set anteckning = '244: via växeln (Chat Completions).', uppdaterad_at = now()
 where provider = 'openai' and model = 'gpt-6.1-sol' and anteckning = 'Växeln saknar ännu kod för OpenAI.';
insert into zeus_modell_formaga (provider, model, niva, vag, anteckning) values
  ('openai', 'gpt-6-astra', 3, 'api', '244: OpenAI:s största modell via växeln; undantag.'),
  ('gemini_aistudio', 'gemini-3.8-flash', 2, 'api', '244: Gemini via AI Studio i växeln (OpenAI-format).')
on conflict (provider, model) do nothing;

-- ================================================================ 4. routningen

-- Den nya raden läggs sist bland de tidigare valen. Står DeepSeek eller MiMo sist (225) flyttas den raden ett steg
-- bakåt och den nya tar dess plats, så att de två förblir sist. Ingen rad flyttas fram.
do $$
declare
  r record;
  sist record;
  nasta int;
begin
  for r in select * from (values
             (1, 'koda-liten', 'gemini_aistudio', 'gemini-3.8-flash'),
             (2, 'koda-stor', 'openai', 'gpt-6.1-sol'),
             (3, 'koda-stor', 'openai', 'gpt-6-astra'),
             (4, 'koda-stor', 'gemini_aistudio', 'gemini-3.8-flash')) v(nr, klass, provider, model)
           order by nr loop
    if exists (select 1 from zeus_routing x where x.klass = r.klass and x.provider = r.provider and x.model = r.model) then
      continue;
    end if;
    select x.id, x.ordning, x.provider into sist from zeus_routing x
     where x.klass = r.klass order by x.ordning desc limit 1;
    nasta := coalesce(sist.ordning, 0) + 1;
    if sist.provider in ('deepseek', 'xiaomi_mimo') then
      update zeus_routing set ordning = nasta where id = sist.id;
      insert into zeus_routing (klass, ordning, provider, model, verktyg) values (r.klass, sist.ordning, r.provider, r.model, '{}');
    else
      insert into zeus_routing (klass, ordning, provider, model, verktyg) values (r.klass, nasta, r.provider, r.model, '{}');
    end if;
  end loop;
end $$;

-- ================================================================ 5. självtestet

-- Kör: select * from zeus_selftest_openai_aistudio_244();  Allt rullas tillbaka.
create or replace function zeus_selftest_openai_aistudio_244()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  msg text;
  n int;
  r record;
  pws uuid;
  k text;
  val jsonb;
  ovriga text[];
begin
  begin
    -- 1. Växelns kod: listan är exakt kodens, med de två nya.
    test := 'zeus_vaxel_implementerade har openai och gemini_aistudio, i kodens ordning';
    ok := zeus_vaxel_implementerade() = array['anthropic', 'openai', 'gemini_aistudio', 'gemini_vertex_eu', 'moonshot', 'mistral', 'deepseek', 'xiaomi_mimo'];
    detalj := case when ok then 'ok' else zeus_vaxel_implementerade()::text end; return next;

    -- 2. Priserna: aktiva, med cachepriser och faktor för långt underlag; gpt-6.1-sol exakt; AI Studio med cacheträff.
    msg := null;
    for r in select v.model, p.aktiv, p.sek_per_mtok_in, p.sek_per_mtok_out, p.sek_per_mtok_cache_las, p.sek_per_mtok_cache_skriv,
                    p.lang_kontext_troskel, p.lang_kontext_faktor
               from (values ('gpt-6-luna'), ('gpt-6.1-sol'), ('gpt-6-astra')) v(model)
               left join zeus_model_prices_idag p on p.provider = 'openai' and p.model = v.model loop
      if r.aktiv is not true or r.sek_per_mtok_in is null or r.sek_per_mtok_out is null or r.sek_per_mtok_cache_las is null
         or r.sek_per_mtok_cache_skriv is null then
        msg := coalesce(msg || '; ', '') || r.model || ' saknar aktivt pris eller cachepris';
      end if;
      if r.lang_kontext_troskel is distinct from 272000 or r.lang_kontext_faktor is distinct from 2.00 then
        msg := coalesce(msg || '; ', '') || r.model || ' saknar faktorn för långt underlag';
      end if;
    end loop;
    if not exists (select 1 from zeus_model_prices where provider = 'openai' and model = 'gpt-6.1-sol'
                    and (sek_per_mtok_in, sek_per_mtok_out, sek_per_mtok_cache_las, sek_per_mtok_cache_skriv) = (22.00, 110.00, 1.10, 27.50)) then
      msg := coalesce(msg || '; ', '') || 'gpt-6.1-sol har inte 22/110/1,10/27,50 kr';
    end if;
    if not exists (select 1 from zeus_model_prices_idag where provider = 'gemini_aistudio' and model = 'gemini-3.8-flash'
                    and aktiv and sek_per_mtok_in is not null and sek_per_mtok_cache_las is not null) then
      msg := coalesce(msg || '; ', '') || 'gemini-3.8-flash (AI Studio) saknar aktivt pris med cacheträff';
    end if;
    if exists (select 1 from zeus_model_prices where provider = 'openai' and model = 'codex' and tier <> 'abonnemang') then
      msg := coalesce(msg || '; ', '') || 'codex är inte längre abonnemang';
    end if;
    test := 'priserna för gpt-6-luna, gpt-6.1-sol och gpt-6-astra är aktiva med cache och långt underlag; AI Studio med cacheträff';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. Routningen: byggarklasserna har de nya modellerna, ingen av dem först, och DeepSeek och MiMo står kvar sist.
    msg := null;
    for r in select * from (values ('koda-liten', 'gemini_aistudio', 'gemini-3.8-flash'), ('koda-liten', 'openai', 'gpt-6.1-sol'),
                                   ('koda-stor', 'openai', 'gpt-6.1-sol'), ('koda-stor', 'openai', 'gpt-6-astra'),
                                   ('koda-stor', 'gemini_aistudio', 'gemini-3.8-flash')) v(klass, provider, model) loop
      select count(*) into n from zeus_routing x where x.klass = r.klass and x.provider = r.provider and x.model = r.model;
      if n <> 1 then msg := coalesce(msg || '; ', '') || r.provider || '/' || r.model || ' i ' || r.klass || ': ' || n || ' rader'; end if;
      if exists (select 1 from zeus_routing x where x.klass = r.klass and x.provider = r.provider and x.model = r.model
                  and x.ordning = (select min(y.ordning) from zeus_routing y where y.klass = r.klass)) then
        msg := coalesce(msg || '; ', '') || r.provider || '/' || r.model || ' står först i ' || r.klass;
      end if;
    end loop;
    for r in select x.klass, x.provider from zeus_routing x
              where x.provider in ('deepseek', 'xiaomi_mimo')
                and x.ordning < (select max(y.ordning) from zeus_routing y where y.klass = x.klass and y.provider not in ('deepseek', 'xiaomi_mimo')) loop
      msg := coalesce(msg || '; ', '') || r.provider || ' står inte sist i ' || r.klass;
    end loop;
    test := 'routningen: de nya i koda-liten och koda-stor, aldrig först; deepseek och xiaomi_mimo kvar sist';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. las-stor är oförändrad: bara Vertex EU, och spärren nekar de nya leverantörerna.
    msg := null;
    if (select count(*) from zeus_routing where klass = 'las-stor') <> 1
       or exists (select 1 from zeus_routing where klass = 'las-stor' and provider <> 'gemini_vertex_eu') then
      msg := 'las-stor har ändrats';
    end if;
    foreach k in array array['openai', 'gemini_aistudio'] loop
      begin
        insert into zeus_routing (klass, ordning, provider, model)
        values ('las-stor', 51, k, case k when 'openai' then 'gpt-6.1-sol' else 'gemini-3.8-flash' end);
        msg := coalesce(msg || '; ', '') || k || ' godtogs i las-stor';
      exception when others then
        if sqlerrm not like 'zeus_spärr: las-stor går bara till gemini_vertex_eu%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
      end;
    end loop;
    test := 'las-stor är kvar bara i Vertex EU och nekar openai och gemini_aistudio';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 5. Förmågan: api-väg och rätt nivå för trappan.
    select count(*) into n from zeus_modell_formaga f
     where f.vag = 'api' and ((f.provider, f.model, f.niva) in (('openai', 'gpt-6.1-sol', 2), ('openai', 'gpt-6-astra', 3),
                                                                 ('gemini_aistudio', 'gemini-3.8-flash', 2)));
    test := 'förmågan: gpt-6.1-sol nivå 2, gpt-6-astra nivå 3, gemini-3.8-flash (AI Studio) nivå 2, alla api';
    ok := n = 3; detalj := case when ok then 'ok' else n || ' av 3' end; return next;

    -- 6. Anropbarhetskontrollen: utan nyckel i projekt är ingen av dem valbar som byggare.
    msg := null;
    pws := (select id from zeus_workspaces where slug = 'projekt');
    if pws is null then
      msg := 'arbetsytan projekt saknas';
    else
      perform set_config('zeus.secret_fn', '1', true);
      update zeus_secrets set aktiv = false where workspace_id = pws and kind in ('openai', 'gemini_aistudio');
      for r in select * from (values ('koda-liten', 'openai', 'gpt-6.1-sol'), ('koda-stor', 'openai', 'gpt-6-astra'),
                                     ('koda-liten', 'gemini_aistudio', 'gemini-3.8-flash')) v(klass, provider, model) loop
        if zeus_modell_anropbar(r.provider, r.model) or zeus_modell_valbar(r.klass, r.provider, r.model) then
          msg := coalesce(msg || '; ', '') || r.provider || '/' || r.model || ' valbar utan nyckel';
        end if;
      end loop;
    end if;
    test := 'utan nyckel i projekt är openai och gemini_aistudio inte valbara som byggare';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 7. Med en fungerande nyckel i projekt: valbara i båda byggarklasserna och i trappan; abonnemangen fortfarande inte.
    msg := null;
    if pws is null then
      msg := 'arbetsytan projekt saknas';
    else
      perform set_config('zeus.secret_fn', '1', true);
      update zeus_workspaces set status = 'aktiv' where id = pws and status <> 'aktiv';
      update zeus_providers set aktiv = true where id in ('openai', 'gemini_aistudio') and not aktiv;
      foreach k in array array['openai', 'gemini_aistudio'] loop
        update zeus_workspaces set tillatna_leverantorer = tillatna_leverantorer || array[k]
         where id = pws and not (k = any(tillatna_leverantorer));
        insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
        values (gen_random_uuid(), pws, k, 'självtest 244', gen_random_uuid(), 'zzzz', 'fungerar');
      end loop;
      for r in select * from (values ('koda-liten', 'openai', 'gpt-6.1-sol'), ('koda-stor', 'openai', 'gpt-6.1-sol'),
                                     ('koda-stor', 'openai', 'gpt-6-astra'), ('koda-liten', 'gemini_aistudio', 'gemini-3.8-flash'),
                                     ('koda-stor', 'gemini_aistudio', 'gemini-3.8-flash')) v(klass, provider, model) loop
        if not zeus_modell_valbar(r.klass, r.provider, r.model) then
          msg := coalesce(msg || '; ', '') || r.provider || '/' || r.model || ' inte valbar i ' || r.klass;
        end if;
      end loop;
      if zeus_modell_anropbar('openai', 'codex') or zeus_modell_anropbar('gemini_aistudio', 'jules') then
        msg := coalesce(msg || '; ', '') || 'en abonnemangsagent blev anropbar';
      end if;
      -- Trappan (227): med alla andra leverantörer upptagna väljer nivå 2 en av de nya, och nivå 3 gpt-6-astra.
      if to_regprocedure('zeus_byggorder_fri_modell(integer,bigint,bigint,text[],numeric)') is not null then
        select array_agg(p.id) into ovriga from zeus_providers p where p.id not in ('openai', 'gemini_aistudio');
        execute 'select zeus_byggorder_fri_modell($1, $2, $3, $4, null)' into val using 2, 20000::bigint, 4000::bigint, ovriga;
        if val is null or not (val ->> 'provider') in ('openai', 'gemini_aistudio') then
          msg := coalesce(msg || '; ', '') || 'trappan nivå 2 valde ' || coalesce(val::text, 'ingen');
        end if;
        execute 'select zeus_byggorder_fri_modell($1, $2, $3, $4, null)' into val using 3, 20000::bigint, 4000::bigint, ovriga;
        if val is null or val ->> 'model' <> 'gpt-6-astra' then
          msg := coalesce(msg || '; ', '') || 'trappan nivå 3 valde ' || coalesce(val::text, 'ingen');
        end if;
      end if;
    end if;
    test := 'med en aktiv nyckel i projekt är de valbara som byggare i koda-liten och koda-stor och i trappan';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $$;
revoke all on function zeus_selftest_openai_aistudio_244() from public, anon, authenticated, service_role;

-- ================================================================ 6. 190:s självtest (201:s version)

-- zeus_selftest_modellval_anropbar använde openai som leverantören utan anropsväg i växeln. Sedan 244 har växeln kod
-- för OpenAI, så provet byter till deepinfra (ingen kod i växeln). Kopierad från 201:s version i sin helhet; bara
-- leverantören i proven 1, 2 och 4–7 är ändrad (märkt 244).
create or replace function zeus_selftest_modellval_anropbar()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  ws uuid := (select id from zeus_workspaces where slug = 'projekt');
  o uuid;
  pl uuid;
  p uuid;
  ide uuid;
  r jsonb;
  nekad text;
  old_claims text := current_setting('request.jwt.claims', true);
begin
  perform set_config('zeus.modellbudget_prov', '1', true);  -- 201: provet gäller modellval, inte budget
  begin
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel = 'bygge.modell_utforska_procent';
    -- Utgångsläge: inga modellnycklar i projekt.
    perform set_config('zeus.secret_fn', '1', true);
    update zeus_secrets set aktiv = false where workspace_id = ws;
    perform set_config('zeus.secret_fn', '', true);

    -- 1. Utan nyckel, kod eller pris går ingen modell att anropa.
    test := 'utan nyckel i projekt, kod eller aktivt pris är modellen inte anropbar';
    ok := not zeus_modell_anropbar('anthropic', 'claude-sonnet-5-5')
          and not zeus_modell_anropbar('deepinfra', 'moonshotai/Kimi-K3')  -- 244
          and not zeus_modell_anropbar('anthropic', 'claude-code')
          and jsonb_array_length(zeus_modell_forslag('koda-liten') -> 'kandidater') = 0;
    detalj := null; return next;

    -- 2. Med nycklar för anthropic och moonshot blir de anropbara; deepinfra aldrig (ingen kod i växeln). 244: växeln
    --    har kod för OpenAI, så provets leverantör utan anropsväg är deepinfra, och OpenAI får ingen nyckel här.
    perform set_config('zeus.secret_fn', '1', true);
    insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
    values (gen_random_uuid(), ws, 'anthropic', 'selftest 190', gen_random_uuid(), 'xxxx', 'fungerar'),
           (gen_random_uuid(), ws, 'moonshot', 'selftest 190', gen_random_uuid(), 'xxxx', 'okontrollerad'),
           (gen_random_uuid(), ws, 'deepinfra', 'selftest 190', gen_random_uuid(), 'xxxx', 'fungerar');  -- 244
    perform set_config('zeus.secret_fn', '', true);
    test := 'med nyckel blir anthropic och moonshot anropbara, deepinfra (ingen kod) och abonnemang aldrig';
    ok := zeus_modell_anropbar('anthropic', 'claude-sonnet-5-5') and zeus_modell_anropbar('moonshot', 'kimi-k3')
          and not zeus_modell_anropbar('deepinfra', 'moonshotai/Kimi-K3') and not zeus_modell_anropbar('anthropic', 'claude-code')
          and not exists (select 1 from jsonb_array_elements(zeus_modell_forslag('koda-liten') -> 'kandidater') k
                           where not zeus_modell_anropbar(k ->> 'leverantor', k ->> 'modell'));
    detalj := (zeus_modell_forslag('koda-liten') -> 'kandidater')::text; return next;

    -- 3. Granskaren tas från en annan leverantör även när routningen för granska bara har byggarens.
    test := 'granskarkandidater är anropbara och finns från en annan leverantör än anthropic';
    ok := exists (select 1 from jsonb_array_elements(zeus_granskare_kandidater()) k where k ->> 'leverantor' <> 'anthropic')
          and not exists (select 1 from jsonb_array_elements(zeus_granskare_kandidater()) k
                           where not zeus_modell_anropbar(k ->> 'leverantor', k ->> 'modell'));
    detalj := zeus_granskare_kandidater()::text; return next;

    -- Ett godkänt projekt med en godkänd plan; första ordern får ett ogiltigt val (244: deepinfra som granskare i
    -- stället för 189:s openai, som växeln kan anropa sedan 244).
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Modellval självtest 190', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/190')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          100, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update board_projects set created_at = '1990-01-01' where id = p;
    r := zeus_byggplan_foresla(p, jsonb_build_array(jsonb_build_object('nr', 1, 'titel', 'Skelett',
           'mal', 'Minsta sida med CI och förhandsvisning.', 'klart_nar', jsonb_build_array('CI grön'),
           'sokvagar', jsonb_build_array('site/*'), 'uppskattad_sek', 5, 'klass', 'koda-liten')),
           'Selftest 190: skelett först.');
    pl := (r ->> 'plan_id')::uuid;
    r := zeus_byggplan_godkann_intern(pl, (select sha256 from zeus_byggplaner where id = pl));
    o := (r ->> 'forsta_order')::uuid;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set granskare_leverantor = 'deepinfra', granskare_modell = 'moonshotai/Kimi-K3' where id = o;
    perform set_config('zeus.byggorder_fn', '', true);

    -- 4. Urvalet tar inte en order vars granskare inte går att anropa.
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.molnet';
    test := 'molnet väljer aldrig en order med en modell som växeln inte kan anropa';
    ok := zeus_moln_nasta_bygge() is distinct from o; detalj := null; return next;

    -- 5. Omvalet ger ordern en anropbar granskare från en annan leverantör.
    perform zeus_byggorder_omval();
    test := 'omvalet ger ordern en anropbar granskare från en annan leverantör';
    ok := (select granskare_leverantor <> bygg_leverantor and zeus_modell_anropbar(granskare_leverantor, granskare_modell)
                  and zeus_modell_anropbar(bygg_leverantor, bygg_modell) and valmotivering like 'Zeus automatiska val (190):%'
             from zeus_byggorder where id = o);
    detalj := (select bygg_leverantor || '/' || bygg_modell || ' + ' || granskare_leverantor || '/' || granskare_modell
                 from zeus_byggorder where id = o); return next;

    -- 6. Valet nekar en granskare som inte går att anropa.
    nekad := null;
    begin
      perform set_config('zeus.modellval_auto', '1', true);
      perform zeus_byggorder_valj_modell(o, 'koda-liten', 'anthropic', 'claude-sonnet-5-5', 'deepinfra', 'moonshotai/Kimi-K3',
                                         'Selftest 190: ogiltig granskare.');
    exception when others then
      nekad := sqlerrm;
    end;
    perform set_config('zeus.modellval_auto', '', true);
    test := 'valet nekar en granskare som växeln inte kan anropa';
    ok := nekad like '%kan inte anropas av växeln%'; detalj := nekad; return next;

    -- 7. Utan annan leverantörs nyckel väntar ordern med en händelse.
    perform set_config('zeus.secret_fn', '1', true);
    update zeus_secrets set aktiv = false where workspace_id = ws and kind = 'moonshot';
    perform set_config('zeus.secret_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set granskare_leverantor = 'deepinfra', granskare_modell = 'moonshotai/Kimi-K3' where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    perform zeus_byggorder_omval();
    test := 'utan anropbar granskare väntar ordern med en händelse som säger varför';
    ok := (select granskare_leverantor = 'deepinfra' from zeus_byggorder where id = o)
          and exists (select 1 from agent_events where event_type = 'byggorder_modellval_saknas'
                        and data ->> 'order' = o::text and data ->> 'orsak' like '%ingen granskare%');
    detalj := null; return next;

    -- 8. Rättigheter.
    test := 'rättigheter: interna funktioner nås inte av API-rollerna';
    ok := not has_function_privilege('authenticated', 'zeus_modell_anropbar(text,text)', 'execute')
          and not has_function_privilege('service_role', 'zeus_byggorder_omval()', 'execute')
          and not has_function_privilege('anon', 'zeus_granskare_kandidater()', 'execute');
    detalj := null; return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.modellval_auto', '', true);
    perform set_config('zeus.secret_fn', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $$;
revoke all on function zeus_selftest_modellval_anropbar() from public, anon, authenticated, service_role;
