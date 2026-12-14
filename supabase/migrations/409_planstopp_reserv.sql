-- 409: ett tekniskt planstopp stannar hos Zeus, och ett kvotstopp är inget nekat planförslag (#1334 punkt 1–2).
-- Ägarbeslut 4 december 2026 (#1334): tekniska stopp ska inte automatiskt byta ägare till Claude/Codex; Zeus driver
-- återhämtningen i samma projekt, ärende och orderkedja. Ingen ny budget, ingen ny ägarspärr, inga mandatändringar.
--
-- Läget i drift (läst med SELECT 2026-12-04 14:36–14:50 UTC, inget skrivet):
--   Vattenprojektet 6d8f06ac. Riktningsuppgiften 868433bb (via riktning) gjorde fem klara Opus-anrop i klassen skriva
--   (1,0971 + 0,1861 + 0,3297 + 0,2398 + 0,4584 kr). Vid det sjätte hoppade Växeln över Opus med fel 'kvot' (363:s
--   dygnstak kritisk.kr_per_dygn 25 kr: använt 20,6896 kr, kvar 4,3104 kr, reservationen 4,3562 kr) och sex reserver
--   med fel 'policy' ("reservmodellen saknar verifierad behörighet för arbetsrollen": zeus_modell_godkannande har
--   ingen rad för skriva). Uppdraget fick error "växeln HTTP 409 ingen_modell: 1x kvot, 6x okänd. Se Växelns logg."
--   och står failed i felkön (forsok 1).
--   400:s zeus_plan_tekniskt_fel_400 räknar 409 som ett tekniskt fel, så zeus_plan_formatfel_356 är sant. 356 räknar då
--   uppdragets modellval (anthropic) som en "misslyckad familj", och Växelns senaste fria val i arbetsytan (vilket
--   projekt som helst) var anthropic/claude-opus-5-5: "samma modellfamilj som fick planförslaget nekat". Timplaneringen
--   öppnade 12:30 ärendet 380ba15b (kalla byggplan_omforsok, ansvarig claude, klass arbete), som 261:s utredare hoppar
--   över (klass arbete kräver ansvarig zeus). Inget planförslag hade nekats. Kedjan står still.
--
-- 409 gör, och inget annat:
--   1. Klassning av ett stoppat planeringsuppdrag (zeus_plan_stopp_409), ur uppdragets egna rader:
--        nekat        ett faktiskt nekat planförslag (byggplan_forslag_nekat): 356 som förut;
--        verifierare  verifieraren kunde inte köras (400): 356 med 400:s undantag som förut;
--        kvot         Växelns 429, eller 409 där den spärrade modellen hoppades över med fel 'kvot' (dygnsram, saldo);
--        otillganglig 5xx, avbruten förbindelse, eller 409 utan kvot- och policyhopp (anslutning, avstämning);
--        policy       409 där bara policy-, verktygs- eller formathopp finns (ingen behörig modell).
--      Hoppen läses efter uppdragets sista anrop som inte hoppades över (det spärrade anropet).
--   2. Kvot, otillgänglighet och policyspärr är inget nekat planförslag: familjen räknas inte som misslyckad och kravet på
--      ett godtaget planförslag gäller inte för dem (zeus_plan_omforsok_356, två exakta textersättningar). Läget efter ett
--      sådant stopp räknas av zeus_plan_vantelage_409, projekt- och uppgiftsbundet: aldrig ur Växelns färskaste rankning
--      i arbetsytan. Ett nytt försök tillåts inom 356:s tak (bygge.plan_omforsok_max per rullande dygn) när
--        - en behörig reserv finns: en annan modell i zeus_routing för skriva med 273:s kandidatvillkor (godkännande i
--          zeus_modell_godkannande, aktivt pris i dag, aktiv och tillåten leverantör, Växeln på, implementerad, ett
--          tidigare klart anrop), utan en familj som fick ett planförslag nekat det senaste dygnet; Växeln väljer och
--          använder den när den spärrade modellen hoppas över; eller
--        - samma familj kan prövas igen: kvot efter dygnsram vid nästa Stockholmsdygn (363:s och leverantörernas
--          dygnsram), 429 och otillgänglighet en timme efter stoppet. En policyspärr har ingen tidsgräns.
--      Två tekniska stopp (kvot, otillgänglig) i rad (ett planförslag, ett nekat förslag eller ett annat stopp emellan
--      nollställer), alltså också omtaget efter återställd ram: Växeln klassar också saldo, krediter och fakturering som
--      kvot, så ärendet blir klass arbete hos zeus för 261. Omprövningen står kvar med en tid (kvot nästa Stockholmsdygn,
--      otillgänglig sex timmar) inom 356:s tak och 363:s dygnstak.
--      Annars: tekniskt vänteläge med orsak och nästa omprövning. Ingen blind loop (taket och tiden gäller), ingen
--      ägarfråga, ingen Claude/Codex. Kostnadstaken (363, det gemensamma månadstaket, 400:s planbudget) rörs inte.
--   3. Ärendet (samma byggplan356:<projekt>, inget nytt) för ett tekniskt stopp ligger hos zeus (zeus_plan_arenden_409,
--      anropat i timplaneringens 356-del): ett vänteläge med känd omprövning eller ett omförsök som redan får läggas har
--      klass info (planeringen återhämtar själv; ingen utredning och ingen fråga), ett stopp utan tidsgräns (policy,
--      verifieraren) klass arbete hos zeus, som 261:s utredare tar. Rubrik och nästa åtgärd säger vad som gäller.
--      Nekade planförslag och 356:s egna kodfel går till claude som förut; nekas ett förslag efter ett tekniskt stopp
--      får ärendet som 409 lade hos zeus tillbaka 356:s ansvarig, klass, rubrik och åtgärd. Ett projekt som inte är
--      aktivt (pausat, avvecklat) rörs inte. Underlaget hålls aktuellt utan händelse när inget synligt ändras. Ärendet
--      stängs av 356:s timplanering när projektet har ett planförslag eller en godkänd plan.
--   4. Omförsökets stycke i planeringsmålet (zeus_nasta_plan_lagg) säger efter ett tekniskt stopp att inget planförslag
--      underkändes. Stycket börjar som förut med "Omförsök (356): ", som 367 kräver.
--   5. 400:s självtest får 409:s md5 för zeus_plan_omforsok_356 och zeus_byggplan_planera. Inget annat ändras i det.
-- Inte ändrat: Växeln, molnet, workern, zeus_nasta_plan_hinder (343:s och 356:s självtester vaktar dess md5; dess
-- text "(356, ärende hos claude)" står därför kvar i hindret, se L1), zeus_byggplan_planeringsmal (#1312),
-- zeus_plan_arende_356, zeus_plan_formatfel_356, 400:s klassning, kostnadstak och godkännanden. Inga rader skrivs vid
-- installationen.
--
-- Ersätter (md5(pg_get_functiondef) i en PG16-kedja i driftens ordning, lika med driftens 2026-12-04):
--   zeus_plan_omforsok_356(uuid)        0530a48b2a83a0a4dffb9762ceb924f3 -> aa78a356371fe2c50a39de2ef61488de
--   zeus_nasta_plan_lagg(uuid,text)     9146c01989a2a2ff639d33c24a365c74 -> f8440cef727c817ee97527c84208e5de
--   zeus_byggplan_planera()             2c54584a06859209526e56fe1aa4f5ed -> 53b6561d56b6155df1ec24c6b43f94dd
--   zeus_selftest_g0_kedja_400()        1a203a7acaf419da89be14648f3fc4a5 -> b604d8a0f4eeadd46faddfe5462aa2dd
-- Nya: zeus_plan_stopp_409(uuid), zeus_plan_tekniskt_stopp_409(uuid), zeus_plan_vantelage_409(uuid,uuid),
-- zeus_plan_arenden_409() och zeus_selftest_planstopp_409() (4 delar). Security definer, search_path public, pg_temp,
-- ingen API-roll. Ägare, ACL, security och search_path för de ersatta är oförändrade.
-- Kräver 253, 261, 273, 356, 363, 367 och 400 i drift. Kontrollen överst stoppar vid en annan källa innan något ändras.
-- Kvar att veta: (L1) hindret säger fortfarande "(356, ärende hos claude)" efter orsaken; ärendet ligger ändå hos zeus.
-- (L2) En reserv för skriva kräver ett godkännande i zeus_modell_godkannande, som i dag bara granskarprovet (373) skriver
-- för granska; utan det väntar ett kvotstopp till nästa dygn. (L3) Utreder 261 ett policystopp gäller 261/269:s
-- ordinarie väg, också dess ägarfråga om konto när ingen modell kan anropas.
-- Återställning: supabase/rollback/409_planstopp_reserv.sql. Prov: tests/db/planstopp_409.sh och .sql (slutprov 409 i
-- tests/db/selftest.sh) och tests/test_migration_409.py. Självtest: select * from zeus_selftest_planstopp_409();

-- ================================================================ kontroll överst, innan något ändras
do $kontroll409$
declare
  r record;
  v text;
begin
  if to_regprocedure('public.zeus_selftest_planstopp_409()') is not null then
    raise exception '409: redan installerad; ingenting ändrat.';
  end if;
  if to_regprocedure('public.zeus_plan_tekniskt_fel_400(uuid)') is null or to_regprocedure('public.zeus_plan_verifierarfel_400(uuid)') is null
     or to_regprocedure('public.zeus_arende_oppna(jsonb)') is null or to_regprocedure('public.zeus_installning(text)') is null
     or to_regprocedure('public.zeus_vaxel_implementerade()') is null or to_regclass('public.zeus_modell_godkannande') is null
     or to_regclass('public.zeus_model_prices_idag') is null or to_regclass('public.zeus_routing') is null
     or to_regclass('public.zeus_vaxel_log') is null or to_regclass('public.zeus_arende') is null then
    raise exception '409 kräver 253, 261, 273, 356, 363 och 400. Ingenting ändrat.';
  end if;
  for r in select * from (values
      ('public.zeus_plan_omforsok_356(uuid)', '0530a48b2a83a0a4dffb9762ceb924f3', true),
      ('public.zeus_nasta_plan_lagg(uuid,text)', '9146c01989a2a2ff639d33c24a365c74', true),
      ('public.zeus_byggplan_planera()', '2c54584a06859209526e56fe1aa4f5ed', true),
      ('public.zeus_selftest_g0_kedja_400()', '1a203a7acaf419da89be14648f3fc4a5', true)) x(fn, fore, secdef) loop
    v := md5(pg_get_functiondef(to_regprocedure(r.fn)));
    if v is distinct from r.fore then
      raise exception '409: okänd källa för % (md5 %). Ingenting ändrat.', r.fn, coalesce(v, 'saknas');
    end if;
    if (select coalesce(p.proacl::text, '') || '|' || pg_get_userbyid(p.proowner) || '|' || p.prosecdef::text
          from pg_proc p where p.oid = to_regprocedure(r.fn))
       is distinct from '{postgres=X/postgres}|postgres|' || r.secdef::text then
      raise exception '409: oväntad ägare, ACL eller security för %. Ingenting ändrat.', r.fn;
    end if;
  end loop;
  for r in select * from (values ('public.zeus_plan_stopp_409(uuid)'), ('public.zeus_plan_tekniskt_stopp_409(uuid)'),
                                  ('public.zeus_plan_vantelage_409(uuid,uuid)'), ('public.zeus_plan_arenden_409()')) x(fn) loop
    if to_regprocedure(r.fn) is not null then
      raise exception '409: % finns redan. Ingenting ändrat.', r.fn;
    end if;
  end loop;
end $kontroll409$;

-- ================================================================ 1. klassningen
-- Varför ett planeringsuppdrag stannade, eller null när det inte är 356:s stopp (inget formatfel). Bara uppdragets egna
-- rader: händelserna, felet och Växelns hopp efter uppdragets sista anrop som inte hoppades över.
create function public.zeus_plan_stopp_409(p_task uuid)
returns text language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  t agent_tasks;
  v_sista timestamptz;
  v_kvot boolean;
  v_anslutning boolean;
  v_ovriga boolean;
begin
  if p_task is null or not zeus_plan_formatfel_356(p_task) then
    return null;
  end if;
  if exists (select 1 from agent_events e where e.task_id = p_task and e.event_type = 'byggplan_forslag_nekat') then
    return 'nekat';
  end if;
  if zeus_plan_verifierarfel_400(p_task) then
    return 'verifierare';
  end if;
  select * into t from agent_tasks where id = p_task;
  if coalesce(t.error, '') ~ '^växeln HTTP 429' then
    return 'kvot';
  end if;
  select max(l.created_at) into v_sista from zeus_vaxel_log l where l.task_id = p_task and l.status <> 'hoppad';
  select coalesce(bool_or(l.fel = 'kvot'), false), coalesce(bool_or(l.fel = 'anslutning'), false),
         coalesce(bool_or(l.fel not in ('kvot', 'anslutning')), false)
    into v_kvot, v_anslutning, v_ovriga
    from zeus_vaxel_log l
   where l.task_id = p_task and l.status = 'hoppad' and (v_sista is null or l.created_at > v_sista);
  if coalesce(t.error, '') ~ '^växeln HTTP 409' then
    if v_kvot then
      return 'kvot';
    end if;
    if v_ovriga and not v_anslutning then
      return 'policy';
    end if;
  end if;
  return 'otillganglig';
end $$;

-- Kvot, otillgänglighet och policyspärr: inget nekat planförslag.
create function public.zeus_plan_tekniskt_stopp_409(p_task uuid)
returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(zeus_plan_stopp_409(p_task) in ('kvot', 'otillganglig', 'policy'), false)
$$;

-- ================================================================ 2. läget efter ett tekniskt stopp
-- Samma nycklar som 356:s läge (nekad, tillats, orsak, senaste_task, nekade_dygn, omforsok_dygn, max,
-- misslyckade_familjer), och stopp, blockerad, reserv och nasta_provning. Null när uppdraget inte hör till projektet
-- eller inte är ett tekniskt stopp.
create function public.zeus_plan_vantelage_409(p_projekt uuid, p_task uuid)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  v_max int := least(greatest(coalesce((zeus_installning('bygge.plan_omforsok_max') #>> '{}')::int, 3), 0), 5);
  v_mal text := '[TEXTLÄGE] [BYGGPLAN ' || p_projekt || ']%';
  t agent_tasks;
  v_stopp text;
  v_nekade int := 0;
  v_omf int := 0;
  v_forsta timestamptz;
  v_lev text;
  v_mod text;
  v_nekfam text[];
  v_reserv text;
  v_slut timestamptz;
  v_nasta timestamptz;
  v_tillats boolean;
  v_upprepade int := 0;
  v_orsak text;
  v_tid text;
begin
  select * into t from agent_tasks where id = p_task;
  if t.id is null or p_projekt is null or t.goal not like v_mal or not zeus_plan_tekniskt_stopp_409(p_task) then
    return null;
  end if;
  v_stopp := zeus_plan_stopp_409(p_task);
  select count(*) filter (where zeus_plan_formatfel_356(x.id)),
         count(*) filter (where exists (select 1 from agent_events e where e.task_id = x.id
                                          and e.event_type = 'byggplan_planering' and e.data ->> 'via' = 'omforsok_356')),
         min(x.created_at) filter (where exists (select 1 from agent_events e where e.task_id = x.id
                                                   and e.event_type = 'byggplan_planering' and e.data ->> 'via' = 'omforsok_356'))
    into v_nekade, v_omf, v_forsta
    from agent_tasks x where x.goal like v_mal and x.created_at > now() - interval '24 hours';
  -- Den spärrade modellen: uppdragets eget hopp för kvot eller anslutning, annars uppdragets eget senaste modellval.
  select l.provider, l.model into v_lev, v_mod from zeus_vaxel_log l
   where l.task_id = p_task and l.status = 'hoppad' and l.fel in ('kvot', 'anslutning')
   order by l.created_at desc, l.id desc limit 1;
  if v_lev is null then
    select e.data -> 'selected' ->> 'provider', e.data -> 'selected' ->> 'model' into v_lev, v_mod from agent_events e
     where e.task_id = p_task and e.event_type = 'modellval' and e.data -> 'selected' ->> 'provider' is not null
     order by e.created_at desc, e.id desc limit 1;
  end if;
  -- Familjer som fick ett planförslag nekat i projektet det senaste dygnet blir ingen reserv.
  select coalesce(array_agg(distinct l.provider order by l.provider), '{}') into v_nekfam
    from agent_tasks x join zeus_vaxel_log l on l.task_id = x.id and l.status = 'klar'
   where x.goal like v_mal and x.created_at > now() - interval '24 hours'
     and exists (select 1 from agent_events e where e.task_id = x.id and e.event_type = 'byggplan_forslag_nekat');
  -- Behörig reserv: 273:s kandidatvillkor för skriva (zeus_modellanslutning_kandidat), i uppdragets arbetsyta.
  select r.provider || '/' || r.model into v_reserv
    from zeus_routing r
    join zeus_modell_godkannande g on g.klass = 'skriva' and g.provider = r.provider and g.model = r.model and g.godkand
    join zeus_model_prices_idag mp on mp.provider = r.provider and mp.model = r.model and mp.aktiv
                                  and mp.sek_per_mtok_in is not null and mp.sek_per_mtok_out is not null
    join zeus_providers p on p.id = r.provider and p.aktiv
    join zeus_workspaces w on w.id = t.workspace_id and w.status = 'aktiv' and w.vaxel_pa
                          and r.provider = any (w.tillatna_leverantorer)
   where r.klass = 'skriva' and r.provider = any (zeus_vaxel_implementerade())
     and (r.provider, r.model) is distinct from (v_lev, v_mod)
     and not (r.provider = any (v_nekfam))
     and exists (select 1 from zeus_vaxel_log l where l.klass = 'skriva' and l.provider = r.provider and l.model = r.model
                   and l.status = 'klar' and l.kostnad_sek is not null and l.tokens_out > 0)
   order by r.ordning, r.provider, r.model
   limit 1;
  -- Tekniska stopp (kvot, otillgänglig) i rad: projektets senaste planeringsuppdrag (de senaste sju dygnen) efter det
  -- senaste som inte var ett sådant stopp (ett planförslag, ett nekat förslag, en policyspärr, verifieraren, ett
  -- uppdrag som pågår). Ett omtag med samma familj efter återställd ram skiljer en dygnsram från saldo, krediter eller
  -- fakturering (som Växeln också klassar som kvot): stoppas också omtaget utreder Zeus (ärendet klass arbete), och
  -- omprövningen glesas ut för otillgänglighet; nästa omprövning finns alltid.
  select count(*) into v_upprepade from agent_tasks x
   where x.goal like v_mal and x.created_at > now() - interval '7 days'
     and x.created_at > coalesce((select max(y.created_at) from agent_tasks y
                                   where y.goal like v_mal and y.created_at > now() - interval '7 days'
                                     and coalesce(zeus_plan_stopp_409(y.id), '-') not in ('kvot', 'otillganglig')),
                                 '-infinity'::timestamptz)
     and zeus_plan_stopp_409(x.id) in ('kvot', 'otillganglig');
  v_slut := coalesce(t.completed_at, t.felko_at, t.created_at);
  v_nasta := case
    when v_stopp = 'kvot' and coalesce(t.error, '') !~ '^växeln HTTP 429'
      then (date_trunc('day', v_slut at time zone 'Europe/Stockholm') + interval '1 day') at time zone 'Europe/Stockholm'
    when v_stopp in ('kvot', 'otillganglig') and v_upprepade >= 2 then v_slut + interval '6 hours'
    when v_stopp in ('kvot', 'otillganglig') then v_slut + interval '1 hour'
  end;
  if v_omf >= v_max and v_nasta is not null then
    v_nasta := greatest(v_nasta, v_forsta + interval '24 hours');
  end if;
  v_tillats := v_omf < v_max and (v_reserv is not null or (v_nasta is not null and now() >= v_nasta));
  v_tid := to_char(v_nasta at time zone 'Europe/Stockholm', 'YYYY-MM-DD HH24:MI') || ' svensk tid';
  v_orsak := case
    when v_tillats then null
    when v_omf >= v_max then
      'tekniskt vänteläge: ' || v_omf || ' av högst ' || v_max || ' omförsök har gjorts det senaste dygnet'
      || coalesce('; nästa omprövning ' || v_tid, '; Zeus utreder')
    when v_upprepade >= 2 then
      'tekniskt stopp (upprepat): ' || v_upprepade || ' planeringsuppdrag i rad stoppades av kvot eller otillgänglighet '
      || 'utan planförslag (senast ' || p_task || ', ' || coalesce(v_lev || '/' || v_mod, 'modellen') || '), också efter '
      || 'omtag, och ingen behörig reserv finns i klassen skriva; Zeus utreder; nästa omprövning ' || v_tid
    when v_stopp = 'kvot' then
      'tekniskt vänteläge (kvot): ' || coalesce(v_lev || '/' || v_mod, 'modellen') || ' nådde sin kvot eller dygnsram i '
      || 'planeringsuppdraget ' || p_task || ', och ingen behörig reserv finns i klassen skriva; nästa omprövning ' || v_tid
    when v_stopp = 'otillganglig' then
      'tekniskt vänteläge (otillgänglig): ' || coalesce(v_lev || '/' || v_mod, 'leverantören') || ' gick inte att anropa i '
      || 'planeringsuppdraget ' || p_task || ' (' || left(coalesce(t.error, 'okänt fel'), 80) || '), och ingen behörig reserv '
      || 'finns i klassen skriva; nästa omprövning ' || v_tid
    else
      'tekniskt stopp (policyspärr): Växeln godtog ingen modell i klassen skriva för planeringsuppdraget ' || p_task
      || ', och ingen behörig reserv finns; Zeus utreder'
  end;
  return jsonb_build_object('nekad', true, 'tillats', v_tillats, 'orsak', v_orsak, 'senaste_task', p_task,
                            'nekade_dygn', v_nekade, 'omforsok_dygn', v_omf, 'max', v_max,
                            'misslyckade_familjer', '[]'::jsonb, 'stopp', v_stopp,
                            'blockerad', case when v_lev is not null and v_mod is not null then v_lev || '/' || v_mod end,
                            'reserv', v_reserv, 'nasta_provning', v_nasta, 'upprepade', v_upprepade,
                            'migration', '409');
end $$;

-- ================================================================ 3. ärendet hos zeus
-- Öppna ärenden byggplan356:<projekt> i aktiva projekt vars läge är ett tekniskt stopp (kvot, otillgänglig, policy,
-- verifieraren) ligger hos zeus. Ett vänteläge med känd omprövning, eller ett omförsök som redan får läggas, återhämtas
-- av planeringen själv (klass info: ingen utredning, ingen fråga); ett stopp utan tidsgräns, också ett upprepat
-- kvotstopp, utreds av Zeus (klass arbete, 261). Ett nekat förslag i ett ärende som 409 har lagt hos zeus (händelsen
-- byggplan_tekniskt_stopp_409 för ärendet) ger 356:s ärende hos claude igen.
-- Ett ärende som utreds (pagar) rörs inte. Högst 20 per körning. Returnerar antalet ändrade ärenden.
create function public.zeus_plan_arenden_409()
returns int language plpgsql security definer set search_path = public, pg_temp as $$
declare
  r record;
  v jsonb;
  v_stopp text;
  v_klass text;
  v_ansvarig text;
  v_rubrik text;
  v_atgard text;
  v_tid text;
  n int := 0;
begin
  for r in
    select a.id, a.project_id, a.rubrik, a.ansvarig, bp.name from zeus_arende a join board_projects bp on bp.id = a.project_id
     where a.kalla = 'byggplan_omforsok' and a.status = 'oppen' and a.signatur = 'byggplan356:' || a.project_id
       -- Ett projekt som inte är aktivt planeras inte (356:s hinder); dess ärende står kvar som det är.
       and bp.status = 'aktiv' and bp.phase not in ('Pausat', 'Avvecklat') and not zeus_projekt_pausar(bp.id)
     order by a.skapad_at, a.id
     limit 20
  loop
    v := zeus_plan_omforsok_356(r.project_id);
    v_stopp := v ->> 'stopp';
    continue when not coalesce((v ->> 'nekad')::boolean, false) or v_stopp is null;
    if v_stopp = 'nekat' then
      -- Ett faktiskt nekat planförslag efter ett tekniskt stopp: ärendet som 409 lade hos zeus får tillbaka 356:s
      -- ansvarig, klass, rubrik och nästa åtgärd (samma texter som zeus_plan_arende_356). Andra ärenden rörs inte.
      continue when r.ansvarig <> 'zeus' or not exists (
        select 1 from agent_events e where e.event_type = 'byggplan_tekniskt_stopp_409' and e.data ->> 'arende' = r.id::text
           and coalesce(e.data ->> 'ansvarig', 'zeus') = 'zeus');
      v_ansvarig := 'claude';
      v_klass := 'arbete';
      v_rubrik := left('Planeringen för ' || coalesce(r.name, 'projektet') || ' står still: planförslaget nekades', 200);
      v_atgard := 'Ge planeringen en modell med ett godtaget planförslag (Växeln kan låsa en modell per uppdrag bara för '
        || 'utredningar och byggordrar), eller rätta planeringsmålet. Projektet planeras igen när 356:s villkor håller. '
        || 'Timplaneringen stänger ärendet (lost) när projektet har ett planförslag eller en godkänd plan efter ett lyckat '
        || 'försök. Stängs det före dess öppnas det inte igen för samma nekade uppdrag, bara vid ett nytt nekande. '
        || 'Ingen fråga till ägaren.';
    else
      continue when v_stopp not in ('kvot', 'otillganglig', 'policy', 'verifierare');
      v_ansvarig := 'zeus';
      v_tid := to_char((v ->> 'nasta_provning')::timestamptz at time zone 'Europe/Stockholm', 'YYYY-MM-DD HH24:MI');
      -- Ett upprepat stopp utreds (klass arbete) också när omprövningstiden är känd eller har passerats.
      v_klass := case when coalesce((v ->> 'upprepade')::int, 0) >= 2 then 'arbete'
                      when coalesce((v ->> 'tillats')::boolean, false) or v_tid is not null then 'info' else 'arbete' end;
      v_rubrik := left('Planeringen för ' || coalesce(r.name, 'projektet') || ' har ett tekniskt stopp hos Zeus ('
                       || case v_stopp when 'kvot' then 'kvot' when 'otillganglig' then 'otillgänglig leverantör'
                                       when 'policy' then 'policyspärr' else 'verifieraren' end || ')', 200);
      v_atgard := left(case
        when coalesce((v ->> 'upprepade')::int, 0) >= 2 then
          'Tekniskt stopp (409): ' || coalesce(v ->> 'orsak', 'upprepat tekniskt stopp; ett nytt omtag får läggas')
          || '. Zeus utreder ärendet (261) i samma projekt'
          || coalesce('; planeringen prövar igen ' || v_tid || ' svensk tid', '') || '.'
        when coalesce((v ->> 'tillats')::boolean, false) then
          'Zeus planerar om själv (409) i samma projekt och ärende'
          || coalesce(' med den behöriga reserven ' || (v ->> 'reserv'), ' när ramen har återställts')
          || '. Ärendet stängs när projektet har ett planförslag.'
        when v_tid is not null then
          'Tekniskt vänteläge (409): ' || coalesce(v ->> 'orsak', 'inget nytt planförsök ännu')
          || '. Planeringen prövar igen ' || v_tid || ' svensk tid och stänger ärendet när projektet har ett planförslag.'
        else
          'Tekniskt stopp (409): ' || coalesce(v ->> 'orsak', 'inget nytt planförsök kan läggas')
          || '. Zeus utreder ärendet (261) i samma projekt; planeringen prövar igen när en behörig modell finns.'
        end || ' Ingen fråga till ägaren och ingen överlämning till Claude eller Codex.', 1000);
    end if;
    update zeus_arende
       set ansvarig = v_ansvarig, klass = v_klass, rubrik = v_rubrik, nasta_atgard = v_atgard, underlag = v, uppdaterad_at = now()
     where id = r.id and status = 'oppen'
       and (ansvarig, klass, rubrik, nasta_atgard) is distinct from (v_ansvarig, v_klass, v_rubrik, v_atgard);
    if found then
      n := n + 1;
      insert into agent_events (task_id, event_type, data)
      values ((v ->> 'senaste_task')::uuid, 'byggplan_tekniskt_stopp_409',
              jsonb_build_object('arende', r.id, 'project_id', r.project_id, 'ansvarig', v_ansvarig, 'klass', v_klass, 'lage', v));
    else
      -- Samma synliga läge: underlaget hålls ändå aktuellt (till exempel omforsok_dygn eller senaste_task), utan
      -- händelse och utan att räkna som ändring.
      update zeus_arende set underlag = v
       where id = r.id and status = 'oppen' and underlag is distinct from v;
    end if;
  end loop;
  return n;
end $$;

-- ================================================================ 4. de ersatta funktionerna (exakta textersättningar)
do $ersatt409$
declare
  f regprocedure;
  fore text;
  efter text;
  -- zeus_plan_omforsok_356: ett tekniskt stopp räknas av 409, och räknas inte som nekat i 356:s familjer och krav.
  o_gammal1 constant text := $g$    return jsonb_build_object('nekad', false, 'tillats', true, 'max', v_max);
  end if;
$g$;
  o_ny1 constant text := $n$    return jsonb_build_object('nekad', false, 'tillats', true, 'max', v_max);
  end if;
  -- 409: kvot, otillgänglighet och policyspärr är inget nekat planförslag; läget räknas ur projektets och uppdragets
  -- egna rader, aldrig ur Växelns färskaste rankning i arbetsytan.
  if zeus_plan_tekniskt_stopp_409(v_senaste) then
    return zeus_plan_vantelage_409(p_projekt, v_senaste);
  end if;
$n$;
  o_gammal2 constant text := $g$and not zeus_plan_verifierarfel_400(t.id)$g$;
  o_ny2 constant text := $n$and not zeus_plan_verifierarfel_400(t.id) and not zeus_plan_tekniskt_stopp_409(t.id)$n$;
  o_gammal3 constant text := $g$                            'val_belagt', v_belagt);$g$;
  o_ny3 constant text := $n$                            'val_belagt', v_belagt, 'stopp', zeus_plan_stopp_409(v_senaste));  -- 409$n$;
  -- zeus_nasta_plan_lagg: stycket efter ett tekniskt stopp (prefixet "Omförsök (356): " står kvar för 367).
  l_gammal constant text := $g$    v_mal := v_mal || E'\n\nOmförsök (356): förra planförslaget för projektet nekades ('
             || left(coalesce(v_nekat, 'okänd orsak'), 200) || '). Avsluta svaret med planen i ett enda JSON-block '
             || 'mellan ```json och ``` enligt formatet ovan. En sammanfattning utan blocket nekas igen.';$g$;
  l_ny constant text := $n$    if v356 ->> 'stopp' in ('kvot', 'otillganglig', 'policy', 'verifierare') then  -- 409
      v_mal := v_mal || E'\n\nOmförsök (356): förra planeringsuppdraget för projektet stoppades av ett tekniskt fel ('
               || (v356 ->> 'stopp') || ', 409); inget planförslag underkändes. Avsluta svaret med planen i ett enda '
               || 'JSON-block mellan ```json och ``` enligt formatet ovan.';
    else
    v_mal := v_mal || E'\n\nOmförsök (356): förra planförslaget för projektet nekades ('
             || left(coalesce(v_nekat, 'okänd orsak'), 200) || '). Avsluta svaret med planen i ett enda JSON-block '
             || 'mellan ```json och ``` enligt formatet ovan. En sammanfattning utan blocket nekas igen.';
    end if;$n$;
  -- zeus_byggplan_planera: ärendena för tekniska stopp läggs hos zeus i samma 356-del (ett fel där är 356:s felväg).
  p_gammal constant text := $g$      perform zeus_plan_arende_356(r.id, zeus_plan_omforsok_356(r.id), null);
    end loop;
$g$;
  p_ny constant text := $n$      perform zeus_plan_arende_356(r.id, zeus_plan_omforsok_356(r.id), null);
    end loop;
    perform zeus_plan_arenden_409();  -- 409: ett tekniskt stopp ligger hos zeus
$n$;
begin
  f := 'public.zeus_plan_omforsok_356(uuid)'::regprocedure;
  fore := pg_get_functiondef(f);
  if (length(fore) - length(replace(fore, o_gammal1, ''))) / length(o_gammal1) <> 1
     or (length(fore) - length(replace(fore, o_gammal2, ''))) / length(o_gammal2) <> 2
     or (length(fore) - length(replace(fore, o_gammal3, ''))) / length(o_gammal3) <> 1 then
    raise exception '409: 356:s läge har inte de väntade raderna';
  end if;
  efter := replace(replace(replace(fore, o_gammal1, o_ny1), o_gammal2, o_ny2), o_gammal3, o_ny3);
  execute efter;
  if md5(pg_get_functiondef(f)) is distinct from 'aa78a356371fe2c50a39de2ef61488de' then
    raise exception '409: oväntad zeus_plan_omforsok_356 efter ändring (md5 %)', md5(pg_get_functiondef(f));
  end if;

  f := 'public.zeus_nasta_plan_lagg(uuid,text)'::regprocedure;
  fore := pg_get_functiondef(f);
  if (length(fore) - length(replace(fore, l_gammal, ''))) / length(l_gammal) <> 1 then
    raise exception '409: omförsökets stycke finns inte exakt en gång';
  end if;
  execute replace(fore, l_gammal, l_ny);
  if md5(pg_get_functiondef(f)) is distinct from 'f8440cef727c817ee97527c84208e5de' then
    raise exception '409: oväntad zeus_nasta_plan_lagg efter ändring (md5 %)', md5(pg_get_functiondef(f));
  end if;

  f := 'public.zeus_byggplan_planera()'::regprocedure;
  fore := pg_get_functiondef(f);
  if (length(fore) - length(replace(fore, p_gammal, ''))) / length(p_gammal) <> 1 then
    raise exception '409: timplaneringens ärendeslinga finns inte exakt en gång';
  end if;
  execute replace(fore, p_gammal, p_ny);
  if md5(pg_get_functiondef(f)) is distinct from '53b6561d56b6155df1ec24c6b43f94dd' then
    raise exception '409: oväntad zeus_byggplan_planera efter ändring (md5 %)', md5(pg_get_functiondef(f));
  end if;

  -- 400:s självtest: 409:s md5 för de två funktioner det vaktar och som 409 ersätter (kommentaren och kontrollen).
  f := 'public.zeus_selftest_g0_kedja_400()'::regprocedure;
  fore := pg_get_functiondef(f);
  if (length(fore) - length(replace(fore, '0530a48b2a83a0a4dffb9762ceb924f3', ''))) / 32 <> 2
     or (length(fore) - length(replace(fore, '2c54584a06859209526e56fe1aa4f5ed', ''))) / 32 <> 2 then
    raise exception '409: 400:s självtest har inte de väntade md5-värdena';
  end if;
  execute replace(replace(fore, '0530a48b2a83a0a4dffb9762ceb924f3', 'aa78a356371fe2c50a39de2ef61488de'),
                  '2c54584a06859209526e56fe1aa4f5ed', '53b6561d56b6155df1ec24c6b43f94dd');
  if md5(pg_get_functiondef(f)) is distinct from 'b604d8a0f4eeadd46faddfe5462aa2dd' then
    raise exception '409: oväntat zeus_selftest_g0_kedja_400 efter ändring (md5 %)', md5(pg_get_functiondef(f));
  end if;
end $ersatt409$;

-- ================================================================ självtestet (läser bara schemat; inga rader)
create function public.zeus_selftest_planstopp_409()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  return query select '1. källor'::text,
    md5(pg_get_functiondef('public.zeus_plan_omforsok_356(uuid)'::regprocedure)) = 'aa78a356371fe2c50a39de2ef61488de'
    and md5(pg_get_functiondef('public.zeus_nasta_plan_lagg(uuid,text)'::regprocedure)) = 'f8440cef727c817ee97527c84208e5de'
    and md5(pg_get_functiondef('public.zeus_byggplan_planera()'::regprocedure)) = '53b6561d56b6155df1ec24c6b43f94dd'
    and md5(pg_get_functiondef('public.zeus_selftest_g0_kedja_400()'::regprocedure)) = 'b604d8a0f4eeadd46faddfe5462aa2dd',
    'de fyra ersatta funktionerna har 409:s källa';
  return query select '2. rättigheter'::text,
    (select bool_and(coalesce(p.proacl::text, '') = '{postgres=X/postgres}' and p.prosecdef
                     and pg_get_userbyid(p.proowner) = 'postgres'
                     and array_to_string(p.proconfig, ',') = 'search_path=public, pg_temp')
       from pg_proc p join pg_namespace s on s.oid = p.pronamespace
      where s.nspname = 'public' and p.proname like 'zeus\_%\_409')
    and (select count(*) from pg_proc p join pg_namespace s on s.oid = p.pronamespace
          where s.nspname = 'public' and p.proname like 'zeus\_%\_409') = 5,
    'fem funktioner, security definer, ingen API-roll';
  return query select '3. utan rader'::text,
    zeus_plan_stopp_409(null) is null and not zeus_plan_tekniskt_stopp_409(null)
    and zeus_plan_vantelage_409(null, null) is null
    and zeus_plan_stopp_409('00000000-0000-0000-0000-000000000409'::uuid) is null,
    'ett okänt uppdrag är inget stopp och har inget läge';
  return query select '4. 400:s självtest'::text,
    coalesce((select bool_and(x.ok) from zeus_selftest_g0_kedja_400() x), false),
    '400:s självtest är grönt med 409:s källor';
end $$;

do $ratt409$
declare
  f text;
begin
  foreach f in array array['zeus_plan_stopp_409(uuid)', 'zeus_plan_tekniskt_stopp_409(uuid)',
                           'zeus_plan_vantelage_409(uuid,uuid)', 'zeus_plan_arenden_409()', 'zeus_selftest_planstopp_409()'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated, service_role', f);
  end loop;
end $ratt409$;
