-- 228: personuppgiftsspärren tas bort för alla leverantörer (Qodos granskning av #539, fynd 1).
-- Regelverket: docs/specs/MODELLROLLER.md.
--
-- Tobias 2026-11-05: spärren för personuppgifter tas bort. Beslutet gäller alla leverantörer, inte bara DeepSeek och
-- Xiaomi MiMo. Kunddata ingår inte i beslutet (Tobias 2026-11-05): DeepSeek och MiMo får aldrig kunddata eller nycklar.
--
-- Fyndet (Qodo, High): med en nyckel för DeepSeek eller MiMo i arbetsytan projekt är modellerna anropbara
-- (zeus_modell_anropbar, 190). Modellvalet kan då välja dem: zeus_granskare_kandidater sorterar klassen granska efter
-- utpris, så MiMo blir granskare före Claude Sonnet, och växeln låser ordern till modellen (orderLock). Med 225:s
-- personuppgifter_ok = false nekade växeln den (personuppgiftSkip), eftersom ingen anropare satte
-- utan_personuppgifter, och ett lås har ingen reserv: ordern stoppades med ingen_modell.
--
-- Rättningen följer ägarens beslut:
-- 1. zeus_providers: personuppgifter_ok = true för alla rader. Anteckningarna som sade att en leverantör inte fick
--    personuppgifter (eller krävde tillstånd för dem) får den meningen utbytt mot att spärren är borttagen. Bara den
--    meningen byts (replace), så att en ägaredit i övrigt står kvar; saknas meningen läggs beslutet till sist.
--    Moonshots krav på Tobias uttryckliga tillstånd innan opublicerat material skickas (0.6) står kvar.
--    Finns inte den exakta ursprungliga meningen (ägaren har redigerat anteckningen) tas ingenting bort; bara
--    beslutsraden läggs till sist. Anteckningen är information, och spärren är redan borta. Standardvärdet för
--    kolumnen blir true.
--    Kolumnen står kvar (Kommandobryggan visar den) men styr ingenting.
-- 2. Växeln (samma PR): PERSONUPPGIFTSSPARR, personuppgiftSkip och kontraktsfältet utan_personuppgifter är
--    borttagna, så spärren kan inte komma tillbaka genom en flagga. Växeln måste driftsättas om med 228.
-- 3. 225:s självtest prövade personuppgifter_ok = false; det prövar nu true (övriga sex prov oförändrade).
-- 4. zeus_selftest_personuppgifter_228(): ingen rad har kvar false, anteckningarna, las-stor oförändrad (bara
--    Vertex EU, 223), och en testorder med aktiva nycklar som får MiMo som granskare och DeepSeek som byggare utan
--    att stoppas.
--
-- Klassen las-stor (223) ändras inte: där gäller fortfarande bara Vertex AI i EU. Inga data raderas. Kör efter 225.

-- ================================================================ 1. leverantörerna

update zeus_providers set personuppgifter_ok = true where not personuppgifter_ok;
-- Qodo (#546, Low): en ny leverantör får true. Kolumnen är bara information (Kommandobryggan visar den); växeln läser
-- den inte.
alter table zeus_providers alter column personuppgifter_ok set default true;

-- Den nya anteckningen för en leverantör: bara de kända, exakta ursprungliga spärrmeningarna byts mot beslutet.
-- Allt annat (även en ägaredit, och en mening som inte är exakt den ursprungliga) står kvar oförändrat; saknas
-- beslutet läggs det till sist. För moonshot byts bara delen om personuppgifter: kravet på Tobias uttryckliga
-- tillstånd innan opublicerat material skickas (0.6) står kvar, och läggs till om det saknas (aldrig två gånger).
-- Samma för deepseek och xiaomi_mimo med kravet att aldrig skicka kunddata eller nycklar (kunddata ingår inte i
-- Tobias beslut).
-- Egen funktion så att självtestet kan pröva redigerade anteckningar.
create or replace function zeus_personuppgifter_anteckning_228(p_id text, p_anteckning text)
returns text language plpgsql immutable set search_path = '' as $$
declare
  beslut constant text := 'Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).';
  krav constant text := '0.6: inget opublicerat material utan Tobias uttryckliga tillstånd.';
  -- Kunddata ingår inte i beslutet (Tobias 2026-11-05): kravet står kvar för deepseek och xiaomi_mimo.
  kunddata constant text := 'Aldrig kunddata eller nycklar och aldrig las-stor.';
  a text := coalesce(p_anteckning, '');
begin
  a := case p_id
    when 'deepseek' then replace(a, ' men aldrig personuppgifter, kunddata eller nycklar, och aldrig las-stor.',
                                 '. ' || beslut || ' ' || kunddata)
    when 'xiaomi_mimo' then replace(a, ' men aldrig personuppgifter, kunddata eller nycklar, och aldrig las-stor.',
                                    '. ' || beslut || ' ' || kunddata)
    when 'gemini_aistudio' then replace(a, 'Inte för personuppgifter (0.8).', beslut)
    when 'moonshot' then replace(a, '0.6: inga personuppgifter och inget opublicerat material utan Tobias uttryckliga tillstånd.',
                                 krav || ' ' || beslut)
    when 'mistral' then replace(a, 'personuppgifter_ok sätts av Tobias när villkoren är uppfyllda.', beslut)
    when 'nebius' then replace(a, 'Delad endpoint garanterar inte region; personuppgifter kräver dessutom en dedikerad EU-endpoint (ADR-001).',
                               'Delad endpoint garanterar inte region (ADR-001). ' || beslut)
    else a end;
  if p_id in ('deepseek', 'xiaomi_mimo') and position('aldrig kunddata' in lower(a)) = 0 then
    a := coalesce(nullif(btrim(a), '') || ' ', '') || kunddata;
  end if;
  if p_id = 'moonshot' and position('inget opublicerat material utan Tobias uttryckliga tillstånd' in a) = 0 then
    a := coalesce(nullif(btrim(a), '') || ' ', '') || krav;
  end if;
  if position(beslut in a) = 0 then
    a := coalesce(nullif(btrim(a), '') || ' ', '') || beslut;
  end if;
  return a;
end $$;
revoke all on function zeus_personuppgifter_anteckning_228(text, text) from public, anon, authenticated, service_role;

update zeus_providers set anteckning = zeus_personuppgifter_anteckning_228(id, anteckning)
 where anteckning is distinct from zeus_personuppgifter_anteckning_228(id, anteckning);

-- ================================================================ 2. 225:s självtest

-- Kopierad från 225 i sin helhet; bara prov 1 ändras (personuppgifter_ok är true efter 228).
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
    -- 1. Leverantörerna finns, i OpenAI-format. 228: personuppgifter_ok är true (Tobias 2026-11-05).
    select count(*) into n from zeus_providers
     where id in ('deepseek', 'xiaomi_mimo') and api = 'openai_chat' and nyckelformat = 'api_nyckel'
       and personuppgifter_ok and aktiv and anteckning like '%MODELLROLLER.md%';
    test := 'deepseek och xiaomi_mimo finns: OpenAI-format, API-nyckel, personuppgifter_ok (228), roll i anteckningen';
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

-- ================================================================ 3. självtestet

-- Kör: select * from zeus_selftest_personuppgifter_228();  Allt rullas tillbaka.
create or replace function zeus_selftest_personuppgifter_228()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; ide uuid; p uuid; o uuid; pws uuid; msg text; k text; v record;
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5));
begin
  begin
    -- 1. Ingen leverantör har kvar personuppgifter_ok = false, och varje anteckning säger att spärren är borttagen
    --    utan kvar en mening som spärrar personuppgifter.
    msg := null;
    ok := not exists (select 1 from zeus_providers where not personuppgifter_ok);
    if not ok then
      msg := 'personuppgifter_ok är false för: ' || (select string_agg(id, ', ' order by id) from zeus_providers where not personuppgifter_ok);
    end if;
    for v in select id, anteckning from zeus_providers order by id loop
      if coalesce(v.anteckning, '') not like '%Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).%' then
        msg := coalesce(msg || '; ', '') || v.id || ': anteckningen säger inte att spärren är borttagen';
      end if;
      if v.anteckning like any (array['%men aldrig personuppgifter, kunddata eller nycklar%', '%Inte för personuppgifter (0.8).%',
                                       '%0.6: inga personuppgifter och inget opublicerat material%',
                                       '%personuppgifter_ok sätts av Tobias när villkoren är uppfyllda.%',
                                       '%personuppgifter kräver dessutom en dedikerad EU-endpoint%']) then
        msg := coalesce(msg || '; ', '') || v.id || ': anteckningen spärrar fortfarande personuppgifter';
      end if;
    end loop;
    if (select count(*) from zeus_providers where id in ('deepseek', 'xiaomi_mimo')) <> 2 then msg := coalesce(msg || '; ', '') || 'en leverantör saknas'; end if;
    if (select column_default from information_schema.columns where table_schema = 'public' and table_name = 'zeus_providers'
         and column_name = 'personuppgifter_ok') is distinct from 'true' then
      msg := coalesce(msg || '; ', '') || 'standardvärdet för personuppgifter_ok är inte true';
    end if;
    -- DeepSeek och MiMo: kunddata är fortfarande spärrat (Tobias 2026-11-05).
    if exists (select 1 from zeus_providers where id in ('deepseek', 'xiaomi_mimo') and anteckning not like '%Aldrig kunddata eller nycklar%') then
      msg := coalesce(msg || '; ', '') || 'deepseek/xiaomi_mimo: kravet att aldrig skicka kunddata saknas';
    end if;
    -- Moonshot: kravet på tillstånd för opublicerat material står kvar (0.6), också efter en ägaredit.
    if (select anteckning from zeus_providers where id = 'moonshot') not like '%inget opublicerat material utan Tobias uttryckliga tillstånd%' then
      msg := coalesce(msg || '; ', '') || 'moonshot: kravet på tillstånd för opublicerat material saknas';
    end if;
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
    test := 'alla leverantörer: personuppgifter_ok = true, anteckningen säger att spärren är borttagen (Tobias 2026-11-05); moonshot behåller kravet på tillstånd för opublicerat material, deepseek och xiaomi_mimo kravet att aldrig skicka kunddata';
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

    -- 3. En testorder med aktiva nycklar: MiMo blir granskare (billigast i granska, annan leverantör än byggaren)
    --    och ordern väntar inte på ett modellval.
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
    if v.granskare_leverantor is distinct from 'xiaomi_mimo' or v.granskare_modell is distinct from 'mimo-v2.6-pro' then
      msg := 'granskaren blev ' || coalesce(v.granskare_leverantor || '/' || v.granskare_modell, 'ingen') || ', inte xiaomi_mimo/mimo-v2.6-pro';
    elsif v.bygg_leverantor = v.granskare_leverantor then
      msg := 'byggaren och granskaren är samma leverantör';
    elsif not (zeus_modell_anropbar(v.bygg_leverantor, v.bygg_modell) and zeus_modell_anropbar(v.granskare_leverantor, v.granskare_modell)) then
      msg := 'orderns val är inte anropbart: molnets urval (zeus_moln_nasta_bygge) skulle aldrig ta den';
    elsif exists (select 1 from agent_events where event_type = 'byggorder_modellval_saknas' and data ->> 'order' = o::text) then
      msg := 'ordern fick byggorder_modellval_saknas';
    end if;
    test := 'testorder med aktiva nycklar: MiMo blir granskare, valet är anropbart och ordern väntar inte';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. Samma order med DeepSeek först i klassen (som efter Sätt först): DeepSeek blir byggare, och granskaren är
    --    en annan leverantör.
    msg := null;
    update zeus_routing set ordning = ordning + 100
     where klass = 'koda-liten' and not (provider = 'deepseek' and model = 'deepseek-flash');
    update zeus_routing set ordning = 1 where klass = 'koda-liten' and provider = 'deepseek' and model = 'deepseek-flash';
    perform zeus_byggorder_valj_auto(o);
    select * into v from zeus_byggorder where id = o;
    if v.bygg_leverantor is distinct from 'deepseek' or v.bygg_modell is distinct from 'deepseek-flash' then
      msg := 'byggaren blev ' || coalesce(v.bygg_leverantor || '/' || v.bygg_modell, 'ingen') || ', inte deepseek/deepseek-flash';
    elsif v.granskare_leverantor is null or v.granskare_leverantor = 'deepseek' then
      msg := 'granskaren saknas eller är byggarens leverantör: ' || coalesce(v.granskare_leverantor, 'ingen');
    elsif not (zeus_modell_anropbar(v.bygg_leverantor, v.bygg_modell) and zeus_modell_anropbar(v.granskare_leverantor, v.granskare_modell)) then
      msg := 'orderns val är inte anropbart';
    elsif exists (select 1 from agent_events where event_type = 'byggorder_modellval_saknas' and data ->> 'order' = o::text) then
      msg := 'ordern fick byggorder_modellval_saknas';
    end if;
    test := 'med DeepSeek först i koda-liten blir DeepSeek byggare, med en annan leverantör som granskare';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $$;
revoke all on function zeus_selftest_personuppgifter_228() from public, anon, authenticated, service_role;
