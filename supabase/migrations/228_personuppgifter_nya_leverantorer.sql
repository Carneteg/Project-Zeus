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
-- 4. Kunddata (Tobias 2026-11-05: ingår inte i beslutet), standardnej. DeepSeek och MiMo bara för Zeus egen cell
--    (zeus_projekt_infra.sjalv, exakt Carneteg/Project-Zeus), som saknar kunddata. agent_tasks.datakategori är 'kund'
--    som standard; 'intern_kod' sätts bara ur ursprunget (uppdraget i cellen och en cellorder som pekar på det), av en
--    trigger på zeus_byggorder.task_id som aldrig stoppar bygget. Check på zeus_workspaces: de två bara i arbetsytan
--    zeus. Växeln släpper bara igenom dem för intern kod i cellen (KUNDDATA_VILLKOR, cellen uppslagen av växeln).
--    Arbetaren kör aldrig intern kod (claim_next_task_ws och claim_specific_task_ws lämnar inte ut den); cellen byggs
--    av zeus-sjalvbygge.yml. Ägarens val och dispatch får ett smalt undantag för cellen (zeus_modell_anropbar_cell).
--    Cellens rad i zeus_projekt_infra är låst, och cellen är bunden till board_projects.slug = 'project-zeus' (krävs i
--    zeus_ar_egen_cell; slugen ändras aldrig och ges aldrig till ett annat projekt). Bara ett uppdrag som väntar
--    (pending) märks som intern kod. Växelns anroparnamn (exekverare) är ett påstående; skyddet vilar på bindningen
--    intern_kod + status + cellorder i databasen.
--    personuppgifter_ok förblir false för de två, eftersom den driftsatta växeln läser kolumnen.
--    DRIFTORDNING: växeln driftsätts om först, sedan 228.
-- 5. zeus_selftest_personuppgifter_228(): flaggan och beslutsraden, las-stor oförändrad (bara Vertex EU, 223), en
--    testorder med aktiva nycklar där ingen av de två väljs, anteckningsfunktionen, datakategorin i självbyggets väg och
--    att inget utanför den vägen (kundtext utan markörer, Polymorphic, Mingle, Aurefold) blir intern kod, ägarens val
--    för cellen och cellens bindning till slugen project-zeus (9/9).
--
-- Klassen las-stor (223) ändras inte: där gäller fortfarande bara Vertex AI i EU. Inga data raderas. Kör efter 225
-- och 226.

-- Spärr (granskningen av #546, P3): 228 bygger in cellundantaget i 226:s zeus_byggorder_byggare och läser 225:s
-- leverantörer. Saknas de avbryts migrationen här, innan något ändras, med ett tydligt fel.
do $$
begin
  if to_regprocedure('zeus_byggorder_byggare(uuid)') is null or to_regprocedure('zeus_moln_bygge_start(uuid,bigint)') is null
     or to_regprocedure('zeus_byggorder_valj_modell(uuid,text,text,text,text,text,text)') is null then
    raise exception '228 kräver 226 (zeus_byggorder_byggare, zeus_moln_bygge_start och zeus_byggorder_valj_modell saknas): kör 226 först';
  end if;
  if not exists (select 1 from zeus_providers where id = 'deepseek') or not exists (select 1 from zeus_providers where id = 'xiaomi_mimo') then
    raise exception '228 kräver 225 (leverantörerna deepseek och xiaomi_mimo saknas): kör 225 först';
  end if;
  -- Granskningen av #546 (P2, ordningen 228/230): Zeus egen cell måste vara projektet project-zeus innan 228
  -- (eller 230, samma prov) installerar slugspärren. Pekar en infrarad med sjalv på ett projekt med en annan slug
  -- (döpt om före spärren) avbryts migrationen här, innan något ändras.
  if exists (select 1 from zeus_projekt_infra i
              where i.sjalv
                and not exists (select 1 from board_projects p where p.id = i.project_id and p.slug = 'project-zeus')) then
    raise exception '228: Zeus egen cell (zeus_projekt_infra.sjalv) pekar på ett projekt utan slugen project-zeus; rätta slugen först';
  end if;
end $$;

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

-- Zeus egen cell (211): projektet med board_projects.slug = 'project-zeus' vars infrarad har sjalv = true och exakt
-- repot Carneteg/Project-Zeus. Cellen har inga kunddata; den är det enda projekt vars uppdrag får vara intern kod
-- (Tobias 2026-11-05). Granskningen av #546 (P2-1): slugen krävs här också, inte bara när sjalv sätts, och
-- zeus_board_projects_cell_slug_guard nedan nekar att slugen ändras eller tas av ett annat projekt.
-- Driftordningen mellan 228 och 230 är fri: 230 definierar funktionen och slugspärren (zeus_board_projects_cell_slug_guard)
-- med exakt samma kroppar, och båda avbryter överst om en infrarad med sjalv pekar på ett projekt utan slugen. Den
-- version som körs sist kräver alltid slugen, och omdöpningen nekas från den första av dem. tests/test_contracts.py
-- prövar att kropparna är identiska; tests/db/ordning_228_230.sh kör 230 utan 228.
create or replace function zeus_ar_egen_cell(p_projekt uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select p_projekt is not null
     and exists (select 1 from board_projects p where p.id = p_projekt and p.slug = 'project-zeus')
     and exists (select 1 from zeus_projekt_infra i
                  where i.project_id = p_projekt and i.sjalv and i.repo = 'Carneteg/Project-Zeus')
$$;
revoke all on function zeus_ar_egen_cell(uuid) from public, anon, authenticated, service_role;

-- Växelns uppslag (rpc): en egen funktion för service_role, så att en senare migration som ersätter eller stänger
-- zeus_ar_egen_cell (230 gör det, med samma innebörd) inte tar bort växelns väg. service_role läser inte
-- zeus_projekt_infra direkt (139).
create or replace function zeus_vaxel_egen_cell(p_projekt uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select zeus_ar_egen_cell(p_projekt)
$$;
revoke all on function zeus_vaxel_egen_cell(uuid) from public, anon, authenticated;
grant execute on function zeus_vaxel_egen_cell(uuid) to service_role;

-- Varför ett uppdrag inte får vara intern kod, eller null. Rätten kommer bara ur uppdragets ursprung, aldrig ur fritext:
-- uppdraget hör till Zeus egen cell (zeus_ar_egen_cell, slås upp i zeus_projekt_infra) och en byggorder i cellen pekar
-- på det (zeus_byggorder.task_id, som självbyggets väg sätter i samma transaktion som uppdraget skapas). Målet prövas
-- bara som ett extra nej.
create or replace function zeus_datakategori_hinder(t agent_tasks)
returns text language sql stable security definer set search_path = public as $$
  select case
    when t.projekt_id is null then 'uppdraget har inget självbyggets ursprung (inget projekt)'
    when not zeus_ar_egen_cell(t.projekt_id) then 'uppdraget hör till ett annat projekt än Zeus egen cell'
    when not exists (select 1 from zeus_byggorder o where o.task_id = t.id and o.project_id = t.projekt_id)
      then 'ingen byggorder i Zeus egen cell pekar på uppdraget'
    when coalesce((select w.slug from zeus_workspaces w where w.id = t.workspace_id), '') not in ('zeus', 'projekt')
      then 'Zeus egen cell körs bara i arbetsytan zeus eller projekt'
    when t.projekt_typ is distinct from 'bygg' then 'uppdraget är inte ett bygguppdrag'
    when t.board_project_id is not null then 'uppdraget har board_project_id'
    when t.schedule_id is not null then 'uppdraget har schedule_id'
    when t.rad_id is not null then 'uppdraget hör till rådet (rad_id)'
    when t.source is distinct from 'projekt' then 'uppdraget kommer inte från självbyggets väg (source ' || coalesce(t.source, 'saknas') || ')'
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
         or zeus_request_role() in ('authenticated', 'anon') or current_setting('role') in ('authenticated', 'anon') then
        raise exception 'zeus_spärr: bara zeus_uppdrag_intern_kod märker ett uppdrag som intern kod';
      end if;
    end if;
    v_hinder := zeus_datakategori_hinder(new);
    if v_hinder is not null then
      raise exception 'zeus_spärr: uppdraget kan inte vara intern kod: %', v_hinder;
    end if;
    -- Granskningen av #546 (P3): bara ett uppdrag som ännu inte har hämtats (pending) blir intern kod, så att ett
    -- uppdrag som redan körs, är klart eller avbrutet aldrig får DeepSeek eller MiMo i efterhand.
    if (tg_op = 'INSERT' or old.datakategori is distinct from 'intern_kod') and new.status is distinct from 'pending' then
      raise exception 'zeus_spärr: bara ett uppdrag med status pending märks som intern kod (status %)', coalesce(new.status::text, 'saknas');
    end if;
  end if;
  return new;
end $$;
revoke all on function zeus_datakategori_guard() from public, anon, authenticated, service_role;
drop trigger if exists zeus_datakategori_guard on agent_tasks;
create trigger zeus_datakategori_guard before insert or update on agent_tasks
  for each row execute function zeus_datakategori_guard();

-- Märkningen, utan rollprov (bara för funktionerna nedan; ingen roll får anropa den).
create or replace function zeus_markera_intern_kod(p_task uuid)
returns void language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks;
  v_hinder text;
begin
  select * into t from agent_tasks where id = p_task for update;
  if t.id is null then raise exception 'zeus_spärr: uppdraget finns inte'; end if;
  v_hinder := zeus_datakategori_hinder(t);
  if v_hinder is not null then
    raise exception 'zeus_spärr: uppdraget kan inte vara intern kod: %', v_hinder;
  end if;
  if t.status is distinct from 'pending' and t.datakategori is distinct from 'intern_kod' then
    raise exception 'zeus_spärr: bara ett uppdrag med status pending märks som intern kod (status %)', coalesce(t.status::text, 'saknas');
  end if;
  perform set_config('zeus.datakategori_fn', '1', true);
  update agent_tasks set datakategori = 'intern_kod' where id = p_task;
  perform set_config('zeus.datakategori_fn', '', true);
end $$;
revoke all on function zeus_markera_intern_kod(uuid) from public, anon, authenticated, service_role;

-- Märker ett av självbyggets uppdrag i Zeus egen cell som intern kod. Bara service_role och SQL. Repot tas aldrig från
-- anroparen: rätten prövas i zeus_datakategori_hinder ur uppdragets ursprung.
drop function if exists zeus_uppdrag_intern_kod(uuid, text);
create or replace function zeus_uppdrag_intern_kod(p_task uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus märker ett uppdrag som intern kod';
  end if;
  perform zeus_markera_intern_kod(p_task);
end $$;
revoke all on function zeus_uppdrag_intern_kod(uuid) from public, anon, authenticated;
grant execute on function zeus_uppdrag_intern_kod(uuid) to service_role;

-- Självbyggets uppdrag märks när självbyggets väg kopplar det till en byggorder i cellen: zeus_byggorder_uppdrag (188,
-- anropad av zeus_moln_begar_bygge_intern i 212) skapar uppdraget och sätter zeus_byggorder.task_id i samma
-- transaktion. En trigger på den kopplingen i stället för en kopia av funktionerna, så att ingen annan PR:s kedja
-- ändras och varje väg som kopplar ett uppdrag till en cellorder täcks. Märkningen kastar aldrig: nekas den står
-- uppdraget kvar som kund, orsaken loggas (agent_events datakategori_ej_markerad) och bygget fortsätter.
drop trigger if exists zeus_datakategori_markera_sjalvbygge on agent_tasks;
drop function if exists zeus_datakategori_markera_sjalvbygge();
create or replace function zeus_datakategori_markera_cellorder()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_orsak text;
begin
  -- Granskningen av #546 (P3): en cellorder som raderas eller pekas om lämnar sitt gamla uppdrag; det blir kund igen
  -- om ingen annan cellorder pekar på det.
  if tg_op in ('UPDATE', 'DELETE') and old.task_id is not null
     and (tg_op = 'DELETE' or new.task_id is distinct from old.task_id)
     and not exists (select 1 from zeus_byggorder o where o.task_id = old.task_id
                       and (tg_op = 'DELETE' or o.id <> old.id) and zeus_ar_egen_cell(o.project_id)) then
    update agent_tasks set datakategori = 'kund' where id = old.task_id and datakategori = 'intern_kod';
  end if;
  if tg_op = 'DELETE' or new.task_id is null or not zeus_ar_egen_cell(new.project_id) then
    return null;  -- ett annat projekt (Polymorphic, Mingle, Aurefold ...): uppdraget förblir kund
  end if;
  begin
    perform zeus_markera_intern_kod(new.task_id);
  exception when others then
    v_orsak := left(sqlerrm, 300);
    -- Loggen får aldrig stoppa bygget heller.
    begin
      insert into agent_events (task_id, event_type, data)
      values (new.task_id, 'datakategori_ej_markerad', jsonb_build_object('order', new.id, 'orsak', v_orsak));
    exception when others then null;
    end;
  end;
  return null;
end $$;
revoke all on function zeus_datakategori_markera_cellorder() from public, anon, authenticated, service_role;
drop trigger if exists zeus_datakategori_markera_cellorder on zeus_byggorder;
create trigger zeus_datakategori_markera_cellorder after insert or update of task_id or delete on zeus_byggorder
  for each row execute function zeus_datakategori_markera_cellorder();

-- Granskningen av #546 (P3): Zeus egen cell är bunden till board_projects.slug = 'project-zeus'. sjalv kan bara vara
-- sant för det projektet, raden med sjalv flyttas aldrig till ett annat projekt och tas aldrig bort (repo och slug
-- låser redan zeus_projekt_infra_sjalv_repo). sjalv får stängas av (211:s och 215:s självtester gör det); cellen är
-- då ingen cell, vilket bara nekar mer.
create or replace function zeus_projekt_infra_sjalv_guard()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op in ('UPDATE', 'DELETE') and old.sjalv then
    if tg_op = 'DELETE' then
      raise exception 'zeus_spärr: raden för Zeus egen cell tas aldrig bort';
    end if;
    if new.project_id is distinct from old.project_id then
      raise exception 'zeus_spärr: Zeus egen cell flyttas aldrig till ett annat projekt';
    end if;
  end if;
  if tg_op in ('INSERT', 'UPDATE') and new.sjalv
     and not exists (select 1 from board_projects p where p.id = new.project_id and p.slug = 'project-zeus') then
    raise exception 'zeus_spärr: bara projektet project-zeus kan vara Zeus egen cell';
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end $$;
revoke all on function zeus_projekt_infra_sjalv_guard() from public, anon, authenticated, service_role;
drop trigger if exists zeus_projekt_infra_sjalv_guard on zeus_projekt_infra;
create trigger zeus_projekt_infra_sjalv_guard before insert or update or delete on zeus_projekt_infra
  for each row execute function zeus_projekt_infra_sjalv_guard();

-- Granskningen av #546 (P2-1): slugen project-zeus är cellens, för alltid. Projektet med slugen behåller den och tas
-- aldrig bort (oavsett om sjalv just då är på, så att en avstängd cell inte kan döpas om och slugen ges till ett
-- annat projekt), och inget annat projekt får slugen medan en infrarad med sjalv finns. Före triggern prövades
-- bara infraraden: update board_projects set slug = 'kundprojekt' where slug = 'project-zeus' gick igenom och cellen
-- behöll DeepSeek och MiMo. Nu nekas omdöpningen här, och zeus_ar_egen_cell kräver dessutom slugen.
create or replace function zeus_board_projects_cell_slug_guard()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op in ('UPDATE', 'DELETE') and old.slug = 'project-zeus' then
    if tg_op = 'DELETE' then
      raise exception 'zeus_spärr: projektet project-zeus (Zeus egen cell) tas aldrig bort';
    end if;
    if new.slug is distinct from old.slug then
      raise exception 'zeus_spärr: slugen för Zeus egen cell (project-zeus) ändras aldrig';
    end if;
  end if;
  if tg_op in ('INSERT', 'UPDATE') and new.slug = 'project-zeus'
     and (tg_op = 'INSERT' or old.slug is distinct from new.slug)
     and exists (select 1 from zeus_projekt_infra i where i.sjalv and i.project_id is distinct from new.id) then
    raise exception 'zeus_spärr: slugen project-zeus hör till Zeus egen cell och ges aldrig till ett annat projekt';
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end $$;
revoke all on function zeus_board_projects_cell_slug_guard() from public, anon, authenticated, service_role;
drop trigger if exists zeus_board_projects_cell_slug_guard on board_projects;
create trigger zeus_board_projects_cell_slug_guard before insert or update of slug or delete on board_projects
  for each row execute function zeus_board_projects_cell_slug_guard();
-- Granskningen av #546 (P3): truncate kör inga radtriggrar, så spärrarna ovan och på agent_tasks gäller inte för den.
-- Ingen app-roll behöver truncate (ingen kod använder det); en ren behörighetsminskning.
revoke truncate on board_projects, agent_tasks from anon, authenticated, service_role;

-- ================================================================ 1c. arbetaren kör aldrig intern kod

-- Granskningens beslut (#546, P1): Zeus egen cell byggs av zeus-sjalvbygge.yml, aldrig av arbetaren. Arbetarens
-- hämtning (claim_next_task_ws och claim_specific_task_ws) ger därför aldrig ett intern-kod-uppdrag. Villkoret läggs in
-- i den version som är installerad (121 i drift, 131 i provkedjan), så att 228 inte skriver över en annan migrations
-- ändring. En senare migration som ersätter funktionerna måste behålla villkoret; självtestet fångar det.
do $$
declare
  f regprocedure;
  v_def text;
  ankare constant text := E'    and w.status = ''aktiv''\n';
begin
  foreach f in array array['claim_next_task_ws(uuid,text[])'::regprocedure, 'claim_specific_task_ws(uuid,text[],uuid)'::regprocedure] loop
    v_def := pg_get_functiondef(f);
    if position('t.datakategori <> ''intern_kod''' in v_def) > 0 then
      continue;
    end if;
    if position(ankare in v_def) = 0 then
      raise exception '228: ankaret saknas i %', f;
    end if;
    v_def := replace(v_def, ankare,
                     ankare || E'    -- 228: Zeus egen cell byggs aldrig av arbetaren (zeus-sjalvbygge.yml).\n'
                            || E'    and t.datakategori <> ''intern_kod''\n');
    execute v_def;
  end loop;
end $$;
revoke all on function claim_next_task_ws(uuid, text[]) from public, anon, authenticated;
revoke all on function claim_specific_task_ws(uuid, text[], uuid) from public, anon, authenticated;
grant execute on function claim_specific_task_ws(uuid, text[], uuid) to service_role;

-- ================================================================ 1d. ägarens val för Zeus egen cell

-- Ägarens överstyrning kräver att modellen finns bland de modeller Zeus bygger med. Trappan (227) och modellvalet
-- prövar zeus_modell_anropbar (arbetsytan projekt), så raderna gör dem bara valbara för Zeus egen cell.
insert into zeus_modell_formaga (provider, model, niva, vag, anteckning) values
  ('deepseek', 'deepseek-flash', 1, 'api', '228: bara Zeus egen cell (kunddata spärrat)'),
  ('xiaomi_mimo', 'mimo-v2.6-pro', 2, 'api', '228: bara Zeus egen cell (kunddata spärrat)')
on conflict (provider, model) do nothing;

-- Qodo (#546, High): ägaren ska kunna välja DeepSeek och MiMo för en order i Zeus egen cell. De finns bara i arbetsytan
-- zeus (nyckeln också), så modellvalets vanliga prov (arbetsytan projekt) nekar dem. Ett smalt undantag för en order:
-- den hör till Zeus egen cell, och har den ett uppdrag ska uppdraget vara märkt intern kod (Qodo: en order vars
-- uppdrag inte gick att märka får aldrig modellen). Saknar ordern uppdrag (det skapas först av självbyggets väg, som
-- märker det) godtas den här, och starten (zeus_moln_bygge_start) prövar igen med uppdraget på plats. Växeln kräver
-- alltid intern_kod. Andra projekt påverkas inte.
drop function if exists zeus_modell_valbar_cell(uuid, text, text, text);
drop function if exists zeus_modell_anropbar_cell(uuid, text, text);
create or replace function zeus_order_cellundantag(p_order uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from zeus_byggorder o
     where o.id = p_order and zeus_ar_egen_cell(o.project_id)
       and (o.task_id is null
            or exists (select 1 from agent_tasks t where t.id = o.task_id and t.datakategori = 'intern_kod')))
$$;
revoke all on function zeus_order_cellundantag(uuid) from public, anon, authenticated;

create or replace function zeus_modell_anropbar_cell(p_order uuid, p_provider text, p_model text)
returns boolean language sql stable security definer set search_path = public as $$
  select zeus_modell_anropbar(p_provider, p_model)
      or (zeus_order_cellundantag(p_order)
          and p_provider in ('deepseek', 'xiaomi_mimo')
          and coalesce(p_provider = any(zeus_vaxel_implementerade()), false)
          and exists (select 1 from zeus_providers pr where pr.id = p_provider and pr.aktiv)
          and exists (select 1 from zeus_model_prices_idag m
                       where m.provider = p_provider and m.model = p_model and m.aktiv is not false
                         and coalesce(m.tier, '') <> 'abonnemang'
                         and m.sek_per_mtok_in is not null and m.sek_per_mtok_out is not null)
          and exists (select 1 from zeus_workspaces w
                       where w.slug = 'zeus' and w.status = 'aktiv' and p_provider = any(w.tillatna_leverantorer))
          and exists (select 1 from zeus_secrets s join zeus_workspaces w on w.id = s.workspace_id
                       where w.slug = 'zeus' and s.kind = p_provider and s.aktiv
                         and s.status not in ('fel_nyckel', 'saldo_slut')))
$$;
revoke all on function zeus_modell_anropbar_cell(uuid, text, text) from public, anon, authenticated;

create or replace function zeus_modell_valbar_cell(p_order uuid, p_klass text, p_provider text, p_model text)
returns boolean language sql stable security definer set search_path = public as $$
  select zeus_modell_valbar(p_klass, p_provider, p_model)
      or (zeus_order_cellundantag(p_order)
          and exists (select 1 from zeus_routing r where r.klass = p_klass and r.provider = p_provider and r.model = p_model)
          and zeus_modell_anropbar_cell(p_order, p_provider, p_model))
$$;
revoke all on function zeus_modell_valbar_cell(uuid, text, text, text) from public, anon, authenticated;

-- Ägarvalet (zeus_byggorder_valj_modell) och den effektiva byggaren som dispatch och starten använder
-- (zeus_byggorder_byggare, 226) får undantaget för cellen. Prövningen byts i den installerade versionen.
do $$
declare
  v_def text;
begin
  v_def := pg_get_functiondef('zeus_byggorder_valj_modell(uuid,text,text,text,text,text,text)'::regprocedure);
  if position('zeus_modell_valbar_cell(' in v_def) = 0 then
    if position('if not zeus_modell_valbar(p_klass, p_bygg_leverantor, p_bygg_modell) then' in v_def) = 0 then
      raise exception '228: ankaret saknas i zeus_byggorder_valj_modell';
    end if;
    execute replace(v_def, 'if not zeus_modell_valbar(p_klass, p_bygg_leverantor, p_bygg_modell) then',
                    'if not zeus_modell_valbar_cell(o.id, p_klass, p_bygg_leverantor, p_bygg_modell) then  -- 228: Zeus egen cell');
  end if;
  v_def := pg_get_functiondef('zeus_byggorder_byggare(uuid)'::regprocedure);
  if position('zeus_modell_valbar_cell(' in v_def) = 0 then
    if position('or not zeus_modell_anropbar(o.bygg_leverantor, o.bygg_modell)' in v_def) = 0
       or position('zeus_modell_valbar(v_klass, v_lev, v_mod)' in v_def) = 0 then
      raise exception '228: ankaret saknas i zeus_byggorder_byggare';
    end if;
    v_def := replace(v_def, 'or not zeus_modell_anropbar(o.bygg_leverantor, o.bygg_modell)',
                     'or not zeus_modell_anropbar_cell(o.id, o.bygg_leverantor, o.bygg_modell)');
    v_def := replace(v_def, 'zeus_modell_valbar(v_klass, v_lev, v_mod)', 'zeus_modell_valbar_cell(o.id, v_klass, v_lev, v_mod)');
    execute v_def;
  end if;
end $$;
revoke all on function zeus_byggorder_byggare(uuid) from public, anon, authenticated;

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
  r jsonb; ide uuid; p uuid; o uuid; pws uuid; msg text; k text; v record; x uuid; y uuid; egen uuid; poly uuid; v_order uuid;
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
    begin
      update zeus_workspaces set tillatna_leverantorer = tillatna_leverantorer || array['xiaomi_mimo'] where slug = 'projekt';
      msg := coalesce(msg || '; ', '') || 'xiaomi_mimo godtogs i projekt';
    exception when check_violation then null;
    end;
    test := 'datakategori: bara självbyggets väg i Zeus egen cell ger intern kod; varje avvikande fält, direkt skrivning och fel roll nekas; deepseek och mimo bara i zeus';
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

    -- 8. Ägarens val för Zeus egen cell (Qodo #546, High): med nyckeln i arbetsytan zeus kan ägaren välja DeepSeek för
    --    cellens order; den effektiva byggaren och dispatch godtar valet, och uppdraget är intern kod. Polymorphic nekas.
    msg := null;
    perform set_config('zeus.secret_fn', '1', true);
    foreach k in array array['deepseek', 'xiaomi_mimo'] loop
      insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
      values (gen_random_uuid(), (select id from zeus_workspaces where slug = 'zeus'), k, 'självtest 228 cell', gen_random_uuid(), 'cell', 'fungerar');
    end loop;
    perform set_config('zeus.secret_fn', '', true);
    if zeus_modell_anropbar('deepseek', 'deepseek-flash') then msg := 'deepseek är anropbar för vanliga byggordrar'; end if;
    if not zeus_modell_anropbar_cell(o, 'deepseek', 'deepseek-flash') then msg := coalesce(msg || '; ', '') || 'deepseek är inte anropbar för cellen'; end if;
    if zeus_modell_anropbar_cell(poly, 'deepseek', 'deepseek-flash') or zeus_modell_valbar_cell(poly, 'koda-liten', 'deepseek', 'deepseek-flash') then
      msg := coalesce(msg || '; ', '') || 'deepseek är anropbar eller valbar för Polymorphic';
    end if;
    -- Även en Polymorphic-order utan uppdrag (som cellens order innan självbyggets väg skapat uppdraget).
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek)
    select b.plan_id, b.project_id, 15, 'Polymorphic utan uppdrag', 'Självtest 228: Polymorphic utan uppdrag', array['a'], array['a'], 5
      from zeus_byggorder b where b.id = poly
    returning id into v_order;
    perform set_config('zeus.byggorder_fn', '', true);
    if zeus_modell_anropbar_cell(v_order, 'deepseek', 'deepseek-flash') or zeus_modell_valbar_cell(v_order, 'koda-liten', 'deepseek', 'deepseek-flash') then
      msg := coalesce(msg || '; ', '') || 'deepseek är anropbar eller valbar för en Polymorphic-order utan uppdrag';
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
    -- Qodo (#546): en cellorder vars uppdrag inte är märkt intern kod (märkningen misslyckades) får aldrig modellen,
    -- varken i ägarvalet, den effektiva byggaren eller dispatch.
    y := (select task_id from zeus_byggorder where id = o);
    update agent_tasks set datakategori = 'kund' where id = y;
    if zeus_modell_anropbar_cell(o, 'deepseek', 'deepseek-flash') or zeus_modell_valbar_cell(o, 'koda-liten', 'deepseek', 'deepseek-flash') then
      msg := coalesce(msg || '; ', '') || 'en cellorder med ett kunduppdrag godtog DeepSeek';
    end if;
    if (zeus_byggorder_byggare(o) ->> 'leverantor') is not distinct from 'deepseek' then
      msg := coalesce(msg || '; ', '') || 'den effektiva byggaren blev DeepSeek för ett kunduppdrag';
    end if;
    update zeus_installningar set varde = 'true' where nyckel in ('bygge.molnet', 'sjalvbygge.pa');
    if zeus_moln_nasta_bygge() is not distinct from o then
      msg := coalesce(msg || '; ', '') || 'dispatch valde cellordern med DeepSeek för ett kunduppdrag';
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
    -- Zeus val av modell (zeus_byggorder_valj_modell): cellen godtar DeepSeek, Polymorphic nekas.
    begin
      perform zeus_byggorder_valj_modell(poly, 'koda-liten', 'deepseek', 'deepseek-flash', 'anthropic', 'claude-sonnet-5-5',
                                         'Självtest 228: Polymorphic får aldrig DeepSeek.');
      msg := coalesce(msg || '; ', '') || 'Polymorphic fick DeepSeek';
    exception when others then
      if sqlerrm not like 'zeus_spärr: byggaren deepseek/deepseek-flash%' then msg := coalesce(msg || '; ', '') || 'Polymorphic: ' || sqlerrm; end if;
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
    test := 'Zeus egen cell: ägarens val av DeepSeek godtas och når dispatch; Polymorphic nekas; arbetaren hämtar aldrig intern kod; cellens rad låst; omkopplad order ger kund';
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
