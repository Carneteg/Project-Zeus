-- 353: fler modellfamiljer i klassen skriva (Tobias 2026-11-24: "ja, bygg båda rättningarna"). xiaomi_mimo/mimo-v2.6-pro
-- läggs i skriva direkt före gpt-6-luna, utredningarnas modellval (279) fördelas mellan familjerna i stället för att alltid
-- ta den billigaste, och 335:s startväg provar den väg först som provades för längst sedan. Tobias 2026-11-25 cirka 10:35
-- CET: "353, mimo skall få skriva och kontrollprov upp till 1 kr". 335:s kostnadstak för kontrollprov höjs från 0,05 kr
-- till 1,00 kr i värsta fall per arbetsyta och rullande dygn (samma enhet som 335; antalet prov styrs som förut av
-- kvitto.startvag_335_per_dygn, standard 2, 0-6).
-- [C-listad: modellroutning. Kräver Tobias eget ja i DRIFT_JA.json innan drift.]
--
-- Underlag: SELECT i drift 2026-11-24 (senaste 7 dygnen, zeus_vaxel_log och agent_events modellval). Ungefär 95 % av
-- modellvalen är klass skriva, alla i arbetsytan zeus, och 518 av 601 rankningar i skriva var olåsta. I skriva står bara
-- anthropic, mistral, deepseek och openai (luna; 336 tog bort gpt-6.1-sol, inga hopp för sol efter 2026-11-20). Växeln
-- rankar de olåsta valen efter verifierat kvitto och sedan förväntad kostnad, så att gemini_aistudio, moonshot,
-- xiaomi_mimo och gemini_vertex_eu aldrig väljs i skriva beror i första hand på att de inte står i routningen där; de
-- syns bara som policy_lock_excludes_candidate i koda-liten och koda-stor. De låsta valen i skriva (83) kommer från
-- utredningar: zeus_utredning_valj_modell tar alltid den billigaste modellen med färskt skriva-kvitto (20 utredningar på
-- 7 dygn: deepseek 11, mistral 5, luna 4).
--
-- Vad en familj behöver för att väljas i skriva: en rad i zeus_routing för skriva, aktivt pris (inte abonnemang),
-- implementerad och aktiv leverantör, en nyckel i status fungerar i zeus, verktyg (266:s lista; bara OpenAI begränsas),
-- en öppen anslutning (inget kort i annat läge än available), och för att rankas före de obekräftade ett färskt kvitto
-- (ett klart skriva-anrop i zeus under gällande nyckel, senaste 24 timmarna). Kvittot ges av riktig trafik eller av 335:s
-- kontrollprov, som bara läggs inom 335:s tak: högst två prov (kvitto.startvag_335_per_dygn) och, före 353, 0,05 kr i
-- värsta fall per arbetsyta och rullande dygn; efter 353 1,00 kr (Tobias 2026-11-25).
-- Läget i drift: alla fyra familjerna har nyckel (fungerar), pris och verktyg. Kontrollprovets värsta fall (335:s formel,
-- tre försök med 1 000 tokens in och 1 000 ut): mimo-v2.6-pro 0,043 kr, gemini_vertex_eu/gemini-3.5-flash-lite 0,102 kr,
-- gemini_aistudio/gemini-3.8-flash 0,149 kr, gemini_vertex_eu/gemini-3.8-flash 0,163 kr och moonshot/kimi-k3 0,594 kr.
-- Med taket 0,05 kr rymdes bara MiMo. Med 1,00 kr ryms alla fem, men 353 lägger bara MiMo i skriva (Tobias beslut gäller
-- MiMo); Gemini, Vertex och Kimi står inte i skriva och provas därför inte av 335 (startvägen provar bara skrivas vägar).
--
-- Kostnadstaket 1,00 kr (Tobias 2026-11-25), värsta fall per dygn med skriva efter 353 (sonnet 0,396 kr, mistral-small
-- 0,0272 kr, deepseek-flash 0,0495 kr, mimo 0,0431 kr, luna 0,0198 kr; dagens priser):
--   - Genom 335: högst 1,00 kr per arbetsyta och rullande dygn (cronjobbet kör bara arbetsytan zeus). Med dagens vägar nås
--     det inte: med standardtalet 2 prov högst 0,4455 kr (sonnet och deepseek), med inställningens högsta tal 6 alla fem
--     vägarna, 0,5356 kr. Före 353 var motsvarande 0,05 kr (två av de billiga vägarna).
--   - Utanför taket (273:s regel, oförändrad): ett 335-kort i quota provas av 273 upp till tre gånger per dygn och kort,
--     alltså högst kortets värsta fall per dygn, med dagens vägar högst 0,5356 kr om alla fem korten stod i quota samtidigt.
--   - Sammanlagt högst cirka 1,07 kr per dygn med dagens vägar (0,5356 + 0,5356), och högst 1,00 kr plus summan av
--     korten i quota om fler vägar läggs i skriva.
--   Ny effekt i drift: claude-sonnet-5-5 (0,396 kr), som står först i skriva, blir en kandidat för 335:s kontrollprov när
--   den saknar ett färskt skriva-kvitto och inte har haft trafik i skriva det senaste dygnet; ingen annan väg i skriva
--   kostar mer än 0,05 kr. Vägar över 1,00 kr (claude-fable-5-1 och gpt-6-astra, 1,98 kr) provas aldrig av 335.
--
-- Ändringar (bara data och funktioner; Växelns kod ändras inte):
--   1. zeus_routing: xiaomi_mimo/mimo-v2.6-pro i skriva på lunas plats, luna ett steg ned (sist som 336 kräver). MiMo har
--      ingen anslutning i zeus och inget kvitto; 335:s startväg lägger dess kontrollprov (cron hh:41, inom taket). Medan
--      kortet väntar (ready_to_probe) nekar databasen riktiga reservationer för MiMo
--      (zeus_modellanslutning_reserve_guard); efter ett klart prov rankas MiMo efter kostnad, mellan mistral och deepseek.
--      Innan kortet finns (tills startvägen har plats i dygnstaket) kan Växeln välja MiMo bara som obekräftad reserv när
--      alla verifierade skrivmodeller är uteslutna (Växelns regel unverified_first_call; att stänga den kräver Växelns kod).
--   2. zeus_utredning_valj_modell: samma kandidater som 279, utom en modell vars senaste skriva-anrop i zeus föll utan ett
--      klart efter (Växelns unacknowledged_recent_failure; ett lås till den gav inget anrop). Inom samma nivå bildar
--      kandidaterna som kostar högst tre gånger den billigaste och har minst den billigastes godkännandegrad en pool, och
--      i poolen går den familj först som har fått minst utredningar de senaste sju dygnen. Inget kvitto- eller
--      kostnadskrav sänks; en dyrare modell utanför poolen (till exempel Sonnet) väljs som förut bara när poolen är tom.
--      Händelsen i agent_events behåller version objective-db-routing-1 (Kommandobryggans fördelningsvy) och får
--      'fordelning': '353'.
--   3. zeus_kvitto_startvag_skriva_335: kandidaterna provas i ordning efter senaste startprov i arbetsytan (aldrig provad
--      först), sedan routningens ordning. Villkoren och kön är 335:s; kostnadstaket är 1,00 kr (punkt 6). Utan detta skulle
--      dygnets prov (två enligt kvitto.startvag_335_per_dygn) alltid gå till de första vägarna i routningen och MiMo, näst
--      sist, nästan aldrig provas.
--   4. 225:s och 241:s självtester godtar mimo i skriva (sju rader för deepseek och mimo; i skriva står deepseek och mimo
--      före luna). 335:s självtest (348:s version) godtar 353:s val.
--   5. Nytt självtest zeus_selftest_routning_skriva_353 (8 delar; skriver bara i block som rullas tillbaka).
--   6. 335:s kostnadstak 0,05 kr -> 1,00 kr (Tobias 2026-11-25): zeus_kvitto_startvag_kandidater_335 (ingen väg vars
--      värsta fall ensamt är över taket), zeus_kvitto_startvag_skriva_335 (dygnets summa) och
--      zeus_utredning_kontrollprov_hinder_335 (texten och åtgärden manuellt för en för dyr väg) får 1,00 i stället för
--      0,05; inget annat i dem ändras. Beskrivningen av kvitto.startvag_335_per_dygn säger 1,00 kr. 335:s självtest
--      (353:s version) prövar taket 1,00 kr, och dess dyra fixturväg är claude-fable-5-1 (1,98 kr) i stället för sonnet,
--      som nu ryms i taket.
--
-- Kräver: 225, 241, 266, 273, 279, 295, 335, 336 och 348 (i drift). Oberoende av 349 och 350.
-- Självtest: zeus_selftest_routning_skriva_353 (8/8), zeus_selftest_nya_leverantorer_225 (7/7),
-- zeus_selftest_utan_sparr_241 (7/7), zeus_selftest_kontrollprov_335 (18/18) och zeus_selftest_routning_skriva_336 (6/6).
-- Prov: tests/db/routning_skriva_353.sh (i tests/db/selftest.sh) och tests/test_migration_353.py.
-- Återställning: supabase/rollback/353_routning_skriva_fordelning.sql.
-- Kör: select * from zeus_selftest_routning_skriva_353();

-- ================================================================ 1. källkontroll
do $kalla353$
declare f record; nmimo int; nluna int; sist text; fore_mimo text;
begin
  if to_regclass('public.zeus_routing') is null or to_regclass('public.zeus_model_prices_idag') is null
     or to_regclass('public.zeus_sjalvandring') is null or to_regclass('public.zeus_utredning') is null
     or to_regprocedure('public.zeus_modell_ranking(text,text,boolean)') is null
     or to_regprocedure('public.zeus_utredning_verktygskompatibel(text,text)') is null
     or to_regprocedure('public.zeus_utredning_anropbar(text,text)') is null
     or to_regprocedure('public.zeus_kvitto_startvag_kandidater_335(text)') is null
     or to_regprocedure('public.zeus_selftest_routning_skriva_336()') is null then
    raise exception 'zeus_spärr: 353 kräver 225, 241, 266, 279, 335, 336 och 348; ingenting ändrat';
  end if;
  -- md5(pg_get_functiondef) är driftens (före 353) eller redan 353:s; ägare postgres, ACL {postgres=X/postgres},
  -- search_path=public, volatile och samma security som i drift.
  for f in select * from (values
      ('public.zeus_utredning_valj_modell(jsonb)', array['2002c322a7577c6372dd71b0d6f410a5', '40edda47aa8c62bde1ebf27d6b9f80d1'], true, 'v'),
      ('public.zeus_kvitto_startvag_skriva_335(text)', array['8c267b62e7eb8c80936852d1848b1770', '2751a54cfc286a9d91fbc9bcd0551f9d'], true, 'v'),
      ('public.zeus_selftest_nya_leverantorer_225()', array['bba5ed7c425043ad5693cd8a874e6a36', '927abb06a85a37671c1af67f0b9e968a'], false, 'v'),
      ('public.zeus_selftest_utan_sparr_241()', array['4553b1388d5e32aa406a69ee4cdb2d91', 'e058f0f56c4d45bc7dc337c37102b61e'], false, 'v'),
      ('public.zeus_selftest_kontrollprov_335()', array['0d16e12c09235f71d305d3a69e3fc724', 'f2360777e7e864c24a3df4f3a4d88d5c'], true, 'v'),
      -- 335:s kostnadstak (Tobias 2026-11-25): 335:s källor, lika i drift (335:s efterkontroll), eller redan 353:s.
      ('public.zeus_kvitto_startvag_kandidater_335(text)', array['d4df3f2a2105385a74b9c3369fbfe79c', 'f2eb120a49d7db56046993c70e3fb841'], true, 's'),
      ('public.zeus_utredning_kontrollprov_hinder_335(jsonb)', array['676f13a02ec591f453559281286b1573', 'eb61004a2594eeeab8d9897b57439da5'], true, 's')
    ) as v(signatur, md5er, definer, vol)
  loop
    if not exists (select 1 from pg_proc p
                    where p.oid = to_regprocedure(f.signatur)
                      and md5(pg_get_functiondef(p.oid)) = any(f.md5er)
                      and p.proacl::text = '{postgres=X/postgres}' and p.prosecdef = f.definer
                      and pg_get_userbyid(p.proowner) = 'postgres'
                      and p.proconfig = array['search_path=public'] and p.provolatile = f.vol) then
      raise exception 'zeus_spärr: 353: % har en okänd definition eller behörighet; ingenting ändrat', f.signatur;
    end if;
  end loop;
  if not exists (select 1 from zeus_model_prices_idag where provider = 'xiaomi_mimo' and model = 'mimo-v2.6-pro' and aktiv
                   and sek_per_mtok_in is not null and sek_per_mtok_out is not null)
     or not zeus_utredning_verktygskompatibel('xiaomi_mimo', 'mimo-v2.6-pro')
     or not ('xiaomi_mimo' = any(zeus_vaxel_implementerade())) then
    raise exception 'zeus_spärr: 353: mimo-v2.6-pro saknar aktivt pris, adapter eller verktyg; ingenting ändrat';
  end if;
  if (select 3 * (1000 * sek_per_mtok_in + 1000 * sek_per_mtok_out) / 1000000 from zeus_model_prices_idag
       where provider = 'xiaomi_mimo' and model = 'mimo-v2.6-pro') > 1.00 then
    raise exception 'zeus_spärr: 353: mimos kontrollprov ryms inte i 335:s tak 1,00 kr; ingenting ändrat';
  end if;
  select count(*) filter (where provider = 'xiaomi_mimo' and model = 'mimo-v2.6-pro'),
         count(*) filter (where provider = 'openai' and model = 'gpt-6-luna')
    into nmimo, nluna from zeus_routing where klass = 'skriva';
  select provider || '/' || model into sist from zeus_routing where klass = 'skriva' order by ordning desc limit 1;
  select provider || '/' || model into fore_mimo from zeus_routing where klass = 'skriva' order by ordning desc offset 1 limit 1;
  if nluna <> 1 or sist is distinct from 'openai/gpt-6-luna' then
    raise exception 'zeus_spärr: 353: gpt-6-luna står inte sist i skriva exakt en gång (336); ingenting ändrat';
  end if;
  if nmimo > 1 or nmimo = 1 and fore_mimo is distinct from 'xiaomi_mimo/mimo-v2.6-pro' then
    raise exception 'zeus_spärr: 353: mimo står % gånger i skriva, eller inte direkt före luna; ingenting ändrat', nmimo;
  end if;
end $kalla353$;

-- ================================================================ 2. mimo i skriva, direkt före luna
-- luna flyttas ett steg (den står sist, så platsen efter är ledig), och mimo tar lunas plats. Bara om mimo saknas.
do $routning353$
declare v_luna int;
begin
  if not exists (select 1 from zeus_routing where klass = 'skriva' and provider = 'xiaomi_mimo' and model = 'mimo-v2.6-pro') then
    select ordning into v_luna from zeus_routing where klass = 'skriva' and provider = 'openai' and model = 'gpt-6-luna';
    update zeus_routing set ordning = v_luna + 1 where klass = 'skriva' and provider = 'openai' and model = 'gpt-6-luna';
    insert into zeus_routing (klass, ordning, provider, model) values ('skriva', v_luna, 'xiaomi_mimo', 'mimo-v2.6-pro');
  end if;
end $routning353$;

-- ================================================================ 3. utredningarnas val (279) med fördelning
CREATE OR REPLACE FUNCTION public.zeus_utredning_valj_modell(p_inblandade jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_lev text[]:=array(select jsonb_array_elements_text(coalesce(p_inblandade->'leverantorer','[]'::jsonb)));
  v_mod text[]:=array(select jsonb_array_elements_text(coalesce(p_inblandade->'modeller','[]'::jsonb)));
  candidates jsonb; chosen jsonb;
begin
  -- 353: samma kandidater som 279 (279:s rankning, färskt skriva-kvitto i zeus under gällande nyckel, 266:s
  -- anropbarhet, ingen inblandad modell), utom en modell vars senaste skriva-anrop i zeus under gällande nyckel föll
  -- utan ett klart anrop efter (Växelns unacknowledged_recent_failure; ett fel före transporten räknas inte). Ett lås
  -- till en sådan modell ger inget anrop. Fördelning inom samma nivå (inblandad familj eller inte): kandidaterna som
  -- kostar högst tre gånger den billigaste och har minst den billigastes godkännandegrad bildar en pool, och i poolen
  -- går den familj först som har fått minst utredningar de senaste sju dygnen. Sedan kostnad, last och samma neutrala
  -- avgörare som 279. Utanför poolen gäller 279:s ordning.
  with c as (
    select distinct on(r.provider,r.model) r.provider,r.model,r.expected_cost_sek,r.active,
        proof.id as receipt_id,proof.created_at as receipt_at,r.approved,r.rejected,r.acceptance_probability,
        not(r.provider<>all(v_lev)) as relaxed,proof.workspace_id,proof.key_set_at
      from unnest(array['skriva','granska','sammanfatta','klassa']) k
      cross join lateral zeus_modell_ranking('zeus',k,true) r
      join lateral (select v.id,v.created_at,w.id as workspace_id,key_now.nyckel_satt_den as key_set_at
        from zeus_vaxel_log v join zeus_workspaces w on w.id=v.workspace_id
        cross join lateral (select sk.nyckel_satt_den from zeus_secrets sk where sk.workspace_id=w.id
            and sk.kind=r.provider and sk.aktiv order by sk.nyckel_satt_den desc,sk.id limit 1) key_now
        where w.slug='zeus' and v.provider=r.provider and v.model=r.model and v.klass='skriva' and v.status='klar'
          and v.tokens_out>0 and v.kostnad_sek>=0 and v.kostnad_sek::text not in ('NaN','Infinity','-Infinity')
          and v.created_at>now()-interval '24 hours' and v.created_at<=now()
          and v.created_at>=key_now.nyckel_satt_den
        order by v.created_at desc,v.id desc limit 1) proof on true
      where r.eligible and zeus_utredning_anropbar(r.provider,r.model)
        and not(r.provider||'/'||r.model)=any(v_mod)
      order by r.provider,r.model,r.expected_cost_sek,r.active
  ), f as (
    select c.provider,c.model,c.expected_cost_sek,c.active,c.receipt_id,c.receipt_at,c.approved,c.rejected,
        c.acceptance_probability,c.relaxed,
        (select count(*) from zeus_utredning u where u.leverantor=c.provider
           and u.skapad_at>now()-interval '7 days' and u.skapad_at<=now()) as utredningar_7d,
        md5(coalesce(p_inblandade::text,'{}')||c.provider||'/'||c.model) as avgorare
      from c
     where not exists (select 1 from (select v.status,v.fel from zeus_vaxel_log v
                         where v.workspace_id=c.workspace_id and v.provider=c.provider and v.model=c.model
                           and v.klass='skriva' and v.status in ('klar','fel')
                           and v.created_at>now()-interval '24 hours' and v.created_at<=now()
                           and v.created_at>=c.key_set_at
                           and not(v.status='fel' and coalesce(v.fel,'') ~ '_before_transport$')
                         order by v.created_at desc,v.id desc limit 1) senaste
                        where senaste.status='fel')
  ), g as (
    select f.*,
        f.expected_cost_sek<=3*first_value(f.expected_cost_sek) over w
          and f.acceptance_probability>=first_value(f.acceptance_probability) over w as fordelning
      from f
    window w as (partition by f.relaxed order by f.expected_cost_sek,f.active,f.avgorare)
  )
  select coalesce(jsonb_agg(to_jsonb(g) - 'avgorare' order by g.relaxed,not g.fordelning,
      case when g.fordelning then g.utredningar_7d end,g.expected_cost_sek,g.active,g.avgorare),'[]'::jsonb)
    into candidates
    from g;
  chosen:=candidates->0;
  insert into agent_events(event_type,data) values('modellval',jsonb_build_object(
    'version','objective-db-routing-1','source','utredning','selected',chosen,'candidates',candidates,
    'excluded_families',to_jsonb(v_lev),'excluded_models',to_jsonb(v_mod),'fordelning','353'));
  if chosen is null then return null;end if;
  return jsonb_build_object('leverantor',chosen->>'provider','modell',chosen->>'model',
    'avslappad',(chosen->>'relaxed')::boolean);
end $function$;

-- ================================================================ 4. 335:s startväg: längst sedan provad först
CREATE OR REPLACE FUNCTION public.zeus_kvitto_startvag_skriva_335(p_workspace text DEFAULT 'zeus'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  w zeus_workspaces;
  r record;
  s record;
  c zeus_modellanslutningar;
  v_tak int := least(greatest(coalesce((zeus_installning('kvitto.startvag_335_per_dygn') #>> '{}')::int, 2), 0), 6);
  v_prefix text;
  v_n int;
  v_kr numeric;
  v_kort uuid;
  v_lagda int := 0;
  v_vackta int := 0;
  v_borttagna int := 0;
  v_antagande constant text := 'Startprov (335): modellen saknar ett färskt kvitto för skriva i arbetsytan. Zeus provar den en gång, så att utredningarna kan välja den.';
begin
  -- Nödstopp eller återprovsbrytaren av: 273 tar då inga kort (zeus_modellanslutning_koa och zeus_modellanslutning_claim
  -- avbryter), så redan köade kort står kvar orörda och provas först när läget hävs. Därför tas de inte bort här.
  if not coalesce((zeus_installning('vaxel.connection_recovery.v1') #>> '{}')::boolean, false)
     or coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return jsonb_build_object('av', true, 'lagda', 0, 'vackta', 0, 'tak', v_tak);
  end if;
  -- En körning i taget: två samtidiga körningar får inte gå över taket tillsammans.
  if not pg_try_advisory_xact_lock(335, 335) then
    return jsonb_build_object('upptagen', true, 'lagda', 0, 'vackta', 0);
  end if;
  select * into w from zeus_workspaces where slug = p_workspace and status = 'aktiv' and vaxel_pa;
  if w.id is null then
    return jsonb_build_object('arbetsyta', false, 'lagda', 0, 'vackta', 0);
  end if;
  -- Molnet av (inget prov kan tas) eller taket 0 (startvägen avstängd): inget läggs, och 335:s startkort som ingenting
  -- har rört tas bort (som 295), så att 273:s körare inte tar ett redan köat kort. Ett prov som har börjat slutförs.
  if not coalesce((zeus_installning('exekverare.molnet') #>> '{}')::boolean, false) or v_tak = 0 then
    delete from zeus_modellanslutningar d
     where d.workspace_id = w.id and d.access_path = 'vaxel' and d.status = 'ready_to_probe' and d.version = 1
       and d.assumption like 'Startprov (335):%'
       and d.last_anrop_id is null and d.last_success_at is null and d.temporary_attempts = 0
       and not exists (select 1 from zeus_modellanslutning_prov p where p.connection_id = d.id)
       and not exists (select 1 from zeus_modellanslutning_begaran b where b.connection_id = d.id);
    get diagnostics v_borttagna = row_count;
    return jsonb_build_object('av', v_tak = 0, 'moln', coalesce((zeus_installning('exekverare.molnet') #>> '{}')::boolean, false),
                              'lagda', 0, 'vackta', 0, 'tak', v_tak, 'borttagna', v_borttagna);
  end if;
  -- Dygnstaket: startade prov i arbetsytan det senaste dygnet, och deras värsta fall i kronor.
  v_prefix := 'startvag335:' || w.slug || ':';
  select count(*), coalesce(sum((x.bevis ->> 'varsta_kr')::numeric), 0) into v_n, v_kr
    from zeus_sjalvandring x
   where x.vad = 'utredning' and left(x.nyckel, length(v_prefix)) = v_prefix and x.skapad_at > now() - interval '24 hours';
  for r in select k.* from zeus_kvitto_startvag_kandidater_335(p_workspace) k
            where k.behov = 'prov' and k.tyst
            -- 353: den väg vars senaste startprov i arbetsytan ligger längst bak (aldrig provad först) provas först, så
            -- att dygnstaket inte alltid går till samma väg; sedan routningens ordning som förut.
            order by (select max(x.skapad_at) from zeus_sjalvandring x
                       where x.vad = 'utredning' and x.nyckel = v_prefix || k.provider || '/' || k.model) nulls first,
                     k.ordning, k.provider, k.model loop
    exit when v_n >= v_tak;
    -- 353 (Tobias 2026-11-25): kostnadstaket 1,00 kr i värsta fall per arbetsyta och rullande dygn (335: 0,05 kr).
    continue when v_kr + r.varsta_kr > 1.00;
    select k.id, k.grupp_id, k.nyckel_satt_den into s
      from zeus_secrets k
     where k.workspace_id = w.id and k.kind = r.provider and k.aktiv
     order by k.nyckel_satt_den desc, k.id limit 1;
    -- Parets lås (295) ensamt, och urvalet prövas en gång till efter låset.
    perform pg_advisory_xact_lock(zeus_modellanslutning_parlas_295(w.id, r.provider, r.model));
    if not exists (select 1 from zeus_kvitto_startvag_kandidater_335(p_workspace) k
                    where k.provider = r.provider and k.model = r.model and k.behov = 'prov' and k.tyst) then
      continue;
    end if;
    select * into c from zeus_modellanslutningar
     where workspace_id = w.id and provider = r.provider and model = r.model and access_path = 'vaxel'
       for update;
    v_kort := null;
    if c.id is null then
      insert into zeus_modellanslutningar (workspace_id, provider, model, access_path, klass, capability, status, reason,
                                           assumption, secret_id, secret_group, secret_set_at, next_probe_at, blocked_step)
      values (w.id, r.provider, r.model, 'vaxel', 'skriva', 'tools', 'ready_to_probe', 'temporary', v_antagande,
              s.id, s.grupp_id, s.nyckel_satt_den, now(), 'Startprov väntar på molnets kontroll')
      on conflict (workspace_id, provider, model, access_path) do nothing
      returning id into v_kort;
      if v_kort is null then
        continue;
      end if;
      v_lagda := v_lagda + 1;
    elsif c.status = 'available' and zeus_modellanslutning_nyckel_gallande(c.id) then
      update zeus_modellanslutningar
         set status = 'ready_to_probe', klass = 'skriva', capability = 'tools', reason = 'temporary',
             temporary_attempts = 0, manual_probe = false, next_probe_at = now(), detected_at = now(),
             provider_reason = null, provider_reset_at = null, owner_reason = null, owner_reset_at = null,
             signal_at = null, assumption = v_antagande, blocked_step = 'Startprov väntar på molnets kontroll',
             affected_tasks = '{}', version = version + 1, updated_at = now()
       where id = c.id;
      v_kort := c.id;
      v_vackta := v_vackta + 1;
    else
      continue;
    end if;
    perform zeus_utredning_logga('utredning', null, v_prefix || r.provider || '/' || r.model,
      coalesce(c.status, 'ospårad'), 'ready_to_probe',
      'Startprov (335): ' || r.provider || '/' || r.model || ' saknar ett färskt skriva-kvitto i ' || w.slug
      || '. Kontrollprovet läggs i 273:s kö; högst ' || r.varsta_kr || ' kr i värsta fall.',
      jsonb_build_object('arbetsyta', w.slug, 'leverantor', r.provider, 'modell', r.model, 'routningsklass', 'skriva',
                         'kort', v_kort, 'varsta_kr', r.varsta_kr, 'startvag', 335));
    v_n := v_n + 1;
    v_kr := v_kr + r.varsta_kr;
  end loop;
  return jsonb_build_object('moln', true, 'lagda', v_lagda, 'vackta', v_vackta, 'tak', v_tak,
                            'dygn_prov', v_n, 'dygn_kr', v_kr);
end $function$;

-- ================================================================ 4b. 335:s kostnadstak 1,00 kr (Tobias 2026-11-25)
-- "353, mimo skall få skriva och kontrollprov upp till 1 kr". Samma enhet som 335: värsta fall (tre försök med 1 000
-- tokens in och 1 000 ut till dagens pris) per arbetsyta och rullande dygn. Urvalet och ägarens hindertext får 1,00 i
-- stället för 0,05; i övrigt ordagrant 335:s källor (startvägens summa står i punkt 4). Ägare, ACL, security,
-- volatilitet och search_path oförändrade (create or replace).
CREATE OR REPLACE FUNCTION public.zeus_kvitto_startvag_kandidater_335(p_workspace text DEFAULT 'zeus'::text)
 RETURNS TABLE(provider text, model text, ordning integer, behov text, varsta_kr numeric, tyst boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select r.provider, r.model, r.ordning,
         case when r.reason = 'fresh_role_receipt_missing' then 'prov' else 'vantar' end,
         round(3 * (1000 * mp.sek_per_mtok_in + 1000 * mp.sek_per_mtok_out) / 1000000, 6),
         not exists (select 1 from zeus_vaxel_log l
                      where l.workspace_id = w.id and l.provider = r.provider and l.model = r.model
                        and (l.klass = 'skriva' and l.created_at > now() - interval '24 hours' and l.status <> 'hoppad'
                             or l.status in ('reserverad', 'osaker')))
    from zeus_workspaces w
    cross join lateral zeus_modell_ranking(p_workspace, 'skriva', true) r
    join zeus_model_prices_idag mp on mp.provider = r.provider and mp.model = r.model
    join lateral (select s.status from zeus_secrets s
                   where s.workspace_id = w.id and s.kind = r.provider and s.aktiv
                   order by s.nyckel_satt_den desc, s.id limit 1) k on k.status = 'fungerar'
    left join zeus_modellanslutningar c
      on c.workspace_id = w.id and c.provider = r.provider and c.model = r.model and c.access_path = 'vaxel'
   where w.slug = p_workspace
     and (r.reason = 'fresh_role_receipt_missing' and (c.id is null or c.status = 'available')
          or r.reason = 'connection_unavailable' and c.status in ('ready_to_probe', 'probing')
             and c.reason not in ('credits', 'quota')
          or r.reason = 'connection_unavailable' and c.status = 'unavailable' and c.reason in ('temporary', 'unknown')
             and c.next_probe_at is not null
          or r.reason = 'connection_unavailable' and c.status in ('unavailable', 'ready_to_probe') and c.reason = 'quota'
             and c.provider_reset_at > now() - interval '1 hour' and c.provider_reset_at < now() + interval '48 hours')
     and not exists (select 1 from zeus_modellanslutningar x
                      where x.workspace_id = w.id and x.provider = r.provider and x.access_path = 'vaxel'
                        and (x.status in ('paused', 'reconcile') or x.status <> 'available' and x.reason = 'credits'
                             or x.status <> 'available' and x.reason = 'quota'
                                and not (x.id = c.id and x.provider_reset_at > now() - interval '1 hour'
                                         and x.provider_reset_at < now() + interval '48 hours')))
     -- 353 (Tobias 2026-11-25): en väg vars värsta fall ensamt är över 1,00 kr provas inte (335: 0,05 kr).
     and 3 * (1000 * mp.sek_per_mtok_in + 1000 * mp.sek_per_mtok_out) / 1000000 <= 1.00
$function$;

CREATE OR REPLACE FUNCTION public.zeus_utredning_kontrollprov_hinder_335(p_inblandade jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with pa as (
    select coalesce((zeus_installning('vaxel.connection_recovery.v1') #>> '{}')::boolean, false)
           and coalesce((zeus_installning('exekverare.molnet') #>> '{}')::boolean, false)
           and not coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false)
           and coalesce((zeus_installning('kvitto.startvag_335_per_dygn') #>> '{}')::int, 2) > 0 as pa
  ), m as (
    select r.provider, r.model, r.ordning, r.reason, c.status as kort, c.reason as kort_skal, c.next_probe_at,
           c.temporary_attempts, c.provider_reset_at, x.status as lev_status, x.reason as lev_skal,
           x.provider_reset_at as lev_reset,
           3 * (1000 * mp.sek_per_mtok_in + 1000 * mp.sek_per_mtok_out) / 1000000 as varsta
      from zeus_workspaces w
      cross join lateral zeus_modell_ranking('zeus', 'skriva', true) r
      join lateral (select s.status from zeus_secrets s
                     where s.workspace_id = w.id and s.kind = r.provider and s.aktiv
                     order by s.nyckel_satt_den desc, s.id limit 1) k on k.status = 'fungerar'
      left join zeus_model_prices_idag mp on mp.provider = r.provider and mp.model = r.model
      left join zeus_modellanslutningar c
        on c.workspace_id = w.id and c.provider = r.provider and c.model = r.model and c.access_path = 'vaxel'
      left join lateral (select y.status, y.reason, y.provider_reset_at from zeus_modellanslutningar y
                          where y.workspace_id = w.id and y.provider = r.provider and y.access_path = 'vaxel'
                            and (y.status in ('paused', 'reconcile') or y.status <> 'available' and y.reason in ('credits', 'quota'))
                          order by (y.reason = 'credits') desc, (y.reason = 'quota') desc, y.provider_reset_at desc nulls last, y.id
                          limit 1) x on true
     where w.slug = 'zeus'
       and not (r.provider || '/' || r.model)
               = any(array(select jsonb_array_elements_text(coalesce(p_inblandade -> 'modeller', '[]'::jsonb))))
       and not (r.provider || '/' || r.model)
               = any(array(select jsonb_array_elements_text(zeus_utredning_kontrollprov_behovs_335(p_inblandade))))
       -- Bara hinder som ett prov eller en ägaråtgärd för leverantörens anslutning eller konto kan häva: kvittot
       -- saknas, eller kortet eller leverantören är stängd. En modell som aldrig kan väljas (tar inte verktyg, saknar
       -- pris, övriga skäl) tas inte med, så att listan kan bli tom och nyckelvägen gäller.
       and r.reason in ('fresh_role_receipt_missing', 'connection_unavailable')
  )
  select coalesce(jsonb_agg(jsonb_build_object('modell', m.provider || '/' || m.model, 'text', t.text, 'atgard', t.atgard)
                            order by m.ordning, m.provider, m.model), '[]'::jsonb)
    from m cross join pa
    cross join lateral (select
      case
        when m.lev_skal = 'credits' or m.kort is distinct from 'available' and m.kort_skal = 'credits'
          then 'krediterna hos leverantören är slut'
        when m.lev_skal = 'quota' or m.kort is distinct from 'available' and m.kort_skal = 'quota'
          then 'kvoten hos leverantören är slut'
               || coalesce(' till ' || to_char(nullif(greatest(coalesce(m.lev_reset, m.provider_reset_at), now()), now())
                                               at time zone 'Europe/Stockholm', 'YYYY-MM-DD HH24:MI') || ' (svensk tid)', '')
        when m.lev_status = 'paused' then 'leverantören är pausad'
        when m.lev_status = 'reconcile' then 'ett anrop hos leverantören väntar på avstämning'
        when m.kort = 'unavailable' and m.next_probe_at is null
          then 'kontrollprovet har misslyckats ' || m.temporary_attempts || ' gånger, och inget nytt prov är schemalagt'
        when m.kort = 'unavailable' then 'anslutningen är inte tillgänglig'
        when m.reason = 'fresh_role_receipt_missing' and not pa.pa
          then 'saknar ett färskt skriva-kvitto, och startvägen för kontrollprov är avstängd'
        when m.reason = 'fresh_role_receipt_missing' and m.varsta > 1.00
          then 'saknar ett färskt skriva-kvitto, och ett kontrollprov kan kosta mer än taket 1,00 kr per dygn'
        when m.reason = 'fresh_role_receipt_missing'
          then 'saknar ett färskt skriva-kvitto och provas inte automatiskt just nu (trafik eller ett osäkert anrop)'
        else 'anslutningen är inte tillgänglig' end as text,
      case
        when m.lev_skal = 'credits' or m.kort is distinct from 'available' and m.kort_skal = 'credits' then 'krediter'
        when m.lev_skal = 'quota' or m.kort is distinct from 'available' and m.kort_skal = 'quota' then 'kvot'
        when m.lev_status = 'paused' then 'paus'
        when m.lev_status = 'reconcile' then 'avstamning'
        when m.kort = 'unavailable' then 'prov'
        when m.reason = 'fresh_role_receipt_missing' and not pa.pa then 'startvag'
        when m.reason = 'fresh_role_receipt_missing' and m.varsta > 1.00 then 'manuellt'
        else 'prov' end as atgard) t
$function$;

-- Inställningens beskrivning (335:s text) säger det nya taket; bara om den är 335:s ordagrant.
update zeus_installningar
   set beskrivning = 'Startvägen 335: högst så många kontrollprov för skriva per arbetsyta och rullande dygn (0 stänger av). Oberoende av talet högst 1,00 kr i värsta fall per arbetsyta och dygn (353, Tobias 2026-11-25).'
 where nyckel = 'kvitto.startvag_335_per_dygn'
   and beskrivning = 'Startvägen 335: högst så många kontrollprov för skriva per arbetsyta och rullande dygn (0 stänger av). Oberoende av talet högst 0,05 kr i värsta fall per arbetsyta och dygn.';

-- ================================================================ 5. 225:s och 241:s självtester: mimo i skriva
CREATE OR REPLACE FUNCTION public.zeus_selftest_nya_leverantorer_225()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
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
      -- 336: i skriva står gpt-6-luna sist, direkt efter deepseek (luna kom till skriva efter 225).
      -- 353: xiaomi_mimo står också i skriva; i skriva står bara deepseek, xiaomi_mimo och sist luna efter dem.
      if r.ordning <> r.sist and not (r.klass = 'skriva'
                                       and exists (select 1 from zeus_routing y where y.klass = 'skriva' and y.ordning = r.sist
                                                     and y.provider = 'openai' and y.model = 'gpt-6-luna')
                                       and not exists (select 1 from zeus_routing y where y.klass = 'skriva' and y.ordning > r.ordning
                                                         and y.ordning < r.sist and y.provider not in ('deepseek', 'xiaomi_mimo'))) then
        msg := coalesce(msg || '; ', '') || r.provider || ' är inte sist i ' || r.klass;
      end if;
      if r.paktiv is not true or r.cache is null then msg := coalesce(msg || '; ', '') || r.provider || ' saknar aktivt pris i ' || r.klass; end if;
      if not ((r.provider = 'deepseek' and r.klass in ('klassa', 'sammanfatta', 'skriva', 'koda-liten'))
              or (r.provider = 'xiaomi_mimo' and r.klass in ('koda-stor', 'granska', 'skriva'))) then
        msg := coalesce(msg || '; ', '') || r.provider || ' i en klass utanför rollen: ' || r.klass;
      end if;
    end loop;
    select count(*) into n from zeus_routing where provider in ('deepseek', 'xiaomi_mimo');
    if n <> 7 then msg := coalesce(msg || '; ', '') || n || ' av 7 routningsrader (353: mimo i skriva)'; end if;
    test := 'routningen: deepseek i klassa/sammanfatta/skriva/koda-liten, mimo i koda-stor/granska/skriva (353), sist och med pris';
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
    foreach k in array array['deepseek', 'xiaomi_mimo'] loop
      begin
        insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4)
        values (gen_random_uuid(), ws, k, 'självtest 225', gen_random_uuid(), 'xxxx');
      exception when others then msg := coalesce(msg || '; ', '') || k || ': ' || sqlerrm;
      end;
    end loop;
    test := 'nycklar för deepseek och xiaomi_mimo kan sparas; leverantörerna tillåtna i alla arbetsytor med leverantörslista (241)';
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
end $function$;

CREATE OR REPLACE FUNCTION public.zeus_selftest_utan_sparr_241()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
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

    -- 3. Routningen är oförändrad: sju rader (353: mimo i skriva), sist i sina klasser och aldrig först (ingen ordning
    --    flyttas fram).
    msg := null;
    select count(*) into n from zeus_routing where provider in ('deepseek', 'xiaomi_mimo');
    if n <> 7 then msg := n || ' av 7 routningsrader'; end if;
    for v in select x.klass, x.provider, x.ordning,
                    (select min(y.ordning) from zeus_routing y where y.klass = x.klass) as forst,
                    -- 336: gpt-6-luna står sist i skriva, efter deepseek (luna kom till skriva efter 241).
                    (select max(y.ordning) from zeus_routing y where y.klass = x.klass and y.provider not in ('deepseek', 'xiaomi_mimo')
                       and not (y.klass = 'skriva' and y.provider = 'openai' and y.model = 'gpt-6-luna')) as ovriga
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
      perform zeus_testhjalp_modellbevis_279('projekt');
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
      perform zeus_testhjalp_modellbevis_279('projekt');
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
end $function$;

-- ================================================================ 6. 335:s självtest (348:s version): valet får vara 353:s
-- och kostnadstaket är 1,00 kr (delarna 2 och 5); den dyra fixturvägen i delarna 7-17 är claude-fable-5-1 (1,98 kr),
-- eftersom sonnet (0,396 kr) ryms i det nya taket.
CREATE OR REPLACE FUNCTION public.zeus_selftest_kontrollprov_335()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  rubriker text[] := array[
    '1. objekt och rättigheter: nya funktioner utan API-roller, inställningen, starta med 284:s tillägg, valet och ägarfrågan orörda',
    '2. startvägen lägger ett kontrollprov för en skrivväg med fungerande nyckel utan kvitto, i 273:s kö, med en loggrad; en överhoppad rad och trafik i en annan klass hindrar inte',
    '3. dygnstaket: inget prov när dygnets startade prov når taket, ett till när taket höjs',
    '4. inget prov utan fungerande nyckel, med leverantörens kort stängt, eller med trafik i skriva det senaste dygnet',
    '5. kostnadstaket: högst 1,00 kr i värsta fall per arbetsyta och dygn; dyra vägar provas inte',
    '6. molnet av tar bort orörda 335-kort; brytaren, nödstoppet och taket 0 stänger av',
    '7. valet ger null och en icke-inblandad modell har fungerande nyckel: ansvarig claude, ingen ägarfråga, en rad per tillstånd',
    '8. utan fungerande nyckel, eller med alla sådana modeller inblandade: ägaren frågas som förut (261/269, kategori nyckel)',
    '9. när kvittot finns startar utredningen av sig själv',
    '10. ett kort som väntar på 273:s omförsök efter ett tillfälligt fel räknas som väntande: ingen ägarfråga',
    '11. startvägen avstängd (taket 0, molnet av, brytaren av) eller trafik i skriva: modellen väntar inte; ägaren får kategori konto, inte nyckel',
    '12. tidsgränsen: efter utredning.kontrollprov_timmar utan kvitto går ärendet till ägaren (kategori konto), utan "Lägg till en nyckel", en gång',
    '13. omförsöken slut: ägaren får kategori konto och "kontrollprovet har misslyckats", aldrig nyckelfrågan',
    '14. kvot med känd tid väntar; kvot utan tid, krediter, paus och avstämning får egna texter och råd, ingen rå leverantörstext',
    '15. tidsgränsens klocka räknas från när ärendet senast gick in i läget, efter den senaste utredningen',
    '16. kan ägarfrågan inte läggas står ärendet kvar hos Claude med en loggrad, utan att starta fäller svepet',
    '17. en modell som aldrig kan väljas (inga verktyg) döljer inte en nyckelbrist; "Nyckeln behöver inte bytas" bara utan nyckelbrist',
    '18. taket 0 tar bort ett köat orört 335-kort i arbetsytan; ett kort som något har rört står kvar'];
  m text[] := array_fill(null::text, array[18]);
  v_verktyg text;
  v_m2 text;
  v_sec record;
  del int;
  gv record;
  v_slug text;
  w uuid;
  wz uuid;
  q record;
  c zeus_modellanslutningar;
  k_prov text[];
  k_modell text[];
  k_kr numeric[];
  v jsonb;
  v2 jsonb;
  n int;
  l uuid;
  a1 uuid;
  a2 uuid;
  u uuid;
  t timestamptz;
  ar record;
  v_kr numeric;
  v_def text;
  v_rad text := 'if zeus_utredning_undantagen(a.kalla) then';
begin
  -- 1. Bara läsning.
  v_def := pg_get_functiondef('zeus_utredning_starta(uuid,text)'::regprocedure);
  if exists (select 1 from pg_proc p
              where p.oid in ('zeus_kvitto_startvag_kandidater_335(text)'::regprocedure,
                              'zeus_kvitto_startvag_skriva_335(text)'::regprocedure,
                              'zeus_utredning_kontrollprov_behovs_335(jsonb)'::regprocedure,
                              'zeus_utredning_kontrollprov_hinder_335(jsonb)'::regprocedure,
                              'zeus_utredning_kontrollprov_fraga_335(uuid,text,text)'::regprocedure)
                and (has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute')
                     or has_function_privilege('service_role', p.oid, 'execute'))) then
    m[1] := 'en ny funktion kan anropas av en API-roll';
  elsif has_function_privilege('anon', 'zeus_utredning_starta(uuid,text)', 'execute')
        or has_function_privilege('authenticated', 'zeus_utredning_starta(uuid,text)', 'execute')
        or not has_function_privilege('service_role', 'zeus_utredning_starta(uuid,text)', 'execute') then
    m[1] := 'zeus_utredning_starta har fel rättigheter';
  elsif not exists (select 1 from zeus_installningar where nyckel = 'kvitto.startvag_335_per_dygn' and typ = 'heltal'
                      and min = 0 and max = 6 and standard = '2'::jsonb)
        or not exists (select 1 from zeus_installningar where nyckel = 'utredning.kontrollprov_timmar' and typ = 'heltal'
                         and min = 1 and max = 336 and standard = '48'::jsonb) then
    m[1] := 'en av inställningarna kvitto.startvag_335_per_dygn och utredning.kontrollprov_timmar saknas eller har fel form';
  elsif (length(v_def) - length(replace(v_def, v_rad, ''))) / length(v_rad) <> 1
        or position('a.ansvarig = ''agaren''' in v_def) = 0
        or position('zeus_utredning_kontrollprov_behovs_335(v_inbl)' in v_def) = 0
        or position('perform zeus_utredning_agarfraga_269(a.id);' in v_def) = 0 then
    m[1] := 'zeus_utredning_starta saknar 284:s tillägg, spärren för ägarens ärenden, grenen 335 eller ägarfrågan';
  elsif md5((select prosrc from pg_proc where oid = 'zeus_utredning_valj_modell(jsonb)'::regprocedure))
          not in ('20ebcdae546f1f882ed4d678313f0d92', 'd3c0ca28ba7010196efa768c446760d8')  -- 279, 353
        or md5((select prosrc from pg_proc where oid = 'zeus_utredning_agarfraga_269(uuid)'::regprocedure)) <> '51e8a2693029681173a395b99f5c5754'
        or md5((select prosrc from pg_proc where oid = 'zeus_modell_ranking(text,text,boolean)'::regprocedure)) <> 'ccbb8ebb3babd2005dfef84f98cfc0fd'
        or md5((select prosrc from pg_proc where oid = 'zeus_modellanslutning_gate(uuid,text,text,uuid)'::regprocedure)) <> '565fe95f4603278dbec3bac69d1f0a15' then
    m[1] := 'valet, ägarfrågan, rankningen eller anslutningsgrinden är ändrad';
  end if;

  -- 2-6: en isolerad testyta med fungerande nycklar för skrivvägarnas leverantörer.
  foreach del in array array[2, 3, 4, 5, 6, 18] loop
    begin
      select version, sha256 into gv from zeus_styrkontrakt_aktiv();
      perform set_config('request.jwt.claims', '', true);
      update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
      update zeus_installningar set varde = 'true' where nyckel in ('vaxel.connection_recovery.v1', 'exekverare.molnet');
      update zeus_installningar set varde = '2' where nyckel = 'kvitto.startvag_335_per_dygn';
      v_slug := 'selftest-335-' || left(gen_random_uuid()::text, 20);
      insert into zeus_workspaces (slug, name, mandate, monthly_budget_sek, status, is_test, vaxel_pa, tillatna_leverantorer)
      values (v_slug, '335 isolerad testyta', 'autonom', 100, 'aktiv', true, true,
              array(select distinct r.provider from zeus_routing r where r.klass = 'skriva'))
      returning id into w;
      perform set_config('zeus.secret_fn', '1', true);
      insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
      select gen_random_uuid(), w, r.provider, 'selftest 335', gen_random_uuid(), 'xxxx', 'fungerar'
        from (select distinct provider from zeus_routing where klass = 'skriva') r;
      perform set_config('zeus.secret_fn', '', true);
      select array_agg(k.provider order by k.ordning, k.provider, k.model), array_agg(k.model order by k.ordning, k.provider, k.model),
             array_agg(k.varsta_kr order by k.ordning, k.provider, k.model)
        into k_prov, k_modell, k_kr
        from zeus_kvitto_startvag_kandidater_335(v_slug) k where k.behov = 'prov' and k.tyst;
      if coalesce(array_length(k_prov, 1), 0) < 2 then
        raise exception 'provet kräver minst två skrivvägar som kan provas, fann %', coalesce(array_length(k_prov, 1), 0);
      end if;

      if del = 2 then
        -- Urvalet: varje kandidat står i skriva, har fungerande nyckel, saknar kvitto och kostar högst 1,00 kr (353).
        if exists (select 1 from zeus_kvitto_startvag_kandidater_335(v_slug) k
                    where not exists (select 1 from zeus_routing r where r.klass = 'skriva' and r.provider = k.provider and r.model = k.model)
                       or k.varsta_kr > 1.00
                       or not exists (select 1 from zeus_modell_ranking(v_slug, 'skriva', true) x
                                       where x.provider = k.provider and x.model = k.model and x.reason = 'fresh_role_receipt_missing')) then
          raise exception 'en kandidat står inte i skriva, kostar för mycket eller har ett kvitto';
        end if;
        -- Växeln hoppade över väg 1 (ingen behörighet för rollen): ingen trafik, vägen provas ändå.
        insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek, status, fel, styrkontrakt_version, styrkontrakt_sha256)
        values (w, 'skriva', k_prov[1], k_modell[1], 0, 'hoppad', 'reservmodellen saknar verifierad behörighet för arbetsrollen',
                gv.version, gv.sha256);
        -- Ett klart anrop för väg 1 i klassen klassa: inget skriva-kvitto, och ingen trafik som hindrar provet.
        perform set_config('zeus.moln_dispatch_av', '1', true);
        perform set_config('zeus.modellbudget_prov', '1', true);
        insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, idempotency_key, exekverare,
                                    styrkontrakt_version, styrkontrakt_sha256)
        values (w, 'klassa', k_prov[1], k_modell[1], 'reserverad', 0.0001, gen_random_uuid()::text, 'selftest335', gv.version, gv.sha256)
        returning id into l;
        update zeus_vaxel_log set status = 'klar', kostnad_sek = 0, tokens_in = 2, tokens_out = 2 where id = l;
        perform set_config('zeus.modellbudget_prov', '', true);
        v := zeus_kvitto_startvag_skriva_335(v_slug);
        select * into c from zeus_modellanslutningar where workspace_id = w and provider = k_prov[1] and model = k_modell[1] and access_path = 'vaxel';
        if (v ->> 'lagda')::int < 1 then
          raise exception 'startvägen lade inget prov: %', v;
        elsif c.id is null or c.status <> 'ready_to_probe' or c.klass <> 'skriva' or c.capability <> 'tools' or c.reason <> 'temporary'
              or c.next_probe_at > now() or c.assumption not like 'Startprov (335)%'
              or not zeus_modellanslutning_nyckel_gallande(c.id) or not zeus_modellanslutning_prov_tillaten(c.id) then
          raise exception 'kortet för %/% är inte ett provbart startprov för skriva', k_prov[1], k_modell[1];
        elsif (select count(*) from zeus_sjalvandring where nyckel = 'startvag335:' || v_slug || ':' || k_prov[1] || '/' || k_modell[1]) <> 1 then
          raise exception 'loggraden för det startade provet saknas';
        elsif (select count(*) from zeus_modellanslutningar where workspace_id = w) <> (v ->> 'lagda')::int then
          raise exception 'antalet kort stämmer inte med svaret %', v;
        end if;
        -- Molnets kontroll tar provet (273:s kö), och nästa körning rör inte det lagda kortet.
        perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
        if (zeus_modellanslutning_claim(c.id) ->> 'probe_id') is null then
          raise exception 'molnet kunde inte ta startprovet';
        end if;
        perform set_config('request.jwt.claims', '', true);
        n := (select version from zeus_modellanslutningar where id = c.id);
        v := zeus_kvitto_startvag_skriva_335(v_slug);
        if (select version from zeus_modellanslutningar where id = c.id) <> n then
          raise exception 'ett kort som provas ändrades av nästa körning';
        end if;

      elsif del = 3 then
        -- Taket 1 med ett startat prov (0 kr) det senaste dygnet: inget prov. Taket 2: ett prov.
        update zeus_installningar set varde = '1' where nyckel = 'kvitto.startvag_335_per_dygn';
        perform zeus_utredning_logga('utredning', null, 'startvag335:' || v_slug || ':selftest/335', 'ospårad', 'ready_to_probe',
          'Självtest 335: ett tidigare startat prov.', jsonb_build_object('varsta_kr', 0));
        v := zeus_kvitto_startvag_skriva_335(v_slug);
        if (v ->> 'lagda')::int <> 0 or exists (select 1 from zeus_modellanslutningar where workspace_id = w) then
          raise exception 'startvägen gick över dygnstaket 1: %', v;
        end if;
        update zeus_installningar set varde = '2' where nyckel = 'kvitto.startvag_335_per_dygn';
        v := zeus_kvitto_startvag_skriva_335(v_slug);
        if (v ->> 'lagda')::int <> 1 or (select count(*) from zeus_modellanslutningar where workspace_id = w) <> 1 then
          raise exception 'med taket 2 och ett tidigare prov väntades ett prov: %', v;
        end if;
        v := zeus_kvitto_startvag_skriva_335(v_slug);
        if (v ->> 'lagda')::int <> 0 or (v ->> 'dygn_prov')::int <> 2 then
          raise exception 'en tredje körning gick över dygnstaket 2: %', v;
        end if;

      elsif del = 4 then
        -- a) En arbetsyta där den senaste nyckeln inte har status fungerar: ingen kandidat, inget prov.
        insert into zeus_workspaces (slug, name, mandate, monthly_budget_sek, status, is_test, vaxel_pa, tillatna_leverantorer)
        values (v_slug || '-b', '335 testyta utan fungerande nyckel', 'autonom', 100, 'aktiv', true, true,
                array(select distinct r.provider from zeus_routing r where r.klass = 'skriva'));
        perform set_config('zeus.secret_fn', '1', true);
        insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
        select gen_random_uuid(), (select id from zeus_workspaces where slug = v_slug || '-b'), r.provider, 'selftest 335', gen_random_uuid(), 'xxxx', 'okontrollerad'
          from (select distinct provider from zeus_routing where klass = 'skriva') r;
        perform set_config('zeus.secret_fn', '', true);
        if exists (select 1 from zeus_kvitto_startvag_kandidater_335(v_slug || '-b')) then
          raise exception 'en väg utan fungerande nyckel är kandidat';
        end if;
        v := zeus_kvitto_startvag_skriva_335(v_slug || '-b');
        if (v ->> 'lagda')::int <> 0 then
          raise exception 'en väg utan fungerande nyckel fick ett prov: %', v;
        end if;
        -- b) Ett kort hos samma leverantör som väg 1 står utan krediter: väg 1 provas inte.
        insert into zeus_modellanslutningar (workspace_id, provider, model, access_path, klass, capability, status, reason,
                                             secret_id, secret_group, secret_set_at)
        select w, k_prov[1], 'selftest-335-stangd', 'vaxel', 'skriva', 'tools', 'unavailable', 'credits', s.id, s.grupp_id, s.nyckel_satt_den
          from zeus_secrets s where s.workspace_id = w and s.kind = k_prov[1] and s.aktiv;
        if exists (select 1 from zeus_kvitto_startvag_kandidater_335(v_slug) k where k.provider = k_prov[1]) then
          raise exception 'en väg vars leverantör saknar krediter är kandidat';
        end if;
        -- c) Väg 2 har ett anrop i skriva det senaste dygnet (fel, inget kvitto): inget prov.
        perform set_config('zeus.moln_dispatch_av', '1', true);
        perform set_config('zeus.modellbudget_prov', '1', true);
        insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, idempotency_key, exekverare,
                                    styrkontrakt_version, styrkontrakt_sha256)
        values (w, 'skriva', k_prov[2], k_modell[2], 'reserverad', 0.0001, gen_random_uuid()::text, 'selftest335', gv.version, gv.sha256)
        returning id into l;
        update zeus_vaxel_log set status = 'fel', kostnad_sek = 0, fel = 'HTTP 500 (självtest 335)' where id = l;
        perform set_config('zeus.modellbudget_prov', '', true);
        v := zeus_kvitto_startvag_skriva_335(v_slug);
        if exists (select 1 from zeus_modellanslutningar where workspace_id = w and model in (k_modell[1], k_modell[2])
                     and assumption like 'Startprov (335)%') then
          raise exception 'en väg med stängd leverantör eller trafik fick ett prov: %', v;
        end if;

      elsif del = 5 then
        -- Dyra vägar är aldrig kandidater, och summan av startade provs värsta fall är högst 1,00 kr per dygn (353).
        if exists (select 1 from zeus_routing r join zeus_model_prices_idag mp on mp.provider = r.provider and mp.model = r.model
                    where r.klass = 'skriva' and 3 * (1000 * mp.sek_per_mtok_in + 1000 * mp.sek_per_mtok_out) / 1000000 > 1.00
                      and exists (select 1 from zeus_kvitto_startvag_kandidater_335(v_slug) k where k.provider = r.provider and k.model = r.model)) then
          raise exception 'en väg med värsta fall över 1,00 kr är kandidat';
        end if;
        update zeus_installningar set varde = '6' where nyckel = 'kvitto.startvag_335_per_dygn';
        v := zeus_kvitto_startvag_skriva_335(v_slug);
        v2 := zeus_kvitto_startvag_skriva_335(v_slug);
        select count(*), coalesce(sum((bevis ->> 'varsta_kr')::numeric), 0) into n, v_kr
          from zeus_sjalvandring where nyckel like 'startvag335:' || v_slug || ':%';
        if (v ->> 'lagda')::int < 1 or (v ->> 'dygn_kr')::numeric > 1.00 or (v2 ->> 'dygn_kr')::numeric > 1.00
           or (v2 ->> 'lagda')::int <> 0 or n <> (v ->> 'lagda')::int then
          raise exception 'kostnadstaket höll inte: %, %', v, v2;
        end if;
        -- Varje väg som inte provades hade gått över taket.
        if exists (select 1 from zeus_kvitto_startvag_kandidater_335(v_slug) k
                    where k.behov = 'prov' and k.tyst and (v2 ->> 'dygn_kr')::numeric + k.varsta_kr <= 1.00) then
          raise exception 'en väg under kostnadstaket provades inte: %', v2;
        end if;

      elsif del = 6 then
        v := zeus_kvitto_startvag_skriva_335(v_slug);
        n := (select count(*) from zeus_modellanslutningar where workspace_id = w);
        insert into zeus_modellanslutningar (workspace_id, provider, model, access_path, klass, capability, status, reason,
                                             assumption, secret_id, secret_group, secret_set_at, next_probe_at)
        select w, k_prov[1], 'selftest-335-annat', 'vaxel', 'skriva', 'tools', 'ready_to_probe', 'temporary', 'Annat underlag',
               s.id, s.grupp_id, s.nyckel_satt_den, now()
          from zeus_secrets s where s.workspace_id = w and s.kind = k_prov[1] and s.aktiv;
        update zeus_installningar set varde = 'false' where nyckel = 'exekverare.molnet';
        v2 := zeus_kvitto_startvag_skriva_335(v_slug);
        if n < 1 or (v2 ->> 'moln')::boolean is not false or (v2 ->> 'borttagna')::int <> n
           or (select count(*) from zeus_modellanslutningar where workspace_id = w) <> 1 then
          raise exception 'med molnet av: %, % kort före', v2, n;
        end if;
        update zeus_installningar set varde = 'true' where nyckel = 'exekverare.molnet';
        update zeus_installningar set varde = 'false' where nyckel = 'vaxel.connection_recovery.v1';
        v := zeus_kvitto_startvag_skriva_335(v_slug);
        update zeus_installningar set varde = 'true' where nyckel = 'vaxel.connection_recovery.v1';
        update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
        v2 := zeus_kvitto_startvag_skriva_335(v_slug);
        update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
        update zeus_installningar set varde = '0' where nyckel = 'kvitto.startvag_335_per_dygn';
        if not coalesce((v ->> 'av')::boolean, false) or not coalesce((v2 ->> 'av')::boolean, false)
           or not coalesce((zeus_kvitto_startvag_skriva_335(v_slug) ->> 'av')::boolean, false)
           or (select count(*) from zeus_modellanslutningar where workspace_id = w) <> 1 then
          raise exception 'brytaren, nödstoppet eller taket 0 stängde inte av startvägen';
        end if;

      elsif del = 18 then
        v := zeus_kvitto_startvag_skriva_335(v_slug);
        n := (select count(*) from zeus_modellanslutningar where workspace_id = w and assumption like 'Startprov (335)%');
        insert into zeus_modellanslutningar (workspace_id, provider, model, access_path, klass, capability, status, reason,
                                             assumption, secret_id, secret_group, secret_set_at, next_probe_at, version)
        select w, k_prov[1], 'selftest-335-rord', 'vaxel', 'skriva', 'tools', 'ready_to_probe', 'temporary',
               'Startprov (335): självtest, rört', s.id, s.grupp_id, s.nyckel_satt_den, now(), 2
          from zeus_secrets s where s.workspace_id = w and s.kind = k_prov[1] and s.aktiv;
        update zeus_installningar set varde = '0' where nyckel = 'kvitto.startvag_335_per_dygn';
        v2 := zeus_kvitto_startvag_skriva_335(v_slug);
        if n < 1 or not coalesce((v2 ->> 'av')::boolean, false) or (v2 ->> 'borttagna')::int <> n
           or (select count(*) from zeus_modellanslutningar where workspace_id = w) <> 1
           or not exists (select 1 from zeus_modellanslutningar where workspace_id = w and model = 'selftest-335-rord') then
          raise exception 'taket 0: %, % orörda kort före', v2, n;
        end if;
      end if;
      raise exception using errcode = 'ZK335', message = 'prov 335 rullas tillbaka';
    exception
      when sqlstate 'ZK335' then null;
      when others then m[del] := left(coalesce(m[del], sqlerrm), 500);
    end;
  end loop;

  -- 7-12: arbetsytan zeus med nya påhittade nycklar (epok nu: äldre kvitton gäller inte), status fungerar (7, 9-12) eller
  -- okontrollerad (8). Ärendena är incidenter och arbetsärenden från en självtestkälla.
  for del in 7..17 loop
    begin
      select version, sha256 into gv from zeus_styrkontrakt_aktiv();
      perform set_config('request.jwt.claims', '', true);
      perform set_config('zeus.incident_261_prov', '', true);
      perform set_config('zeus.modellbudget_prov', '', true);
      update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
      update zeus_installningar set varde = '2' where nyckel = 'utredning.max_forsok';
      update zeus_installningar set varde = '48' where nyckel = 'utredning.kontrollprov_timmar';
      update zeus_installningar set varde = '2' where nyckel = 'kvitto.startvag_335_per_dygn';
      update zeus_installningar set varde = 'true' where nyckel in ('vaxel.connection_recovery.v1', 'exekverare.molnet');
      -- 348: provets egna skrivvägar (rullas tillbaka med delen), så att delarna inte beror på driftens routning och
      -- kvitton. Driftens skrivvägar flyttas undan i delen, och i stället står mistral/ministral-3b-2512 (billig och aldrig
      -- anropad: alltid väntande), i del 8 också ministral-8b-2512 (två väntande modeller, så att urvalet prövas),
      -- openai/gpt-6.1-sol, som inte tar verktyg (tools_incompatible, del 17), och anthropic/claude-fable-5-1 (353: sonnet
      -- ryms i taket 1,00 kr), som kostar mer än taket och aldrig provas (en tredje leverantör, vars nyckel saknas i del 17).
      update zeus_routing set klass = 'research', ordning = ordning + 100000 where klass = 'skriva';
      insert into zeus_routing (klass, ordning, provider, model)
      select 'skriva', f.n, f.p, f.m
        from (values (1, 'mistral', 'ministral-3b-2512'), (2, 'mistral', 'ministral-8b-2512'), (3, 'openai', 'gpt-6.1-sol'),
                     (4, 'anthropic', 'claude-fable-5-1')) f(n, p, m)
       where f.n <> 2 or del = 8;
      wz := (select id from zeus_workspaces where slug = 'zeus');
      update zeus_workspaces set status = 'aktiv', vaxel_pa = true,
             tillatna_leverantorer = array(select distinct x from unnest(tillatna_leverantorer
                                       || array(select r.provider from zeus_routing r where r.klass = 'skriva')) x)
       where id = wz;
      perform set_config('zeus.secret_fn', '1', true);
      insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
      select gen_random_uuid(), wz, r.provider, 'selftest 335', gen_random_uuid(), 'xxxx',
             case when del = 8 then 'okontrollerad' else 'fungerar' end
        from (select distinct provider from zeus_routing where klass = 'skriva') r;
      perform set_config('zeus.secret_fn', '', true);
      v := zeus_utredning_kontrollprov_behovs_335('{}'::jsonb);
      a1 := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest', 'signatur', 'selftest335:' || del,
              'ansvarig', 'zeus', 'rubrik', 'Självtest 335: incident', 'beskrivning', 'Fixtur för självtest 335. Rullas tillbaka.'));

      if del = 7 then
        if jsonb_array_length(v) = 0 then
          raise exception 'provet kräver en skrivväg med fungerande nyckel i zeus';
        end if;
        a2 := zeus_arende_oppna(jsonb_build_object('klass', 'arbete', 'kalla', 'selftest', 'signatur', 'selftest335:arbete',
                'ansvarig', 'zeus', 'rubrik', 'Självtest 335: arbete', 'beskrivning', 'Fixtur för självtest 335. Rullas tillbaka.'));
        u := zeus_utredning_starta(a1, 'selftest335');
        select * into ar from zeus_arende where id = a1;
        if u is not null then
          raise exception 'en utredning startade utan kvitto';
        elsif ar.ansvarig <> 'claude' or ar.nasta_atgard not like 'Kontrollprov behövs (335): %'
              or position((v ->> 0) in ar.nasta_atgard) = 0 or ar.nasta_atgard ~* 'nyckel' then
          raise exception 'ärendet fick % / %', ar.ansvarig, ar.nasta_atgard;
        elsif exists (select 1 from zeus_agarbeslut where bunt = 'utredning269:' || a1) then
          raise exception 'en ägarfråga skapades';
        elsif (select count(*) from zeus_sjalvandring where nyckel = 'kontrollprov:' || a1) <> 1 then
          raise exception 'väntade en loggrad';
        end if;
        -- Samma tillstånd: ingen uppdatering, ingen ny rad, ingen ägarfråga (också via 269:s svep).
        t := now() - interval '1 hour';
        update zeus_arende set uppdaterad_at = t where id = a1;
        u := zeus_utredning_starta(a1, 'selftest335');
        perform zeus_utredning_agarfraga_svep_269();
        if u is not null or (select uppdaterad_at from zeus_arende where id = a1) <> t
           or (select count(*) from zeus_sjalvandring where nyckel = 'kontrollprov:' || a1) <> 1
           or exists (select 1 from zeus_agarbeslut where bunt = 'utredning269:' || a1) then
          raise exception 'en andra körning i samma tillstånd skrev något';
        end if;
        -- Ett arbetsärende behåller ansvarig zeus (svepet tar bara arbetsärenden hos zeus) och får samma text.
        u := zeus_utredning_starta(a2, 'selftest335');
        select * into ar from zeus_arende where id = a2;
        if u is not null or ar.ansvarig <> 'zeus' or ar.nasta_atgard not like 'Kontrollprov behövs (335): %'
           or exists (select 1 from zeus_agarbeslut where bunt = 'utredning269:' || a2) then
          raise exception 'arbetsärendet fick % / %', ar.ansvarig, ar.nasta_atgard;
        end if;

      elsif del = 8 then
        if jsonb_array_length(v) <> 0 then
          raise exception 'utan fungerande nyckel gav hjälpfunktionen %', v;
        end if;
        u := zeus_utredning_starta(a1, 'selftest335');
        select * into ar from zeus_arende where id = a1;
        if u is not null or ar.ansvarig <> 'agaren' or ar.nasta_atgard not like 'Behöver ägaren (261, nyckel)%'
           or not exists (select 1 from zeus_agarbeslut where bunt = 'utredning269:' || a1 and kategori = 'nyckel') then
          raise exception 'utan fungerande nyckel: % / %', ar.ansvarig, ar.nasta_atgard;
        end if;
        -- Med fungerande nycklar men alla sådana modeller inblandade är listan tom.
        perform set_config('zeus.secret_fn', '1', true);
        update zeus_secrets set status = 'fungerar' where workspace_id = wz and label = 'selftest 335';
        perform set_config('zeus.secret_fn', '', true);
        v := zeus_utredning_kontrollprov_behovs_335('{}'::jsonb);
        if jsonb_array_length(v) = 0 then
          raise exception 'med fungerande nycklar gav hjälpfunktionen en tom lista';
        elsif jsonb_array_length(v) < 2 then
          raise exception 'provet kräver två väntande modeller (348:s skrivvägar), fann %', v;
        elsif jsonb_array_length(zeus_utredning_kontrollprov_behovs_335(jsonb_build_object('modeller', v))) <> 0 then
          raise exception 'inblandade modeller räknades som icke-inblandade';
        elsif jsonb_array_length(zeus_utredning_kontrollprov_behovs_335(jsonb_build_object('modeller', jsonb_build_array(v -> 0)))) <> jsonb_array_length(v) - 1 then
          raise exception 'en inblandad modell uteslöt fel antal';
        end if;

      elsif del = 9 then
        if jsonb_array_length(v) = 0 then
          raise exception 'provet kräver en skrivväg med fungerande nyckel i zeus';
        end if;
        u := zeus_utredning_starta(a1, 'selftest335');
        if u is not null or (select ansvarig from zeus_arende where id = a1) <> 'claude' then
          raise exception 'utgångsläget blev inte Claude';
        end if;
        -- Ett klart skriva-anrop (kvittot, som ett klart kontrollprov ger) för den första väntande modellen.
        perform set_config('zeus.moln_dispatch_av', '1', true);
        perform set_config('zeus.modellbudget_prov', '1', true);
        insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, idempotency_key, exekverare,
                                    styrkontrakt_version, styrkontrakt_sha256)
        values (wz, 'skriva', split_part(v ->> 0, '/', 1), substr(v ->> 0, length(split_part(v ->> 0, '/', 1)) + 2),
                'reserverad', 0.0001, gen_random_uuid()::text, 'selftest335', gv.version, gv.sha256)
        returning id into l;
        update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.0001, tokens_in = 40, tokens_out = 12 where id = l;
        perform set_config('zeus.modellbudget_prov', '', true);
        u := zeus_utredning_starta(a1, 'selftest335');
        if u is null or (select status from zeus_arende where id = a1) <> 'pagar'
           or (select leverantor || '/' || modell from zeus_utredning where id = u) <> (v ->> 0) then
          raise exception 'utredningen startade inte med kvittots modell (%)', v ->> 0;
        end if;

      elsif del = 10 then
        -- Den första väntande modellens kort efter ett misslyckat prov: otillgängligt, tillfälligt, nästa omförsök om 15 min.
        if jsonb_array_length(v) = 0 then
          raise exception 'provet kräver en skrivväg med fungerande nyckel i zeus';
        end if;
        select k.id, k.grupp_id, k.nyckel_satt_den into v_sec from zeus_secrets k
         where k.workspace_id = wz and k.kind = split_part(v ->> 0, '/', 1) and k.aktiv order by k.nyckel_satt_den desc, k.id limit 1;
        insert into zeus_modellanslutningar (workspace_id, provider, model, access_path, klass, capability, status, reason,
                                             provider_reason, assumption, secret_id, secret_group, secret_set_at, next_probe_at,
                                             temporary_attempts)
        values (wz, split_part(v ->> 0, '/', 1), substr(v ->> 0, length(split_part(v ->> 0, '/', 1)) + 2), 'vaxel', 'skriva',
                'tools', 'unavailable', 'temporary', 'HTTP 429', 'Startprov (335): självtest', v_sec.id, v_sec.grupp_id,
                v_sec.nyckel_satt_den, now() + interval '15 minutes', 1)
        on conflict (workspace_id, provider, model, access_path) do update
          set status = 'unavailable', reason = 'temporary', provider_reason = 'HTTP 429', next_probe_at = now() + interval '15 minutes',
              secret_id = excluded.secret_id, secret_group = excluded.secret_group, secret_set_at = excluded.secret_set_at;
        if not (zeus_utredning_kontrollprov_behovs_335('{}'::jsonb) ? (v ->> 0)) then
          raise exception 'en modell som väntar på 273:s omförsök räknades inte som väntande';
        end if;
        u := zeus_utredning_starta(a1, 'selftest335');
        select * into ar from zeus_arende where id = a1;
        if u is not null or ar.ansvarig <> 'claude' or ar.nasta_atgard not like 'Kontrollprov behövs (335): %'
           or exists (select 1 from zeus_agarbeslut where bunt = 'utredning269:' || a1) then
          raise exception 'under omförsöket: % / %', ar.ansvarig, ar.nasta_atgard;
        end if;
        -- Utan schemalagt omförsök (273 har gett upp) räknas kortet inte längre.
        update zeus_modellanslutningar set next_probe_at = null
         where workspace_id = wz and provider = split_part(v ->> 0, '/', 1)
           and model = substr(v ->> 0, length(split_part(v ->> 0, '/', 1)) + 2) and access_path = 'vaxel';
        if zeus_utredning_kontrollprov_behovs_335('{}'::jsonb) ? (v ->> 0) then
          raise exception 'ett kort utan schemalagt omförsök räknades som väntande';
        end if;

      elsif del = 11 then
        if jsonb_array_length(v) = 0 then
          raise exception 'provet kräver en skrivväg med fungerande nyckel i zeus';
        end if;
        -- a) Startvägen avstängd på tre sätt: listan är tom.
        update zeus_installningar set varde = '0' where nyckel = 'kvitto.startvag_335_per_dygn';
        v2 := zeus_utredning_kontrollprov_behovs_335('{}'::jsonb);
        update zeus_installningar set varde = '2' where nyckel = 'kvitto.startvag_335_per_dygn';
        update zeus_installningar set varde = 'false' where nyckel = 'exekverare.molnet';
        v2 := v2 || zeus_utredning_kontrollprov_behovs_335('{}'::jsonb);
        update zeus_installningar set varde = 'true' where nyckel = 'exekverare.molnet';
        update zeus_installningar set varde = 'false' where nyckel = 'vaxel.connection_recovery.v1';
        v2 := v2 || zeus_utredning_kontrollprov_behovs_335('{}'::jsonb);
        if jsonb_array_length(v2) <> 0 then
          raise exception 'med startvägen avstängd gav hjälpfunktionen %', v2;
        end if;
        -- Med brytaren av: nyckeln fungerar, så ägaren får kategori konto och vad som gäller, inte nyckelfrågan.
        u := zeus_utredning_starta(a1, 'selftest335');
        select * into ar from zeus_arende where id = a1;
        update zeus_installningar set varde = 'true' where nyckel = 'vaxel.connection_recovery.v1';
        if u is not null or ar.ansvarig <> 'agaren' or ar.nasta_atgard not like 'Behöver ägaren (335, konto): %'
           or position('startvägen för kontrollprov är avstängd' in ar.nasta_atgard) = 0 or ar.nasta_atgard ~* 'lägg till en nyckel'
           or position('Slå på startvägen för kontrollprov' in ar.nasta_atgard) = 0
           or not exists (select 1 from zeus_agarbeslut where bunt = 'utredning269:' || a1 and kategori = 'konto') then
          raise exception 'med startvägen avstängd: % / %', ar.ansvarig, ar.nasta_atgard;
        end if;
        -- b) Ett anrop i skriva det senaste dygnet (fel, inget kvitto) för den första modellen: den räknas inte.
        perform set_config('zeus.moln_dispatch_av', '1', true);
        perform set_config('zeus.modellbudget_prov', '1', true);
        insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, idempotency_key, exekverare,
                                    styrkontrakt_version, styrkontrakt_sha256)
        values (wz, 'skriva', split_part(v ->> 0, '/', 1), substr(v ->> 0, length(split_part(v ->> 0, '/', 1)) + 2),
                'reserverad', 0.0001, gen_random_uuid()::text, 'selftest335', gv.version, gv.sha256)
        returning id into l;
        update zeus_vaxel_log set status = 'fel', kostnad_sek = 0, fel = 'HTTP 500 (självtest 335)' where id = l;
        perform set_config('zeus.modellbudget_prov', '', true);
        if zeus_utredning_kontrollprov_behovs_335('{}'::jsonb) ? (v ->> 0) then
          raise exception 'en modell med trafik i skriva räknades, fast startvägen inte provar den';
        end if;

      elsif del = 12 then
        if jsonb_array_length(v) = 0 then
          raise exception 'provet kräver en skrivväg med fungerande nyckel i zeus';
        end if;
        u := zeus_utredning_starta(a1, 'selftest335');
        if u is not null or (select ansvarig from zeus_arende where id = a1) <> 'claude' then
          raise exception 'utgångsläget blev inte Claude';
        end if;
        -- Inom tidsgränsen: ingenting ändras.
        update zeus_sjalvandring set skapad_at = now() - interval '47 hours' where nyckel = 'kontrollprov:' || a1;
        u := zeus_utredning_starta(a1, 'selftest335');
        if (select ansvarig from zeus_arende where id = a1) <> 'claude' or exists (select 1 from zeus_agarbeslut where bunt = 'utredning269:' || a1) then
          raise exception 'ärendet gick till ägaren före tidsgränsen';
        end if;
        -- Efter 48 timmar utan kvitto: ägaren, med vad som är fel och vad han kan göra.
        update zeus_sjalvandring set skapad_at = now() - interval '49 hours' where nyckel = 'kontrollprov:' || a1;
        u := zeus_utredning_starta(a1, 'selftest335');
        select * into ar from zeus_arende where id = a1;
        if u is not null or ar.ansvarig <> 'agaren' or ar.nasta_atgard not like 'Behöver ägaren (335, konto): kontrollprovet för %'
           or position((v ->> 0) in ar.nasta_atgard) = 0 or ar.nasta_atgard ~* 'lägg till en nyckel' then
          raise exception 'efter tidsgränsen: % / %', ar.ansvarig, ar.nasta_atgard;
        elsif (select count(*) from zeus_agarbeslut where bunt = 'utredning269:' || a1 and kategori = 'konto'
                 and beslutsklass = 'agaratgard' and status = 'vantar' and rekommendation !~* 'lägg till en nyckel') <> 1 then
          raise exception 'ägarfrågan har fel kategori, klass eller text';
        end if;
        -- En gång: varken starta eller 269:s svep lägger en fråga till.
        u := zeus_utredning_starta(a1, 'selftest335');
        perform zeus_utredning_agarfraga_svep_269();
        if (select count(*) from zeus_agarbeslut where bunt = 'utredning269:' || a1) <> 1 then
          raise exception 'en andra ägarfråga skapades';
        end if;

      elsif del in (13, 14, 16) then
        -- Varje väntande modell får ett kort som 273 har gett upp (13, 16), eller som står i kvot eller utan krediter (14).
        if jsonb_array_length(v) = 0 then
          raise exception 'provet kräver en skrivväg med fungerande nyckel i zeus';
        end if;
        for ar in select x.m from jsonb_array_elements_text(v) x(m) loop
          select k.id, k.grupp_id, k.nyckel_satt_den into v_sec from zeus_secrets k
           where k.workspace_id = wz and k.kind = split_part(ar.m, '/', 1) and k.aktiv order by k.nyckel_satt_den desc, k.id limit 1;
          insert into zeus_modellanslutningar (workspace_id, provider, model, access_path, klass, capability, status, reason,
                                               provider_reason, provider_reset_at, assumption, secret_id, secret_group,
                                               secret_set_at, next_probe_at, temporary_attempts)
          values (wz, split_part(ar.m, '/', 1), substr(ar.m, length(split_part(ar.m, '/', 1)) + 2), 'vaxel', 'skriva', 'tools',
                  'unavailable', case when del = 14 then 'quota' else 'temporary' end, 'HTTP 429 rå leverantörstext 335',
                  case when del = 14 then now() - interval '2 hours' end, 'Startprov (335): självtest',
                  v_sec.id, v_sec.grupp_id, v_sec.nyckel_satt_den, null, 3)
          on conflict (workspace_id, provider, model, access_path) do update
            set status = 'unavailable', reason = excluded.reason, provider_reason = excluded.provider_reason,
                provider_reset_at = excluded.provider_reset_at, next_probe_at = null, temporary_attempts = 3,
                secret_id = excluded.secret_id, secret_group = excluded.secret_group, secret_set_at = excluded.secret_set_at;
        end loop;
        if del = 14 then
          -- Kvot med känd återställningstid om tre timmar: modellerna väntar, ärendet går till Claude.
          update zeus_modellanslutningar set provider_reset_at = now() + interval '3 hours'
           where workspace_id = wz and assumption = 'Startprov (335): självtest';
          if zeus_utredning_kontrollprov_behovs_335('{}'::jsonb) <> v then
            raise exception 'kvot med känd tid räknades inte som väntande: %', zeus_utredning_kontrollprov_behovs_335('{}'::jsonb);
          end if;
          u := zeus_utredning_starta(a1, 'selftest335');
          if (select ansvarig from zeus_arende where id = a1) <> 'claude' or exists (select 1 from zeus_agarbeslut where bunt = 'utredning269:' || a1) then
            raise exception 'kvot med känd tid gav en ägarfråga';
          end if;
          -- Tiden har passerat med mer än marginalen: kvoten räknas som slut, utan tid.
          update zeus_modellanslutningar set provider_reset_at = now() - interval '2 hours'
           where workspace_id = wz and assumption = 'Startprov (335): självtest';
        end if;
        if jsonb_array_length(zeus_utredning_kontrollprov_behovs_335('{}'::jsonb)) <> 0 then
          raise exception 'modeller som inte kan provas räknades som väntande';
        end if;
        v2 := zeus_utredning_kontrollprov_hinder_335('{}'::jsonb);
        if del = 16 then
          -- Ägarfrågan kan inte läggas (zeus_agarbeslut_skapa_v2 nekar en API-roll): ärendet står kvar hos Claude.
          perform set_config('request.jwt.claims', '{"role":"authenticated"}', true);
          u := zeus_utredning_starta(a1, 'selftest335');
          u := zeus_utredning_starta(a1, 'selftest335');
          perform set_config('request.jwt.claims', '', true);
          select * into ar from zeus_arende where id = a1;
          if u is not null or ar.ansvarig <> 'claude' or ar.nasta_atgard not like 'Behöver Claude (335): ägarfrågan kunde inte läggas%'
             or exists (select 1 from zeus_agarbeslut where bunt = 'utredning269:' || a1)
             or (select count(*) from zeus_sjalvandring where nyckel = 'kontrollprov_fel:' || a1
                   and length(bevis ->> 'fel') > 0 and bevis ? 'felkod') <> 1
             or position((select bevis ->> 'fel' from zeus_sjalvandring where nyckel = 'kontrollprov_fel:' || a1) in ar.nasta_atgard) > 0
             or has_table_privilege('anon', 'zeus_sjalvandring', 'select')
             or not (select relrowsecurity from pg_class where oid = 'zeus_sjalvandring'::regclass) then
            raise exception 'när frågan inte kunde läggas: % / %', ar.ansvarig, ar.nasta_atgard;
          end if;
        else
          u := zeus_utredning_starta(a1, 'selftest335');
          select * into ar from zeus_arende where id = a1;
          if u is not null or ar.ansvarig <> 'agaren' or ar.nasta_atgard not like 'Behöver ägaren (335, konto): %'
             or ar.nasta_atgard ~* 'lägg till en nyckel' or position('rå leverantörstext' in ar.nasta_atgard) > 0
             or position('HTTP 429' in ar.nasta_atgard) > 0
             or not exists (select 1 from zeus_agarbeslut where bunt = 'utredning269:' || a1 and kategori = 'konto'
                              and beslutsklass = 'agaratgard' and rekommendation !~* 'lägg till en nyckel'
                              and forklaring !~* 'rå leverantörstext') then
            raise exception 'utan väntande modell: % / %', ar.ansvarig, ar.nasta_atgard;
          elsif del = 13 and (position('kontrollprovet har misslyckats 3 gånger' in ar.nasta_atgard) = 0
                              or position('Pröva kortet under Nycklar (Pröva nu), eller pausa leverantören.' in ar.nasta_atgard) = 0
                              or position('Nyckeln behöver inte bytas.' in ar.nasta_atgard) = 0) then
            raise exception 'texten säger inte att kontrollprovet har misslyckats, eller rådet saknas: %', ar.nasta_atgard;
          elsif del = 14 and (position('kvoten hos leverantören är slut' in ar.nasta_atgard) = 0
                              or position('kvoten hos leverantören är slut till ' in ar.nasta_atgard) > 0
                              or position('Vänta tills kvoten återställs' in ar.nasta_atgard) = 0) then
            raise exception 'texten säger inte att kvoten är slut (utan passerad tid): %', ar.nasta_atgard;
          end if;
          if del = 14 then
            -- Krediterna slut: egen text och åtgärd.
            update zeus_modellanslutningar set reason = 'credits', provider_reset_at = null
             where workspace_id = wz and assumption = 'Startprov (335): självtest';
            v2 := zeus_utredning_kontrollprov_hinder_335('{}'::jsonb);
            if not exists (select 1 from jsonb_array_elements(v2) h(e)
                            where h.e ->> 'modell' = v ->> 0 and h.e ->> 'text' = 'krediterna hos leverantören är slut'
                              and h.e ->> 'atgard' = 'krediter') then
              raise exception 'krediterna slut gav %', v2;
            end if;
            -- Pausad leverantör och avstämning: egna råd, inte "pröva kortet".
            update zeus_modellanslutningar set status = 'paused', reason = 'temporary'
             where workspace_id = wz and assumption = 'Startprov (335): självtest';
            v2 := zeus_utredning_kontrollprov_hinder_335('{}'::jsonb);
            if not exists (select 1 from jsonb_array_elements(v2) h(e)
                            where h.e ->> 'modell' = v ->> 0 and h.e ->> 'text' = 'leverantören är pausad' and h.e ->> 'atgard' = 'paus') then
              raise exception 'pausad leverantör gav %', v2;
            end if;
            update zeus_modellanslutningar set status = 'reconcile'
             where workspace_id = wz and assumption = 'Startprov (335): självtest';
            v2 := zeus_utredning_kontrollprov_hinder_335('{}'::jsonb);
            if not exists (select 1 from jsonb_array_elements(v2) h(e)
                            where h.e ->> 'modell' = v ->> 0 and h.e ->> 'atgard' = 'avstamning') then
              raise exception 'avstämning gav %', v2;
            end if;
          end if;
        end if;

      elsif del = 15 then
        if jsonb_array_length(v) = 0 then
          raise exception 'provet kräver en skrivväg med fungerande nyckel i zeus';
        end if;
        u := zeus_utredning_starta(a1, 'selftest335');
        -- En tidigare episod för 100 timmar sedan, sedan en utredning som misslyckades för två timmar sedan.
        update zeus_sjalvandring set skapad_at = now() - interval '100 hours' where nyckel = 'kontrollprov:' || a1;
        insert into zeus_utredning (arende_id, forsok, status, leverantor, modell, tak_sek, skapad_at, avslutad_at)
        values (a1, 1, 'misslyckad', 'selftest', 'selftest-335', 1, now() - interval '3 hours', now() - interval '2 hours');
        u := zeus_utredning_starta(a1, 'selftest335');
        select * into ar from zeus_arende where id = a1;
        if u is not null or ar.ansvarig <> 'claude' or exists (select 1 from zeus_agarbeslut where bunt = 'utredning269:' || a1) then
          raise exception 'ett nytt väntande gick direkt till ägaren: % / %', ar.ansvarig, ar.nasta_atgard;
        elsif (select count(*) from zeus_sjalvandring where nyckel = 'kontrollprov:' || a1 and skapad_at > now() - interval '2 hours') <> 1 then
          raise exception 'det nya väntandet fick ingen loggrad (klockan startade inte)';
        end if;
        -- Den nya klockan: efter 49 timmar från den nya raden går ärendet till ägaren.
        update zeus_sjalvandring set skapad_at = now() - interval '1 hour'
         where nyckel = 'kontrollprov:' || a1 and skapad_at > now() - interval '2 hours';
        u := zeus_utredning_starta(a1, 'selftest335');
        if (select ansvarig from zeus_arende where id = a1) <> 'claude' then
          raise exception 'klockan räknade från den gamla episoden';
        end if;

      elsif del = 17 then
        -- En skrivmodell som aldrig kan väljas (tar inte verktyg) med fungerande nyckel, och en annan modell (m2).
        v_verktyg := (select r.provider || '/' || r.model from zeus_modell_ranking('zeus', 'skriva', true) r
                       where r.reason = 'tools_incompatible' order by r.ordning limit 1);
        if v_verktyg is null then
          raise exception 'provet kräver en skrivmodell utan verktyg (348:s skrivväg openai/gpt-6.1-sol)';
        else
          v_m2 := (select x.m from jsonb_array_elements_text(v) x(m) where split_part(x.m, '/', 1) <> split_part(v_verktyg, '/', 1) limit 1);
          if v_m2 is null then
            raise exception 'provet kräver en väntande modell hos en annan leverantör än %', v_verktyg;
          end if;
          -- a) Nycklar: fungerar hos verktygsmodellens och m2:s leverantörer, fel hos övriga. m2:s kort har gett upp.
          perform set_config('zeus.secret_fn', '1', true);
          update zeus_secrets set status = case when kind in (split_part(v_verktyg, '/', 1), split_part(v_m2, '/', 1)) then 'fungerar'
                                                else 'fel_nyckel' end
           where workspace_id = wz and label = 'selftest 335';
          perform set_config('zeus.secret_fn', '', true);
          select k.id, k.grupp_id, k.nyckel_satt_den into v_sec from zeus_secrets k
           where k.workspace_id = wz and k.kind = split_part(v_m2, '/', 1) and k.aktiv order by k.nyckel_satt_den desc, k.id limit 1;
          insert into zeus_modellanslutningar (workspace_id, provider, model, access_path, klass, capability, status, reason,
                                               assumption, secret_id, secret_group, secret_set_at, next_probe_at, temporary_attempts)
          values (wz, split_part(v_m2, '/', 1), substr(v_m2, length(split_part(v_m2, '/', 1)) + 2), 'vaxel', 'skriva', 'tools',
                  'unavailable', 'temporary', 'Startprov (335): självtest', v_sec.id, v_sec.grupp_id, v_sec.nyckel_satt_den, null, 3)
          on conflict (workspace_id, provider, model, access_path) do update
            set status = 'unavailable', reason = 'temporary', next_probe_at = null, temporary_attempts = 3,
                secret_id = excluded.secret_id, secret_group = excluded.secret_group, secret_set_at = excluded.secret_set_at;
          v2 := zeus_utredning_kontrollprov_hinder_335('{}'::jsonb);
          if exists (select 1 from jsonb_array_elements(v2) h(e) where h.e ->> 'modell' = v_verktyg) then
            raise exception 'en modell utan verktyg räknades som hinder: %', v2;
          end if;
          u := zeus_utredning_starta(a1, 'selftest335');
          select * into ar from zeus_arende where id = a1;
          if ar.ansvarig <> 'agaren' or ar.nasta_atgard not like 'Behöver ägaren (335, konto): %'
             or position('Nyckeln behöver inte bytas' in ar.nasta_atgard) > 0
             or position(' en fungerande nyckel.' in ar.nasta_atgard) = 0 then
            raise exception 'med en nyckelbrist och m2:s hinder: % / %', ar.ansvarig, ar.nasta_atgard;
          end if;
          -- b) Bara verktygsmodellen har en fungerande nyckel: listan är tom och ägaren får kategori nyckel.
          perform set_config('zeus.secret_fn', '1', true);
          update zeus_secrets set status = case when kind = split_part(v_verktyg, '/', 1) then 'fungerar' else 'fel_nyckel' end
           where workspace_id = wz and label = 'selftest 335';
          perform set_config('zeus.secret_fn', '', true);
          a2 := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest', 'signatur', 'selftest335:17b',
                  'ansvarig', 'zeus', 'rubrik', 'Självtest 335: nyckelbrist', 'beskrivning', 'Fixtur för självtest 335. Rullas tillbaka.'));
          if jsonb_array_length(zeus_utredning_kontrollprov_hinder_335('{}'::jsonb)) <> 0 then
            raise exception 'hinderlistan är inte tom: %', zeus_utredning_kontrollprov_hinder_335('{}'::jsonb);
          end if;
          u := zeus_utredning_starta(a2, 'selftest335');
          select * into ar from zeus_arende where id = a2;
          if u is not null or ar.ansvarig <> 'agaren' or ar.nasta_atgard not like 'Behöver ägaren (261, nyckel)%'
             or not exists (select 1 from zeus_agarbeslut where bunt = 'utredning269:' || a2 and kategori = 'nyckel') then
            raise exception 'en verklig nyckelbrist gav % / %', ar.ansvarig, ar.nasta_atgard;
          end if;
        end if;
      end if;
      raise exception using errcode = 'ZK335', message = 'prov 335 rullas tillbaka';
    exception
      when sqlstate 'ZK335' then null;
      when others then m[del] := left(coalesce(m[del], sqlerrm), 500);
    end;
  end loop;
  perform set_config('request.jwt.claims', '', true);
  return query select rubriker[i], m[i] is null, coalesce(m[i], 'ok') from generate_series(1, 18) i;
end $function$;

-- ================================================================ 7. självtest
create or replace function zeus_selftest_routning_skriva_353()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  msg text;
  n int;
  t int;
  i int;
  w uuid;
  wz uuid;
  l uuid;
  a uuid;
  v jsonb;
  val jsonb;
  gv record;
  r record;
  v_slug text;
  del int;
  kr numeric;
  mimo constant text := 'mimo-v2.6-pro';
begin
  -- 1. Routningen: xiaomi_mimo står i skriva exakt en gång, direkt före gpt-6-luna, som står sist; skriva är tät.
  test := 'xiaomi_mimo/mimo-v2.6-pro står i skriva en gång, direkt före gpt-6-luna sist; skriva är tät';
  ok := (select count(*) from zeus_routing where klass = 'skriva' and provider = 'xiaomi_mimo' and model = mimo) = 1
    and (select count(*) from zeus_routing where klass = 'skriva' and provider = 'openai' and model = 'gpt-6-luna') = 1
    and (select string_agg(provider || '/' || model, ' ' order by ordning desc)
           from (select * from zeus_routing where klass = 'skriva' order by ordning desc limit 2) x)
        = 'openai/gpt-6-luna xiaomi_mimo/' || mimo
    and not exists (select 1 from (select ordning, row_number() over (order by ordning) as ny
                                     from zeus_routing where klass = 'skriva') x where x.ordning <> x.ny);
  detalj := case when ok then 'ok' else coalesce((select string_agg(ordning || ':' || provider || '/' || model, ' ' order by ordning)
                                                    from zeus_routing where klass = 'skriva'), 'skriva är tom') end;
  return next;

  -- 2. MiMo går att välja i skriva och ta verktyg: aktivt pris, implementerad och aktiv leverantör, 266:s lista, och 279:s
  --    rankning ger inte tools_incompatible, active_price_missing, adapter_missing eller provider_unavailable. Kontrollprovets
  --    värsta fall (335:s formel) ryms i 335:s tak, 1,00 kr efter 353.
  msg := null;
  if not exists (select 1 from zeus_model_prices_idag where provider = 'xiaomi_mimo' and model = mimo and aktiv
                   and sek_per_mtok_in is not null and sek_per_mtok_out is not null) then
    msg := 'mimo saknar aktivt pris';
  elsif not zeus_utredning_verktygskompatibel('xiaomi_mimo', mimo) or not ('xiaomi_mimo' = any(zeus_vaxel_implementerade()))
        or not exists (select 1 from zeus_providers where id = 'xiaomi_mimo' and aktiv) then
    msg := 'mimo tar inte verktyg, saknar adapter eller är avstängd';
  elsif not exists (select 1 from zeus_modell_ranking('zeus', 'skriva', true) x
                     where x.provider = 'xiaomi_mimo' and x.model = mimo
                       and x.reason not in ('tools_incompatible', 'active_price_missing', 'adapter_missing', 'provider_unavailable')) then
    msg := 'mimo saknas i rankningen för skriva eller kan aldrig väljas';
  elsif (select 3 * (1000 * sek_per_mtok_in + 1000 * sek_per_mtok_out) / 1000000 from zeus_model_prices_idag
          where provider = 'xiaomi_mimo' and model = mimo) > 1.00 then
    msg := 'mimos kontrollprov ryms inte i 335:s tak 1,00 kr';
  end if;
  test := 'mimo kan rankas i skriva med verktyg (pris, adapter, 266, 279), och kontrollprovet ryms i 335:s tak';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. 335:s startväg provar först den väg vars senaste startprov ligger längst bak (aldrig provad först), inom
  --    dygnstaket. Taket 1 prov per dygn, så att bara den första vägen i ordningen provas (kostnadstaket 1,00 kr ryms av
  --    alla fyra). Provets egna skrivvägar i en isolerad testyta; allt rullas tillbaka. Startproven för 26-31 timmar
  --    sedan räknas inte mot dygnstaket.
  --    a) mistral, deepseek och luna provades för 26-30 timmar sedan, mimo aldrig: bara mimo provas.
  --    b) deepseek provades för längst sedan: bara deepseek provas.
  msg := null;
  foreach del in array array[1, 2] loop
    begin
      update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
      update zeus_installningar set varde = 'true' where nyckel in ('vaxel.connection_recovery.v1', 'exekverare.molnet');
      update zeus_installningar set varde = '1' where nyckel = 'kvitto.startvag_335_per_dygn';
      update zeus_routing set klass = 'research', ordning = ordning + 100000 where klass = 'skriva';
      insert into zeus_routing (klass, ordning, provider, model)
      values ('skriva', 1, 'mistral', 'mistral-small-2603'), ('skriva', 2, 'deepseek', 'deepseek-flash'),
             ('skriva', 3, 'xiaomi_mimo', mimo), ('skriva', 4, 'openai', 'gpt-6-luna');
      v_slug := 'selftest-353-' || left(gen_random_uuid()::text, 20);
      insert into zeus_workspaces (slug, name, mandate, monthly_budget_sek, status, is_test, vaxel_pa, tillatna_leverantorer)
      values (v_slug, '353 isolerad testyta', 'autonom', 100, 'aktiv', true, true,
              array(select distinct q.provider from zeus_routing q where q.klass = 'skriva'))
      returning id into w;
      perform set_config('zeus.secret_fn', '1', true);
      insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
      select gen_random_uuid(), w, p, 'selftest 353', gen_random_uuid(), 'xxxx', 'fungerar'
        from unnest(array['mistral', 'deepseek', 'xiaomi_mimo', 'openai']) p;
      perform set_config('zeus.secret_fn', '', true);
      for r in select * from (values ('mistral', 'mistral-small-2603', 30, 28), ('deepseek', 'deepseek-flash', 28, 31),
                                     ('openai', 'gpt-6-luna', 26, 26), ('xiaomi_mimo', mimo, null, 27)) f(p, m, h1, h2) loop
        if (case when del = 1 then r.h1 else r.h2 end) is not null then
          insert into zeus_sjalvandring (vad, nyckel, fran, till, motivering, bevis, skapad_at)
          values ('utredning', 'startvag335:' || v_slug || ':' || r.p || '/' || r.m, 'ospårad', 'ready_to_probe',
                  'Självtest 353: ett tidigare startprov.', jsonb_build_object('varsta_kr', 0.01),
                  now() - make_interval(hours => case when del = 1 then r.h1 else r.h2 end));
        end if;
      end loop;
      if (select count(*) from zeus_kvitto_startvag_kandidater_335(v_slug) k where k.behov = 'prov' and k.tyst) <> 4 then
        raise exception 'provet kräver fyra provbara skrivvägar, fann %',
          (select count(*) from zeus_kvitto_startvag_kandidater_335(v_slug) k where k.behov = 'prov' and k.tyst);
      end if;
      v := zeus_kvitto_startvag_skriva_335(v_slug);
      if (v ->> 'lagda')::int <> 1
         or (select string_agg(provider || '/' || model, ' ') from zeus_modellanslutningar where workspace_id = w)
            is distinct from (case when del = 1 then 'xiaomi_mimo/' || mimo else 'deepseek/deepseek-flash' end) then
        raise exception 'del %: startvägen lade % (%)', del,
          coalesce((select string_agg(provider || '/' || model, ' ' order by provider) from zeus_modellanslutningar where workspace_id = w), 'inget'), v;
      end if;
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm <> 'zeus_selftest_rollback' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
  end loop;
  test := '335:s startväg provar först den väg vars senaste startprov ligger längst bak, inom taket';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 4-6. Utredningarnas val (zeus_utredning_valj_modell) i arbetsytan zeus, med provets skrivvägar sonnet, mistral,
  --    deepseek och mimo, nya nycklar för varje leverantör (epok nu: driftens kvitton och fel räknas inte), driftens
  --    anslutningskort flyttade till en isolerad testyta, och ett klart skriva-kvitto för var och en. Mistral och mimo har
  --    fått två utredningar fler de senaste sju dygnen än deepseek (driftens utredningar räknas med); sonnet kostar mer än
  --    tre gånger den billigaste. Allt rullas tillbaka.
  --    4: deepseek väljs (minst använd familj i poolen), också när sonnet har färre; med deepseek inblandad väljs mistral
  --       eller mimo.
  --    5: ett fel före transporten hindrar inte deepseek; ett riktigt fel efter kvittot gör det (som Växeln).
  --    6: ett underkänt anrop sänker deepseeks godkännandegrad under den billigastes: deepseek väljs inte.
  for del in 4..6 loop
    msg := null;
    begin
      select version, sha256 into gv from zeus_styrkontrakt_aktiv();
      wz := (select id from zeus_workspaces where slug = 'zeus');
      insert into zeus_workspaces (slug, name, mandate, monthly_budget_sek, status, is_test, vaxel_pa, tillatna_leverantorer)
      values ('selftest-353-' || left(gen_random_uuid()::text, 20), '353 kort undan', 'autonom', 100, 'aktiv', true, false, '{}')
      returning id into w;
      update zeus_modellanslutningar set workspace_id = w where workspace_id = wz;
      update zeus_routing set klass = 'research', ordning = ordning + 100000 where klass = 'skriva';
      insert into zeus_routing (klass, ordning, provider, model)
      values ('skriva', 1, 'anthropic', 'claude-sonnet-5-5'), ('skriva', 2, 'mistral', 'mistral-small-2603'),
             ('skriva', 3, 'deepseek', 'deepseek-flash'), ('skriva', 4, 'xiaomi_mimo', mimo);
      update zeus_workspaces set status = 'aktiv', vaxel_pa = true,
             tillatna_leverantorer = array(select distinct x from unnest(tillatna_leverantorer
                                       || array(select q.provider from zeus_routing q where q.klass = 'skriva')) x)
       where id = wz;
      perform set_config('zeus.secret_fn', '1', true);
      insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
      select gen_random_uuid(), wz, p.id, 'selftest 353', gen_random_uuid(), 'xxxx', 'fungerar' from zeus_providers p;
      perform set_config('zeus.secret_fn', '', true);
      perform set_config('zeus.moln_dispatch_av', '1', true);
      perform set_config('zeus.modellbudget_prov', '1', true);
      for r in select * from (values ('anthropic', 'claude-sonnet-5-5'), ('mistral', 'mistral-small-2603'),
                                     ('deepseek', 'deepseek-flash'), ('xiaomi_mimo', mimo)) f(p, m) loop
        -- Kvittona får de lägsta id:na, så att ett fel i samma transaktion (samma created_at) räknas som senare.
        insert into zeus_vaxel_log (id, workspace_id, klass, provider, model, status, kostnad_sek, idempotency_key, exekverare,
                                    styrkontrakt_version, styrkontrakt_sha256)
        values (('00000000-0000-4000-8000-' || lpad(md5(r.p), 12, '0'))::uuid, wz, 'skriva', r.p, r.m, 'reserverad', 0.0001,
                gen_random_uuid()::text, 'selftest353', gv.version, gv.sha256)
        returning id into l;
        update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.0001, tokens_in = 40, tokens_out = 12 where id = l;
        if del = 6 and r.p = 'deepseek' then
          update zeus_vaxel_log set godkand = false where id = l;
        end if;
      end loop;
      -- Utredningar de senaste sju dygnen (driftens räknas med): mistral och mimo får t, deepseek högst t - 2.
      t := (select coalesce(max(c), 0) + 2 from (select count(*) c from zeus_utredning u
              where u.leverantor in ('mistral', 'deepseek', 'xiaomi_mimo') and u.skapad_at > now() - interval '7 days'
              group by u.leverantor) x);
      for r in select * from (values ('mistral', 'mistral-small-2603'), ('xiaomi_mimo', mimo)) f(p, m) loop
        n := t - (select count(*) from zeus_utredning u where u.leverantor = r.p and u.skapad_at > now() - interval '7 days');
        for i in 1..n loop
          a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest',
                 'signatur', 'selftest353:' || del || ':' || r.p || ':' || i, 'ansvarig', 'zeus', 'rubrik', 'Självtest 353',
                 'beskrivning', 'Fixtur för självtest 353. Rullas tillbaka.'));
          insert into zeus_utredning (arende_id, forsok, status, leverantor, modell, tak_sek, avslutad_at)
          values (a, 1, 'klar', r.p, r.m, 1, now());
        end loop;
      end loop;
      if del = 4 then
        val := zeus_utredning_valj_modell('{"leverantorer": [], "modeller": []}'::jsonb);
        if val ->> 'leverantor' is distinct from 'deepseek' or (val ->> 'avslappad')::boolean then
          raise exception 'valet blev % (väntat deepseek, minst använd familj i poolen)', val;
        end if;
        val := zeus_utredning_valj_modell('{"leverantorer": ["deepseek"], "modeller": []}'::jsonb);
        if val is null or val ->> 'leverantor' not in ('mistral', 'xiaomi_mimo') or (val ->> 'avslappad')::boolean then
          raise exception 'med deepseek inblandad blev valet % (väntat mistral eller mimo)', val;
        end if;
      elsif del = 5 then
        insert into zeus_vaxel_log (id, workspace_id, klass, provider, model, status, kostnad_sek, idempotency_key, exekverare,
                                    styrkontrakt_version, styrkontrakt_sha256)
        values ('ffffffff-0000-4000-8000-000000000001', wz, 'skriva', 'deepseek', 'deepseek-flash', 'reserverad', 0.0001,
                gen_random_uuid()::text, 'selftest353', gv.version, gv.sha256)
        returning id into l;
        update zeus_vaxel_log set status = 'fel', kostnad_sek = 0, fel = 'operation_gate_before_transport' where id = l;
        val := zeus_utredning_valj_modell('{"leverantorer": [], "modeller": []}'::jsonb);
        if val ->> 'leverantor' is distinct from 'deepseek' then
          raise exception 'ett fel före transporten hindrade deepseek: %', val;
        end if;
        insert into zeus_vaxel_log (id, workspace_id, klass, provider, model, status, kostnad_sek, idempotency_key, exekverare,
                                    styrkontrakt_version, styrkontrakt_sha256)
        values ('7fffffff-0000-4000-8000-000000000001', wz, 'skriva', 'deepseek', 'deepseek-flash', 'reserverad', 0.0001,
                gen_random_uuid()::text, 'selftest353', gv.version, gv.sha256)
        returning id into l;
        update zeus_vaxel_log set status = 'fel', kostnad_sek = 0.0001, fel = 'leverantor_fel: 500' where id = l;
        val := zeus_utredning_valj_modell('{"leverantorer": [], "modeller": []}'::jsonb);
        if val is null or val ->> 'leverantor' = 'deepseek' then
          raise exception 'en modell vars senaste anrop föll valdes: %', val;
        end if;
      else
        val := zeus_utredning_valj_modell('{"leverantorer": [], "modeller": []}'::jsonb);
        if val is null or val ->> 'leverantor' = 'deepseek' then
          raise exception 'en modell med lägre godkännandegrad än den billigaste valdes: %', val;
        end if;
      end if;
      perform set_config('zeus.modellbudget_prov', '', true);
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
    end;
    test := case del
      when 4 then 'utredningarnas val: minst använd familj inom tre gånger den billigastes kostnad; inblandad familj sist'
      when 5 then 'utredningarnas val: inte en modell vars senaste skriva-anrop föll (fel före transporten räknas inte)'
      else 'utredningarnas val: inte en modell med lägre godkännandegrad än den billigaste' end;
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
  end loop;

  -- 7. Rättigheter: valet är security definer och bara postgres kör det; startvägen, de ersatta självtesterna och detta
  --    självtest kan inte köras av API-rollerna.
  test := 'valet, startvägen och självtesterna har driftens ägare och rättigheter';
  ok := not exists (select 1 from pg_proc p
                     where p.oid in ('zeus_utredning_valj_modell(jsonb)'::regprocedure, 'zeus_kvitto_startvag_skriva_335(text)'::regprocedure,
                                     'zeus_kvitto_startvag_kandidater_335(text)'::regprocedure,
                                     'zeus_utredning_kontrollprov_hinder_335(jsonb)'::regprocedure,
                                     'zeus_selftest_nya_leverantorer_225()'::regprocedure, 'zeus_selftest_utan_sparr_241()'::regprocedure,
                                     'zeus_selftest_kontrollprov_335()'::regprocedure, 'zeus_selftest_routning_skriva_353()'::regprocedure)
                       and (pg_get_userbyid(p.proowner) <> 'postgres' or p.proacl::text <> '{postgres=X/postgres}'
                            or p.proconfig is distinct from array['search_path=public']
                            or has_function_privilege('anon', p.oid, 'execute')
                            or has_function_privilege('authenticated', p.oid, 'execute')
                            or has_function_privilege('service_role', p.oid, 'execute')))
    and (select prosecdef from pg_proc where oid = 'zeus_utredning_valj_modell(jsonb)'::regprocedure)
    and (select prosecdef from pg_proc where oid = 'zeus_kvitto_startvag_skriva_335(text)'::regprocedure)
    and (select bool_and(prosecdef and provolatile = 's') from pg_proc
          where oid in ('zeus_kvitto_startvag_kandidater_335(text)'::regprocedure, 'zeus_utredning_kontrollprov_hinder_335(jsonb)'::regprocedure))
    and not (select prosecdef from pg_proc where oid = 'zeus_selftest_routning_skriva_353()'::regprocedure);
  detalj := case when ok then 'ok' else 'fel ägare, ACL, search_path eller security' end; return next;

  -- 8. 335:s kostnadstak är 1,00 kr i värsta fall per arbetsyta och rullande dygn (Tobias 2026-11-25: "353, mimo skall
  --    få skriva och kontrollprov upp till 1 kr"; 335: 0,05 kr). Provets egna skrivvägar sonnet (0,396 kr i dag, över det
  --    gamla taket) och claude-fable-5-1 (1,98 kr, över det nya); allt rullas tillbaka.
  --    a) I en isolerad testyta har dygnets startade prov 1,00 kr minus sonnets värsta fall: sonnet ryms och provas, dygnet
  --       når 1,00 kr, och en andra körning lägger inget. Fable är aldrig kandidat.
  --    b) Ett öre mer: sonnet skulle ta dygnet över 1,00 kr och provas inte.
  --    c) I arbetsytan zeus (nya nycklar, driftens kort undan, ett fallerat skriva-anrop för sonnet, så att sonnet inte
  --       provas nu och står bland hindren): ägarens hindertext för fable nämner taket 1,00 kr (åtgärd manuellt); sonnet
  --       står där med åtgärden prov, aldrig manuellt.
  msg := null;
  foreach del in array array[1, 2, 3] loop
    begin
      update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
      update zeus_installningar set varde = 'true' where nyckel in ('vaxel.connection_recovery.v1', 'exekverare.molnet');
      update zeus_installningar set varde = '6' where nyckel = 'kvitto.startvag_335_per_dygn';
      update zeus_routing set klass = 'research', ordning = ordning + 100000 where klass = 'skriva';
      insert into zeus_routing (klass, ordning, provider, model)
      values ('skriva', 1, 'anthropic', 'claude-sonnet-5-5'), ('skriva', 2, 'anthropic', 'claude-fable-5-1');
      if del in (1, 2) then
        v_slug := 'selftest-353-' || left(gen_random_uuid()::text, 20);
        insert into zeus_workspaces (slug, name, mandate, monthly_budget_sek, status, is_test, vaxel_pa, tillatna_leverantorer)
        values (v_slug, '353 isolerad testyta (taket)', 'autonom', 100, 'aktiv', true, true, array['anthropic'])
        returning id into w;
        perform set_config('zeus.secret_fn', '1', true);
        insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
        values (gen_random_uuid(), w, 'anthropic', 'selftest 353', gen_random_uuid(), 'xxxx', 'fungerar');
        perform set_config('zeus.secret_fn', '', true);
        kr := (select k.varsta_kr from zeus_kvitto_startvag_kandidater_335(v_slug) k
                where k.provider = 'anthropic' and k.model = 'claude-sonnet-5-5' and k.behov = 'prov' and k.tyst);
        if kr is null or kr <= 0.05 or kr > 1.00 then
          raise exception 'provet kräver sonnet som kandidat med värsta fall över 0,05 och högst 1,00 kr, fann %', kr;
        elsif exists (select 1 from zeus_kvitto_startvag_kandidater_335(v_slug) k where k.model = 'claude-fable-5-1' or k.varsta_kr > 1.00) then
          raise exception 'en väg med värsta fall över 1,00 kr (fable) är kandidat';
        end if;
        insert into zeus_sjalvandring (vad, nyckel, fran, till, motivering, bevis, skapad_at)
        values ('utredning', 'startvag335:' || v_slug || ':selftest/353', 'ospårad', 'ready_to_probe',
                'Självtest 353: dygnets tidigare startprov.',
                jsonb_build_object('varsta_kr', 1.00 - kr + case when del = 2 then 0.01 else 0 end), now() - interval '1 hour');
        v := zeus_kvitto_startvag_skriva_335(v_slug);
        if del = 1 then
          if (v ->> 'lagda')::int <> 1 or (v ->> 'dygn_kr')::numeric <> 1.00
             or (select string_agg(provider || '/' || model, ' ') from zeus_modellanslutningar where workspace_id = w)
                is distinct from 'anthropic/claude-sonnet-5-5' then
            raise exception 'a: sonnet (% kr) rymdes inte under taket 1,00 kr: %', kr, v;
          end if;
          v := zeus_kvitto_startvag_skriva_335(v_slug);
          if (v ->> 'lagda')::int <> 0 or (select count(*) from zeus_modellanslutningar where workspace_id = w) <> 1 then
            raise exception 'a: en andra körning gick över taket 1,00 kr: %', v;
          end if;
        elsif (v ->> 'lagda')::int <> 0 or exists (select 1 from zeus_modellanslutningar where workspace_id = w) then
          raise exception 'b: sonnet tog dygnet över 1,00 kr: %', v;
        end if;
      else
        wz := (select id from zeus_workspaces where slug = 'zeus');
        insert into zeus_workspaces (slug, name, mandate, monthly_budget_sek, status, is_test, vaxel_pa, tillatna_leverantorer)
        values ('selftest-353-' || left(gen_random_uuid()::text, 20), '353 kort undan', 'autonom', 100, 'aktiv', true, false, '{}')
        returning id into w;
        update zeus_modellanslutningar set workspace_id = w where workspace_id = wz;
        update zeus_workspaces set status = 'aktiv', vaxel_pa = true,
               tillatna_leverantorer = array(select distinct x from unnest(tillatna_leverantorer || array['anthropic']) x)
         where id = wz;
        perform set_config('zeus.secret_fn', '1', true);
        insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
        values (gen_random_uuid(), wz, 'anthropic', 'selftest 353', gen_random_uuid(), 'xxxx', 'fungerar');
        perform set_config('zeus.secret_fn', '', true);
        select version, sha256 into gv from zeus_styrkontrakt_aktiv();
        perform set_config('zeus.moln_dispatch_av', '1', true);
        perform set_config('zeus.modellbudget_prov', '1', true);
        insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, idempotency_key, exekverare,
                                    styrkontrakt_version, styrkontrakt_sha256)
        values (wz, 'skriva', 'anthropic', 'claude-sonnet-5-5', 'reserverad', 0.0001, gen_random_uuid()::text, 'selftest353',
                gv.version, gv.sha256)
        returning id into l;
        update zeus_vaxel_log set status = 'fel', kostnad_sek = 0, fel = 'HTTP 500 (självtest 353)' where id = l;
        perform set_config('zeus.modellbudget_prov', '', true);
        v := zeus_utredning_kontrollprov_hinder_335('{}'::jsonb);
        if not exists (select 1 from jsonb_array_elements(v) e
                        where e ->> 'modell' = 'anthropic/claude-fable-5-1' and e ->> 'atgard' = 'manuellt'
                          and e ->> 'text' like '%mer än taket 1,00 kr per dygn') then
          raise exception 'c: ägarens hinder för fable nämner inte taket 1,00 kr: %', v;
        elsif not exists (select 1 from jsonb_array_elements(v) e
                           where e ->> 'modell' = 'anthropic/claude-sonnet-5-5' and e ->> 'atgard' = 'prov')
              or exists (select 1 from jsonb_array_elements(v) e
                          where e ->> 'modell' = 'anthropic/claude-sonnet-5-5' and e ->> 'atgard' = 'manuellt') then
          raise exception 'c: sonnet (under taket 1,00 kr) står inte bland hindren med åtgärden prov: %', v;
        end if;
      end if;
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm <> 'zeus_selftest_rollback' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
  end loop;
  test := '335:s kostnadstak är 1,00 kr per arbetsyta och dygn: en väg som ryms provas, en som tar dygnet över taket inte';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
end $$;
revoke all on function zeus_selftest_routning_skriva_353() from public, anon, authenticated, service_role;

-- ================================================================ 8. efterkontroll
do $efter353$
declare f record;
begin
  for f in select * from (values
      ('public.zeus_utredning_valj_modell(jsonb)', '40edda47aa8c62bde1ebf27d6b9f80d1', true, 'v'),
      ('public.zeus_kvitto_startvag_skriva_335(text)', '2751a54cfc286a9d91fbc9bcd0551f9d', true, 'v'),
      ('public.zeus_selftest_nya_leverantorer_225()', '927abb06a85a37671c1af67f0b9e968a', false, 'v'),
      ('public.zeus_selftest_utan_sparr_241()', 'e058f0f56c4d45bc7dc337c37102b61e', false, 'v'),
      ('public.zeus_selftest_kontrollprov_335()', 'f2360777e7e864c24a3df4f3a4d88d5c', true, 'v'),
      ('public.zeus_kvitto_startvag_kandidater_335(text)', 'f2eb120a49d7db56046993c70e3fb841', true, 's'),
      ('public.zeus_utredning_kontrollprov_hinder_335(jsonb)', 'eb61004a2594eeeab8d9897b57439da5', true, 's')
    ) as v(signatur, md5, definer, vol)
  loop
    if not exists (select 1 from pg_proc p
                    where p.oid = to_regprocedure(f.signatur) and md5(pg_get_functiondef(p.oid)) = f.md5
                      and p.proacl::text = '{postgres=X/postgres}' and p.prosecdef = f.definer
                      and pg_get_userbyid(p.proowner) = 'postgres'
                      and p.proconfig = array['search_path=public'] and p.provolatile = f.vol) then
      raise exception 'zeus_spärr: 353: % blev inte den väntade versionen', f.signatur;
    end if;
  end loop;
  if not exists (select 1 from zeus_installningar where nyckel = 'kvitto.startvag_335_per_dygn'
                   and beskrivning like '%högst 1,00 kr i värsta fall per arbetsyta och dygn (353, Tobias 2026-11-25).') then
    raise exception 'zeus_spärr: 353: beskrivningen av kvitto.startvag_335_per_dygn säger inte taket 1,00 kr';
  end if;
  if not exists (select 1 from pg_proc p where p.oid = to_regprocedure('public.zeus_selftest_routning_skriva_353()')
                   and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = '{postgres=X/postgres}'
                   and not p.prosecdef and p.proconfig = array['search_path=public']) then
    raise exception 'zeus_spärr: 353: självtestet har fel ägare, ACL, security eller search_path';
  end if;
  if (select count(*) from zeus_routing where klass = 'skriva' and provider = 'xiaomi_mimo' and model = 'mimo-v2.6-pro') <> 1
     or (select string_agg(provider || '/' || model, ' ' order by ordning desc)
           from (select * from zeus_routing where klass = 'skriva' order by ordning desc limit 2) x)
        is distinct from 'openai/gpt-6-luna xiaomi_mimo/mimo-v2.6-pro'
     or exists (select 1 from (select ordning, row_number() over (order by ordning) as ny from zeus_routing where klass = 'skriva') x
                 where x.ordning <> x.ny) then
    raise exception 'zeus_spärr: 353: skriva har inte mimo direkt före luna sist, eller har hål i ordningen';
  end if;
end $efter353$;
