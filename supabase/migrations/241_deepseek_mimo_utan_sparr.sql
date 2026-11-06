-- 241: DeepSeek och Xiaomi MiMo utan kunddataspärr. Regelverket: docs/specs/MODELLROLLER.md.
--
-- Tobias i chatten 2026-11-06:
--   "jag säger att deepseek och xiao är okey att hantera det hela ändå, så inga begränsningar"
-- Beslutet ersätter beslutet 2026-11-05 att DeepSeek och Xiaomi MiMo aldrig får kunddata (228).
-- DeepSeek (deepseek) och Xiaomi MiMo (xiaomi_mimo) får arbeta i alla arbetsytor och alla projekt (även
-- Polymorphic, Mingle och Aurefold), med kunddata och personuppgifter, precis som övriga leverantörer.
--
-- Det som INTE ändras:
--   a. Klassen las-stor (223): bara Vertex AI i EU. zeus_las_stor_guard är orörd.
--   b. Inga nycklar eller hemligheter skickas till någon leverantör (allmän regel; växelns containsSecret).
--   c. Ingen routningsordning flyttas fram: de två står kvar sist i sina klasser (225). Ingen rad i zeus_routing ändras.
--
-- Vad 241 gör:
--   1. zeus_providers: personuppgifter_ok = true för deepseek och xiaomi_mimo (228 behöll false för den växel som
--      var i drift). I anteckningen byts bara 228:s exakta mening "Aldrig kunddata eller nycklar och aldrig
--      las-stor." mot beslutet och kravet som står kvar ("Aldrig nycklar och aldrig las-stor."). En redigerad
--      anteckning lämnas oförändrad och får bara beslutsraden sist (som 228).
--   2. zeus_workspaces: 228:s check zeus_workspaces_kunddata_check tas bort, och de två läggs till i varje arbetsyta
--      som har en leverantörslista (zeus, projekt, refraim, mingle, aurefold), sist, som 225 lade dem i zeus och
--      projekt. En arbetsyta med tom lista (standardvärdet, ingen leverantör tillåten) får ingen av dem.
--   2b. Tobias 2026-11-06: "alla modeller kan hantera polymorphic". Arbetsytan projekt (byggordrarna, även
--      Polymorphic) får varje leverantör i zeus_providers som har en implementering i växeln
--      (zeus_vaxel_implementerade: anthropic, gemini_vertex_eu, moonshot, mistral, deepseek, xiaomi_mimo) eller som
--      redan är tillåten i en annan arbetsyta (openai, gemini_aistudio, deepinfra, nebius ...), även Mistral. Samma
--      idempotenta mönster som 225: läggs sist, bara där den saknas. Klassen las-stor (223) ändras inte.
--   3. Modellvalet, dispatch och ägarens val behandlar dem som övriga leverantörer: 228:s cellvarianter
--      zeus_modell_anropbar_cell och zeus_modell_valbar_cell (som zeus_byggorder_valj_modell och 226:s
--      zeus_byggorder_byggare anropar i installerad version) blir exakt zeus_modell_anropbar och zeus_modell_valbar.
--      Ingen cellbegränsning och inget cellundantag: nyckeln ska finnas i projektets arbetsyta, som för alla andra.
--      Funktionerna står kvar med samma signatur, så att ingen installerad funktion behöver skrivas om.
--      zeus_order_cellundantag och zeus_vaxel_egen_cell står kvar men används inte av leverantörsvalet.
--   4. agent_tasks.datakategori står kvar (arbetarens hämtning lämnar inte ut Zeus egen cell, som byggs av
--      zeus-sjalvbygge.yml; claim_next_task_ws och claim_specific_task_ws), men styr inte leverantörsvalet: växeln
--      läser den inte längre (samma PR tar bort KUNDDATA_VILLKOR och cellundantaget ur växeln).
--   5. Självtesten: 225:s och 228:s (kopierade i sin helhet med ändringarna märkta 241) följer beslutet, och
--      zeus_selftest_utan_sparr_241 prövar beslutet: flaggan och anteckningen, alla arbetsytor, routningen oförändrad,
--      las-stor oförändrad, en kunduppdrag i projekt som får DeepSeek och MiMo när nyckel finns (modellvalet, ägarens
--      val och den effektiva byggaren) och inte utan nyckel. Allt rullas tillbaka.
--
-- Inga data raderas; inga drop av tabeller eller kolumner. Kör efter 228 (spärr överst).
--
-- DRIFTORDNING: 228, sedan 241, sedan växeln (supabase/functions/vaxel) från samma PR. Den växel som 228 kräver
-- (KUNDDATA_VILLKOR) nekar fortfarande de två för kunddata tills den nya är driftsatt; det är strängare, inte
-- farligare. Den växel som är i drift i dag (före 228) läser personuppgifter_ok och släpper efter 241 igenom de två
-- där arbetsytan tillåter dem, vilket nu är beslutet.

-- Spärr: 241 ändrar 228:s objekt. Saknas 228 avbryts migrationen här, innan något ändras.
do $$
begin
  if to_regprocedure('zeus_modell_anropbar_cell(uuid,text,text)') is null
     or to_regprocedure('zeus_modell_valbar_cell(uuid,text,text,text)') is null
     or to_regprocedure('zeus_selftest_personuppgifter_228()') is null
     or to_regprocedure('zeus_selftest_nya_leverantorer_225()') is null
     or not exists (select 1 from information_schema.columns
                     where table_schema = 'public' and table_name = 'agent_tasks' and column_name = 'datakategori') then
    raise exception '241 kräver 228 (zeus_modell_anropbar_cell, zeus_modell_valbar_cell, agent_tasks.datakategori eller 228:s självtest saknas): kör 228 först';
  end if;
  if not exists (select 1 from zeus_providers where id = 'deepseek') or not exists (select 1 from zeus_providers where id = 'xiaomi_mimo') then
    raise exception '241 kräver 225 (leverantörerna deepseek och xiaomi_mimo saknas): kör 225 och 228 först';
  end if;
end $$;

-- ================================================================ 1. leverantörerna

update zeus_providers set personuppgifter_ok = true where id in ('deepseek', 'xiaomi_mimo') and not personuppgifter_ok;

-- Den nya anteckningen för deepseek och xiaomi_mimo: bara 228:s exakta mening om kunddata byts. Allt annat (även en
-- ägaredit) står kvar; saknas beslutet läggs det till sist, och saknas kravet att aldrig skicka nycklar läggs det
-- till (aldrig två gånger). Övriga leverantörer lämnas orörda. Egen funktion så att självtestet kan pröva
-- redigerade anteckningar.
create or replace function zeus_kunddata_anteckning_241(p_id text, p_anteckning text)
returns text language plpgsql immutable set search_path = '' as $$
declare
  beslut constant text := 'Kunddata och personuppgifter är tillåtna enligt Tobias beslut 2026-11-06 (241).';
  krav constant text := 'Aldrig nycklar och aldrig las-stor.';
  a text := coalesce(p_anteckning, '');
begin
  if p_id is null or p_id not in ('deepseek', 'xiaomi_mimo') then
    return p_anteckning;
  end if;
  a := replace(a, 'Aldrig kunddata eller nycklar och aldrig las-stor.', beslut || ' ' || krav);
  if position(beslut in a) = 0 then
    a := coalesce(nullif(btrim(a), '') || ' ', '') || beslut;
  end if;
  if position('aldrig nycklar' in lower(a)) = 0 then
    a := coalesce(nullif(btrim(a), '') || ' ', '') || krav;
  end if;
  return a;
end $$;
revoke all on function zeus_kunddata_anteckning_241(text, text) from public, anon, authenticated, service_role;

update zeus_providers set anteckning = zeus_kunddata_anteckning_241(id, anteckning)
 where id in ('deepseek', 'xiaomi_mimo') and anteckning is distinct from zeus_kunddata_anteckning_241(id, anteckning);

-- 228:s rader i zeus_modell_formaga (nivå 1 och 2) står kvar; bara anteckningen följer beslutet.
update zeus_modell_formaga set anteckning = '241: som övriga leverantörer (Tobias 2026-11-06, inga begränsningar)'
 where (provider, model) in (('deepseek', 'deepseek-flash'), ('xiaomi_mimo', 'mimo-v2.6-pro'))
   and anteckning = '228: bara Zeus egen cell (kunddata spärrat)';

-- ================================================================ 2. arbetsytorna

-- 228:s check (de två bara i arbetsytan zeus) tas bort.
alter table zeus_workspaces drop constraint if exists zeus_workspaces_kunddata_check;

-- Som 225 lade dem i zeus och projekt: sist i listan, bara där de saknas, i varje arbetsyta som har en lista.
update zeus_workspaces set tillatna_leverantorer = tillatna_leverantorer || array['deepseek']
 where cardinality(tillatna_leverantorer) > 0 and not ('deepseek' = any(tillatna_leverantorer));
update zeus_workspaces set tillatna_leverantorer = tillatna_leverantorer || array['xiaomi_mimo']
 where cardinality(tillatna_leverantorer) > 0 and not ('xiaomi_mimo' = any(tillatna_leverantorer));

-- Tobias 2026-11-06: "alla modeller kan hantera polymorphic". Arbetsytan projekt får varje leverantör som växeln kan
-- anropa eller som redan är tillåten i en annan arbetsyta (även Mistral), sist och bara där den saknas, i
-- zeus_providers ordning efter id. Listan räknas ur databasen, inte ur en lista i migrationen.
update zeus_workspaces w
   set tillatna_leverantorer = w.tillatna_leverantorer || array(
         select p.id from zeus_providers p
          where (p.id = any(zeus_vaxel_implementerade())
                 or exists (select 1 from zeus_workspaces o where o.slug <> 'projekt' and p.id = any(o.tillatna_leverantorer)))
            and not (p.id = any(w.tillatna_leverantorer))
          order by p.id)
 where w.slug = 'projekt'
   and exists (select 1 from zeus_providers p
                where (p.id = any(zeus_vaxel_implementerade())
                       or exists (select 1 from zeus_workspaces o where o.slug <> 'projekt' and p.id = any(o.tillatna_leverantorer)))
                  and not (p.id = any(w.tillatna_leverantorer)));

-- ================================================================ 3. modellvalet, dispatch och ägarens val

-- 228:s cellvarianter blir de vanliga proven. zeus_byggorder_valj_modell och zeus_byggorder_byggare (226, med 228:s
-- byte) anropar dem; med samma signatur behöver ingen av dem skrivas om, och ordern (p_order) påverkar inte svaret.
create or replace function zeus_modell_anropbar_cell(p_order uuid, p_provider text, p_model text)
returns boolean language sql stable security definer set search_path = public as $$
  select zeus_modell_anropbar(p_provider, p_model)  -- 241: ingen cellbegränsning (Tobias 2026-11-06)
$$;
revoke all on function zeus_modell_anropbar_cell(uuid, text, text) from public, anon, authenticated;

create or replace function zeus_modell_valbar_cell(p_order uuid, p_klass text, p_provider text, p_model text)
returns boolean language sql stable security definer set search_path = public as $$
  select zeus_modell_valbar(p_klass, p_provider, p_model)  -- 241: ingen cellbegränsning (Tobias 2026-11-06)
$$;
revoke all on function zeus_modell_valbar_cell(uuid, text, text, text) from public, anon, authenticated;

-- ================================================================ 4. 225:s självtest

-- Kopierad från 228:s version i sin helhet; prov 1 (personuppgifter_ok true), 5 (alla arbetsytor med
-- leverantörslista) och 7 (anropbara med nyckel i projekt) ändras efter 241.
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
    -- 1. Leverantörerna finns, i OpenAI-format, med personuppgifter_ok = true (241, Tobias 2026-11-06: inga begränsningar).
    select count(*) into n from zeus_providers
     where id in ('deepseek', 'xiaomi_mimo') and api = 'openai_chat' and nyckelformat = 'api_nyckel'
       and personuppgifter_ok and aktiv and anteckning like '%MODELLROLLER.md%';
    test := 'deepseek och xiaomi_mimo finns: OpenAI-format, API-nyckel, personuppgifter_ok true (241), roll i anteckningen';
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

    -- 5. Nycklarna kan sparas: deepseek och xiaomi_mimo i zeus, qodo som verktygsnyckel. 241: de två är tillåtna i
    --    varje arbetsyta som har en leverantörslista (zeus, projekt, refraim, mingle, aurefold).
    msg := null;
    ws := (select id from zeus_workspaces where slug = 'zeus');
    pws := (select id from zeus_workspaces where slug = 'projekt');
    if ws is null then msg := 'arbetsytan zeus saknas'; end if;
    if exists (select 1 from zeus_workspaces w where cardinality(w.tillatna_leverantorer) > 0
               and not (w.tillatna_leverantorer @> array['deepseek', 'xiaomi_mimo'])) then
      msg := coalesce(msg || '; ', '') || 'inte tillåtna i: ' || (select string_agg(w.slug, ', ' order by w.slug) from zeus_workspaces w
                                                                  where cardinality(w.tillatna_leverantorer) > 0
                                                                    and not (w.tillatna_leverantorer @> array['deepseek', 'xiaomi_mimo']));
    end if;
    perform set_config('zeus.secret_fn', '1', true);
    foreach k in array array['deepseek', 'xiaomi_mimo', 'qodo'] loop
      begin
        insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4)
        values (gen_random_uuid(), ws, k, 'självtest 225', gen_random_uuid(), 'xxxx');
      exception when others then msg := coalesce(msg || '; ', '') || k || ': ' || sqlerrm;
      end;
    end loop;
    test := 'nycklar för deepseek, xiaomi_mimo och qodo kan sparas; leverantörerna tillåtna i alla arbetsytor med leverantörslista (241)';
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

    -- 7. 241 (Tobias 2026-11-06): med en aktiv, fungerande nyckel i projekt är de anropbara för byggordrar, som alla andra.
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
      if not zeus_modell_anropbar('deepseek', 'deepseek-flash') then msg := 'deepseek-flash är inte anropbar för byggordrar'; end if;
      if not zeus_modell_anropbar('xiaomi_mimo', 'mimo-v2.6-pro') then
        msg := coalesce(msg || '; ', '') || 'mimo-v2.6-pro är inte anropbar för byggordrar';
      end if;
    end if;
    test := 'med en aktiv nyckel i projekt är båda anropbara för byggordrar, som övriga leverantörer (241)';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $$;
revoke all on function zeus_selftest_nya_leverantorer_225() from public, anon, authenticated, service_role;

-- ================================================================ 5. 228:s självtest

-- Kopierad från 228 i sin helhet; prov 1, 3, 4, 6 och 8 ändras efter 241 (märkta 241).
create or replace function zeus_selftest_personuppgifter_228()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; ide uuid; p uuid; o uuid; pws uuid; msg text; k text; v record; x uuid; y uuid; egen uuid; poly uuid; v_order uuid;
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5));
begin
  begin
    -- 1. Ingen leverantör har kvar personuppgifter_ok = false (241: inte heller DeepSeek och MiMo), och varje anteckning
    --    har beslutsraden. Bara det: en anteckning är information som ägaren får redigera, och en redigering ska inte ge rött.
    msg := null;
    ok := not exists (select 1 from zeus_providers where not personuppgifter_ok);
    if not ok then
      msg := 'personuppgifter_ok är false för: ' || (select string_agg(id, ', ' order by id) from zeus_providers
                                                      where not personuppgifter_ok);
    end if;
    for v in select id, anteckning from zeus_providers order by id loop
      if coalesce(v.anteckning, '') not like '%Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).%' then
        msg := coalesce(msg || '; ', '') || v.id || ': anteckningen saknar beslutsraden';
      end if;
    end loop;
    if (select column_default from information_schema.columns where table_schema = 'public' and table_name = 'zeus_providers'
         and column_name = 'personuppgifter_ok') is distinct from 'true' then
      msg := coalesce(msg || '; ', '') || 'standardvärdet för personuppgifter_ok är inte true';
    end if;
    test := 'alla leverantörer: personuppgifter_ok = true (228, och 241 för deepseek och xiaomi_mimo); beslutsraden i varje anteckning (Tobias 2026-11-05)';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;


    -- 2. las-stor är oförändrad: en rad, Vertex EU, och spärren nekar de två.
    msg := null;
    if (select count(*) from zeus_routing where klass = 'las-stor') <> 1
       or exists (select 1 from zeus_routing where klass = 'las-stor' and provider <> 'gemini_vertex_eu') then
      msg := 'las-stor har ändrats';
    end if;
    foreach k in array array['deepseek', 'xiaomi_mimo'] loop
      begin
        insert into zeus_routing (klass, ordning, provider, model)
        values ('las-stor', 51, k, case k when 'deepseek' then 'deepseek-flash' else 'mimo-v2.6-pro' end);
        msg := coalesce(msg || '; ', '') || k || ' godtogs i las-stor';
      exception when others then
        if sqlerrm not like 'zeus_spärr: las-stor går bara till gemini_vertex_eu%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
      end;
    end loop;
    test := 'las-stor är kvar bara i Vertex EU och nekar deepseek och xiaomi_mimo (223 oförändrad)';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. En testorder med aktiva nycklar, även för deepseek och xiaomi_mimo i projekt: valet är anropbart, byggaren och
    --    granskaren är olika leverantörer och ordern väntar inte på ett modellval. 241: de två får väljas som övriga.
    msg := null;
    pws := (select id from zeus_workspaces where slug = 'projekt');
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    perform set_config('zeus.secret_fn', '1', true);
    update zeus_workspaces set status = 'aktiv' where id = pws and status <> 'aktiv';
    foreach k in array array['deepseek', 'xiaomi_mimo'] loop
      insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
      values (gen_random_uuid(), pws, k, 'självtest 228', gen_random_uuid(), 'zzzz', 'fungerar');
    end loop;
    perform set_config('zeus.secret_fn', '', true);
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    delete from zeus_modell_budget;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Personuppgifter självtest 228', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/228')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select b.sha from zeus_ide_bedomningar b where b.ide_id = ide order by b.version desc limit 1),
                          100, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 228: en del.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    if o is null then raise exception 'provet fick ingen order'; end if;
    if (select bygg_modell from zeus_byggorder where id = o) is null then perform zeus_byggorder_valj_auto(o); end if;
    select * into v from zeus_byggorder where id = o;
    if v.bygg_modell is null or v.granskare_modell is null then
      msg := 'ordern fick inget val';
    elsif v.bygg_leverantor = v.granskare_leverantor then
      msg := 'byggaren och granskaren är samma leverantör';
    elsif not (zeus_modell_anropbar(v.bygg_leverantor, v.bygg_modell) and zeus_modell_anropbar(v.granskare_leverantor, v.granskare_modell)) then
      msg := 'orderns val är inte anropbart: molnets urval (zeus_moln_nasta_bygge) skulle aldrig ta den';
    elsif exists (select 1 from agent_events where event_type = 'byggorder_modellval_saknas' and data ->> 'order' = o::text) then
      msg := 'ordern fick byggorder_modellval_saknas';
    end if;
    test := 'testorder med aktiva nycklar (även deepseek och mimo i projekt): valet är anropbart, olika leverantörer, och ordern väntar inte (241)';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. Samma order med DeepSeek först i klassen (som efter Sätt först): ordern får ett anropbart val (241: DeepSeek
    --    får väljas; zeus_selftest_utan_sparr_241 prövar att den väljs).
    msg := null;
    update zeus_routing set ordning = ordning + 100
     where klass = 'koda-liten' and not (provider = 'deepseek' and model = 'deepseek-flash');
    update zeus_routing set ordning = 1 where klass = 'koda-liten' and provider = 'deepseek' and model = 'deepseek-flash';
    perform zeus_byggorder_valj_auto(o);
    select * into v from zeus_byggorder where id = o;
    if v.bygg_modell is null or v.granskare_modell is null then
      msg := 'ordern fick inget val';
    elsif v.granskare_leverantor = v.bygg_leverantor then
      msg := 'byggaren och granskaren är samma leverantör';
    elsif not (zeus_modell_anropbar(v.bygg_leverantor, v.bygg_modell) and zeus_modell_anropbar(v.granskare_leverantor, v.granskare_modell)) then
      msg := 'orderns val är inte anropbart';
    elsif exists (select 1 from agent_events where event_type = 'byggorder_modellval_saknas' and data ->> 'order' = o::text) then
      msg := 'ordern fick byggorder_modellval_saknas';
    end if;
    test := 'med DeepSeek först i koda-liten får ordern ett anropbart val med olika leverantörer (241)';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 5. Anteckningsfunktionen, prövad på fasta texter (inte på driftens anteckningar, som ägaren får redigera).
    msg := null;
    -- Redigerade anteckningar: bara de exakta ursprungliga meningarna byts; allt annat står kvar oförändrat och
    -- beslutsraden läggs till sist. Moonshots krav läggs till om det saknas, aldrig två gånger.
    for v in select * from (values
        ('moonshot', '0.6: inga personuppgifter och inget opublicerat material utan Tobias uttryckliga tillstånd. Ägarens rad.', '0.6: inget opublicerat material utan Tobias uttryckliga tillstånd. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228). Ägarens rad.'),
        ('moonshot', 'Ägarens rad. 0.6: inget opublicerat material utan Tobias uttryckliga tillstånd.', 'Ägarens rad. 0.6: inget opublicerat material utan Tobias uttryckliga tillstånd. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).'),
        ('moonshot', 'OpenAI-format. Ägaren skrev om allt.', 'OpenAI-format. Ägaren skrev om allt. 0.6: inget opublicerat material utan Tobias uttryckliga tillstånd. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).'),
        ('moonshot', '', '0.6: inget opublicerat material utan Tobias uttryckliga tillstånd. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).'),
        ('moonshot', null, '0.6: inget opublicerat material utan Tobias uttryckliga tillstånd. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).'),
        ('nebius', 'Personuppgifter kräver kryptering. Aldrig nycklar.', 'Personuppgifter kräver kryptering. Aldrig nycklar. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).'),
        ('deepseek', 'Personuppgifter kräver kryptering. Aldrig nycklar.', 'Personuppgifter kräver kryptering. Aldrig nycklar. Aldrig kunddata eller nycklar och aldrig las-stor. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).'),
        ('deepseek', 'Ägarens rad. Aldrig kunddata.', 'Ägarens rad. Aldrig kunddata. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).'),
        ('xiaomi_mimo', 'Skicka aldrig personuppgifter hit. Aldrig las-stor.', 'Skicka aldrig personuppgifter hit. Aldrig las-stor. Aldrig kunddata eller nycklar och aldrig las-stor. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).'),
        ('xiaomi_mimo', 'OpenAI-format. Data behandlas var som helst (Tobias 2026-11-05) men aldrig personuppgifter, kunddata eller nycklar, och aldrig las-stor.',
         'OpenAI-format. Data behandlas var som helst (Tobias 2026-11-05). Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228). Aldrig kunddata eller nycklar och aldrig las-stor.'),
        ('gemini_aistudio', 'AI Studio-nyckel. Inte för personuppgifter (0.8).', 'AI Studio-nyckel. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).'),
        ('mistral', 'Mistral. personuppgifter_ok sätts av Tobias när villkoren är uppfyllda.', 'Mistral. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).'),
        ('anthropic', 'Ägarens egen text. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).', 'Ägarens egen text. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).')) x(id, fore, vantat) loop
      k := zeus_personuppgifter_anteckning_228(v.id, v.fore);
      if k is distinct from v.vantat then
        msg := coalesce(msg || '; ', '') || v.id || ' (' || coalesce(v.fore, 'null') || '): fick ' || coalesce(k, 'null');
      end if;
    end loop;
    test := 'anteckningsfunktionen: bara exakta spärrmeningar byts; moonshot behåller kravet på tillstånd, deepseek och xiaomi_mimo kravet att aldrig skicka kunddata';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 6. Datakategorin (standardnej). Ett nytt uppdrag är kund. Bara självbyggets väg i Zeus egen cell ger intern kod:
    --    zeus_byggorder_uppdrag kopplar uppdraget till en cellorder och triggern märker det. Varje avvikelse från det
    --    ursprunget nekas, och ingen roll utom service_role och SQL kan märka.
    msg := null;
    if has_function_privilege('authenticated', 'zeus_uppdrag_intern_kod(uuid)', 'execute')
       or has_function_privilege('anon', 'zeus_uppdrag_intern_kod(uuid)', 'execute') then
      msg := 'authenticated eller anon får anropa zeus_uppdrag_intern_kod';
    end if;
    if exists (select 1 from pg_proc where proname = 'zeus_uppdrag_intern_kod' and pronargs <> 1) then
      msg := coalesce(msg || '; ', '') || 'zeus_uppdrag_intern_kod tar fortfarande ett repo från anroparen';
    end if;
    egen := (select project_id from zeus_projekt_infra where sjalv);
    if egen is null or not zeus_ar_egen_cell(egen) then msg := coalesce(msg || '; ', '') || 'Zeus egen cell saknas eller känns inte igen'; end if;
    if zeus_ar_egen_cell(p) or zeus_ar_egen_cell(null) or zeus_ar_egen_cell(gen_random_uuid()) then
      msg := coalesce(msg || '; ', '') || 'ett annat projekt räknades som Zeus egen cell';
    end if;
    -- Självbyggets väg: ägaren godkänner en plan i cellen, och zeus_byggorder_uppdrag skapar och kopplar uppdraget.
    perform set_config('request.jwt.claims', '', true);
    update board_projects set status = 'aktiv' where id = egen;
    r := zeus_byggplan_foresla(egen, delar, 'Selftest 228: en del i Zeus egen kod.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = egen;
    x := zeus_byggorder_uppdrag(o);
    if (select datakategori from agent_tasks where id = x) is distinct from 'intern_kod' then
      msg := coalesce(msg || '; ', '') || 'självbyggets uppdrag märktes inte: '
             || coalesce((select data ->> 'orsak' from agent_events where task_id = x and event_type = 'datakategori_ej_markerad' limit 1), 'ingen orsak');
    end if;
    -- Varje villkor: samma giltiga uppdrag med ett fält ändrat ger ett hinder.
    if zeus_datakategori_hinder((select t from agent_tasks t where t.id = x)) is not null then
      msg := coalesce(msg || '; ', '') || 'det giltiga uppdraget har ett hinder';
    end if;
    for k in select unnest(array['projekt_id:annat', 'projekt_id:null', 'id:utan_order', 'workspace:mingle', 'workspace:aurefold',
                                 'projekt_typ:marknad', 'board_project_id', 'schedule_id', 'rad_id', 'source:board',
                                 'source:ide_underlag', 'source:stripe', 'goal:[UTSKICK]', 'goal:[IDÉBEVAKNING]', 'goal:[STYRELSE]']) loop
      if zeus_datakategori_hinder(jsonb_populate_record((select t from agent_tasks t where t.id = x),
           case k when 'projekt_id:annat' then jsonb_build_object('projekt_id', p)
                  when 'projekt_id:null' then jsonb_build_object('projekt_id', null)
                  when 'id:utan_order' then jsonb_build_object('id', gen_random_uuid())
                  when 'workspace:mingle' then jsonb_build_object('workspace_id', (select id from zeus_workspaces where slug = 'mingle'))
                  when 'workspace:aurefold' then jsonb_build_object('workspace_id', (select id from zeus_workspaces where slug = 'aurefold'))
                  when 'projekt_typ:marknad' then jsonb_build_object('projekt_typ', 'marknad')
                  else case when k like 'source:%' then jsonb_build_object('source', split_part(k, ':', 2))
                            when k like 'goal:%' then jsonb_build_object('goal', split_part(k, ':', 2) || ' självtest')
                            else jsonb_build_object(k, gen_random_uuid()) end end)) is null then
        msg := coalesce(msg || '; ', '') || 'intern kod godtogs med ' || k;
      end if;
    end loop;
    -- Ett intern-kod-uppdrag kan inte senare flyttas till ett annat projekt.
    begin
      perform set_config('zeus.projekt_fn', '1', true);
      update agent_tasks set projekt_id = p where id = x;
      msg := coalesce(msg || '; ', '') || 'ett intern-kod-uppdrag fick ett annat projekt';
    exception when others then
      if sqlerrm not like 'zeus_spärr: uppdraget kan inte vara intern kod%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    perform set_config('zeus.projekt_fn', '', true);
    -- Direkt skrivning och fel roll nekas.
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, source)
    values ('självtest 228 direkt', (select id from zeus_workspaces where slug = 'projekt'), egen, 'bygg', 'projekt')
    returning id into y;
    perform set_config('zeus.projekt_fn', '', true);
    if (select datakategori from agent_tasks where id = y) <> 'kund' then msg := coalesce(msg || '; ', '') || 'standardvärdet är inte kund'; end if;
    begin
      update agent_tasks set datakategori = 'intern_kod' where id = y;
      msg := coalesce(msg || '; ', '') || 'intern_kod sattes direkt';
    exception when others then
      if sqlerrm not like 'zeus_spärr: bara zeus_uppdrag_intern_kod%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_uppdrag_intern_kod(x);
      msg := coalesce(msg || '; ', '') || 'ägarens inloggning (authenticated) anropade märkningen';
    exception when others then null;
    end;
    begin
      perform set_config('zeus.datakategori_fn', '1', true);
      update agent_tasks set datakategori = 'intern_kod' where id = y;
      msg := coalesce(msg || '; ', '') || 'authenticated satte intern_kod med flaggan';
    exception when others then null;
    end;
    perform set_config('zeus.datakategori_fn', '', true);
    perform set_config('request.jwt.claims', '', true);
    -- 241 (Tobias 2026-11-06): DeepSeek och MiMo är tillåtna i projekt som övriga leverantörer; datakategorin styr inte
    -- leverantörsvalet.
    if not exists (select 1 from zeus_workspaces where slug = 'projekt' and tillatna_leverantorer @> array['deepseek', 'xiaomi_mimo']) then
      msg := coalesce(msg || '; ', '') || 'deepseek och xiaomi_mimo är inte tillåtna i projekt (241)';
    end if;
    test := 'datakategori: bara självbyggets väg i Zeus egen cell ger intern kod; varje avvikande fält, direkt skrivning och fel roll nekas; deepseek och mimo tillåtna i projekt (241)';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 7. Utanför självbyggets väg blir inget intern kod: ett uppdrag i cellen utan cellorder, ett uppdrag utan markörer
    --    vars mål bär kundtext, och Polymorphic-, Mingle- och Aurefold-byggen (även med en byggorder) förblir kund.
    msg := null;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, status)
    values ('Sammanfatta kundens mejl: anna.andersson@example.com, 070-123 45 67, Exempelföretaget AB 556677-8899.',
            (select id from zeus_workspaces where slug = 'zeus'), 'cancelled')
    returning id into y;
    begin
      perform zeus_uppdrag_intern_kod(y);
      msg := 'ett uppdrag med kundtext utan markörer märktes';
    exception when others then
      if sqlerrm not like 'zeus_spärr: uppdraget kan inte vara intern kod: uppdraget har inget självbyggets ursprung%' then
        msg := coalesce(msg || '; ', '') || sqlerrm;
      end if;
    end;
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || gen_random_uuid() || '] Del 1: utan cellorder', (select id from zeus_workspaces where slug = 'projekt'),
            'projekt', 5, egen, 'bygg', 'pending')  -- pending: bara cellordern saknas (kravet på pending, #546 P3)
    returning id into y;
    if (select datakategori from agent_tasks where id = y) <> 'kund' then
      msg := coalesce(msg || '; ', '') || 'ett celluppdrag utan cellorder märktes';
    end if;
    begin
      perform zeus_uppdrag_intern_kod(y);
      msg := coalesce(msg || '; ', '') || 'ett celluppdrag utan cellorder godtogs av märkningen';
    exception when others then null;
    end;
    -- En infrarad med Zeus repo men utan sjalv är inte Zeus egen cell.
    insert into board_projects (name, slug) values ('Kopia självtest 228', 'kopia-sjalvtest-228') returning id into y;
    insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, sjalv)
    values (y, 'kopia-sjalvtest-228', 'Carneteg/Project-Zeus', '', 'klar', false);
    if zeus_ar_egen_cell(y) then msg := coalesce(msg || '; ', '') || 'en infrarad utan sjalv räknades som Zeus egen cell'; end if;
    -- Även projektet project-zeus är ingen cell när sjalv är av (slugen räcker inte ensam).
    begin
      update zeus_projekt_infra set sjalv = false where project_id = egen;
      if zeus_ar_egen_cell(egen) then msg := coalesce(msg || '; ', '') || 'project-zeus utan sjalv räknades som Zeus egen cell'; end if;
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm <> 'zeus_selftest_rollback' then msg := coalesce(msg || '; ', '') || 'utan sjalv: ' || sqlerrm; end if;
    end;
    -- Kundprojekt med egna infrarader och ett bygguppdrag kopplat till en byggorder (som självbyggets väg gör det).
    foreach k in array array['Polymorphic', 'Mingle', 'Aurefold'] loop
      insert into board_projects (name, slug) values (k || ' självtest 228', lower(k) || '-sjalvtest-228') returning id into y;
      insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, sjalv)
      values (y, lower(k) || '-sjalvtest-228', 'Carneteg/' || lower(k), '', 'klar', false);
      insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
      values ('[BYGGORDER ' || gen_random_uuid() || '] Del 1: ' || k, (select id from zeus_workspaces where slug = 'projekt'),
              'projekt', 5, y, 'bygg', 'cancelled')
      returning id into x;
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, task_id)
      select o2.plan_id, y, length(k) % 7 + 2, k, 'Självtest 228: ' || k, array['a'], array['a'], 5, x from zeus_byggorder o2 where o2.id = o
      returning id into v_order;
      if k = 'Polymorphic' then poly := v_order; end if;
      perform set_config('zeus.byggorder_fn', '', true);
      if (select datakategori from agent_tasks where id = x) <> 'kund' then
        msg := coalesce(msg || '; ', '') || k || ' märktes som intern kod';
      end if;
      begin
        perform zeus_uppdrag_intern_kod(x);
        msg := coalesce(msg || '; ', '') || k || ': märkningen godtog bygget';
      exception when others then
        if sqlerrm not like 'zeus_spärr: uppdraget kan inte vara intern kod: uppdraget hör till ett annat projekt%' then
          msg := coalesce(msg || '; ', '') || k || ': ' || sqlerrm;
        end if;
      end;
      begin
        update zeus_projekt_infra set sjalv = true, repo = 'Carneteg/Project-Zeus', slug = 'project-zeus' where project_id = y;
        msg := coalesce(msg || '; ', '') || k || ' kunde bli Zeus egen cell';
      exception when others then null;
      end;
    end loop;
    perform set_config('zeus.projekt_fn', '', true);
    test := 'utanför självbyggets väg: kundtext utan markörer, celluppdrag utan cellorder och Polymorphic, Mingle och Aurefold blir aldrig intern kod';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 8. Ägarens val för Zeus egen cell: ägaren kan välja DeepSeek för cellens order; den effektiva byggaren och dispatch
    --    godtar valet. 241 (Tobias 2026-11-06): Polymorphic och en cellorder vars uppdrag är kund får DeepSeek på samma
    --    sätt (ingen cellbegränsning), med nyckeln i projekt som för övriga leverantörer.
    msg := null;
    perform set_config('zeus.secret_fn', '1', true);
    foreach k in array array['deepseek', 'xiaomi_mimo'] loop
      insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
      values (gen_random_uuid(), (select id from zeus_workspaces where slug = 'zeus'), k, 'självtest 228 cell', gen_random_uuid(), 'cell', 'fungerar');
    end loop;
    perform set_config('zeus.secret_fn', '', true);
    if not zeus_modell_anropbar('deepseek', 'deepseek-flash') then msg := 'deepseek är inte anropbar för vanliga byggordrar (241)'; end if;
    if not zeus_modell_anropbar_cell(o, 'deepseek', 'deepseek-flash') then msg := coalesce(msg || '; ', '') || 'deepseek är inte anropbar för cellen'; end if;
    if not (zeus_modell_anropbar_cell(poly, 'deepseek', 'deepseek-flash') and zeus_modell_valbar_cell(poly, 'koda-liten', 'deepseek', 'deepseek-flash')) then
      msg := coalesce(msg || '; ', '') || 'deepseek är inte anropbar och valbar för Polymorphic (241)';
    end if;
    -- Även en Polymorphic-order utan uppdrag (som cellens order innan självbyggets väg skapat uppdraget).
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek)
    select b.plan_id, b.project_id, 15, 'Polymorphic utan uppdrag', 'Självtest 228: Polymorphic utan uppdrag', array['a'], array['a'], 5
      from zeus_byggorder b where b.id = poly
    returning id into v_order;
    perform set_config('zeus.byggorder_fn', '', true);
    if not (zeus_modell_anropbar_cell(v_order, 'deepseek', 'deepseek-flash') and zeus_modell_valbar_cell(v_order, 'koda-liten', 'deepseek', 'deepseek-flash')) then
      msg := coalesce(msg || '; ', '') || 'deepseek är inte anropbar och valbar för en Polymorphic-order utan uppdrag (241)';
    end if;
    -- Ägarens överstyrning av cellens order (o, från prov 6).
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o::text, jsonb_build_object('leverantor', 'deepseek', 'modell', 'deepseek-flash'),
                                 'Självtest 228: ägaren väljer DeepSeek för Zeus egen cell.');
    perform set_config('request.jwt.claims', '', true);
    if (zeus_byggorder_byggare(o) ->> 'leverantor') is distinct from 'deepseek' then
      msg := coalesce(msg || '; ', '') || 'den effektiva byggaren blev ' || coalesce(zeus_byggorder_byggare(o) ->> 'leverantor', 'ingen');
    end if;
    -- Dispatch: med molnet och självbygget på väljer urvalet cellens order.
    update zeus_installningar set varde = 'true' where nyckel in ('bygge.molnet', 'sjalvbygge.pa');
    if zeus_moln_nasta_bygge() is distinct from o then
      msg := coalesce(msg || '; ', '') || 'dispatch valde ' || coalesce(zeus_moln_nasta_bygge()::text, 'ingen order') || ', inte cellens';
    end if;
    update zeus_installningar set varde = 'false' where nyckel in ('bygge.molnet', 'sjalvbygge.pa');
    if (select datakategori from agent_tasks where id = (select task_id from zeus_byggorder where id = o)) <> 'intern_kod' then
      msg := coalesce(msg || '; ', '') || 'cellens uppdrag är inte intern kod';
    end if;
    -- 241 (Tobias 2026-11-06): datakategorin styr inte leverantörsvalet. En cellorder vars uppdrag är kund behåller
    -- DeepSeek i ägarvalet, den effektiva byggaren och dispatch.
    y := (select task_id from zeus_byggorder where id = o);
    update agent_tasks set datakategori = 'kund' where id = y;
    if not (zeus_modell_anropbar_cell(o, 'deepseek', 'deepseek-flash') and zeus_modell_valbar_cell(o, 'koda-liten', 'deepseek', 'deepseek-flash')) then
      msg := coalesce(msg || '; ', '') || 'en cellorder med ett kunduppdrag nekade DeepSeek (241)';
    end if;
    if (zeus_byggorder_byggare(o) ->> 'leverantor') is distinct from 'deepseek' then
      msg := coalesce(msg || '; ', '') || 'den effektiva byggaren för ett kunduppdrag blev ' || coalesce(zeus_byggorder_byggare(o) ->> 'leverantor', 'ingen') || ' (241)';
    end if;
    update zeus_installningar set varde = 'true' where nyckel in ('bygge.molnet', 'sjalvbygge.pa');
    if zeus_moln_nasta_bygge() is distinct from o then
      msg := coalesce(msg || '; ', '') || 'dispatch valde inte cellordern med DeepSeek för ett kunduppdrag (241)';
    end if;
    update zeus_installningar set varde = 'false' where nyckel in ('bygge.molnet', 'sjalvbygge.pa');
    -- Granskningen av #546 (P3): bara ett uppdrag som väntar (pending) märks; ett avbrutet eller pågående nekas.
    -- Statusbytet görs i ett eget block som rullas tillbaka (det rör även orderns status).
    foreach k in array array['cancelled', 'running'] loop
      begin
        execute format('update agent_tasks set status = %L where id = %L', k, y);
        begin
          perform zeus_markera_intern_kod(y);
          msg := coalesce(msg || '; ', '') || 'ett uppdrag med status ' || k || ' märktes som intern kod';
        exception when others then
          if sqlerrm not like 'zeus_spärr: bara ett uppdrag med status pending%' then msg := coalesce(msg || '; ', '') || k || ': ' || sqlerrm; end if;
        end;
        if (select datakategori from agent_tasks where id = y) <> 'kund' then
          msg := coalesce(msg || '; ', '') || 'ett uppdrag med status ' || k || ' blev intern kod';
        end if;
        raise exception 'zeus_selftest_rollback';
      exception when others then
        if sqlerrm <> 'zeus_selftest_rollback' then msg := coalesce(msg || '; ', '') || k || ' (status): ' || sqlerrm; end if;
      end;
    end loop;
    perform zeus_markera_intern_kod(y);
    -- Zeus val av modell (zeus_byggorder_valj_modell): cellen och Polymorphic godtar DeepSeek (241).
    begin
      perform zeus_byggorder_valj_modell(poly, 'koda-liten', 'deepseek', 'deepseek-flash', 'anthropic', 'claude-sonnet-5-5',
                                         'Självtest 241: Polymorphic får DeepSeek som övriga leverantörer.');
      if (select bygg_leverantor from zeus_byggorder where id = poly) is distinct from 'deepseek' then
        msg := coalesce(msg || '; ', '') || 'Polymorphic fick inte DeepSeek (241)';
      end if;
    exception when others then
      msg := coalesce(msg || '; ', '') || 'Polymorphic (241): ' || sqlerrm;
    end;
    perform zeus_byggorder_valj_modell(o, 'koda-liten', 'deepseek', 'deepseek-flash', 'anthropic', 'claude-sonnet-5-5',
                                       'Självtest 228: Zeus väljer DeepSeek för cellen.');
    if (select bygg_leverantor from zeus_byggorder where id = o) <> 'deepseek' then msg := coalesce(msg || '; ', '') || 'cellen fick inte DeepSeek'; end if;
    -- Arbetaren får aldrig cellens intern-kod-uppdrag (bara zeus-sjalvbygge.yml).
    if position('t.datakategori <> ''intern_kod''' in pg_get_functiondef('claim_next_task_ws(uuid,text[])'::regprocedure)) = 0
       or position('t.datakategori <> ''intern_kod''' in pg_get_functiondef('claim_specific_task_ws(uuid,text[],uuid)'::regprocedure)) = 0 then
      msg := coalesce(msg || '; ', '') || 'arbetarens hämtning saknar spärren för intern kod';
    end if;
    -- Raden för Zeus egen cell ändras aldrig, och sjalv kan inte sättas på ett annat projekt.
    begin
      update zeus_projekt_infra set repo = 'Carneteg/annat' where project_id = egen;
      msg := coalesce(msg || '; ', '') || 'cellens repo kunde ändras';
    exception when others then null;
    end;
    begin
      update zeus_projekt_infra set slug = 'x' where project_id = egen;
      msg := coalesce(msg || '; ', '') || 'cellens slug kunde ändras';
    exception when others then null;
    end;
    begin
      -- Ett annat projekt kan inte bli Zeus egen cell, inte ens när cellen tillfälligt stängts av.
      update zeus_projekt_infra set sjalv = false where project_id = egen;
      update zeus_projekt_infra set sjalv = true, repo = 'Carneteg/Project-Zeus', slug = 'project-zeus'
       where project_id = (select project_id from zeus_projekt_infra where slug = 'kopia-sjalvtest-228');
      msg := coalesce(msg || '; ', '') || 'ett annat projekt blev Zeus egen cell';
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm not like 'zeus_spärr: bara projektet project-zeus%' and sqlerrm <> 'zeus_selftest_rollback' then
        msg := coalesce(msg || '; ', '') || sqlerrm;
      end if;
    end;
    begin
      insert into board_projects (name, slug) values ('Flytt självtest 228', 'flytt-sjalvtest-228') returning id into y;
      update zeus_projekt_infra set project_id = y where project_id = egen;
      msg := coalesce(msg || '; ', '') || 'cellens rad kunde flyttas till ett annat projekt';
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm not like 'zeus_spärr: Zeus egen cell flyttas aldrig%' and sqlerrm <> 'zeus_selftest_rollback' then
        msg := coalesce(msg || '; ', '') || sqlerrm;
      end if;
    end;
    -- En cellorder som pekas om lämnar sitt uppdrag som kund.
    y := (select task_id from zeus_byggorder where id = o);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = null where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    if (select datakategori from agent_tasks where id = y) <> 'kund' then
      msg := coalesce(msg || '; ', '') || 'ett uppdrag som cellordern släppte förblev intern kod';
    end if;
    test := 'Zeus egen cell: ägarens val av DeepSeek godtas och når dispatch; Polymorphic och ett kunduppdrag får DeepSeek (241); arbetaren hämtar aldrig intern kod; cellens rad låst; omkopplad order ger kund';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 9. Cellen är bunden till slugen project-zeus (granskningen av #546, P2-1). Omdöpning, en ny slug och att
    --    Polymorphic tar slugen nekas, även när cellen tillfälligt är avstängd; cellens projekt tas aldrig bort; och
    --    zeus_ar_egen_cell kräver slugen själv (med triggern avstängd ger en omdöpning ingen cell).
    msg := null;
    if not zeus_ar_egen_cell(egen) then msg := 'Zeus egen cell känns inte igen'; end if;
    y := (select project_id from zeus_byggorder where id = poly);
    begin
      update board_projects set slug = 'kundprojekt' where id = egen;
      msg := coalesce(msg || '; ', '') || 'cellens slug kunde döpas om';
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm not like 'zeus_spärr: slugen för Zeus egen cell%' and sqlerrm <> 'zeus_selftest_rollback' then
        msg := coalesce(msg || '; ', '') || 'omdöpning: ' || sqlerrm;
      end if;
    end;
    begin
      alter table board_projects disable trigger zeus_board_projects_cell_slug_guard;
      update board_projects set slug = 'kundprojekt' where id = egen;
      if zeus_ar_egen_cell(egen) then
        msg := coalesce(msg || '; ', '') || 'zeus_ar_egen_cell godtog cellen med slugen kundprojekt';
      end if;
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm <> 'zeus_selftest_rollback' then msg := coalesce(msg || '; ', '') || 'slugkravet: ' || sqlerrm; end if;
    end;
    begin
      insert into board_projects (name, slug) values ('Ny slug självtest 228', 'project-zeus');
      msg := coalesce(msg || '; ', '') || 'ett nytt projekt fick slugen project-zeus';
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm not like 'zeus_spärr: slugen project-zeus hör till Zeus egen cell%' and sqlerrm <> 'zeus_selftest_rollback' then
        msg := coalesce(msg || '; ', '') || 'ny slug: ' || sqlerrm;
      end if;
    end;
    begin
      update board_projects set slug = 'project-zeus' where id = y;
      msg := coalesce(msg || '; ', '') || 'Polymorphic fick slugen project-zeus';
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm not like 'zeus_spärr: slugen project-zeus hör till Zeus egen cell%' and sqlerrm <> 'zeus_selftest_rollback' then
        msg := coalesce(msg || '; ', '') || 'Polymorphic: ' || sqlerrm;
      end if;
    end;
    begin
      delete from board_projects where id = egen;
      msg := coalesce(msg || '; ', '') || 'cellens projekt kunde tas bort';
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm not like 'zeus_spärr: projektet project-zeus%' and sqlerrm <> 'zeus_selftest_rollback' then
        msg := coalesce(msg || '; ', '') || 'borttagning: ' || sqlerrm;
      end if;
    end;
    -- Med cellen avstängd (sjalv = false) kan slugen fortfarande inte döpas om, och Polymorphic blir aldrig cellen.
    begin
      update zeus_projekt_infra set sjalv = false where project_id = egen;
      begin
        update board_projects set slug = 'kundprojekt' where id = egen;
        msg := coalesce(msg || '; ', '') || 'den avstängda cellens slug kunde döpas om';
      exception when others then
        if sqlerrm not like 'zeus_spärr: slugen för Zeus egen cell%' then msg := coalesce(msg || '; ', '') || 'avstängd: ' || sqlerrm; end if;
      end;
      begin
        update board_projects set slug = 'project-zeus' where id = y;
        msg := coalesce(msg || '; ', '') || 'Polymorphic fick slugen när cellen var avstängd';
      exception when others then null;
      end;
      begin
        update zeus_projekt_infra set sjalv = true, repo = 'Carneteg/Project-Zeus', slug = 'project-zeus' where project_id = y;
        msg := coalesce(msg || '; ', '') || 'Polymorphic blev Zeus egen cell när cellen var avstängd';
      exception when others then null;
      end;
      if zeus_ar_egen_cell(y) then msg := coalesce(msg || '; ', '') || 'zeus_ar_egen_cell godtog Polymorphic'; end if;
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm <> 'zeus_selftest_rollback' then msg := coalesce(msg || '; ', '') || 'avstängd cell: ' || sqlerrm; end if;
    end;
    if zeus_ar_egen_cell(y) then msg := coalesce(msg || '; ', '') || 'Polymorphic räknas som Zeus egen cell'; end if;
    test := 'Zeus egen cell bunden till slugen project-zeus: omdöpning, ny slug, Polymorphic och borttagning nekas; zeus_ar_egen_cell kräver slugen';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $$;
revoke all on function zeus_selftest_personuppgifter_228() from public, anon, authenticated, service_role;

-- ================================================================ 6. självtestet

-- Kör: select * from zeus_selftest_utan_sparr_241();  Allt rullas tillbaka.
create or replace function zeus_selftest_utan_sparr_241()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  beslut constant text := 'Kunddata och personuppgifter är tillåtna enligt Tobias beslut 2026-11-06 (241).';
  r jsonb; ide uuid; p uuid; o uuid; x uuid; pws uuid; msg text; k text; v record; n int;
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5));
begin
  begin
    -- 1. Flaggan och anteckningen: personuppgifter_ok = true för de två och beslutsraden i deras anteckningar (bara det,
    --    så att en ägaredit inte ger rött). Anteckningsfunktionen prövas på fasta texter.
    msg := null;
    if exists (select 1 from zeus_providers where id in ('deepseek', 'xiaomi_mimo') and not personuppgifter_ok) then
      msg := 'personuppgifter_ok är false för deepseek eller xiaomi_mimo';
    end if;
    if (select count(*) from zeus_providers where id in ('deepseek', 'xiaomi_mimo') and position(beslut in coalesce(anteckning, '')) > 0) <> 2 then
      msg := coalesce(msg || '; ', '') || 'beslutsraden (241) saknas i en anteckning';
    end if;
    for v in select * from (values
        ('deepseek', 'OpenAI-format. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228). Aldrig kunddata eller nycklar och aldrig las-stor.',
         'OpenAI-format. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228). ' || beslut || ' Aldrig nycklar och aldrig las-stor.'),
        ('xiaomi_mimo', 'Aldrig kunddata eller nycklar och aldrig las-stor. Ägarens rad.', beslut || ' Aldrig nycklar och aldrig las-stor. Ägarens rad.'),
        ('deepseek', 'Ägarens rad. Aldrig nycklar.', 'Ägarens rad. Aldrig nycklar. ' || beslut),
        ('xiaomi_mimo', 'Ägarens rad.', 'Ägarens rad. ' || beslut || ' Aldrig nycklar och aldrig las-stor.'),
        ('deepseek', null, beslut || ' Aldrig nycklar och aldrig las-stor.'),
        ('deepseek', 'Ägarens rad. ' || beslut || ' Aldrig nycklar.', 'Ägarens rad. ' || beslut || ' Aldrig nycklar.'),
        ('moonshot', 'Aldrig kunddata eller nycklar och aldrig las-stor.', 'Aldrig kunddata eller nycklar och aldrig las-stor.'),
        ('anthropic', null, null)) t(id, fore, vantat) loop
      k := zeus_kunddata_anteckning_241(v.id, v.fore);
      if k is distinct from v.vantat then
        msg := coalesce(msg || '; ', '') || v.id || ' (' || coalesce(v.fore, 'null') || '): fick ' || coalesce(k, 'null');
      end if;
    end loop;
    test := 'deepseek och xiaomi_mimo: personuppgifter_ok true, beslutsraden (Tobias 2026-11-06) i anteckningen; funktionen byter bara 228:s exakta mening och behåller kravet om nycklar';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 2. Arbetsytorna: båda tillåtna i varje arbetsyta med leverantörslista, däribland projekt, mingle och aurefold;
    --    228:s check finns inte, och ingen check på zeus_workspaces nämner dem.
    msg := null;
    for v in select w.slug from zeus_workspaces w
              where cardinality(w.tillatna_leverantorer) > 0 and not (w.tillatna_leverantorer @> array['deepseek', 'xiaomi_mimo']) loop
      msg := coalesce(msg || '; ', '') || 'inte tillåtna i ' || v.slug;
    end loop;
    foreach k in array array['zeus', 'projekt', 'mingle', 'aurefold'] loop
      if not exists (select 1 from zeus_workspaces w where w.slug = k and w.tillatna_leverantorer @> array['deepseek', 'xiaomi_mimo']) then
        msg := coalesce(msg || '; ', '') || k || ' saknar dem';
      end if;
    end loop;
    if exists (select 1 from pg_constraint c where c.conrelid = 'zeus_workspaces'::regclass
                and (c.conname = 'zeus_workspaces_kunddata_check' or pg_get_constraintdef(c.oid) ~ 'deepseek|xiaomi_mimo')) then
      msg := coalesce(msg || '; ', '') || 'en check på zeus_workspaces spärrar dem';
    end if;
    test := 'deepseek och xiaomi_mimo tillåtna i alla arbetsytor med leverantörslista (zeus, projekt, mingle, aurefold ...), ingen kunddatacheck';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. Routningen är oförändrad: sex rader, sist i sina klasser och aldrig först (ingen ordning flyttas fram).
    msg := null;
    select count(*) into n from zeus_routing where provider in ('deepseek', 'xiaomi_mimo');
    if n <> 6 then msg := n || ' av 6 routningsrader'; end if;
    for v in select x.klass, x.provider, x.ordning,
                    (select min(y.ordning) from zeus_routing y where y.klass = x.klass) as forst,
                    (select max(y.ordning) from zeus_routing y where y.klass = x.klass and y.provider not in ('deepseek', 'xiaomi_mimo')) as ovriga
               from zeus_routing x where x.provider in ('deepseek', 'xiaomi_mimo') loop
      if v.ordning = v.forst then msg := coalesce(msg || '; ', '') || v.provider || ' är först i ' || v.klass; end if;
      if v.ovriga is not null and v.ordning < v.ovriga then msg := coalesce(msg || '; ', '') || v.provider || ' står före en annan leverantör i ' || v.klass; end if;
    end loop;
    test := 'routningen oförändrad: deepseek och xiaomi_mimo sist i sina klasser, aldrig först';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. las-stor är oförändrad: en rad, Vertex EU, och spärren nekar de två.
    msg := null;
    if (select count(*) from zeus_routing where klass = 'las-stor') <> 1
       or exists (select 1 from zeus_routing where klass = 'las-stor' and provider <> 'gemini_vertex_eu') then
      msg := 'las-stor har ändrats';
    end if;
    foreach k in array array['deepseek', 'xiaomi_mimo'] loop
      begin
        insert into zeus_routing (klass, ordning, provider, model)
        values ('las-stor', 52, k, case k when 'deepseek' then 'deepseek-flash' else 'mimo-v2.6-pro' end);
        msg := coalesce(msg || '; ', '') || k || ' godtogs i las-stor';
      exception when others then
        if sqlerrm not like 'zeus_spärr: las-stor går bara till gemini_vertex_eu%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
      end;
    end loop;
    test := 'las-stor är kvar bara i Vertex EU och nekar deepseek och xiaomi_mimo (223 oförändrad)';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 5. En kunduppdrag i projekt (ett vanligt projekt, inte Zeus egen cell; uppdraget är kund) med nycklar i projekt:
    --    DeepSeek och MiMo är anropbara och valbara, Zeus modellval och ägarens val godtar dem, och den effektiva
    --    byggaren (som dispatch och starten använder) blir den valda.
    msg := null;
    pws := (select id from zeus_workspaces where slug = 'projekt');
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    perform set_config('zeus.secret_fn', '1', true);
    update zeus_workspaces set status = 'aktiv' where id = pws and status <> 'aktiv';
    foreach k in array array['deepseek', 'xiaomi_mimo'] loop
      insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
      values (gen_random_uuid(), pws, k, 'självtest 241', gen_random_uuid(), 'u241', 'fungerar');
    end loop;
    perform set_config('zeus.secret_fn', '', true);
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    delete from zeus_modell_budget;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Kunddata självtest 241', jsonb_build_object(
      'problem', 'Kunder väntar länge på svar.', 'malgrupp', 'Små företag',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/241')),
      'konkurrenter', 'Zendesk', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select b.sha from zeus_ide_bedomningar b where b.ide_id = ide order by b.version desc limit 1),
                          100, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 241: en del med kunddata.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    if o is null then raise exception 'provet fick ingen order'; end if;
    if zeus_ar_egen_cell(p) then msg := 'provets projekt räknas som Zeus egen cell'; end if;
    -- Uppdraget skapas som i byggets väg och är kund (datakategorin styr inte valet).
    x := zeus_byggorder_uppdrag(o);
    if (select datakategori from agent_tasks where id = x) is distinct from 'kund' then
      msg := coalesce(msg || '; ', '') || 'kunduppdraget är inte kund';
    end if;
    if not (zeus_modell_anropbar('deepseek', 'deepseek-flash') and zeus_modell_anropbar('xiaomi_mimo', 'mimo-v2.6-pro')) then
      msg := coalesce(msg || '; ', '') || 'inte anropbara med nyckel i projekt';
    end if;
    if not (zeus_modell_anropbar_cell(o, 'deepseek', 'deepseek-flash') and zeus_modell_valbar_cell(o, 'koda-liten', 'deepseek', 'deepseek-flash')
            and zeus_modell_anropbar_cell(o, 'xiaomi_mimo', 'mimo-v2.6-pro') and zeus_modell_valbar_cell(o, 'granska', 'xiaomi_mimo', 'mimo-v2.6-pro')) then
      msg := coalesce(msg || '; ', '') || 'inte anropbara och valbara för kundens order';
    end if;
    -- Zeus modellval: DeepSeek bygger, MiMo granskar.
    begin
      perform zeus_byggorder_valj_modell(o, 'koda-liten', 'deepseek', 'deepseek-flash', 'xiaomi_mimo', 'mimo-v2.6-pro',
                                         'Självtest 241: DeepSeek bygger och MiMo granskar ett kunduppdrag.');
      select * into v from zeus_byggorder where id = o;
      if v.bygg_leverantor is distinct from 'deepseek' or v.granskare_leverantor is distinct from 'xiaomi_mimo' then
        msg := coalesce(msg || '; ', '') || 'modellvalet gav ' || coalesce(v.bygg_leverantor, 'ingen') || ' och ' || coalesce(v.granskare_leverantor, 'ingen');
      end if;
    exception when others then
      msg := coalesce(msg || '; ', '') || 'modellvalet: ' || sqlerrm;
    end;
    if (zeus_byggorder_byggare(o) ->> 'leverantor') is distinct from 'deepseek' then
      msg := coalesce(msg || '; ', '') || 'den effektiva byggaren blev ' || coalesce(zeus_byggorder_byggare(o) ->> 'leverantor', 'ingen');
    end if;
    -- Ägarens val: MiMo som byggare för samma kunduppdrag.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o::text, jsonb_build_object('leverantor', 'xiaomi_mimo', 'modell', 'mimo-v2.6-pro'),
                                 'Självtest 241: ägaren väljer MiMo för ett kunduppdrag.');
    perform set_config('request.jwt.claims', '', true);
    if (zeus_byggorder_byggare(o) ->> 'leverantor') is distinct from 'xiaomi_mimo' then
      msg := coalesce(msg || '; ', '') || 'ägarens val gav ' || coalesce(zeus_byggorder_byggare(o) ->> 'leverantor', 'ingen');
    end if;
    test := 'ett kunduppdrag i projekt (inte cellen) med nycklar: DeepSeek och MiMo anropbara och valbara; modellvalet, ägarens val och den effektiva byggaren godtar dem';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 6. Utan nyckel i projekt gäller samma prov som för alla leverantörer: inte anropbara, och modellvalet nekar.
    msg := null;
    perform set_config('zeus.secret_fn', '1', true);
    update zeus_secrets set aktiv = false where workspace_id = pws and kind in ('deepseek', 'xiaomi_mimo');
    perform set_config('zeus.secret_fn', '', true);
    if zeus_modell_anropbar('deepseek', 'deepseek-flash') or zeus_modell_anropbar_cell(o, 'xiaomi_mimo', 'mimo-v2.6-pro') then
      msg := 'anropbar utan nyckel';
    end if;
    begin
      perform zeus_byggorder_valj_modell(o, 'koda-liten', 'deepseek', 'deepseek-flash', 'xiaomi_mimo', 'mimo-v2.6-pro',
                                         'Självtest 241: utan nyckel.');
      msg := coalesce(msg || '; ', '') || 'modellvalet godtog DeepSeek utan nyckel';
    exception when others then
      if sqlerrm not like 'zeus_spärr: byggaren deepseek/deepseek-flash%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    test := 'utan nyckel i projekt: inte anropbara och modellvalet nekar, som för övriga leverantörer';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 7. Tobias 2026-11-06: "alla modeller kan hantera polymorphic". Arbetsytan projekt har varje leverantör som
    --    växeln kan anropa eller som är tillåten i en annan arbetsyta, även Mistral; las-stor är oförändrad (prov 4).
    msg := null;
    for v in select p.id from zeus_providers p
              where (p.id = any(zeus_vaxel_implementerade())
                     or exists (select 1 from zeus_workspaces o where o.slug <> 'projekt' and p.id = any(o.tillatna_leverantorer)))
                and not exists (select 1 from zeus_workspaces w where w.slug = 'projekt' and p.id = any(w.tillatna_leverantorer))
              order by p.id loop
      msg := coalesce(msg || ', ', 'saknas i projekt: ') || v.id;
    end loop;
    foreach k in array array['mistral', 'anthropic', 'gemini_vertex_eu', 'moonshot', 'deepseek', 'xiaomi_mimo'] loop
      if not exists (select 1 from zeus_workspaces w where w.slug = 'projekt' and k = any(w.tillatna_leverantorer)) then
        msg := coalesce(msg || '; ', '') || k || ' inte tillåten i projekt';
      end if;
    end loop;
    if exists (select 1 from zeus_workspaces w where w.slug = 'projekt'
                and cardinality(w.tillatna_leverantorer) <> (select count(distinct lev) from unnest(w.tillatna_leverantorer) lev)) then
      msg := coalesce(msg || '; ', '') || 'en leverantör står två gånger i projekt';
    end if;
    test := 'arbetsytan projekt (Polymorphic): alla leverantörer som växeln kan anropa eller som är tillåtna någon annanstans, även Mistral';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $$;
revoke all on function zeus_selftest_utan_sparr_241() from public, anon, authenticated, service_role;
