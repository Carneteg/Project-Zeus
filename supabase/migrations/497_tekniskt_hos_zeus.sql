-- 497 (#1720, Tobias 2026-12-22 "ja till 1720"): tekniska ärenden stannar hos Zeus, Claude och Codex, och varje fråga
-- till ägaren säger vad som har hänt, vad det påverkar, vad Zeus rekommenderar och vad ett ja gör.
-- Bakgrund: 66 kort "Utredning behöver ditt beslut" på 45 dagar, där ett ja uttryckligen inte startade något. Sex
-- tekniska ärenden låg hos ägaren, tre av dem bara för att 48 timmar hade gått.
--
-- Vad som blir ägarens efter 497: nyckel, konto eller saldo hos en leverantör, budget över taket, fler än tre
-- granskningsrundor (ägarens egen regel) och de frågor som andra migrationer ställer med ett ja som startar något.
-- Vad som inte längre blir ägarens: att tid har gått (475, 476), att en utredning inte löste felet eller föreslog en
-- "riktning" (261, 269), styrflaggor från granskaren (472, 475), molnkörningar utan kvitto (315), projekt som står
-- still (339) och frågan om nästa steg när ett ja inte kan verkställas (208).
--
-- Tekniska ärenden får en mottagare (claude, sedan codex, sedan claude) och 475:s 48 timmar för varje. Varje byte
-- loggas som tekniskt_arende_497. Ett styrärende (granskarens stopp) utreds aldrig av en modell: det som stoppades är
-- fortfarande stoppat. Nödstopp, budgettak, nycklar, drift-ja och skyddad merge ändras inte.
--
-- Källorna till de ändrade funktionerna sparas i zeus_kalla_497 och återställs av
-- supabase/rollback/497_tekniskt_hos_zeus.sql. Kör hela filen i en transaktion.

do $sparr497$
begin
  if to_regclass('public.zeus_kalla_497') is not null then
    raise exception '497: redan installerad';
  end if;
  if to_regprocedure('public.zeus_leveranssvep_475(uuid)') is null or to_regprocedure('public.zeus_notis_476(uuid,text,text)') is null
     or to_regprocedure('public.zeus_utredning_till_projektledare_426(uuid,text,text)') is null
     or to_regprocedure('public.zeus_styrflagga_472()') is null then
    raise exception '497 kräver 426, 472, 475 och 476';
  end if;
end $sparr497$;

create table public.zeus_kalla_497(fn text primary key, fore text not null, efter text not null);
alter table public.zeus_kalla_497 enable row level security;
revoke all on public.zeus_kalla_497 from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------- 1. nya funktioner

-- Granskarens stopp: får aldrig utredas och avfärdas av en modell.
create function public.zeus_styrarende_497(a zeus_arende) returns boolean
language sql immutable set search_path = public, pg_temp as $fn$
  select coalesce(a.kalla in ('styrflagga', 'governance_escalation') or a.underlag ->> 'felklass' = 'styrflagga'
    or concat_ws(' ', a.signatur, a.rubrik, a.beskrivning, a.underlag ->> 'flagga')
         ~* 'governance_escalation|\[GOVERNANCE_FLAG\]', false)
$fn$;

-- Ärendet gäller något bara ägaren kan göra: en nyckel, ett konto eller budgeten, eller något en assistent uttryckligen
-- har lagt på ägaren med texten "Behöver ägaren: <vad och varför>". Modellernas utredningar skriver aldrig den formen.
create function public.zeus_agarens_skal_497(a zeus_arende) returns boolean
language sql immutable set search_path = public, pg_temp as $fn$
  select coalesce(a.nasta_atgard ~ '^Behöver ägaren(: | \((261|335), (budget|nyckel|konto)\))', false)
$fn$;

-- Källor som bara gäller Zeus egen teknik. Ett ärende som någon har lagt på ägaren från en annan källa flyttas aldrig
-- automatiskt: det ligger kvar i ägarens lista.
create function public.zeus_teknisk_kalla_497(p_kalla text) returns boolean
language sql immutable set search_path = public, pg_temp as $fn$
  select coalesce(p_kalla in ('moln_okvitterad', 'stoppvakt', 'qa', 'projektslut_verifiering', 'projektslut_orderkvitto',
                              'styrflagga', 'governance_escalation', 'granskningshinder', 'merge_vakt', 'beteendevakt',
                              'felko', 'leveranskvitto', 'leveranskvitto_prov', 'overlamning', 'om_timeout', 'system_ci',
                              'samma_fel', 'rokprov', 'stoppad_del', 'byggplan_omforsok', 'baslinje_nekad',
                              'projektledare', 'agarko_sparr', 'svar_ej_verkstallt', 'agarkort_ofullstandigt', 'agarsvar'), false)
$fn$;

-- Ger ett tekniskt ärende en ny mottagare med 475:s frist. Returnerar mottagaren, eller null om inget ändrades.
create function public.zeus_teknisk_mottagare_497(p_arende uuid, p_skal text, p_atgard text default null, p_till text default null) returns text
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  a zeus_arende;
  v_till text;
  v_atgard text;
begin
  select * into a from zeus_arende where id = p_arende for update;
  if a.id is null or a.status not in ('oppen', 'pagar') then
    return null;
  end if;
  v_till := coalesce(p_till, case when a.ansvarig = 'claude' then 'codex' else 'claude' end);
  v_atgard := coalesce(nullif(btrim(p_atgard), ''),
    case when a.nasta_atgard ~ '\(475\)\.$|^Invänta ägarbeslut$|^Behöver ägaren' then 'Utred orsaken, rätta den och stäng ärendet.'
         else regexp_replace(a.nasta_atgard, '^(Claude|Codex) \(497\): .*? \| ', '') end);
  update zeus_arende
     set ansvarig = v_till, status = 'oppen', uppdaterad_at = now(), eskalerad_at_475 = null, om_sedan_476 = null,
         nasta_atgard = left(initcap(v_till) || ' (497): ' || p_skal || ' | ' || v_atgard, 1000)
   where id = a.id;
  insert into agent_events (event_type, data)
  values ('tekniskt_arende_497', jsonb_build_object('arende', a.id, 'project_id', a.project_id, 'kalla', a.kalla,
          'fran', a.ansvarig, 'till', v_till, 'skal', left(p_skal, 300), 'nasta_fore', left(a.nasta_atgard, 300)));
  return v_till;
end $fn$;

-- Ägarens egen merge får ett eget kort (bunt overlamning476:merge:<id>), skilt från frågan om en sista granskningsrunda.
create function public.zeus_agarens_merge_497(p_arende uuid) returns void
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  a zeus_arende;
  v_vad text;
begin
  select * into a from zeus_arende where id = p_arende and status in ('oppen', 'pagar') for update;
  if a.id is null or exists (select 1 from zeus_agarbeslut where bunt = 'overlamning476:merge:' || a.id) then
    return;
  end if;
  v_vad := case when a.pr_nummer is not null then 'PR #' || a.pr_nummer else 'arbetet ' || left(a.signatur, 80) end;
  if a.ansvarig = 'agaren' and zeus_agarens_skal_497(a) then
    perform zeus_utredning_agarfraga_269(a.id);  -- assistentens fråga får sitt kort innan texten byts
  end if;
  update zeus_agarbeslut set status = 'inaktuell', verkstalld_at = now(),
         resultat = 'Ändringen blev godkänd innan du svarade. Du får en ny fråga om att lägga in den.'
   where bunt = 'overlamning476:' || a.id and status = 'vantar';
  update zeus_arende set ansvarig = 'agaren', steg_476 = 3, om_sedan_476 = null, nasta_atgard = 'Invänta ägarbeslut', uppdaterad_at = now()
   where id = a.id;
  perform zeus_agarbeslut_skapa_v2(jsonb_build_object('typ', 'ovrigt', 'fragat_av', 'zeus', 'prioritet', 'hog',
    'kategori', 'riktning', 'bunt', 'overlamning476:merge:' || a.id,
    'rubrik', 'Lägg in en godkänd ändring: ' || v_vad,
    'forklaring', v_vad || ' är granskad och godkänd, men bara du får lägga in den.'
      || coalesce(' Den finns på https://github.com/Carneteg/Project-Zeus/pull/' || a.pr_nummer, ''),
    'rekommendation', 'Ja – lägg in ändringen på GitHub och svara sedan ja.',
    'risk', 'Bara den här ändringen står still. Inget i drift påverkas.',
    'alternativ', jsonb_build_array('Ja: jag har lagt in den', 'Nej: stäng ändringen'),
    'vid_ja', 'Zeus lägger arbetet hos Claude, som kontrollerar att ändringen är inlagd och stänger ärendet.',
    'vid_nej', 'Zeus lägger arbetet hos Claude, som stänger ändringen och skriver varför.'));
end $fn$;

-- 476: en överlämning som bara har blivit gammal går till nästa mottagare. Väntar den på ägarens egen merge
-- (scripts/inget_fastnar.py: "Invänta Tobias merge av DRIFT_JA") är den ägarens.
create function public.zeus_overlamning_tid_497(p_arende uuid) returns void
language plpgsql security definer set search_path = public, pg_temp as $fn$
begin
  if exists (select 1 from zeus_arende where id = p_arende and rubrik like 'Invänta Tobias%') then
    perform zeus_agarens_merge_497(p_arende);
    return;
  end if;
  if exists (select 1 from zeus_arende a where a.id = p_arende and a.ansvarig = 'agaren' and zeus_agarens_skal_497(a)) then
    return;  -- en assistent har lagt en fråga på ägaren
  end if;
  update zeus_arende set steg_476 = 3, uppdaterad_at = now()
   where id = p_arende and steg_476 < 3 and status in ('oppen', 'pagar');
  if found then
    perform zeus_teknisk_mottagare_497(p_arende, 'överlämningen har inte rört sig inom fristen',
      'Ta över arbetet: gör klart det, lämna det vidare med ny frist eller stäng det med skäl.');
  end if;
end $fn$;

-- Hindret som gör att ett ja på "Projektet har inget nästa steg" inte kan verkställas. null = ett ja fungerar.
create function public.zeus_nasta_steg_hinder_497(p_projekt uuid) returns text
language plpgsql stable security definer set search_path = public, pg_temp as $fn$
declare
  v text := zeus_nasta_plan_hinder(p_projekt);
begin
  if v like 'vantar:%' then
    return btrim(substr(v, 8));
  end if;
  if v is null and to_regclass('public.zeus_produktforslag') is not null
     and zeus_produktforslag_galler_433(p_projekt)
     and not exists (select 1 from zeus_produktforslag f where f.project_id = p_projekt and f.status = 'godkand') then
    return 'projektet saknar ett godkänt produktförslag, och utan det läggs ingen planering (433)';
  end if;
  return null;
end $fn$;

-- Signaturen för "ägaren sa ja men det gick inte att verkställa". Samma fråga ställs inte igen medan ärendet är öppet.
create function public.zeus_svar_signatur_497(p_projekt uuid, p_bunt text, p_rubrik text) returns text
language sql immutable set search_path = public, pg_temp as $fn$
  select 'svar497:' || md5(coalesce(p_projekt::text, '') || '|' || coalesce(p_bunt, '') || '|' || coalesce(p_rubrik, ''))
$fn$;

-- Ärendets id ur kortets bunt (utredning269:<id>, overlamning476:<id>).
create function public.zeus_kort_arende_497(p_bunt text) returns uuid
language sql immutable set search_path = public, pg_temp as $fn$
  select substring(p_bunt from ':([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})$')::uuid
$fn$;

-- Kortets sista kontroll före ägarens kö.
create function public.zeus_agarkort_kontroll_497() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  v_kontext text;
  v_brist text;
  v_atgard text;
  v_arende uuid;
begin
  if new.status is distinct from 'vantar' or new.svar is not null then
    return new;
  end if;
  get diagnostics v_kontext = pg_context;
  if zeus_agarko_i_sjalvtest_404(v_kontext) and v_kontext not like '%zeus_selftest_tekniskt_hos_zeus_497(%' then
    return new;
  end if;

  -- Utredningens frågor (269, 335) gäller här bara nyckel, konto, saldo eller budget. Texten säger det svaret gör
  -- (zeus_utredning_svar_497); 269:s och 335:s källor ändras inte.
  if new.bunt like 'utredning269:%' then
    if exists (select 1 from zeus_arende x where x.id = zeus_kort_arende_497(new.bunt) and x.nasta_atgard like 'Behöver ägaren: %') then
      new.rubrik := left('Zeus behöver din hjälp: ' || regexp_replace(new.rubrik, '^Utredning behöver ditt beslut: ', ''), 200);
      new.forklaring := (select left('Det här behöver du göra: ' || regexp_replace(x.nasta_atgard, '^Behöver ägaren: ', ''), 1000)
                           from zeus_arende x where x.id = zeus_kort_arende_497(new.bunt));
      new.rekommendation := 'Ja – gör det som står ovan och svara sedan ja. Svara nej om du inte vill.';
      new.vid_ja := 'Zeus lägger ärendet hos Claude, som fortsätter arbetet.';
      new.kategori := 'riktning';  -- nejet gäller assistentens fråga, inte ett tidigare budgetskäl
    elsif new.kategori = 'budget_over_mandat' then
      new.rubrik := left('Budgeten räcker inte: ' || regexp_replace(new.rubrik, '^Utredning behöver ditt beslut: ', ''), 200);
      new.forklaring := 'Zeus stoppade arbetet eftersom det gemensamma månadstaket är nått. Inga mer pengar används.';
      new.rekommendation := 'Nej – behåll taket och låt arbetet vänta. Vill du fortsätta nu: höj taket i Styrning först och svara sedan ja.';
      new.vid_ja := 'Zeus lägger ärendet hos Claude, som kör om arbetet inom det tak som gäller då. Svaret höjer inget tak.';
    elsif new.kategori = 'nyckel' then
      new.rubrik := left('En nyckel behövs: ' || regexp_replace(new.rubrik, '^Utredning behöver ditt beslut: ', ''), 200);
      new.forklaring := 'Zeus kan inte arbeta vidare eftersom en nyckel till en AI-leverantör saknas eller nekas.';
      new.rekommendation := 'Ja – öppna Nycklar, rätta eller lägg till nyckeln och svara sedan ja.';
      new.vid_ja := 'Zeus lägger ärendet hos Claude, som kontrollerar kopplingen och kör om det som stod still.';
    elsif new.forklaring like '%(402)%' or exists (select 1 from zeus_utredning u join agent_tasks t on t.id = u.task_id
            where u.arende_id = zeus_kort_arende_497(new.bunt) and t.error like '%insufficient_balance%') then
      new.rubrik := left('Saldot är slut hos en AI-leverantör: ' || regexp_replace(new.rubrik, '^Utredning behöver ditt beslut: ', ''), 200);
      new.forklaring := 'En AI-leverantör nekade Zeus arbete för att saldot är slut (402).';
      new.rekommendation := 'Ja – fyll på saldot hos leverantören eller pausa leverantören under Nycklar, och svara sedan ja.';
      new.vid_ja := 'Zeus lägger ärendet hos Claude, som kör om det som stod still.';
      -- Ärendet följer frågan, så att ingen vakt flyttar det medan den väntar.
      update zeus_arende set ansvarig = 'agaren', nasta_atgard = 'Behöver ägaren (335, konto): saldot är slut hos en AI-leverantör.', uppdaterad_at = now()
       where id = zeus_kort_arende_497(new.bunt) and status in ('oppen', 'pagar');
    elsif new.kategori = 'konto' then
      new.rekommendation := left(replace(new.rekommendation, ' Ett ja ändrar ingenting av sig självt.', '') || ' Svara ja när det är gjort.', 500);
      new.vid_ja := 'Zeus lägger ärendet hos Claude, som provar modellen igen och kör om det som stod still.';
    else  -- 426 släpper bara fram ett kontoskäl (335) hit; skälet är databasens egen text, inte en modells
      new.rubrik := left('Kontot hos en AI-leverantör behöver dig: ' || regexp_replace(new.rubrik, '^Utredning behöver ditt beslut: ', ''), 200);
      new.forklaring := left('Zeus kom inte vidare: ' || coalesce((select regexp_replace(x.nasta_atgard, '^Behöver ägaren \(335, konto\): ', '') from zeus_arende x
        where x.id = zeus_kort_arende_497(new.bunt) and x.nasta_atgard like 'Behöver ägaren (335, konto): %'),
        'ingen AI-modell kan väljas för arbetet.'), 1000);
      new.rekommendation := 'Ja – gör det som står ovan under Nycklar eller hos leverantören och svara sedan ja.';
      new.vid_ja := 'Zeus lägger ärendet hos Claude, som provar modellen igen och kör om det som stod still.';
    end if;
    if new.vid_ja like 'Zeus lägger ärendet hos Claude%' then
      new.risk := 'Ärendet och det som väntar på det står still. Resten av Zeus arbetar vidare.';
      new.vid_nej := case when new.kategori = 'budget_over_mandat'
        then 'Taket ligger kvar. Ärendet ligger hos Claude, som kör om arbetet när en ny månad ger utrymme.'
        else 'Zeus lägger ärendet hos Claude, som löser det utan din åtgärd eller stänger det. Du får inte frågan igen.' end;
      new.alternativ := jsonb_build_array('Ja: jag har gjort det, kör om', case when new.kategori = 'budget_over_mandat' then 'Nej: behåll taket och vänta' else 'Nej: lös det utan mig eller stäng' end);
    end if;
  end if;

  v_brist := case
    when new.vid_ja ~* 'följ upp manuellt|genomföras manuellt|startas av svaret|ändrar ingenting av sig självt'
      then 'ett ja startar ingenting'
    when btrim(coalesce(new.forklaring, '')) ~* '^ärende [0-9a-f-]{36}\.?$' then 'frågan säger inte vad som har hänt'
    when new.fragat_av = 'stoppvakt' and new.rubrik like 'Projektet har inget nästa steg:%' and new.project_id is not null
      then 'ett ja kan inte verkställas: ' || zeus_nasta_steg_hinder_497(new.project_id)
  end;
  if v_brist is null and exists (select 1 from zeus_arende x
       where x.kalla = 'svar_ej_verkstallt' and x.status in ('oppen', 'pagar')
         and x.signatur = zeus_svar_signatur_497(new.project_id, new.bunt, new.rubrik)) then
    v_brist := 'ägaren har redan svarat ja på samma fråga, och svaret är inte verkställt';
  end if;
  if v_brist is null then
    return new;
  end if;

  v_atgard := 'Lös det frågan gäller utan ägaren. Behövs ägaren, ställ en fråga som säger vad som har hänt, vad det '
              || 'påverkar, vad du rekommenderar och vad ett ja startar.';
  new.status := 'omklassificerad';
  new.beslutsklass := 'teknisk';
  new.omklassificerad_at := now();
  new.omklassificerad_skal := left('Visades inte för ägaren (497): ' || v_brist || '.', 500);
  v_arende := zeus_arende_oppna(jsonb_build_object(
    'klass', 'arbete', 'kalla', 'agarkort_ofullstandigt', 'ansvarig', 'claude', 'project_id', new.project_id,
    'signatur', 'kort497:' || md5(coalesce(new.project_id::text, '') || '|' || coalesce(new.bunt, '') || '|' || new.rubrik),
    'rubrik', left(new.rubrik, 200),
    'beskrivning', left('Frågan visades inte för ägaren: ' || v_brist || '.' || E'\n' || new.forklaring, 4000),
    'nasta_atgard', v_atgard,
    'underlag', jsonb_build_object('agarbeslut_id', new.id, 'bunt', new.bunt, 'fragat_av', new.fragat_av,
                                   'brist', v_brist, 'migration', '497')));
  insert into agent_events (event_type, data)
  values ('agarkort_stoppat_497', jsonb_build_object('fraga', new.id, 'arende', v_arende, 'brist', v_brist));
  return new;
end $fn$;

-- Ägarens svar på utredningens (269, 335) och överlämningarnas (476) frågor startar arbete.
create function public.zeus_utredning_svar_497() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  a zeus_arende;
  v_atgard text;
  v_till text;
begin
  select * into a from zeus_arende where id = zeus_kort_arende_497(new.bunt) for update;
  if a.id is null or a.status not in ('oppen', 'pagar') then
    update zeus_agarbeslut set status = 'verkstalld', verkstalld_at = now(),
           resultat = 'Ärendet var redan avslutat när du svarade; inget mer behövs.' where id = new.id;
    return null;
  end if;
  if new.bunt like 'overlamning476:merge:%' then
    v_atgard := case when new.status = 'ja' then 'Ägaren har lagt in ändringen: kontrollera att den är inlagd och stäng ärendet.'
                     else 'Ägaren vill inte lägga in ändringen: stäng den och skriv varför.' end;
  elsif new.bunt like 'overlamning476:%' then
    v_atgard := case when new.status = 'ja' then 'Ägaren sa ja till en sista granskningsrunda: rätta det granskaren underkände och be om granskning.'
                     else 'Ägaren sa nej till fler rundor: stäng ändringen och skriv varför.' end;
  elsif new.status = 'nej' and new.kategori = 'budget_over_mandat' then
    v_atgard := 'Ägaren behåller taket: kör om arbetet när en ny månad ger utrymme. Höj inget tak och fråga inte igen.';
  else
    v_atgard := case when new.status = 'ja' then 'Ägaren har gjort sin del: kontrollera kopplingen, saldot eller taket, kör om det som stod still och stäng ärendet.'
                     else 'Ägaren gör inget: lös ärendet utan nyckeln, pengarna eller kontot, eller stäng det med skäl. Fråga inte igen.' end;
  end if;
  if nullif(btrim(coalesce(new.kommentar, '')), '') is not null then
    v_atgard := v_atgard || ' Ägarens kommentar finns på frågan ' || new.id || '.';
  end if;
  -- Väntar en annan fråga på samma ärende ligger ärendet kvar hos ägaren, och svaret blir ett eget ärende.
  if exists (select 1 from zeus_agarbeslut b where b.id <> new.id and b.status = 'vantar' and zeus_kort_arende_497(b.bunt) = a.id
               and (b.bunt like 'utredning269:%' or b.bunt like 'overlamning476:%')) then
    perform zeus_arende_oppna(jsonb_build_object('klass', 'arbete', 'kalla', 'agarsvar', 'ansvarig', 'claude',
      'project_id', a.project_id, 'pr_nummer', a.pr_nummer, 'signatur', 'agarsvar497:' || new.id,
      'rubrik', left('Genomför ägarens svar: ' || new.rubrik, 200), 'beskrivning', left(new.forklaring, 4000),
      'nasta_atgard', left(v_atgard, 1000), 'underlag', jsonb_build_object('agarbeslut_id', new.id, 'arende', a.id, 'migration', '497')));
    update zeus_agarbeslut set status = 'verkstalld', verkstalld_at = now(),
           resultat = 'Svaret ligger hos Claude. En annan fråga om samma arbete väntar fortfarande på dig.' where id = new.id;
    return null;
  end if;
  v_till := zeus_teknisk_mottagare_497(a.id, 'ägaren svarade ' || new.status, v_atgard, 'claude');
  update zeus_agarbeslut set status = 'verkstalld', verkstalld_at = now(),
         resultat = 'Ärendet ligger nu hos ' || initcap(v_till) || '. ' || left(v_atgard, 500)
   where id = new.id;
  return null;
exception when others then
  update zeus_agarbeslut set status = 'misslyckad', verkstalld_at = now(), resultat = left('497: ' || sqlerrm, 2000)
   where id = new.id;
  return null;
end $fn$;

-- Ett ja som inte gick att verkställa blir ett tekniskt ärende.
create function public.zeus_svar_ej_verkstallt_497() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $fn$
begin
  perform zeus_arende_oppna(jsonb_build_object(
    'klass', 'arbete', 'kalla', 'svar_ej_verkstallt', 'ansvarig', 'claude', 'project_id', new.project_id,
    'signatur', zeus_svar_signatur_497(new.project_id, new.bunt, new.rubrik),
    'rubrik', left('Ägarens ja verkställdes inte: ' || new.rubrik, 200),
    'beskrivning', left('Ägaren svarade ja, men det gick inte att verkställa: ' || coalesce(new.resultat, 'okänd orsak'), 4000),
    'nasta_atgard', left('Rätta hindret och genomför det ägaren sa ja till: ' || new.vid_ja, 1000),
    'underlag', jsonb_build_object('agarbeslut_id', new.id, 'bunt', new.bunt, 'migration', '497')));
  return null;
exception when others then
  insert into agent_events (event_type, data)
  values ('tekniskt_arende_fel_497', jsonb_build_object('fraga', new.id, 'kod', sqlstate, 'fel', left(sqlerrm, 300)));
  return null;
end $fn$;

create trigger zeus_agarbeslut_t_kort_497 before insert on public.zeus_agarbeslut
  for each row execute function public.zeus_agarkort_kontroll_497();
create trigger zeus_utredning_svar_497 after update of status on public.zeus_agarbeslut
  for each row when ((new.bunt like 'utredning269:%' or new.bunt like 'overlamning476:%')
                     and old.status = 'vantar' and new.status in ('ja', 'nej'))
  execute function public.zeus_utredning_svar_497();
create trigger zeus_svar_ej_verkstallt_497 after update of status on public.zeus_agarbeslut
  for each row when (new.status = 'misslyckad' and old.status is distinct from 'misslyckad' and new.byggplan_id is null
                     and new.svar = 'ja')
  execute function public.zeus_svar_ej_verkstallt_497();

-- ---------------------------------------------------------------- 2. ändrade källor
do $patch497$
declare
  f record;
  i int;
  def text;
  ny text;
begin
  for f in select fn, hash, array_agg(a order by nr) fore, array_agg(b order by nr) efter from (values
    -- 426: allt tekniskt går till projektledaren eller en teknisk mottagare, också när ärendet redan står på ägaren.
    (1, 'zeus_utredning_till_projektledare_426(uuid,text,text)', '732781e0734ed8a391ae90516231a967',
     $a$  if a.id is null or a.status <> 'oppen' or a.ansvarig = 'agaren'
     or a.kalla not in ('stoppvakt', 'qa') or p_kategori is distinct from 'riktning'$a$,
     $b$  if a.id is null or a.status <> 'oppen' or p_kategori is distinct from 'riktning'
     or (a.ansvarig = 'agaren' and zeus_agarens_skal_497(a))$b$),
    (2, 'zeus_utredning_till_projektledare_426(uuid,text,text)', '732781e0734ed8a391ae90516231a967',
     $a$  -- Den tekniska reserven är redan satt: ärendet ligger hos Claude, inget kort.
$a$,
     $b$  -- 497: en överlämning hos ägaren väntar på 476:s eget kort och flyttas aldrig härifrån.
  if a.ansvarig = 'agaren' and a.kalla = 'overlamning' then
    return true;
  end if;
  -- 497: ett tekniskt ärende blir aldrig ett ägarkort. Står det redan hos en assistent ligger det kvar där.
  if a.ansvarig = 'agaren' or a.kalla not in ('stoppvakt', 'qa') then
    if a.ansvarig not in ('claude', 'codex') and (a.ansvarig <> 'agaren' or zeus_teknisk_kalla_497(a.kalla)) then
      perform zeus_teknisk_mottagare_497(a.id, 'utredningen löste inte felet');
    end if;
    return true;
  end if;
  -- Den tekniska reserven är redan satt: ärendet ligger hos Claude, inget kort.
$b$),
    -- 475: 48 timmar utan kvittens byter mottagare.
    (3, 'zeus_leveranssvep_475(uuid)', '4e2989add938ded67188eee9794a6e8a',
     $a$      -- Ägarens ärenden passerar 426. Återanvänd 269:s kort och dess skydd för redan besvarade beslut.
      update zeus_arende set ansvarig='agaren',status='oppen',uppdaterad_at=now(),eskalerad_at_475=now(),
        nasta_atgard='Ingen leveranskvittens på 48 timmar. Ägarbeslut behövs (475).' where id=a.id;
      perform zeus_utredning_agarfraga_269(a.id);$a$,
     $b$      -- 497: tid är aldrig en ägarfråga. Nästa mottagare får ärendet med en ny frist.
      perform zeus_teknisk_mottagare_497(a.id, 'ingen kvitterade på 48 timmar');$b$),
    (4, 'zeus_leveranssteg_475(zeus_arende)', '7c64c65838825941705c6c3f3f55882e',
     $a$    when a.leverans_sedan_475<=now()-interval '24 hours' then 'utred'$a$,
     $b$    when a.leverans_sedan_475<=now()-interval '24 hours' and not zeus_styrarende_497(a) then 'utred'$b$),
    (5, 'zeus_leveransvakt_475()', 'f3c2140bdd1228c977c4a50b93a7c544',
     $a$    new.ansvarig:='agaren';
    new.eskalerad_at_475:=coalesce(new.eskalerad_at_475,now());
  end if;$a$,
     $b$    -- 497: granskarens stopp gäller tills det är rättat. En assistent rättar; ingen modell utreder eller avfärdar det.
    -- En assistent får lägga det på ägaren med "Behöver ägaren: ...", till exempel för ett utökat mandat.
    if new.ansvarig not in ('claude','codex') and not (new.ansvarig='agaren' and zeus_agarens_skal_497(new))
      then new.ansvarig:='claude'; end if;
  elsif new.status in ('oppen','pagar') and new.ansvarig='agaren' and new.kalla in ('moln_okvitterad','stillastaende_vakt')
    and not zeus_agarens_skal_497(new) then
    new.ansvarig:=case when new.klass='info' then 'zeus' else 'claude' end;
  end if;$b$),
    (6, 'zeus_utredning_starta(uuid,text)', 'fb811a487db7cd7aaee111fe98709d74',
     $a$  if a.id is null or a.klass = 'info' or a.ansvarig = 'agaren'$a$,
     $b$  if a.id is null or a.klass = 'info' or a.ansvarig = 'agaren' or zeus_styrarende_497(a)$b$),
    -- 261: riktning från en modell är inget ägarbeslut, och en känd orsak får en mottagare som rättar den.
    (7, 'zeus_utredning_avsluta(uuid,text,text,text,text)', '89f6d99184972a759cdc2f9f711a59d5',
     $a$  if p_status = 'klar' and v_orsak in ('budget', 'nyckel', 'riktning') then
    v_atgard := 'agaren';
  end if;$a$,
     $b$  if p_status = 'klar' and v_orsak in ('budget', 'nyckel') then
    v_atgard := 'agaren';
  elsif p_status = 'klar' and v_orsak = 'riktning' then
    v_atgard := 'vanta';  -- 497: Claude avgör och ställer vid behov en konkret fråga
  end if;$b$),
    (8, 'zeus_utredning_avsluta(uuid,text,text,text,text)', '89f6d99184972a759cdc2f9f711a59d5',
     $a$    v_res := jsonb_build_object('arende_status', 'oppen');
  end if;
  insert into agent_events$a$,
     $b$    if a.ansvarig not in ('claude', 'codex') then
      perform zeus_teknisk_mottagare_497(a.id, 'utredningen är klar och orsaken ska rättas');
    end if;
    v_res := jsonb_build_object('arende_status', 'oppen');
  end if;
  insert into agent_events$b$),
    (9, 'zeus_utredning_riktning(uuid,uuid,text)', 'e7f4f2bc93ef8d53b83043d236b1406b',
     $a$    v_id := zeus_agarbeslut_skapa_v2(jsonb_build_object(
      'typ', 'ovrigt', 'fragat_av', 'zeus', 'project_id', o.project_id, 'prioritet', 'normal', 'kategori', 'riktning',
      'rubrik', left('Del ' || o.del_nr || ' behöver en riktning: ' || o.titel, 200),
      'forklaring', left(p_skal || ' Gaffel: riktning. Ärende ' || p_arende || E'.\nOrder ' || o.id || '.', 4000),
      'rekommendation', 'Bestäm riktningen för delen: dela den eller ändra ordern i en ny version av planen.',
      'risk', 'Delen står still tills du har bestämt riktningen.',
      'alternativ', jsonb_build_array('Dela delen', 'Ändra ordern', 'Avbryt delen'),
      'vid_ja', 'Claude föreslår en ny version av planen för delen.',
      'vid_nej', 'Delen står kvar stoppad.'));$a$,
     $b$    -- 497: 339:s tekniska ärende om den stoppade delen i stället för en fråga.
    v_id := zeus_stopp_arende_339(o.id, 'tekniskt_fel', left(p_skal || ' Ärende ' || p_arende || '.', 1000));$b$),
    (10, 'zeus_utredning_riktning(uuid,uuid,text)', 'e7f4f2bc93ef8d53b83043d236b1406b',
     $a$    v_id := null;  -- en redan öppen fråga räcker$a$, $b$    v_id := null;  -- loggraden nedan bär skälet$b$),
    (11, 'zeus_utredning_riktning(uuid,uuid,text)', 'e7f4f2bc93ef8d53b83043d236b1406b',
     $a$    left('Zeus slutar försöka och ställer 251:s riktningsfråga (261): ' || p_skal, 2000),
    jsonb_build_object('arende', p_arende, 'order', o.id, 'fraga', v_id));$a$,
     $b$    left('Zeus slutar försöka och lägger den stoppade delen hos Claude (497): ' || p_skal, 2000),
    jsonb_build_object('arende', p_arende, 'order', o.id, 'stoppad_del', v_id));$b$),
    -- 476: bara fler än tre granskningsrundor blir ägarens fråga.
    (12, 'zeus_overlamna_476(text,text,text,timestamp with time zone,text,integer,timestamp with time zone,integer)', '86ced891342076a65a0fba8670263d8c',
     $a$  if p_varv>3 or a.skapad_at<=now()-interval '48 hours' then perform zeus_beslut_476(a.id); end if;$a$,
     $b$  if p_varv>3 then perform zeus_beslut_476(a.id);
  elsif a.skapad_at<=now()-interval '48 hours' or (a.steg_476=3 and p_steg like 'Invänta Tobias%')
    then perform zeus_overlamning_tid_497(a.id); end if;$b$),
    (33, 'zeus_overlamna_476(text,text,text,timestamp with time zone,text,integer,timestamp with time zone,integer)', '86ced891342076a65a0fba8670263d8c',
     $a$      nasta_atgard=case when p_tid>senast_sedd_at and steg_476<3 then p_steg$a$,
     $b$      nasta_atgard=case when p_tid>senast_sedd_at and steg_476<3
        and not (ansvarig='agaren' and nasta_atgard like 'Behöver ägaren: %') then p_steg$b$),
    (34, 'zeus_vakt_476(uuid)', '3565101479589c94427aabf7537c24ae',
     $a$    if a.steg_476=3 then continue; end if;$a$,
     $b$    if a.steg_476=3 or (a.ansvarig='agaren' and zeus_agarens_skal_497(a)) then continue; end if;$b$),
    (35, 'zeus_utredning_avsluta(uuid,text,text,text,text)', '89f6d99184972a759cdc2f9f711a59d5',
     $a$    return jsonb_build_object('utredning', u.id, 'arende', a.id, 'arende_status', a.status);
  end if;
$a$,
     $b$    return jsonb_build_object('utredning', u.id, 'arende', a.id, 'arende_status', a.status);
  end if;
  -- 497: har ärendet blivit ägarens fråga eller granskarens stopp medan modellen arbetade ändrar utredningen inget.
  if zeus_styrarende_497(a) or (a.ansvarig = 'agaren' and zeus_agarens_skal_497(a)) then
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set i_felko = false,
           felko_orsak = left(coalesce(felko_orsak, '') || ' Utredningen avslutad utan verkan (497).', 2000)
     where id = u.task_id and i_felko;
    perform set_config('zeus.uppdrag_fn', '', true);
    update zeus_arende set status = 'oppen', uppdaterad_at = now(),
           utfall = left('Utredningen ändrade inget (497): ' || v_utfall, 2000) where id = a.id;
    perform zeus_utredning_agarfraga_269(a.id);
    return jsonb_build_object('utredning', u.id, 'arende', a.id, 'arende_status', 'oppen', 'utan_verkan', true);
  end if;
$b$),
    (13, 'zeus_vakt_476(uuid)', '3565101479589c94427aabf7537c24ae',
     $a$        and k.tid>=a.skapad_at and k.aktor_part<>a.skrivare_476) then
      perform zeus_beslut_476(a.id);$a$,
     $b$        and k.tid>=a.skapad_at and k.aktor_part<>a.skrivare_476) then
      perform zeus_overlamning_tid_497(a.id);$b$),
    (14, 'zeus_vakt_476(uuid)', '3565101479589c94427aabf7537c24ae',
     $a$      if a.ansvarig in ('om','agaren') or a.steg_476=2 then
        perform zeus_beslut_476(a.id);$a$,
     $b$      if a.ansvarig in ('om','agaren') or a.steg_476=2 then
        perform zeus_overlamning_tid_497(a.id);$b$),
    -- Fler än tre rundor frågar även när överlämningen redan har bytt mottagare på tid.
    (32, 'zeus_beslut_476(uuid)', '0f664c2240abb216eed6c99a5ab18a83',
     $a$    where id=ref and steg_476<3 and status in ('oppen','pagar');$a$,
     $b$    where id=ref and status in ('oppen','pagar')
      and (steg_476<3 or not exists(select from zeus_agarbeslut b where b.bunt='overlamning476:'||ref and b.rubrik like 'Tre granskningar%'));$b$),
    (36, 'zeus_beslut_476(uuid)', '0f664c2240abb216eed6c99a5ab18a83',
     $a$begin
  update zeus_arende set ansvarig='agaren'$a$,
     $b$begin
  -- 497: en fråga som en assistent har lagt på ägaren får sitt kort innan texten byts.
  if exists(select from zeus_arende a where a.id=ref and a.ansvarig='agaren' and zeus_agarens_skal_497(a)) then
    perform zeus_utredning_agarfraga_269(ref);
  end if;
  update zeus_arende set ansvarig='agaren'$b$),
    (15, 'zeus_notis_476(uuid,text,text)', '1bf99de9fcd995b3d5626c8f2e27fbd9',
     $a$declare tidigare text:=current_setting('zeus.produktforslag_fn',true); skapad boolean;$a$,
     $b$declare tidigare text:=current_setting('zeus.produktforslag_fn',true); skapad boolean; a zeus_arende; vad text;$b$),
    (16, 'zeus_notis_476(uuid,text,text)', '1bf99de9fcd995b3d5626c8f2e27fbd9',
     $a$  if skapad and slag in ('om_vantar','overlamning') and not exists(
    select from zeus_agarbeslut where bunt='overlamning476:'||ref) then$a$,
     $b$  select * into a from zeus_arende where id=ref;
  vad:=case when a.pr_nummer is not null then 'PR #'||a.pr_nummer else 'arbetet '||left(coalesce(a.signatur,ref::text),80) end;
  -- Kortet avgör, inte notisen: en äldre tidsnotis får inte dölja frågan om tre rundor.
  if slag='overlamning' and not exists(
    select from zeus_agarbeslut where bunt='overlamning476:'||ref and rubrik like 'Tre granskningar%') then$b$),
    (17, 'zeus_notis_476(uuid,text,text)', '1bf99de9fcd995b3d5626c8f2e27fbd9',
     $a$'kategori','riktning','bunt','overlamning476:'||ref,'rubrik',titel,'forklaring','Ärende '||ref,
      'rekommendation','Prioritera manuell uppföljning.','risk','Arbetet står still.',
      'alternativ',jsonb_build_array('Prioritera uppföljning','Behåll stoppet'),
      'vid_ja','Följ upp manuellt.','vid_nej','Arbetet väntar.'));$a$,
     $b$'kategori','riktning','bunt','overlamning476:'||ref,
      'rubrik','Tre granskningar utan godkännande: '||vad,
      'forklaring','Tre granskningsrundor har gått utan godkännande av '||vad||'. Din regel är att du då avgör om arbetet ska fortsätta.'
        ||coalesce(' Skälen står i https://github.com/Carneteg/Project-Zeus/pull/'||a.pr_nummer,''),
      'rekommendation','Ja – en sista runda. Säg nej om ändringen inte längre behövs.',
      'risk','Bara den här ändringen står still. Inget i drift påverkas.',
      'alternativ',jsonb_build_array('Ja: en sista runda','Nej: stäng ändringen'),
      'vid_ja','Zeus lägger arbetet hos Claude, som rättar det som underkändes och begär en sista granskning.',
      'vid_nej','Zeus lägger arbetet hos Claude, som stänger ändringen och skriver varför.'));$b$),
    -- Självtesterna som krävde det gamla beteendet.
    (18, 'zeus_selftest_leveranskvittens_475()', '0bba99ef123c12187dea580bd838ab38',
     $a$    prov:=array_append(prov,(select count(*)=2 from zeus_arende where id in (b,c) and ansvarig='agaren')
      and (select count(*)=1 from zeus_agarbeslut where bunt in ('utredning269:'||b,'utredning269:'||c)));$a$,
     $b$    prov:=array_append(prov,exists(select from zeus_arende where id=b and ansvarig='codex')
      and exists(select from zeus_arende where id=c and ansvarig='claude')
      and not exists(select from zeus_agarbeslut where bunt in ('utredning269:'||b,'utredning269:'||c)));$b$),
    (19, 'zeus_selftest_leveranskvittens_475()', '0bba99ef123c12187dea580bd838ab38',
     $a$    prov:=array_append(prov,exists(select from zeus_arende where id=e and ansvarig='agaren'));$a$,
     $b$    prov:=array_append(prov,exists(select from zeus_arende where id=e and ansvarig='codex'));
    update zeus_arende set ansvarig='zeus' where id=e;
    prov[7]:=prov[7] and exists(select from zeus_arende x where id=e and ansvarig='claude' and zeus_styrarende_497(x))
      and zeus_utredning_starta(e,'svep') is null;$b$),
    (20, 'zeus_selftest_leveranskvittens_475()', '0bba99ef123c12187dea580bd838ab38',
     $a$'48 h ett kort per signatur','info sju dygn','governance till ägaren'$a$,
     $b$'48 h ny mottagare utan kort','info sju dygn','governance hos assistent utan modell'$b$),
    (21, 'zeus_selftest_incidenter_261()', '252d80733d2917354b86229361c2bfd7',
     $a$              or not exists(select 1 from zeus_agarbeslut where bunt = 'utredning269:' || a and status = 'vantar' and beslutsklass = 'affar') then$a$,
     $b$              or (select ansvarig from zeus_arende where id = a) = 'zeus' or exists(select 1 from zeus_agarbeslut where bunt = 'utredning269:' || a) then$b$),
    (22, 'zeus_selftest_incidenter_261()', '252d80733d2917354b86229361c2bfd7',
     $a$därefter en verifierad ägarfråga utan tredje försök (269)$a$, $b$därefter en teknisk mottagare utan ägarfråga och tredje försök (497)$b$),
    (23, 'zeus_selftest_incidenter_261()', '252d80733d2917354b86229361c2bfd7',
     $a$              or (select count(*) from zeus_agarbeslut b where b.status = 'vantar' and b.kategori = 'riktning'
                    and b.forklaring like '%' || a || '%') <> 1 then
          msg := 'ordern stannade inte med en riktningsfråga';$a$,
     $b$              or (select count(*) from zeus_arende b where b.kalla = 'stoppad_del' and b.status in ('oppen', 'pagar')
                    and b.ansvarig = 'claude' and b.beskrivning like '%' || a || '%') <> 1
              or exists (select 1 from zeus_agarbeslut b where b.status = 'vantar' and b.forklaring like '%' || a || '%') then
          msg := 'ordern stannade inte med ett tekniskt ärende';$b$),
    (24, 'zeus_selftest_incidenter_261()', '252d80733d2917354b86229361c2bfd7',
     $a$          elsif (select count(*) from zeus_agarbeslut b where b.status = 'vantar' and b.kategori = 'riktning'
                   and b.forklaring like '%' || a || '%') <> 1 then
            msg := 'mer än en riktningsfråga för ärendet';$a$,
     $b$          elsif (select count(*) from zeus_arende b where b.kalla = 'stoppad_del' and b.beskrivning like '%' || a || '%') <> 1 then
            msg := 'mer än ett tekniskt ärende för den stoppade delen';$b$),
    (25, 'zeus_selftest_incidenter_261()', '252d80733d2917354b86229361c2bfd7',
     $a$ger ingen ny utredning, bara en riktningsfråga'$a$, $b$ger ingen ny utredning, bara ett tekniskt ärende'$b$),
    (26, 'zeus_selftest_gamla_larm_309()', 'd86ba1538c572c38926d2991f68fba12',
     $a$är röd blir fortfarande en ägarfråga'$a$, $b$är röd går till en teknisk mottagare (497)'$b$),
    (27, 'zeus_selftest_gamla_larm_309()', 'd86ba1538c572c38926d2991f68fba12',
     $a$'5. ett ärende från en annan källa blir fortfarande en ägarfråga'$a$,
     $b$'5. ett ärende som någon lagt på ägaren från en annan källa ligger kvar i listan utan tomt kort (497)'$b$),
    (28, 'zeus_selftest_gamla_larm_309()', 'd86ba1538c572c38926d2991f68fba12',
     $a$    fel[4] := case when v_id is null then 'ingen fråga skapades'$a$,
     $b$    fel[4] := case when v_id is not null then 'en fråga skapades'
                   when (select ansvarig from zeus_arende where id = v_a) <> 'claude' then 'ingen teknisk mottagare'$b$),
    (29, 'zeus_selftest_gamla_larm_309()', 'd86ba1538c572c38926d2991f68fba12',
     $a$    fel[5] := case when v_id is null then 'ingen fråga skapades' else 'ok' end;$a$,
     $b$    fel[5] := case when v_id is not null then 'en fråga skapades'
                   when (select ansvarig from zeus_arende where id = v_a) <> 'agaren' then 'ärendet flyttades' else 'ok' end;$b$),
    (30, 'zeus_selftest_stopp_339()', 'dcca9835a5c400bd7cf47f71833875b8',
     $a$and a2.ansvarig = 'agaren' and a2.klass = 'info';$a$, $b$and a2.ansvarig = 'zeus' and a2.klass = 'info';$b$),
    (31, 'zeus_selftest_stopp_339()', 'dcca9835a5c400bd7cf47f71833875b8',
     $a$'8. ett stillastående projekt ger ett ärende hos ägaren en gång$a$, $b$'8. ett stillastående projekt ger en notering hos Zeus en gång$b$)
    ) v(nr, fn, hash, a, b) group by fn, hash order by min(nr)
  loop
    def := pg_get_functiondef(('public.' || f.fn)::regprocedure);
    if md5(def) <> f.hash then
      raise exception '497: oväntad källa i % (%)', f.fn, md5(def);
    end if;
    ny := def;
    for i in 1..cardinality(f.fore) loop
      if cardinality(string_to_array(ny, f.fore[i])) <> 2 then
        raise exception '497: fel träffantal i % (byte %)', f.fn, i;
      end if;
      ny := replace(ny, f.fore[i], f.efter[i]);
    end loop;
    execute ny;
    insert into public.zeus_kalla_497 values (f.fn, def, md5(pg_get_functiondef(('public.' || f.fn)::regprocedure)));
  end loop;
end $patch497$;

revoke all on function public.zeus_styrarende_497(zeus_arende) from public, anon, authenticated, service_role;
revoke all on function public.zeus_agarens_skal_497(zeus_arende) from public, anon, authenticated, service_role;
revoke all on function public.zeus_teknisk_kalla_497(text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_teknisk_mottagare_497(uuid,text,text,text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_agarens_merge_497(uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_overlamning_tid_497(uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_nasta_steg_hinder_497(uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_svar_signatur_497(uuid,text,text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_kort_arende_497(text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_agarkort_kontroll_497() from public, anon, authenticated, service_role;
revoke all on function public.zeus_utredning_svar_497() from public, anon, authenticated, service_role;
revoke all on function public.zeus_svar_ej_verkstallt_497() from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------- 3. ärenden som redan ligger fel
-- Öppna tekniska ärenden hos ägaren flyttas; inget raderas och varje flytt loggas. Ett ärende med
-- ett nyckel-, konto- eller budgetskäl eller en okänd källa rörs inte. Ett ja som ägaren redan har gett på
-- ett flyttat ärende får sitt resultat.
do $flytt497$
declare
  r zeus_arende;
  v_till text;
begin
  -- Kort som redan väntar är skrivna för de gamla svaren ("inget startar") och får inte besvaras med de nya. De stängs,
  -- och bunten får ett förled så att 269 kan ställa frågan på nytt med rätt text om den fortfarande är ägarens.
  -- En väntande fråga om tre granskningsrundor är ägarens och får i stället den nya texten på plats. Är ärendet redan
  -- avslutat (ändringen är inlagd eller stängd) finns inget att fråga om, och kortet stängs nedan.
  update zeus_agarbeslut b
     set rubrik = 'Tre granskningar utan godkännande: ' || coalesce('PR #' || a.pr_nummer, 'ett arbete'),
         forklaring = 'Tre granskningsrundor har gått utan godkännande av ändringen. Din regel är att du då avgör om arbetet ska fortsätta.'
           || coalesce(' Skälen står i https://github.com/Carneteg/Project-Zeus/pull/' || a.pr_nummer, ''),
         rekommendation = 'Ja – en sista runda. Säg nej om ändringen inte längre behövs.',
         risk = 'Bara den här ändringen står still. Inget i drift påverkas.',
         alternativ = jsonb_build_array('Ja: en sista runda', 'Nej: stäng ändringen'),
         vid_ja = 'Zeus lägger arbetet hos Claude, som rättar det som underkändes och begär en sista granskning.',
         vid_nej = 'Zeus lägger arbetet hos Claude, som stänger ändringen och skriver varför.'
    from zeus_arende a
   where b.status = 'vantar' and b.bunt = 'overlamning476:' || a.id and a.rubrik = 'Beslut behövs efter tre granskningsrundor'
     and a.status in ('oppen', 'pagar');
  update zeus_agarbeslut
     set status = 'inaktuell', verkstalld_at = now(), bunt = 'fore497:' || bunt,
         resultat = 'Kortet är ersatt (497). Behövs du fortfarande får du en ny fråga som säger vad ditt svar gör.'
   where status = 'vantar' and (bunt like 'utredning269:%' or bunt like 'overlamning476:%')
     and vid_ja not like 'Zeus lägger arbetet hos Claude%';
  for r in select a.* from zeus_arende a
            where a.ansvarig = 'agaren' and a.status in ('oppen', 'pagar') and a.klass <> 'info'
              and zeus_teknisk_kalla_497(a.kalla)
              and not zeus_agarens_skal_497(a)
              and not exists (select 1 from zeus_agarbeslut b where b.status = 'vantar'
                                and b.bunt in ('utredning269:' || a.id, 'overlamning476:' || a.id))
            order by a.skapad_at, a.id
  loop
    v_till := zeus_teknisk_mottagare_497(r.id, 'flyttat från ägaren, det är ett tekniskt fel',
      case when zeus_styrarende_497(r) then 'Ändringen är stoppad av granskaren och förblir stoppad: ta bort avvikelsen eller ställ en konkret fråga om utökat mandat.' end);
    update zeus_agarbeslut set status = 'verkstalld', verkstalld_at = now(),
           resultat = 'Ärendet flyttades till ' || initcap(v_till) || ' (497). Du behöver inte göra något.'
     where bunt in ('utredning269:' || r.id, 'overlamning476:' || r.id) and status = 'ja';
  end loop;
end $flytt497$;

-- ---------------------------------------------------------------- 4. självtestet
create function public.zeus_selftest_tekniskt_hos_zeus_497()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $prov497$
declare
  s text := 'prov497-' || gen_random_uuid();
  a uuid; b uuid; c uuid; d uuid; k uuid;
  x zeus_agarbeslut;
  prov boolean[] := '{}';
  v_fel text;
begin
  begin
    -- 1. Tid: 49 timmar utan kvittens byter mottagare två gånger, utan ägarkort.
    insert into zeus_arende(klass, kalla, signatur, rubrik, beskrivning, ansvarig, nasta_atgard, skapad_at)
      values ('arbete', 'projektslut_verifiering', s || 'a', 'Verifiera helheten', 'prov', 'claude', 'Kör provet.', now() - interval '49 hours')
      returning id into a;
    perform zeus_leveranssvep_475(a);
    prov[1] := exists (select 1 from zeus_arende where id = a and ansvarig = 'codex' and leverans_sedan_475 = now()
                         and nasta_atgard like 'Codex (497): % | Kör provet.');
    update zeus_arende set leverans_sedan_475 = now() - interval '49 hours' where id = a;
    perform zeus_leveranssvep_475(a);
    prov[1] := prov[1] and exists (select 1 from zeus_arende where id = a and ansvarig = 'claude'
                                     and nasta_atgard like 'Claude (497): % | Kör provet.')
               and not exists (select 1 from zeus_agarbeslut where bunt = 'utredning269:' || a);
    -- 2. "Riktning" från en utredning blir inget kort.
    insert into zeus_arende(klass, kalla, signatur, rubrik, beskrivning, ansvarig, nasta_atgard)
      values ('incident', 'stoppvakt', s || 'b', 'Zeus har stannat', 'prov', 'agaren', 'Behöver ägaren (261, riktning): avfärda')
      returning id into b;
    prov[2] := zeus_utredning_agarfraga_269(b) is null;
    prov[2] := prov[2] and exists (select 1 from zeus_arende where id = b and ansvarig = 'claude')
               and not exists (select 1 from zeus_agarbeslut where bunt = 'utredning269:' || b);
    -- 3. En nyckel är ägarens, och kortet säger vad ett ja gör.
    insert into zeus_arende(klass, kalla, signatur, rubrik, beskrivning, ansvarig, nasta_atgard)
      values ('incident', 'stoppvakt', s || 'c', 'Zeus har stannat', 'prov', 'agaren', 'Behöver ägaren (261, nyckel): prov')
      returning id into c;
    k := zeus_utredning_agarfraga_269(c);
    select * into x from zeus_agarbeslut where id = k;
    prov[3] := coalesce(x.status = 'vantar' and x.rubrik like 'En nyckel behövs: %' and x.vid_ja like 'Zeus lägger ärendet hos Claude%'
                        and x.risk is not null and x.rekommendation is not null and x.forklaring !~ '[0-9a-f]{8}-', false);
    -- 4. Svaret startar arbete och kortet får ett resultat.
    update zeus_agarbeslut set status = 'ja' where id = k;
    prov[4] := exists (select 1 from zeus_agarbeslut where id = k and status = 'verkstalld' and resultat like 'Ärendet ligger nu hos Claude.%')
               and exists (select 1 from zeus_arende where id = c and ansvarig = 'claude' and nasta_atgard like '%Ägaren har gjort sin del%');
    -- 5. Ett kort där ett ja inte startar något visas aldrig.
    k := zeus_agarbeslut_skapa_v2(jsonb_build_object('typ', 'ovrigt', 'fragat_av', 'zeus', 'kategori', 'riktning',
      'rubrik', 'Prov 497 ' || s, 'forklaring', 'Arbetet har stannat.', 'rekommendation', 'Prioritera.', 'risk', 'Står still.',
      'alternativ', jsonb_build_array('Ja', 'Nej'), 'vid_ja', 'Följ upp manuellt.', 'vid_nej', 'Väntar.'));
    prov[5] := exists (select 1 from zeus_agarbeslut where id = k and status = 'omklassificerad')
               and exists (select 1 from zeus_arende where kalla = 'agarkort_ofullstandigt' and ansvarig = 'claude'
                             and rubrik = 'Prov 497 ' || s);
    -- 6. Granskarens stopp ligger hos en assistent och utreds inte av en modell.
    insert into zeus_arende(klass, kalla, signatur, rubrik, beskrivning, ansvarig, nasta_atgard, skapad_at)
      values ('incident', 'styrflagga', s || 'd', 'Styrningsflagga', 'governance_escalation', 'zeus', 'Rätta', now() - interval '30 hours')
      returning id into d;
    prov[6] := exists (select 1 from zeus_arende z where id = d and ansvarig = 'claude' and zeus_leveranssteg_475(z) is null)
               and zeus_utredning_starta(d, 'svep') is null;
    prov[6] := prov[6] and exists (select 1 from zeus_arende where id = d and klass = 'incident');
    -- 7. En gammal överlämning blir inget kort; fler än tre granskningsrundor blir ett läsbart kort.
    d := zeus_overlamna_476(s, 'codex', 'Gammal överlämning', now(), null, null, now() - interval '49 hours');
    prov[7] := exists (select 1 from zeus_arende where id = d and ansvarig = 'claude' and steg_476 = 3)
               and not exists (select 1 from zeus_agarbeslut where bunt = 'overlamning476:' || d);
    d := zeus_overlamna_476('pr:2147483645', 'claude', 'Beslut behövs', now(), 'claude/' || s, 2147483645, now(), 4);
    select * into x from zeus_agarbeslut where bunt = 'overlamning476:' || d;
    prov[7] := prov[7] and coalesce(x.status = 'vantar' and x.rubrik like 'Tre granskningar%' and x.vid_ja like 'Zeus lägger arbetet%', false);
    update zeus_agarbeslut set status = 'nej' where id = x.id;
    prov[7] := prov[7] and exists (select 1 from zeus_arende where id = d and ansvarig = 'claude' and nasta_atgard like '%stäng ändringen%');
    raise exception using errcode = 'Z0497';
  exception
    when sqlstate 'Z0497' then null;
    when others then v_fel := sqlstate || ' ' || left(sqlerrm, 200);
  end;
  prov[8] := (select count(*) = 3 from pg_trigger t where t.tgrelid = 'public.zeus_agarbeslut'::regclass and t.tgenabled = 'O'
                and t.tgname in ('zeus_agarbeslut_t_kort_497', 'zeus_utredning_svar_497', 'zeus_svar_ej_verkstallt_497'))
             and (select count(*) = 15 from zeus_kalla_497)
             and not exists (select 1 from zeus_kalla_497 q where md5(pg_get_functiondef(('public.' || q.fn)::regprocedure)) <> q.efter);
  prov[9] := not exists (select 1 from pg_proc p cross join unnest(array['anon', 'authenticated', 'service_role']) r
                          where p.pronamespace = 'public'::regnamespace and p.proname ~ '_497$' and has_function_privilege(r, p.oid, 'execute'))
             and not has_table_privilege('authenticated', 'public.zeus_kalla_497', 'select');
  return query select i || '. ' || n, coalesce(prov[i], false), case when i < 8 then v_fel end
    from unnest(array['tid byter mottagare', 'riktning från en modell blir inget kort', 'nyckel är ägarens med läsbart kort',
      'ett svar startar arbete', 'ett kort utan verkan visas inte', 'granskarens stopp utreds inte av en modell',
      'överlämningar', 'källor och triggrar', 'rättigheter']) with ordinality u(n, i);
end $prov497$;
revoke all on function public.zeus_selftest_tekniskt_hos_zeus_497() from public, anon, authenticated, service_role;

do $slut497$
declare r record;
begin
  for r in select * from public.zeus_selftest_tekniskt_hos_zeus_497() loop
    if r.ok is not true then
      raise exception '497: självtestet faller: % (%)', r.test, coalesce(r.detalj, '');
    end if;
  end loop;
end $slut497$;
