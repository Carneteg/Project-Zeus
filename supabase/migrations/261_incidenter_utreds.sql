-- 261: Zeus utreder sina egna tekniska fel själv – ärende -> utredningsuppdrag, samma fel två gånger -> utredning före
-- nytt försök, och ett systematiskt CI-fel som inte räknas mot byggarna [C-listad: inför ett eget kostnadstak för
-- utredningen, ändrar skyddet mot loopar (trappan, regeln samma fel två gånger) och zeus_forsok_underkant; Tobias mergar
-- och säger ja till driften].
--
-- Tobias 2026-11-07 09:15 (svensk tid) godkände att tre luckor i Zeus egen felhantering stängs: "Zeus hanterar sina
-- egna tekniska fel som AUTONOMI.md säger, utan Tobias eller Claude." Läget: 253 lägger tekniska händelser i zeus_arende
-- (incident/arbete), men ingenting läser tabellen; alla öppna ärenden står med forsok 0. På ett dygn underkändes åtta
-- byggordrar och fyra stoppades. Rotorsaksutredningen (samordnaren 2026-11-07): granskaren anropades aldrig; varje NACK
-- kom från CI-grinden i molnbygget, före granskaren, och orsaken var Zeus egen byggkedja (ORDER.md tas bort efter
-- bygget men projektmallens test kräver den). 251 klassade det som ci_rod, kodens fel, och skickade rättningar till
-- byggare som inte kunde rätta det. Rättningen av ORDER.md görs i en egen PR; 261 rör inte cloud/projektpr.py.
--
-- 1. Ärende -> utredningsuppdrag (regel 1). zeus_utredning_svep() körs av stoppvakten (pg_cron, var tionde minut;
--    230:s zeus_stoppvakt kopieras i sin helhet med svepet sist, inget nytt cron-jobb) och lägger ett utredningsuppdrag för varje öppet ärende som är en
--    incident, eller ett arbete utan annan ansvarig än zeus, och som inte redan har en utredning. Uppdraget går den
--    befintliga vägen: agent_tasks i textläge i arbetsytan zeus ([TEXTLÄGE] [KLASS:skriva] [UTREDNING <ärende>], samma
--    väg som 249:s undersökningsuppdrag), som molnexekveraren kör. Ingen ny exekverare.
--    - Kostnadstak: utredning.tak_sek (standard 20 kr) per utredning. Grinden är en egen trigger på växelns
--      reservation (zeus_vaxel_zz_utredning_guard, efter 146:s grind, så det gemensamma månadstaket på 10 000 kr och
--      nödstoppet prövas som förut): en reservation över utredningens tak nekas med budget_spärr.
--    - Modell från en annan leverantör: zeus_utredning_valj_modell väljer ur växelns routning (klass skriva först) den
--      första modell som kan anropas i arbetsytan zeus och vars leverantör inte är inblandad i ärendet (byggarna i
--      orderns kedja, granskaren som faktiskt körde enligt zeus_forsok.granskare, leverantörerna i uppdragets
--      växelanrop och ärendets underlag). Finns ingen annan leverantör väljs en annan modell (annan familj eller nivå)
--      hos en inblandad leverantör, och att kravet lättades loggas (avslappad, samordnaren 2026-11-07). Finns ingen
--      modell alls är orsaken en nyckel: ärendet får "Behöver ägaren". Utredningen är låst till den valda modellen:
--      grinden nekar en reservation med en annan modell (fail-closed). Växeln väljer modellen för uppdraget i en egen
--      liten PR (supabase/functions/vaxel, låset ur zeus_utredning); tills den är i drift misslyckas en utredning vars
--      första route är en annan modell, och ärendet står kvar med utfallet.
--    - Dedupe: en pågående utredning per ärende (unikt index), högst utredning.max_forsok (standard 2) försök per
--      ärende. En utredning som blev klar startas aldrig om automatiskt; bara misslyckade försök körs igen.
--    - Svaret: uppdraget avslutar med raderna "ÅTGÄRD: KÖR_IGEN|VÄNTA|ÄGAREN|AVFÄRDA|STÄNG" och
--      "ORSAK: TEKNISK|BUDGET|NYCKEL|RIKTNING" (zeus_utredning_tolka; utan rader: VÄNTA och TEKNISK). Ärendet får status
--      "Behöver ägaren" (ansvarig agaren, nästa åtgärd "Behöver ägaren (261, orsak)") bara när orsaken är budget över
--      taket, en nyckel eller riktning (AUTONOMI). Annars står det kvar som ett loggat ärende med utfallet: KÖR_IGEN
--      löser ärendet och släpper det som väntade (ordern, uppdraget i felkön), STÄNG stänger det och släpper det som
--      väntade, AVFÄRDA stänger det med en riktningsfråga för det som väntade, VÄNTA lämnar det öppet med utfallet.
--      Stoppar det gemensamma månadstaket utredningen får ärendet "Behöver ägaren" direkt. Ingen teknisk fråga i
--      zeus_agarbeslut. Undantag (251:s löfte): när Zeus slutar försöka (utredningen misslyckades alla gånger,
--      rättningarna är slut, ett löst systemfel kommer igen inom fönstret) ställs 251:s riktningsfråga, högst en per
--      ärende (zeus_utredning_riktning, kategori riktning, affärsbeslut). Inget lämnas stoppat i tysthet.
--    - Gränserna gäller på varje väg (granskningen av #625): en släppt väntan ger en rättning bara inom
--      bygge.max_rattningar (zeus_utredning_rattning), annars riktningsfrågan; trappan räknar också systemfelen.
--    - Arbetsytans lås: växeln tar utredningens lås först (#624), och 252:s reservationsgrind (kopierad i sin helhet)
--      nekar inte utredningens egen modell för ett lås till en annan modell (zeus_vaxel_utredning_undantag); varje
--      annan modell nekas av zeus_vaxel_zz_utredning_guard (Qodos fynd på #624).
--    - Billig stängning utan modellanrop: ett mergeärende (merge_vakt) vars rapport från GitHub hör till ärendet, har
--      246:s godkända bedömning (auto_godkand) och visar grön CI, squash, samma sha och tom C-lista (auto_bevis) stängs
--      med utfallet "verifierad: grön CI, ej C-listad" (261). En underkänd bedömning utreds som andra ärenden.
--    - En sammanfattning om dagen: öppna ärenden äldre än utredning.sammanfattning_timmar (standard 24) samlas i ett
--      enda informationsärende (kalla arende_sammanfattning), som ägaren ser bland ärendena i Kommandobryggan. Ingen
--      fråga per ärende. En äldre sammanfattning stängs när dagen byter, också när inget står öppet längre.
-- 2. Samma fel två gånger -> utredning före nytt försök (regel 2). Två funktioner kopieras i sin helhet med en krok
--    överst (märkt 261); kroken ger null och 251:s väg gäller i alla andra fall:
--    - zeus_byggorder_forbedomning_spara: när regeln samma fel två gånger i rad (inte miljö, system_ci eller
--      förbedömningens egna stopp) eller trappan är slut (251:s två fall) slår till för en order utan ägarval, läggs
--      ett ärende (kalla samma_fel) med en utredning, och bygget stoppas utan ny byggare och utan fråga. Ordern väntar
--      (zeus_utredning_hall, typ forbedomning). När utredningen säger KÖR_IGEN körs uppdraget igen
--      (zeus_byggorder_kor_igen, 229/243), och nästa förbedömning går 251:s väg (utredningen är gjord). Väntan släpps
--      först när omstarten blev av; körs uppdraget fortfarande står den kvar och svepet försöker igen.
--    - zeus_byggorder_granskad: när molnet underkänner med "CI är röd" och en tidigare order i samma kedja underkändes
--      med samma röda jobb (zeus_utredning_ci_signatur), läggs ingen tredje rättning: ordern står stoppad och väntar
--      på utredningen. KÖR_IGEN ger rättningen som granskningen annars hade lagt, med utredningens utfall i målet.
--    - Trappan (zeus_byggorder_trappsteg_aktuell, 251) räknar hela kedjan, så att röda CI-försök på samma nivå i
--      rättningar efter varandra höjer nivån (tre likadana sonnet-byggen på nivå 2 i rad, samordnaren 2026-11-07).
-- 3. Systematiskt CI-fel (regel 3, efter rotorsaken i stället för "misstänkt granskare"). När minst
--    utredning.system_ci_antal (standard 3) ordrar i samma projekt de senaste utredning.system_ci_timmar (24) timmarna
--    underkänts med samma röda jobb hos minst två olika byggleverantörer, är felet troligen kedjans, mallens eller
--    miljöns: ett incidentärende med signaturen system_ci:<hash> öppnas med en utredning som prövar både byggkedjan,
--    mallen och CI och byggarnas kod. Ett ärende för signaturen inom fönstret återanvänds, också ett löst eller stängt:
--    samma fel igen ger då ingen ny utredning utan riktningsfrågan. Försök märks bara medan väntan är aktiv och
--    ärendet öppet, så ett ångrat ärende märker inga nya försök. Granskningen lägger inga rättningar för signaturen och väntande
--    rättningar stoppas (zeus_utredning_hall, typ system_ci) tills ärendet är löst. Försöken räknas inte mot
--    byggarna: zeus_forsok får felsignaturen system_ci (det gamla värdet sparas i felsignatur_fore, nya försök märks
--    vid insert), och zeus_forsok_underkant (249:s), zeus_nasta_atgard_leverantorer/_niva (251) och vyn
--    zeus_modell_effektivitet (249:s) räknar dem inte. Granskarvarianten byggs inte: granskaren körde aldrig.
-- 4. Tillfälliga fel (samordnaren 2026-11-07). Före stoppvakten kör Zeus själv igen ett uppdrag i felkön vars fel är
--    tillfälligt (zeus_utredning_tillfalligt_fel: HTTP 5xx, leverantor_fel, leverantorssvar_osakert, leverantören
--    svarade inte, och budget_spärr som inte är det gemensamma månadstaket, som är inaktuell sedan 252), högst
--    utredning.tillfalligt_max (standard 2) gånger per uppdrag (BK-A, loggat som omforsok). Felar det igen frågar
--    stoppvakten som förut, men frågan "Zeus har stannat" är nu teknisk (regel 29 i zeus_beslut_regel): den blir ett
--    incidentärende med en utredning, inte en fråga. Före regel 29 går ett stopp vid det gemensamma månadstaket
--    (regel 26), en nyckel eller ett konto (27) och riktningen (28) till ägaren som förut. KÖR_IGEN kör uppdraget igen, AVFÄRDA avfärdar det (samma
--    verkställning som stoppvaktens ja och nej). zeus_sjalv_fel ändras inte: zeus_modell_fel räknar den mot modellen.
-- 5. Loggning och ångra. Varje automatiskt beslut loggas i zeus_sjalvandring (vad utredning: start, väntan, flaggan
--    system_ci; vad omforsok: Zeus omkörningar, också felko_kor_igen från Zeus; vad tid: byggorder_tid_auto).
--    zeus_sjalvandring_angra (230:s, kopierad i sin helhet med en krok överst): ägaren kan ångra en utredning (uppdraget avbryts och
--    ärendet öppnas igen utan ny automatisk utredning), en väntan (ordern går vidare som utan 261), flaggan system_ci
--    (försökens signatur återställs), 251:s utredningsorder (nasta_atgard: ordern stoppas och uppdraget avbryts om den
--    inte har startat) och 249:s och 261:s omkörningar (omforsok: uppdraget avbryts om det inte har startat). Övriga
--    värden går till 230:s funktion som förut.
-- 6. Äldre självtester. 251:s självtest prövar utredningsordern och 253:s stoppvaktens fråga som de var före 261. De
--    döps om till zeus_fore261_selftest_* och omsluts med den transaktionslokala flaggan zeus.incident_261_prov (samma
--    mönster som 253:s routningsflagga; ingen API-roll kan sätta zeus.*), som stänger av 261:s regler under provet;
--    253:s omslutning stänger också av regel 29 under provet och slår på den igen. Kopiorna av de fyra funktionerna
--    behåller all text från 251 och 230, så de äldre mutationsproven hittar sina rader.
--    GRANSKAREN PRÖVAR: flaggan sätts bara i omslutningarna, är transaktionslokal och återställs efter anropet.
-- 7. zeus_selftest_incidenter_261(): prov i en återrullad transaktion; tests/db/incidenter_261.sql kör det med
--    mutationsprov för varje regel.
--
-- Inte här: att släppa gamla växelreservationer (det finns ingen släppfunktion i växeln att återanvända, och 261
-- skriver inte direkt i zeus_vaxel_log), loggraderna från det röda jobbet (kräver molnet, egen PR), 251:s egen
-- byggare för utredningsordern (oförändrad), ddl_vakt/DRIFT_JA och C-listans mergeregel (egna PR:er).
--
-- Nya security definer-funktioner och rättigheter: zeus_utredning_svep() och zeus_utredning_starta(uuid, text)
-- (service_role), zeus_utredning_klar(uuid, text, text, text) (service_role: Claude och molnet kan avsluta en utredning
-- eller lösa ett ärende), övriga utan API-roll. Kopiorna behåller rättigheterna: zeus_byggorder_granskad och
-- zeus_byggorder_forbedomning_spara (service_role), zeus_sjalvandring_angra (authenticated, spärr is_admin),
-- zeus_stoppvakt (ingen). Nya tabeller zeus_utredning och zeus_utredning_hall: RLS, ägaren läser, bara select för
-- authenticated och service_role.
-- Ersätter (kopierade i sin helhet, tilläggen märkta 261): 251:s zeus_byggorder_forbedomning_spara och
-- zeus_byggorder_granskad, 230:s zeus_stoppvakt och zeus_sjalvandring_angra, 252:s zeus_vaxel_reserve_guard, 249:s
-- zeus_forsok_underkant och zeus_modell_effektivitet, 251:s zeus_nasta_atgard_leverantorer, _niva och
-- zeus_byggorder_trappsteg_aktuell.
-- Advisors: baslinjen 15/0/152/1 väntas bli 15/0/152/1 (ingen ny security definer-funktion för anon eller
-- authenticated: zeus_sjalvandring_angra ersätts med samma rättighet; de nya tabellerna har RLS och en select-policy
-- för ägaren; inga nya RLS-fynd).
--
-- Driftordning: kräver 249, 251, 252 och 253 (spärr överst). Inga data raderas. Befintliga rader ändras bara framåt i
-- drift: zeus_forsok.felsignatur för de försök som en flagga system_ci gäller (det gamla värdet sparas i
-- felsignatur_fore och loggas, ångras med zeus_sjalvandring_angra), och reglerna 26–29 läggs till i zeus_beslut_regel.
-- Ägarens ja på drift_migration för 261 behövs före driften (253:s DDL-vakt).

-- ================================================================ spärren överst

do $ordning$
begin
  if to_regclass('public.zeus_arende') is null
     or to_regprocedure('public.zeus_arende_oppna(jsonb)') is null
     or to_regprocedure('public.zeus_arende_uppdatera(uuid,text,text,text,text)') is null
     or to_regclass('public.zeus_beslut_regel') is null
     or to_regprocedure('public.zeus_nasta_atgard_kedja(uuid)') is null
     or to_regprocedure('public.zeus_nasta_atgard_ci_roda(text)') is null
     or to_regprocedure('public.zeus_byggorder_kor_igen(uuid,uuid,boolean,text,text)') is null
     or to_regprocedure('public.zeus_miljo_underlag(text)') is null
     or to_regprocedure('public.zeus_smatak_prov()') is null
     or to_regprocedure('public.zeus_stoppvakt()') is null
     or to_regprocedure('public.zeus_sjalvandring_angra(bigint)') is null then
    raise exception '261 kräver 249, 251, 252 och 253 (ärendena, nästa åtgärd, miljöunderlaget och inga småtak): kör dem först';
  end if;
  -- Funktionerna som 261 kopierar ska vara de versioner som 261 utgår från (251:s förbedömning och granskning, 230:s
  -- stoppvakt och ångra), eller 261:s egna (en andra körning).
  if pg_get_functiondef('public.zeus_byggorder_granskad(uuid,boolean,text)'::regprocedure) not like '%v_ci := zeus_nasta_atgard_ci_avsnitt(v_motiv);  -- 251%'
     or pg_get_functiondef('public.zeus_byggorder_forbedomning_spara(uuid,jsonb)'::regprocedure) not like '%v_utr_order := zeus_nasta_atgard_utredningsorder(o.id, p_task, v_utr,%'
     or pg_get_functiondef('public.zeus_stoppvakt()'::regprocedure) not like '%230: ett projekt vars plan är klar får nästa planeringsuppdrag direkt%'
     or pg_get_functiondef('public.zeus_sjalvandring_angra(bigint)'::regprocedure) not like '%230: Zeus automatiska fassteg ångras%' then
    raise exception '261 kräver 251:s zeus_byggorder_granskad och zeus_byggorder_forbedomning_spara och 230:s zeus_stoppvakt och zeus_sjalvandring_angra (eller 261:s kopior)';
  end if;
end $ordning$;

-- ================================================================ 0. inställningar och självändringen

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('utredning.tak_sek', '20', '20', 'heltal', 1, 500, null, 'kr',
   'Kostnadstaket för en utredning av ett tekniskt ärende (261), inom det gemensamma månadstaket. Klass C (ett tak).'),
  ('utredning.max_forsok', '2', '2', 'heltal', 0, 3, null, 'försök',
   'Så många utredningsförsök gör Zeus per ärende (261) innan ärendet står kvar som loggat med utfallet. 0 = av. Skyddet mot loopar, klass C.'),
  ('utredning.system_ci_antal', '3', '3', 'heltal', 2, 20, null, 'ordrar',
   'Så många ordrar i samma projekt med samma röda CI-jobb inom utredning.system_ci_timmar gör felet systematiskt (261): kedjans eller mallens, inte byggarens.'),
  ('utredning.system_ci_timmar', '24', '24', 'heltal', 1, 168, null, 'timmar',
   'Fönstret för ett systematiskt CI-fel (261).'),
  ('utredning.sammanfattning_timmar', '24', '24', 'heltal', 1, 168, null, 'timmar',
   'Öppna ärenden äldre än så samlas i en sammanfattning om dagen till ägaren (261), i stället för en fråga per ärende.'),
  ('utredning.tillfalligt_max', '2', '2', 'heltal', 0, 3, null, 'försök',
   'Så många gånger kör Zeus själv igen ett uppdrag i felkön med ett tillfälligt fel (HTTP 5xx, leverantörsfel, inaktuell budgetspärr) innan stoppvakten tar det (261). 0 = av.')
on conflict (nyckel) do nothing;

-- Värdena utredning och tid läggs till de värden som finns nu (inte en fast lista), som 243 och 249.
do $vad$
declare
  v_def text;
  v_vals text[];
begin
  select pg_get_constraintdef(c.oid) into v_def
    from pg_constraint c where c.conname = 'zeus_sjalvandring_vad_check' and c.conrelid = 'zeus_sjalvandring'::regclass;
  select array_agg(m[1] order by n) into v_vals
    from regexp_matches(coalesce(v_def, ''), '''([a-z_]+)''', 'g') with ordinality as x(m, n);
  if coalesce(array_length(v_vals, 1), 0) < 5 or not ('omforsok' = any (v_vals)) or not ('nasta_atgard' = any (v_vals)) then
    raise exception '261: zeus_sjalvandring_vad_check har oväntad form: %', v_def;
  end if;
  if 'utredning' = any (v_vals) and 'tid' = any (v_vals) then
    return;
  end if;
  if not ('utredning' = any (v_vals)) then v_vals := v_vals || 'utredning'::text; end if;
  if not ('tid' = any (v_vals)) then v_vals := v_vals || 'tid'::text; end if;
  execute 'alter table zeus_sjalvandring drop constraint zeus_sjalvandring_vad_check';
  execute format('alter table zeus_sjalvandring add constraint zeus_sjalvandring_vad_check check (vad in (%s))',
                 (select string_agg(quote_literal(v), ', ' order by n) from unnest(v_vals) with ordinality as y(v, n)));
end $vad$;

-- Äldre självtester (punkt 6) och 251:s provflagga stänger av 261:s regler.
create or replace function zeus_incident_261_av()
returns boolean language sql stable set search_path = public as $$
  select coalesce(current_setting('zeus.incident_261_prov', true), '') = '1'
      or coalesce(current_setting('zeus.modellbudget_prov', true), '') = '1'
$$;
revoke all on function zeus_incident_261_av() from public, anon, authenticated, service_role;

-- ================================================================ 1. tabellerna

create table if not exists zeus_utredning (
  id uuid primary key default gen_random_uuid(),
  arende_id uuid not null references zeus_arende(id) on delete cascade,
  forsok int not null check (forsok between 1 and 10),
  status text not null default 'pagar' check (status in ('pagar', 'klar', 'misslyckad', 'avbruten')),
  task_id uuid references agent_tasks(id) on delete set null,
  leverantor text not null check (leverantor ~ '^[a-z0-9_-]{2,40}$'),
  modell text not null check (length(modell) between 2 and 200),
  uteslutna text[] not null default '{}',
  avslappad boolean not null default false,
  tak_sek numeric not null check (tak_sek > 0 and tak_sek <= 500),
  kostnad_sek numeric check (kostnad_sek is null or kostnad_sek >= 0),
  atgard text check (atgard is null or atgard in ('kor_igen', 'vanta', 'agaren', 'avfarda', 'stang')),
  orsak text check (orsak is null or orsak in ('teknisk', 'budget', 'nyckel', 'riktning')),
  utfall text check (utfall is null or length(utfall) <= 2000),
  skapad_at timestamptz not null default now(),
  avslutad_at timestamptz,
  unique (arende_id, forsok),
  check ((avslutad_at is null) = (status = 'pagar'))
);
create unique index if not exists zeus_utredning_en_aktiv on zeus_utredning (arende_id) where status = 'pagar';
create unique index if not exists zeus_utredning_uppdrag on zeus_utredning (task_id) where task_id is not null;
alter table zeus_utredning enable row level security;
drop policy if exists zeus_utredning_agaren_laser on zeus_utredning;
create policy zeus_utredning_agaren_laser on zeus_utredning for select to authenticated using (public.is_admin());
revoke all on zeus_utredning from public, anon, authenticated, service_role;
grant select on zeus_utredning to authenticated, service_role;

-- Ordrar som väntar på en utredning i stället för en ny rättning eller ett nytt försök (regel 2 och 3).
create table if not exists zeus_utredning_hall (
  id bigint generated always as identity primary key,
  order_id uuid not null references zeus_byggorder(id) on delete cascade,
  arende_id uuid not null references zeus_arende(id) on delete cascade,
  typ text not null check (typ in ('forbedomning', 'granskning', 'system_ci', 'riktning')),
  fran_status text not null check (fran_status in ('planerad', 'byggs', 'granskas')),
  task_id uuid references agent_tasks(id) on delete set null,
  motivering text check (motivering is null or length(motivering) <= 2000),
  skapad_at timestamptz not null default now(),
  slappt_at timestamptz,
  slappt_hur text check (slappt_hur is null or length(slappt_hur) <= 500)
);
alter table zeus_utredning_hall drop constraint if exists zeus_utredning_hall_typ_check;
alter table zeus_utredning_hall add constraint zeus_utredning_hall_typ_check
  check (typ in ('forbedomning', 'granskning', 'system_ci', 'riktning'));
-- En begärd släppning (KÖR_IGEN eller STÄNG) som inte kunde göras än, för att uppdraget fortfarande körs: svepet
-- försöker igen tills den blir av, oavsett ärendets status (granskningen av #625, b068e9d3).
alter table zeus_utredning_hall add column if not exists slapp_begard_at timestamptz;
alter table zeus_utredning_hall add column if not exists slapp_begard_hur text check (slapp_begard_hur is null or length(slapp_begard_hur) <= 500);
create unique index if not exists zeus_utredning_hall_aktiv on zeus_utredning_hall (order_id) where slappt_at is null;
create index if not exists zeus_utredning_hall_arende on zeus_utredning_hall (arende_id) where slappt_at is null;
alter table zeus_utredning_hall enable row level security;
drop policy if exists zeus_utredning_hall_agaren_laser on zeus_utredning_hall;
create policy zeus_utredning_hall_agaren_laser on zeus_utredning_hall for select to authenticated using (public.is_admin());
revoke all on zeus_utredning_hall from public, anon, authenticated, service_role;
grant select on zeus_utredning_hall to authenticated, service_role;

-- Försökets ursprungliga felsignatur när en flagga system_ci tar över den, och flaggans signatur.
alter table zeus_forsok add column if not exists felsignatur_fore text check (felsignatur_fore is null or length(felsignatur_fore) <= 40);
alter table zeus_forsok add column if not exists systemfel text check (systemfel is null or systemfel ~ '^system_ci:[0-9a-f]{12}$');

-- ================================================================ 2. hjälpfunktionerna

-- Tillfälliga fel som ett nytt försök kan lösa (punkt 4). Det gemensamma månadstaket är inte tillfälligt.
create or replace function zeus_utredning_tillfalligt_fel(p_fel text)
returns boolean language sql immutable set search_path = public as $$
  select coalesce(p_fel, '') ~* '(HTTP 5[0-9][0-9]|växeln HTTP 5|leverantor_fel|leverantorssvar_osakert|leverantören svarade inte|växeln svarade inte|overloaded|rate.?limit|HTTP 429)'
      or (coalesce(p_fel, '') ~* 'budget_sp(ä|a)rr' and coalesce(p_fel, '') !~* 'gemensamt månadstak')
$$;
revoke all on function zeus_utredning_tillfalligt_fel(text) from public, anon, authenticated, service_role;

-- CI-felets signatur: projektet och de röda jobben (251:s zeus_nasta_atgard_ci_roda), 12 hex, annars null.
create or replace function zeus_utredning_ci_signatur(p_projekt uuid, p_text text)
returns text language sql stable set search_path = public as $$
  select left(md5(coalesce(p_projekt::text, '') || '|' || array_to_string(j, ';')), 12)
    from (select zeus_nasta_atgard_ci_roda(p_text) as j) x
   where j is not null and cardinality(j) > 0
$$;
revoke all on function zeus_utredning_ci_signatur(uuid, text) from public, anon, authenticated, service_role;

-- Kan modellen anropas i arbetsytan zeus (som 190:s zeus_modell_anropbar, men för utredningens arbetsyta)?
create or replace function zeus_utredning_anropbar(p_provider text, p_model text)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(p_provider = any(zeus_vaxel_implementerade()), false)
     and exists (select 1 from zeus_providers pr where pr.id = p_provider and pr.aktiv)
     and exists (select 1 from zeus_model_prices_idag m
                  where m.provider = p_provider and m.model = p_model and m.aktiv is not false
                    and coalesce(m.tier, '') <> 'abonnemang'
                    and m.sek_per_mtok_in is not null and m.sek_per_mtok_out is not null)
     and exists (select 1 from zeus_workspaces w
                  where w.slug = 'zeus' and w.status = 'aktiv' and w.vaxel_pa and p_provider = any(w.tillatna_leverantorer))
     and exists (select 1 from zeus_secrets s join zeus_workspaces w on w.id = s.workspace_id
                  where w.slug = 'zeus' and s.kind = p_provider and s.aktiv
                    and s.status not in ('fel_nyckel', 'saldo_slut'))
$$;
revoke all on function zeus_utredning_anropbar(text, text) from public, anon, authenticated, service_role;

-- Leverantörerna och modellerna som är inblandade i ärendet: underlaget, orderns kedja (byggarna, och granskaren som
-- faktiskt körde enligt zeus_forsok.granskare), uppdragets växelanrop och stoppvaktens uppdrag.
create or replace function zeus_utredning_inblandade(p_arende uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  a zeus_arende;
  v_lev text[] := '{}';
  v_mod text[] := '{}';
  v_tasks uuid[] := '{}';
begin
  select * into a from zeus_arende where id = p_arende;
  if a.id is null then
    return jsonb_build_object('leverantorer', '[]'::jsonb, 'modeller', '[]'::jsonb);
  end if;
  if jsonb_typeof(a.underlag -> 'leverantorer') = 'array' then
    v_lev := v_lev || array(select jsonb_array_elements_text(a.underlag -> 'leverantorer'));
  end if;
  if jsonb_typeof(a.underlag -> 'ordrar') = 'array' then
    select v_lev || coalesce(array_agg(distinct f.provider) filter (where f.provider is not null), '{}'),
           v_mod || coalesce(array_agg(distinct f.provider || '/' || f.model) filter (where f.provider is not null), '{}')
      into v_lev, v_mod
      from zeus_forsok f where f.order_id::text in (select jsonb_array_elements_text(a.underlag -> 'ordrar'));
  end if;
  if a.order_id is not null then
    select v_lev || coalesce(array_agg(distinct f.provider) filter (where f.provider is not null), '{}')
                 || coalesce(array_agg(distinct split_part(f.granskare, '/', 1)) filter (where f.granskare is not null), '{}'),
           v_mod || coalesce(array_agg(distinct f.provider || '/' || f.model) filter (where f.provider is not null), '{}')
                 || coalesce(array_agg(distinct f.granskare) filter (where f.granskare is not null), '{}')
      into v_lev, v_mod
      from zeus_forsok f where f.order_id = any(zeus_nasta_atgard_kedja(a.order_id)) and not f.testfall;
    select v_lev || coalesce(array_agg(distinct o.bygg_leverantor) filter (where o.bygg_leverantor is not null), '{}'),
           v_mod || coalesce(array_agg(distinct o.bygg_leverantor || '/' || o.bygg_modell) filter (where o.bygg_modell is not null), '{}')
      into v_lev, v_mod
      from zeus_byggorder o where o.id = any(zeus_nasta_atgard_kedja(a.order_id));
  end if;
  v_tasks := array_remove(array[a.task_id], null)
          || coalesce(array(select s.task_id from zeus_stoppvakt s where s.arende_id = a.id and s.task_id is not null), '{}');
  select v_lev || coalesce(array_agg(distinct l.provider), '{}'), v_mod || coalesce(array_agg(distinct l.provider || '/' || l.model), '{}')
    into v_lev, v_mod
    from zeus_vaxel_log l
   where l.task_id = any(v_tasks) and l.status in ('klar', 'fel', 'osaker')
     and not exists (select 1 from zeus_utredning u where u.task_id = l.task_id);
  -- Ett misslyckat utredningsförsöks egen modell räknas som inblandad för nästa försök.
  select v_lev || coalesce(array_agg(distinct u.leverantor), '{}'), v_mod || coalesce(array_agg(distinct u.leverantor || '/' || u.modell), '{}')
    into v_lev, v_mod
    from zeus_utredning u where u.arende_id = a.id and u.status = 'misslyckad' and u.modell <> 'manuell';
  return jsonb_build_object(
    'leverantorer', coalesce((select jsonb_agg(distinct x order by x) from unnest(v_lev) x where x is not null and x <> ''), '[]'::jsonb),
    'modeller', coalesce((select jsonb_agg(distinct x order by x) from unnest(v_mod) x where x is not null and x <> ''), '[]'::jsonb));
end $$;
revoke all on function zeus_utredning_inblandade(uuid) from public, anon, authenticated, service_role;

-- Utredningens modell: en annan leverantör än de inblandade; finns ingen, en annan modell (avslappad); annars null.
create or replace function zeus_utredning_valj_modell(p_inblandade jsonb)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_lev text[] := array(select jsonb_array_elements_text(coalesce(p_inblandade -> 'leverantorer', '[]'::jsonb)));
  v_mod text[] := array(select jsonb_array_elements_text(coalesce(p_inblandade -> 'modeller', '[]'::jsonb)));
  r record;
begin
  select q.provider, q.model into r
    from zeus_routing q
   where q.klass in ('skriva', 'granska', 'sammanfatta', 'klassa') and zeus_utredning_anropbar(q.provider, q.model)
     and not q.provider = any(v_lev)
   order by (q.klass = 'skriva') desc, q.ordning, q.provider, q.model limit 1;
  if r.provider is not null then
    return jsonb_build_object('leverantor', r.provider, 'modell', r.model, 'avslappad', false);
  end if;
  select q.provider, q.model into r
    from zeus_routing q
   where q.klass in ('skriva', 'granska', 'sammanfatta', 'klassa') and zeus_utredning_anropbar(q.provider, q.model)
     and not (q.provider || '/' || q.model) = any(v_mod)
   order by (q.klass = 'skriva') desc, q.ordning, q.provider, q.model limit 1;
  if r.provider is not null then
    return jsonb_build_object('leverantor', r.provider, 'modell', r.model, 'avslappad', true);
  end if;
  return null;
end $$;
revoke all on function zeus_utredning_valj_modell(jsonb) from public, anon, authenticated, service_role;

-- Utredningens svar: de sista raderna ÅTGÄRD och ORSAK. Utan rader: vänta, teknisk.
create or replace function zeus_utredning_tolka(p_text text)
returns jsonb language sql immutable set search_path = public as $$
  select jsonb_build_object(
    'atgard', coalesce((select case upper(m[1]) when 'KÖR_IGEN' then 'kor_igen' when 'KOR_IGEN' then 'kor_igen'
                                                when 'VÄNTA' then 'vanta' when 'VANTA' then 'vanta' when 'ÄGAREN' then 'agaren'
                                                when 'AGAREN' then 'agaren' when 'AVFÄRDA' then 'avfarda'
                                                when 'AVFARDA' then 'avfarda' when 'STÄNG' then 'stang' when 'STANG' then 'stang' end
                          from regexp_matches(coalesce(p_text, ''), '(?:ÅTGÄRD|ATGARD):\s*(KÖR_IGEN|KOR_IGEN|VÄNTA|VANTA|ÄGAREN|AGAREN|AVFÄRDA|AVFARDA|STÄNG|STANG)', 'gi') with ordinality t(m, n)
                         order by n desc limit 1), 'vanta'),
    'orsak', coalesce((select lower(translate(m[1], 'ÄäÅåÖö', 'aaaaoo'))
                         from regexp_matches(coalesce(p_text, ''), 'ORSAK:\s*(TEKNISK|BUDGET|NYCKEL|RIKTNING)', 'gi') with ordinality t(m, n)
                        order by n desc limit 1), 'teknisk'),
    'sammanfattning', left(btrim(regexp_replace(coalesce(p_text, ''), '\s+', ' ', 'g')), 1500))
$$;
revoke all on function zeus_utredning_tolka(text) from public, anon, authenticated, service_role;

-- Loggar ett beslut i zeus_sjalvandring (klass A) och returnerar raden.
create or replace function zeus_utredning_logga(p_vad text, p_projekt uuid, p_nyckel text, p_fran text, p_till text,
                                                p_motivering text, p_bevis jsonb)
returns bigint language plpgsql security definer set search_path = public as $$
declare v_id bigint;
begin
  insert into zeus_sjalvandring (vad, project_id, nyckel, fran, till, motivering, bevis)
  values (p_vad, p_projekt, left(p_nyckel, 200), left(p_fran, 500), left(p_till, 500),
          left(rpad(coalesce(p_motivering, ''), 10, '.'), 2000), coalesce(p_bevis, '{}'::jsonb) || jsonb_build_object('klass', 'A', 'migration', '261'))
  returning id into v_id;
  return v_id;
end $$;
revoke all on function zeus_utredning_logga(text, uuid, text, text, text, text, jsonb) from public, anon, authenticated, service_role;

-- Uppdragets mål: instruktionerna, ärendet som data och svarsformatet.
create or replace function zeus_utredning_mal(a zeus_arende, p_forsok int, p_max int)
returns text language sql stable set search_path = public as $$
  select left('[TEXTLÄGE] [KLASS:skriva] [UTREDNING ' || a.id || '] Utred ett tekniskt ärende i Zeus (261), försök '
    || p_forsok || ' av ' || p_max || '. '
    || case when a.kalla = 'system_ci'
            then 'Samma röda CI-jobb kommer igen i flera ordrar och hos flera byggare. Pröva båda möjligheterna: att felet ligger i Zeus egen byggkedja (molnbygget, cloud/projektpr.py), projektmallen eller CI, och att det ligger i byggarnas kod. Säg vilket bevisen visar. '
            when a.kalla = 'samma_fel'
            then 'Samma fel har kommit två gånger i samma byggdel. Ta reda på orsaken innan något körs igen: läs felen, jämför försöken och avgör om felet ligger i ordern, koden, mallen, byggkedjan eller miljön. '
            when a.kalla = 'stoppvakt'
            then 'Ett uppdrag ligger i felkön. Avgör om felet är tillfälligt (kör igen), ligger i uppdraget (avfärda) eller i Zeus. '
            else 'Utred händelsen, påverkan och orsaken. ' end
    || 'Ändra ingen kod, mergea inget och fråga ingen människa. Ärendet finns i blocket nedan.'
    || zeus_miljo_underlag('Ärende ' || a.id || ' (' || a.klass || ', ' || a.kalla || ', ' || a.signatur || '): ' || a.rubrik
                           || '. ' || a.beskrivning || coalesce(' Nästa åtgärd: ' || a.nasta_atgard, '')
                           || coalesce(' Order: ' || a.order_id, '') || coalesce(' Uppdrag: ' || a.task_id, ''))
    || E'\n\nAvsluta svaret med exakt två rader:\nÅTGÄRD: KÖR_IGEN (orsaken är borta eller tillfällig), VÄNTA (orsaken är '
    || 'känd och måste rättas i Zeus först), AVFÄRDA (uppdraget är fel), STÄNG (inget att göra) eller ÄGAREN\n'
    || 'ORSAK: TEKNISK, BUDGET (över det gemensamma månadstaket), NYCKEL (en nyckel eller ett konto saknas) eller '
    || 'RIKTNING (projektets riktning). ÄGAREN gäller bara med BUDGET, NYCKEL eller RIKTNING.', 6000)
$$;
revoke all on function zeus_utredning_mal(zeus_arende, int, int) from public, anon, authenticated, service_role;

-- ================================================================ 3. utredningen

-- Lägger ett utredningsuppdrag för ärendet, eller null när det inte ska utredas nu (se punkt 1 i huvudet).
create or replace function zeus_utredning_starta(p_arende uuid, p_via text default 'svep')
returns uuid language plpgsql security definer set search_path = public as $$
declare
  a zeus_arende;
  v_max int := least(greatest(coalesce((zeus_installning('utredning.max_forsok') #>> '{}')::int, 2), 0), 3);
  v_tak numeric := least(greatest(coalesce((zeus_installning('utredning.tak_sek') #>> '{}')::numeric, 20), 1), 500);
  v_n int;
  v_inbl jsonb;
  v_val jsonb;
  v_task uuid;
  v_id uuid;
begin
  if zeus_incident_261_av() or coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) or v_max = 0 then
    return null;
  end if;
  select * into a from zeus_arende where id = p_arende for update;
  if a.id is null or a.status <> 'oppen' or a.klass = 'info' or a.ansvarig = 'agaren'
     or (a.klass = 'arbete' and a.ansvarig <> 'zeus') then
    return null;
  end if;
  -- Dedupe: en pågående per ärende, en klar eller ångrad startas aldrig om, högst v_max försök.
  if exists (select 1 from zeus_utredning u where u.arende_id = a.id and u.status in ('pagar', 'klar', 'avbruten')) then
    return null;
  end if;
  select count(*) into v_n from zeus_utredning u where u.arende_id = a.id;
  if v_n >= v_max then
    return null;
  end if;
  v_inbl := zeus_utredning_inblandade(a.id);
  v_val := zeus_utredning_valj_modell(v_inbl);
  if v_val is null then
    -- Ingen modell kan anropas i arbetsytan zeus: en nyckel saknas (BK-C). Ingen fråga; ärendet säger det.
    update zeus_arende
       set ansvarig = 'agaren', uppdaterad_at = now(),
           nasta_atgard = 'Behöver ägaren (261, nyckel): ingen modell kan anropas för utredningen i arbetsytan zeus. Lägg till en nyckel.',
           utfall = left(coalesce(utfall || ' ', '') || 'Utredningen kunde inte starta: ingen anropbar modell (261).', 2000)
     where id = a.id;
    perform zeus_utredning_logga('utredning', a.project_id, 'agaren:' || a.id, 'oppen', 'agaren',
      'Ärendet kan inte utredas: ingen modell kan anropas i arbetsytan zeus. Orsaken är en nyckel; ärendet behöver ägaren (261).',
      jsonb_build_object('arende', a.id, 'orsak', 'nyckel', 'inblandade', v_inbl));
    return null;
  end if;
  insert into agent_tasks (goal, workspace_id)
  values (zeus_utredning_mal(a, v_n + 1, v_max), (select id from zeus_workspaces where slug = 'zeus'))
  returning id into v_task;
  insert into zeus_utredning (arende_id, forsok, task_id, leverantor, modell, uteslutna, avslappad, tak_sek)
  values (a.id, v_n + 1, v_task, v_val ->> 'leverantor', v_val ->> 'modell',
          array(select jsonb_array_elements_text(v_inbl -> 'leverantorer')), (v_val ->> 'avslappad')::boolean, v_tak)
  returning id into v_id;
  update zeus_arende
     set status = 'pagar', forsok = forsok + 1, uppdaterad_at = now(),
         nasta_atgard = left('Utredning (261) ' || (v_n + 1) || ' av ' || v_max || ' pågår med ' || (v_val ->> 'leverantor') || '/'
                             || (v_val ->> 'modell') || ', tak ' || v_tak || ' kr.', 1000)
   where id = a.id;
  perform zeus_utredning_logga('utredning', a.project_id, 'utredning:' || v_id, a.status, 'pagar',
    'Zeus utreder ärendet själv (261) med ' || (v_val ->> 'leverantor') || '/' || (v_val ->> 'modell')
    || case when (v_val ->> 'avslappad')::boolean then ' (ingen annan leverantör kan anropas: en annan modell hos en inblandad leverantör)'
            else ', en annan leverantör än de inblandade' end
    || ', tak ' || v_tak || ' kr, försök ' || (v_n + 1) || ' av ' || v_max || '.',
    jsonb_build_object('arende', a.id, 'utredning', v_id, 'task', v_task, 'leverantor', v_val ->> 'leverantor',
                       'modell', v_val ->> 'modell', 'avslappad', (v_val ->> 'avslappad')::boolean, 'tak_sek', v_tak,
                       'inblandade', v_inbl, 'via', p_via));
  insert into agent_events (task_id, event_type, data)
  values (v_task, 'utredning_261_start', jsonb_build_object('arende', a.id, 'utredning', v_id, 'leverantor', v_val ->> 'leverantor',
                                                             'modell', v_val ->> 'modell', 'avslappad', (v_val ->> 'avslappad')::boolean,
                                                             'tak_sek', v_tak, 'via', p_via));
  return v_id;
end $$;
revoke all on function zeus_utredning_starta(uuid, text) from public, anon, authenticated, service_role;
grant execute on function zeus_utredning_starta(uuid, text) to service_role;

-- 251:s riktningsfråga, högst en per ärende (punkt 1): när utredningen misslyckats alla gånger, när den avfärdade
-- uppdraget, när rättningarna är slut eller när ett löst systemfel kommer igen inom fönstret. Ordern står stoppad.
create or replace function zeus_utredning_riktning(p_arende uuid, p_order uuid, p_skal text)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  v_id uuid;
begin
  if exists (select 1 from zeus_sjalvandring s where s.vad = 'utredning' and s.nyckel = 'riktning:' || p_arende) then
    return null;
  end if;
  select * into o from zeus_byggorder where id = p_order;
  if o.id is null then
    return null;
  end if;
  begin
    v_id := zeus_agarbeslut_skapa_v2(jsonb_build_object(
      'typ', 'ovrigt', 'fragat_av', 'zeus', 'project_id', o.project_id, 'prioritet', 'normal', 'kategori', 'riktning',
      'rubrik', left('Del ' || o.del_nr || ' behöver en riktning: ' || o.titel, 200),
      'forklaring', left(p_skal || ' Gaffel: riktning. Ärende ' || p_arende || E'.\nOrder ' || o.id || '.', 4000),
      'rekommendation', 'Bestäm riktningen för delen: dela den eller ändra ordern i en ny version av planen.',
      'risk', 'Delen står still tills du har bestämt riktningen.',
      'alternativ', jsonb_build_array('Dela delen', 'Ändra ordern', 'Avbryt delen'),
      'vid_ja', 'Claude föreslår en ny version av planen för delen.',
      'vid_nej', 'Delen står kvar stoppad.'));
  exception when others then
    v_id := null;  -- en redan öppen fråga räcker
  end;
  perform zeus_utredning_logga('utredning', o.project_id, 'riktning:' || p_arende, 'utredning', 'riktning',
    left('Zeus slutar försöka och ställer 251:s riktningsfråga (261): ' || p_skal, 2000),
    jsonb_build_object('arende', p_arende, 'order', o.id, 'fraga', v_id));
  return v_id;
end $$;
revoke all on function zeus_utredning_riktning(uuid, uuid, text) from public, anon, authenticated, service_role;

-- Rättningen som granskningen annars hade lagt (251:s), med utredningens utfall i målet, inom bygge.max_rattningar
-- (som 251). När rättningarna är slut läggs ingen order: ordern står stoppad och riktningsfrågan ställs. Ordern är stoppad.
create or replace function zeus_utredning_rattning(o zeus_byggorder, p_arende uuid, p_utfall text)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_ny uuid;
  v_ci text := zeus_nasta_atgard_ci_avsnitt(o.utfall);
  v_max int := coalesce((zeus_installning('bygge.max_rattningar') #>> '{}')::int, 2);
begin
  if not (o.forsok < v_max) then
    perform zeus_utredning_riktning(p_arende, o.id,
      'Del ' || o.del_nr || ' underkändes ' || (o.forsok + 1) || ' gånger och rättningarna (bygge.max_rattningar ' || v_max
      || ') är slut efter Zeus utredning (261): ' || left(coalesce(p_utfall, ''), 600));
    return null;
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = 'underkand', uppdaterad_at = now() where id = o.id and status = 'stoppad';
  insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, foregaende, titel, mal, klart_nar, sokvagar, budget_sek)
  values (o.plan_id, o.project_id, o.del_nr, o.forsok + 1, o.id, o.titel,
          left(left(o.mal, 2400) || coalesce(E'\n\n' || v_ci, '')
               || E'\n\nUtredning (261): ' || left(coalesce(p_utfall, 'orsaken är utredd'), 600)
               || E'\n\nRättning ' || (o.forsok + 1) || '. Granskningen underkände förra försöket: ' || coalesce(o.utfall, ''), 4000),
          o.klart_nar, o.sokvagar, o.budget_sek)
  returning id into v_ny;
  perform set_config('zeus.byggorder_fn', '', true);
  return v_ny;
end $$;
revoke all on function zeus_utredning_rattning(zeus_byggorder, uuid, text) from public, anon, authenticated, service_role;

-- Släpper en väntande order: den går vidare som den hade gjort utan 261 (eller efter utredningen).
create or replace function zeus_utredning_slapp(p_hall bigint, p_hur text, p_utfall text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  h zeus_utredning_hall;
  o zeus_byggorder;
  v jsonb := '{}'::jsonb;
  v_ok boolean;
begin
  select * into h from zeus_utredning_hall where id = p_hall for update;
  if h.id is null or h.slappt_at is not null then
    return null;
  end if;
  select * into o from zeus_byggorder where id = h.order_id for update;
  if h.typ = 'forbedomning' then
    v_ok := case when h.task_id is not null then zeus_byggorder_kor_igen(h.task_id, h.order_id, true, 'zeus', 'utredning_261') else false end;
    -- Qodo på #625: väntan släpps bara när omstarten blev av. Körs uppdraget fortfarande, eller väntar det på 042:s
    -- omförsök, står väntan kvar med släppningen begärd (slapp_begard_at), och varje svep försöker igen tills den blir
    -- av, också när ärendet är stängt (förbedömningen stoppar under tiden). Finns inget att starta om (uppdraget
    -- saknas eller är klart) släpps väntan.
    if not v_ok and exists (select 1 from agent_tasks t where t.id = h.task_id
                              and t.status in ('pending', 'claimed', 'running', 'waiting_approval', 'failed')) then
      update zeus_utredning_hall set slapp_begard_at = coalesce(slapp_begard_at, now()),
             slapp_begard_hur = coalesce(slapp_begard_hur, left(p_hur, 500))  -- den första begärda orsaken behålls
       where id = h.id;
      return jsonb_build_object('kvar', true, 'kor_igen', false);
    end if;
    v := jsonb_build_object('kor_igen', v_ok);
  elsif o.status = 'stoppad' and h.fran_status = 'granskas' then
    v := jsonb_build_object('rattning', zeus_utredning_rattning(o, h.arende_id, p_utfall));
  elsif o.status = 'stoppad' then
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = h.fran_status, uppdaterad_at = now() where id = o.id;
    perform set_config('zeus.byggorder_fn', '', true);
    v := jsonb_build_object('status', h.fran_status);
  end if;
  update zeus_utredning_hall set slappt_at = now(), slappt_hur = left(p_hur, 500) where id = h.id;
  insert into agent_events (task_id, event_type, data)
  values (h.task_id, 'utredning_261_slappt', jsonb_build_object('order', h.order_id, 'arende', h.arende_id, 'typ', h.typ, 'hur', p_hur) || v);
  return v;
end $$;
revoke all on function zeus_utredning_slapp(bigint, text, text) from public, anon, authenticated, service_role;

-- Ett stopp i felkön som stoppvakten gjorde till ett ärende (regel 29): kör igen eller avfärda, som stoppvaktens svar.
create or replace function zeus_utredning_felko(p_arende uuid, p_kor_igen boolean)
returns int language plpgsql security definer set search_path = public as $$
declare
  s record;
  n int := 0;
  m int;
begin
  for s in select * from zeus_stoppvakt where arende_id = p_arende and typ = 'felko' loop
    perform set_config('zeus.uppdrag_fn', '1', true);
    if p_kor_igen then
      update agent_tasks
         set status = 'pending', i_felko = false, forsok = 0, nasta_forsok_at = null,
             claimed_by = null, claimed_at = null, started_at = null, completed_at = null,
             tidigare_kostnad_sek = coalesce(cost_sek, 0), tidigare_tokens_in = coalesce(tokens_in, 0),
             tidigare_tokens_out = coalesce(tokens_out, 0),
             felko_orsak = left(coalesce(felko_orsak, '') || ' Körs igen av Zeus efter utredningen (261).', 2000)
       where id = s.task_id and i_felko and status = 'failed' and felko_at = s.felko_at;
    else
      update agent_tasks
         set status = 'cancelled', i_felko = false,
             felko_orsak = left(coalesce(felko_orsak, '') || ' Avfärdad av Zeus efter utredningen (261).', 2000)
       where id = s.task_id and i_felko and status = 'failed' and felko_at = s.felko_at;
    end if;
    get diagnostics m = row_count;
    perform set_config('zeus.uppdrag_fn', '', true);
    if m > 0 then
      insert into agent_events (task_id, event_type, data)
      values (s.task_id, case when p_kor_igen then 'felko_kor_igen' else 'felko_avfarda' end,
              jsonb_build_object('aktor', 'zeus', 'via', 'utredning_261', 'arende', p_arende));
      n := n + 1;
    end if;
  end loop;
  return n;
end $$;
revoke all on function zeus_utredning_felko(uuid, boolean) from public, anon, authenticated, service_role;

-- Avslutar en utredning med status klar eller misslyckad och verkställer utfallet (punkt 1).
create or replace function zeus_utredning_avsluta(p_utredning uuid, p_status text, p_atgard text, p_orsak text, p_utfall text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  u zeus_utredning;
  a zeus_arende;
  h record;
  o zeus_byggorder;
  v_max int := least(greatest(coalesce((zeus_installning('utredning.max_forsok') #>> '{}')::int, 2), 0), 3);
  v_atgard text := coalesce(p_atgard, 'vanta');
  v_orsak text := coalesce(p_orsak, 'teknisk');
  v_utfall text := left(coalesce(nullif(btrim(p_utfall), ''), 'utan utfall'), 1500);
  v_kostnad numeric;
  v_res jsonb := '{}'::jsonb;
begin
  if p_status not in ('klar', 'misslyckad') then
    raise exception 'zeus_spärr: en utredning avslutas som klar eller misslyckad';
  end if;
  select * into u from zeus_utredning where id = p_utredning for update;
  if u.id is null or u.status <> 'pagar' then
    return null;
  end if;
  select * into a from zeus_arende where id = u.arende_id for update;
  -- ÄGAREN gäller bara för budget över taket, nycklar och riktning (AUTONOMI); annars är det en teknisk väntan.
  if v_atgard = 'agaren' and v_orsak = 'teknisk' then
    v_atgard := 'vanta';
  end if;
  if p_status = 'klar' and v_orsak in ('budget', 'nyckel', 'riktning') then
    v_atgard := 'agaren';
  end if;
  select coalesce(sum(l.kostnad_sek), 0) into v_kostnad from zeus_vaxel_log l
   where l.task_id = u.task_id and l.status in ('reserverad', 'klar', 'fel', 'osaker');
  update zeus_utredning
     set status = p_status, atgard = case when p_status = 'klar' then v_atgard end,
         orsak = case when p_status = 'klar' then v_orsak end, utfall = v_utfall, kostnad_sek = v_kostnad, avslutad_at = now()
   where id = u.id;
  if a.status not in ('oppen', 'pagar') then
    return jsonb_build_object('utredning', u.id, 'arende', a.id, 'arende_status', a.status);
  end if;
  if p_status = 'misslyckad' then
    -- Uppdraget lämnar felkön: svepet räknar försöket, stoppvakten frågar inte om det.
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set i_felko = false,
           felko_orsak = left(coalesce(felko_orsak, '') || ' Utredningens försök räknat av svepet (261).', 2000)
     where id = u.task_id and i_felko;
    perform set_config('zeus.uppdrag_fn', '', true);
    update zeus_arende
       set status = 'oppen', uppdaterad_at = now(),
           utfall = left('Utredning ' || u.forsok || ' av ' || v_max || ' misslyckades (261): ' || v_utfall, 2000),
           nasta_atgard = case when u.forsok < v_max then 'Zeus utreder igen med ett nytt försök (261).'
                               else 'Utredd ' || u.forsok || ' gånger utan resultat (261); står kvar som loggat ärende.' end
     where id = a.id;
    -- 251:s löfte: misslyckas utredningen alla gånger stannar Zeus och ställer en riktningsfråga för det som väntar
    -- (också ett systemfel), aldrig nya försök.
    if u.forsok >= v_max then
      for h in select * from zeus_utredning_hall where arende_id = a.id and slappt_at is null order by id limit 1 loop
        perform zeus_utredning_riktning(a.id, h.order_id,
          'Zeus utredning (261) av ärendet misslyckades ' || u.forsok || ' gånger: ' || v_utfall);
      end loop;
    end if;
    v_res := jsonb_build_object('arende_status', 'oppen');
  elsif v_atgard = 'agaren' then
    update zeus_arende
       set status = 'oppen', ansvarig = 'agaren', uppdaterad_at = now(), utfall = left(v_utfall, 2000),
           nasta_atgard = left('Behöver ägaren (261, ' || v_orsak || '): ' || v_utfall, 1000)
     where id = a.id;
    v_res := jsonb_build_object('arende_status', 'oppen', 'ansvarig', 'agaren');
  elsif v_atgard = 'kor_igen' then
    update zeus_arende set status = 'lost', stangd_at = now(), uppdaterad_at = now(),
           utfall = left('Utredd (261), kör igen: ' || v_utfall, 2000)
     where id = a.id;
    for h in select x.id from zeus_utredning_hall x where x.arende_id = a.id and x.slappt_at is null order by x.id loop
      perform zeus_utredning_slapp(h.id, 'utredningen: kör igen', v_utfall);
    end loop;
    v_res := jsonb_build_object('arende_status', 'lost', 'felko', zeus_utredning_felko(a.id, true));
  elsif v_atgard in ('avfarda', 'stang') then
    update zeus_arende set status = 'stangd', stangd_at = now(), uppdaterad_at = now(),
           utfall = left('Utredd (261), ' || case when v_atgard = 'avfarda' then 'avfärdad' else 'stängd' end || ': ' || v_utfall, 2000)
     where id = a.id;
    -- Inget lämnas stoppat i tysthet: STÄNG släpper det som väntade (inom 251:s gränser), AVFÄRDA ger en riktningsfråga.
    for h in select x.id, x.order_id from zeus_utredning_hall x where x.arende_id = a.id and x.slappt_at is null order by x.id loop
      if v_atgard = 'stang' then
        perform zeus_utredning_slapp(h.id, 'utredningen: stäng', v_utfall);
      else
        perform zeus_utredning_riktning(a.id, h.order_id, 'Zeus utredning (261) avfärdade ordern: ' || v_utfall);
      end if;
    end loop;
    v_res := jsonb_build_object('arende_status', 'stangd',
                                'felko', case when v_atgard = 'avfarda' then zeus_utredning_felko(a.id, false) else 0 end);
  else
    -- VÄNTA: orsaken är känd och rättas i Zeus först. Ärendet står öppet med utfallet; det som väntar väntar kvar.
    update zeus_arende set status = 'oppen', uppdaterad_at = now(), utfall = left('Utredd (261), väntar på rättning: ' || v_utfall, 2000),
           nasta_atgard = left('Rätta orsaken i Zeus och lös ärendet (zeus_utredning_klar eller zeus_arende_uppdatera): ' || v_utfall, 1000)
     where id = a.id;
    v_res := jsonb_build_object('arende_status', 'oppen');
  end if;
  insert into agent_events (task_id, event_type, data)
  values (u.task_id, 'utredning_261_klar', jsonb_build_object('arende', a.id, 'utredning', u.id, 'status', p_status,
                                                               'atgard', v_atgard, 'orsak', v_orsak, 'kostnad_sek', v_kostnad) || v_res);
  return jsonb_build_object('utredning', u.id, 'arende', a.id, 'status', p_status, 'atgard', v_atgard, 'orsak', v_orsak) || v_res;
end $$;
revoke all on function zeus_utredning_avsluta(uuid, text, text, text, text) from public, anon, authenticated, service_role;

-- Claude eller molnet avslutar en pågående utredning, eller löser ett ärende efter en rättning (VÄNTA): åtgärden
-- kor_igen, avfarda, stang eller agaren, som om utredningen hade svarat så.
create or replace function zeus_utredning_klar(p_arende uuid, p_atgard text, p_orsak text, p_utfall text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  u zeus_utredning;
  a zeus_arende;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: utredningar avslutas av Zeus';
  end if;
  if p_atgard not in ('kor_igen', 'vanta', 'agaren', 'avfarda', 'stang') or coalesce(p_orsak, 'teknisk') not in ('teknisk', 'budget', 'nyckel', 'riktning')
     or length(btrim(coalesce(p_utfall, ''))) < 10 then
    raise exception 'zeus_spärr: åtgärd, orsak och ett utfall (minst 10 tecken) krävs';
  end if;
  select * into a from zeus_arende where id = p_arende;
  if a.id is null then
    raise exception 'zeus_spärr: ärendet finns inte';
  end if;
  select * into u from zeus_utredning where arende_id = p_arende and status = 'pagar';
  if u.id is null then
    -- Ingen pågående: en manuell utredning med samma verkställning (loggas som en utredning utan uppdrag).
    insert into zeus_utredning (arende_id, forsok, leverantor, modell, tak_sek)
    values (p_arende, coalesce((select max(forsok) from zeus_utredning where arende_id = p_arende), 0) + 1, 'zeus', 'manuell', 1)
    returning * into u;
    if a.status not in ('oppen', 'pagar') then
      update zeus_arende set status = 'oppen', stangd_at = null where id = a.id;
    end if;
  end if;
  return zeus_utredning_avsluta(u.id, 'klar', p_atgard, coalesce(p_orsak, 'teknisk'), p_utfall);
end $$;
revoke all on function zeus_utredning_klar(uuid, text, text, text) from public, anon, authenticated, service_role;
grant execute on function zeus_utredning_klar(uuid, text, text, text) to service_role;

-- ================================================================ 4. regel 3: systematiskt CI-fel

-- Är CI-felet systematiskt i projektet? Ger system_ci-ärendet för signaturen inom fönstret (också ett löst eller
-- stängt: samma fel igen inom fönstret ger ingen ny utredning, granskningen ställer då riktningsfrågan), eller öppnar
-- det när gränsen nås nu: minst utredning.system_ci_antal ordrar med samma röda jobb inom fönstret, hos minst två olika
-- byggleverantörer. p_order är ordern som granskas nu och räknas med. Ett ärende som ägaren ångrade räknas inte.
create or replace function zeus_utredning_system_ci(o zeus_byggorder, p_motiv text)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_sig text := zeus_utredning_ci_signatur(o.project_id, p_motiv);
  v_antal int := greatest(coalesce((zeus_installning('utredning.system_ci_antal') #>> '{}')::int, 3), 2);
  v_timmar int := greatest(coalesce((zeus_installning('utredning.system_ci_timmar') #>> '{}')::int, 24), 1);
  v_id uuid;
  v_ordrar uuid[];
  v_lev text[];
  v_delar int;
  v_forsok bigint[];
  v_jobb text[] := zeus_nasta_atgard_ci_roda(p_motiv);
begin
  if v_sig is null then
    return null;
  end if;
  select id into v_id from zeus_arende
   where kalla = 'system_ci' and signatur = 'system_ci:' || v_sig
     and (status in ('oppen', 'pagar') or coalesce(stangd_at, now()) > now() - make_interval(hours => v_timmar))
     and coalesce(utfall, '') not like 'Flaggan system_ci ångrades%'
   order by (status in ('oppen', 'pagar')) desc, skapad_at desc limit 1;
  if v_id is not null then
    return v_id;
  end if;
  with x as (
    select b.id, b.plan_id, b.del_nr,
           coalesce((select f.provider from zeus_forsok f where f.order_id = b.id and f.provider is not null order by f.id desc limit 1),
                    b.bygg_leverantor) as lev
      from zeus_byggorder b
     where b.project_id = o.project_id and b.id <> o.id and b.status in ('underkand', 'stoppad')
       and b.uppdaterad_at > now() - make_interval(hours => v_timmar)
       and zeus_felsignatur(b.utfall) = 'ci_rod' and zeus_utredning_ci_signatur(b.project_id, b.utfall) = v_sig
    union all
    select o.id, o.plan_id, o.del_nr,
           coalesce((select f.provider from zeus_forsok f where f.order_id = o.id and f.provider is not null order by f.id desc limit 1),
                    o.bygg_leverantor))
  select array_agg(id), array_agg(distinct lev) filter (where lev is not null), count(distinct (plan_id, del_nr))
    into v_ordrar, v_lev, v_delar from x;
  if cardinality(v_ordrar) < v_antal or coalesce(cardinality(v_lev), 0) < 2 then
    return null;
  end if;
  v_id := zeus_arende_oppna(jsonb_build_object(
    'klass', 'incident', 'kalla', 'system_ci', 'signatur', 'system_ci:' || v_sig, 'project_id', o.project_id,
    'ansvarig', 'zeus',
    'rubrik', left('Systematiskt CI-fel: ' || array_to_string(v_jobb, ', ') || ' i ' || cardinality(v_ordrar) || ' ordrar', 200),
    'beskrivning', left('Samma röda CI-jobb (' || array_to_string(v_jobb, ', ') || ') i ' || cardinality(v_ordrar)
                        || ' ordrar de senaste ' || v_timmar || ' timmarna, hos ' || coalesce(cardinality(v_lev), 0)
                        || ' byggleverantörer (' || coalesce(array_to_string(v_lev, ', '), '-') || ') och i ' || v_delar
                        || ' delar. Felet följer inte byggaren: kedjans, mallens eller miljöns fel (261). Senaste: ' || p_motiv, 4000),
    'nasta_atgard', 'Utred Zeus egen byggkedja, projektmallen och CI; inga rättningar för signaturen tills ärendet är löst (261).',
    'underlag', jsonb_build_object('jobb', to_jsonb(v_jobb), 'ordrar', to_jsonb(v_ordrar), 'leverantorer', to_jsonb(coalesce(v_lev, '{}')),
                                   'delar', v_delar, 'timmar', v_timmar)));
  -- Försöken räknas inte mot byggarna: signaturen system_ci, det gamla värdet sparat (ångras med zeus_sjalvandring_angra).
  with u as (
    update zeus_forsok set felsignatur_fore = felsignatur, felsignatur = 'system_ci', systemfel = 'system_ci:' || v_sig
     where order_id = any(v_ordrar) and felsignatur = 'ci_rod' and systemfel is null and not testfall
    returning id)
  select coalesce(array_agg(id order by id), '{}') into v_forsok from u;
  perform zeus_utredning_logga('utredning', o.project_id, 'system_ci:' || v_sig, 'ci_rod', 'system_ci',
    'Samma röda CI-jobb i ' || cardinality(v_ordrar) || ' ordrar hos ' || coalesce(cardinality(v_lev), 0)
    || ' byggleverantörer: ett systematiskt fel i kedjan, mallen eller miljön (261). Inga rättningar för signaturen, och '
    || cardinality(v_forsok) || ' försök räknas inte mot byggarna.',
    jsonb_build_object('arende', v_id, 'signatur', 'system_ci:' || v_sig, 'ordrar', to_jsonb(v_ordrar), 'forsok', to_jsonb(v_forsok),
                       'leverantorer', to_jsonb(coalesce(v_lev, '{}')), 'jobb', to_jsonb(v_jobb)));
  return v_id;
end $$;
revoke all on function zeus_utredning_system_ci(zeus_byggorder, text) from public, anon, authenticated, service_role;

-- Nya försök för en order som väntar på ett system_ci-ärende märks vid insert (och räknas inte mot byggaren).
create or replace function zeus_forsok_systemfel()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_sig text;
begin
  if new.felsignatur is distinct from 'ci_rod' or new.testfall or new.order_id is null or new.systemfel is not null then
    return new;
  end if;
  select a.signatur into v_sig
    from zeus_utredning_hall h join zeus_arende a on a.id = h.arende_id
   where h.order_id = new.order_id and h.typ = 'system_ci' and a.kalla = 'system_ci'
     and h.slappt_at is null and a.status in ('oppen', 'pagar')
   order by h.id desc limit 1;
  if v_sig is not null then
    new.felsignatur_fore := new.felsignatur;
    new.felsignatur := 'system_ci';
    new.systemfel := v_sig;
  end if;
  return new;
end $$;
revoke all on function zeus_forsok_systemfel() from public, anon, authenticated, service_role;
drop trigger if exists zeus_forsok_systemfel on zeus_forsok;
create trigger zeus_forsok_systemfel before insert on zeus_forsok
  for each row execute function zeus_forsok_systemfel();

-- 249:s funktion. 261: ett försök som en flagga system_ci gäller räknas inte mot modellen (som miljöfel).
create or replace function zeus_forsok_underkant(p_resultat text, p_felsignatur text)
returns boolean language sql immutable set search_path = public as $$
  select (p_resultat = 'underkand' and coalesce(p_felsignatur, '') not in ('miljo', 'system_ci'))  -- 261: system_ci
      or (p_resultat = 'fel' and coalesce(p_felsignatur, '') in ('ingen_klar', 'avklippt', 'journal', 'inga_andringar', 'ci_rod', 'ovrigt',
                                                                  'kostnadstak', 'stegtak'))
$$;
revoke all on function zeus_forsok_underkant(text, text) from public, anon;

-- 251:s funktioner. 261: system_ci räknas inte som byggarens misslyckande (som miljo).
create or replace function zeus_nasta_atgard_leverantorer(p_order uuid)
returns text[] language sql stable set search_path = public as $$
  select coalesce(array_agg(distinct f.provider order by f.provider), '{}'::text[])
    from zeus_forsok f
   where f.order_id = any(zeus_nasta_atgard_kedja(p_order)) and f.resultat <> 'godkand' and f.provider is not null
     and not f.testfall and coalesce(f.felsignatur, '') not in ('miljo', 'system_ci') and not zeus_forsok_gammalt_bevis(f.felsignatur, f.skapad_at)
$$;
revoke all on function zeus_nasta_atgard_leverantorer(uuid) from public, anon, authenticated, service_role;

create or replace function zeus_nasta_atgard_niva(p_order uuid)
returns int language sql stable set search_path = public as $$
  select max(f.niva)
    from zeus_forsok f
   where f.order_id = any(zeus_nasta_atgard_kedja(p_order)) and f.resultat <> 'godkand' and f.provider is not null
     and not f.testfall and coalesce(f.felsignatur, '') not in ('miljo', 'system_ci') and not zeus_forsok_gammalt_bevis(f.felsignatur, f.skapad_at)
$$;
revoke all on function zeus_nasta_atgard_niva(uuid) from public, anon, authenticated, service_role;

-- 251:s trappa utan inaktuella bevis. 261: hela kedjan räknas (rättningar efter varandra), så att röda försök på samma
-- nivå höjer nivån också när varje rättning är en ny order. Äldre självtester (punkt 6) ser 251:s version.
create or replace function zeus_byggorder_trappsteg_aktuell(p_order uuid, p_min_niva int)
returns int language sql stable set search_path = public as $$
  select greatest(p_min_niva, coalesce((select max(niva) + 1 from (
           select niva from zeus_forsok
            where (order_id = p_order
                   or (not zeus_incident_261_av() and order_id = any(zeus_nasta_atgard_kedja(p_order))))  -- 261
              and niva between 1 and 3
              and (zeus_forsok_underkant(resultat, felsignatur)
                   or (not zeus_incident_261_av() and felsignatur = 'system_ci'))  -- 261: skyddet mot loopar räknar systemfelen
              and not zeus_forsok_gammalt_bevis(felsignatur, skapad_at)
            group by niva having count(*) >= 2) x), 1))
$$;
revoke all on function zeus_byggorder_trappsteg_aktuell(uuid, int) from public, anon, authenticated, service_role;

-- 249:s vy. 261: en order med ett försök som en flagga system_ci gäller räknas som ett miljöfel (inte mot modellen).
create or replace view zeus_modell_effektivitet with (security_invoker = true) as
select o.klass, o.bygg_leverantor as leverantor, o.bygg_modell as modell,
       count(*) filter (where not m.miljo) as ordrar,
       count(*) filter (where o.status = 'godkand') as godkanda,
       round(100.0 * count(*) filter (where o.status = 'godkand') / nullif(count(*) filter (where not m.miljo), 0), 1) as andel_godkanda,
       round((avg(o.forsok) filter (where not m.miljo))::numeric, 2) as snitt_rattning,
       round(sum(coalesce(o.kostnad_sek, 0)) / nullif(count(*) filter (where o.status = 'godkand'), 0), 2)
         as kostnad_per_godkand_sek,
       percentile_cont(0.5) within group (order by extract(epoch from (o.uppdaterad_at - o.created_at)))
         as median_sekunder
from zeus_byggorder o
cross join lateral (select o.status <> 'godkand'
                           and (zeus_felsignatur(o.utfall) = 'miljo'
                                or exists (select 1 from zeus_forsok f where f.order_id = o.id and f.felsignatur = 'system_ci')) as miljo) m  -- 261
where o.status in ('godkand', 'underkand', 'stoppad') and o.bygg_modell is not null
  and (public.is_admin() or zeus_request_role() in ('service_role', ''))
group by o.klass, o.bygg_leverantor, o.bygg_modell;
revoke all on zeus_modell_effektivitet from public, anon;
grant select on zeus_modell_effektivitet to authenticated, service_role;

-- ================================================================ 5. regel 2 och 3: krokarna och kopiorna


-- Håller en order i väntan på en utredning (status stoppad, eller som den är för förbedömningen) och startar utredningen.
create or replace function zeus_utredning_hall_lagg(o zeus_byggorder, p_arende uuid, p_typ text, p_motiv text)
returns bigint language plpgsql security definer set search_path = public as $$
declare v_id bigint;
begin
  if exists (select 1 from zeus_utredning_hall where order_id = o.id and slappt_at is null) then
    return (select id from zeus_utredning_hall where order_id = o.id and slappt_at is null);
  end if;
  if p_typ <> 'forbedomning' then
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'stoppad', utfall = coalesce(left(p_motiv, 2000), utfall), uppdaterad_at = now() where id = o.id;
    perform set_config('zeus.byggorder_fn', '', true);
  end if;
  insert into zeus_utredning_hall (order_id, arende_id, typ, fran_status, task_id, motivering)
  values (o.id, p_arende, p_typ, o.status, o.task_id, left(p_motiv, 2000))
  returning id into v_id;
  perform zeus_utredning_logga('utredning', o.project_id, 'hall:' || o.id, o.status,
    case when p_typ = 'forbedomning' then 'vantar' else 'stoppad' end,
    case p_typ when 'riktning' then 'Samma fel igen efter utredningen: ordern stannar och ägaren får riktningsfrågan (261).'
               when 'system_ci' then 'Ordern väntar på utredningen av ett systematiskt CI-fel; ingen rättning för signaturen (261).'
               when 'granskning' then 'Samma röda CI-jobb två gånger i kedjan: utredning före en ny rättning (261).'
               else 'Samma fel två gånger eller trappan slut: utredning före ett nytt försök eller en ny byggare (261).' end,
    jsonb_build_object('order', o.id, 'arende', p_arende, 'typ', p_typ, 'hall', v_id, 'task', o.task_id));
  return v_id;
end $$;
revoke all on function zeus_utredning_hall_lagg(zeus_byggorder, uuid, text, text) from public, anon, authenticated, service_role;

-- Regel 2 och 3 i granskningen: CI-felet är systematiskt, eller samma röda jobb underkände redan en tidigare order i
-- kedjan. Ger svaret när ordern ska vänta på en utredning i stället för en rättning, annars null (251:s väg).
create or replace function zeus_utredning_granskning(o zeus_byggorder, p_motiv text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_sig text;
  v_arende uuid;
  v_typ text;
begin
  if zeus_incident_261_av() or o.status <> 'granskas' or zeus_felsignatur(p_motiv) <> 'ci_rod' then
    return null;
  end if;
  v_sig := zeus_utredning_ci_signatur(o.project_id, p_motiv);
  if v_sig is null then
    return null;
  end if;
  v_arende := zeus_utredning_system_ci(o, p_motiv);
  if v_arende is not null and (select status from zeus_arende where id = v_arende) not in ('oppen', 'pagar') then
    -- Samma systemfel igen inom fönstret efter att ärendet lösts eller stängts: ingen ny utredning och inga nya försök;
    -- ordern stannar och ägaren får 251:s riktningsfråga (en per ärende).
    perform zeus_utredning_hall_lagg(o, v_arende, 'riktning', p_motiv);
    perform zeus_utredning_riktning(v_arende, o.id,
      'Samma systematiska CI-fel (' || array_to_string(zeus_nasta_atgard_ci_roda(p_motiv), ', ') || ') kom igen inom '
      || coalesce((zeus_installning('utredning.system_ci_timmar') #>> '{}'), '24') || ' timmar efter Zeus utredning (261).');
    return jsonb_build_object('status', 'stoppad', 'utredning_arende', v_arende, 'regel', '261:riktning');
  elsif v_arende is not null then
    v_typ := 'system_ci';
  elsif exists (select 1 from zeus_byggorder b
                 where b.id = any(zeus_nasta_atgard_kedja(o.id)) and b.id <> o.id and b.status in ('underkand', 'stoppad')
                   and zeus_felsignatur(b.utfall) = 'ci_rod' and zeus_utredning_ci_signatur(b.project_id, b.utfall) = v_sig)
        and not exists (select 1 from zeus_arende a join zeus_utredning u on u.arende_id = a.id
                         where a.kalla = 'samma_fel' and a.signatur = 'ci:' || o.plan_id || ':' || o.del_nr || ':' || v_sig
                           and u.status in ('klar', 'avbruten')) then
    v_typ := 'granskning';
    v_arende := zeus_arende_oppna(jsonb_build_object(
      'klass', 'incident', 'kalla', 'samma_fel', 'signatur', 'ci:' || o.plan_id || ':' || o.del_nr || ':' || v_sig,
      'project_id', o.project_id, 'order_id', o.id, 'task_id', o.task_id, 'ansvarig', 'zeus',
      'rubrik', left('Samma röda CI-jobb två gånger: del ' || o.del_nr || ' ' || o.titel, 200),
      'beskrivning', left('Del ' || o.del_nr || ' underkändes igen med samma röda jobb ('
                          || array_to_string(zeus_nasta_atgard_ci_roda(p_motiv), ', ')
                          || '). Zeus utreder orsaken innan en ny rättning läggs (261). ' || p_motiv, 4000),
      'nasta_atgard', 'Utred orsaken före en ny rättning eller en ny byggare (261).',
      'underlag', jsonb_build_object('jobb', to_jsonb(zeus_nasta_atgard_ci_roda(p_motiv)),
                                     'leverantorer', to_jsonb(zeus_nasta_atgard_leverantorer(o.id)))));
    -- Byggarens underkännande räknas som förut (växelns omdöme, 189): underkänd först, sedan stoppad.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'underkand', utfall = left(p_motiv, 2000), uppdaterad_at = now() where id = o.id;
    perform set_config('zeus.byggorder_fn', '', true);
  else
    return null;
  end if;
  perform zeus_utredning_hall_lagg(o, v_arende, v_typ, p_motiv);
  -- Väntande rättningar för samma systematiska fel stoppas också (ingen rättning för signaturen tills ärendet är löst).
  if v_typ = 'system_ci' then
    perform zeus_utredning_hall_lagg(b, v_arende, 'system_ci', null)
       from zeus_byggorder b
      where b.project_id = o.project_id and b.status = 'planerad' and b.id <> o.id
        and b.foregaende in (select (jsonb_array_elements_text(x.underlag -> 'ordrar'))::uuid from zeus_arende x where x.id = v_arende)
        and not exists (select 1 from agent_tasks t where t.id = b.task_id and t.status in ('claimed', 'running', 'waiting_approval'))
        and not exists (select 1 from zeus_moln_korningar k where k.byggorder_id = b.id and k.status in ('begard', 'startad'));
  end if;
  perform zeus_utredning_starta(v_arende, 'granskning');
  return jsonb_build_object('status', 'stoppad', 'utredning_arende', v_arende, 'regel', '261:' || v_typ);
end $$;
revoke all on function zeus_utredning_granskning(zeus_byggorder, text) from public, anon, authenticated, service_role;

-- Regel 2 i förbedömningen: samma fel två gånger i rad (inte miljö, system_ci) eller trappan slut för en order utan
-- ägarval. Ger stoppet med en utredning, eller null (251:s väg: ingen regel, eller utredningen är gjord).
create or replace function zeus_utredning_forbedomning(o zeus_byggorder, p_task uuid, b jsonb, v_agar jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_senaste zeus_forsok[];
  v_fall text;
  v_sig text;
  v_arende uuid;
  v_hall zeus_utredning_hall;
  v_niva int;
  v_signatur text;
begin
  if zeus_incident_261_av() or o.id is null then
    return null;
  end if;
  -- En order som redan väntar på en utredning byggs inte.
  select * into v_hall from zeus_utredning_hall where order_id = o.id and slappt_at is null;
  if v_hall.id is not null then
    return jsonb_build_object('bygg', false, 'utredning_arende', v_hall.arende_id,
      'orsak', 'Förbedömningen (261): ordern väntar på utredningen i ärende ' || v_hall.arende_id || '; inget nytt försök förrän den är klar.');
  end if;
  if v_agar ->> 'modell' is not null or coalesce(v_agar ? 'dela', false) or coalesce((b ->> 'dela')::boolean, false) then
    return null;
  end if;
  begin
    v_niva := least(greatest((b ->> 'min_niva')::int, 1), 3);
  exception when others then
    return null;  -- 251 nekar formatet
  end;
  select array_agg(f order by f.id desc) into v_senaste
    from (select * from zeus_forsok where order_id = o.id and resultat <> 'godkand'
            and not zeus_forsok_gammalt_bevis(felsignatur, skapad_at) order by id desc limit 2) f;
  if coalesce(array_length(v_senaste, 1) = 2 and v_senaste[1].felsignatur = v_senaste[2].felsignatur
              and v_senaste[1].niva is distinct from v_senaste[2].niva, false) then
    if coalesce(v_senaste[1].felsignatur, '') not in ('miljo', 'system_ci') then
      v_fall := 'samma_fel';
      v_sig := coalesce(v_senaste[1].felsignatur, 'okant');
    end if;
  elsif zeus_byggorder_trappsteg_aktuell(o.id, v_niva) > 3 then
    v_fall := 'trappan';
    v_sig := 'trappan';
  end if;
  if v_fall is null then
    return null;
  end if;
  v_signatur := 'forbedomning:' || o.plan_id || ':' || o.del_nr || ':' || v_sig;
  if exists (select 1 from zeus_arende a join zeus_utredning u on u.arende_id = a.id
              where a.kalla = 'samma_fel' and a.signatur = v_signatur and u.status in ('klar', 'avbruten'))
     or (select count(*) from zeus_arende a join zeus_utredning u on u.arende_id = a.id
          where a.kalla = 'samma_fel' and a.signatur = v_signatur)
        >= least(greatest(coalesce((zeus_installning('utredning.max_forsok') #>> '{}')::int, 2), 0), 3)
     or not exists (select 1 from agent_tasks t where t.id = p_task and t.status = 'running') then
    -- Utredningen är gjord eller misslyckades alla gånger, eller uppdraget körs inte (stänger i osäkra fall): 251:s väg.
    return null;
  end if;
  v_arende := zeus_arende_oppna(jsonb_build_object(
    'klass', 'incident', 'kalla', 'samma_fel', 'signatur', v_signatur,
    'project_id', o.project_id, 'order_id', o.id, 'task_id', p_task, 'ansvarig', 'zeus',
    'rubrik', left(case when v_fall = 'samma_fel' then 'Samma fel (' || v_sig || ') två gånger: del ' else 'Trappan är slut: del ' end
                   || o.del_nr || ' ' || o.titel, 200),
    'beskrivning', left(case when v_fall = 'samma_fel'
                             then 'Samma fel (' || v_sig || ') två gånger i rad på olika nivåer (försök ' || v_senaste[2].id || ' och ' || v_senaste[1].id || ')'
                             else 'Nivå 3 har underkänts två gånger i kedjan' end
                        || '. Zeus utreder orsaken innan delen körs igen eller byter byggare (261).', 4000),
    'nasta_atgard', 'Utred orsaken före ett nytt försök eller en ny byggare (261).',
    'underlag', jsonb_build_object('fall', v_fall, 'felsignatur', v_sig, 'leverantorer', to_jsonb(zeus_nasta_atgard_leverantorer(o.id)),
                                   'forsok', to_jsonb(array(select (x).id from unnest(coalesce(v_senaste, '{}')) x)))));
  perform zeus_utredning_hall_lagg(o, v_arende, 'forbedomning', null);
  perform zeus_utredning_starta(v_arende, 'forbedomning');
  insert into agent_events (task_id, event_type, data) values (p_task, 'byggorder_forbedomning_stopp',
    jsonb_build_object('order', o.id, 'orsak', 'utredning_261', 'fall', v_fall, 'arende', v_arende));
  return jsonb_build_object('bygg', false, 'utredning_arende', v_arende, 'utredning', v_fall,
    'orsak', 'Förbedömningen (261): ' || case when v_fall = 'samma_fel' then 'samma fel (' || v_sig || ') två gånger' else 'trappan är slut' end
             || '; Zeus utreder orsaken (ärende ' || v_arende || ') innan delen körs igen. Ingen ny byggare och ingen fråga.');
end $$;
revoke all on function zeus_utredning_forbedomning(zeus_byggorder, uuid, jsonb, jsonb) from public, anon, authenticated, service_role;

-- 251:s funktion (249:s förbedömning med 251:s utredning), kopierad i sin helhet; tillägget (261) är märkt 261.
create or replace function zeus_byggorder_forbedomning_spara(p_task uuid, p_bedomning jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  b jsonb := coalesce(p_bedomning, '{}'::jsonb);
  v_typ text; v_svar text; v_niva int; v_tin bigint; v_tout bigint; v_min numeric; v_risk text; v_dela boolean;
  v_forslag jsonb; v_mot text;
  v_est numeric;  -- 207: väntad tid i minuter (modellens bedömning och orderns egen historik)
  v_bid uuid;
  v_kvar numeric;
  v_steg int;
  v_per_niva jsonb;
  v_senaste zeus_forsok[];
  k record;
  v_klass text;
  gr jsonb;
  v_orsak text; v_rek text; v_alt jsonb; v_kost numeric;
  v_val jsonb;
  v_tidigare text;
  v_agar jsonb;  -- 210: ägarens val för ordern (zeus_beslut_overstyr), annars null
  v_auto_max numeric := coalesce((zeus_installning('bygge.tid_auto_max_min') #>> '{}')::numeric, 30);  -- 224
  v_tid uuid;  -- 224
  v_utforska int := coalesce((zeus_installning('bygge.modell_utforska_procent') #>> '{}')::int, 10);  -- 226
  v_tal int;  -- 226: orderns tal 0–99, samma som 189/190
  v_utf boolean := false;  -- 226: valet gjordes genom utforskning
  v_utf_avstod text;  -- 226: utforskningen prövades men modellen rymdes inte
  v_billigast text;  -- 226: trappans billigaste val när utforskningen valde en annan
  u record;  -- 226: den minst prövade kandidaten på steget
  v_provade bigint;  -- 226: avslutade byggförsök för den utforskade modellen
  v_hoj text;  -- 229
  v_upptagna text[];  -- 226: leverantörer med ett syskon i projektet som bygger, granskas eller körs
  v_x jsonb;  -- 227: ledig modell på nivån eller orderns eget val
  v_upptagen_billigast text;  -- 227: trappans billigaste val när dess leverantör var upptagen
  v_egen boolean := false;  -- 227: orderns eget modellval behölls, inget ledigt val på nivån
  v_vanta text;  -- 227: ordern väntar på en ledig leverantör
  v_vantetak boolean := false;  -- 227: taket för väntan är nått, ordern byggs som i 226
  v_vanta_av boolean := false;  -- 227: väntan är av (bygge.vanta_pa), ordern byggs som i 226
  v_n int;  -- 227: den här väntans nummer
  v_samma boolean;  -- 251: samma fel två gånger i rad på olika nivåer (inaktuella bevis räknas inte)
  v_utr text;  -- 251: utredningen som gäller (samma_fel, trappan eller order), annars null
  v_utr_niva int;  -- 251: den högsta nivån bland delens misslyckade försök
  v_misslyckade text[] := '{}';  -- 251: leverantörer med misslyckade försök på delen
  v_utr_order uuid;  -- 251: utredningsordern som tar över delen
  v_uppdrag agent_tasks;  -- 251: uppdraget som ersätts, låst
  v_utr_hinder text;  -- 251: varför utredningsordern inte kunde läggas
  v_vanta_niva int;  -- 251: nivån som utredningens väntan sparar (den bästa upptagna andra leverantörens)
  v_vanta_pa boolean := coalesce((zeus_installning('bygge.vanta_pa') #>> '{}')::boolean, false);  -- 251: som 227
  v_261 jsonb;  -- 261: utredningen före ett nytt försök
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnbygget sparar en förbedömning';
  end if;
  -- 229: låset för budgethöjningar först, före orderns rad (samma ordning som höjningarna).
  perform zeus_byggorder_budget_las((select x.id from zeus_byggorder x where x.task_id = p_task and x.status in ('planerad', 'byggs') limit 1));
  select * into o from zeus_byggorder where task_id = p_task and status in ('planerad', 'byggs') for update;
  if o.id is null then
    raise exception 'zeus_spärr: uppdraget har ingen order som planeras eller byggs';
  end if;
  -- 226: förbedömningar i samma projekt körs en i taget, så att två syskon inte väljer samma lediga leverantör utan
  -- att se varandras val. Transaktionslåset släpps när förbedömningen avslutas, även vid fel.
  perform pg_advisory_xact_lock(hashtext('zeus_forbedomning_projekt'), hashtext(o.project_id::text));
  -- 210: ägarens val gäller före Zeus eget. En godkänd tid från ägaren följer med till en rättningsorder.
  v_agar := zeus_byggorder_agarval(o.id);
  -- 261: samma fel två gånger eller trappan slut ger en utredning (regel 2), inte 251:s utredningsorder med en ny byggare.
  v_261 := zeus_utredning_forbedomning(o, p_task, b, v_agar);
  if v_261 is not null then
    return v_261;
  end if;
  if (v_agar ->> 'godkand_min') is not null and o.godkand_min is null then
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set godkand_min = (v_agar ->> 'godkand_min')::numeric where id = o.id returning * into o;
    perform set_config('zeus.byggorder_fn', '', true);
  end if;
  begin
    v_typ := coalesce(b ->> 'typ', 'kod');
    v_svar := b ->> 'svarighet';
    v_niva := (b ->> 'min_niva')::int;
    v_tin := (b ->> 'tokens_in')::bigint;
    v_tout := (b ->> 'tokens_out')::bigint;
    v_min := (b ->> 'minuter')::numeric;
    v_risk := b ->> 'risk_tid';
    v_dela := (b ->> 'dela')::boolean;
  exception when others then
    raise exception 'zeus_spärr: förbedömningen har fel format';
  end;
  v_forslag := coalesce(b -> 'delningsforslag', '[]'::jsonb);
  v_mot := left(btrim(coalesce(b ->> 'motivering', '')), 2000);
  if v_svar not in ('lag', 'medel', 'hog') or v_niva not between 1 and 3 or v_tin is null or v_tout is null
     or v_min is null or v_risk not in ('lag', 'medel', 'hog') or v_dela is null
     or v_typ not in ('kod', 'text', 'analys', 'research', 'bild', 'annat')
     or jsonb_typeof(v_forslag) <> 'array' or jsonb_array_length(v_forslag) > 6 or length(v_mot) < 10 then
    raise exception 'zeus_spärr: förbedömningen saknar fält eller har fel värden';
  end if;
  v_tin := greatest(1000, least(v_tin, 20000000));
  v_tout := greatest(100, least(v_tout, 2000000));
  v_min := least(v_min, 600);
  v_kvar := zeus_byggorder_kvar_sek(o.id);
  v_steg := zeus_byggorder_trappsteg_aktuell(o.id, v_niva);  -- 251: stopp vid kostnadstaket före 245 räknas inte
  -- Kostnad per nivå: billigaste anropbara modell på varje nivå.
  select coalesce(jsonb_object_agg(niva::text, prognos), '{}'::jsonb) into v_per_niva
    from (select f.niva, min(zeus_modell_prognos_tokens_sek(f.provider, f.model, v_tin, v_tout)) as prognos
            from zeus_modell_formaga f
           where f.vag = 'api' and zeus_modell_anropbar(f.provider, f.model)
           group by f.niva) x;
  select array_agg(f order by f.id desc) into v_senaste
    from (select * from zeus_forsok where order_id = o.id and resultat <> 'godkand'
            and not zeus_forsok_gammalt_bevis(felsignatur, skapad_at)  -- 251
          order by id desc limit 2) f;
  select string_agg('försök ' || f.id || ' (' || f.provider || '/' || f.model || ', nivå ' || coalesce(f.niva::text, '?') || '): '
                    || coalesce(f.felsignatur, f.resultat) || coalesce(' – ' || f.sammanfattning, ''), E'\n' order by f.id)
    into v_tidigare
    from (select * from zeus_forsok where order_id = o.id order by id desc limit 3) f;
  -- 251: nästa åtgärd i stället för stopp. Samma fel två gånger i rad (miljöfel undantagna, 249/250) eller slut på
  -- trappan ger en utredningsorder, högst en per plandel (zeus_nasta_atgard_tillaten). En utredningsorder som ännu inte
  -- har misslyckats (zeus_nasta_atgard_ar_utredning) byggs med en annan leverantör än kedjans.
  v_samma := coalesce(array_length(v_senaste, 1) = 2 and v_senaste[1].felsignatur = v_senaste[2].felsignatur
                      and v_senaste[1].niva is distinct from v_senaste[2].niva, false);
  if v_agar ->> 'modell' is null and not (case when v_agar ? 'dela' then (v_agar ->> 'dela')::boolean else v_dela end) then
    if (v_samma and v_senaste[1].felsignatur is distinct from 'miljo') or (not v_samma and v_steg > 3) then
      if zeus_nasta_atgard_tillaten(o.id) then
        v_utr := case when v_samma then 'samma_fel' else 'trappan' end;
      end if;
    elsif not v_samma and zeus_nasta_atgard_ar_utredning(o.id) then
      v_utr := 'order';
    end if;
  end if;
  -- 251: samma fel eller slut på trappan. Ordern avslutas som underkänd och en utredningsorder tar över med ett eget
  -- uppdrag (egna försök enligt governance.v1.json, inte det här uppdragets), samma budgetram och 245:s tak per
  -- körning (tid och steg). Uppdraget avslutas här (cancelled) och molnet loggar inget försök (vanta).
  if v_utr in ('samma_fel', 'trappan') and not exists (
       select 1 from zeus_modell_formaga f
        where f.vag = 'api' and f.niva >= v_niva and zeus_modell_anropbar(f.provider, f.model)
          and exists (select 1 from zeus_routing r where r.provider = f.provider and r.model = f.model
                        and r.klass in ('koda-liten', 'koda-stor'))
          and not f.provider = any(coalesce(zeus_nasta_atgard_leverantorer(o.id), '{}'::text[]))) then
    v_utr_hinder := 'nyckel';  -- ingen annan leverantör kan anropas: gaffeln nyckel nedan, ingen utredningsorder
    v_misslyckade := coalesce(zeus_nasta_atgard_leverantorer(o.id), '{}'::text[]);
    v_utr := null;
  end if;
  if v_utr in ('samma_fel', 'trappan') then
    -- Granskningen av #587 (Qodo): uppdraget låses och måste köras av den här körningen (running); det avslutas nedan
    -- bara om status, claimed_by och started_at är desamma som när det låstes. Körs det inte skapas ingen
    -- utredningsorder och förbedömningen stoppar som före 251 (203:s regel; stänger i osäkra fall, och 252:s självtest
    -- prövar loop-skyddet så med ett väntande uppdrag).
    select * into v_uppdrag from agent_tasks where id = p_task for update;
    if v_uppdrag.id is null or v_uppdrag.status <> 'running' then
      v_utr := null;
    end if;
  end if;
  if v_utr in ('samma_fel', 'trappan') then
    v_utr_order := zeus_nasta_atgard_utredningsorder(o.id, p_task, v_utr,
      case when v_utr = 'samma_fel'
           then 'Samma fel (' || v_senaste[1].felsignatur || ') två gånger i rad på olika nivåer (försök ' || v_senaste[2].id
                || ' och ' || v_senaste[1].id || ')'
           else 'Trappan är slut: nivå 3 har underkänts två gånger' end);
    if v_utr_order is not null then
      insert into zeus_byggorder_forbedomning (order_id, task_id, typ, svarighet, risk, min_niva, steg, tokens_in, tokens_out,
                                               minuter, risk_tid, dela, delningsforslag, motivering, kostnad_per_niva, bygg, val)
      values (o.id, p_task, v_typ, v_svar, zeus_byggorder_risk(o.id), v_niva, least(v_steg, 4), v_tin, v_tout, v_min, v_risk,
              v_dela, v_forslag, v_mot, v_per_niva, false,
              jsonb_build_object('orsak', 'Utredning (251): utredningsorder ' || v_utr_order, 'utredning', v_utr, 'utredningsorder', v_utr_order));
      perform set_config('zeus.uppdrag_fn', '1', true);
      update agent_tasks
         set status = 'cancelled', completed_at = now(), i_felko = false,
             error = left('Ersatt av utredningsorder ' || v_utr_order || ' (251).', 2000)
       where id = p_task and status = 'running'
         and claimed_by is not distinct from v_uppdrag.claimed_by and started_at is not distinct from v_uppdrag.started_at;
      if not found then
        raise exception 'zeus_spärr: uppdraget ändrades under förbedömningen (251)';
      end if;
      perform set_config('zeus.uppdrag_fn', '', true);
      return jsonb_build_object('bygg', false, 'vanta', true, 'utredning', v_utr, 'utredningsorder', v_utr_order,
                                'orsak', 'Förbedömningen (251): ' || v_utr || ', utredningsorder ' || v_utr_order || ' tar över delen.',
                                'delningsforslag', v_forslag);
    end if;
    v_utr := null;  -- ingen utredningsorder: förbedömningen stoppar som före 251
  end if;
  if v_utr is not null then
    v_steg := least(v_steg, 3);
  end if;

  if (case when v_agar ? 'dela' then (v_agar ->> 'dela')::boolean else v_dela end) then
    v_orsak := case when v_agar ? 'dela' then 'Ägarens val (210): delen ska delas. '
                    else 'Förbedömningen: delen bör delas. ' end || v_mot;
    v_rek := 'Godkänn delningen: Claude lägger en ny version av byggplanen med de föreslagna delarna.';
    v_alt := jsonb_build_array('Dela enligt förslaget', 'Kör ändå som en del', 'Avbryt delen');
  elsif v_agar ->> 'modell' is null and array_length(v_senaste, 1) = 2 and v_senaste[1].felsignatur = v_senaste[2].felsignatur
        and v_senaste[1].niva is distinct from v_senaste[2].niva and v_utr is null then  -- 251
    v_orsak := 'Samma fel (' || v_senaste[1].felsignatur || ') två gånger i rad på olika nivåer; Zeus slutar försöka.';
    v_rek := 'Låt Claude utreda felet och föreslå en ändrad order.';
    v_alt := jsonb_build_array('Claude utreder', 'Dela delen', 'Avbryt delen');
    if v_utr_hinder = 'nyckel' then  -- 251
      v_orsak := 'Samma fel (' || v_senaste[1].felsignatur || ') två gånger i rad på olika nivåer; utredningen (251) behöver en annan leverantör än '
                 || coalesce(nullif(array_to_string(v_misslyckade, ', '), ''), 'de som prövats')
                 || ', men ingen modell på nivå ' || v_niva || ' eller högre från en annan leverantör kan anropas. Gaffel: nyckel.';
      v_rek := 'Lägg till en nyckel för en annan leverantör på nivån i Kommandobryggan.';
      v_alt := jsonb_build_array('Lägg till nyckel', 'Dela delen', 'Avbryt delen');
    elsif zeus_nasta_atgard_anvand(o.id) then  -- 251: utredningen är gjord; det som återstår är en gaffel för ägaren
      v_orsak := 'Samma fel (' || v_senaste[1].felsignatur || ') två gånger i rad på olika nivåer, också efter Zeus utredning '
                 || 'med en annan leverantör (251); Zeus slutar försöka. Gaffel: riktning.';
      v_rek := 'Bestäm riktningen för delen: dela den eller ändra ordern i en ny version av planen.';
      v_alt := jsonb_build_array('Dela delen', 'Ändra ordern', 'Avbryt delen');
    end if;
  elsif v_agar ->> 'modell' is null and v_steg > 3 and v_utr is null then  -- 251
    v_orsak := 'Trappan är slut: nivå 3 har underkänts två gånger.';
    v_rek := 'Låt Claude utreda och föreslå en ändrad order eller delning.';
    v_alt := jsonb_build_array('Claude utreder', 'Dela delen', 'Avbryt delen');
    if v_utr_hinder = 'nyckel' then  -- 251
      v_orsak := 'Trappan är slut: nivå 3 har underkänts två gånger; utredningen (251) behöver en annan leverantör än '
                 || coalesce(nullif(array_to_string(v_misslyckade, ', '), ''), 'de som prövats')
                 || ', men ingen modell på nivå ' || v_niva || ' eller högre från en annan leverantör kan anropas. Gaffel: nyckel.';
      v_rek := 'Lägg till en nyckel för en annan leverantör på nivån i Kommandobryggan.';
      v_alt := jsonb_build_array('Lägg till nyckel', 'Dela delen', 'Avbryt delen');
    elsif zeus_nasta_atgard_anvand(o.id) then  -- 251
      v_orsak := 'Trappan är slut: nivå 3 har underkänts två gånger, också efter Zeus utredning med en annan leverantör (251). '
                 || 'Gaffel: riktning.';
      v_rek := 'Bestäm riktningen för delen: dela den eller ändra ordern i en ny version av planen.';
      v_alt := jsonb_build_array('Dela delen', 'Ändra ordern', 'Avbryt delen');
    end if;
  else
    if v_agar ->> 'modell' is not null then
      -- 210: ägarens modell, om den kan anropas. Trappan och billigaste valet styr inte; budget, tak och
      -- granskare från en annan leverantör kontrolleras som för Zeus eget val.
      select f.provider, f.model, f.niva, p.prognos,
             round(p.prognos / greatest(coalesce(zeus_modell_andel_godkanda(f.provider, f.model, 'bygg'), 1), 0.2), 2) as per_godkand
        into k
        from zeus_modell_formaga f
        cross join lateral (select zeus_modell_prognos_tokens_sek(f.provider, f.model, v_tin, v_tout) as prognos) p
       where f.vag = 'api' and f.provider = v_agar ->> 'leverantor' and f.model = v_agar ->> 'modell'
         and p.prognos is not null and zeus_modell_anropbar(f.provider, f.model);
    else
    -- 227: upptagna leverantörer räknas en gång före trappan (zeus_byggorder_upptagna, samma villkor som 226).
    v_upptagna := zeus_byggorder_upptagna(o.id);
    if v_utr is not null then
      -- 251: utredningsordern. Billigast per godkänt resultat bland modeller från leverantörer som inte misslyckades
      -- före den (den föregående orderns kedja, zeus_nasta_atgard_leverantorer) och inte har ett syskon som bygger; helst
      -- på minst den högsta nivån som misslyckades, annars på lägsta nivån eller högre. Ingen utforskning: utredningen
      -- är redan ett byte. Budget, tak och granskare prövas som för trappans val nedan.
      v_misslyckade := coalesce(zeus_nasta_atgard_leverantorer(o.foregaende), '{}');  -- felen före utredningsordern
      v_utr_niva := greatest(v_niva, coalesce(zeus_nasta_atgard_niva(o.foregaende), v_niva));
      select f.provider, f.model, f.niva, p.prognos,
             round(p.prognos / greatest(coalesce(zeus_modell_andel_godkanda(f.provider, f.model, 'bygg'), 1), 0.2), 2) as per_godkand
        into k
        from zeus_modell_formaga f
        cross join lateral (select zeus_modell_prognos_tokens_sek(f.provider, f.model, v_tin, v_tout) as prognos) p
       where f.vag = 'api' and f.niva >= v_niva and p.prognos is not null
         and exists (select 1 from zeus_routing r where r.provider = f.provider and r.model = f.model
                       and r.klass in ('koda-liten', 'koda-stor'))
         and zeus_modell_anropbar(f.provider, f.model)
         and not f.provider = any(v_misslyckade)
         and (not f.provider = any(coalesce(v_upptagna, '{}'::text[])) or zeus_byggorder_vantetak(o.id)
              or not v_vanta_pa)  -- 251: väntan är av (bygge.vanta_pa): den upptagna väljs, som trappans val i 227
       order by (f.niva >= v_utr_niva) desc, per_godkand, p.prognos, f.provider, f.model
       limit 1;
      -- Granskningen av #587 (Qodo): finns en anropbar annan leverantör som bara är upptagen av ett syskon väntar
      -- utredningen som 227 (tills taket för väntan är nått, då väljs den ändå); gaffeln nyckel gäller bara när ingen
      -- annan leverantör kan anropas alls. Väntan sparar nivån för den andra leverantör som valet ovan skulle ta om den
      -- vore ledig (samma villkor och ordning), inte valets tomma nivå: annars letar molnets urval
      -- (zeus_byggorder_vantar) efter en ledig modell på nivån null och släpper inte ordern förrän taket för väntan.
      if k.model is null then
        select f.niva into v_vanta_niva
          from zeus_modell_formaga f
          cross join lateral (select zeus_modell_prognos_tokens_sek(f.provider, f.model, v_tin, v_tout) as prognos) p
         where f.vag = 'api' and f.niva >= v_niva and p.prognos is not null
           and exists (select 1 from zeus_routing r where r.provider = f.provider and r.model = f.model
                         and r.klass in ('koda-liten', 'koda-stor'))
           and zeus_modell_anropbar(f.provider, f.model)
           and not f.provider = any(v_misslyckade)
         order by (f.niva >= v_utr_niva) desc,
                  round(p.prognos / greatest(coalesce(zeus_modell_andel_godkanda(f.provider, f.model, 'bygg'), 1), 0.2), 2),
                  p.prognos, f.provider, f.model
         limit 1;
        if v_vanta_niva is not null then
          v_vanta := 'Utredningen (251): alla anropbara leverantörer utom ' || coalesce(nullif(array_to_string(v_misslyckade, ', '), ''), '-')
                     || ' har ett syskon som bygger, granskas eller körs (' || array_to_string(v_upptagna, ', ') || ').';
        end if;
      end if;
    else
    -- Steget: billigast per godkänt resultat (prognos / andel godkända, minst 0,2), inom budget och tak.
    for i in v_steg..3 loop
      select f.provider, f.model, f.niva, p.prognos,
             round(p.prognos / greatest(coalesce(zeus_modell_andel_godkanda(f.provider, f.model, 'bygg'), 1), 0.2), 2) as per_godkand
        into k
        from zeus_modell_formaga f
        cross join lateral (select zeus_modell_prognos_tokens_sek(f.provider, f.model, v_tin, v_tout) as prognos) p
       where f.vag = 'api' and f.niva = i and p.prognos is not null
         and exists (select 1 from zeus_routing r where r.provider = f.provider and r.model = f.model
                       and r.klass in ('koda-liten', 'koda-stor'))
         and zeus_modell_anropbar(f.provider, f.model)
       order by per_godkand, p.prognos, f.provider, f.model
       limit 1;
      exit when k.model is not null;
      v_steg := i + 1;  -- ingen anropbar modell på steget: nästa nivå
    end loop;
    -- 227: nivån väljs som förut, utan hänsyn till syskon. Är trappans billigaste val hos en upptagen leverantör
    -- väljs den billigaste lediga modellen på samma nivå som ryms i budget och månadstak. Finns ingen behålls
    -- orderns eget modellval på samma villkor. Annars väntar ordern, tills taket för väntan är nått; då byggs den
    -- som i 226 med trappans val.
    if k.model is not null and k.provider = any(v_upptagna) then
      v_upptagen_billigast := k.provider || '/' || k.model;
      if zeus_byggorder_vantetak(o.id) then
        v_vantetak := true;
      else
        v_x := coalesce(zeus_byggorder_fri_modell(k.niva, v_tin, v_tout, v_upptagna, v_kvar),
                        zeus_byggorder_egen_modell(o.id, k.niva, v_tin, v_tout, v_upptagna, v_kvar));
        if v_x is not null then
          select v_x ->> 'provider' as provider, v_x ->> 'model' as model, (v_x ->> 'niva')::int as niva,
                 (v_x ->> 'prognos')::numeric as prognos, (v_x ->> 'per_godkand')::numeric as per_godkand
            into k;
          v_egen := coalesce((v_x ->> 'egen')::boolean, false);
        elsif not coalesce((zeus_installning('bygge.vanta_pa') #>> '{}')::boolean, false) then
          v_vanta_av := true;  -- 227: väntan är av (bygge.vanta_pa); trappans val gäller som i 226
        else
          v_vanta := 'Alla leverantörer med en modell på nivå ' || k.niva || ' som ryms i budget och tak har ett syskon '
                     || 'som bygger, granskas eller körs (' || array_to_string(v_upptagna, ', ') || '), och orderns eget val '
                     || coalesce(o.bygg_leverantor || '/' || o.bygg_modell, 'saknas') || ' kan inte användas.';
        end if;
      end if;
    end if;
    -- 229: väntar ordern (eller gäller trappans upptagna val för att väntan är av, bygge.vanta_pa) för att ingen ledig
    -- modell på nivån ryms i budgeten (227), men en ledig modell finns och dess prognos ryms i månadstaket, höjer Zeus
    -- budgeten själv (bristen gånger 1,2, inom planens återstod, månadstaken och 500 kr) och väljer den lediga modellen,
    -- så att ordern inte krockar med 211:s spärr. Ryms höjningen inte gäller 227 som förut. Inte i äldre självtester (201).
    if (v_vanta is not null or v_vanta_av) and coalesce(current_setting('zeus.modellbudget_prov', true), '') <> '1' then
      v_x := zeus_byggorder_fri_modell(k.niva, v_tin, v_tout, v_upptagna, null);
      if v_x is not null and (v_x ->> 'prognos')::numeric > v_kvar
         and zeus_modell_inom_tak(v_x ->> 'provider', v_x ->> 'model', (v_x ->> 'prognos')::numeric) then
        v_hoj := zeus_byggorder_budget_sjalv(o.id, o.budget_sek + ceil(((v_x ->> 'prognos')::numeric - v_kvar) * 1.2),
          'Förbedömningen (229): ' || (v_x ->> 'provider') || '/' || (v_x ->> 'model') || ' är ledig på nivå ' || k.niva
          || ' men väntas kosta ' || (v_x ->> 'prognos') || ' kr och ' || v_kvar || ' kr är kvar; Zeus höjer i stället för att vänta.',
          'forbedomning_vantan', jsonb_build_object('prognos_sek', (v_x ->> 'prognos')::numeric, 'kvar_sek', v_kvar, 'task', p_task,
                                                    'leverantor', v_x ->> 'provider', 'modell', v_x ->> 'model'));
        if v_hoj is null then
          select * into o from zeus_byggorder where id = o.id;
          v_kvar := zeus_byggorder_kvar_sek(o.id);
          select v_x ->> 'provider' as provider, v_x ->> 'model' as model, (v_x ->> 'niva')::int as niva,
                 (v_x ->> 'prognos')::numeric as prognos, (v_x ->> 'per_godkand')::numeric as per_godkand
            into k;
          v_egen := false;
          v_vanta := null;
          v_vanta_av := false;  -- 229: den lediga modellen gäller, inte den upptagna (211:s spärr)
        end if;
      end if;
    end if;
    -- 226: utforskning. I ungefär bygge.modell_utforska_procent % av ordrarna (samma tal ur orderns id som 189/190)
    -- väljs på steget den minst prövade modellen, med samma villkor som valet ovan. Minst prövad = färst avslutade
    -- byggförsök i zeus_forsok, oavsett resultat (även fel, tidstak och miljöfel); lika många: billigast per godkänt
    -- resultat. Det är utforskning bara när modellen skiljer sig från trappans billigaste val (alltså minst två
    -- kandidater). Inte vid ett omförsök efter ett försök som inte godkändes, på ordern eller på den föregående order
    -- som en rättningsorder pekar på (foregaende). Ryms modellen inte i budget eller månadstak gäller trappans val.
    -- En leverantör som har ett syskon i projektet som bygger, granskas eller har en aktiv körning (med sin
    -- bygg_leverantor eller sitt ägarval, samma villkor som 211:s spärr i zeus_moln_nasta_bygge) utforskas inte;
    -- utforskningen får inte ge två samtidiga byggen hos samma leverantör.
    v_tal := abs(('x' || substr(md5(o.id::text), 1, 7))::bit(28)::int) % 100;
    if v_tal < v_utforska
       and not exists (select 1 from zeus_forsok x where x.order_id in (o.id, o.foregaende) and x.resultat <> 'godkand') then
      select c.* into u
        from (select f.provider, f.model, f.niva, p.prognos,
                     round(p.prognos / greatest(coalesce(zeus_modell_andel_godkanda(f.provider, f.model, 'bygg'), 1), 0.2), 2) as per_godkand,
                     (select count(*) from zeus_forsok x
                       where x.provider = f.provider and x.model = f.model and x.uppgiftstyp = 'bygg') as provade
                from zeus_modell_formaga f
                cross join lateral (select zeus_modell_prognos_tokens_sek(f.provider, f.model, v_tin, v_tout) as prognos) p
               where f.vag = 'api' and f.niva = k.niva and p.prognos is not null
                 and exists (select 1 from zeus_routing r where r.provider = f.provider and r.model = f.model
                               and r.klass in ('koda-liten', 'koda-stor'))
                 and zeus_modell_anropbar(f.provider, f.model)
                 and not f.provider = any(v_upptagna)) c
       order by c.provade, c.per_godkand, c.prognos, c.provider, c.model
       limit 1;
      if u.model is null then
        v_utf_avstod := 'Alla leverantörer på steget har ett syskon som bygger, granskas eller körs. Trappans billigaste val gäller.';
      elsif (u.provider, u.model) is distinct from (k.provider, k.model) then
        if u.prognos <= v_kvar and zeus_modell_inom_tak(u.provider, u.model, u.prognos) then
          v_billigast := k.provider || '/' || k.model;
          v_provade := u.provade;
          k := u;
          v_utf := true;
          v_egen := false;  -- 227
        else
          v_utf_avstod := u.provider || '/' || u.model || ' (' || u.provade || ' avslutade byggförsök) väntas kosta ' || u.prognos
                          || ' kr; ' || v_kvar || ' kr kvar' ||
                          case when not zeus_modell_inom_tak(u.provider, u.model, u.prognos) then ', och modellens månadstak nås' else '' end
                          || '. Trappans billigaste val gäller.';
        end if;
      end if;
    end if;
    end if;  -- 251: utredningens val ovan, annars trappan
    end if;
    -- 227: ingen ledig leverantör. Ordern stoppas inte och ingen fråga ställs. Väntan sparas på förbedömningens
    -- rad (vanta, steg, upptagna), uppdraget lämnas tillbaka som väntande och molnets urval (zeus_byggorder_vantar)
    -- startar det inte igen förrän en leverantör med en modell på nivån är ledig och väntetiden har gått.
    if v_vanta is not null then
      v_n := coalesce((zeus_byggorder_vantan(o.id) ->> 'antal')::int, 0) + 1;
      insert into zeus_byggorder_forbedomning (order_id, task_id, typ, svarighet, risk, min_niva, steg, tokens_in, tokens_out,
                                               minuter, risk_tid, dela, delningsforslag, motivering, kostnad_per_niva, bygg, val)
      values (o.id, p_task, v_typ, v_svar, zeus_byggorder_risk(o.id), v_niva,
              coalesce(v_vanta_niva, k.niva),  -- 251: utredningens väntan har ingen vald modell (k.niva är null)
              v_tin, v_tout, v_min, v_risk,
              v_dela, v_forslag, v_mot, v_per_niva, false,
              jsonb_build_object('orsak', v_vanta, 'vanta', true, 'vanta_nr', v_n, 'upptagna', to_jsonb(v_upptagna)));
      perform set_config('zeus.uppdrag_fn', '1', true);
      update agent_tasks
         set status = 'pending', nasta_forsok_at = now() + zeus_byggorder_vantetid(v_n),
             claimed_by = null, claimed_at = null, started_at = null, completed_at = null,
             tidigare_kostnad_sek = coalesce(cost_sek, 0),
             tidigare_tokens_in = coalesce(tokens_in, 0),
             tidigare_tokens_out = coalesce(tokens_out, 0)
       where id = p_task and status = 'running';
      perform set_config('zeus.uppdrag_fn', '', true);
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'planerad', utfall = left('Väntar på en ledig leverantör (227): ' || v_vanta, 2000),
             uppdaterad_at = now()
       where id = o.id and status in ('planerad', 'byggs');
      perform set_config('zeus.byggorder_fn', '', true);
      insert into agent_events (task_id, event_type, data) values (p_task, 'byggorder_forbedomning_vantar',
        jsonb_build_object('order', o.id, 'orsak', v_vanta, 'upptagna', to_jsonb(v_upptagna), 'vanta_nr', v_n,
                           'nasta_forsok_at', (select nasta_forsok_at from agent_tasks where id = p_task)));
      return jsonb_build_object('bygg', false, 'vanta', true, 'orsak', 'Förbedömningen: ' || v_vanta,
                                'delningsforslag', v_forslag);
    end if;
    -- 229: ryms modellen inte i orderns återstående budget höjer Zeus budgeten själv med bristen gånger 1,2, inom
    -- planens återstående byggbudget, månadstaken och 500 kr. Höjningen loggas i zeus_sjalvandring och kan ångras;
    -- ingen fråga ställs. Ryms höjningen inte stoppar förbedömningen som förut. Inte i äldre självtester (201).
    if k.model is not null and k.prognos > v_kvar and zeus_modell_inom_tak(k.provider, k.model, k.prognos)
       and coalesce(current_setting('zeus.modellbudget_prov', true), '') <> '1' then
      v_hoj := zeus_byggorder_budget_sjalv(o.id, o.budget_sek + ceil((k.prognos - v_kvar) * 1.2),
        'Förbedömningen (229): ' || k.provider || '/' || k.model || ' (nivå ' || k.niva || ') väntas kosta ' || k.prognos
        || ' kr och ' || v_kvar || ' kr är kvar av orderns budget; Zeus höjer med bristen gånger 1,2.',
        'forbedomning', jsonb_build_object('prognos_sek', k.prognos, 'kvar_sek', v_kvar, 'task', p_task,
                                           'leverantor', k.provider, 'modell', k.model));
      if v_hoj is null then
        select * into o from zeus_byggorder where id = o.id;
        v_kvar := zeus_byggorder_kvar_sek(o.id);
      end if;
    end if;
    if k.model is null then
      v_orsak := case when v_agar ->> 'modell' is not null
                      then 'Ägarens val (210) ' || (v_agar ->> 'leverantor') || '/' || (v_agar ->> 'modell') || ' kan inte anropas.'
                      when v_utr is not null  -- 251: gaffel nyckel
                      then 'Utredningen (251) behöver en annan leverantör än ' || coalesce(nullif(array_to_string(v_misslyckade, ', '), ''), 'de som prövats')
                           || ', men ingen modell på nivå ' || v_niva || ' eller högre från en annan leverantör kan anropas. Gaffel: nyckel.'
                      else 'Ingen modell på nivå ' || v_niva || ' eller högre kan anropas.' end;
      v_rek := 'Lägg till en nyckel för en leverantör på nivån i Kommandobryggan.';
      v_alt := jsonb_build_array('Lägg till nyckel', 'Avbryt delen');
    elsif k.prognos > v_kvar or not zeus_modell_inom_tak(k.provider, k.model, k.prognos) then
      v_kost := k.prognos - v_kvar;
      v_orsak := 'Budgeten räcker inte: ' || k.provider || '/' || k.model || ' (nivå ' || k.niva || ') väntas kosta '
                 || k.prognos || ' kr; ' || v_kvar || ' kr kvar' ||
                 case when not zeus_modell_inom_tak(k.provider, k.model, k.prognos) then ', och modellens månadstak nås' else '' end || '.';
      v_rek := 'Höj orderns budget med ' || ceil(greatest(v_kost, 0) * 1.2) || ' kr och kör delen.';
      v_alt := jsonb_build_array('Höj budgeten', 'Dela delen', 'Avbryt delen');
    else
      v_klass := case when k.niva >= 2 then 'koda-stor' else 'koda-liten' end;
      if not zeus_modell_valbar(v_klass, k.provider, k.model) then
        v_klass := case when v_klass = 'koda-stor' then 'koda-liten' else 'koda-stor' end;
      end if;
      if o.granskare_leverantor is not null and o.granskare_leverantor <> k.provider then
        gr := jsonb_build_object('leverantor', o.granskare_leverantor, 'modell', o.granskare_modell);
      else
        select g into gr from jsonb_array_elements(zeus_granskare_kandidater()) g where g ->> 'leverantor' <> k.provider limit 1;
      end if;
      if not zeus_modell_valbar(v_klass, k.provider, k.model) or gr is null then
        v_orsak := 'Modellen ' || k.provider || '/' || k.model || ' kan inte väljas för projektet, eller ingen granskare från en annan leverantör kan anropas.';
        v_rek := 'Låt Claude kontrollera nycklar och routning.';
        v_alt := jsonb_build_array('Claude kontrollerar', 'Avbryt delen');
      end if;
    end if;
  end if;

  -- 207: ingen fast tidsgräns. Zeus uppskattar tiden och ägaren godkänner den innan delen byggs.
  if v_orsak is null then
    v_est := zeus_forsok_tid_prognos(o.id, v_min);
    -- 224: tiden ingår i ägarens ja till planen. En order i en godkänd plan får den väntade tiden som godkänd tid
    -- utan en egen fråga, om tiden är högst bygge.tid_auto_max_min och kostnaden ryms i orderns återstående budget.
    -- Annars frågar Zeus som i 207. Godkänd tid är minst 10 min men aldrig mer än gränsen (v_est <= gränsen, så den
    -- räcker alltid för prognosen; samma krav som 207 ställer på en godkänd tid). En tid som ägaren själv har godkänt (210:s val
    -- eller ett ja på 207:s fråga) höjs aldrig automatiskt: bara en tid som 224 själv har satt (händelsen
    -- byggorder_tid_auto med samma godkand_min) får höjas. Är ägarens tid för kort frågar Zeus som i 207.
    if (o.godkand_min is null
        or (o.godkand_min < v_est and (v_agar ->> 'godkand_min') is null
            and exists (select 1 from agent_events e where e.event_type = 'byggorder_tid_auto'
                          and e.data ->> 'order' = o.id::text
                          and (e.data ->> 'godkand_min')::numeric = o.godkand_min)))
       and v_auto_max > 0 and v_est <= v_auto_max
       and k.prognos <= v_kvar  -- extra skydd: en prognos över budgeten har redan stoppats ovan (v_orsak)
       and exists (select 1 from zeus_byggplaner pl where pl.id = o.plan_id and pl.status = 'godkand') then
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set godkand_min = least(greatest(v_est, 10), v_auto_max), uppdaterad_at = now() where id = o.id returning * into o;
      perform set_config('zeus.byggorder_fn', '', true);
      insert into agent_events (task_id, event_type, data) values (p_task, 'byggorder_tid_auto',
        jsonb_build_object('order', o.id, 'plan', o.plan_id, 'minuter', v_est, 'godkand_min', o.godkand_min,
                           'max_min', v_auto_max, 'prognos_sek', k.prognos, 'kvar_sek', v_kvar));
      -- En äldre fråga om tiden för ordern gäller inte längre: ett sent ja får inte ändra den godkända tiden.
      for v_tid in select t.agarbeslut_id from zeus_tidsbeslut t join zeus_agarbeslut a on a.id = t.agarbeslut_id
                    where t.order_id = o.id and a.status = 'vantar' loop
        perform zeus_agarbeslut_verkstall(v_tid, 'inaktuell',
          'Tiden ' || o.godkand_min || ' min ingår i ditt ja till byggplanen (224); frågan behövs inte längre.');
      end loop;
    end if;
    if o.godkand_min is null or (o.godkand_min < v_est and (v_agar ->> 'godkand_min') is null) then  -- 210: ägarens tid gäller
      insert into zeus_byggorder_forbedomning (order_id, task_id, typ, svarighet, risk, min_niva, steg, tokens_in, tokens_out,
                                               minuter, risk_tid, dela, delningsforslag, motivering, kostnad_per_niva, bygg, val)
      values (o.id, p_task, v_typ, v_svar, zeus_byggorder_risk(o.id), v_niva, k.niva, v_tin, v_tout, v_min, v_risk,
              v_dela, v_forslag, v_mot, v_per_niva, false, jsonb_build_object('orsak', 'tidsestimat', 'minuter', v_est));
      insert into agent_events (task_id, event_type, data) values (p_task, 'byggorder_forbedomning_stopp',
        jsonb_build_object('order', o.id, 'orsak', 'tidsestimat', 'minuter', v_est));
      v_bid := zeus_byggorder_paus(o, p_task, 'tidsestimat', 'väntar på ditt ja till tiden',
        'Rekommendation: Ja – godkänn ' || v_est || ' min.' || chr(10)
        || 'Varför: ' || k.provider || '/' || k.model || ' väntas behöva ' || v_est || ' min'
        || case when v_est > v_min then ' (tidigare försök på delen tog längre än modellens egen bedömning, ' || v_min || ' min)' else '' end
        || '. Kostnaden väntas bli ' || k.prognos || ' kr.' || chr(10)
        || 'Vid ja körs delen med högst ' || zeus_tid_tak_min(v_est) || ' min.',
        'Ja – godkänn ' || v_est || ' min',
        jsonb_build_array('Godkänn tiden', 'Dela delen', 'Avbryt delen'), k.prognos);
      if v_bid is not null then
        insert into zeus_tidsbeslut (agarbeslut_id, order_id, task_id, minuter) values (v_bid, o.id, p_task, v_est);
      end if;
      return jsonb_build_object('bygg', false, 'orsak', 'Förbedömningen: väntar på ägarens ja till tiden (' || v_est || ' min).',
                                'rekommendation', 'Godkänn ' || v_est || ' min',
                                'alternativ', jsonb_build_array('Godkänn tiden', 'Dela delen', 'Avbryt delen'),
                                'delningsforslag', v_forslag, 'minuter', v_est);
    end if;
  end if;

  if v_orsak is not null then
    insert into zeus_byggorder_forbedomning (order_id, task_id, typ, svarighet, risk, min_niva, steg, tokens_in, tokens_out,
                                             minuter, risk_tid, dela, delningsforslag, motivering, kostnad_per_niva, bygg, val)
    values (o.id, p_task, v_typ, v_svar, zeus_byggorder_risk(o.id), v_niva, least(v_steg, 4), v_tin, v_tout, v_min, v_risk,
            v_dela, v_forslag, v_mot, v_per_niva, false, jsonb_build_object('orsak', v_orsak));
    return zeus_byggorder_forbedomning_stopp(o, p_task, v_orsak, v_rek, v_alt, v_kost)
           || jsonb_build_object('delningsforslag', v_forslag);
  end if;

  v_val := jsonb_build_object('klass', v_klass, 'leverantor', k.provider, 'modell', k.model, 'niva', k.niva,
                              'prognos_sek', k.prognos, 'per_godkand_sek', k.per_godkand, 'kvar_sek', v_kvar,
                              'prognos_min', v_est, 'granskare', (gr ->> 'leverantor') || '/' || (gr ->> 'modell'),
                              'tak', zeus_forsok_tak(k.prognos, v_kvar, o.id, k.provider, k.model, v_klass),  -- 245: den valda modellen
                              'granskare_leverantor', gr ->> 'leverantor', 'granskare_modell', gr ->> 'modell');  -- 226
  if v_agar is not null then
    v_val := v_val || jsonb_build_object('agarval', v_agar);  -- 210
  end if;
  -- 226: om valet gjordes genom utforskning, och vad det billigaste valet var
  v_val := v_val || jsonb_build_object('utforskning', v_utf);
  if v_utf then
    v_val := v_val || jsonb_build_object('utforskning_billigast', v_billigast, 'utforskning_provade', v_provade,
                                         'utforskning_procent', v_utforska);
  elsif v_utf_avstod is not null then
    v_val := v_val || jsonb_build_object('utforskning_avstod', v_utf_avstod);
  end if;
  -- 227: upptagna leverantörer, trappans upptagna billigaste val, orderns eget val och taket för väntan
  if cardinality(v_upptagna) > 0 then
    v_val := v_val || jsonb_build_object('upptagna', to_jsonb(v_upptagna));
  end if;
  if v_upptagen_billigast is not null then
    v_val := v_val || jsonb_build_object('upptagen_billigast', v_upptagen_billigast, 'egen_modell', v_egen,
                                         'vantetak', v_vantetak, 'vanta_av', v_vanta_av);
  end if;
  -- 251: utredningsorderns val (loggad i zeus_sjalvandring när ordern lades).
  if v_utr is not null then
    v_val := v_val || jsonb_build_object('utredning', v_utr, 'misslyckade', to_jsonb(v_misslyckade));
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder
     set klass = v_klass, bygg_leverantor = k.provider, bygg_modell = k.model,
         granskare_leverantor = gr ->> 'leverantor', granskare_modell = gr ->> 'modell',
         valmotivering = left(coalesce('Utredning (251, ' || v_utr || '): en annan leverantör än '
                                       || coalesce(nullif(array_to_string(v_misslyckade, ', '), ''), '-') || '. ', '')
                              || case when v_agar ->> 'modell' is not null
                                   then 'Ägarens val (210, överstyrning ' || (v_agar ->> 'overstyrning_id') || '), förbedömt av Zeus (203): '
                                   else 'Zeus förbedömning (203): ' end || v_typ || ', svårighet ' || v_svar || ', lägsta nivå ' || v_niva
                              || ', trappsteg ' || k.niva || ', väntat ' || v_est || ' min (godkänt ' || o.godkand_min || ' min). '
                              || case when v_utf  -- 226
                                      then 'Utforskning (226, ' || v_utforska || ' % av ordrarna prövar den minst prövade modellen): '
                                           || k.provider || '/' || k.model || ' med ' || v_provade || ' avslutade byggförsök i stället för '
                                           || v_billigast
                                      else 'Billigast per godkänt resultat: ' || k.provider || '/' || k.model end
                              || ' (prognos ' || k.prognos || ' kr av ' || v_kvar || ' kr kvar). '
                              || coalesce('Utforskning (226) avstod: ' || v_utf_avstod || ' ', '')  -- 226
                              || coalesce('Upptagen leverantör (227): ' || v_upptagen_billigast || ' har ett syskon som kör; '
                                          || case when v_vantetak then 'taket för väntan är nått, trappans val gäller. '
                                                  when v_vanta_av then 'väntan är av, trappans val gäller. '
                                                  when v_egen then 'orderns eget val behölls. '
                                                  else 'billigaste lediga valdes. ' end, '')
                              || v_mot, 1000),
         vald_at = now(), uppdaterad_at = now()
   where id = o.id;
  perform set_config('zeus.byggorder_fn', '', true);
  insert into zeus_byggorder_forbedomning (order_id, task_id, typ, svarighet, risk, min_niva, steg, tokens_in, tokens_out,
                                           minuter, risk_tid, dela, delningsforslag, motivering, kostnad_per_niva, bygg, val)
  values (o.id, p_task, v_typ, v_svar, zeus_byggorder_risk(o.id), v_niva, k.niva, v_tin, v_tout, v_min, v_risk,
          v_dela, v_forslag, v_mot, v_per_niva, true, v_val);
  insert into agent_events (task_id, event_type, data) values (p_task, 'byggorder_forbedomning', v_val || jsonb_build_object('order', o.id));
  return v_val || jsonb_build_object('bygg', true,
                                     'tidigare', case when v_utr is not null then zeus_nasta_atgard_bevis(o.id) else v_tidigare end);  -- 251
end $$;
revoke all on function zeus_byggorder_forbedomning_spara(uuid, jsonb) from public, anon, authenticated;
grant execute on function zeus_byggorder_forbedomning_spara(uuid, jsonb) to service_role;

-- 251:s funktion (249:s granskning med 251:s CI-bevis), kopierad i sin helhet; tillägget (261) är märkt 261.
create or replace function zeus_byggorder_granskad(p_order uuid, p_godkand boolean, p_motivering text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  v_max int := coalesce((zeus_installning('bygge.max_rattningar') #>> '{}')::int, 2);
  v_motiv text := btrim(coalesce(p_motivering, ''));
  v_nasta uuid;
  v_fraga uuid;
  v_ci text;  -- 251: CI-bevisen när projektets egna tester föll
  v_261 jsonb;  -- 261: utredningen före en ny rättning
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus granskning beslutar om en byggorder';
  end if;
  if length(v_motiv) not between 10 and 2000 then
    raise exception 'zeus_spärr: motivera granskningen (10–2000 tecken)';
  end if;
  -- 229: budgetlåset för projektet före orderns rad. Ett godkännande ger nästa order (zeus_byggorder_nasta tar
  -- låset), och en rättning räknar planens återstod; med låset först kan en samtidig höjning (som tar låset före
  -- orderns rad) inte ge ett dödläge eller överboka.
  perform zeus_byggorder_budget_las(p_order);
  select * into o from zeus_byggorder where id = p_order for update;
  if o.id is null or o.status <> 'granskas' then
    raise exception 'zeus_spärr: ordern granskas inte';
  end if;
  -- 261: ett systematiskt CI-fel (regel 3) eller samma röda jobb två gånger i kedjan (regel 2): ordern väntar på en
  -- utredning i stället för en rättning.
  if not p_godkand then
    v_261 := zeus_utredning_granskning(o, v_motiv);
    if v_261 is not null then
      return v_261;
    end if;
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = case when p_godkand then 'godkand' else 'underkand' end,
         utfall = v_motiv, uppdaterad_at = now()
   where id = o.id;
  if p_godkand then
    perform set_config('zeus.byggorder_fn', '', true);
    v_nasta := zeus_byggorder_nasta(o.project_id);
    return jsonb_build_object('status', 'godkand', 'nasta_order', v_nasta);
  end if;
  -- 249: bara miljön underkände. Planerad (inte underkänd) så att zeus_byggorder_nasta inte lägger en ny order för
  -- delen medan omkörningen väntar; uppdraget startas om av svepet när molnkörningen har slutat.
  if zeus_felsignatur(v_motiv) = 'miljo' then
    if not zeus_miljo_omforsok_anvand(o.id) then
      update zeus_byggorder set status = 'planerad', uppdaterad_at = now() where id = o.id;
      perform set_config('zeus.byggorder_fn', '', true);
      insert into agent_events (task_id, event_type, data)
      values (o.task_id, 'miljo_omforsok_vantar', jsonb_build_object('order', o.id, 'task', o.task_id, 'via', 'granskning',
                                                                     'motivering', left(v_motiv, 300)));
      return jsonb_build_object('status', 'planerad', 'miljo_omforsok', true);
    end if;
    perform set_config('zeus.byggorder_fn', '', true);
    return jsonb_build_object('status', 'stoppad', 'miljo_undersok', zeus_miljo_undersok(o.id, v_motiv));
  end if;
  v_ci := zeus_nasta_atgard_ci_avsnitt(v_motiv);  -- 251
  if o.forsok < v_max and o.budget_sek <= zeus_byggplan_kvar(o.project_id) then
    insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, foregaende, titel, mal, klart_nar,
                                sokvagar, budget_sek)
    values (o.plan_id, o.project_id, o.del_nr, o.forsok + 1, o.id, o.titel,
            left(case when v_ci is null then o.mal else left(o.mal, 3800 - length(v_ci)) end  -- 251: plats för CI-bevisen
                 || coalesce(E'\n\n' || v_ci, '')
                 || E'\n\nRättning ' || (o.forsok + 1) || ' av ' || v_max || '. Granskningen underkände förra försöket: '
                 || v_motiv, 4000),
            o.klart_nar, o.sokvagar, o.budget_sek)
    returning id into v_nasta;
    perform set_config('zeus.byggorder_fn', '', true);
    return jsonb_build_object('status', 'underkand', 'rattning', v_nasta);
  end if;
  -- 251: rättningarna är slut och projektets egna tester föll. Nästa åtgärd är en utredningsorder (en rättning till,
  -- med en annan leverantör i förbedömningen och CI-bevisen i målet), högst en per plandel.
  if v_ci is not null and zeus_nasta_atgard_tillaten(o.id) then  -- 251: ingen budgetprövning (252: inga småtak)
    perform set_config('zeus.byggorder_fn', '', true);
    v_nasta := zeus_nasta_atgard_utredningsorder(o.id, o.task_id, 'order',
      'Del ' || o.del_nr || ' underkändes ' || (o.forsok + 1) || ' gånger med röda prov i projektets CI');
    if v_nasta is not null then
      return jsonb_build_object('status', 'underkand', 'rattning', v_nasta, 'utredning', true);
    end if;
    perform set_config('zeus.byggorder_fn', '1', true);
  end if;
  -- Rättningarna är slut (eller budgeten räcker inte): delen stoppas och ägaren tillfrågas.
  update zeus_byggorder set status = 'stoppad', uppdaterad_at = now() where id = o.id;
  perform set_config('zeus.byggorder_fn', '', true);
  begin
    v_fraga := zeus_agarbeslut_skapa('ovrigt',
      left('Byggorder stoppad: ' || o.titel, 200),
      left('Del ' || o.del_nr || ' underkändes ' || (o.forsok + 1) || ' gånger. Senaste granskningen: ' || v_motiv, 4000),
      'Zeus föreslår en ny version av byggplanen för den här delen, som du godkänner.',
      'Delen ligger kvar stoppad. Inget mer byggs i projektet förrän du bestämmer något.',
      null, null, null, 'zeus');
  exception when others then
    v_fraga := null;  -- en redan öppen fråga räcker; stoppet står kvar ändå
  end;
  return jsonb_build_object('status', 'stoppad', 'fraga', v_fraga);
end $$;
revoke all on function zeus_byggorder_granskad(uuid, boolean, text) from public, anon, authenticated;
grant execute on function zeus_byggorder_granskad(uuid, boolean, text) to service_role;

-- ================================================================ 6. svepet

-- Tillfälliga fel i felkön: Zeus kör igen själv, högst utredning.tillfalligt_max gånger per uppdrag (punkt 4).
create or replace function zeus_utredning_tillfalligt_svep()
returns int language plpgsql security definer set search_path = public as $$
declare
  t record;
  v_max int := least(greatest(coalesce((zeus_installning('utredning.tillfalligt_max') #>> '{}')::int, 2), 0), 3);
  n int := 0;
  m int;
begin
  if zeus_incident_261_av() or v_max = 0 or coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return 0;
  end if;
  for t in
    select x.id, x.error, x.projekt_id from agent_tasks x
     where x.i_felko and x.status = 'failed' and x.felko_at is not null
       and zeus_utredning_tillfalligt_fel(x.error)
       and coalesce(x.error, '') !~* '(Förbedömningen|Skyddsregeln|Stoppad vid (kostnads|tids|steg)tak)'
       and (select count(*) from agent_events e where e.task_id = x.id and e.event_type = 'tillfalligt_omforsok_261') < v_max
       and not exists (select 1 from zeus_utredning u where u.task_id = x.id)
       -- Budgetstopp för en byggorder löser 229:s och 252:s svep i stoppvakten (höjning eller omstart en gång).
       and not (coalesce(x.error, '') ~* 'budget_sp(ä|a)rr' and exists (select 1 from zeus_byggorder o where o.task_id = x.id))
       and not exists (select 1 from zeus_byggorder o join zeus_utredning_hall h on h.order_id = o.id and h.slappt_at is null
                        where o.task_id = x.id)
     order by x.felko_at limit 20
  loop
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks
       set status = 'pending', i_felko = false, forsok = 0, nasta_forsok_at = null,
           claimed_by = null, claimed_at = null, started_at = null, completed_at = null,
           tidigare_kostnad_sek = coalesce(cost_sek, 0), tidigare_tokens_in = coalesce(tokens_in, 0),
           tidigare_tokens_out = coalesce(tokens_out, 0),
           felko_orsak = left(coalesce(felko_orsak, '') || ' Körs igen av Zeus: tillfälligt fel (261).', 2000)
     where id = t.id and i_felko and status = 'failed';
    get diagnostics m = row_count;
    perform set_config('zeus.uppdrag_fn', '', true);
    if m > 0 then
      insert into agent_events (task_id, event_type, data)
      values (t.id, 'tillfalligt_omforsok_261', jsonb_build_object('fel', left(t.error, 300))),
             (t.id, 'felko_kor_igen', jsonb_build_object('aktor', 'zeus', 'via', 'tillfalligt_261'));
      n := n + 1;
    end if;
  end loop;
  return n;
end $$;
revoke all on function zeus_utredning_tillfalligt_svep() from public, anon, authenticated, service_role;

-- Svepet (punkt 1): billig stängning, avslutade utredningar, lösta ärenden, nya utredningar och sammanfattningen.
create or replace function zeus_utredning_svep()
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  r record;
  v jsonb;
  v_stangda int := 0;
  v_avslutade int := 0;
  v_slappta int := 0;
  v_startade int := 0;
  v_timmar int := greatest(coalesce((zeus_installning('utredning.sammanfattning_timmar') #>> '{}')::int, 24), 1);
  v_dag text := to_char(now() at time zone 'Europe/Stockholm', 'YYYY-MM-DD');
  v_sammanf uuid;
  v_text text;
  v_antal int;
begin
  if zeus_incident_261_av() then
    return jsonb_build_object('av', true);
  end if;
  -- a) Mergeärenden som GitHubs rapport (246) redan visar är i ordning stängs utan modellanrop: 246:s bedömning är
  --    godkänd (auto_godkand), CI grön, squash av samma sha och tom C-lista, och rapporten hör till ärendet.
  for r in
    select a.id from zeus_arende a join zeus_merge_rapport m on m.arende_id = a.id
     where a.kalla = 'merge_vakt' and a.status in ('oppen', 'pagar')
       and m.auto_godkand is true  -- 246:s bedömning godkände mergen (Qodo på #625: ett underkänt underlag stängs inte)
       and m.auto_bevis ->> 'ci' = 'gron' and m.auto_bevis -> 'squash' = 'true'::jsonb
       and coalesce(m.auto_bevis ->> 'sha', m.sha) = m.sha
       and jsonb_typeof(m.auto_bevis -> 'c_lista') = 'array' and jsonb_array_length(m.auto_bevis -> 'c_lista') = 0
       and not exists (select 1 from zeus_utredning u where u.arende_id = a.id and u.status = 'pagar')
  loop
    update zeus_arende set status = 'stangd', stangd_at = now(), uppdaterad_at = now(),
           utfall = 'verifierad: grön CI, ej C-listad, squash av samma sha (261, utan modellanrop)'
     where id = r.id;
    perform zeus_utredning_logga('utredning', null, 'stangd:' || r.id, 'oppen', 'stangd',
      'Mergeärendet stängdes utan modellanrop: GitHubs rapport visar grön CI, squash och ingen fil i C-listan (261).',
      jsonb_build_object('arende', r.id));
    v_stangda := v_stangda + 1;
  end loop;
  -- b) Utredningar vars uppdrag har slutat.
  for r in
    select u.id, t.status as t_status, t.result, t.error from zeus_utredning u join agent_tasks t on t.id = u.task_id
     where u.status = 'pagar' and t.status in ('completed', 'failed', 'cancelled', 'done_test')
       and not (t.status = 'failed' and not t.i_felko and t.nasta_forsok_at is not null)  -- 042 försöker igen
  loop
    if r.t_status = 'completed' then
      v := zeus_utredning_tolka(r.result);
      perform zeus_utredning_avsluta(r.id, 'klar', v ->> 'atgard', v ->> 'orsak', v ->> 'sammanfattning');
    elsif coalesce(r.error, '') ~* 'gemensamt månadstak' then
      -- Det gemensamma månadstaket stoppade utredningen: budget över taket är ägarens, direkt (inga fler försök).
      perform zeus_utredning_avsluta(r.id, 'klar', 'agaren', 'budget', 'Det gemensamma månadstaket stoppade utredningen: ' || r.error);
    else
      perform zeus_utredning_avsluta(r.id, 'misslyckad', null, null, coalesce(r.error, 'uppdraget ' || r.t_status));
    end if;
    v_avslutade := v_avslutade + 1;
  end loop;
  -- c) Ärenden som är lösta (av utredningen, Claude eller molnet) släpper det som väntade på dem, och en begärd
  --    släppning som väntade på att uppdraget skulle sluta köras görs nu (också efter STÄNG).
  for r in
    select h.id from zeus_utredning_hall h join zeus_arende a on a.id = h.arende_id
     where h.slappt_at is null
       and ((a.status = 'lost' and h.typ <> 'riktning' and h.skapad_at <= a.stangd_at)
            or h.slapp_begard_at is not null)  -- en begärd släppning (KÖR_IGEN, STÄNG) som väntade på uppdraget
  loop
    if not coalesce((zeus_utredning_slapp(r.id, coalesce((select x.slapp_begard_hur from zeus_utredning_hall x where x.id = r.id), 'ärendet är löst'),
                       (select a.utfall from zeus_arende a join zeus_utredning_hall h on h.arende_id = a.id where h.id = r.id)) ->> 'kvar')::boolean, false) then
      v_slappta := v_slappta + 1;
    end if;
  end loop;
  -- d) Nya utredningar för öppna ärenden (högst 10 per svep).
  for r in
    select a.id from zeus_arende a
     where a.status = 'oppen' and a.klass in ('incident', 'arbete') and a.ansvarig <> 'agaren'
       and (a.klass = 'incident' or a.ansvarig = 'zeus')
       and not exists (select 1 from zeus_utredning u where u.arende_id = a.id and u.status in ('pagar', 'klar', 'avbruten'))
       and (select count(*) from zeus_utredning u where u.arende_id = a.id)
           < least(greatest(coalesce((zeus_installning('utredning.max_forsok') #>> '{}')::int, 2), 0), 3)
     order by a.skapad_at limit 10
  loop
    if zeus_utredning_starta(r.id, 'svep') is not null then
      v_startade := v_startade + 1;
    end if;
  end loop;
  -- e) En sammanfattning om dagen av det som står öppet äldre än gränsen. En äldre sammanfattning stängs när dagen
  --    byter, också när inget står öppet längre (Qodo på #625); en ny läggs bara när det finns något att beskriva.
  for r in select id from zeus_arende where kalla = 'arende_sammanfattning' and status in ('oppen', 'pagar')
                                         and signatur <> 'sammanfattning:' || v_dag loop
    update zeus_arende set status = 'stangd', stangd_at = now(), uppdaterad_at = now(), utfall = 'Ersatt av en nyare dag (261).'
     where id = r.id;
  end loop;
  if not exists (select 1 from zeus_arende where kalla = 'arende_sammanfattning' and signatur = 'sammanfattning:' || v_dag) then
    select count(*), string_agg('- ' || left(a.rubrik, 120) || ' (' || a.klass || ', ' || a.kalla || ', ' || a.status
                                || case when a.ansvarig = 'agaren' then ', behöver ägaren' else '' end
                                || coalesce(': ' || left(a.utfall, 160), '') || ')', E'\n' order by a.skapad_at)
      into v_antal, v_text
      from zeus_arende a
     where a.status in ('oppen', 'pagar') and a.klass <> 'info' and a.skapad_at < now() - make_interval(hours => v_timmar);
    if v_antal > 0 then
      v_sammanf := zeus_arende_oppna(jsonb_build_object(
        'klass', 'info', 'kalla', 'arende_sammanfattning', 'signatur', 'sammanfattning:' || v_dag, 'ansvarig', 'zeus',
        'rubrik', left('Ärenden som står öppna: ' || v_antal || ' (' || v_dag || ')', 200),
        'beskrivning', left('Sammanfattning (261) av öppna tekniska ärenden äldre än ' || v_timmar || ' timmar. Zeus utreder dem '
                            || 'själv; de som behöver ägaren är märkta. Ingen fråga per ärende.' || E'\n' || coalesce(v_text, ''), 4000),
        'nasta_atgard', 'Information till ägaren; inget att svara på.'));
    end if;
  end if;
  return jsonb_build_object('stangda', v_stangda, 'avslutade', v_avslutade, 'slappta', v_slappta, 'startade', v_startade,
                            'sammanfattning', v_sammanf);
end $$;
revoke all on function zeus_utredning_svep() from public, anon, authenticated, service_role;
grant execute on function zeus_utredning_svep() to service_role;

-- 230:s stoppvakt, kopierad i sin helhet; tilläggen (261) är omkörningen av tillfälliga fel först och svepet sist.
create or replace function zeus_stoppvakt()
returns int language plpgsql security definer set search_path = public as $$
declare
  t record;
  p record;
  v_id uuid;
  v_n int := 0;
  v_timmar int := coalesce((zeus_installning('zeus.stoppvakt_timmar') #>> '{}')::int, 2);
  v_forsok int;
  v_orsak text;
  v_senast timestamptz;
  v_rek text;
  v_varfor text;
  v_mal text;
  v_delar int;
  v_klara int;
  v_plan text;
  v_plan_id uuid;
  v_plan_status text;
  v_version int;
  v_hinder text;
  v_uppdrag uuid;
begin
  -- 261: Zeus kör själv igen uppdrag i felkön med ett tillfälligt fel, före stoppvaktens frågor. Ett fel här stoppar
  -- aldrig stoppvakten.
  begin
    perform zeus_utredning_tillfalligt_svep();
  exception when others then
    insert into agent_events (event_type, data) values ('utredning_261_fel', jsonb_build_object('del', 'tillfalligt', 'fel', left(sqlerrm, 300)));
  end;
  -- 210: en paus vid säkert checkpoint blir pausad när inget pågår längre (triggrarna gör det oftast först).
  for t in select z.project_id as id from zeus_projekt_paus z where z.lage = 'pausar' loop
    perform zeus_projekt_paus_slutfor(t.id);
  end loop;

  -- 206: uppdrag i felkön som hör till en ersatt byggplan avfärdas direkt. Planen gäller inte längre,
  -- så det finns inget att fråga om. Frågan som redan ligger i kön blir inaktuell nedan.
  for t in
    select x.id from agent_tasks x
      join zeus_byggorder o on o.task_id = x.id
      join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = 'ersatt'
     where x.i_felko and x.status = 'failed'
  loop
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks
       set status = 'cancelled', i_felko = false,
           felko_orsak = coalesce(felko_orsak, '') || ' Avfärdad av stoppvakten: delen hör till en ersatt byggplan.'
     where id = t.id and i_felko and status = 'failed';
    perform set_config('zeus.uppdrag_fn', '', true);
    insert into agent_events (task_id, event_type, data)
    values (t.id, 'felko_avfarda', jsonb_build_object('aktor', 'stoppvakt', 'orsak', 'ersatt_plan'));
  end loop;

  -- 229: ordrar i felkön som stoppades på budget löser Zeus själv (höjer och kör igen) i stället för att fråga
  -- ägaren; deras frågor om felkön blir inaktuella nedan. Ett fel i svepet stoppar aldrig stoppvakten.
  begin
    perform zeus_byggorder_budget_svep();
  exception when others then
    insert into agent_events (event_type, data) values ('byggorder_budget_svep_fel', jsonb_build_object('fel', left(sqlerrm, 300)));
  end;

  -- Frågor som inte längre gäller: uppdraget har lämnat felkön, eller projektet har rört sig.
  update zeus_agarbeslut a
     set status = 'inaktuell', verkstalld_at = now(),
         resultat = 'Uppdraget hanterades på annat sätt (Kör igen eller Avfärda i felkön, eller av Zeus själv).'
    from zeus_stoppvakt s
   where s.agarbeslut_id = a.id and s.typ = 'felko' and a.status = 'vantar'
     and not exists (select 1 from agent_tasks x where x.id = s.task_id and x.i_felko and x.status = 'failed'
                       and x.felko_at = s.felko_at);
  update zeus_agarbeslut a
     set status = 'inaktuell', verkstalld_at = now(),
         resultat = 'Projektet rörde sig igen innan du svarade.'
    from zeus_stoppvakt s
   where s.agarbeslut_id = a.id and s.typ = 'stillastaende' and a.status = 'vantar'
     and (exists (select 1 from agent_tasks x where x.projekt_id = s.project_id and x.created_at > s.skapad_at)
          or exists (select 1 from zeus_moln_korningar k join zeus_byggorder o on o.id = k.byggorder_id
                      where o.project_id = s.project_id and k.begard_at > s.skapad_at));

  -- 208: en fråga om ett stillastående projekt gäller inte längre när projektet har pausats, i status eller fas.
  update zeus_agarbeslut a
     set status = 'inaktuell', verkstalld_at = now(),
         resultat = 'Projektet pausades eller avvecklades innan du svarade.'
    from zeus_stoppvakt s, board_projects bp
   where s.agarbeslut_id = a.id and s.typ = 'stillastaende' and a.status = 'vantar'
     and bp.id = s.project_id and (bp.status <> 'aktiv' or bp.phase in ('Pausat', 'Avvecklat')
                                   or zeus_projekt_pausar(bp.id));  -- 210: pausas vid säkert checkpoint
  -- 208: frågan "inget nästa steg" (c) gäller inte längre när projektet har fått en byggdel att arbeta på.
  update zeus_agarbeslut a
     set status = 'inaktuell', verkstalld_at = now(),
         resultat = 'Projektet fick ett nästa steg innan du svarade.'
    from zeus_stoppvakt s
   where s.agarbeslut_id = a.id and s.typ = 'stillastaende' and s.order_id is null and a.status = 'vantar'
     and a.rubrik like 'Projektet har inget nästa steg:%'
     and exists (select 1 from zeus_byggorder o join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = 'godkand'
                  where o.project_id = s.project_id and o.status in ('byggs', 'granskas', 'planerad'));

  -- a) Uppdrag som ligger kvar i felkön, båda arbetsytorna. Zeus egna försök syns i frågan.
  for t in
    select x.id, x.goal, x.error, x.felko_orsak, x.felko_at, x.cost_sek, x.projekt_id, w.slug as arbetsyta
      from agent_tasks x left join zeus_workspaces w on w.id = x.workspace_id
     where x.i_felko and x.status = 'failed' and x.felko_at is not null
       -- 203: förbedömningen, körningstaket och skyddsreglerna har redan frågat
       and coalesce(x.error, '') !~* '(Förbedömningen|Stoppad vid (kostnads|tids|steg)tak|Skyddsregeln)'
       and not exists (select 1 from zeus_stoppvakt s where s.typ = 'felko' and s.task_id = x.id and s.felko_at = x.felko_at)
       and not exists (select 1 from zeus_utredning u where u.task_id = x.id)  -- 261: utredningens försök räknas av svepet
     order by x.felko_at
     limit 20
  loop
    select count(*) into v_forsok from agent_events where task_id = t.id and event_type = 'sjalv_omforsok';
    -- 206: rekommendation och varför först, kort (Tobias 2026-11-02).
    v_mal := regexp_replace(regexp_replace(coalesce(t.goal, t.id::text), '^\[BYGGORDER [0-9a-f-]+\]\s*', ''), '\s+', ' ', 'g');
    if zeus_sjalv_fel(t.error) and v_forsok < 2 then
      v_rek := 'Ja – kör igen';
      v_varfor := 'Felet ser tillfälligt ut och Zeus har bara försökt ' || v_forsok || ' gång' || case when v_forsok = 1 then '' else 'er' end || '.';
    elsif zeus_sjalv_fel(t.error) then
      v_rek := 'Nej – avfärda och be Claude utreda';
      v_varfor := 'Zeus har själv försökt igen ' || v_forsok || ' gånger utan att lyckas.';
    else
      v_rek := 'Nej – avfärda och be Claude utreda';
      v_varfor := 'Felet ligger i uppdraget och försvinner inte av att köra igen. Svara ja bara om orsaken har rättats.';
    end if;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, forfaller_at, rekommendation)
    values ('ovrigt',
            left('Zeus har stannat: ' || left(v_mal, 140), 200),
            left('Rekommendation: ' || v_rek || '.'
                 || chr(10) || 'Varför: ' || v_varfor
                 || chr(10) || 'Fel: ' || left(coalesce(t.error, 'inget felmeddelande'), 200)
                 || chr(10) || 'Kostnad hittills: ' || zeus_uppdrag_kostnad_sek(t.id, t.cost_sek)::text || ' kr.', 4000),
            'Zeus kör uppdraget igen (som Kör igen i felkön). Tidigare kostnad ligger kvar.',
            'Uppdraget avfärdas (som Avfärda i felkön). En byggorder som hör till det stoppas.',
            'stoppvakt', t.projekt_id, 'hog', now() + interval '2 days', v_rek)
    returning id into v_id;
    insert into zeus_stoppvakt (typ, agarbeslut_id, task_id, felko_at, project_id)
    values ('felko', v_id, t.id, t.felko_at, t.projekt_id);
    v_n := v_n + 1;
  end loop;

  -- b) Aktiva projekt vars nästa byggdel inte har rört sig: en planerad order utan uppdrag i felkön.
  for p in
    select distinct on (bp.id) bp.id, bp.name, o.id as order_id, o.titel, o.del_nr, o.task_id, o.budget_sek,
           o.bygg_leverantor, o.bygg_modell, o.granskare_leverantor, o.granskare_modell, o.uppdaterad_at
      from board_projects bp
      join zeus_byggplaner pl on pl.project_id = bp.id and pl.status = 'godkand'
      join zeus_byggorder o on o.plan_id = pl.id and o.status = 'planerad'
     where bp.status = 'aktiv'
       and bp.phase not in ('Pausat', 'Avvecklat')  -- 208: fasen pausad eller avvecklad räknas som pausad
       and not zeus_projekt_pausar(bp.id)  -- 210: pausas vid säkert checkpoint
       and not exists (select 1 from agent_tasks x where x.id = o.task_id and x.i_felko)
       and not exists (select 1 from zeus_stoppvakt s where s.typ = 'stillastaende' and s.project_id = bp.id
                         and s.skapad_at > now() - interval '24 hours')
     order by bp.id, o.del_nr
  loop
    v_senast := greatest(p.uppdaterad_at,
      (select max(coalesce(x.completed_at, x.started_at, x.created_at)) from agent_tasks x where x.projekt_id = p.id),
      (select max(k.begard_at) from zeus_moln_korningar k join zeus_byggorder o2 on o2.id = k.byggorder_id
        where o2.project_id = p.id));
    continue when v_senast is not null and v_senast > now() - make_interval(hours => v_timmar);
    v_orsak := zeus_stopp_orsak(p.order_id);
    v_rek := case
      when v_orsak like 'Nödstoppet%' then 'Nej – stäng av nödstoppet först'
      when v_orsak like 'Molnbyggen%' then 'Nej – slå på molnbyggen först'
      when v_orsak like 'Byggbudgeten%' then 'Nej – höj budgeten i Styrning först'
      else 'Ja – starta delen' end;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, forfaller_at, rekommendation)
    values ('ovrigt',
            left('Projektet står still: ' || split_part(p.name, ':', 1), 200),
            left('Rekommendation: ' || v_rek || '.'
                 || chr(10) || 'Varför: ' || v_orsak
                 || chr(10) || 'Del ' || p.del_nr || ', "' || p.titel || '", har stått still sedan '
                 || coalesce(to_char(v_senast at time zone 'Europe/Stockholm', 'YYYY-MM-DD HH24:MI'), 'start') || '.', 4000),
            'Zeus väljer modell igen om den saknas och släpper ett väntande omförsök, så att delen kan starta.',
            'Inget görs nu. Stoppvakten frågar tidigast om 24 timmar igen.',
            'stoppvakt', p.id, 'hog', now() + interval '2 days', v_rek)
    returning id into v_id;
    insert into zeus_stoppvakt (typ, agarbeslut_id, project_id, order_id) values ('stillastaende', v_id, p.id, p.order_id);
    v_n := v_n + 1;
  end loop;

  -- c) 208: aktiva projekt utan nästa steg. Regeln: ett aktivt projekt har alltid ett körande uppdrag, en
  -- planerad körning eller en synlig blockerare. Saknas allt och har det varit så längre än gränsen, frågar
  -- stoppvakten. 230: ett projekt vars plan är klar får nästa planeringsuppdrag direkt, utan fråga (klass A).
  for p in
    select bp.id, bp.name, bp.created_at
      from board_projects bp
     where bp.status = 'aktiv'
       and bp.phase not in ('Pausat', 'Avvecklat')
       and not zeus_projekt_pausar(bp.id)  -- 210
       -- ett uppdrag som väntar eller pågår, i projektet eller som planerar det (189)
       and not exists (select 1 from agent_tasks x
                        where (x.projekt_id = bp.id or x.goal like '[TEXTLÄGE] [BYGGPLAN ' || bp.id || ']%')
                          and x.status in ('pending', 'claimed', 'running', 'waiting_approval'))
       -- en byggorder som byggs, granskas eller är planerad i en godkänd plan
       and not exists (select 1 from zeus_byggorder o join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = 'godkand'
                        where o.project_id = bp.id and o.status in ('byggs', 'granskas', 'planerad'))
       -- en molnkörning som är begärd eller startad
       and not exists (select 1 from zeus_moln_korningar k
                         left join zeus_byggorder o on o.id = k.byggorder_id
                         left join agent_tasks x on x.id = k.task_id
                        where k.status in ('begard', 'startad') and (o.project_id = bp.id or x.projekt_id = bp.id))
       -- en väntande fråga till ägaren (blockeraren syns redan)
       and not exists (select 1 from zeus_agarbeslut b where b.project_id = bp.id and b.status = 'vantar')
       -- högst en fråga per projekt och dygn, samma gräns som del b)
       and not exists (select 1 from zeus_stoppvakt s where s.typ = 'stillastaende' and s.project_id = bp.id
                         and s.skapad_at > now() - interval '24 hours')
     order by bp.created_at
     limit 20
  loop
    -- 230: den gällande planen, annars den senast klara (samma definition av klara delar som förut).
    v_plan_id := zeus_byggplan_gallande(p.id);
    select coalesce(jsonb_array_length(pl.delar), 0),
           (select count(distinct o.del_nr) from zeus_byggorder o where o.plan_id = pl.id and o.status = 'godkand'),
           pl.status, pl.version
      into v_delar, v_klara, v_plan_status, v_version
      from zeus_byggplaner pl
     where pl.id = v_plan_id;
    v_delar := coalesce(v_delar, 0); v_klara := coalesce(v_klara, 0);
    v_hinder := null;
    if v_delar > 0 and v_klara >= v_delar then
      -- 230: alla delar är klara. En godkänd plan som triggern missade markeras klar här.
      if v_plan_status = 'godkand' then
        perform zeus_byggplan_markera_klar(v_plan_id);
      end if;
      -- Zeus egen cell planeras av självbygget (211), inte här; som förut frågas den inte.
      continue when exists (select 1 from zeus_projekt_infra i where i.project_id = p.id and i.sjalv);
      v_hinder := zeus_nasta_plan_hinder(p.id);
      if v_hinder is null then
        -- Samma väg som ägarens ja på frågan "inget nästa steg" (208), men utan fråga: klass A.
        v_uppdrag := zeus_nasta_plan_lagg(p.id, 'stoppvakt');
        if v_uppdrag is not null then
          v_n := v_n + 1;
        end if;
        continue;
      end if;
      -- En spärr mot loopar eller ett uppdrag som redan pågår: Zeus väntar själv, ingen fråga.
      continue when v_hinder not like 'budget:%';
    end if;
    v_senast := greatest(p.created_at,
      (select max(o.uppdaterad_at) from zeus_byggorder o where o.project_id = p.id),
      (select max(coalesce(x.completed_at, x.started_at, x.created_at)) from agent_tasks x
        where x.projekt_id = p.id or x.goal like '[TEXTLÄGE] [BYGGPLAN ' || p.id || ']%'),
      (select max(coalesce(b.verkstalld_at, b.besvarad_at, b.skapad_at)) from zeus_agarbeslut b where b.project_id = p.id),
      (select max(k.begard_at) from zeus_moln_korningar k join zeus_byggorder o2 on o2.id = k.byggorder_id
        where o2.project_id = p.id));
    continue when v_senast is not null and v_senast > now() - make_interval(hours => v_timmar);
    v_plan := case when v_hinder is not null then
                     'Alla ' || v_delar || ' delar i plan v' || v_version || ' är klara, men Zeus kan inte lägga nästa plan: '
                     || substr(v_hinder, 9) || '.'
                   when v_delar = 0 then 'Projektet har ingen godkänd byggplan.'
                   else v_klara || ' av ' || v_delar || ' delar är klara, och nästa del har ingen byggorder.' end;
    v_rek := case when v_hinder is not null then 'Nej – höj byggbudgeten i Styrning först'
                  else 'Ja – låt Zeus föreslå nästa del' end;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, forfaller_at, rekommendation)
    values ('ovrigt',
            left('Projektet har inget nästa steg: ' || split_part(p.name, ':', 1), 200),
            left('Rekommendation: ' || v_rek || '.'
                 || chr(10) || 'Varför: projektet är aktivt men inget uppdrag körs, ingen del eller körning är planerad och ingen fråga väntar på dig sedan '
                 || coalesce(to_char(v_senast at time zone 'Europe/Stockholm', 'YYYY-MM-DD HH24:MI'), 'start') || '.'
                 || chr(10) || v_plan
                 || chr(10) || 'Vill du inte fortsätta nu: svara nej och pausa projektet i cellens Styrning.', 4000),
            'Zeus lägger ett planeringsuppdrag som föreslår nästa del. Förslaget kommer som en ny fråga till dig.',
            'Inget görs nu. Pausa projektet i Styrning om det ska vila. Stoppvakten frågar tidigast om 24 timmar igen.',
            'stoppvakt', p.id, 'hog', now() + interval '2 days', v_rek)
    returning id into v_id;
    insert into zeus_stoppvakt (typ, agarbeslut_id, project_id, order_id) values ('stillastaende', v_id, p.id, null);
    v_n := v_n + 1;
  end loop;
  -- 261: ärendena utreds, avslutas och sammanfattas (regel 1). Ett fel här stoppar aldrig stoppvakten.
  begin
    perform zeus_utredning_svep();
  exception when others then
    insert into agent_events (event_type, data) values ('utredning_261_fel', jsonb_build_object('del', 'svep', 'fel', left(sqlerrm, 300)));
  end;
  return v_n;
end $$;
revoke all on function zeus_stoppvakt() from public, anon, authenticated, service_role;
-- Stoppvaktens fråga om ett uppdrag i felkön är teknisk (punkt 4): ett incidentärende som Zeus utreder, ingen fråga.
-- Regel 31 och 32 (budget, nödstoppet) gäller före; deras rekommendationer finns aldrig i en felköfråga.
-- Före regel 29 (granskningen av #625): ett stopp vid det gemensamma månadstaket, en nyckel eller ett konto, eller
-- riktningen är ägarens och går till kön som före 261.
insert into zeus_beslut_regel (prioritet, fragat_av, typ, kategori, falt, monster, klass, ny_kategori, arende_klass, ansvarig, nasta_atgard, motivering) values
  (26, 'stoppvakt', null, null, 'alla', '(gemensamt månadstak|totaltak|budget\.manadstak_totalt_sek)', 'affar', 'budget_over_mandat', null, 'agaren', null,
   'Stoppvakten (261): uppdraget stoppades av det gemensamma månadstaket. Att höja taket är ägarens beslut (BK-C); ingen utredning.'),
  (27, 'stoppvakt', null, null, 'alla', '(ingen aktiv nyckel|fel_nyckel|saldo_slut|nyckeln (saknas|avvisades)|HTTP 40[13]|ogiltig (api-)?nyckel)', 'agaratgard', 'nyckel', null, 'agaren', null,
   'Stoppvakten (261): uppdraget stoppades av en nyckel eller ett konto. Nycklar är BK-C; ingen utredning.'),
  (28, 'stoppvakt', null, null, 'alla', '\mriktning(en)?\M', 'affar', 'riktning', null, 'agaren', null,
   'Stoppvakten (261): stoppet gäller projektets riktning, ägarens beslut; ingen utredning.')
on conflict (prioritet) do update
  set fragat_av = excluded.fragat_av, typ = excluded.typ, kategori = excluded.kategori, falt = excluded.falt,
      monster = excluded.monster, klass = excluded.klass, ny_kategori = excluded.ny_kategori,
      arende_klass = excluded.arende_klass, ansvarig = excluded.ansvarig, nasta_atgard = excluded.nasta_atgard,
      motivering = excluded.motivering, aktiv = true;
insert into zeus_beslut_regel (prioritet, fragat_av, typ, kategori, falt, monster, klass, ny_kategori, arende_klass, ansvarig, nasta_atgard, motivering) values
  (29, 'stoppvakt', null, null, 'rubrik', '^Zeus har stannat: ', 'teknisk', null, 'incident', 'zeus',
   'Zeus utreder stoppet (261): kör igen, avfärda eller rätta orsaken.',
   'Ett uppdrag i felkön är ett tekniskt stopp. Sedan 261 utreder Zeus det själv och kör igen eller avfärdar (zeus_utredning_felko); ingen fråga till ägaren.')
on conflict (prioritet) do update
  set fragat_av = excluded.fragat_av, typ = excluded.typ, kategori = excluded.kategori, falt = excluded.falt,
      monster = excluded.monster, klass = excluded.klass, ny_kategori = excluded.ny_kategori,
      arende_klass = excluded.arende_klass, ansvarig = excluded.ansvarig, nasta_atgard = excluded.nasta_atgard,
      motivering = excluded.motivering, aktiv = true;

-- ================================================================ 7. växeln: utredningens tak och modell

-- 261 (Qodos fynd på #624): en pågående utredning för uppdraget är låst till den modell som databasen valde, före
-- arbetsytans lås (växeln tar utredningens lås först). Arbetsytans eller klassens lås nekar därför inte utredningens
-- egen modell; varje annan modell nekas av zeus_vaxel_zz_utredning_guard.
create or replace function zeus_vaxel_utredning_undantag(p_task uuid, p_provider text, p_model text)
returns boolean language sql stable security definer set search_path = public as $$
  select p_task is not null and exists (
    select 1 from zeus_utredning u
     where u.task_id = p_task and u.status = 'pagar' and u.leverantor = p_provider and u.modell = p_model)
$$;
revoke all on function zeus_vaxel_utredning_undantag(uuid, text, text) from public, anon, authenticated, service_role;

-- 252:s reservationsgrind (146:s, SECURITY DEFINER sedan 159), kopierad i sin helhet; tillägget (261) är undantaget
-- för en pågående utrednings egen modell från arbetsytans lås. Allt annat prövas som förut.
create or replace function zeus_vaxel_reserve_guard()
returns trigger
language plpgsql
security definer  -- 159
set search_path = public
as $$
declare
  ws zeus_workspaces;
  pr zeus_model_prices;
  task_ws uuid;
  task_vag text;
  lk zeus_model_locks;
  spent numeric;
  task_budget numeric;
  task_spent numeric;
  jev_tak int;
  worst jsonb;
  f zeus_larande_forsok;
  v_prefix text;
begin
  if new.workspace_id is null then
    raise exception 'vaxel_spärr: workspace_id saknas';
  end if;
  -- 146: låsordning globalt -> arbetsyta, för alla rader som kan kosta.
  if new.status is distinct from 'hoppad' then
    perform zeus_budget_globalt_lasa();
  end if;
  select * into ws from zeus_workspaces where id = new.workspace_id for update;
  if not found then
    raise exception 'vaxel_spärr: okänd arbetsyta';
  end if;
  if new.task_id is not null then
    select workspace_id, kostnadsvag into task_ws, task_vag from agent_tasks where id = new.task_id;
    if task_ws is distinct from new.workspace_id then
      raise exception 'vaxel_spärr: isolering, uppdraget hör till en annan arbetsyta';
    end if;
    -- 146 (§7.2c): ett direkt uppdrag gör inga växelreservationer.
    if task_vag = 'direkt' then
      raise exception 'vaxel_spärr: uppdraget har kostnadsväg direkt och gör inga växelanrop';
    end if;
  end if;

  if new.status = 'hoppad' then
    if new.kostnad_sek <> 0 then
      raise exception 'vaxel_spärr: en överhoppad modell kostar 0 kr';
    end if;
    if new.fel is null then
      raise exception 'vaxel_spärr: en överhoppad modell loggas med orsak';
    end if;
    new.created_at := now();
    new.updated_at := null;
    new.godkand := null;
    return new;
  end if;

  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    raise exception 'vaxel_spärr: nödstoppet är på; inga modellanrop';
  end if;
  if ws.status <> 'aktiv' then
    raise exception 'vaxel_spärr: arbetsytan % är %', ws.slug, ws.status;
  end if;
  if new.status <> 'reserverad' then
    raise exception 'vaxel_spärr: ett anrop reserveras innan det körs (status reserverad)';
  end if;
  if not (new.provider = any(ws.tillatna_leverantorer)) then
    raise exception 'vaxel_spärr: leverantören % är inte tillåten i arbetsytan %', new.provider, ws.slug;
  end if;
  if not exists (select 1 from zeus_providers p where p.id = new.provider and p.aktiv) then
    raise exception 'vaxel_spärr: leverantören % är avstängd', new.provider;
  end if;

  if new.provider = 'jev' then
    jev_tak := coalesce((zeus_installning('jev.prov_per_dygn') #>> '{}')::int, 0);
    if (select count(*) from zeus_vaxel_log l
        where l.workspace_id = ws.id and l.provider = 'jev' and l.status <> 'hoppad'
          and (l.created_at at time zone 'Europe/Stockholm')::date
              = (now() at time zone 'Europe/Stockholm')::date) >= jev_tak then
      raise exception 'vaxel_spärr: dygnets Jev-tak (%) är nått i arbetsytan % (jev.prov_per_dygn)', jev_tak, ws.slug;
    end if;
  end if;

  select * into pr from zeus_model_prices where provider = new.provider and model = new.model;
  if not found or not pr.aktiv then
    raise exception 'vaxel_spärr: modellen %/% saknar aktivt pris', new.provider, new.model;
  end if;
  if pr.tier <> 'abonnemang' and new.kostnad_sek <= 0 and new.klass <> 'research' then
    raise exception 'vaxel_spärr: reservationen måste uppskatta en kostnad över 0 kr';
  end if;
  new.tier := pr.tier;

  -- 146 (§7.2d): research bara i ett pågående lärandeförsök, med värsta fallet räknat här.
  if new.klass = 'research' then
    if coalesce((zeus_installning('vaxel.research_sparrad') #>> '{}')::boolean, false) then
      raise exception 'zeus_spärr: research är spärrad efter en avvikelse; ägaren häver spärren';
    end if;
    if coalesce(new.idempotency_key, '') !~ '^larande:.{16,200}:research:[1-9][0-9]{0,2}$' then
      raise exception 'vaxel_spärr: research kräver lärandeförsökets nyckel larande:{nyckel}:research:{n}';
    end if;
    v_prefix := regexp_replace(new.idempotency_key, ':[0-9]+$', '');
    select * into f from zeus_larande_forsok
     where nyckel = substring(v_prefix from 9 for length(v_prefix) - 17);
    if not found or f.steg <> 'research' or f.status <> 'pagar' or f.task_id is distinct from new.task_id then
      raise exception 'vaxel_spärr: research kräver ett pågående researchförsök för uppdraget';
    end if;
    if exists (select 1 from zeus_vaxel_log l
               where left(l.idempotency_key, length(v_prefix) + 1) = v_prefix || ':' and l.status = 'osaker') then
      raise exception 'zeus_spärr: ett osäkert researchanrop i försöket väntar på ägarens avstämning';
    end if;
    worst := zeus_vaxel_research_worst(new.provider, new.model, new.max_tokens, new.max_uses);
    new.kostnad_sek := (worst ->> 'worst_sek')::numeric;
    new.pris_snapshot := worst - 'worst_sek';
  elsif new.max_uses is not null or new.pris_snapshot is not null then
    raise exception 'vaxel_spärr: webbsökning finns bara i klassen research';
  end if;

  select * into lk from zeus_model_locks
  where workspace_id = ws.id and (klass = new.klass or klass is null) and giltig_till > now()
  order by (klass is null)
  limit 1;
  if found and (lk.provider, lk.model) is distinct from (new.provider, new.model)
     and not zeus_vaxel_utredning_undantag(new.task_id, new.provider, new.model) then  -- 261
    raise exception 'vaxel_spärr: arbetsytan % är låst till %/%', ws.slug, lk.provider, lk.model;
  end if;

  -- 252: arbetsytans månadsbudget är ett småtak under det gemensamma taket; den prövas bara i prov.
  if zeus_smatak_prov() then
    if ws.monthly_budget_sek <= 0 then
      raise exception 'budget_spärr: arbetsytan % har ingen budget (0 kr). Ägaren sätter budget i Kommandobryggan.', ws.slug;
    end if;
    spent := zeus_workspace_month_spend(ws.id);
    if spent + new.kostnad_sek > ws.monthly_budget_sek then
      raise exception 'budget_spärr: arbetsytan % har förbrukat % av % kr; anropet skulle kosta upp till % kr',
        ws.slug, round(spent, 2), ws.monthly_budget_sek, round(new.kostnad_sek, 2);
    end if;
  end if;
  -- 146 (§7.2): det gemensamma taket, under det globala låset som togs först. Det enda penningtaket (252).
  perform zeus_budget_globalt_prova(new.kostnad_sek);

  -- 252: uppdragets budget (055) stoppar inte längre; den prövas bara i prov.
  if new.task_id is not null and zeus_smatak_prov() then
    select coalesce(t.budget_sek, (zeus_installning('uppdrag.standardbudget_sek') #>> '{}')::numeric)
      into task_budget from agent_tasks t where t.id = new.task_id;
    select coalesce(sum(l.kostnad_sek), 0) into task_spent from zeus_vaxel_log l
    where l.task_id = new.task_id and l.status in ('reserverad', 'klar', 'fel', 'osaker');
    if task_spent + new.kostnad_sek > coalesce(task_budget, 0) then
      raise exception 'budget_spärr: uppdraget har förbrukat % av % kr; anropet skulle kosta upp till % kr',
        round(task_spent, 4), coalesce(task_budget, 0), round(new.kostnad_sek, 4);
    end if;
  end if;

  new.avvikelse := null;
  new.web_search_requests := null;
  new.created_at := now();
  new.updated_at := null;
  new.godkand := null;
  return new;
end $$;
-- Efter 146:s grind (namnet sorteras sist): en utredning är låst till sin modell och sitt tak (punkt 1).
create or replace function zeus_vaxel_zz_utredning_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  u zeus_utredning;
  v_spent numeric;
begin
  if new.status is distinct from 'reserverad' or new.task_id is null then
    return new;
  end if;
  select * into u from zeus_utredning where task_id = new.task_id and status = 'pagar';
  if u.id is null then
    return new;
  end if;
  if (new.provider, new.model) is distinct from (u.leverantor, u.modell) then
    raise exception 'vaxel_spärr: utredningen (261) är låst till %/%', u.leverantor, u.modell;
  end if;
  select coalesce(sum(l.kostnad_sek), 0) into v_spent from zeus_vaxel_log l
   where l.task_id = new.task_id and l.status in ('reserverad', 'klar', 'fel', 'osaker');
  if v_spent + coalesce(new.kostnad_sek, 0) > u.tak_sek then
    raise exception 'budget_spärr: utredningens tak (261) är % kr; förbrukat och reserverat % kr, anropet upp till % kr',
      u.tak_sek, round(v_spent, 4), round(coalesce(new.kostnad_sek, 0), 4);
  end if;
  return new;
end $$;
revoke all on function zeus_vaxel_zz_utredning_guard() from public, anon, authenticated, service_role;
drop trigger if exists zeus_vaxel_zz_utredning_guard on zeus_vaxel_log;
create trigger zeus_vaxel_zz_utredning_guard before insert on zeus_vaxel_log
  for each row execute function zeus_vaxel_zz_utredning_guard();

-- ================================================================ 8. loggning och ångra

-- Zeus egna omkörningar (felko_kor_igen) och tidsgodkännanden (byggorder_tid_auto) loggas i zeus_sjalvandring. 249:s
-- omkörning loggar själv (via miljo_omforsok).
create or replace function zeus_utredning_handelse_logga()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.event_type = 'felko_kor_igen' and coalesce(new.data ->> 'aktor', 'zeus') !~* '^(ägaren|agaren|owner)'
     and coalesce(new.data ->> 'via', '') <> 'miljo_omforsok' and new.task_id is not null then
    perform zeus_utredning_logga('omforsok', (select coalesce(t.projekt_id, t.board_project_id) from agent_tasks t where t.id = new.task_id),
      'uppdrag:' || new.task_id, 'felko', 'pending',
      'Zeus körde uppdraget igen (' || coalesce(new.data ->> 'via', 'okänt') || ', 261 loggar).',
      jsonb_build_object('task', new.task_id, 'via', new.data ->> 'via', 'order', new.data ->> 'order', 'handelse', new.id));
  elsif new.event_type = 'byggorder_tid_auto' then
    perform zeus_utredning_logga('tid', (select o.project_id from zeus_byggorder o where o.id::text = new.data ->> 'order'),
      'tid:' || coalesce(new.data ->> 'order', '?'), null, new.data ->> 'godkand_min',
      'Zeus godkände tiden för ordern själv inom bygge.tid_auto_max_min (224, 261 loggar).',
      jsonb_build_object('order', new.data ->> 'order', 'minuter', new.data -> 'minuter', 'handelse', new.id));
  end if;
  return null;
end $$;
revoke all on function zeus_utredning_handelse_logga() from public, anon, authenticated, service_role;
drop trigger if exists zeus_utredning_handelse_logga on agent_events;
create trigger zeus_utredning_handelse_logga after insert on agent_events
  for each row when (new.event_type in ('felko_kor_igen', 'byggorder_tid_auto'))
  execute function zeus_utredning_handelse_logga();

-- Avbryter ett uppdrag som inte har startat (för ångra).
create or replace function zeus_utredning_avbryt_uppdrag(p_task uuid, p_orsak text)
returns boolean language plpgsql security definer set search_path = public as $$
declare n int;
begin
  perform set_config('zeus.uppdrag_fn', '1', true);
  update agent_tasks set status = 'cancelled', i_felko = false,
         felko_orsak = left(coalesce(felko_orsak, '') || ' ' || p_orsak, 2000)
   where id = p_task and status in ('pending', 'failed');
  get diagnostics n = row_count;
  perform set_config('zeus.uppdrag_fn', '', true);
  return n > 0;
end $$;
revoke all on function zeus_utredning_avbryt_uppdrag(uuid, text) from public, anon, authenticated, service_role;

-- 261:s ångra (anropas av zeus_sjalvandring_angra för ägaren): utredning, nasta_atgard (251) och omforsok (249, 261).
create or replace function zeus_utredning_angra(s zeus_sjalvandring)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  u zeus_utredning;
  h zeus_utredning_hall;
  o zeus_byggorder;
  v_task uuid;
  v_ids bigint[];
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren ångrar en självändring';
  end if;
  if s.angrad_at is not null then
    raise exception 'zeus_spärr: självändringen är redan ångrad';
  end if;
  if s.vad = 'utredning' and s.nyckel like 'utredning:%' then
    select * into u from zeus_utredning where id = substr(s.nyckel, 11)::uuid for update;
    if u.id is null or u.status <> 'pagar'
       or exists (select 1 from agent_tasks t where t.id = u.task_id and t.status in ('claimed', 'running', 'waiting_approval')) then
      raise exception 'zeus_spärr: utredningen kan inte ångras nu (den körs eller är klar)';
    end if;
    perform zeus_utredning_avbryt_uppdrag(u.task_id, 'Utredningen ångrades av ägaren (261).');
    update zeus_utredning set status = 'avbruten', avslutad_at = now(), utfall = 'Ångrad av ägaren.' where id = u.id;
    update zeus_arende set status = 'oppen', uppdaterad_at = now(),
           nasta_atgard = 'Utredningen ångrades av ägaren; Zeus utreder inte ärendet igen själv (261).'
     where id = u.arende_id and status = 'pagar';
  elsif s.vad = 'utredning' and s.nyckel like 'hall:%' then
    select * into h from zeus_utredning_hall where order_id = substr(s.nyckel, 6)::uuid and slappt_at is null for update;
    if h.id is null then
      raise exception 'zeus_spärr: ordern väntar inte längre på en utredning';
    end if;
    if coalesce((zeus_utredning_slapp(h.id, 'ångrad av ägaren', 'Ägaren ångrade väntan (261).') ->> 'kvar')::boolean, false) then
      raise exception 'zeus_spärr: väntan kan inte ångras nu (uppdraget körs fortfarande)';
    end if;
  elsif s.vad = 'utredning' and s.nyckel like 'system_ci:%' then
    select array_agg(x::bigint) into v_ids from jsonb_array_elements_text(coalesce(s.bevis -> 'forsok', '[]'::jsonb)) x;
    update zeus_forsok set felsignatur = felsignatur_fore, felsignatur_fore = null, systemfel = null
     where (id = any(coalesce(v_ids, '{}')) or systemfel = s.nyckel) and systemfel = s.nyckel and felsignatur_fore is not null;
    for h in select * from zeus_utredning_hall where arende_id = (s.bevis ->> 'arende')::uuid and slappt_at is null loop
      perform zeus_utredning_slapp(h.id, 'ångrad av ägaren', 'Ägaren ångrade flaggan system_ci (261).');
    end loop;
    update zeus_utredning set status = 'avbruten', avslutad_at = now(), utfall = 'Ångrad av ägaren.'
     where arende_id = (s.bevis ->> 'arende')::uuid and status = 'pagar';
    update zeus_arende set status = 'stangd', stangd_at = now(), uppdaterad_at = now(), utfall = 'Flaggan system_ci ångrades av ägaren (261).'
     where id = (s.bevis ->> 'arende')::uuid and status in ('oppen', 'pagar');
  elsif s.vad = 'utredning' then
    raise exception 'zeus_spärr: självändringen kan inte ångras här (%)', s.nyckel;
  elsif s.vad = 'nasta_atgard' then
    -- 251:s utredningsorder: stoppas om den inte har startat.
    select * into o from zeus_byggorder where id = substr(s.nyckel, 11)::uuid for update;
    if o.id is null or o.status <> 'planerad'
       or exists (select 1 from agent_tasks t where t.id = o.task_id and t.status in ('claimed', 'running', 'waiting_approval'))
       or exists (select 1 from zeus_moln_korningar k where k.byggorder_id = o.id and k.status in ('begard', 'startad')) then
      raise exception 'zeus_spärr: utredningsordern kan inte ångras nu (den byggs eller är klar)';
    end if;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'stoppad', uppdaterad_at = now(), utfall = 'Utredningsordern (251) ångrades av ägaren.' where id = o.id;
    perform set_config('zeus.byggorder_fn', '', true);
    if o.task_id is not null then
      perform zeus_utredning_avbryt_uppdrag(o.task_id, 'Utredningsordern ångrades av ägaren (261).');
    end if;
  elsif s.vad = 'omforsok' then
    -- 249:s (byggorder:<order>) eller 261:s (uppdrag:<uppdrag>). Uppdraget avbryts om det inte har startat.
    if s.nyckel like 'byggorder:%' then
      select * into o from zeus_byggorder where id = substr(s.nyckel, 11)::uuid for update;
      v_task := o.task_id;
    elsif s.nyckel like 'uppdrag:%' then
      v_task := substr(s.nyckel, 9)::uuid;
    end if;
    if v_task is null or not exists (select 1 from agent_tasks t where t.id = v_task and t.status = 'pending') then
      raise exception 'zeus_spärr: omkörningen kan inte ångras nu (uppdraget har startat eller finns inte)';
    end if;
    perform zeus_utredning_avbryt_uppdrag(v_task, 'Omkörningen ångrades av ägaren (261).');
    if o.id is not null and o.status = 'planerad' and s.fran in ('stoppad', 'underkand') then
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = s.fran, uppdaterad_at = now() where id = o.id;
      perform set_config('zeus.byggorder_fn', '', true);
    end if;
  else
    raise exception 'zeus_spärr: självändringen kan inte ångras här';
  end if;
  update zeus_sjalvandring set angrad_at = now() where id = s.id;
  insert into agent_events (event_type, data)
  values ('sjalvandring_angrad_261', jsonb_build_object('sjalvandring', s.id, 'vad', s.vad, 'nyckel', s.nyckel, 'aktor', zeus_owner_actor()));
  return jsonb_build_object('id', s.id, 'vad', s.vad, 'till', s.fran);
end $$;
revoke all on function zeus_utredning_angra(zeus_sjalvandring) from public, anon, authenticated, service_role;

-- 230:s funktion, kopierad i sin helhet; tillägget (261) är märkt 261.
create or replace function zeus_sjalvandring_angra(p_id bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  s zeus_sjalvandring;
  o zeus_byggorder;  -- 229
  v_fas text;  -- 230
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren ångrar en självändring';
  end if;
  select * into s from zeus_sjalvandring where id = p_id for update;
  -- 261: utredning, 251:s utredningsorder (nasta_atgard) och omkörningar (omforsok) ångras av 261.
  if s.id is not null and (s.vad = 'utredning' or (s.vad = 'nasta_atgard' and s.nyckel like 'utredning:%') or s.vad = 'omforsok') then
    return zeus_utredning_angra(s);
  end if;
  if s.id is null or s.angrad_at is not null
     or not (s.vad = 'autonomi' or (s.vad = 'kontext' and s.nyckel like 'brief:%')
             or (s.vad = 'budget' and s.nyckel like 'byggorder:%')  -- 229
             or (s.vad = 'fas' and s.project_id is not null)) then  -- 230
    raise exception 'zeus_spärr: självändringen finns inte, är redan ångrad eller kan inte ångras här';
  end if;
  if s.vad = 'budget' then
    -- 229: Zeus höjning av en orders budget. Budgeten återställs om ordern inte byggs och ingen har ändrat den sedan.
    select * into o from zeus_byggorder where id = substr(s.nyckel, 11)::uuid for update;
    if o.id is null or o.status not in ('planerad', 'stoppad') or o.budget_sek <> s.till::numeric
       or exists (select 1 from agent_tasks t where t.id = o.task_id and t.status in ('claimed', 'running', 'waiting_approval'))
       or exists (select 1 from zeus_moln_korningar k where k.byggorder_id = o.id and k.status in ('begard', 'startad')) then
      raise exception 'zeus_spärr: budgeten kan inte ångras nu (ordern byggs, är klar eller har fått en annan budget)';
    end if;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = s.fran::numeric, uppdaterad_at = now() where id = o.id;
    perform set_config('zeus.byggorder_fn', '', true);
    if o.task_id is not null then
      perform set_config('zeus.byggorder_budget_task', o.task_id::text, true);
      perform set_config('zeus.byggorder_budget_sek', least(s.fran::numeric, 500)::text, true);
      update agent_tasks set budget_sek = budget_sek where id = o.task_id;
      perform set_config('zeus.byggorder_budget_task', '', true);
      perform set_config('zeus.byggorder_budget_sek', '', true);
    end if;
    insert into agent_events (task_id, event_type, data) values (o.task_id, 'byggorder_budget_angrad',
      jsonb_build_object('order', o.id, 'fran', s.till, 'till', s.fran, 'sjalvandring', s.id, 'aktor', zeus_owner_actor()));
  elsif s.vad = 'fas' then
    -- 230: Zeus automatiska fassteg ångras bara om projektet står kvar i fasen som Zeus satte.
    select phase into v_fas from board_projects where id = s.project_id for update;
    if v_fas is distinct from s.till then
      raise exception 'zeus_spärr: projektet står inte längre i fasen % (fas %); fassteget kan inte ångras', s.till, v_fas;
    end if;
    update board_projects set phase = s.fran where id = s.project_id;
    insert into board_phase_log (project_id, from_phase, to_phase, note)
    values (s.project_id, s.till, s.fran, 'Fasgrinden (230): ägaren ångrade Zeus fassteg, självändring ' || s.id);
  elsif s.vad = 'autonomi' then
    update zeus_autonomi set niva = s.fran, andrad_av = 'agaren', andrad_at = now(), motivering = 'Ägaren ångrade självändring ' || s.id
     where project_id = s.project_id and uppgiftstyp = s.nyckel;
  else
    update zeus_initiativ set brief_produkt = s.fran::jsonb ->> 'produkt', brief_teknik = s.fran::jsonb ->> 'teknik',
                              brief_uppdaterad_at = now()
     where id = substr(s.nyckel, 7)::uuid;
  end if;
  update zeus_sjalvandring set angrad_at = now() where id = s.id;
  return jsonb_build_object('id', s.id, 'vad', s.vad, 'till', s.fran);
end $$;
revoke all on function zeus_sjalvandring_angra(bigint) from public, anon, service_role;
grant execute on function zeus_sjalvandring_angra(bigint) to authenticated;

-- ================================================================ 9. äldre självtester

-- 251:s självtest prövar utredningsordern som den var före 261 (zeus.incident_261_prov stänger av 261:s regler), och
-- 253:s prövar att stoppvaktens felkö ger en fråga (regel 29 är av under provet). Samma mönster som 253:s omslutningar:
-- flaggan sätts bara här, transaktionslokalt, och återställs efter anropet.
do $prov$
declare n text;
begin
  foreach n in array array['nasta_atgard_251', 'beslutsrouting_253'] loop
    if to_regprocedure('public.zeus_fore261_selftest_' || n || '()') is null then
      execute format('alter function zeus_selftest_%s() rename to zeus_fore261_selftest_%s', n, n);
    end if;
  end loop;
end $prov$;
revoke all on function zeus_fore261_selftest_nasta_atgard_251() from public, anon, authenticated, service_role;
revoke all on function zeus_fore261_selftest_beslutsrouting_253() from public, anon, authenticated, service_role;

create or replace function zeus_selftest_nasta_atgard_251()
returns table (test text, ok boolean, detalj text) language plpgsql set search_path = public as $$
begin
  perform set_config('zeus.incident_261_prov', '1', true);
  return query select * from zeus_fore261_selftest_nasta_atgard_251();
  perform set_config('zeus.incident_261_prov', '', true);
end $$;
revoke all on function zeus_selftest_nasta_atgard_251() from public, anon, authenticated, service_role;

create or replace function zeus_selftest_beslutsrouting_253()
returns table (test text, ok boolean, detalj text) language plpgsql set search_path = public as $$
declare v_aktiv boolean := (select aktiv from zeus_beslut_regel where prioritet = 29);
begin
  perform set_config('zeus.incident_261_prov', '1', true);
  update zeus_beslut_regel set aktiv = false where prioritet = 29 and aktiv;
  return query select * from zeus_fore261_selftest_beslutsrouting_253();
  update zeus_beslut_regel set aktiv = coalesce(v_aktiv, true) where prioritet = 29;
  perform set_config('zeus.incident_261_prov', '', true);
end $$;
revoke all on function zeus_selftest_beslutsrouting_253() from public, anon, authenticated;
grant execute on function zeus_selftest_beslutsrouting_253() to service_role;

-- ================================================================ 10. självtestet

-- Prov i en återrullad transaktion (tests/db/incidenter_261.sql kör det med mutationsprov). Fallen i ordning:
--  1 regel 1: ett ärende ger exakt ett utredningsuppdrag med en annan leverantör och taket; ett andra svep ingen ny
--  2 regel 1: växeln nekar en annan modell och en reservation över taket, men inte en inom taket, också med arbetsytans lås
--  3 regel 1: ett misslyckat försök körs en gång till, sedan inget tredje; ärendet står kvar loggat, inte hos ägaren
--  4 regel 1: "Behöver ägaren" bara för nyckel, budget eller riktning; KÖR_IGEN löser ärendet
--  5 regel 2: samma röda jobb två gånger i kedjan ger en utredning, ingen tredje rättning; KÖR_IGEN ger rättningen
--  6 regel 2: samma fel två gånger i förbedömningen ger en utredning, inte en utredningsorder med en ny byggare
--  7 regel 3: tre underkännanden med samma jobb hos två byggare ger system_ci, väntan och oförändrade betyg; ångra
--  8 regel 3: två underkännanden ger ingen flagga (granskningen lägger rättningen som förut)
--  9 punkt 4: stoppvaktens felköfråga blir ett ärende med en utredning; ett tillfälligt fel körs igen av Zeus
-- 10 regel 1: ett mergeärende med grön CI, squash och tom C-lista stängs utan modellanrop; rött CI står kvar
-- 11 regel 1: en sammanfattning om dagen, ett informationsärende
-- 12 punkt 5: varje beslut loggas i zeus_sjalvandring och en utredning kan ångras
-- 13 ingen teknisk fråga i zeus_agarbeslut
-- 14 gränserna: ingen rättning över bygge.max_rattningar; ett löst systemfel inom fönstret ger ingen ny utredning
-- 15 totaltaket, en nyckel eller riktningen i felkön går till ägaren; en utredning som taket stoppar till ägaren
-- 16 rättigheterna
create or replace function zeus_selftest_incidenter_261()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; v jsonb;
  ide uuid; p uuid; o uuid; tk uuid; pl uuid; wsz uuid; wsp uuid;
  a uuid; a2 uuid; a3 uuid; a4 uuid; x1 uuid; x2 uuid; o2 uuid; tk2 uuid; t1 uuid; t2 uuid;
  u zeus_utredning; u2 zeus_utredning;
  n0 int; n int; v_nya int := 0; ma text; sj bigint; msg text; v_andel numeric; v_sig text;
  ci text := 'CI är röd: test: failure; lint: success; forhandsvisning (inte obligatorisk, avgör inte): failure';
  bed jsonb := jsonb_build_object('typ', 'kod', 'svarighet', 'medel', 'min_niva', 1, 'tokens_in', 20000, 'tokens_out', 2000,
                                  'minuter', 6, 'risk_tid', 'lag', 'dela', false, 'delningsforslag', '[]'::jsonb,
                                  'motivering', 'Selftest 261: en del som har misslyckats.');
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI.', 'klart_nar', jsonb_build_array('CI grön'),
                       'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5),
    jsonb_build_object('nr', 2, 'titel', 'Stil', 'mal', 'En stilmall för sidan.', 'klart_nar', jsonb_build_array('CI grön'),
                       'sokvagar', jsonb_build_array('stil.css'), 'uppskattad_sek', 5),
    jsonb_build_object('nr', 3, 'titel', 'Skript', 'mal', 'Ett skript för sidan.', 'klart_nar', jsonb_build_array('CI grön'),
                       'sokvagar', jsonb_build_array('app.js'), 'uppskattad_sek', 5));
begin
  begin
    perform set_config('zeus.incident_261_prov', '', true);
    perform zeus_testhjalp_projekt_nycklar();  -- 190 (sätter zeus.modellbudget_prov; 261 prövas utan den)
    perform set_config('zeus.modellbudget_prov', '', true);
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = standard
     where nyckel in ('utredning.tak_sek', 'utredning.max_forsok', 'utredning.system_ci_antal', 'utredning.system_ci_timmar',
                      'utredning.sammanfattning_timmar', 'utredning.tillfalligt_max');
    wsz := (select id from zeus_workspaces where slug = 'zeus');
    wsp := (select id from zeus_workspaces where slug = 'projekt');
    update zeus_workspaces set status = 'aktiv', vaxel_pa = true,
           tillatna_leverantorer = array(select distinct x from unnest(tillatna_leverantorer || array['anthropic', 'openai', 'moonshot']) x)
     where id = wsz;
    perform set_config('zeus.secret_fn', '1', true);
    insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
    select gen_random_uuid(), wsz, k, 'selftest 261', gen_random_uuid(), 'xxxx', 'fungerar'
      from unnest(array['anthropic', 'openai']) k
     where not exists (select 1 from zeus_secrets s where s.workspace_id = wsz and s.kind = k and s.aktiv and s.status not in ('fel_nyckel', 'saldo_slut'));
    perform set_config('zeus.secret_fn', '', true);
    -- Den inblandade modellen ur routningen (inga modellnamn i koden).
    ma := (select q.model from zeus_routing q where q.klass = 'skriva' and q.provider = 'anthropic' order by q.ordning limit 1);
    if ma is null or not zeus_utredning_anropbar('anthropic', ma)
       or not exists (select 1 from zeus_routing q where q.klass = 'skriva' and q.provider <> 'anthropic' and zeus_utredning_anropbar(q.provider, q.model)) then
      raise exception 'selftest 261: saknar två anropbara leverantörer i arbetsytan zeus';
    end if;
    -- Projektet med en godkänd plan i tre delar (som 251:s prov).
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Incidenter självtest 261', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/261')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          1000, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 261: tre delar.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    pl := (select plan_id from zeus_byggorder where id = o);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o || '] Del 1: Skelett', wsp, 'projekt', 30, p, 'bygg', 'pending') returning id into tk;
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('Selftest 261: andra uppdraget', wsp, 'projekt', 30, p, 'bygg', 'pending') returning id into tk2;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk, budget_sek = 30 where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    -- Ärenden som redan står öppna (i drift, eller från uppställningen) prövas inte här; de stängs i den återrullade transaktionen.
    update zeus_arende set status = 'stangd', stangd_at = now() where status in ('oppen', 'pagar');
    n0 := (select count(*) from zeus_agarbeslut where status = 'vantar');

    -- 1. Ett ärende ger exakt ett utredningsuppdrag, en annan leverantör och taket. Ett andra svep lägger inget nytt.
    msg := null;
    a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest', 'signatur', 'selftest:261:a',
           'rubrik', 'Självtest 261: en incident', 'beskrivning', 'Självtest 261: anthropic var inblandad.',
           'underlag', jsonb_build_object('leverantorer', jsonb_build_array('anthropic'))));
    r := zeus_utredning_svep();
    perform zeus_utredning_svep();
    select * into u from zeus_utredning where arende_id = a;
    if (select count(*) from zeus_utredning where arende_id = a) <> 1 then
      msg := 'ärendet fick ' || (select count(*) from zeus_utredning where arende_id = a) || ' utredningar';
    elsif u.leverantor = 'anthropic' or u.avslappad or not ('anthropic' = any (u.uteslutna)) then
      msg := 'utredningen valde den inblandade leverantören: ' || u.leverantor;
    elsif u.tak_sek <> 20 or u.status <> 'pagar' then
      msg := 'taket eller statusen är fel: ' || u.tak_sek || ', ' || u.status;
    elsif not exists (select 1 from agent_tasks t where t.id = u.task_id and t.workspace_id = wsz and t.status = 'pending'
                        and t.goal like '[TEXTLÄGE] [KLASS:skriva] [UTREDNING ' || a || ']%') then
      msg := 'uppdraget går inte den befintliga vägen (textläge i arbetsytan zeus)';
    elsif (select count(*) from agent_tasks t where t.goal like '%[UTREDNING ' || a || ']%') <> 1 then
      msg := 'mer än ett uppdrag för ärendet';
    elsif (select status from zeus_arende where id = a) <> 'pagar' or (select forsok from zeus_arende where id = a) <> 1 then
      msg := 'ärendet står inte som pågående med ett försök';
    end if;
    test := '1. regel 1: ett ärende ger exakt ett utredningsuppdrag, en annan leverantör, taket 20 kr; inget nytt i nästa svep';
    ok := msg is null; detalj := coalesce(msg, u.leverantor || '/' || u.modell); return next;

    -- 2. Växeln: en annan modell nekas, en reservation över taket nekas, en inom taket går igenom.
    msg := null;
    begin
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
      values (wsz, u.task_id, 'skriva', 'anthropic', ma, 'reserverad', 0.5, 'selftest');
      msg := 'en annan modell än utredningens reserverades';
    exception when others then
      if sqlerrm not like '%utredningen (261) är låst%' then msg := 'fel nej för en annan modell: ' || sqlerrm; end if;
    end;
    begin
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
      values (wsz, u.task_id, 'skriva', u.leverantor, u.modell, 'reserverad', 25, 'selftest');
      msg := coalesce(msg, 'en reservation över utredningens tak gick igenom');
    exception when others then
      if sqlerrm not like 'budget_spärr: utredningens tak (261)%' then msg := coalesce(msg, 'fel nej över taket: ' || sqlerrm); end if;
    end;
    begin
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
      values (wsz, u.task_id, 'skriva', u.leverantor, u.modell, 'reserverad', 1, 'selftest');
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar') - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, 'en reservation inom taket nekades: ' || sqlerrm); end if;
    end;
    -- Arbetsytans lås till en annan modell: utredningens egen modell går igenom, låsets modell nekas för utredningen,
    -- och låset gäller som förut för ett annat uppdrag.
    begin
      insert into zeus_model_locks (workspace_id, klass, provider, model, orsak, giltig_till)
      values (wsz, 'skriva', 'anthropic', ma, 'selftest 261', now() + interval '1 hour');
      begin
        insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
        values (wsz, u.task_id, 'skriva', u.leverantor, u.modell, 'reserverad', 1, 'selftest');
      exception when others then
        msg := coalesce(msg, 'arbetsytans lås nekade utredningens modell: ' || sqlerrm);
      end;
      begin
        insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
        values (wsz, u.task_id, 'skriva', 'anthropic', ma, 'reserverad', 1, 'selftest');
        msg := coalesce(msg, 'låsets modell reserverades för utredningen');
      exception when others then
        if sqlerrm not like '%utredningen (261) är låst%' then msg := coalesce(msg, 'fel nej för låsets modell: ' || sqlerrm); end if;
      end;
      insert into agent_tasks (goal, workspace_id) values ('Självtest 261: ett vanligt uppdrag', wsz) returning id into t1;
      begin
        insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
        values (wsz, t1, 'skriva', u.leverantor, u.modell, 'reserverad', 1, 'selftest');
        msg := coalesce(msg, 'arbetsytans lås gällde inte för ett vanligt uppdrag');
      exception when others then
        if sqlerrm not like '%är låst till%' then msg := coalesce(msg, 'fel nej för ett vanligt uppdrag: ' || sqlerrm); end if;
      end;
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '2. regel 1: växeln nekar en annan modell och en reservation över taket, men inte en inom taket; arbetsytans lås nekar inte utredningens modell';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. Ett misslyckat försök körs en gång till; efter två försök inget tredje, och ärendet står kvar loggat.
    msg := null;
    begin
      perform set_config('zeus.uppdrag_fn', '1', true);
      update agent_tasks set status = 'failed', error = 'Självtest 261: modellen svarade inte', i_felko = true, felko_at = now() where id = u.task_id;
      perform set_config('zeus.uppdrag_fn', '', true);
      perform zeus_utredning_svep();
      select * into u2 from zeus_utredning where arende_id = a and forsok = 2;
      if (select status from zeus_utredning where id = u.id) <> 'misslyckad' or u2.id is null or u2.status <> 'pagar' then
        msg := 'inget andra försök efter ett misslyckat';
      else
        perform set_config('zeus.uppdrag_fn', '1', true);
        update agent_tasks set status = 'failed', error = 'Självtest 261: igen', i_felko = true, felko_at = now() where id = u2.task_id;
        perform set_config('zeus.uppdrag_fn', '', true);
        perform zeus_utredning_svep();
        perform zeus_utredning_svep();
        if (select count(*) from zeus_utredning where arende_id = a) <> 2 then
          msg := 'ett tredje försök lades';
        elsif (select status from zeus_arende where id = a) <> 'oppen' or (select ansvarig from zeus_arende where id = a) = 'agaren'
              or (select nasta_atgard from zeus_arende where id = a) not like 'Utredd 2 gånger utan resultat%' then
          msg := 'ärendet står inte kvar som loggat: ' || (select status || ', ' || ansvarig || ', ' || nasta_atgard from zeus_arende where id = a);
        end if;
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar') - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      perform set_config('zeus.uppdrag_fn', '', true);
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '3. regel 1: högst två försök per ärende; därefter loggat med utfallet, inte hos ägaren';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. Utfallen: nyckel ger "Behöver ägaren", ÄGAREN med en teknisk orsak gör det inte, KÖR_IGEN löser ärendet.
    msg := null;
    begin
      a2 := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest', 'signatur', 'selftest:261:nyckel',
              'rubrik', 'Självtest 261: nyckel', 'beskrivning', 'Självtest 261.'));
      a3 := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest', 'signatur', 'selftest:261:teknisk',
              'rubrik', 'Självtest 261: teknisk', 'beskrivning', 'Självtest 261.'));
      a4 := zeus_arende_oppna(jsonb_build_object('klass', 'arbete', 'kalla', 'selftest', 'signatur', 'selftest:261:kor',
              'rubrik', 'Självtest 261: kör igen', 'beskrivning', 'Självtest 261.'));
      perform zeus_utredning_svep();
      update agent_tasks set status = 'completed', result = E'Nyckeln saknas.\nÅTGÄRD: ÄGAREN\nORSAK: NYCKEL'
       where id = (select task_id from zeus_utredning where arende_id = a2);
      update agent_tasks set status = 'completed', result = E'Ett fel i Zeus.\nÅTGÄRD: ÄGAREN\nORSAK: TEKNISK'
       where id = (select task_id from zeus_utredning where arende_id = a3);
      update agent_tasks set status = 'completed', result = E'Tillfälligt.\nÅTGÄRD: KÖR_IGEN\nORSAK: TEKNISK'
       where id = (select task_id from zeus_utredning where arende_id = a4);
      perform zeus_utredning_svep();
      if (select ansvarig from zeus_arende where id = a2) <> 'agaren'
         or (select nasta_atgard from zeus_arende where id = a2) not like 'Behöver ägaren (261, nyckel)%' then
        msg := 'nyckeln gav inte "Behöver ägaren"';
      elsif (select ansvarig from zeus_arende where id = a3) = 'agaren' or (select status from zeus_arende where id = a3) <> 'oppen' then
        msg := 'en teknisk orsak gick till ägaren';
      elsif (select status from zeus_arende where id = a4) <> 'lost' then
        msg := 'KÖR_IGEN löste inte ärendet';
      elsif exists (select 1 from zeus_utredning where arende_id = a3 and status = 'pagar') then
        msg := 'en klar utredning startades om';
      end if;
      perform zeus_utredning_svep();
      if msg is null and (select count(*) from zeus_utredning where arende_id in (a2, a3, a4)) <> 3 then
        msg := 'en klar utredning startades om';
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar') - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '4. regel 1: "Behöver ägaren" bara vid nyckel, budget eller riktning; KÖR_IGEN löser ärendet';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 5. Samma röda jobb två gånger i kedjan: ingen tredje rättning, en utredning; KÖR_IGEN ger rättningen.
    msg := null;
    begin
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'underkand', utfall = ci, bygg_leverantor = 'anthropic' where id = o;
      insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, foregaende, titel, mal, klart_nar, sokvagar, budget_sek)
      select plan_id, project_id, del_nr, forsok + 1, id, titel, mal, klart_nar, sokvagar, budget_sek from zeus_byggorder where id = o
      returning id into o2;
      perform set_config('zeus.byggorder_fn', '1', true);  -- triggrarna vid insert återställer flaggan
      update zeus_byggorder set status = 'granskas', task_id = tk2, bygg_leverantor = 'anthropic' where id = o2;
      perform set_config('zeus.byggorder_fn', '', true);
      v := zeus_byggorder_granskad(o2, false, ci);
      a := (v ->> 'utredning_arende')::uuid;
      if v ->> 'status' is distinct from 'stoppad' or (select status from zeus_byggorder where id = o2) <> 'stoppad' then
        msg := 'ordern stoppades inte: ' || v::text;
      elsif exists (select 1 from zeus_byggorder b where b.foregaende = o2) then
        msg := 'en tredje rättning lades';
      elsif not exists (select 1 from zeus_arende x where x.id = a and x.kalla = 'samma_fel' and x.signatur like 'ci:%' and x.klass = 'incident')
            or not exists (select 1 from zeus_utredning x where x.arende_id = a and x.status = 'pagar')
            or not exists (select 1 from zeus_utredning_hall h where h.order_id = o2 and h.typ = 'granskning' and h.slappt_at is null) then
        msg := 'ärende, utredning eller väntan saknas';
      elsif exists (select 1 from zeus_arende x where x.kalla = 'system_ci' and x.project_id = p) then
        msg := 'två underkännanden hos en byggare gav system_ci';
      else
        update agent_tasks set status = 'completed', result = E'Rättat i kedjan.\nÅTGÄRD: KÖR_IGEN\nORSAK: TEKNISK'
         where id = (select task_id from zeus_utredning where arende_id = a and status = 'pagar');
        perform zeus_utredning_svep();
        if not exists (select 1 from zeus_byggorder b where b.foregaende = o2 and b.status = 'planerad' and b.mal like '%Utredning (261)%') then
          msg := 'KÖR_IGEN gav ingen rättning';
        elsif exists (select 1 from zeus_utredning_hall h where h.order_id = o2 and h.slappt_at is null) then
          msg := 'väntan släpptes inte';
        end if;
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar') - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      perform set_config('zeus.byggorder_fn', '', true);
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '5. regel 2: samma röda jobb två gånger ger en utredning, ingen tredje rättning; KÖR_IGEN ger rättningen';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 6. Samma fel två gånger i förbedömningen: en utredning, inte 251:s utredningsorder med en ny byggare.
    msg := null;
    begin
      update agent_tasks set status = 'running', started_at = now(), claimed_at = now() where id = tk;
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur, sammanfattning, skapad_at)
      values (p, o, tk, 'bygg', 1, 'anthropic', ma, 4, 5, 'underkand', 'ci_rod', 'CI är röd: test: failure', now() - interval '10 minutes'),
             (p, o, tk, 'bygg', 2, 'anthropic', ma, 6, 5, 'underkand', 'ci_rod', 'CI är röd: test: failure', now() - interval '9 minutes');
      n := (select count(*) from zeus_byggorder where plan_id = pl);
      v := zeus_byggorder_forbedomning_spara(tk, bed);
      a := (v ->> 'utredning_arende')::uuid;
      if coalesce((v ->> 'bygg')::boolean, true) or v ? 'utredningsorder' or a is null then
        msg := 'ingen utredning: ' || v::text;
      elsif (select count(*) from zeus_byggorder where plan_id = pl) <> n then
        msg := 'en utredningsorder (ny byggare) lades';
      elsif not exists (select 1 from zeus_utredning x where x.arende_id = a and x.status = 'pagar' and x.leverantor <> 'anthropic')
            or not exists (select 1 from zeus_utredning_hall h where h.order_id = o and h.typ = 'forbedomning') then
        msg := 'utredningen eller väntan saknas, eller samma leverantör';
      else
        v := zeus_byggorder_forbedomning_spara(tk, bed);
        if coalesce((v ->> 'bygg')::boolean, true) or v ->> 'orsak' not like '%väntar på utredningen%' then
          msg := 'en order som väntar på en utredning byggdes: ' || v::text;
        else
          -- STÄNG medan molnets körning fortfarande pågår (granskningen av #625): väntan står kvar och släpps av ett
          -- senare svep, när uppdraget hamnat i felkön (det körs igen) eller blivit klart (inget att starta om).
          for n in 1..2 loop
            begin
              update agent_tasks set status = 'completed', result = E'Inget att göra.\nÅTGÄRD: STÄNG\nORSAK: TEKNISK'
               where id = (select task_id from zeus_utredning where arende_id = a and status = 'pagar');
              perform zeus_utredning_svep();
              if (select status from zeus_arende where id = a) <> 'stangd'
                 or not exists (select 1 from zeus_utredning_hall h where h.order_id = o and h.slappt_at is null and h.slapp_begard_at is not null)
                 or (select status from agent_tasks where id = tk) <> 'running' then
                msg := coalesce(msg, 'STÄNG medan uppdraget körs: väntan släpptes för tidigt eller begärdes inte');
              else
                perform set_config('zeus.uppdrag_fn', '1', true);
                if n = 1 then
                  update agent_tasks set status = 'failed', i_felko = true, felko_at = now(),
                         error = 'Bygget stoppades: Förbedömningen stoppade bygget: väntar på utredningen.' where id = tk;
                else
                  update agent_tasks set status = 'completed', completed_at = now(), result = 'Klart.' where id = tk;
                end if;
                perform set_config('zeus.uppdrag_fn', '', true);
                perform zeus_utredning_svep();
                if exists (select 1 from zeus_utredning_hall h where h.order_id = o and h.slappt_at is null) then
                  msg := coalesce(msg, 'STÄNG: väntan släpptes inte efter att uppdraget ' || case when n = 1 then 'hamnat i felkön' else 'blivit klart' end);
                elsif (select h.slappt_hur from zeus_utredning_hall h where h.order_id = o order by h.id desc limit 1) is distinct from 'utredningen: stäng' then
                  msg := coalesce(msg, 'STÄNG: släppningen loggade fel orsak: '
                                  || coalesce((select h.slappt_hur from zeus_utredning_hall h where h.order_id = o order by h.id desc limit 1), '-'));
                elsif n = 1 and (select status from agent_tasks where id = tk) <> 'pending' then
                  msg := coalesce(msg, 'STÄNG: uppdraget i felkön startades inte om');
                end if;
              end if;
              raise exception 'zeus_selftest_261_inre6';
            exception when others then
              perform set_config('zeus.uppdrag_fn', '', true);
              if sqlerrm <> 'zeus_selftest_261_inre6' then msg := coalesce(msg, sqlerrm); end if;
            end;
          end loop;
          -- KÖR_IGEN medan molnets körning fortfarande pågår: väntan står kvar, och släpps när uppdraget hamnat i felkön.
          update agent_tasks set status = 'completed', result = E'Orsaken är rättad.\nÅTGÄRD: KÖR_IGEN\nORSAK: TEKNISK'
           where id = (select task_id from zeus_utredning where arende_id = a and status = 'pagar');
          perform zeus_utredning_svep();
          if not exists (select 1 from zeus_utredning_hall h where h.order_id = o and h.typ = 'forbedomning' and h.slappt_at is null)
             or (select status from agent_tasks where id = tk) <> 'running' then
            msg := 'väntan släpptes medan uppdraget fortfarande kördes';
          else
            perform set_config('zeus.uppdrag_fn', '1', true);
            update agent_tasks set status = 'failed', i_felko = true, felko_at = now(),
                   error = 'Bygget stoppades: Förbedömningen stoppade bygget: väntar på utredningen.' where id = tk;
            perform set_config('zeus.uppdrag_fn', '', true);
            perform zeus_utredning_svep();
            if exists (select 1 from zeus_utredning_hall h where h.order_id = o and h.typ = 'forbedomning' and h.slappt_at is null)
               or (select status from agent_tasks where id = tk) <> 'pending' then
              msg := 'väntan släpptes inte och uppdraget startades inte om när det hamnat i felkön';
            end if;
          end if;
        end if;
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar') - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '6. regel 2: samma fel två gånger i förbedömningen ger en utredning, ingen ny byggare och ingen fråga';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 7. Tre underkännanden med samma jobb hos två byggare: system_ci, väntan, betygen oförändrade; ångra återställer.
    msg := null;
    begin
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek)
      values (pl, p, 2, 0, 'Stil', 'En stilmall för sidan.', array['CI grön'], array['stil.css'], 5) returning id into x1;
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek)
      values (pl, p, 3, 0, 'Skript', 'Ett skript för sidan.', array['CI grön'], array['app.js'], 5) returning id into x2;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'underkand', utfall = ci, bygg_leverantor = 'anthropic' where id = x1;
      update zeus_byggorder set status = 'underkand', utfall = ci, bygg_leverantor = 'moonshot' where id = x2;
      update zeus_byggorder set status = 'granskas', bygg_leverantor = 'anthropic' where id = o;
      perform set_config('zeus.byggorder_fn', '', true);
      insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat, felsignatur)
      select p, 'bygg', 1, 'moonshot', 'selftest-261', 'godkand', null from generate_series(1, 3);
      insert into zeus_forsok (project_id, order_id, uppgiftstyp, niva, provider, model, resultat, felsignatur, sammanfattning)
      values (p, x1, 'bygg', 1, 'anthropic', ma, 'underkand', 'ci_rod', ci),
             (p, x2, 'bygg', 1, 'moonshot', 'selftest-261', 'underkand', 'ci_rod', ci);
      v := zeus_byggorder_granskad(o, false, ci);
      a := (v ->> 'utredning_arende')::uuid;
      -- Molnet loggar försöket efter granskningen; det märks vid insert.
      insert into zeus_forsok (project_id, order_id, uppgiftstyp, niva, provider, model, resultat, felsignatur, sammanfattning)
      values (p, o, 'bygg', 1, 'moonshot', 'selftest-261', 'underkand', 'ci_rod', ci),
             (p, o, 'bygg', 1, 'moonshot', 'selftest-261', 'underkand', 'ci_rod', ci);
      v_andel := zeus_modell_andel_godkanda('moonshot', 'selftest-261', 'bygg');
      v_sig := (select signatur from zeus_arende where id = a);
      if v ->> 'regel' is distinct from '261:system_ci'
         or not exists (select 1 from zeus_arende x where x.id = a and x.kalla = 'system_ci' and x.klass = 'incident' and x.signatur ~ '^system_ci:[0-9a-f]{12}$') then
        msg := 'ingen flagga system_ci: ' || v::text;
      elsif (select status from zeus_byggorder where id = o) <> 'stoppad' or exists (select 1 from zeus_byggorder b where b.foregaende = o) then
        msg := 'granskningen lade en rättning för ett systematiskt fel';
      elsif v_andel is distinct from 1 then
        msg := 'byggarens betyg ändrades: andel ' || coalesce(v_andel::text, 'null');
      elsif exists (select 1 from zeus_forsok f where f.order_id in (x1, x2, o) and f.felsignatur <> 'system_ci')
            or exists (select 1 from zeus_forsok f where f.order_id in (x1, x2) and f.felsignatur_fore is distinct from 'ci_rod') then
        msg := 'försöken fick inte signaturen system_ci';
      elsif not exists (select 1 from zeus_utredning x join agent_tasks t on t.id = x.task_id
                         where x.arende_id = a and x.status = 'pagar' and t.goal like '%byggkedja%') then
        msg := 'ingen utredning riktad mot byggkedjan';
      elsif zeus_forsok_underkant('underkand', 'system_ci') or not zeus_forsok_underkant('underkand', 'ci_rod') then
        msg := 'zeus_forsok_underkant räknar fel';
      elsif zeus_byggorder_trappsteg_aktuell(o, 1) <> 2 then
        msg := 'trappan räknar inte systemfelen (skyddet mot loopar): steg ' || zeus_byggorder_trappsteg_aktuell(o, 1);
      else
        sj := (select id from zeus_sjalvandring where vad = 'utredning' and nyckel = v_sig);
        perform set_config('request.jwt.claims', owner_claims, true);
        perform zeus_sjalvandring_angra(sj);
        perform set_config('request.jwt.claims', '', true);
        if exists (select 1 from zeus_forsok f where f.order_id in (x1, x2, o) and f.felsignatur = 'system_ci')
           or (select status from zeus_arende where id = a) <> 'stangd'
           or not exists (select 1 from zeus_byggorder b where b.foregaende = o) then
          msg := 'ångra återställde inte försöken, ärendet eller rättningen';
        else
          -- Efter ångra får ett nytt rött försök sin egen signatur.
          insert into zeus_forsok (project_id, order_id, uppgiftstyp, niva, provider, model, resultat, felsignatur, sammanfattning)
          values (p, o, 'bygg', 2, 'moonshot', 'selftest-261', 'underkand', 'ci_rod', ci) returning id into sj;
          if (select felsignatur from zeus_forsok where id = sj) <> 'ci_rod' then
            msg := 'ett nytt försök märktes system_ci efter ångra';
          end if;
        end if;
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar') - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      perform set_config('zeus.byggorder_fn', '', true);
      perform set_config('request.jwt.claims', '', true);
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '7. regel 3: tre underkännanden med samma jobb hos två byggare ger system_ci och väntan; betygen oförändrade; ångra';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 8. Två underkännanden ger ingen flagga, och inte heller tre hos en enda byggare (i två delar).
    msg := null;
    begin
      begin
        perform set_config('zeus.byggorder_fn', '1', true);
        insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek)
        values (pl, p, 2, 0, 'Stil', 'En stilmall för sidan.', array['CI grön'], array['stil.css'], 5) returning id into x1;
        perform set_config('zeus.byggorder_fn', '1', true);
        update zeus_byggorder set status = 'underkand', utfall = ci, bygg_leverantor = 'anthropic' where id = x1;
        update zeus_byggorder set status = 'granskas', bygg_leverantor = 'moonshot' where id = o;
        perform set_config('zeus.byggorder_fn', '', true);
        v := zeus_byggorder_granskad(o, false, ci);
        if exists (select 1 from zeus_arende x where x.kalla = 'system_ci' and x.project_id = p) then
          msg := 'två underkännanden gav system_ci';
        elsif v ->> 'rattning' is null then
          msg := 'granskningen lade inte rättningen som förut: ' || v::text;
        end if;
        raise exception 'zeus_selftest_261_inre8';
      exception when others then
        perform set_config('zeus.byggorder_fn', '', true);
        if sqlerrm <> 'zeus_selftest_261_inre8' then msg := coalesce(msg, sqlerrm); end if;
      end;
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek)
      values (pl, p, 2, 0, 'Stil', 'En stilmall för sidan.', array['CI grön'], array['stil.css'], 5) returning id into x1;
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek)
      values (pl, p, 3, 0, 'Skript', 'Ett skript för sidan.', array['CI grön'], array['app.js'], 5) returning id into x2;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'underkand', utfall = ci, bygg_leverantor = 'anthropic' where id in (x1, x2);
      update zeus_byggorder set status = 'granskas', bygg_leverantor = 'anthropic' where id = o;
      perform set_config('zeus.byggorder_fn', '', true);
      v := zeus_byggorder_granskad(o, false, ci);
      if exists (select 1 from zeus_arende x where x.kalla = 'system_ci' and x.project_id = p) then
        msg := coalesce(msg, 'tre underkännanden hos en enda byggare gav system_ci');
      elsif v ->> 'rattning' is null then
        msg := coalesce(msg, 'granskningen lade inte rättningen som förut: ' || v::text);
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar') - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      perform set_config('zeus.byggorder_fn', '', true);
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '8. regel 3: två underkännanden ger ingen flagga, tre hos en enda byggare inte heller; granskningen lägger rättningen som förut';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 9. Stoppvakten: felköfrågan blir ett ärende med en utredning; ett tillfälligt fel körs igen av Zeus, högst två gånger.
    msg := null;
    begin
      perform set_config('zeus.uppdrag_fn', '1', true);
      insert into agent_tasks (goal, workspace_id, status, error, i_felko, felko_at)
      values ('Självtest 261: ett uppdrag med fel i uppdraget', wsz, 'failed', 'Uppdraget saknar en fil som det behöver.', true, now())
      returning id into t1;
      insert into agent_tasks (goal, workspace_id, status, error, i_felko, felko_at)
      values ('Självtest 261: ett tillfälligt fel', wsz, 'failed', 'växeln HTTP 502 leverantor_fel: Kimi svarade inte', true, now())
      returning id into t2;
      perform set_config('zeus.uppdrag_fn', '', true);
      perform zeus_stoppvakt();
      a := (select s.arende_id from zeus_stoppvakt s where s.task_id = t1);
      if a is null or exists (select 1 from zeus_agarbeslut b join zeus_stoppvakt s on s.agarbeslut_id = b.id where s.task_id = t1) then
        msg := 'felköfrågan blev en fråga, inte ett ärende';
      elsif not exists (select 1 from zeus_arende x where x.id = a and x.klass = 'incident' and x.kalla = 'stoppvakt')
            or not exists (select 1 from zeus_utredning x where x.arende_id = a and x.status = 'pagar') then
        msg := 'ärendet eller utredningen saknas';
      elsif (select status from agent_tasks where id = t2) <> 'pending'
            or exists (select 1 from zeus_stoppvakt s where s.task_id = t2)
            or not exists (select 1 from zeus_sjalvandring s where s.vad = 'omforsok' and s.nyckel = 'uppdrag:' || t2) then
        msg := 'det tillfälliga felet kördes inte igen av Zeus, eller loggades inte';
      else
        update agent_tasks set status = 'completed', result = E'Filen finns nu.\nÅTGÄRD: KÖR_IGEN\nORSAK: TEKNISK'
         where id = (select task_id from zeus_utredning where arende_id = a and status = 'pagar');
        for n in 1..2 loop
          perform set_config('zeus.uppdrag_fn', '1', true);
          update agent_tasks set status = 'failed', i_felko = true, felko_at = now() + make_interval(secs => n) where id = t2;
          perform set_config('zeus.uppdrag_fn', '', true);
          perform zeus_stoppvakt();
        end loop;
        if (select status from agent_tasks where id = t1) <> 'pending' then
          msg := 'KÖR_IGEN körde inte uppdraget i felkön igen';
        elsif (select count(*) from agent_events e where e.task_id = t2 and e.event_type = 'tillfalligt_omforsok_261') <> 2
              or not exists (select 1 from zeus_stoppvakt s where s.task_id = t2 and s.arende_id is not null) then
          msg := 'det tillfälliga felet kördes igen mer än två gånger eller gick inte till ett ärende';
        end if;
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar') - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      perform set_config('zeus.uppdrag_fn', '', true);
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '9. punkt 4: stoppvaktens felköfråga blir ett ärende med en utredning; ett tillfälligt fel körs igen av Zeus högst två gånger';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 10. Billig stängning: grön CI, squash och tom C-lista stängs utan modellanrop; rött CI står kvar.
    msg := null;
    begin
      a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'merge_vakt', 'signatur', 'merge:pr:999261',
             'rubrik', 'Självtest 261: merge', 'beskrivning', 'Självtest 261.'));
      a2 := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'merge_vakt', 'signatur', 'merge:pr:999262',
             'rubrik', 'Självtest 261: merge röd', 'beskrivning', 'Självtest 261.'));
      a3 := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'merge_vakt', 'signatur', 'merge:pr:999263',
             'rubrik', 'Självtest 261: merge utan ACK', 'beskrivning', 'Självtest 261.'));
      insert into zeus_merge_rapport (sha, pr_nummer, merged_by, auto_godkand, auto_bevis, arende_id)
      values (repeat('a', 40), 999261, 'selftest', true, jsonb_build_object('sha', repeat('a', 40), 'ci', 'gron', 'squash', true, 'c_lista', '[]'::jsonb), a),
             (repeat('b', 40), 999262, 'selftest', true, jsonb_build_object('sha', repeat('b', 40), 'ci', 'rod', 'squash', true, 'c_lista', '[]'::jsonb), a2),
             -- 246:s bedömning underkände mergen (till exempel ingen ACK) fast CI, squash och C-listan ser rätt ut.
             (repeat('c', 40), 999263, 'selftest', false, jsonb_build_object('sha', repeat('c', 40), 'ci', 'gron', 'squash', true, 'c_lista', '[]'::jsonb), a3);
      perform zeus_utredning_svep();
      if (select status from zeus_arende where id = a) <> 'stangd' or (select utfall from zeus_arende where id = a) not like 'verifierad: grön CI, ej C-listad%'
         or exists (select 1 from zeus_utredning x where x.arende_id = a) then
        msg := 'mergeärendet stängdes inte utan modellanrop';
      elsif (select status from zeus_arende where id = a2) = 'stangd' then
        msg := 'ett mergeärende med rött CI stängdes';
      elsif (select status from zeus_arende where id = a3) = 'stangd' then
        msg := 'ett mergeärende som 246:s bedömning underkände stängdes som verifierat';
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar') - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '10. regel 1: ett godkänt mergeärende med grön CI, squash och tom C-lista stängs utan modellanrop; rött CI eller en underkänd bedömning står kvar';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 11. En sammanfattning om dagen; gårdagens stängs också när inget står öppet.
    msg := null;
    begin
      a2 := zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'arende_sammanfattning', 'signatur', 'sammanfattning:2000-01-01',
              'rubrik', 'Självtest 261: gårdagens sammanfattning', 'beskrivning', 'Självtest 261.'));
      perform zeus_utredning_svep();
      if (select status from zeus_arende where id = a2) <> 'stangd' then
        msg := 'gårdagens sammanfattning stängdes inte när inget stod öppet';
      elsif exists (select 1 from zeus_arende x where x.kalla = 'arende_sammanfattning' and x.status in ('oppen', 'pagar')) then
        msg := 'en sammanfattning lades fast inget stod öppet';
      end if;
      a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest', 'signatur', 'selftest:261:gammal',
             'rubrik', 'Självtest 261: gammalt ärende', 'beskrivning', 'Självtest 261.'));
      update zeus_arende set skapad_at = now() - interval '2 days' where id = a;
      perform zeus_utredning_svep();
      perform zeus_utredning_svep();
      if (select count(*) from zeus_arende x where x.kalla = 'arende_sammanfattning'
            and x.signatur = 'sammanfattning:' || to_char(now() at time zone 'Europe/Stockholm', 'YYYY-MM-DD')) <> 1
         or not exists (select 1 from zeus_arende x where x.kalla = 'arende_sammanfattning' and x.klass = 'info' and x.status = 'oppen'
                          and x.beskrivning like '%gammalt ärende%') then
        msg := coalesce(msg, 'ingen eller mer än en sammanfattning');
      elsif exists (select 1 from zeus_utredning x join zeus_arende y on y.id = x.arende_id where y.kalla = 'arende_sammanfattning') then
        msg := coalesce(msg, 'sammanfattningen utreddes');
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar') - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '11. regel 1: öppna ärenden samlas i en sammanfattning om dagen, ett informationsärende';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 12. Loggning och ångra en utredning.
    msg := null;
    begin
      a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest', 'signatur', 'selftest:261:angra',
             'rubrik', 'Självtest 261: ångra', 'beskrivning', 'Självtest 261.'));
      perform zeus_utredning_svep();
      select * into u from zeus_utredning where arende_id = a;
      sj := (select id from zeus_sjalvandring where vad = 'utredning' and nyckel = 'utredning:' || u.id);
      if sj is null or (select bevis ->> 'klass' from zeus_sjalvandring where id = sj) <> 'A' then
        msg := 'utredningen loggades inte i zeus_sjalvandring';
      else
        begin
          perform zeus_sjalvandring_angra(sj);
          msg := 'ångra gick utan ägaren';
        exception when others then null;
        end;
        perform set_config('request.jwt.claims', owner_claims, true);
        perform zeus_sjalvandring_angra(sj);
        perform set_config('request.jwt.claims', '', true);
        if (select status from zeus_utredning where id = u.id) <> 'avbruten' or (select status from agent_tasks where id = u.task_id) <> 'cancelled'
           or (select angrad_at from zeus_sjalvandring where id = sj) is null then
          msg := coalesce(msg, 'ångra avbröt inte utredningen');
        else
          perform zeus_utredning_svep();
          if exists (select 1 from zeus_utredning x where x.arende_id = a and x.status = 'pagar') then
            msg := coalesce(msg, 'en ångrad utredning startades om');
          end if;
        end if;
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar') - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      perform set_config('request.jwt.claims', '', true);
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '12. punkt 5: besluten loggas i zeus_sjalvandring och ägaren kan ångra en utredning';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 13. Ingen teknisk fråga i beslutskön under provet.
    test := '13. ingen teknisk fråga i zeus_agarbeslut';
    n := (select count(*) from zeus_agarbeslut where status = 'vantar');
    ok := n = n0 and v_nya = 0;
    detalj := case when ok then 'ok' else (v_nya + n - n0) || ' nya frågor i proven' end;
    return next;

    -- 14. Gränserna: KÖR_IGEN lägger ingen rättning över bygge.max_rattningar (riktningsfrågan i stället), och samma
    --     systemfel igen inom fönstret efter ett löst ärende ger ingen ny utredning, bara en riktningsfråga.
    msg := null;
    begin
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek)
      values (pl, p, 2, 0, 'Stil', 'En stilmall för sidan.', array['CI grön'], array['stil.css'], 5) returning id into x1;
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek)
      values (pl, p, 3, 0, 'Skript', 'Ett skript för sidan.', array['CI grön'], array['app.js'], 5) returning id into x2;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'underkand', utfall = ci, bygg_leverantor = 'anthropic' where id = x1;
      update zeus_byggorder set status = 'underkand', utfall = ci, bygg_leverantor = 'moonshot' where id = x2;
      update zeus_byggorder set status = 'granskas', bygg_leverantor = 'anthropic',
             forsok = coalesce((zeus_installning('bygge.max_rattningar') #>> '{}')::int, 2) where id = o;
      perform set_config('zeus.byggorder_fn', '', true);
      v := zeus_byggorder_granskad(o, false, ci);
      a := (v ->> 'utredning_arende')::uuid;
      if v ->> 'regel' is distinct from '261:system_ci' then
        msg := 'ingen flagga system_ci: ' || v::text;
      else
        update agent_tasks set status = 'completed', result = E'Kedjan är rättad.\nÅTGÄRD: KÖR_IGEN\nORSAK: TEKNISK'
         where id = (select task_id from zeus_utredning where arende_id = a and status = 'pagar');
        perform zeus_utredning_svep();
        if exists (select 1 from zeus_byggorder b where b.foregaende = o) then
          msg := 'en rättning över bygge.max_rattningar lades';
        elsif (select status from zeus_byggorder where id = o) <> 'stoppad'
              or (select count(*) from zeus_agarbeslut b where b.status = 'vantar' and b.kategori = 'riktning'
                    and b.forklaring like '%' || a || '%') <> 1 then
          msg := 'ordern stannade inte med en riktningsfråga';
        else
          perform set_config('zeus.byggorder_fn', '1', true);
          insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, foregaende, titel, mal, klart_nar, sokvagar, budget_sek)
          values (pl, p, 2, 1, x1, 'Stil', 'En stilmall för sidan.', array['CI grön'], array['stil.css'], 5) returning id into o2;
          perform set_config('zeus.byggorder_fn', '1', true);
          update zeus_byggorder set status = 'granskas', bygg_leverantor = 'moonshot' where id = o2;
          perform set_config('zeus.byggorder_fn', '', true);
          v := zeus_byggorder_granskad(o2, false, ci);
          perform zeus_utredning_svep();
          if v ->> 'regel' is distinct from '261:riktning' or (select status from zeus_byggorder where id = o2) <> 'stoppad' then
            msg := 'samma systemfel efter det lösta ärendet stoppades inte: ' || v::text;
          elsif (select count(*) from zeus_arende x where x.kalla = 'system_ci' and x.project_id = p) <> 1
                or (select count(*) from zeus_utredning x where x.arende_id = a) <> 1
                or exists (select 1 from zeus_byggorder b where b.foregaende = o2) then
            msg := 'ett löst ärende inom fönstret gav en ny utredning, ett nytt ärende eller en rättning';
          elsif (select count(*) from zeus_agarbeslut b where b.status = 'vantar' and b.kategori = 'riktning'
                   and b.forklaring like '%' || a || '%') <> 1 then
            msg := 'mer än en riktningsfråga för ärendet';
          end if;
        end if;
      end if;
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      perform set_config('zeus.byggorder_fn', '', true);
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '14. gränserna: ingen rättning över bygge.max_rattningar, och ett löst systemfel inom fönstret ger ingen ny utredning, bara en riktningsfråga';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 15. Ägarens frågor: ett stopp vid det gemensamma månadstaket går till ägaren, och en utredning som taket stoppar
    --     får "Behöver ägaren" direkt.
    msg := null;
    begin
      perform set_config('zeus.uppdrag_fn', '1', true);
      insert into agent_tasks (goal, workspace_id, status, error, i_felko, felko_at)
      values ('Självtest 261: totaltaket', wsz, 'failed',
              'växeln HTTP 409 budget_spärr: gemensamt månadstak 10000 kr: förbrukat och reserverat 10001 kr, ny kostnad upp till 1 kr',
              true, now())
      returning id into t1;
      perform set_config('zeus.uppdrag_fn', '', true);
      perform zeus_stoppvakt();
      if not exists (select 1 from zeus_stoppvakt s join zeus_agarbeslut b on b.id = s.agarbeslut_id
                      where s.task_id = t1 and b.status = 'vantar' and b.beslutsklass = 'affar')
         or exists (select 1 from zeus_stoppvakt s where s.task_id = t1 and s.arende_id is not null)
         or (select status from agent_tasks where id = t1) <> 'failed' then
        msg := 'stoppet vid totaltaket gick inte till ägaren';
      else
        a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest', 'signatur', 'selftest:261:tak',
               'rubrik', 'Självtest 261: taket', 'beskrivning', 'Självtest 261.'));
        perform zeus_utredning_svep();
        perform set_config('zeus.uppdrag_fn', '1', true);
        update agent_tasks set status = 'failed', i_felko = true, felko_at = now(),
               error = 'växeln HTTP 409 budget_spärr: gemensamt månadstak 10000 kr: förbrukat och reserverat 10001 kr'
         where id = (select task_id from zeus_utredning where arende_id = a and status = 'pagar');
        perform set_config('zeus.uppdrag_fn', '', true);
        perform zeus_utredning_svep();
        if (select ansvarig from zeus_arende where id = a) <> 'agaren'
           or (select nasta_atgard from zeus_arende where id = a) not like 'Behöver ägaren (261, budget)%'
           or (select count(*) from zeus_utredning where arende_id = a) <> 1 then
          msg := 'en utredning som totaltaket stoppade gick inte till ägaren direkt';
        end if;
      end if;
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      perform set_config('zeus.uppdrag_fn', '', true);
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '15. ägarens frågor: totaltaket, en nyckel eller riktningen går till ägaren, och en utredning som taket stoppar får "Behöver ägaren"';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
    raise exception 'zeus_selftest_261_rollback';
  exception when others then
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.uppdrag_fn', '', true);
    perform set_config('zeus.secret_fn', '', true);
    perform set_config('request.jwt.claims', '', true);
    if sqlerrm <> 'zeus_selftest_261_rollback' then
      test := 'uppställning'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
  test := '16. rättigheter: svepet, starten och avslutet bara för service_role, ångra bara för ägaren, tabellerna läses av ägaren';
  ok := has_function_privilege('service_role', 'zeus_utredning_svep()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_utredning_svep()', 'execute')
    and not has_function_privilege('anon', 'zeus_utredning_svep()', 'execute')
    and has_function_privilege('service_role', 'zeus_utredning_starta(uuid,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_utredning_starta(uuid,text)', 'execute')
    and has_function_privilege('service_role', 'zeus_utredning_klar(uuid,text,text,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_utredning_klar(uuid,text,text,text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_utredning_avsluta(uuid,text,text,text,text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_utredning_angra(zeus_sjalvandring)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_utredning_angra(zeus_sjalvandring)', 'execute')
    and has_function_privilege('authenticated', 'zeus_sjalvandring_angra(bigint)', 'execute')
    and not has_function_privilege('service_role', 'zeus_sjalvandring_angra(bigint)', 'execute')
    and not has_function_privilege('service_role', 'zeus_stoppvakt()', 'execute')
    and has_function_privilege('service_role', 'zeus_byggorder_granskad(uuid,boolean,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_granskad(uuid,boolean,text)', 'execute')
    and has_function_privilege('service_role', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_vaxel_zz_utredning_guard()', 'execute')
    and (select bool_and(relrowsecurity) from pg_class where oid in ('zeus_utredning'::regclass, 'zeus_utredning_hall'::regclass))
    and has_table_privilege('authenticated', 'zeus_utredning', 'select')
    and not has_table_privilege('authenticated', 'zeus_utredning', 'insert')
    and not has_table_privilege('service_role', 'zeus_utredning', 'insert')
    and not has_table_privilege('anon', 'zeus_utredning_hall', 'select')
    and not exists (select 1 from pg_policies where tablename in ('zeus_utredning', 'zeus_utredning_hall') and cmd <> 'SELECT');
  detalj := case when ok then 'ok' else 'en rättighet är fel' end; return next;
end $$;
revoke all on function zeus_selftest_incidenter_261() from public, anon, authenticated;
grant execute on function zeus_selftest_incidenter_261() to service_role;
