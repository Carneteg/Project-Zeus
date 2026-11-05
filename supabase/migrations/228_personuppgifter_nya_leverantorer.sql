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
-- 4. Kunddata (Tobias 2026-11-05: ingår inte i beslutet), standardnej: DeepSeek och MiMo bara i arbetsytan zeus
--    (check på zeus_workspaces), agent_tasks.datakategori ('kund' som standard, 'intern_kod' bara genom
--    zeus_uppdrag_intern_kod), och växeln släpper bara igenom dem för intern kod (KUNDDATA_VILLKOR).
--    personuppgifter_ok förblir false för de två, eftersom den driftsatta växeln läser kolumnen.
--    DRIFTORDNING: växeln driftsätts om först, sedan 228.
-- 5. zeus_selftest_personuppgifter_228(): ingen rad har kvar false och beslutsraden finns, las-stor oförändrad (bara
--    Vertex EU, 223), en testorder med aktiva nycklar där ingen av de två väljs, och anteckningsfunktionen.
--
-- Klassen las-stor (223) ändras inte: där gäller fortfarande bara Vertex AI i EU. Inga data raderas. Kör efter 225.

-- ================================================================ 1. leverantörerna

-- DeepSeek och MiMo behåller false (granskningen av #546, P2): den driftsatta växeln läser fortfarande kolumnen, så
-- körs 228 före omdriftsättningen öppnar true Zeus-dialogen för dem. Efter omdriftsättningen läser växeln inte
-- kolumnen; där gäller kunddataspärren (standardnej, datakategori).
update zeus_providers set personuppgifter_ok = true where not personuppgifter_ok and id not in ('deepseek', 'xiaomi_mimo');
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

-- Kunddata ingår inte i beslutet (Tobias 2026-11-05): DeepSeek och MiMo bara i arbetsytan zeus (intern kod och
-- interna jobb), inte i projekt, refraim, aurefold eller mingle. 225 lade dem också i projekt; det tas bort här, så att
-- modellvalet för byggordrar (zeus_modell_anropbar läser projekts tillåtna leverantörer) aldrig väljer dem. Växeln
-- spärrar dem dessutom för Zeus-dialogen, andra arbetsytor och uppdrag med projekt (KUNDDATASPARR i växeln).
update zeus_workspaces
   set tillatna_leverantorer = array_remove(array_remove(tillatna_leverantorer, 'deepseek'), 'xiaomi_mimo')
 where slug <> 'zeus' and tillatna_leverantorer && array['deepseek', 'xiaomi_mimo'];

-- Ingen arbetsyta utom zeus får ha DeepSeek eller MiMo bland sina tillåtna leverantörer (228, kunddata).
alter table zeus_workspaces drop constraint if exists zeus_workspaces_kunddata_check;
alter table zeus_workspaces add constraint zeus_workspaces_kunddata_check
  check (slug = 'zeus' or not (tillatna_leverantorer && array['deepseek', 'xiaomi_mimo']));

-- ================================================================ 1b. datakategori (standardnej)

-- Varje uppdrag är kund tills databasen har märkt det som Zeus egen kod. Bara zeus_uppdrag_intern_kod sätter
-- intern_kod, och bara för ett uppdrag i arbetsytan zeus utan projekt, styrelseprojekt, schema eller råd, som inte
-- kommer från board, ide_underlag eller stripe och inte bär en markör för kunddata. Växeln läser fältet själv och
-- släpper bara då igenom DeepSeek och MiMo (KUNDDATASPARR).
alter table agent_tasks add column if not exists datakategori text not null default 'kund';
alter table agent_tasks drop constraint if exists agent_tasks_datakategori_check;
alter table agent_tasks add constraint agent_tasks_datakategori_check check (datakategori in ('kund', 'intern_kod'));

-- Varför ett uppdrag inte får vara intern kod, eller null.
create or replace function zeus_datakategori_hinder(t agent_tasks)
returns text language sql stable security definer set search_path = public as $$
  select case
    when coalesce((select w.slug from zeus_workspaces w where w.id = t.workspace_id), '') <> 'zeus' then 'arbetsytan är inte zeus'
    when t.projekt_id is not null then 'uppdraget har projekt_id'
    when t.board_project_id is not null then 'uppdraget har board_project_id'
    when t.schedule_id is not null then 'uppdraget har schedule_id'
    when t.rad_id is not null then 'uppdraget hör till rådet (rad_id)'
    when coalesce(t.source, '') in ('board', 'ide_underlag', 'stripe') then 'uppdraget kommer från ' || t.source
    when coalesce(t.goal, '') ~ '\[(UTSKICK|IDÉBEVAKNING|IDÉUNDERLAG|FORDELNING|FORDELNING-BESLUT|FORDELNING-UTFALL|STYRELSE|SYSTEMKARTA)\]'
      then 'målet bär en markör för kunddata'
    else null end
$$;
revoke all on function zeus_datakategori_hinder(agent_tasks) from public, anon, authenticated, service_role;

create or replace function zeus_datakategori_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_hinder text;
begin
  if new.datakategori = 'intern_kod' then
    if tg_op = 'INSERT' or old.datakategori is distinct from 'intern_kod' then
      if current_setting('zeus.datakategori_fn', true) is distinct from '1'
         or zeus_request_role() in ('authenticated', 'anon') or session_user in ('authenticated', 'anon') then
        raise exception 'zeus_spärr: bara zeus_uppdrag_intern_kod märker ett uppdrag som intern kod';
      end if;
    end if;
    v_hinder := zeus_datakategori_hinder(new);
    if v_hinder is not null then
      raise exception 'zeus_spärr: uppdraget kan inte vara intern kod: %', v_hinder;
    end if;
  end if;
  return new;
end $$;
revoke all on function zeus_datakategori_guard() from public, anon, authenticated, service_role;
drop trigger if exists zeus_datakategori_guard on agent_tasks;
create trigger zeus_datakategori_guard before insert or update on agent_tasks
  for each row execute function zeus_datakategori_guard();

-- Märker ett av Zeus egna bygg- eller granskningsuppdrag mot Carneteg/Project-Zeus som intern kod. Bara service_role
-- och SQL. Nekar allt som inte uppfyller zeus_datakategori_hinder.
create or replace function zeus_uppdrag_intern_kod(p_task uuid, p_repo text)
returns void language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks;
  v_hinder text;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus märker ett uppdrag som intern kod';
  end if;
  if p_repo is distinct from 'Carneteg/Project-Zeus' then
    raise exception 'zeus_spärr: intern kod gäller bara Zeus eget repo (Carneteg/Project-Zeus)';
  end if;
  select * into t from agent_tasks where id = p_task for update;
  if t.id is null then raise exception 'zeus_spärr: uppdraget finns inte'; end if;
  v_hinder := zeus_datakategori_hinder(t);
  if v_hinder is not null then
    raise exception 'zeus_spärr: uppdraget kan inte vara intern kod: %', v_hinder;
  end if;
  perform set_config('zeus.datakategori_fn', '1', true);
  update agent_tasks set datakategori = 'intern_kod' where id = p_task;
  perform set_config('zeus.datakategori_fn', '', true);
end $$;
revoke all on function zeus_uppdrag_intern_kod(uuid, text) from public, anon, authenticated;
grant execute on function zeus_uppdrag_intern_kod(uuid, text) to service_role;

-- ================================================================ 2. 225:s självtest

-- Kopierad från 225 i sin helhet; prov 1 (personuppgifter_ok är true), 5 (bara arbetsytan zeus) och 7 (inte anropbara
-- för byggordrar, även med nyckel i projekt) ändras efter 228.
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
    -- 1. Leverantörerna finns, i OpenAI-format, med personuppgifter_ok = false (228 behåller det för den driftsatta växeln).
    select count(*) into n from zeus_providers
     where id in ('deepseek', 'xiaomi_mimo') and api = 'openai_chat' and nyckelformat = 'api_nyckel'
       and not personuppgifter_ok and aktiv and anteckning like '%MODELLROLLER.md%';
    test := 'deepseek och xiaomi_mimo finns: OpenAI-format, API-nyckel, personuppgifter_ok false, roll i anteckningen';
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
    if exists (select 1 from zeus_workspaces w where w.slug = 'zeus'
               and not (w.tillatna_leverantorer @> array['deepseek', 'xiaomi_mimo'])) then
      msg := coalesce(msg || '; ', '') || 'inte tillåtna i zeus';
    end if;
    if exists (select 1 from zeus_workspaces w where w.slug <> 'zeus'
               and w.tillatna_leverantorer && array['deepseek', 'xiaomi_mimo']) then
      msg := coalesce(msg || '; ', '') || 'tillåtna i en annan arbetsyta än zeus (228: kunddata)';
    end if;
    perform set_config('zeus.secret_fn', '1', true);
    foreach k in array array['deepseek', 'xiaomi_mimo', 'qodo'] loop
      begin
        insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4)
        values (gen_random_uuid(), ws, k, 'självtest 225', gen_random_uuid(), 'xxxx');
      exception when others then msg := coalesce(msg || '; ', '') || k || ': ' || sqlerrm;
      end;
    end loop;
    test := 'nycklar för deepseek, xiaomi_mimo och qodo kan sparas; leverantörerna bara i arbetsytan zeus (228)';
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

    -- 7. 228 (kunddata): inte ens med en aktiv, fungerande nyckel i projekt blir de anropbara för byggordrar.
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
      if zeus_modell_anropbar('deepseek', 'deepseek-flash') then msg := 'deepseek-flash är anropbar för byggordrar'; end if;
      if zeus_modell_anropbar('xiaomi_mimo', 'mimo-v2.6-pro') then
        msg := coalesce(msg || '; ', '') || 'mimo-v2.6-pro är anropbar för byggordrar';
      end if;
    end if;
    test := 'med en aktiv nyckel i projekt är ingen av dem anropbar för byggordrar (228: kunddata)';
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
  r jsonb; ide uuid; p uuid; o uuid; pws uuid; msg text; k text; v record; x uuid;
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5));
begin
  begin
    -- 1. Ingen leverantör har kvar personuppgifter_ok = false, och varje anteckning har beslutsraden. Bara det: en
    --    anteckning är information som ägaren får redigera, och en redigering ska inte ge rött.
    msg := null;
    ok := not exists (select 1 from zeus_providers where not personuppgifter_ok and id not in ('deepseek', 'xiaomi_mimo'));
    if not ok then
      msg := 'personuppgifter_ok är false för: ' || (select string_agg(id, ', ' order by id) from zeus_providers
                                                      where not personuppgifter_ok and id not in ('deepseek', 'xiaomi_mimo'));
    end if;
    -- DeepSeek och MiMo: false tills den nya växeln är driftsatt (den gamla läser kolumnen).
    if exists (select 1 from zeus_providers where id in ('deepseek', 'xiaomi_mimo') and personuppgifter_ok) then
      msg := coalesce(msg || '; ', '') || 'personuppgifter_ok är true för deepseek eller xiaomi_mimo (öppnar den driftsatta växeln)';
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
    test := 'alla leverantörer utom deepseek och xiaomi_mimo: personuppgifter_ok = true; beslutsraden i varje anteckning (Tobias 2026-11-05)';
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

    -- 3. En testorder med aktiva nycklar, även för deepseek och xiaomi_mimo i projekt: ingen av dem blir byggare eller
    --    granskare (kunddata, 228), valet är anropbart och ordern väntar inte på ett modellval.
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
    elsif v.bygg_leverantor in ('deepseek', 'xiaomi_mimo') or v.granskare_leverantor in ('deepseek', 'xiaomi_mimo') then
      msg := 'kunddata: ' || v.bygg_leverantor || ' som byggare, ' || v.granskare_leverantor || ' som granskare';
    elsif v.bygg_leverantor = v.granskare_leverantor then
      msg := 'byggaren och granskaren är samma leverantör';
    elsif not (zeus_modell_anropbar(v.bygg_leverantor, v.bygg_modell) and zeus_modell_anropbar(v.granskare_leverantor, v.granskare_modell)) then
      msg := 'orderns val är inte anropbart: molnets urval (zeus_moln_nasta_bygge) skulle aldrig ta den';
    elsif exists (select 1 from agent_events where event_type = 'byggorder_modellval_saknas' and data ->> 'order' = o::text) then
      msg := 'ordern fick byggorder_modellval_saknas';
    end if;
    test := 'testorder med aktiva nycklar (även deepseek och mimo i projekt): ingen av dem väljs (kunddata), valet är anropbart och ordern väntar inte';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. Samma order med DeepSeek först i klassen (som efter Sätt först): DeepSeek väljs ändå inte.
    msg := null;
    update zeus_routing set ordning = ordning + 100
     where klass = 'koda-liten' and not (provider = 'deepseek' and model = 'deepseek-flash');
    update zeus_routing set ordning = 1 where klass = 'koda-liten' and provider = 'deepseek' and model = 'deepseek-flash';
    perform zeus_byggorder_valj_auto(o);
    select * into v from zeus_byggorder where id = o;
    if v.bygg_modell is null or v.granskare_modell is null then
      msg := 'ordern fick inget val';
    elsif v.bygg_leverantor in ('deepseek', 'xiaomi_mimo') or v.granskare_leverantor in ('deepseek', 'xiaomi_mimo') then
      msg := 'kunddata: ' || v.bygg_leverantor || ' som byggare, ' || v.granskare_leverantor || ' som granskare';
    elsif v.granskare_leverantor = v.bygg_leverantor then
      msg := 'byggaren och granskaren är samma leverantör';
    elsif not (zeus_modell_anropbar(v.bygg_leverantor, v.bygg_modell) and zeus_modell_anropbar(v.granskare_leverantor, v.granskare_modell)) then
      msg := 'orderns val är inte anropbart';
    elsif exists (select 1 from agent_events where event_type = 'byggorder_modellval_saknas' and data ->> 'order' = o::text) then
      msg := 'ordern fick byggorder_modellval_saknas';
    end if;
    test := 'med DeepSeek först i koda-liten väljs ändå ingen av dem för en byggorder (kunddata), och ordern får ett val';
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

    -- 6. Datakategorin (standardnej): ett nytt uppdrag är kund; bara zeus_uppdrag_intern_kod märker intern kod, och
    --    bara utan projekt, styrelseprojekt, schema, råd och kundkällor; ingen arbetsyta utom zeus får DeepSeek eller MiMo.
    msg := null;
    if has_function_privilege('authenticated', 'zeus_uppdrag_intern_kod(uuid,text)', 'execute')
       or has_function_privilege('anon', 'zeus_uppdrag_intern_kod(uuid,text)', 'execute') then
      msg := 'authenticated eller anon får anropa zeus_uppdrag_intern_kod';
    end if;
    perform set_config('request.jwt.claims', '', true);
    insert into agent_tasks (goal, workspace_id) values ('självtest 228 intern kod', (select id from zeus_workspaces where slug = 'zeus'))
    returning id into x;
    if (select datakategori from agent_tasks where id = x) <> 'kund' then msg := coalesce(msg || '; ', '') || 'standardvärdet är inte kund'; end if;
    begin
      update agent_tasks set datakategori = 'intern_kod' where id = x;
      msg := coalesce(msg || '; ', '') || 'intern_kod sattes direkt';
    exception when others then
      if sqlerrm not like 'zeus_spärr: bara zeus_uppdrag_intern_kod%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    begin
      perform zeus_uppdrag_intern_kod(x, 'Carneteg/annat-repo');
      msg := coalesce(msg || '; ', '') || 'ett annat repo godtogs';
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_uppdrag_intern_kod(x, 'Carneteg/Project-Zeus');
      msg := coalesce(msg || '; ', '') || 'ägarens inloggning (authenticated) märkte intern kod';
    exception when others then null;
    end;
    begin
      perform set_config('zeus.datakategori_fn', '1', true);
      update agent_tasks set datakategori = 'intern_kod' where id = x;
      msg := coalesce(msg || '; ', '') || 'authenticated satte intern_kod med flaggan';
    exception when others then null;
    end;
    perform set_config('zeus.datakategori_fn', '', true);
    perform set_config('request.jwt.claims', '', true);
    for k in select unnest(array['projekt_id', 'board_project_id', 'schedule_id', 'rad_id', 'source:board', 'source:ide_underlag',
                                 'source:stripe', 'goal:[UTSKICK]', 'goal:[IDÉBEVAKNING]', 'goal:[STYRELSE]', 'workspace:projekt']) loop
      if zeus_datakategori_hinder(jsonb_populate_record((select t from agent_tasks t where t.id = x),
           case when k like 'source:%' then jsonb_build_object('source', split_part(k, ':', 2))
                when k like 'goal:%' then jsonb_build_object('goal', split_part(k, ':', 2) || ' självtest')
                when k like 'workspace:%' then jsonb_build_object('workspace_id', (select id from zeus_workspaces where slug = 'projekt'))
                else jsonb_build_object(k, gen_random_uuid()) end)) is null then
        msg := coalesce(msg || '; ', '') || 'intern kod godtogs med ' || k;
      end if;
    end loop;
    perform zeus_uppdrag_intern_kod(x, 'Carneteg/Project-Zeus');
    if (select datakategori from agent_tasks where id = x) <> 'intern_kod' then msg := coalesce(msg || '; ', '') || 'ett giltigt uppdrag märktes inte'; end if;
    begin
      perform set_config('zeus.projekt_fn', '1', true);
      update agent_tasks set projekt_id = p where id = x;
      msg := coalesce(msg || '; ', '') || 'ett intern-kod-uppdrag fick projekt_id';
    exception when others then
      if sqlerrm not like 'zeus_spärr: uppdraget kan inte vara intern kod%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    perform set_config('zeus.projekt_fn', '', true);
    begin
      update zeus_workspaces set tillatna_leverantorer = tillatna_leverantorer || array['xiaomi_mimo'] where slug = 'projekt';
      msg := coalesce(msg || '; ', '') || 'xiaomi_mimo godtogs i projekt';
    exception when check_violation then null;
    end;
    test := 'datakategori: standard kund, bara zeus_uppdrag_intern_kod märker intern kod och aldrig med projekt eller kundkälla; deepseek och mimo bara i zeus';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $$;
revoke all on function zeus_selftest_personuppgifter_228() from public, anon, authenticated, service_role;
