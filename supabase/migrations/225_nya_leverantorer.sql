-- 225: DeepSeek och Xiaomi MiMo som leverantörer i växeln, Qodo som nyckeltyp (testarbetare, pilot).
-- Regelverket: docs/specs/MODELLROLLER.md (när, hur och varför varje leverantör används).
--
-- Tobias 2026-11-05: "Jag vill lägga in api nycklar för dessa. Tillse att zeus och du förstår syftena med dem
-- och uppdaterar protokollen ... men också att jag kan klistra in nycklarna i zeus." Samma dag: "det är numera
-- att köra utanför EU" (även kod). Klassen las-stor (223) är oförändrad: bara Vertex AI i EU. Ägaren kan senare
-- öppna den frågan; den här migrationen rör den inte.
--
-- 1. zeus_providers: deepseek och xiaomi_mimo (OpenAI-format, API-nyckel, inga personuppgifter). Kontrollerna av
--    leverantörs-id och nyckeltyp får dem, och nyckeltypen qodo (ett verktyg, går aldrig genom växeln).
-- 2. Tillåtna i arbetsytorna zeus och projekt (inte mingle, refraim eller aurefold), så att ägaren kan klistra
--    in nyckeln i Kommandobryggan. Utan en nyckel hoppar växeln över leverantören och modellvalet räknar den
--    inte som anropbar (190): den är av tills en nyckel finns.
-- 3. Inställningarna leverantor.deepseek.bas_url och leverantor.xiaomi_mimo.bas_url: bara leverantörens egna
--    adresser godtas (växelns kod prövar samma mönster).
-- 4. Priser (kontrollerade 2026-11-05 på leverantörernas egna prissidor), × 11 kr/USD (antagen kurs, hellre för
--    hög än för låg, samma som övriga):
--      deepseek-flash (DeepSeek-V4.1-Flash, api-docs.deepseek.com/quick_start/pricing): toppris (peak, vardagar
--        01–04 och 06–10 UTC) 0,30 USD in, 1,20 USD ut, cacheträff 0,006 USD per miljon tokens. Lågpriset är
--        hälften; Zeus räknar alltid med topppriset (övre gräns). deepseek-flash är leverantörens alias, inte ett
--        daterat id: när DeepSeek byter modell bakom aliaset måste priset kontrolleras igen.
--      mimo-v2.6-pro (mimo.mi.com/static/docs/price/pay-as-you-go.md, Overseas, realtid): 0,435 USD in,
--        0,87 USD ut, cacheträff 0,0036 USD. Cacheskrivning är tillfälligt gratis och räknas inte.
-- 5. Routningen: sist i sina klasser, efter alla nuvarande val. Billigast godkända först (0.9) gäller: en ny
--    modell utan klarade provuppgifter flyttas fram av ägaren (Sätt först) eller av rekommendationen, aldrig av
--    den här migrationen. Inget befintligt val ändras.
--      deepseek-flash: klassa, sammanfatta, skriva, koda-liten (stora volymer, asynkront, där kostnaden avgör).
--      mimo-v2.6-pro: koda-stor och granska (komplexa uppgifter; en annan leverantör än byggaren som granskare).
--    Ingen av dem i las-stor (223:s spärr nekar det) eller i bild/media (växeln översätter inte bilder i
--    OpenAI-formatet än; MiMos bild-, ljud- och videoförmåga används inte genom växeln).
-- 6. zeus_vaxel_implementerade(): samma lista som IMPLEMENTERADE i supabase/functions/vaxel/contract.ts, med
--    191:s fasta search_path; 191:s självtest (zeus_selftest_search_path_konstanter) får den nya listan.
-- 7. zeus_selftest_nya_leverantorer_225(): körs av postgres, rullas tillbaka (7 prov, varav ett positivt med nyckel).
--
-- Nyckelkontrollen (supabase/functions/nyckelkontroll) prövar deepseek och xiaomi_mimo mot modellistan
-- (200 = fungerar). Qodo har ingen kostnadsfri kontroll: statusen blir okänd tills Qodo-piloten har körts.
-- Växeln och nyckelkontrollen måste driftsättas om efter migrationen. Inga data raderas.

-- ================================================================ 1. leverantörerna och nyckeltyperna

alter table zeus_providers drop constraint if exists zeus_providers_id_check;
alter table zeus_providers add constraint zeus_providers_id_check
  check (id in ('anthropic', 'openai', 'gemini_aistudio', 'gemini_vertex_eu', 'moonshot', 'deepinfra',
                'nebius', 'mistral', 'jev', 'deepseek', 'xiaomi_mimo'));

insert into zeus_providers (id, namn, api, region, nyckelformat, personuppgifter_ok, anteckning) values
  ('deepseek', 'DeepSeek (V4.1 Flash)', 'openai_chat', 'cn', 'api_nyckel', false,
   'OpenAI-format på https://api.deepseek.com (leverantor.deepseek.bas_url). Roll (225, docs/specs/MODELLROLLER.md): billig arbetare för stora volymer och asynkrona jobb där kostnaden avgör: klassa, sammanfatta, skriva, koda-liten. Data behandlas i Kina; utanför EU är tillåtet (Tobias 2026-11-05) men aldrig personuppgifter, kunddata eller nycklar, och aldrig las-stor.'),
  ('xiaomi_mimo', 'Xiaomi MiMo (V2.6-Pro)', 'openai_chat', 'okand', 'api_nyckel', false,
   'OpenAI-format på https://api.xiaomimimo.com/v1 (leverantor.xiaomi_mimo.bas_url). Roll (225, docs/specs/MODELLROLLER.md): komplexa uppgifter med stor kontext (1M tokens): koda-stor och granska av en annan leverantörs bygge. Bild, ljud och video används inte genom växeln än. Var data behandlas är inte kontrollerat; utanför EU är tillåtet (Tobias 2026-11-05) men aldrig personuppgifter, kunddata eller nycklar, och aldrig las-stor.')
on conflict (id) do nothing;

alter table zeus_secrets drop constraint if exists zeus_secrets_kind_check;
alter table zeus_secrets add constraint zeus_secrets_kind_check
  check (kind in ('anthropic', 'openai', 'gemini_aistudio', 'gemini_vertex_eu', 'moonshot', 'deepinfra', 'nebius', 'mistral', 'jev',
                  'deepseek', 'xiaomi_mimo',
                  'composio', 'stripe', 'github', 'supabase', 'instantly', 'vercel', 'glasser', 'qodo', 'annan'));

-- ================================================================ 2. arbetsytorna

update zeus_workspaces set tillatna_leverantorer = tillatna_leverantorer || array['deepseek']
 where slug in ('zeus', 'projekt') and not ('deepseek' = any(tillatna_leverantorer));
update zeus_workspaces set tillatna_leverantorer = tillatna_leverantorer || array['xiaomi_mimo']
 where slug in ('zeus', 'projekt') and not ('xiaomi_mimo' = any(tillatna_leverantorer));

-- ================================================================ 3. adresserna

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('leverantor.deepseek.bas_url', '"https://api.deepseek.com"', '"https://api.deepseek.com"', 'text', null, null,
   '^https://api\.deepseek\.com(/v1)?$', null,
   'Adressen växeln anropar DeepSeek på (OpenAI-format). Bara DeepSeeks egna adresser godtas; nyckelkontrollen använder alltid https://api.deepseek.com/models.'),
  ('leverantor.xiaomi_mimo.bas_url', '"https://api.xiaomimimo.com/v1"', '"https://api.xiaomimimo.com/v1"', 'text', null, null,
   '^https://api\.xiaomimimo\.com/v1$', null,
   'Adressen växeln anropar Xiaomi MiMo på (OpenAI-format, betalning per token). Token Plan-adresserna har egna nycklar och godtas inte; nyckelkontrollen använder alltid https://api.xiaomimimo.com/v1/models.')
on conflict (nyckel) do nothing;

-- ================================================================ 4. priserna

insert into zeus_model_prices (provider, model, tier, sek_per_mtok_in, sek_per_mtok_out, sek_per_mtok_cache_las, aktiv, kalla, kontrollerad_den) values
  ('deepseek', 'deepseek-flash', 'billig', 3.30, 13.20, 0.07, true,
   'DeepSeek toppris 0,30/1,20 USD, cacheträff 0,006 USD × 11 kr/USD (api-docs.deepseek.com/quick_start/pricing, 2026-11-05). Lågpriset (hälften) räknas inte.', '2026-11-05'),
  ('xiaomi_mimo', 'mimo-v2.6-pro', 'mellan', 4.79, 9.57, 0.04, true,
   'Xiaomi MiMo Overseas 0,435/0,87 USD, cacheträff 0,0036 USD × 11 kr/USD (mimo.mi.com/static/docs/price/pay-as-you-go.md, 2026-11-05)', '2026-11-05')
on conflict (provider, model) do nothing;

-- ================================================================ 5. routningen

insert into zeus_routing (klass, ordning, provider, model, verktyg)
select k, (select coalesce(max(r.ordning), 0) + 1 from zeus_routing r where r.klass = k), 'deepseek', 'deepseek-flash', '{}'
from unnest(array['klassa', 'sammanfatta', 'skriva', 'koda-liten']) k
where not exists (select 1 from zeus_routing r where r.klass = k and r.provider = 'deepseek' and r.model = 'deepseek-flash');

insert into zeus_routing (klass, ordning, provider, model, verktyg)
select k, (select coalesce(max(r.ordning), 0) + 1 from zeus_routing r where r.klass = k), 'xiaomi_mimo', 'mimo-v2.6-pro', '{}'
from unnest(array['koda-stor', 'granska']) k
where not exists (select 1 from zeus_routing r where r.klass = k and r.provider = 'xiaomi_mimo' and r.model = 'mimo-v2.6-pro');

-- ================================================================ 6. växelns kod

-- Samma lista som IMPLEMENTERADE i supabase/functions/vaxel/contract.ts (kontraktstestet jämför dem).
-- Fast tomt search_path som i 191 (create or replace tar bort den annars).
create or replace function zeus_vaxel_implementerade()
returns text[] language sql immutable set search_path = '' as $$
  select array['anthropic', 'gemini_vertex_eu', 'moonshot', 'mistral', 'deepseek', 'xiaomi_mimo']
$$;
revoke all on function zeus_vaxel_implementerade() from public, anon, authenticated;

-- 191:s självtest jämförde listan med de fyra tidigare leverantörerna. Samma prov, med den nya listan.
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
  ok := zeus_vaxel_implementerade() = array['anthropic', 'gemini_vertex_eu', 'moonshot', 'mistral', 'deepseek', 'xiaomi_mimo']
        and zeus_moln_timeout_min() = 30
        and zeus_moln_omforsokbar('start_uteblev') and zeus_moln_omforsokbar('stoppad_fore_start:order_stoppad')
        and not zeus_moln_omforsokbar('runtime_fel') and not zeus_moln_omforsokbar(null);
  detalj := null;
  return next;
end $$;
revoke all on function zeus_selftest_search_path_konstanter() from public, anon, authenticated, service_role;

-- ================================================================ 7. självtestet

-- Kör: select * from zeus_selftest_nya_leverantorer_225();  Allt rullas tillbaka.
create or replace function zeus_selftest_nya_leverantorer_225()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  msg text;
  n int;
  r record;
  ws uuid;
  pws uuid;
  k text;
begin
  begin
    -- 1. Leverantörerna finns, i OpenAI-format, utan personuppgifter.
    select count(*) into n from zeus_providers
     where id in ('deepseek', 'xiaomi_mimo') and api = 'openai_chat' and nyckelformat = 'api_nyckel'
       and not personuppgifter_ok and aktiv and anteckning like '%MODELLROLLER.md%';
    test := 'deepseek och xiaomi_mimo finns: OpenAI-format, API-nyckel, inga personuppgifter, roll i anteckningen';
    ok := n = 2; detalj := case when ok then 'ok' else n || ' av 2' end; return next;

    -- 2. Routningen: bara de avsedda klasserna, sist, med aktivt pris och cachepris.
    msg := null;
    for r in select x.klass, x.provider, x.ordning,
                    (select min(y.ordning) from zeus_routing y where y.klass = x.klass) as forst,
                    (select max(y.ordning) from zeus_routing y where y.klass = x.klass) as sist,
                    p.aktiv as paktiv, p.sek_per_mtok_cache_las as cache
               from zeus_routing x left join zeus_model_prices p using (provider, model)
              where x.provider in ('deepseek', 'xiaomi_mimo') loop
      if r.ordning = r.forst then msg := coalesce(msg || '; ', '') || r.provider || ' är först i ' || r.klass; end if;
      if r.ordning <> r.sist then msg := coalesce(msg || '; ', '') || r.provider || ' är inte sist i ' || r.klass; end if;
      if r.paktiv is not true or r.cache is null then msg := coalesce(msg || '; ', '') || r.provider || ' saknar aktivt pris i ' || r.klass; end if;
      if not ((r.provider = 'deepseek' and r.klass in ('klassa', 'sammanfatta', 'skriva', 'koda-liten'))
              or (r.provider = 'xiaomi_mimo' and r.klass in ('koda-stor', 'granska'))) then
        msg := coalesce(msg || '; ', '') || r.provider || ' i en klass utanför rollen: ' || r.klass;
      end if;
    end loop;
    select count(*) into n from zeus_routing where provider in ('deepseek', 'xiaomi_mimo');
    if n <> 6 then msg := coalesce(msg || '; ', '') || n || ' av 6 routningsrader'; end if;
    test := 'routningen: deepseek i klassa/sammanfatta/skriva/koda-liten, mimo i koda-stor/granska, sist och med pris';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. las-stor är oförändrad: en rad, Vertex EU, och spärren nekar de nya leverantörerna.
    msg := null;
    select count(*) into n from zeus_routing where klass = 'las-stor';
    if n <> 1 or exists (select 1 from zeus_routing where klass = 'las-stor' and provider <> 'gemini_vertex_eu') then
      msg := 'las-stor har ändrats';
    end if;
    foreach k in array array['deepseek', 'xiaomi_mimo'] loop
      begin
        insert into zeus_routing (klass, ordning, provider, model)
        values ('las-stor', 50, k, case k when 'deepseek' then 'deepseek-flash' else 'mimo-v2.6-pro' end);
        msg := coalesce(msg || '; ', '') || k || ' godtogs i las-stor';
      exception when others then
        if sqlerrm not like 'zeus_spärr: las-stor går bara till gemini_vertex_eu%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
      end;
    end loop;
    test := 'las-stor är kvar bara i Vertex EU och nekar deepseek och xiaomi_mimo';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. Adresserna: standardvärdet och bara leverantörens egna adresser.
    msg := null;
    if (select standard #>> '{}' from zeus_installningar where nyckel = 'leverantor.deepseek.bas_url') is distinct from 'https://api.deepseek.com'
       or (select standard #>> '{}' from zeus_installningar where nyckel = 'leverantor.xiaomi_mimo.bas_url') is distinct from 'https://api.xiaomimimo.com/v1' then
      msg := 'standardadressen saknas eller är fel';
    end if;
    update zeus_installningar set varde = '"https://api.deepseek.com/v1"' where nyckel = 'leverantor.deepseek.bas_url';
    for r in select * from (values ('leverantor.deepseek.bas_url', 'https://evil.example/v1'),
                                   ('leverantor.deepseek.bas_url', 'https://api.deepseek.com.evil.example'),
                                   ('leverantor.xiaomi_mimo.bas_url', 'https://token-plan-cn.xiaomimimo.com/v1'),
                                   ('leverantor.xiaomi_mimo.bas_url', 'http://api.xiaomimimo.com/v1')) v(nyckel, adress) loop
      begin
        update zeus_installningar set varde = to_jsonb(r.adress) where nyckel = r.nyckel;
        msg := coalesce(msg || '; ', '') || r.adress || ' godtogs';
      exception when others then
        if sqlerrm not like '%otillåtet värde%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
      end;
    end loop;
    test := 'adresserna: leverantörens egna från start, andra värdar nekas';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 5. Nycklarna kan sparas: deepseek och xiaomi_mimo i zeus, qodo som verktygsnyckel. Inte i mingle.
    msg := null;
    ws := (select id from zeus_workspaces where slug = 'zeus');
    pws := (select id from zeus_workspaces where slug = 'projekt');
    if ws is null then msg := 'arbetsytan zeus saknas'; end if;
    if exists (select 1 from zeus_workspaces w where w.slug in ('zeus', 'projekt')
               and not (w.tillatna_leverantorer @> array['deepseek', 'xiaomi_mimo'])) then
      msg := coalesce(msg || '; ', '') || 'inte tillåtna i zeus och projekt';
    end if;
    if exists (select 1 from zeus_workspaces w where w.slug not in ('zeus', 'projekt')
               and w.tillatna_leverantorer && array['deepseek', 'xiaomi_mimo']) then
      msg := coalesce(msg || '; ', '') || 'tillåtna i en annan arbetsyta än zeus och projekt';
    end if;
    perform set_config('zeus.secret_fn', '1', true);
    foreach k in array array['deepseek', 'xiaomi_mimo', 'qodo'] loop
      begin
        insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4)
        values (gen_random_uuid(), ws, k, 'självtest 225', gen_random_uuid(), 'xxxx');
      exception when others then msg := coalesce(msg || '; ', '') || k || ': ' || sqlerrm;
      end;
    end loop;
    test := 'nycklar för deepseek, xiaomi_mimo och qodo kan sparas; leverantörerna bara i zeus och projekt';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 6. Växelns kod och modellvalet: implementerade, men inte anropbara utan nyckel i projekt.
    msg := null;
    if not (zeus_vaxel_implementerade() @> array['deepseek', 'xiaomi_mimo']) then msg := 'saknas i zeus_vaxel_implementerade'; end if;
    if pws is not null then
      perform set_config('zeus.secret_fn', '1', true);
      update zeus_secrets set aktiv = false where workspace_id = pws and kind in ('deepseek', 'xiaomi_mimo');
      if zeus_modell_anropbar('deepseek', 'deepseek-flash') or zeus_modell_anropbar('xiaomi_mimo', 'mimo-v2.6-pro') then
        msg := coalesce(msg || '; ', '') || 'anropbar utan nyckel';
      end if;
    end if;
    if exists (select 1 from zeus_vaxel_implementerade() x where 'qodo' = any(x)) then
      msg := coalesce(msg || '; ', '') || 'qodo går genom växeln';
    end if;
    test := 'växeln kan anropa dem, men inte utan nyckel; qodo går aldrig genom växeln';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 7. Positivt prov (granskningen P3-1): med en aktiv, fungerande nyckel i projekt blir båda anropbara.
    msg := null;
    if pws is null then
      msg := 'arbetsytan projekt saknas';
    else
      perform set_config('zeus.secret_fn', '1', true);
      update zeus_workspaces set status = 'aktiv' where id = pws and status <> 'aktiv';
      foreach k in array array['deepseek', 'xiaomi_mimo'] loop
        insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
        values (gen_random_uuid(), pws, k, 'självtest 225 positivt', gen_random_uuid(), 'yyyy', 'fungerar');
      end loop;
      if not zeus_modell_anropbar('deepseek', 'deepseek-flash') then msg := 'deepseek-flash är inte anropbar med nyckel'; end if;
      if not zeus_modell_anropbar('xiaomi_mimo', 'mimo-v2.6-pro') then
        msg := coalesce(msg || '; ', '') || 'mimo-v2.6-pro är inte anropbar med nyckel';
      end if;
    end if;
    test := 'med en aktiv nyckel i projekt är båda modellerna anropbara';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $$;
revoke all on function zeus_selftest_nya_leverantorer_225() from public, anon, authenticated, service_role;
