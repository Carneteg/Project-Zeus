-- 426: en plan som bara läggs om av tekniska skäl godkänns av Zeus själv, och tekniska utredningar går till
-- projektledaren i stället för till ägaren.
-- Ägarens beslut 2026-12-07 (formulär, ordagrant):
--   Fråga 1: "Ska en plan som bara läggs om av tekniska skäl godkännas av Zeus själv?" Svar: "Ja, inom budget och mål
--   (Recommended)": Zeus godkänner själv en ny planversion om den bara byter tekniskt angreppssätt, med samma mål, samma
--   acceptanskrav och samma budget och mandat. Allt annat kommer till ägaren: ändrat mål, ändrad omfattning eller högre
--   kostnad. Varje sådant godkännande loggas och syns för ägaren.
--   Fråga 2: "Tekniska utredningar till Zeus (Recommended)": ett utredningskort om ett tekniskt stopp går till
--   projektledaren i stället för till ägaren (stängningen av befintliga kort för ordrar som 424 stoppat äger 424).
-- Alltid ägarens (oförändrat): pengar, nycklar och konton, nödstopp, budgettak, radering, ändring av ägarbeslut och
-- styrfiler.
--
-- Läget i dag (källorna i den driftlika kedjan, md5 lika med driftens 2026-12-07, lästa med SELECT):
--   * 367 (367_stoppad_omplanering.sql:407–621, zeus_stopp_omplanera_367) lägger ett planeringsuppdrag för en stoppad
--     order och händelsen stopp367_omplanering (task_id = uppdraget, data plan, ordrar). Svaret blir en plan och ett kort
--     i 189:s zeus_byggplan_ur_uppdrag ("Godkänn byggplanen för ... (version N)", kategori riktning, beslutsklass affar
--     enligt 253:s regel 43). 367:s läge säger "Godkänn plan vN" med vem tobias (367:802–805).
--   * Ägarens ja: kortets status ja → 189:s trigger zeus_byggplan_fran_beslutsko → zeus_byggplan_godkann_intern
--     (budgetlåset, byggbudgeten, 370:s väntan på pågående delar, 400:s budgetvakt P0400, den gamla planen ersatt,
--     första ordern). 408 (zeus_agarkort_plan_408, zeus_agarkort_svara_408) svarar redan ja på samma sätt för en
--     FÖRSTA plan inom idébudgeten, men aldrig för en plan som ersätter en godkänd ("ändrad omfattning").
--   * Utredningskortet: 269:s zeus_utredning_agarfraga_269 lägger "Utredning behöver ditt beslut" (bunt
--     utredning269:<ärende>) när utredningen misslyckats två gånger, också för stoppvaktens tekniska ärenden (253:s regel
--     60: "Ett uppdrag i felkön är ett tekniskt stopp"). I drift väntar tre sådana kort (393ae86c Vatten, e568537c
--     Elpriskollen QA, 3f57a346 utan projekt).
--
-- 426 gör, och inget annat:
--   1. zeus_teknisk_plan_jamfor_426(kort): den deterministiska jämförelsen (bara SQL, ingen modell). Null-hinder betyder
--      att Zeus får godkänna. Alla villkor ska gälla:
--      a. Kortet: väntar, utan svar, frågat av zeus, kategori riktning, kostnaden på kortet = planens summa.
--      b. Inget nödstopp; projektet aktivt och inte pausat.
--      c. Ursprung: planen är ett förslag från ett planeringsuppdrag med händelsen stopp367_omplanering (367:s
--         omplanering, också när 425:s projektledare lägger om via 367), uppdragets mål saknar "ÄGARENS RIKTNING" (210).
--      d. Den ersatta planen: händelsens plan, projektets godkända plan i dag.
--      e. Tekniskt stopp: varje order i händelsen hör till den planen, är stoppad, och stoppet är inte pengar, tak eller
--         skydd (zeus_felsignatur av utfallet och av uppdragets fel är inte kostnadstak, tidstak, stegtak, budget,
--         skyddsregel eller förbedömning; "Planen ersattes" räknas inte). En order som 424 stoppade är teknisk.
--      f. Ägarens riktning oförändrad sedan den gamla planen godkändes: ingen avslagen plan och inget nej på en plan, ingen
--         överstyrning (zeus_overstyrningar), inget kravtillägg (zeus_projekt_tillagg) och inget nytt mandat
--         (zeus_projektmandat.godkand_at) efter den gamla planens beslutad_at.
--      g. Samma mål: en gällande målprofil med analys, ingen baslinje som väntar på svar eller justeras, målprofilen
--         äldre än den gamla planens godkännande, och båda planernas motivering börjar med [BASELINE <samma analys>].
--      h. Samma acceptanskrav: varje ny del har ett gap_steg (heltal), och mängden nya gap_steg är LIKA MED mängden
--         gap_steg för den gamla planens delar som inte är godkända (ett borttaget gapsteg är ändrad omfattning). Varje
--         klart_nar i de ej godkända gamla delarna ska stå kvar ordagrant (gemener, trimmat) bland klart_nar i en ny del
--         med samma gap_steg; nya krav får läggas till. Ett tappat eller omformulerat krav går till ägaren. Saknar den
--         gamla planen gap_steg går kortet till ägaren.
--      i. Budget: planens summa <= summan av uppskattad_sek för den gamla planens ej godkända delar (det som återstod;
--         de godkända delarna är byggda och ingår inte i den nya planen), inget undantag från 400:s budgetvakt, och
--         summan ryms i 400:s budget minus åtagandena och i zeus_byggplan_kvar (408:s regel).
--      j. Mandat och externa effekter: inga nya värdnamn (domäner) och inga nya kanalord (publicering, e-post, sms,
--         betalning, annonser, spårning, cookies, inloggning, nycklar, domän, personuppgifter, formulär, webhook, cron,
--         .github m.fl.) jämfört med den gamla planens delar; ingen klass utöver den gamla planens (koda-liten är alltid
--         tillåten); och varje ny sökväg finns i den gamla planen eller är en sökväg under tests/ (utan * och ?) som
--         byggaren pekar ut i den stoppade orderns utfall eller fel med mönstret "<sökväg> ... inte (är) en tillåten
--         sökväg" (424:s fall: "tests/skeleton.test.js, som inte är en tillåten sökväg"). Att provfilen ändras skyddas
--         av h: kraven i klart_nar står kvar ordagrant.
--      k. Kedjetak: högst två godkännanden av 426 i rad i projektet utan ett annat ja på en plan emellan.
--   2. Triggern zeus_agarbeslut_agarkort_plan_z426 (AFTER UPDATE OF byggplan_id, när 189:s producent kopplar kortet till
--      planen; efter 408:s trigger i namnordning) svarar ja med svar_av "zeus_teknisk_omplanering_426: ..." genom samma
--      väg som 408 (zeus_teknisk_plan_svara_426, mönstret från zeus_agarkort_svara_408). Verkställningen är ägarens:
--      zeus_byggplan_fran_beslutsko → zeus_byggplan_godkann_intern, alla grindar oförändrade. Godkänns planen inte
--      (370, 400:s budgetfråga, ett fel) rullas svaret tillbaka och kortet väntar på ägaren som förut. Resultatet får
--      prefixet "Godkänd av Zeus (426) ...", och händelsen plan_teknisk_omplanering_426 (godkand, till_agaren med
--      hindret, fel) loggas. Kortet ligger kvar i ägarens beslutshistorik som verkställt med Zeus som svarare: en
--      informationsrad, ingen fråga.
--      Efter kedjeprovet 2026-12-07: när godkännandet är verkställt får den nya planens första order med samma gap_steg
--      som en stoppad order i 367:s omplanering den stoppade ordern som föregångare (foregaende, bara när den är null,
--      med zeus.byggorder_fn), och händelsen bär paren. forsok är oförändrat 0, så ordern räknas inte som en rättning
--      (189:s bygge.max_rattningar räknas med forsok). Läsare av foregaende, genomgångna: zeus_byggorder_agarval (ägarens
--      modellval följer med delen, avsett), zeus_nasta_atgard_kedja med trappan (zeus_byggorder_trappsteg_aktuell: två
--      underkända försök på en nivå i kedjan höjer nivån, som för en rättning), _niva, _leverantorer, _bevis och
--      zeus_utredning_inblandade (det stoppade försöket räknas som misslyckat i en senare utredning), 251:s
--      förbedömning och zeus_byggorder_vantar (bara för en utredningsorder, zeus_sjalvandring 'utredning:<order>'),
--      zeus_miljo_omforsok_svep och _backfill_249 (den stoppade ordern får inget miljöomförsök när en efterföljare finns;
--      planen är ändå ersatt), zeus_utredning_granskning (en planerad efterföljare till en order i ett system_ci-ärende
--      hålls, som en rättning), zeus_projekt_tidslinje (visar foregaende med forsok 0, ingen rättning) och 363:s
--      planeringsmål (plannivå, inte orderns). Inget behandlar ordern som en rättningsorder.
--   3. zeus_teknisk_plan_svep_426(): samma prövning för väntande plankort; körs en gång vid installationen.
--   3b. Rättning efter granskningen av PR #1406 (kommentar 7488362136), före installation:
--      * 370:s väntan: när zeus_byggplan_godkann_intern kastar P0370 (en annan order i projektet byggs eller granskas,
--        eller har en moln-körning begard/startad) rullas svaret tillbaka som förut (inget sparat ja utan ny jämförelse),
--        men utfallet loggas som vantar_syskon i stället för fel. zeus_teknisk_plan_omprova_426() (pg_cron
--        zeus-teknisk-plan-omprov-426, minut 5, 15, ... 55 utom 01–03 UTC) prövar väntande kort vars senaste 426-händelse
--        är vantar_syskon (7 dygn) igen med hela jämförelsen (kvarvarande krav, omfattning och budget räknas om;
--        kedjetaket gäller), bara när projektet inte längre har någon sådan pågående del. Ingen rutinfråga till ägaren.
--      * Föregångaren: ett par loggas bara när raden faktiskt uppdaterades (returning). Stoppade ordrar i omplaneringen
--        som inte fick någon efterföljare står i händelsens foregaende_saknas (order och gap_steg).
--   4. 269 (exakt textersättning, en rad före kortet): zeus_utredning_till_projektledare_426(ärende, kategori, orsak).
--      Ett rent tekniskt utredningsärende (öppet, inte ägarens, från stoppvakten eller QA, kategori riktning, inget
--      saldofel insufficient_balance i utredningen) blir aldrig ett ägarkort. Nyckel, budget_over_mandat, saldot
--      (pengar) och ärenden som redan är ägarens får kortet som förut. Det tekniska ärendet går till projektledaren när
--      projektet är anslutet till 390 (rad i zeus_projektledare_arbete_390, inga fel i rad), inget nödstopp och
--      projektledarens dygnstak (377:s zeus_projektledare_kvar) rymmer ett uppdrag. Överlämningen är 390:s befintliga väg: arbetsläget
--      sätts till redo med vackt_av hinder och nasta_at nu (bara från redo, vantar_tid, vantar_order och vantar_arende
--      utom 390:s eget tekniska ärende), så att 390:s svep tar steget och 377:s zeus_projektledare_vack lägger
--      uppdraget med alla sina spärrar. Ärendet står kvar öppet med nästa åtgärd "Projektledaren (426) ...", och
--      projektledaren ser det i sitt underlag. Gick överlämningen inte (fel läge, dygnstak) försöker 269:s svep igen
--      efter en timme. Teknisk reserv (ärendet utan projekt, projektet utan ansluten projektledare, ett dygn utan
--      överlämning, eller 48 timmar efter överlämningen med ärendet öppet): ärendet blir ett tekniskt ärende hos Claude
--      (ansvarig claude, som 339:s och 367:s tekniska ärenden) med nästa åtgärd och skäl, aldrig ett ägarkort för att
--      tiden gick. Går reserven inte att skriva får ägaren kortet, så att inget stopp blir tyst.
--
-- Inte i 426: 424:s kort och ärenden (424 stänger dem), zeus_stoppvakt, 367:s dygnsspärr, 425:s funktioner, 253:s
-- routning (planens kort klassas som förut; ja:t sparas med Zeus som svarare), andra omplaneringsvägar (210:s riktning,
-- 384, 409) som går till ägaren som förut, och befintliga utredningskort (de står kvar).
-- Ersätter (md5(pg_get_functiondef), lika i drift och i den driftlika kedjan 2026-12-07):
--   zeus_utredning_agarfraga_269(uuid)  daa3b4aedbd3123049871d96806a4f6a -> 15d1a358e62a9de8c1912ad8948185ab
--   zeus_selftest_kontrollprov_335()     94fbcb27f64f5820f97debd544c5d468 -> f5d8f587315c0935eaf0490ab53adf38
--     (335:s självtest prövar 269:s md5(prosrc) 51e8a2693029681173a395b99f5c5754 och godtar nu också 426:s
--     eb87e62fb72de477895b4d920800aa21; inget annat ändras)
-- Ägare, ACL, security och search_path för de ersatta prövas i kontrollen överst och är oförändrade.
-- Kräver oförändrade (md5): zeus_byggplan_fran_beslutsko, zeus_byggplan_godkann_intern,
-- zeus_agarbeslut_svar_spara, zeus_agarbeslut_frys_317, zeus_agarkort_plan_408, zeus_projektledare_vack.
-- Nya: zeus_teknisk_plan_vardar_426(text), zeus_teknisk_plan_kanaler_426(text), zeus_teknisk_plan_i_sjalvtest_426(text),
-- zeus_teknisk_plan_jamfor_426(uuid), zeus_teknisk_plan_svara_426(uuid,text), zeus_teknisk_plan_prova_426(uuid,text), zeus_teknisk_plan_kort_426() (trigger),
-- zeus_teknisk_plan_svep_426(), zeus_teknisk_plan_omprova_426(), zeus_utredning_till_projektledare_426(uuid,text,text) och
-- zeus_selftest_teknisk_plan_426(). Ingen API-roll får köra någon av dem; inga nya tabeller, kolumner, inställningar
-- eller rättigheter; ett cron-jobb (zeus-teknisk-plan-omprov-426, omprövningen). Inget tak, ingen budget, inget mandat och inget nödstopp ändras; ingen modell anropas av
-- 426 själv. Det som kan kosta är byggena i en plan som Zeus godkänner (inom den gamla planens summa och 400:s budget)
-- och projektledarens uppdrag (377:s dygnstak, 25 kr per projekt och dygn).
-- Driftordning: efter 424 och 425 (426 beror inte på 425:s funktioner; utan 425 tar 390 steget som förut).
-- Självtest: select * from zeus_selftest_teknisk_plan_426(); väntat 7/7.
-- Återställning: supabase/rollback/426_teknisk_omplanering_auto.sql. Prov: tests/db/teknisk_omplanering_426.sh och .sql
-- (slutprov 426 i tests/db/selftest.sh) och tests/test_migration_426.py.

-- ================================================================ kontroll överst, innan något ändras
do $kontroll426$
declare
  r record;
  v text;
begin
  if to_regprocedure('public.zeus_selftest_teknisk_plan_426()') is not null then
    raise exception '426: redan installerad; ingenting ändrat.';
  end if;
  foreach v in array array['public.zeus_felsignatur(text)', 'public.zeus_projekt_pausar(uuid)',
      'public.zeus_budget_undantag_400(uuid)', 'public.zeus_projekt_budget_400(uuid)', 'public.zeus_projekt_atagande_400(uuid)',
      'public.zeus_byggplan_kvar(uuid)', 'public.zeus_installning(text)', 'public.zeus_projektledare_kvar(uuid)',
      'public.zeus_arende_uppdatera(uuid,text,text,text,text)',
      'public.zeus_utredning_logga(text,uuid,text,text,text,text,jsonb)'] loop
    if to_regprocedure(v) is null then
      raise exception '426 kräver %. Ingenting ändrat.', v;
    end if;
  end loop;
  foreach v in array array['public.zeus_projektledare_arbete_390', 'public.zeus_overstyrningar',
      'public.zeus_projekt_tillagg', 'public.zeus_projektmandat', 'public.zeus_malprofil', 'public.zeus_projektanalys'] loop
    if to_regclass(v) is null then
      raise exception '426 kräver %. Ingenting ändrat.', v;
    end if;
  end loop;
  -- Godkännandevägen och svarets lås ska vara exakt de kända: 426 använder dem utan att ändra dem. Producenten
  -- (zeus_byggplan_ur_uppdrag) får ändras av senare migrationer (327:s regel); bara dess trigger krävs.
  for r in select * from (values
      ('public.zeus_byggplan_fran_beslutsko()', '0d7d48fa129d2c6b98997deb57281a19'),
      ('public.zeus_byggplan_godkann_intern(uuid,text)', '98257c8f4980176dd3fdcfe942d92708'),
      ('public.zeus_agarbeslut_svar_spara()', '110bf9b54f729ece3683586bf96232b2'),
      ('public.zeus_agarbeslut_frys_317()', '34d91e1e5412342e3112371e8ea39d3a'),
      ('public.zeus_agarkort_plan_408()', '61f2857e9cb659cbac0337f261cafdef'),
      ('public.zeus_projektledare_vack(uuid,text,jsonb)', '8f0bc0b5a41bc9415b39889b1c76e01d'),
      ('public.zeus_utredning_agarfraga_269(uuid)', 'daa3b4aedbd3123049871d96806a4f6a'),
      ('public.zeus_selftest_kontrollprov_335()', '94fbcb27f64f5820f97debd544c5d468')) x(fn, fore) loop
    v := md5(pg_get_functiondef(to_regprocedure(r.fn)));
    if v is distinct from r.fore then
      raise exception '426: okänd källa för % (md5 %). Ingenting ändrat.', r.fn, coalesce(v, 'saknas');
    end if;
  end loop;
  if (select coalesce(p.proacl::text, '') || '|' || pg_get_userbyid(p.proowner) || '|' || p.prosecdef::text || '|'
             || coalesce(array_to_string(p.proconfig, ','), '')
        from pg_proc p where p.oid = 'public.zeus_utredning_agarfraga_269(uuid)'::regprocedure)
     is distinct from '{postgres=X/postgres}|postgres|true|search_path=public' then
    raise exception '426: oväntad ägare, ACL, security eller search_path för zeus_utredning_agarfraga_269. Ingenting ändrat.';
  end if;
  if (select coalesce(p.proacl::text, '') || '|' || pg_get_userbyid(p.proowner) || '|' || p.prosecdef::text || '|'
             || coalesce(array_to_string(p.proconfig, ','), '')
        from pg_proc p where p.oid = 'public.zeus_selftest_kontrollprov_335()'::regprocedure)
     is distinct from '{postgres=X/postgres}|postgres|true|search_path=public' then
    raise exception '426: oväntad ägare, ACL, security eller search_path för zeus_selftest_kontrollprov_335. Ingenting ändrat.';
  end if;
  if not exists (select 1 from pg_trigger t where t.tgrelid = 'public.zeus_agarbeslut'::regclass
                   and t.tgname = 'zeus_byggplan_fran_beslutsko' and t.tgenabled = 'O')
     or not exists (select 1 from pg_trigger t where t.tgrelid = 'public.agent_tasks'::regclass
                      and t.tgname = 'zeus_byggplan_ur_uppdrag' and t.tgenabled = 'O') then
    raise exception '426 kräver triggrarna zeus_byggplan_fran_beslutsko och zeus_byggplan_ur_uppdrag (189). Ingenting ändrat.';
  end if;
  foreach v in array array['public.zeus_teknisk_plan_vardar_426(text)', 'public.zeus_teknisk_plan_kanaler_426(text)',
      'public.zeus_teknisk_plan_i_sjalvtest_426(text)', 'public.zeus_teknisk_plan_jamfor_426(uuid)',
      'public.zeus_teknisk_plan_svara_426(uuid,text)', 'public.zeus_teknisk_plan_prova_426(uuid,text)', 'public.zeus_teknisk_plan_kort_426()',
      'public.zeus_teknisk_plan_svep_426()', 'public.zeus_teknisk_plan_omprova_426()',
      'public.zeus_utredning_till_projektledare_426(uuid,text,text)'] loop
    if to_regprocedure(v) is not null then
      raise exception '426: % finns redan. Ingenting ändrat.', v;
    end if;
  end loop;
  if exists (select 1 from pg_trigger t where t.tgrelid = 'public.zeus_agarbeslut'::regclass
               and t.tgname = 'zeus_agarbeslut_agarkort_plan_z426') then
    raise exception '426: triggern finns redan. Ingenting ändrat.';
  end if;
  if to_regclass('cron.job') is not null then
    if exists (select 1 from cron.job where jobname = 'zeus-teknisk-plan-omprov-426') then
      raise exception '426: cron-jobbet zeus-teknisk-plan-omprov-426 finns redan. Ingenting ändrat.';
    end if;
  end if;
end $kontroll426$;

-- ================================================================ 1. jämförelsens byggstenar (rena funktioner)
-- Värdnamn i en text (gemener): ett eller flera led och en toppdomän ur listan, som ett helt ord. Filnamn som index.html,
-- app.js, krav.md och data.json träffas inte (html, js, md och json står inte i listan).
create function public.zeus_teknisk_plan_vardar_426(p text)
returns text[] language sql immutable set search_path = public, pg_temp as $$
  select coalesce(array_agg(distinct m[1] order by m[1]), '{}'::text[])
    from regexp_matches(lower(coalesce(p, '')),
      '((?:[a-z0-9][a-z0-9-]*\.)+(?:se|com|net|org|io|nu|eu|app|dev|ai|co|info|biz|xyz|cloud|tech|site|online|me|tv|fi|no|dk|de|uk|us|gov|edu|page|link|ly))\M',
      'g') m
$$;
revoke all on function public.zeus_teknisk_plan_vardar_426(text) from public, anon, authenticated, service_role;

-- Kanalord (externa effekter och ägarens områden) i en text. Varje mönster som träffar returneras; jämförelsen kräver
-- att den nya planens mängd är en delmängd av den gamla planens.
create function public.zeus_teknisk_plan_kanaler_426(p text)
returns text[] language sql immutable set search_path = public, pg_temp as $$
  select coalesce(array_agg(k order by k), '{}'::text[])
    from unnest(array['\mpublicer', '\mdeploy', '\mprodukti', 'e-?post', '\mmejl', '\msmtp\M', '\mmail', '\msms\M',
                      'push-?notis', 'webhook', '\mbetal', '\mstripe', '\mklarna', '\mswish', '\mpaypal', '\mfaktur',
                      '\mannons', 'analytics', 'spårning', 'tracking', 'cookie', 'localstorage', 'inlogg', '\mlogin',
                      '\mkonto', 'registrer', 'api-?nyck', 'api.?key', '\msecret', 'hemlig', '\mtoken', '\mdomän',
                      '\mdns\M', 'personuppgift', '\mgdpr', 'formulär', '<form', 'nyhetsbrev', 'prenumer', '\moauth',
                      '\.github', 'workflow', '\mcron\M', '\mkund(register|data|lista)']) k
   where lower(coalesce(p, '')) ~ k
$$;
revoke all on function public.zeus_teknisk_plan_kanaler_426(text) from public, anon, authenticated, service_role;

-- Ett äldre självtest i anropsstacken (som 408): 426 rör inte dess fixturer.
create function public.zeus_teknisk_plan_i_sjalvtest_426(p_kontext text)
returns boolean language sql immutable set search_path = public, pg_temp as $$
  select exists (
    select 1 from regexp_matches(coalesce(p_kontext, ''),
                                 '(?:^|\n)(?:PL/pgSQL function (?:public\.)?([a-z0-9_]+)\(|SQL function "([a-z0-9_]+)")', 'g') m
     where coalesce(m[1], m[2]) ~ '^zeus_(fore[0-9]+_)?selftest_')
$$;
revoke all on function public.zeus_teknisk_plan_i_sjalvtest_426(text) from public, anon, authenticated, service_role;

-- ================================================================ 2. jämförelsen
-- Returnerar {"hinder": null | skälet, ...uppgifterna}. Null-hinder: Zeus får godkänna. Läser bara.
create function public.zeus_teknisk_plan_jamfor_426(p_kort uuid)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  b zeus_agarbeslut;
  pl zeus_byggplaner;
  g zeus_byggplaner;
  e record;
  m zeus_malprofil;
  v_mal text;
  v_ordrar uuid[];
  v_kvar numeric;
  v_gap_ny int[];
  v_gap_kvar int[];
  v_sok_gammal text[];
  v_nya_sok text[];
  v_fel_sok text[];
  v_text_ny text;
  v_text_gammal text;
  v_vardar text[];
  v_kanaler text[];
  v_t0 timestamptz;
  v_kedja int;
  v_info jsonb := '{}'::jsonb;
  v_krav_borta text[];
  v_tillatna text[];
  v_kvar_gammal numeric;
  x text;
begin
  select * into b from zeus_agarbeslut where id = p_kort;
  if b.id is null or b.byggplan_id is null or b.status <> 'vantar' or b.svar is not null then
    return jsonb_build_object('hinder', 'kortet väntar inte på ett svar om en plan');
  end if;
  select * into pl from zeus_byggplaner where id = b.byggplan_id;
  v_info := jsonb_build_object('agarbeslut_id', b.id, 'project_id', pl.project_id, 'plan_id', pl.id, 'version', pl.version,
                               'total_sek', pl.total_sek);
  if b.fragat_av <> 'zeus' or coalesce(b.kategori, 'riktning') <> 'riktning' then
    return v_info || jsonb_build_object('hinder', 'kortets kategori är ägarens (' || coalesce(b.kategori, '') || ')');
  end if;
  if pl.status <> 'forslag' or pl.foreslagen_av_task is null then
    return v_info || jsonb_build_object('hinder', 'planen är inte ett förslag från ett planeringsuppdrag');
  end if;
  if b.kostnad_sek is null or b.kostnad_sek <> pl.total_sek then
    return v_info || jsonb_build_object('hinder', 'planens kostnad är inte känd på kortet');
  end if;
  -- b. nödstopp och projektet
  if coalesce((zeus_installning('nodstopp') #>> '{}') = 'true', true) then
    return v_info || jsonb_build_object('hinder', 'nödstoppet är på');
  end if;
  if not exists (select 1 from board_projects bp where bp.id = pl.project_id and bp.status = 'aktiv'
                   and bp.phase not in ('Pausat', 'Avvecklat')) or zeus_projekt_pausar(pl.project_id) then
    return v_info || jsonb_build_object('hinder', 'projektet är inte aktivt eller pausas');
  end if;
  -- c. ursprunget: 367:s omplanering, utan ägarens riktning i målet
  select x.id, x.data, x.created_at into e from agent_events x
   where x.task_id = pl.foreslagen_av_task and x.event_type = 'stopp367_omplanering'
   order by x.id desc limit 1;
  if e.id is null then
    return v_info || jsonb_build_object('hinder', 'planen kommer inte från en omplanering efter ett stopp (367)');
  end if;
  v_info := v_info || jsonb_build_object('omplanering', e.id);
  select t.goal into v_mal from agent_tasks t where t.id = pl.foreslagen_av_task;
  if position('ÄGARENS RIKTNING' in coalesce(v_mal, '')) > 0 then
    return v_info || jsonb_build_object('hinder', 'planeringsuppdraget bär ägarens riktning');
  end if;
  -- d. den ersatta planen
  select * into g from zeus_byggplaner x where x.id::text = e.data ->> 'plan';
  if g.id is null or g.project_id <> pl.project_id or g.status <> 'godkand' or g.beslutad_at is null then
    return v_info || jsonb_build_object('hinder', 'planen som ska ersättas är inte projektets godkända plan');
  end if;
  v_info := v_info || jsonb_build_object('ersatt_plan', g.id, 'ersatt_version', g.version, 'ersatt_total_sek', g.total_sek);
  -- e. tekniskt stopp
  select coalesce(array_agg(v::uuid), '{}'::uuid[]) into v_ordrar
    from jsonb_array_elements_text(case when jsonb_typeof(e.data -> 'ordrar') = 'array' then e.data -> 'ordrar' else '[]' end) v
   where v ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';
  if cardinality(v_ordrar) = 0 then
    return v_info || jsonb_build_object('hinder', 'omplaneringen saknar sina stoppade ordrar');
  end if;
  if exists (select 1 from unnest(v_ordrar) oid
              left join zeus_byggorder o on o.id = oid
              left join agent_tasks t on t.id = o.task_id
             where o.id is null or o.plan_id <> g.id or o.status <> 'stoppad'
                or (not exists (select 1 from agent_events z where z.event_type = 'byggorder_tekniskt_stopp_424'
                                  and z.data ->> 'order' = o.id::text)
                    and (coalesce(o.utfall, '') like 'Planen ersattes%'
                         or zeus_felsignatur(o.utfall) in ('kostnadstak', 'tidstak', 'stegtak', 'budget', 'skyddsregel', 'forbedomning')
                         or (t.error is not null and zeus_felsignatur(t.error)
                               in ('kostnadstak', 'tidstak', 'stegtak', 'budget', 'skyddsregel', 'forbedomning'))))) then
    return v_info || jsonb_build_object('hinder', 'stoppet är inte bara tekniskt (tak, budget eller skydd), eller ordern är inte längre stoppad i planen');
  end if;
  -- f. ägarens riktning sedan den gamla planen godkändes
  if exists (select 1 from zeus_byggplaner y where y.project_id = pl.project_id and y.status = 'avslagen'
               and y.beslutad_at > g.beslutad_at)
     or exists (select 1 from zeus_agarbeslut y join zeus_byggplaner z on z.id = y.byggplan_id
                 where z.project_id = pl.project_id and y.svar = 'nej' and y.besvarad_at > g.beslutad_at) then
    return v_info || jsonb_build_object('hinder', 'ägaren har sagt nej till en plan sedan den gamla planen godkändes');
  end if;
  if exists (select 1 from zeus_overstyrningar y where y.project_id = pl.project_id and y.skapad_at > g.beslutad_at) then
    return v_info || jsonb_build_object('hinder', 'ägaren har styrt om projektet sedan den gamla planen godkändes');
  end if;
  if exists (select 1 from zeus_projekt_tillagg y where y.project_id = pl.project_id and y.created_at > g.beslutad_at) then
    return v_info || jsonb_build_object('hinder', 'kraven har ändrats sedan den gamla planen godkändes');
  end if;
  if exists (select 1 from zeus_projektmandat y where y.project_id = pl.project_id and y.godkand_at > g.beslutad_at) then
    return v_info || jsonb_build_object('hinder', 'mandatet har ändrats sedan den gamla planen godkändes');
  end if;
  -- g. samma mål: samma gällande baslinje i båda planerna
  select * into m from zeus_malprofil y where y.project_id = pl.project_id and y.status = 'gallande';
  if m.id is null or m.analys_id is null or m.skapad_at > g.beslutad_at
     or exists (select 1 from zeus_projektanalys a where a.project_id = pl.project_id and a.status in ('vantar_svar', 'justeras'))
     or strpos(coalesce(pl.motivering, ''), '[BASELINE ' || m.analys_id || ']') <> 1
     or strpos(coalesce(g.motivering, ''), '[BASELINE ' || m.analys_id || ']') <> 1 then
    return v_info || jsonb_build_object('hinder', 'planerna bygger inte på samma godkända baslinje (målet kan ha ändrats)');
  end if;
  -- h. samma acceptanskrav: samma gapsteg som de ej godkända gamla delarna, och varje klart_nar i dem står kvar ordagrant
  --    (gemener, trimmat) i en ny del med samma gapsteg
  if exists (select 1 from jsonb_array_elements(pl.delar) d
              where jsonb_typeof(d -> 'gap_steg') is distinct from 'number' or (d ->> 'gap_steg') !~ '^[0-9]+$') then
    return v_info || jsonb_build_object('hinder', 'en ny del saknar gap_steg');
  end if;
  -- En kvarvarande (ej godkänd) gammal del utan giltigt gap_steg kan inte jämföras: dess krav skulle annars kunna
  -- försvinna utan att gapstegen eller kraven per gapsteg visar det. Godkända gamla delar spelar ingen roll.
  if exists (select 1 from jsonb_array_elements(g.delar) d
              where (jsonb_typeof(d -> 'gap_steg') is distinct from 'number' or (d ->> 'gap_steg') !~ '^[0-9]+$')
                and not exists (select 1 from zeus_byggorder o where o.plan_id = g.id and o.del_nr::text = d ->> 'nr'
                                  and o.status = 'godkand')) then
    return v_info || jsonb_build_object('hinder', 'en återstående del i den gamla planen saknar gap_steg; kraven kan inte jämföras');
  end if;
  select coalesce(array_agg(distinct (d ->> 'gap_steg')::int order by (d ->> 'gap_steg')::int), '{}') into v_gap_ny
    from jsonb_array_elements(pl.delar) d;
  select coalesce(array_agg(distinct (d ->> 'gap_steg')::int order by (d ->> 'gap_steg')::int), '{}') into v_gap_kvar
    from jsonb_array_elements(g.delar) d
   where (d ->> 'gap_steg') ~ '^[0-9]+$' and jsonb_typeof(d -> 'gap_steg') = 'number'
     and not exists (select 1 from zeus_byggorder o where o.plan_id = g.id and o.del_nr::text = d ->> 'nr' and o.status = 'godkand');
  v_info := v_info || jsonb_build_object('gap_steg', to_jsonb(v_gap_ny), 'gap_steg_kvar', to_jsonb(v_gap_kvar));
  if cardinality(v_gap_ny) = 0 or v_gap_ny is distinct from v_gap_kvar then
    return v_info || jsonb_build_object('hinder', 'planen har inte samma gapsteg som den gamla planens återstående delar (ändrad omfattning)');
  end if;
  select coalesce(array_agg(distinct (d ->> 'gap_steg') || ': ' || left(k, 80)), '{}') into v_krav_borta
    from jsonb_array_elements(g.delar) d, jsonb_array_elements_text(d -> 'klart_nar') k
   where (d ->> 'gap_steg') ~ '^[0-9]+$' and jsonb_typeof(d -> 'gap_steg') = 'number'
     and not exists (select 1 from zeus_byggorder o where o.plan_id = g.id and o.del_nr::text = d ->> 'nr' and o.status = 'godkand')
     and not exists (select 1 from jsonb_array_elements(pl.delar) d2, jsonb_array_elements_text(d2 -> 'klart_nar') k2
                      where d2 ->> 'gap_steg' = d ->> 'gap_steg' and lower(btrim(k2)) = lower(btrim(k)));
  if cardinality(v_krav_borta) > 0 then
    return v_info || jsonb_build_object('hinder', 'planen tappar acceptanskrav ur den gamla planen: '
                                                  || left(array_to_string(v_krav_borta, '; '), 200));
  end if;
  -- i. budget
  -- Mot det som återstod av den gamla planen: summan av de ej godkända delarnas uppskattning (de godkända delarna är
  -- byggda och betalda och ingår inte i den nya planen).
  select coalesce(sum((d ->> 'uppskattad_sek')::numeric), 0) into v_kvar_gammal
    from jsonb_array_elements(g.delar) d
   where not exists (select 1 from zeus_byggorder o where o.plan_id = g.id and o.del_nr::text = d ->> 'nr' and o.status = 'godkand');
  v_info := v_info || jsonb_build_object('ersatt_kvar_sek', v_kvar_gammal);
  if pl.total_sek > v_kvar_gammal then
    return v_info || jsonb_build_object('hinder', 'planen kostar ' || round(pl.total_sek, 2) || ' kr, mer än de '
                                                  || round(v_kvar_gammal, 2) || ' kr som återstod av den gamla planen (högre kostnad är ägarens)');
  end if;
  if coalesce(zeus_budget_undantag_400(pl.project_id), true) then
    return v_info || jsonb_build_object('hinder', 'projektet har undantag från 400:s budgetvakt; ägaren beslutar om pengarna');
  end if;
  v_kvar := least(zeus_projekt_budget_400(pl.project_id) - zeus_projekt_atagande_400(pl.project_id),
                  zeus_byggplan_kvar(pl.project_id));
  if v_kvar is null or pl.total_sek > v_kvar then
    return v_info || jsonb_build_object('hinder', 'planen kostar ' || round(pl.total_sek, 2) || ' kr men '
                                                  || coalesce(round(greatest(v_kvar, 0), 2)::text, 'okänt') || ' kr återstår av budgeten');
  end if;
  -- j. mandat och externa effekter
  v_text_ny := lower(pl.delar::text);
  v_text_gammal := lower(g.delar::text);
  select array(select unnest(zeus_teknisk_plan_vardar_426(v_text_ny)) except select unnest(zeus_teknisk_plan_vardar_426(v_text_gammal)))
    into v_vardar;
  select array(select unnest(zeus_teknisk_plan_kanaler_426(v_text_ny)) except select unnest(zeus_teknisk_plan_kanaler_426(v_text_gammal)))
    into v_kanaler;
  if cardinality(v_vardar) > 0 then
    return v_info || jsonb_build_object('hinder', 'planen nämner nya värdar: ' || left(array_to_string(v_vardar, ', '), 200));
  end if;
  if cardinality(v_kanaler) > 0 then
    return v_info || jsonb_build_object('hinder', 'planen nämner nya kanaler eller ägarområden: ' || left(array_to_string(v_kanaler, ', '), 200));
  end if;
  if exists (select 1 from jsonb_array_elements(pl.delar) d
              where coalesce(d ->> 'klass', '') <> 'koda-liten'
                and not exists (select 1 from jsonb_array_elements(g.delar) d2 where d2 ->> 'klass' = d ->> 'klass')) then
    return v_info || jsonb_build_object('hinder', 'planen har en dyrare byggklass än den gamla planen');
  end if;
  select coalesce(array_agg(distinct s), '{}') into v_sok_gammal
    from jsonb_array_elements(g.delar) d, jsonb_array_elements_text(d -> 'sokvagar') s;
  select coalesce(array_agg(distinct s order by s), '{}') into v_nya_sok
    from jsonb_array_elements(pl.delar) d, jsonb_array_elements_text(d -> 'sokvagar') s
   where not (s = any(v_sok_gammal));
  -- Tillåtna nya sökvägar: bara de som byggaren pekar ut med 424:s mönster "<sökväg> ... inte (är) en tillåten sökväg"
  -- i den stoppade orderns utfall eller fel, under tests/ och utan jokertecken.
  select coalesce(array_agg(distinct rm[1]), '{}') into v_tillatna
    from unnest(v_ordrar) oid join zeus_byggorder o on o.id = oid left join agent_tasks t on t.id = o.task_id,
         regexp_matches(coalesce(o.utfall, '') || ' ' || coalesce(t.error, ''),
                        '(tests/[A-Za-z0-9._/-]+)[^.]{0,40}inte (?:är )?en tillåten sökväg', 'g') rm;
  select coalesce(array_agg(s order by s), '{}') into v_fel_sok
    from unnest(v_nya_sok) s
   where not (s ~ '^tests/[A-Za-z0-9._/-]+$' and s not like '%..%' and s = any(v_tillatna));
  v_info := v_info || jsonb_build_object('nya_sokvagar', to_jsonb(v_nya_sok), 'tillatna_sokvagar', to_jsonb(v_tillatna));
  if cardinality(v_fel_sok) > 0 then
    return v_info || jsonb_build_object('hinder', 'planen rör nya sökvägar som stoppet inte gäller: ' || left(array_to_string(v_fel_sok, ', '), 200));
  end if;
  -- k. kedjetak: högst två godkännanden av 426 i rad utan ett annat ja på en plan i projektet
  select max(y.besvarad_at) into v_t0 from zeus_agarbeslut y join zeus_byggplaner z on z.id = y.byggplan_id
   where z.project_id = pl.project_id and y.svar = 'ja' and coalesce(y.svar_av, '') not like 'zeus_teknisk_omplanering_426%';
  select count(*) into v_kedja from agent_events y
   where y.event_type = 'plan_teknisk_omplanering_426' and y.data ->> 'utfall' = 'godkand'
     and y.data ->> 'project_id' = pl.project_id::text and y.created_at > coalesce(v_t0, '-infinity'::timestamptz);
  if v_kedja >= 2 then
    return v_info || jsonb_build_object('hinder', 'Zeus har redan godkänt två omplaneringar i rad i projektet; nästa går till ägaren');
  end if;
  return v_info || jsonb_build_object('hinder', null);
end $$;
revoke all on function public.zeus_teknisk_plan_jamfor_426(uuid) from public, anon, authenticated, service_role;

-- ================================================================ 3. svaret och triggern
-- Samma väg som 408:s zeus_agarkort_svara_408: svaret sparas som ett ja med Zeus som svarare, och 189:s trigger
-- verkställer det med ägarens godkännande (zeus_byggplan_godkann_intern).
create function public.zeus_teknisk_plan_svara_426(p_kort uuid, p_svar_av text)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_claims text := current_setting('request.jwt.claims', true);
begin
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.svar_backfill', '1', true);
  update zeus_agarbeslut
     set status = 'ja', svar = 'ja', svar_av = left(p_svar_av, 200), besvarad_at = now()
   where id = p_kort and status = 'vantar' and svar is null;
  perform set_config('zeus.svar_backfill', '', true);
  perform set_config('request.jwt.claims', coalesce(v_claims, ''), true);
end $$;
revoke all on function public.zeus_teknisk_plan_svara_426(uuid, text) from public, anon, authenticated, service_role;

-- Prövar ett kort och godkänner planen när jämförelsen inte har något hinder. Returnerar utfallet (godkand, till_agaren,
-- vantar_syskon, fel), eller null när kortet inte gäller en omplanering efter ett stopp (inget loggas då). Ett fel i
-- godkännandet rullas tillbaka för sig och kortet väntar på ägaren som förut; 370:s väntan på pågående delar rullas
-- också tillbaka och loggas som vantar_syskon, så att zeus_teknisk_plan_omprova_426 prövar kortet igen.
create function public.zeus_teknisk_plan_prova_426(p_kort uuid, p_via text)
returns text language plpgsql security definer set search_path = public, pg_temp as $$
declare
  j jsonb;
  v_hinder text;
  v_utfall text;
  v_fg jsonb := '[]'::jsonb;
  v_saknas jsonb := '[]'::jsonb;
  v_id uuid;
  r record;
begin
  begin
    j := zeus_teknisk_plan_jamfor_426(p_kort);
  exception when others then
    j := jsonb_build_object('hinder', 'jämförelsen gav ett fel: ' || left(sqlerrm, 200), 'fel', true, 'agarbeslut_id', p_kort);
  end;
  v_hinder := j ->> 'hinder';
  if v_hinder is null then
    begin
      perform zeus_teknisk_plan_svara_426(p_kort,
        'zeus_teknisk_omplanering_426: plan v' || (j ->> 'version') || ' ersätter v' || (j ->> 'ersatt_version')
        || ' efter ett tekniskt stopp; samma baslinje, gapsteg och krav, ' || (j ->> 'total_sek') || ' kr <= '
        || (j ->> 'ersatt_kvar_sek') || ' kr');
      -- Godkändes planen inte (370:s väntan, 400:s budgetfråga, ett fel i godkännandet) rullas svaret tillbaka.
      if not exists (select 1 from zeus_agarbeslut b join zeus_byggplaner p on p.id = b.byggplan_id
                      where b.id = p_kort and b.status = 'verkstalld' and p.status = 'godkand') then
        raise exception 'zeus_spärr: planen godkändes inte (%)', coalesce((select resultat from zeus_agarbeslut where id = p_kort), 'okänt');
      end if;
      -- Föregångaren (kedjeprovet 2026-12-07): varje stoppad order i 367:s omplanering blir föregångare till den nya
      -- planens första order med samma gap_steg, när den ordern redan finns (verkställningen skapar planens första order)
      -- och saknar föregångare. forsok ändras inte (0): ordern räknas inte som en rättning (189 räknar rättningar med
      -- forsok); trappan (zeus_byggorder_trappsteg_aktuell), ägarens modellval (zeus_byggorder_agarval) och utredningens
      -- leverantörer (zeus_nasta_atgard_kedja) ser det stoppade försöket.
      -- Rättning efter granskningen (PR #1406): ett par loggas bara när raden faktiskt uppdaterades. Två stoppade ordrar
      -- med samma gap_steg kan välja samma nya order; den andra får då ingen länk och står i foregaende_saknas.
      for r in
        select distinct on (s.id) s.id as gammal, n.id as ny
          from zeus_byggorder s
          join zeus_byggplaner g on g.id = s.plan_id and g.id::text = j ->> 'ersatt_plan'
          cross join lateral (select gd from jsonb_array_elements(g.delar) gd where gd ->> 'nr' = s.del_nr::text limit 1) gd
          join zeus_byggplaner pn on pn.id = (select byggplan_id from zeus_agarbeslut where id = p_kort)
          cross join lateral jsonb_array_elements(pn.delar) nd
          join zeus_byggorder n on n.plan_id = pn.id and n.del_nr::text = nd ->> 'nr' and n.foregaende is null
         where s.status = 'stoppad'
           and s.id::text in (select jsonb_array_elements_text(e.data -> 'ordrar') from agent_events e
                                where e.id::text = j ->> 'omplanering' and jsonb_typeof(e.data -> 'ordrar') = 'array')
           and jsonb_typeof(gd.gd -> 'gap_steg') = 'number' and jsonb_typeof(nd -> 'gap_steg') = 'number'
           and (nd ->> 'gap_steg')::numeric = (gd.gd ->> 'gap_steg')::numeric
         order by s.id, n.del_nr, n.created_at
      loop
        perform set_config('zeus.byggorder_fn', '1', true);
        v_id := null;
        update zeus_byggorder set foregaende = r.gammal where id = r.ny and foregaende is null returning id into v_id;
        perform set_config('zeus.byggorder_fn', '', true);
        if v_id is not null then
          v_fg := v_fg || jsonb_build_array(jsonb_build_object('order', r.ny, 'foregaende', r.gammal));
        end if;
      end loop;
      -- De stoppade ordrarna i omplaneringen som inte fick någon efterföljare (samma nya order valdes redan, eller en
      -- del som skapas senare): ett uttryckligt tekniskt läge i händelsen, ingen order kvitteras som ersättare för två.
      select coalesce(jsonb_agg(jsonb_build_object('order', s.id, 'gap_steg', gd.gd -> 'gap_steg') order by s.id), '[]'::jsonb)
        into v_saknas
        from zeus_byggorder s
        join zeus_byggplaner g on g.id = s.plan_id and g.id::text = j ->> 'ersatt_plan'
        left join lateral (select gd from jsonb_array_elements(g.delar) gd where gd ->> 'nr' = s.del_nr::text limit 1) gd on true
       where s.id::text in (select jsonb_array_elements_text(e.data -> 'ordrar') from agent_events e
                              where e.id::text = j ->> 'omplanering' and jsonb_typeof(e.data -> 'ordrar') = 'array')
         and not exists (select 1 from jsonb_array_elements(v_fg) f where f ->> 'foregaende' = s.id::text);
      update zeus_agarbeslut
         set resultat = left('Godkänd av Zeus (426): teknisk omplanering med samma mål, samma acceptanskrav och inte högre '
                             || 'kostnad (ägarbeslut 2026-12-07). ' || coalesce(resultat, ''), 2000)
       where id = p_kort;
      -- Händelsen är kedjetakets räkning: den skrivs i samma block som svaret, så att ett fel rullar tillbaka godkännandet.
      insert into agent_events (task_id, event_type, data)
      values ((select p.foreslagen_av_task from zeus_agarbeslut b join zeus_byggplaner p on p.id = b.byggplan_id where b.id = p_kort),
              'plan_teknisk_omplanering_426',
              (j - 'hinder' - 'fel') || jsonb_build_object('agarbeslut_id', p_kort, 'utfall', 'godkand',
                'via', left(coalesce(p_via, ''), 20), 'orsak', 'inom mål, krav och budget', 'foregaende', v_fg,
                'foregaende_saknas', v_saknas));
      v_utfall := 'godkand';
    exception when others then
      -- 370: en annan order i projektet byggs eller granskas, eller har en moln-körning begard/startad. Svaret rullas
      -- tillbaka (inget sparat ja utan ny jämförelse); zeus_teknisk_plan_omprova_426 prövar kortet igen, med hela
      -- jämförelsen, när projektet inte längre har någon pågående del.
      if sqlerrm like '%370: väntar på pågående delar%' then
        v_utfall := 'vantar_syskon';
        v_hinder := 'väntar på pågående delar i projektet (370); prövas igen med hela jämförelsen när de är klara';
      else
        v_utfall := 'fel';
        v_hinder := 'godkännandet gick inte: ' || left(sqlerrm, 250);
      end if;
    end;
  elsif j ? 'omplanering' or coalesce((j ->> 'fel')::boolean, false) then
    v_utfall := 'till_agaren';
  end if;
  if v_utfall in ('till_agaren', 'fel', 'vantar_syskon') then
    begin
      insert into agent_events (task_id, event_type, data)
      values ((select p.foreslagen_av_task from zeus_agarbeslut b join zeus_byggplaner p on p.id = b.byggplan_id where b.id = p_kort),
              'plan_teknisk_omplanering_426',
              (j - 'hinder' - 'fel') || jsonb_build_object('agarbeslut_id', p_kort, 'utfall', v_utfall,
                'via', left(coalesce(p_via, ''), 20), 'orsak', left(coalesce(v_hinder, 'inom mål, krav och budget'), 300)));
    exception when others then null;
    end;
  end if;
  return v_utfall;
end $$;
revoke all on function public.zeus_teknisk_plan_prova_426(uuid, text) from public, anon, authenticated, service_role;

create function public.zeus_teknisk_plan_kort_426()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_kontext text;
begin
  get diagnostics v_kontext = pg_context;
  if zeus_teknisk_plan_i_sjalvtest_426(v_kontext) then
    return null;
  end if;
  begin
    perform zeus_teknisk_plan_prova_426(new.id, 'trigger');
  exception when others then
    null;  -- kortet väntar på ägaren som förut; producenten stoppas aldrig
  end;
  return null;
end $$;
revoke all on function public.zeus_teknisk_plan_kort_426() from public, anon, authenticated, service_role;

-- Efter 408:s trigger (namnordning): 408 svarar bara för en första plan, 426 bara för en plan som ersätter en godkänd.
create trigger zeus_agarbeslut_agarkort_plan_z426 after update of byggplan_id on public.zeus_agarbeslut
  for each row when (old.byggplan_id is null and new.byggplan_id is not null and new.status = 'vantar')
  execute function public.zeus_teknisk_plan_kort_426();

-- ================================================================ 4. svepet (engångsdelen)
-- Väntande plankort prövas på samma sätt. Returnerar antalet godkända.
create function public.zeus_teknisk_plan_svep_426()
returns integer language plpgsql security definer set search_path = public, pg_temp as $$
declare
  r record;
  n int := 0;
begin
  for r in select b.id from zeus_agarbeslut b
            where b.status = 'vantar' and b.svar is null and b.byggplan_id is not null
            order by b.skapad_at, b.id limit 50 loop
    begin
      if zeus_teknisk_plan_prova_426(r.id, 'svep') = 'godkand' then
        n := n + 1;
      end if;
    exception when others then null;
    end;
  end loop;
  return n;
end $$;
revoke all on function public.zeus_teknisk_plan_svep_426() from public, anon, authenticated, service_role;

-- ================================================================ 4b. omprövningen efter 370:s väntan (rättning efter PR #1406)
-- Ett kort vars senaste 426-händelse är vantar_syskon (de senaste 7 dygnen) prövas igen med hela jämförelsen
-- (zeus_teknisk_plan_prova_426, kedjetaket gäller), men bara när projektet inte längre har någon order som byggs eller
-- granskas och ingen moln-körning begard eller startad (samma villkor som 370:s väntan i zeus_byggplan_godkann_intern).
-- Annars händer ingenting och ingen ny händelse skrivs. Ingen fråga till ägaren. Returnerar antalet godkända.
create function public.zeus_teknisk_plan_omprova_426()
returns integer language plpgsql security definer set search_path = public, pg_temp as $$
declare
  r record;
  n int := 0;
begin
  for r in
    select b.id from zeus_agarbeslut b
      join zeus_byggplaner p on p.id = b.byggplan_id
      cross join lateral (select e.data ->> 'utfall' as utfall, e.created_at from agent_events e
                           where e.event_type = 'plan_teknisk_omplanering_426' and e.data ->> 'agarbeslut_id' = b.id::text
                           order by e.id desc limit 1) h
     where b.status = 'vantar' and b.svar is null and p.status = 'forslag'
       and h.utfall = 'vantar_syskon' and h.created_at > now() - interval '7 days'
       and not exists (select 1 from zeus_byggorder o
                        where o.project_id = p.project_id and (o.status in ('byggs', 'granskas')
                          or exists (select 1 from zeus_moln_korningar k
                                      where k.byggorder_id = o.id and k.status in ('begard', 'startad'))))
     order by b.skapad_at, b.id limit 20
  loop
    begin
      if zeus_teknisk_plan_prova_426(r.id, 'omprov') = 'godkand' then
        n := n + 1;
      end if;
    exception when others then null;
    end;
  end loop;
  return n;
end $$;
revoke all on function public.zeus_teknisk_plan_omprova_426() from public, anon, authenticated, service_role;

-- pg_cron: var tionde minut (minut 5, 15, ... 55), inte 01–03 UTC (nattkörningarna). Saknas pg_cron (CI:s stubbar)
-- läggs inget jobb.
do $cron426$
begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('zeus-teknisk-plan-omprov-426', '5,15,25,35,45,55 0,4-23 * * *',
      'select public.zeus_teknisk_plan_omprova_426()');
  end if;
end $cron426$;

-- ================================================================ 5. tekniska utredningar till projektledaren
-- Sant: ägaren får inget kort nu (projektledaren har ärendet, eller överlämningen försöks igen). Falskt: kortet läggs
-- som förut.
create function public.zeus_utredning_till_projektledare_426(p_arende uuid, p_kategori text, p_orsak text)
returns boolean language plpgsql security definer set search_path = public, pg_temp as $$
declare
  a zeus_arende;
  w zeus_projektledare_arbete_390;
  v_lagt timestamptz;
  v_forst timestamptz;
  v_senast timestamptz;
  v_budget numeric;
  v_kvar numeric;
  v_hinder text;
  v_reserv text;
begin
  select * into a from zeus_arende where id = p_arende;
  -- Ägarens: ett ärende som redan är ägarens, en annan källa, kategorierna nyckel och budget_over_mandat, och
  -- leverantörens saldo (pengar). Allt det får kortet som förut.
  if a.id is null or a.status <> 'oppen' or a.ansvarig = 'agaren'
     or a.kalla not in ('stoppvakt', 'qa') or p_kategori is distinct from 'riktning'
     or exists (select 1 from zeus_utredning u join agent_tasks t on t.id = u.task_id
                 where u.arende_id = p_arende and t.error like '%insufficient_balance%') then
    return false;
  end if;
  -- Den tekniska reserven är redan satt: ärendet ligger hos Claude, inget kort.
  if a.ansvarig = 'claude'
     or exists (select 1 from agent_events e where e.event_type = 'utredning_till_projektledare_426'
                  and e.data ->> 'arende' = a.id::text and e.data ->> 'utfall' = 'claude') then
    return true;
  end if;
  select max(e.created_at) filter (where (e.data ->> 'lagt')::boolean), min(e.created_at), max(e.created_at)
    into v_lagt, v_forst, v_senast
    from agent_events e where e.event_type = 'utredning_till_projektledare_426' and e.data ->> 'arende' = a.id::text;
  if a.project_id is not null then
    select * into w from zeus_projektledare_arbete_390 where project_id = a.project_id;
  end if;
  v_reserv := case
    when a.project_id is null then 'ärendet har inget projekt och därmed ingen projektledare'
    when w.project_id is null then 'projektet har ingen ansluten projektledare (390)'
    when v_lagt is not null and v_lagt <= now() - interval '48 hours' then 'ärendet är öppet 48 timmar efter överlämningen till projektledaren'
    when v_lagt is null and v_forst is not null and v_forst < now() - interval '24 hours' then 'projektledaren kunde inte ta ärendet på ett dygn'
  end;
  if v_reserv is null then
    if v_lagt is not null then
      return true;   -- projektledaren har ärendet
    end if;
    if v_senast is not null and v_senast > now() - interval '1 hour' then
      return true;   -- nästa försök efter en timme
    end if;
    begin
      v_budget := (zeus_installning('uppdrag.standardbudget_sek') #>> '{}')::numeric;
    exception when others then
      v_budget := null;
    end;
    v_kvar := coalesce((zeus_projektledare_kvar(a.project_id) ->> 'kvar')::numeric, 0);
    v_hinder := case
      when coalesce((zeus_installning('nodstopp') #>> '{}') = 'true', true) then 'nödstoppet är på'
      when not exists (select 1 from board_projects bp where bp.id = a.project_id and bp.status = 'aktiv')
           or zeus_projekt_pausar(a.project_id) then 'projektet är inte aktivt eller pausas'
      when w.fel_i_rad > 0 then 'projektledaren har fel i rad'
      when w.lage not in ('redo', 'vantar_tid', 'vantar_order', 'vantar_arende')
           or (w.lage = 'vantar_arende' and w.orsak = 'tekniskt_arende_aktivt') then 'projektledaren är i läget ' || w.lage
      when v_budget is null or v_budget <= 0 or v_kvar < v_budget then 'projektledarens dygnstak rymmer inget uppdrag'
    end;
    if v_hinder is null then
      update zeus_projektledare_arbete_390
         set lage = 'redo', vackt_av = 'hinder', nasta_at = now(), uppfoljning_at = null,
             orsak = 'utredning_426', updated_at = now()
       where project_id = a.project_id and lage = w.lage;
      if not found then
        v_hinder := 'arbetsläget ändrades samtidigt';
      end if;
    end if;
    insert into agent_events (event_type, data)
    values ('utredning_till_projektledare_426', jsonb_build_object('arende', a.id, 'project_id', a.project_id, 'kalla', a.kalla,
            'utfall', case when v_hinder is null then 'projektledare' else 'vantar' end,
            'lagt', v_hinder is null, 'hinder', v_hinder, 'fran_lage', w.lage, 'orsak', left(coalesce(p_orsak, ''), 300)));
    if v_hinder is not null then
      return true;   -- försök igen om en timme; efter ett dygn den tekniska reserven
    end if;
    begin
      perform zeus_arende_uppdatera(a.id, 'oppen', null,
        'Projektledaren (426) har ärendet: ett tekniskt stopp som utredningen inte löste. Är det fortfarande öppet efter 48 '
        || 'timmar går det till Claude som tekniskt ärende, inte till ägaren.', null);
    exception when others then null;
    end;
    begin
      perform zeus_utredning_logga('utredning', a.project_id, 'projektledare426:' || a.id, 'oppen', 'projektledare',
        'Tekniskt utredningsärende till projektledaren i stället för till ägaren (ägarbeslut 2026-12-07, 426).',
        jsonb_build_object('arende', a.id, 'kalla', a.kalla, 'migration', '426'));
    exception when others then null;
    end;
    return true;
  end if;
  -- Den tekniska reserven: ärendet blir ett tekniskt ärende hos Claude (ansvarig claude, som 339:s och 367:s tekniska
  -- ärenden), aldrig ett ägarkort för att tiden gick. Går det inte att skriva får ägaren kortet, så att stoppet inte
  -- blir tyst.
  begin
    perform zeus_arende_uppdatera(a.id, 'oppen', null,
      left('Claude (426, teknisk reserv): utred och rätta stoppet, eller lägg det till ägaren om det visar sig gälla mandat, '
           || 'budget, pengar, nycklar eller ett annat affärsbeslut. Skäl: ' || v_reserv || '.', 1000), 'claude');
  exception when others then
    return false;
  end;
  insert into agent_events (event_type, data)
  values ('utredning_till_projektledare_426', jsonb_build_object('arende', a.id, 'project_id', a.project_id, 'kalla', a.kalla,
          'utfall', 'claude', 'lagt', false, 'reserv', v_reserv, 'orsak', left(coalesce(p_orsak, ''), 300)));
  begin
    perform zeus_utredning_logga('utredning', a.project_id, 'teknisk_reserv426:' || a.id, 'oppen', 'claude',
      'Tekniskt utredningsärende till Claude i stället för till ägaren (ägarbeslut 2026-12-07, 426): ' || v_reserv || '.',
      jsonb_build_object('arende', a.id, 'kalla', a.kalla, 'migration', '426'));
  exception when others then null;
  end;
  return true;
end $$;
revoke all on function public.zeus_utredning_till_projektledare_426(uuid, text, text) from public, anon, authenticated, service_role;

-- ================================================================ 6. 269: kortet bara när projektledaren inte tar ärendet
do $utredning426$
declare
  f constant regprocedure := 'public.zeus_utredning_agarfraga_269(uuid)'::regprocedure;
  fore text := pg_get_functiondef(f);
  s_gammal constant text := $g$  v_id := zeus_agarbeslut_skapa_v2(jsonb_build_object($g$;
  s_ny constant text := $n$  -- 426: ett tekniskt utredningsärende i ett projekt med projektledare går till projektledaren, inte till ägaren.
  if zeus_utredning_till_projektledare_426(a.id, v_kategori, v_orsak) then
    return null;
  end if;
  v_id := zeus_agarbeslut_skapa_v2(jsonb_build_object($n$;
begin
  if (length(fore) - length(replace(fore, s_gammal, ''))) / length(s_gammal) <> 1 then
    raise exception '426: 269:s kort finns inte exakt en gång';
  end if;
  execute replace(fore, s_gammal, s_ny);
  if md5(pg_get_functiondef(f)) is distinct from '15d1a358e62a9de8c1912ad8948185ab' then
    raise exception '426: oväntad zeus_utredning_agarfraga_269 efter ändring (md5 %)', md5(pg_get_functiondef(f));
  end if;
end $utredning426$;

-- 335:s självtest prövar 269:s källa (md5(prosrc) 51e8a2693029681173a395b99f5c5754); det godtar nu också 426:s källa
-- (eb87e62fb72de477895b4d920800aa21). Inget annat i självtestet ändras.
do $kontrollprov426$
declare
  f constant regprocedure := 'public.zeus_selftest_kontrollprov_335()'::regprocedure;
  fore text := pg_get_functiondef(f);
  s_gammal constant text := $g$        or md5((select prosrc from pg_proc where oid = 'zeus_utredning_agarfraga_269(uuid)'::regprocedure)) <> '51e8a2693029681173a395b99f5c5754'$g$;
  s_ny constant text := $n$        or md5((select prosrc from pg_proc where oid = 'zeus_utredning_agarfraga_269(uuid)'::regprocedure)) not in ('51e8a2693029681173a395b99f5c5754', 'eb87e62fb72de477895b4d920800aa21')  -- 426$n$;
begin
  if md5((select prosrc from pg_proc where oid = 'public.zeus_utredning_agarfraga_269(uuid)'::regprocedure))
     is distinct from 'eb87e62fb72de477895b4d920800aa21' then
    raise exception '426: oväntad prosrc för zeus_utredning_agarfraga_269';
  end if;
  if (length(fore) - length(replace(fore, s_gammal, ''))) / length(s_gammal) <> 1 then
    raise exception '426: 335:s kontroll av 269 finns inte exakt en gång';
  end if;
  execute replace(fore, s_gammal, s_ny);
  if md5(pg_get_functiondef(f)) is distinct from 'f5d8f587315c0935eaf0490ab53adf38' then
    raise exception '426: oväntad zeus_selftest_kontrollprov_335 efter ändring (md5 %)', md5(pg_get_functiondef(f));
  end if;
end $kontrollprov426$;

-- ================================================================ självtestet (läser bara)
create function public.zeus_selftest_teknisk_plan_426()
returns table(test text, ok boolean, detalj text)
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  v_src text;
  v_cron boolean;
begin
  test := '1. källan';
  ok := md5(pg_get_functiondef('public.zeus_utredning_agarfraga_269(uuid)'::regprocedure)) = '15d1a358e62a9de8c1912ad8948185ab'
        and md5(pg_get_functiondef('public.zeus_selftest_kontrollprov_335()'::regprocedure)) = 'f5d8f587315c0935eaf0490ab53adf38'
        and md5(pg_get_functiondef('public.zeus_byggplan_fran_beslutsko()'::regprocedure)) = '0d7d48fa129d2c6b98997deb57281a19'
        and md5(pg_get_functiondef('public.zeus_byggplan_godkann_intern(uuid,text)'::regprocedure)) = '98257c8f4980176dd3fdcfe942d92708'
        and md5(pg_get_functiondef('public.zeus_agarbeslut_svar_spara()'::regprocedure)) = '110bf9b54f729ece3683586bf96232b2'
        and md5(pg_get_functiondef('public.zeus_agarbeslut_frys_317()'::regprocedure)) = '34d91e1e5412342e3112371e8ea39d3a';
  detalj := '269 har 426:s överlämning och 335:s självtest känner den; godkännandevägen (189) och svarets lås (317) är oförändrade';
  return next;

  test := '2. triggern';
  ok := exists (select 1 from pg_trigger t
                 where t.tgrelid = 'public.zeus_agarbeslut'::regclass and t.tgname = 'zeus_agarbeslut_agarkort_plan_z426'
                   and t.tgenabled = 'O' and t.tgfoid = 'public.zeus_teknisk_plan_kort_426()'::regprocedure)
        and 'zeus_agarbeslut_agarkort_plan_408' < 'zeus_agarbeslut_agarkort_plan_z426';
  detalj := 'plankortet prövas när producenten kopplar det till planen, efter 408';
  return next;

  test := '3. jämförelsens byggstenar';
  ok := zeus_teknisk_plan_vardar_426('Hämta från gw.havochvatten.se och SMHI.se; index.html, app.js och krav.md')
          = array['gw.havochvatten.se', 'smhi.se']
        and zeus_teknisk_plan_kanaler_426('npm test är grönt i index.html') = '{}'::text[]
        and zeus_teknisk_plan_kanaler_426('Skicka mejl via en webhook') @> array['\mmejl', 'webhook']
        and zeus_teknisk_plan_i_sjalvtest_426(E'PL/pgSQL function zeus_selftest_x() line 3 at PERFORM')
        and not zeus_teknisk_plan_i_sjalvtest_426(E'PL/pgSQL function zeus_byggplan_ur_uppdrag() line 3 at PERFORM');
  detalj := 'värdar, kanalord och självtestsramen tolkas deterministiskt';
  return next;

  test := '4. rättigheter';
  ok := not exists (
          select 1 from unnest(array['zeus_teknisk_plan_vardar_426(text)', 'zeus_teknisk_plan_kanaler_426(text)',
                                     'zeus_teknisk_plan_i_sjalvtest_426(text)', 'zeus_teknisk_plan_jamfor_426(uuid)',
                                     'zeus_teknisk_plan_svara_426(uuid,text)', 'zeus_teknisk_plan_prova_426(uuid,text)', 'zeus_teknisk_plan_kort_426()',
                                     'zeus_teknisk_plan_svep_426()', 'zeus_teknisk_plan_omprova_426()',
                                     'zeus_utredning_till_projektledare_426(uuid,text,text)',
                                     'zeus_selftest_teknisk_plan_426()', 'zeus_utredning_agarfraga_269(uuid)']) f
           cross join unnest(array['anon', 'authenticated', 'service_role']) r
           where has_function_privilege(r, to_regprocedure('public.' || f), 'execute'))
        and not exists (
          select 1 from pg_proc p where p.oid in ('public.zeus_teknisk_plan_jamfor_426(uuid)'::regprocedure,
                                                  'public.zeus_teknisk_plan_svara_426(uuid,text)'::regprocedure,
                                                  'public.zeus_teknisk_plan_prova_426(uuid,text)'::regprocedure,
                                                  'public.zeus_teknisk_plan_kort_426()'::regprocedure,
                                                  'public.zeus_teknisk_plan_svep_426()'::regprocedure,
                                                  'public.zeus_teknisk_plan_omprova_426()'::regprocedure,
                                                  'public.zeus_utredning_till_projektledare_426(uuid,text,text)'::regprocedure)
             and (not p.prosecdef or coalesce(array_to_string(p.proconfig, ','), '') <> 'search_path=public, pg_temp'));
  detalj := 'ingen API-roll kör 426:s funktioner; search_path satt';
  return next;

  test := '5. 269:s överlämning';
  ok := (length(pg_get_functiondef('public.zeus_utredning_agarfraga_269(uuid)'::regprocedure))
         - length(replace(pg_get_functiondef('public.zeus_utredning_agarfraga_269(uuid)'::regprocedure),
                          'zeus_utredning_till_projektledare_426(a.id, v_kategori, v_orsak)', '')))
        / length('zeus_utredning_till_projektledare_426(a.id, v_kategori, v_orsak)') = 1;
  detalj := 'kortet läggs först när projektledaren inte tar ärendet';
  return next;

  test := '6. spåret';
  ok := not exists (select 1 from zeus_agarbeslut b
                     where b.svar_av like 'zeus_teknisk_omplanering_426%'
                       and not exists (select 1 from agent_events e where e.event_type = 'plan_teknisk_omplanering_426'
                                         and e.data ->> 'utfall' = 'godkand' and e.data ->> 'agarbeslut_id' = b.id::text));
  detalj := 'varje plan som Zeus godkände har sin händelse';
  return next;

  test := '7. omprövningen';
  v_src := (select prosrc from pg_proc where oid = 'public.zeus_teknisk_plan_prova_426(uuid,text)'::regprocedure);
  ok := position('vantar_syskon' in v_src) > 0 and position('foregaende_saknas' in v_src) > 0
        and position('zeus_teknisk_plan_prova_426(r.id, ''omprov'')'
                     in (select prosrc from pg_proc where oid = 'public.zeus_teknisk_plan_omprova_426()'::regprocedure)) > 0;
  detalj := '370:s väntan loggas som vantar_syskon och prövas igen; föregångare som saknas loggas i foregaende_saknas';
  if ok and to_regclass('cron.job') is not null then
    execute $q$select exists (select 1 from cron.job where jobname = 'zeus-teknisk-plan-omprov-426' and active
                                and schedule = '5,15,25,35,45,55 0,4-23 * * *'
                                and command like '%zeus_teknisk_plan_omprova_426()%')$q$ into v_cron;
    ok := coalesce(v_cron, false);
    detalj := detalj || '; cron-jobbet zeus-teknisk-plan-omprov-426 kör omprövningen';
  elsif ok then
    detalj := detalj || '; ingen pg_cron i den här databasen (cron.job saknas)';
  end if;
  return next;
end $$;
revoke all on function public.zeus_selftest_teknisk_plan_426() from public, anon, authenticated, service_role;

-- ================================================================ engångsdelen: väntande plankort efter en omplanering
do $engang426$
declare
  n int;
  v_kort uuid[];
begin
  select coalesce(array_agg(b.id order by b.skapad_at), '{}'::uuid[]) into v_kort from zeus_agarbeslut b
   where b.status = 'vantar' and b.svar is null and b.byggplan_id is not null;
  n := zeus_teknisk_plan_svep_426();
  insert into agent_events (event_type, data)
  values ('migration_426_installerad', jsonb_build_object('migration', '426', 'plankort', to_jsonb(v_kort), 'godkanda', n));
end $engang426$;

-- ================================================================ kontroll efteråt
do $efter426$
declare
  st record;
begin
  select count(*) filter (where s.ok is true) as gron, count(*) as alla,
         string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true) as roda
    into st from public.zeus_selftest_teknisk_plan_426() s;
  if st.alla <> 7 or st.gron <> 7 then
    raise exception '426: självtestet är inte 7/7 (%/%): %', st.gron, st.alla, coalesce(st.roda, '');
  end if;
end $efter426$;
