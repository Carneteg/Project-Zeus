-- 335: kontrollprov i stället för ägarfrågor om nyckel. Utredningarnas modellval (261/279) får en startväg för
-- arbetsytan zeus och klassen skriva, och ett ärende vars utredning bara saknar ett kvitto går till Claude, inte till
-- ägaren.
--
-- Underlag: scratchpad-utredningen UTREDNING-M-SPAR-2026-11-17, avsnitt M3 och M4, och en SELECT-läsning i drift
-- 2026-11-17. Tobias fick 14-17 november sju ägarfrågor (bunt utredning269:*, kategori nyckel) om att lägga till en
-- nyckel, och svarade ja på alla utan att något hände: fungerande nycklar fanns hela tiden (deepseek, openai, vertex,
-- mimo). Orsaken: zeus_utredning_valj_modell (279) kräver ett färskt skriva-kvitto i arbetsytan zeus, och bara två
-- modeller (sonnet, mistral) har någonsin fått trafik där. När båda är inblandade eller spärrade ger valet null, och
-- zeus_utredning_starta (261/269/284) frågar då ägaren om en nyckel. En modell med fungerande nyckel men utan kvitto
-- (i drift deepseek-flash i skriva) får aldrig trafik och därmed aldrig något kvitto, och kontrollprov kan i dag bara
-- ägaren starta ("Pröva nu" på ett kort som redan finns). Startvägen 287/295 gäller bara arbetsytan projekt och
-- koda-klasserna, och bara vägar som har fungerat de senaste 30 dygnen.
--
-- Del 1 (rotorsaken): zeus_kvitto_startvag_skriva_335 lägger eller väcker ett kontrollprov i 273:s befintliga kö för
-- modeller som står i routningen för skriva, har aktivt pris och en nyckel i status fungerar men saknar ett färskt
-- skriva-kvitto i arbetsytan. Villkoret är att nyckeln fungerar, inte att vägen har fungerat de senaste 30 dygnen.
-- Som 287/295 läggs inget prov för ett par med trafik i klassen skriva det senaste dygnet (kvittot gäller bara skriva; en
-- överhoppad rad, status hoppad, räknas inte: Växeln anropade aldrig leverantören) eller med ett reserverat eller osäkert
-- anrop i någon klass (273:s kontrollprov ställer då kortet i avstämning),
-- inget när molnet är av (då tas orörda 335-kort bort, som 295 gör med sina), och ingenting under nödstopp eller med
-- återprovsbrytaren av. Inget prov för en modell vars kort är stängt (otillgängligt, pausat, i avstämning) eller vars
-- leverantör har ett kort som är stängt av leverantörsskäl (krediter, kvot). Tak: högst
-- kvitto.startvag_335_per_dygn startade prov per arbetsyta och rullande dygn (ny inställning, standard 2, 0-6; 0
-- stänger av), och högst 0,05 kr i värsta fall per arbetsyta och dygn: ett prov räknas som tre försök (273:s
-- automatiska omförsök) med 1 000 tokens in och 1 000 ut till dagens pris. En modell vars värsta fall ensamt är över
-- 0,05 kr provas inte alls. Varje startat prov loggas i zeus_sjalvandring (nyckel startvag335:<arbetsyta>:<väg>),
-- och taket räknas ur de raderna. Cron zeus-kvitto-startvag-skriva-335 kl. hh:41 varje timme.
--
-- Del 2 (symptomet): när valet ger null och minst en modell som inte är inblandad har en nyckel i status fungerar och
-- får ett kontrollprov av startvägen (samma villkor som del 1, och startvägen är påslagen) eller redan väntar på ett
-- (kortet redo, provas, eller väntar på 273:s omförsök efter ett tillfälligt fel), får ärendet nästa åtgärd
-- "Kontrollprov behövs (335): <leverantör/modell, ...> saknar ett färskt skriva-kvitto ..." och ansvarig claude (en
-- incident; ett arbetsärende behåller ansvarig zeus, eftersom svepet bara tar arbetsärenden hos zeus). Ingen
-- ägarfråga skapas. Samma tillstånd skriver ingenting: bara en ändrad text ger en uppdatering och en loggrad
-- (kontrollprov:<ärende>). Svepet prövar ärendet igen, och utredningen startar när kvittot finns. Texten till Claude
-- nämner inte ordet nyckel.
-- Ägaren med kategori konto i stället för nyckel: har en icke-inblandad skrivmodell en nyckel i status fungerar men
-- kan inte vänta på ett prov av ett skäl som ett prov eller en ägaråtgärd kan häva (zeus_utredning_kontrollprov_hinder_335:
-- krediterna slut, kvoten slut utan känd tid, pausad leverantör, avstämning, kontrollprovet misslyckat flera gånger,
-- startvägen av, för dyrt prov; en modell som aldrig kan väljas, som en utan verktyg, räknas inte), eller har
-- väntandet pågått längre än utredning.kontrollprov_timmar (ny inställning,
-- standard 48, 1-336) sedan ärendet senast gick in i läget (efter den senaste utredningen), går ärendet till ägaren med
-- "Behöver ägaren (335, konto): <modell: vad som gäller; ...>. <ett råd per sorts hinder>" och en ägarfråga med kategori konto
-- (regel prioritet 73: leverantörens anslutning eller konto, en ägaråtgärd; inte nyckel, eftersom nyckeln har status
-- fungerar, och inte riktning). Ingen rå leverantörstext. Frågan får bunten utredning269:<ärende>, så att 269:s svep
-- inte lägger en andra fråga; en redan besvarad fråga i bunten återanvänds (269:s regel: även en besvarad fråga
-- räknas), och då syns ärendet bara i ägarens åtgärdslista. Kan frågan inte läggas står ärendet kvar hos Claude med en
-- loggrad, och svepet fortsätter med övriga ärenden. "Nyckeln behöver inte bytas" skrivs bara när ingen icke-inblandad
-- skrivmodell saknar en fungerande nyckel; annars nämns de som saknar. Kvot med känd återställningstid (inom 48 timmar)
-- räknas som väntande till en timme efter den tiden. Bara när ingen icke-inblandad skrivmodell kan häva sitt hinder
-- frågas ägaren som förut (261/269, kategori nyckel); har bara inblandade skrivmodeller en fungerande nyckel säger
-- texten det och att utredningen behöver en fungerande nyckel hos en annan leverantör.
--
-- Oförändrat: routningsraderna (bytet sol mot luna i skriva är ett eget steg), 273:s kort, kö, grind
-- (zeus_modellanslutning_gate) och omförsök, 279:s rankning och kravet på färskt kvitto, valet
-- (zeus_utredning_valj_modell), 269:s ägarfråga och svep, 287/295:s startväg, budgetspärrarna, Växeln och regeln med
-- prioritet 27 (id 58 i drift). Inga nya rättigheter: de nya funktionerna kan inte anropas av anon, authenticated
-- eller service_role, och zeus_utredning_starta behåller sin ACL. Ingen dynamisk SQL.
--
-- Ersätter (md5 av pg_get_functiondef, läst med SELECT i drift 2026-11-17 och lika i CI-kedjan på PG16):
--   zeus_utredning_starta(uuid,text)        e10e2b7752cbddf84d3b710592005303 (261/269 med 284:s tillägg)
--   zeus_selftest_larm_utreds_inte_284()    1f218bf221dd035181d749c389d17556 (del 4 godtar också Claude-utfallet)
-- Nya: zeus_kvitto_startvag_kandidater_335(text), zeus_kvitto_startvag_skriva_335(text),
-- zeus_utredning_kontrollprov_behovs_335(jsonb), zeus_utredning_kontrollprov_hinder_335(jsonb),
-- zeus_utredning_kontrollprov_fraga_335(uuid,text,text),
-- zeus_selftest_kontrollprov_335(), två inställningar och cronjobbet.
--
-- Utanför 335:s tak: ett 335-kort som 273 ställer i quota provas av 273 upp till tre gånger per dygn och kort (273:s
-- regel, oförändrad). Leverantören stängs då för nya 335-prov. Värsta fallet med dagens kandidater: 0,05 kr genom 335
-- plus högst cirka 0,05 kr per kort i quota, sammanlagt högst cirka 0,15 kr per dygn.
--
-- Ordning:
--   1. Källkontroll före allt: de två ersatta funktionerna är driftens (eller redan 335:s), och funktionerna som 335
--      läser (valet, rankningen, ägarfrågan, 273:s grind och kö, 295:s lås, loggen) har driftens källtext.
--   2. Inställningarna kvitto.startvag_335_per_dygn och utredning.kontrollprov_timmar.
--   3. Urvalet, startvägen, hjälpfunktionerna för del 2 (väntande modeller och hinder) och ägarfrågan med kategori konto.
--   4. zeus_utredning_starta med grenen "Kontrollprov behövs".
--   5. 284:s självtest godtar Claude-utfallet i del 4.
--   6. Självtest zeus_selftest_kontrollprov_335 (17 delar; skriver bara i transaktioner som rullas tillbaka).
--   7. Cronjobbet.
--   8. Efterkontroll: definitionerna, rättigheterna och självtesterna (335, 269, 284).
-- Driftordning: kräver 261, 269, 273, 279, 284 och 295, som är i drift.
-- Prov: tests/db/kontrollprov_335.sh (i tests/db/selftest.sh) och tests/test_migration_335.py.
-- Återställning: supabase/rollback/335_kontrollprov_skriva.sql.
-- Kör: select * from zeus_selftest_kontrollprov_335(); select * from zeus_selftest_utredning_till_beslut_269();

-- ================================================================ 1. källkontroll
do $kalla335$
declare
  v text;
  r record;
begin
  for r in select * from (values
      ('zeus_utredning_valj_modell(jsonb)', '2002c322a7577c6372dd71b0d6f410a5'),
      ('zeus_utredning_agarfraga_269(uuid)', 'daa3b4aedbd3123049871d96806a4f6a'),
      ('zeus_utredning_agarfraga_svep_269()', '45ecd1b4c4ade248f83d5e953da84037'),
      ('zeus_utredning_inblandade(uuid)', '2c3df1bf647b8664f0862480c961c757'),
      ('zeus_modell_ranking(text,text,boolean)', '70bccef08723660809fa065b1875c662'),
      ('zeus_utredning_logga(text,uuid,text,text,text,text,jsonb)', '017ccd311326184140e5bf967ead2b3f'),
      ('zeus_modellanslutning_gate(uuid,text,text,uuid)', 'dc4f1aaec226747a9b84e5cb1f73269e'),
      ('zeus_modellanslutning_koa()', '44bd0e3e4eff4e15d3a29edf54c18431'),
      ('zeus_modellanslutning_prov_tillaten(uuid)', '14f14a3aa71a8736789896ea0a608857'),
      ('zeus_modellanslutning_nyckel_gallande(uuid)', '2c2fbeb0a9c1c99ff4a561b388343bd0'),
      ('zeus_modellanslutning_parlas_295(uuid,text,text)', '990a5186637e019b564b4ed9ec6a8057'),
      ('zeus_kvitto_startvag_schemalagd_295(text)', 'eb574668232cb883583b9e28316613f1'),
      ('zeus_agarbeslut_skapa_v2(jsonb)', 'ed9ff2a9a4d23d95e61772786b4ff9c2')) x(fn, md5) loop
    if to_regprocedure('public.' || r.fn) is null then
      raise exception 'zeus_spärr: 335 kräver 261, 269, 273, 279, 284 och 295 i drift: % saknas. Ingenting ändrat.', r.fn;
    end if;
    v := md5(pg_get_functiondef(to_regprocedure('public.' || r.fn)));
    if v is distinct from r.md5 then
      raise exception 'zeus_spärr: 335: % har en okänd källtext (md5 %). Ingenting ändrat.', r.fn, v;
    end if;
  end loop;
  if to_regclass('public.zeus_modellanslutningar') is null or to_regclass('public.zeus_sjalvandring') is null
     or to_regprocedure('public.zeus_utredning_undantagen(text)') is null then
    raise exception 'zeus_spärr: 335 kräver 273 och 284 i drift. Ingenting ändrat.';
  end if;
  -- De två funktionerna som ersätts: driftens definition eller redan 335:s (omkörning).
  v := md5(pg_get_functiondef('public.zeus_utredning_starta(uuid,text)'::regprocedure));
  if v not in ('e10e2b7752cbddf84d3b710592005303', '9197f245971f91070d4fba52c0f1a884') then
    raise exception 'zeus_spärr: 335: zeus_utredning_starta har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
  if to_regprocedure('public.zeus_selftest_larm_utreds_inte_284()') is null then
    raise exception 'zeus_spärr: 335 kräver 284:s självtest. Ingenting ändrat.';
  end if;
  v := md5(pg_get_functiondef('public.zeus_selftest_larm_utreds_inte_284()'::regprocedure));
  if v not in ('1f218bf221dd035181d749c389d17556', '6f873f0e32a5d39cf9b3c4b42b97b140') then
    raise exception 'zeus_spärr: 335: zeus_selftest_larm_utreds_inte_284 har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
  -- ACL och ägare för starta: postgres äger, bara service_role får köra (som i drift).
  if not exists (select 1 from pg_proc p where p.oid = 'public.zeus_utredning_starta(uuid,text)'::regprocedure
                   and pg_get_userbyid(p.proowner) = 'postgres' and p.prosecdef
                   and p.proconfig = array['search_path=public']
                   and p.proacl::text = '{postgres=X/postgres,service_role=X/postgres}') then
    raise exception 'zeus_spärr: 335: zeus_utredning_starta har fel ägare, search_path eller ACL. Ingenting ändrat.';
  end if;
  -- De nya funktionerna finns inte, eller är redan 335:s.
  for r in select * from (values
      ('zeus_kvitto_startvag_kandidater_335(text)', 'd4df3f2a2105385a74b9c3369fbfe79c'),
      ('zeus_kvitto_startvag_skriva_335(text)', '8c267b62e7eb8c80936852d1848b1770'),
      ('zeus_utredning_kontrollprov_behovs_335(jsonb)', 'a9588a3c47b45c88953fe361e5a1b2f5'),
      ('zeus_utredning_kontrollprov_hinder_335(jsonb)', '676f13a02ec591f453559281286b1573'),
      ('zeus_utredning_kontrollprov_fraga_335(uuid,text,text)', '34edbcc7a4d7676f9347d6ded7d36897'),
      ('zeus_selftest_kontrollprov_335()', '964ce76f9d3cbbdfbb069a908cf9c1ff')) x(fn, md5) loop
    if to_regprocedure('public.' || r.fn) is not null
       and md5(pg_get_functiondef(to_regprocedure('public.' || r.fn))) is distinct from r.md5 then
      raise exception 'zeus_spärr: 335: % finns med en okänd källtext. Ingenting ändrat.', r.fn;
    end if;
  end loop;
end $kalla335$;

-- ================================================================ 2. inställningen
insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('kvitto.startvag_335_per_dygn', '2', '2', 'heltal', 0, 6, null, 'prov',
   'Startvägen 335: högst så många kontrollprov för skriva per arbetsyta och rullande dygn (0 stänger av). Oberoende av talet högst 0,05 kr i värsta fall per arbetsyta och dygn.')
on conflict (nyckel) do nothing;
insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('utredning.kontrollprov_timmar', '48', '48', 'heltal', 1, 336, null, 'timmar',
   'Utredningar (335): så länge får ett ärende vänta på kontrollprov hos Claude utan kvitto innan det går till ägaren (kontrollprovet har inte gett något kvitto; pröva kortet eller pausa leverantören).')
on conflict (nyckel) do nothing;

-- ================================================================ 3. urvalet, startvägen och hjälpfunktionen
-- Skrivvägar i arbetsytan som kan få ett kontrollprov: färskt kvitto saknas (behov prov; kortet saknas eller är
-- tillgängligt) eller ett prov står redan i kö (behov vantar; kortet är redo eller provas, eller står otillgängligt av
-- ett tillfälligt eller okänt skäl med 273:s nästa omförsök schemalagt, eller står i kvot med en känd återställningstid
-- inom 48 timmar; 273 provar kortet igen efter den tiden, och vägen väntar till en timme efter den). Nyckeln är den senaste
-- aktiva för leverantören och har status fungerar. Kortet och leverantörens övriga kort är inte stängda av
-- leverantörsskäl. varsta_kr är tre försök med 1 000 tokens in och 1 000 ut till dagens pris; över 0,05 kr tas vägen
-- inte med. tyst: inget anrop i klassen skriva i arbetsytan det senaste dygnet (kvittot gäller bara skriva; trafik i
-- andra klasser ger inget skriva-kvitto) och inget reserverat eller osäkert anrop i någon klass. Det senare har ingen
-- tidsgräns: 273:s kontrollprov ställer kortet i avstämning när ett sådant anrop finns för paret, oavsett ålder, och ett
-- kort i avstämning stänger leverantörens alla modeller i arbetsytan. En rad med status hoppad är inget anrop: Växeln
-- hoppade över modellen utan att anropa leverantören, utan kostnad och utan kvitto. I drift har deepseek-flash 35
-- sådana rader i skriva på sju dygn (17 "output_config stöds inte i OpenAI-formatet", 17 policy_lock_excludes_candidate,
-- 1 "reservmodellen saknar verifierad behörighet för arbetsrollen"), och ingen annan trafik i skriva.
create or replace function public.zeus_kvitto_startvag_kandidater_335(p_workspace text default 'zeus')
returns table (provider text, model text, ordning int, behov text, varsta_kr numeric, tyst boolean)
language sql stable security definer set search_path = public as $$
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
     and 3 * (1000 * mp.sek_per_mtok_in + 1000 * mp.sek_per_mtok_out) / 1000000 <= 0.05
$$;
revoke all on function public.zeus_kvitto_startvag_kandidater_335(text) from public, anon, authenticated, service_role;

create or replace function public.zeus_kvitto_startvag_skriva_335(p_workspace text default 'zeus')
returns jsonb language plpgsql security definer set search_path = public as $$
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
            where k.behov = 'prov' and k.tyst order by k.ordning, k.provider, k.model loop
    exit when v_n >= v_tak;
    continue when v_kr + r.varsta_kr > 0.05;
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
end $$;
revoke all on function public.zeus_kvitto_startvag_skriva_335(text) from public, anon, authenticated, service_role;

-- Del 2: de modeller som inte är inblandade och som startvägen provar (behov prov och tyst, samma villkor som
-- startvägen) eller som redan väntar på ett prov eller omförsök (behov vantar) i arbetsytan zeus, och bara när
-- startvägen är påslagen (återprovsbrytaren och molnet på, inget nödstopp, dygnstaket över 0). Tom lista: ingen sådan
-- modell, och ägaren frågas som förut.
create or replace function public.zeus_utredning_kontrollprov_behovs_335(p_inblandade jsonb)
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(k.provider || '/' || k.model order by k.ordning, k.provider, k.model), '[]'::jsonb)
    from zeus_kvitto_startvag_kandidater_335('zeus') k
   where (k.behov = 'vantar' or k.tyst)
     and not (k.provider || '/' || k.model)
             = any(array(select jsonb_array_elements_text(coalesce(p_inblandade -> 'modeller', '[]'::jsonb))))
     and coalesce((zeus_installning('vaxel.connection_recovery.v1') #>> '{}')::boolean, false)
     and coalesce((zeus_installning('exekverare.molnet') #>> '{}')::boolean, false)
     and not coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false)
     and coalesce((zeus_installning('kvitto.startvag_335_per_dygn') #>> '{}')::int, 2) > 0
$$;
revoke all on function public.zeus_utredning_kontrollprov_behovs_335(jsonb) from public, anon, authenticated, service_role;

-- Del 2 när ingen icke-inblandad modell kan vänta på ett prov: de icke-inblandade skrivmodellerna i arbetsytan zeus vars
-- nyckel har status fungerar, med vad som hindrar var och en (fasta texter, ingen rå leverantörstext) och vilken sorts
-- åtgärd som gäller (krediter, kvot, paus, avstamning, prov, startvag, manuellt). Tom lista: ingen sådan modell, och
-- nyckelvägen gäller.
create or replace function public.zeus_utredning_kontrollprov_hinder_335(p_inblandade jsonb)
returns jsonb language sql stable security definer set search_path = public as $$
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
        when m.reason = 'fresh_role_receipt_missing' and m.varsta > 0.05
          then 'saknar ett färskt skriva-kvitto, och ett kontrollprov kan kosta mer än taket 0,05 kr per dygn'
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
        when m.reason = 'fresh_role_receipt_missing' and m.varsta > 0.05 then 'manuellt'
        else 'prov' end as atgard) t
$$;
revoke all on function public.zeus_utredning_kontrollprov_hinder_335(jsonb) from public, anon, authenticated, service_role;

-- Ägarfrågan i del 2 med kategori konto (regel med prioritet 73: en ägaråtgärd för leverantörens anslutning eller
-- konto). Bunten är 269:s, utredning269:<ärende>, så att 269:s svep inte lägger en andra fråga; en befintlig fråga i
-- bunten återanvänds, också en besvarad (269:s regel). Inga nyckelvärden, ingen modelltext, ingen rå leverantörstext.
create or replace function public.zeus_utredning_kontrollprov_fraga_335(p_arende uuid, p_orsak text, p_atgard text)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  a zeus_arende;
  v_id uuid;
begin
  select * into a from zeus_arende where id = p_arende;
  if a.id is null then
    return null;
  end if;
  select id into v_id from zeus_agarbeslut where bunt = 'utredning269:' || a.id order by skapad_at limit 1;
  if v_id is not null then
    return v_id;
  end if;
  v_id := zeus_agarbeslut_skapa_v2(jsonb_build_object(
    'typ', 'ovrigt', 'fragat_av', 'zeus', 'project_id', a.project_id, 'prioritet', 'hog', 'kategori', 'konto',
    'bunt', 'utredning269:' || a.id,
    'rubrik', left('Utredningen kan inte välja modell: ' || a.rubrik, 200),
    'forklaring', left('Ärende ' || a.id || '. ' || p_orsak || '. Nyckeln har status fungerar, så det är inte en nyckel som saknas.', 1000),
    'rekommendation', left(p_atgard || ' Ett ja ändrar ingenting av sig självt.', 1000),
    'risk', 'Ärendet är olöst och beroende arbete står kvar stoppat.',
    'alternativ', jsonb_build_array('Pröva kortet under Nycklar', 'Pausa leverantören', 'Behåll stoppet'),
    'vid_ja', 'Ditt beslut sparas. Provet, påfyllningen eller pausen görs i Kommandobryggan eller hos leverantören; inga uppdrag, modellanrop eller budgetändringar startas av svaret.',
    'vid_nej', 'Ärendet och beroende arbete står kvar stoppade; inga nya modellförsök.'));
  if v_id is null or not exists (select 1 from zeus_agarbeslut where id = v_id and status = 'vantar'
                                   and beslutsklass in ('affar', 'agaratgard')) then
    raise exception '335: ägarfrågan kunde inte verifieras';
  end if;
  perform zeus_utredning_logga('utredning', a.project_id, 'agarfraga335:' || a.id, 'oppen', 'beslut',
    left('Ägarfråga med kategori konto (335): ' || p_orsak || '.', 2000),
    jsonb_build_object('arende', a.id, 'fraga', v_id));
  return v_id;
end $$;
revoke all on function public.zeus_utredning_kontrollprov_fraga_335(uuid, text, text) from public, anon, authenticated, service_role;

-- ================================================================ 4. zeus_utredning_starta (269 med 284:s tillägg, och grenen 335)
-- Ägare, ACL och search_path bevaras av create or replace.
CREATE OR REPLACE FUNCTION public.zeus_utredning_starta(p_arende uuid, p_via text DEFAULT 'svep'::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a zeus_arende;
  v_max int := least(greatest(coalesce((zeus_installning('utredning.max_forsok') #>> '{}')::int, 2), 0), 3);
  v_tak numeric := least(greatest(coalesce((zeus_installning('utredning.tak_sek') #>> '{}')::numeric, 20), 1), 500);
  v_n int;
  v_inbl jsonb;
  v_val jsonb;
  v_task uuid;
  v_id uuid;
  v_prov jsonb;
  v_hinder jsonb;
  v_text text;
  v_orsak text;
  v_atgard text;
  v_ansvarig text;
  v_nyckelbrist text;
  v_inbl_fungerar text;
  v_sedan timestamptz;
  v_timmar int := least(greatest(coalesce((zeus_installning('utredning.kontrollprov_timmar') #>> '{}')::int, 48), 1), 336);
begin
  if zeus_incident_261_av() or coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) or v_max = 0 then
    return null;
  end if;
  select * into a from zeus_arende where id = p_arende for update;
  if a.id is null or a.status <> 'oppen' or a.klass = 'info' or a.ansvarig = 'agaren'
     or (a.klass = 'arbete' and a.ansvarig <> 'zeus') then
    return null;
  end if;
  -- 284 (ägarbeslut 2026-11-11): merge- och installationslarm utreds inte automatiskt. Larmet står kvar som en
  -- öppen loggrad (klass info), så att svepet inte väljer det igen. Ingen utredning, inget uppdrag, ingen fråga.
  if zeus_utredning_undantagen(a.kalla) then
    update zeus_arende
       set klass = 'info', uppdaterad_at = now(),
           nasta_atgard = 'Loggat larm (284): utreds inte automatiskt. Köägaren går igenom det i sitt pass.',
           underlag = underlag || jsonb_build_object('undantag_284', to_char(now() at time zone 'utc', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'))
     where id = a.id;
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
    -- 335: har en modell som inte är inblandad en nyckel i status fungerar, är det inte en nyckel som saknas, och
    -- nyckelvägen nedan används aldrig.
    --   a) Modellen provas av startvägen eller väntar på ett prov eller på 273:s omförsök: ärendet går till Claude
    --      ("Kontrollprov behövs"), ingen ägarfråga. Svepet prövar ärendet igen och utredningen startar när kvittot finns.
    --      Samma tillstånd skriver ingenting nytt: bara en ändrad text ger en uppdatering och en loggrad.
    --   b) Har det väntandet pågått längre än utredning.kontrollprov_timmar sedan ärendet senast gick in i läget (efter
    --      den senaste utredningen), eller kan modellen inte provas (omförsöken slut, kvot eller krediter slut, pausad,
    --      avstämning, startvägen av, ingen verktygsförmåga ...): ägarfråga med kategori konto och en text som säger vad
    --      som gäller för de namngivna modellerna och vad ägaren kan göra. Ingen text om att lägga till en nyckel.
    v_prov := zeus_utredning_kontrollprov_behovs_335(v_inbl);
    if jsonb_array_length(v_prov) > 0 then
      select min(s.skapad_at) into v_sedan from zeus_sjalvandring s
       where s.vad = 'utredning' and s.nyckel = 'kontrollprov:' || a.id
         and s.skapad_at > coalesce((select max(greatest(u.skapad_at, coalesce(u.avslutad_at, u.skapad_at)))
                                       from zeus_utredning u where u.arende_id = a.id), '-infinity'::timestamptz);
      if v_sedan is not null and v_sedan < now() - make_interval(hours => v_timmar) then
        v_orsak := 'kontrollprovet för '
                   || (select string_agg(x.m, ', ' order by x.n) from jsonb_array_elements_text(v_prov) with ordinality x(m, n))
                   || ' har inte gett något skriva-kvitto i arbetsytan zeus på ' || v_timmar || ' timmar';
        v_atgard := 'Pröva kortet under Nycklar (Pröva nu) eller pausa leverantören.';
      else
        v_text := left('Kontrollprov behövs (335): '
                       || (select string_agg(x.m, ', ' order by x.n) from jsonb_array_elements_text(v_prov) with ordinality x(m, n))
                       || ' saknar ett färskt skriva-kvitto i arbetsytan zeus. Zeus lägger provet (startvägen 335);'
                       || ' utredningen startar av sig själv när kvittot finns.', 1000);
        v_ansvarig := case when a.klass = 'incident' then 'claude' else a.ansvarig end;
        update zeus_arende
           set ansvarig = v_ansvarig, nasta_atgard = v_text, uppdaterad_at = now(),
               utfall = case when position('Utredningen väntar på ett kontrollprov (335).' in coalesce(utfall, '')) > 0 then utfall
                             else left(coalesce(utfall || ' ', '') || 'Utredningen väntar på ett kontrollprov (335).', 2000) end
         where id = a.id and (nasta_atgard is distinct from v_text or ansvarig is distinct from v_ansvarig);
        -- En loggrad när texten ändras, och när ett nytt väntande börjar efter en utredning (klockan för tidsgränsen).
        if found or v_sedan is null then
          perform zeus_utredning_logga('utredning', a.project_id, 'kontrollprov:' || a.id, a.ansvarig, v_ansvarig,
            v_text || ' Ingen ägarfråga (335).',
            jsonb_build_object('arende', a.id, 'orsak', 'kontrollprov', 'modeller', v_prov, 'inblandade', v_inbl));
        end if;
        return null;
      end if;
    else
      v_hinder := zeus_utredning_kontrollprov_hinder_335(v_inbl);
      if jsonb_array_length(v_hinder) > 0 then
        v_orsak := (select string_agg((h.e ->> 'modell') || ': ' || (h.e ->> 'text'), '; ' order by h.n)
                      from jsonb_array_elements(v_hinder) with ordinality h(e, n));
        -- Ett råd per sorts hinder, i fast ordning.
        v_atgard := (select string_agg(x.rad, ' ' order by x.n) from (values
            (1, 'krediter', 'Fyll på krediterna hos leverantören, eller pausa leverantören.'),
            (2, 'kvot', 'Vänta tills kvoten återställs, eller pausa leverantören.'),
            (3, 'paus', 'Leverantören är pausad; slå på den igen under Nycklar när den ska användas.'),
            (4, 'avstamning', 'Stäm av det osäkra anropet under Nycklar.'),
            (5, 'startvag', 'Slå på startvägen för kontrollprov (återprovsbrytaren, molnet och kvitto.startvag_335_per_dygn över 0), eller pröva kortet under Nycklar (Pröva nu).'),
            (6, 'prov', 'Pröva kortet under Nycklar (Pröva nu), eller pausa leverantören.'),
            (7, 'manuellt', 'Pröva kortet under Nycklar (Pröva nu); startvägen provar inte en så dyr modell.')) x(n, slag, rad)
           where exists (select 1 from jsonb_array_elements(v_hinder) h(e) where h.e ->> 'atgard' = x.slag));
      end if;
    end if;
    if v_orsak is not null then
      -- "Nyckeln behöver inte bytas" bara när ingen icke-inblandad skrivmodell saknar en fungerande nyckel.
      v_nyckelbrist := (select string_agg(r.provider || '/' || r.model, ', ' order by r.ordning, r.provider, r.model)
                          from zeus_modell_ranking('zeus', 'skriva', true) r
                         where r.reason = 'key_unavailable'
                           and not (r.provider || '/' || r.model)
                                   = any(array(select jsonb_array_elements_text(coalesce(v_inbl -> 'modeller', '[]'::jsonb)))));
      v_atgard := coalesce(v_atgard, 'Pröva kortet under Nycklar (Pröva nu), eller pausa leverantören.')
                  || case when v_nyckelbrist is null then ' Nyckeln behöver inte bytas.'
                          else ' Dessutom saknar ' || v_nyckelbrist || ' en fungerande nyckel.' end;
    end if;
    if v_orsak is not null then
      -- Frågan läggs först. Kan den inte läggas står ärendet kvar hos Claude med en loggrad (en per tillstånd), och
      -- felet fäller inte svepet, så att övriga ärenden behandlas.
      begin
        perform zeus_utredning_kontrollprov_fraga_335(a.id, v_orsak, v_atgard);
      exception when others then
        v_text := left('Behöver Claude (335): ägarfrågan kunde inte läggas (felkod ' || sqlstate || '). ' || v_orsak || '.', 1000);
        v_ansvarig := case when a.klass = 'incident' then 'claude' else a.ansvarig end;
        update zeus_arende set ansvarig = v_ansvarig, nasta_atgard = v_text, uppdaterad_at = now()
         where id = a.id and (nasta_atgard is distinct from v_text or ansvarig is distinct from v_ansvarig);
        if found then
          perform zeus_utredning_logga('utredning', a.project_id, 'kontrollprov_fel:' || a.id, a.ansvarig, v_ansvarig,
            v_text, jsonb_build_object('arende', a.id, 'orsak', 'agarfraga_misslyckades', 'felkod', sqlstate,
                               'fel', left(sqlerrm, 300)));
        end if;
        return null;
      end;
      v_text := left('Behöver ägaren (335, konto): ' || v_orsak || '. ' || v_atgard, 1000);
      update zeus_arende
         set ansvarig = 'agaren', nasta_atgard = v_text, uppdaterad_at = now(),
             utfall = left(coalesce(utfall || ' ', '') || 'Utredningen kan inte välja någon modell; nyckeln fungerar (335).', 2000)
       where id = a.id;
      perform zeus_utredning_logga('utredning', a.project_id, 'kontrollprov:' || a.id, a.ansvarig, 'agaren',
        v_text, jsonb_build_object('arende', a.id, 'orsak', 'konto', 'modeller', v_prov, 'hinder', v_hinder,
                                   'sedan', v_sedan, 'timmar', v_timmar, 'inblandade', v_inbl));
      return null;
    end if;
    -- Ingen modell kan anropas i arbetsytan zeus: en nyckel saknas (BK-C). Ingen fråga; ärendet säger det.
    v_inbl_fungerar := (select string_agg(r.provider || '/' || r.model, ', ' order by r.ordning, r.provider, r.model)
                          from zeus_modell_ranking('zeus', 'skriva', true) r
                          join zeus_workspaces w on w.slug = 'zeus'
                          join lateral (select s.status from zeus_secrets s where s.workspace_id = w.id and s.kind = r.provider
                                           and s.aktiv order by s.nyckel_satt_den desc, s.id limit 1) k on k.status = 'fungerar'
                         where (r.provider || '/' || r.model)
                               = any(array(select jsonb_array_elements_text(coalesce(v_inbl -> 'modeller', '[]'::jsonb)))));
    update zeus_arende
       set ansvarig = 'agaren', uppdaterad_at = now(),
           nasta_atgard = case when v_inbl_fungerar is null
             then 'Behöver ägaren (261, nyckel): ingen modell kan anropas för utredningen i arbetsytan zeus. Lägg till en nyckel.'
             else left('Behöver ägaren (261, nyckel): bara de inblandade modellerna ' || v_inbl_fungerar
                       || ' har en fungerande nyckel för skriva, och en inblandad modell väljs inte för utredningen.'
                       || ' Utredningen behöver en fungerande nyckel hos en annan leverantör.', 1000) end,
           utfall = left(coalesce(utfall || ' ', '') || 'Utredningen kunde inte starta: ingen anropbar modell (261).', 2000)
     where id = a.id;
    perform zeus_utredning_logga('utredning', a.project_id, 'agaren:' || a.id, 'oppen', 'agaren',
      'Ärendet kan inte utredas: ingen modell kan anropas i arbetsytan zeus. Orsaken är en nyckel; ärendet behöver ägaren (261).',
      jsonb_build_object('arende', a.id, 'orsak', 'nyckel', 'inblandade', v_inbl));
    perform zeus_utredning_agarfraga_269(a.id);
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
end $function$;

-- ================================================================ 5. 284:s självtest: del 4 godtar Claude-utfallet
CREATE OR REPLACE FUNCTION public.zeus_selftest_larm_utreds_inte_284()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  msg text;
  v_arende uuid;
  v_utr uuid;
  a zeus_arende;
  n_uppdrag bigint;
  v_kalla text;
begin
  -- 1. Undantaget gäller de två larmkällorna och ingen annan.
  test := '1. undantaget gäller merge_vakt och ddl_vakt och ingen annan källa';
  ok := zeus_utredning_undantagen('merge_vakt') and zeus_utredning_undantagen('ddl_vakt')
        and not zeus_utredning_undantagen('stoppvakt') and not zeus_utredning_undantagen('beteendevakt')
        and not zeus_utredning_undantagen('') and not zeus_utredning_undantagen(null);
  detalj := case when ok then 'ok' else 'predikatet ger fel svar' end; return next;

  -- 2 och 3. Ett öppet larmärende får ingen utredning och inget uppdrag. Det blir en öppen loggrad, och ett
  --          andra anrop ändrar ingenting.
  foreach v_kalla in array array['merge_vakt', 'ddl_vakt'] loop
    msg := null;
    begin
      perform set_config('zeus.incident_261_prov', '', true);
      perform set_config('zeus.modellbudget_prov', '', true);
      update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
      v_arende := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', v_kalla,
        'signatur', 'selftest284:' || v_kalla, 'ansvarig', 'claude', 'rubrik', 'Självtest 284: larmärende',
        'beskrivning', 'Fixtur för självtest 284. Rullas tillbaka.'));
      select count(*) into n_uppdrag from agent_tasks;
      v_utr := zeus_utredning_starta(v_arende, 'selftest284');
      select * into a from zeus_arende where id = v_arende;
      if v_utr is not null then
        msg := 'larmärendet fick en utredning';
      elsif exists (select 1 from zeus_utredning u where u.arende_id = v_arende) then
        msg := 'en utredningsrad skapades';
      elsif (select count(*) from agent_tasks) <> n_uppdrag then
        msg := 'ett uppdrag lades';
      elsif a.status <> 'oppen' or a.klass <> 'info' or a.ansvarig <> 'claude' or a.forsok <> 0
            or a.nasta_atgard not like 'Loggat larm (284)%' or not (a.underlag ? 'undantag_284') then
        msg := 'ärendet blev inte en öppen loggrad: ' || a.status || '/' || a.klass || '/' || a.ansvarig;
      elsif zeus_utredning_starta(v_arende, 'selftest284') is not null
            or (select count(*) from agent_tasks) <> n_uppdrag then
        msg := 'ett andra anrop startade något';
      end if;
      raise exception 'zeus_selftest_rollback';
    exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
    end;
    test := case v_kalla when 'merge_vakt' then '2. ett mergelarm utreds inte och blir en öppen loggrad'
                         else '3. ett installationslarm utreds inte och blir en öppen loggrad' end;
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
  end loop;

  -- 4. En annan källa går förbi undantaget. Antingen startar utredningen, eller så flyttas ärendet till ägaren
  --    för att ingen modell kan anropas. Båda utfallen visar att undantaget inte träffade.
  msg := null;
  begin
    perform set_config('zeus.incident_261_prov', '', true);
    perform set_config('zeus.modellbudget_prov', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    v_arende := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'stoppvakt',
      'signatur', 'selftest284:annan', 'ansvarig', 'zeus', 'rubrik', 'Självtest 284: annat ärende',
      'beskrivning', 'Fixtur för självtest 284. Rullas tillbaka.'));
    v_utr := zeus_utredning_starta(v_arende, 'selftest284');
    select * into a from zeus_arende where id = v_arende;
    if a.klass <> 'incident' or a.underlag ? 'undantag_284' then
      msg := 'ett vanligt ärende behandlades som undantaget';
    elsif v_utr is null and not (a.ansvarig = 'agaren' and a.nasta_atgard like 'Behöver ägaren (261, nyckel)%')
          and not (a.ansvarig = 'claude' and a.nasta_atgard like 'Kontrollprov behövs (335)%')
          and not (a.ansvarig = 'agaren' and a.nasta_atgard like 'Behöver ägaren (335, konto)%') then
      msg := 'ett vanligt ärende stoppades utan skäl: ' || a.status || '/' || a.ansvarig;
    elsif v_utr is not null and a.status <> 'pagar' then
      msg := 'utredningen startade men ärendet är ' || a.status;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '4. andra källor utreds som förut'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 5. Ett larmärende som redan ligger hos ägaren rörs inte.
  msg := null;
  begin
    perform set_config('zeus.incident_261_prov', '', true);
    perform set_config('zeus.modellbudget_prov', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    v_arende := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'merge_vakt',
      'signatur', 'selftest284:agaren', 'ansvarig', 'agaren', 'rubrik', 'Självtest 284: hos ägaren',
      'beskrivning', 'Fixtur för självtest 284. Rullas tillbaka.'));
    v_utr := zeus_utredning_starta(v_arende, 'selftest284');
    select * into a from zeus_arende where id = v_arende;
    if v_utr is not null or a.klass <> 'incident' or a.ansvarig <> 'agaren' or a.underlag ? 'undantag_284' then
      msg := 'ett ärende hos ägaren ändrades';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '5. ett larmärende hos ägaren rörs inte'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 6. Rättigheterna är som i 261, och den nya funktionen kan inte anropas genom API:t.
  test := '6. rättigheterna är som i 261';
  ok := not has_function_privilege('anon', 'zeus_utredning_starta(uuid,text)', 'execute')
        and not has_function_privilege('authenticated', 'zeus_utredning_starta(uuid,text)', 'execute')
        and has_function_privilege('service_role', 'zeus_utredning_starta(uuid,text)', 'execute')
        and not has_function_privilege('anon', 'zeus_utredning_undantagen(text)', 'execute')
        and not has_function_privilege('authenticated', 'zeus_utredning_undantagen(text)', 'execute')
        and not has_function_privilege('service_role', 'zeus_utredning_undantagen(text)', 'execute')
        and not has_function_privilege('anon', 'zeus_selftest_larm_utreds_inte_284()', 'execute')
        and not has_function_privilege('authenticated', 'zeus_selftest_larm_utreds_inte_284()', 'execute');
  detalj := case when ok then 'ok' else 'en rättighet är fel' end; return next;
end $function$;

-- ================================================================ 6. självtest
-- Varje del körs i en egen deltransaktion som rullas tillbaka (ZK335). Del 2-6 i isolerade testarbetsytor med
-- påhittade nycklar; del 7-12 i arbetsytan zeus (som valet och ägarfrågan använder), med nya påhittade nycklar vars
-- epok gör alla äldre kvitton ogiltiga. Vägarna hämtas ur routningen som den är; inga modellnamn i koden.
create or replace function public.zeus_selftest_kontrollprov_335()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  rubriker text[] := array[
    '1. objekt och rättigheter: nya funktioner utan API-roller, inställningen, starta med 284:s tillägg, valet och ägarfrågan orörda',
    '2. startvägen lägger ett kontrollprov för en skrivväg med fungerande nyckel utan kvitto, i 273:s kö, med en loggrad; en överhoppad rad och trafik i en annan klass hindrar inte',
    '3. dygnstaket: inget prov när dygnets startade prov når taket, ett till när taket höjs',
    '4. inget prov utan fungerande nyckel, med leverantörens kort stängt, eller med trafik i skriva det senaste dygnet',
    '5. kostnadstaket: högst 0,05 kr i värsta fall per arbetsyta och dygn; dyra vägar provas inte',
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
  elsif md5((select prosrc from pg_proc where oid = 'zeus_utredning_valj_modell(jsonb)'::regprocedure)) <> '20ebcdae546f1f882ed4d678313f0d92'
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
        -- Urvalet: varje kandidat står i skriva, har fungerande nyckel, saknar kvitto och kostar högst 0,05 kr.
        if exists (select 1 from zeus_kvitto_startvag_kandidater_335(v_slug) k
                    where not exists (select 1 from zeus_routing r where r.klass = 'skriva' and r.provider = k.provider and r.model = k.model)
                       or k.varsta_kr > 0.05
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
        -- Dyra vägar är aldrig kandidater, och summan av startade provs värsta fall är högst 0,05 kr per dygn.
        if exists (select 1 from zeus_routing r join zeus_model_prices_idag mp on mp.provider = r.provider and mp.model = r.model
                    where r.klass = 'skriva' and 3 * (1000 * mp.sek_per_mtok_in + 1000 * mp.sek_per_mtok_out) / 1000000 > 0.05
                      and exists (select 1 from zeus_kvitto_startvag_kandidater_335(v_slug) k where k.provider = r.provider and k.model = r.model)) then
          raise exception 'en väg med värsta fall över 0,05 kr är kandidat';
        end if;
        update zeus_installningar set varde = '6' where nyckel = 'kvitto.startvag_335_per_dygn';
        v := zeus_kvitto_startvag_skriva_335(v_slug);
        v2 := zeus_kvitto_startvag_skriva_335(v_slug);
        select count(*), coalesce(sum((bevis ->> 'varsta_kr')::numeric), 0) into n, v_kr
          from zeus_sjalvandring where nyckel like 'startvag335:' || v_slug || ':%';
        if (v ->> 'lagda')::int < 1 or (v ->> 'dygn_kr')::numeric > 0.05 or (v2 ->> 'dygn_kr')::numeric > 0.05
           or (v2 ->> 'lagda')::int <> 0 or n <> (v ->> 'lagda')::int then
          raise exception 'kostnadstaket höll inte: %, %', v, v2;
        end if;
        -- Varje väg som inte provades hade gått över taket.
        if exists (select 1 from zeus_kvitto_startvag_kandidater_335(v_slug) k
                    where k.behov = 'prov' and k.tyst and (v2 ->> 'dygn_kr')::numeric + k.varsta_kr <= 0.05) then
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
          m[17] := null;  -- routningen har ingen skrivmodell utan verktyg; fallet kan inte uppstå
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
end $$;
revoke all on function public.zeus_selftest_kontrollprov_335() from public, anon, authenticated, service_role;

-- ================================================================ 7. cronjobbet (varje timme, minut 41)
do $cron335$
begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('zeus-kvitto-startvag-skriva-335', '41 * * * *', 'select public.zeus_kvitto_startvag_skriva_335()');
  end if;
end $cron335$;

-- ================================================================ 8. efterkontroll
do $efter335$
declare
  v text;
begin
  if md5(pg_get_functiondef('public.zeus_utredning_starta(uuid,text)'::regprocedure)) is distinct from '9197f245971f91070d4fba52c0f1a884'
     or md5(pg_get_functiondef('public.zeus_selftest_larm_utreds_inte_284()'::regprocedure)) is distinct from '6f873f0e32a5d39cf9b3c4b42b97b140'
     or md5(pg_get_functiondef('public.zeus_kvitto_startvag_kandidater_335(text)'::regprocedure)) is distinct from 'd4df3f2a2105385a74b9c3369fbfe79c'
     or md5(pg_get_functiondef('public.zeus_kvitto_startvag_skriva_335(text)'::regprocedure)) is distinct from '8c267b62e7eb8c80936852d1848b1770'
     or md5(pg_get_functiondef('public.zeus_utredning_kontrollprov_behovs_335(jsonb)'::regprocedure)) is distinct from 'a9588a3c47b45c88953fe361e5a1b2f5'
     or md5(pg_get_functiondef('public.zeus_utredning_kontrollprov_hinder_335(jsonb)'::regprocedure)) is distinct from '676f13a02ec591f453559281286b1573'
     or md5(pg_get_functiondef('public.zeus_utredning_kontrollprov_fraga_335(uuid,text,text)'::regprocedure)) is distinct from '34edbcc7a4d7676f9347d6ded7d36897'
     or md5(pg_get_functiondef('public.zeus_selftest_kontrollprov_335()'::regprocedure)) is distinct from '964ce76f9d3cbbdfbb069a908cf9c1ff' then
    raise exception 'zeus_spärr: 335: en definition blev inte 335:s';
  end if;
  if not exists (select 1 from pg_proc p where p.oid = 'public.zeus_utredning_starta(uuid,text)'::regprocedure
                   and p.proacl::text = '{postgres=X/postgres,service_role=X/postgres}')
     or exists (select 1 from pg_proc p
                 where p.oid in ('public.zeus_kvitto_startvag_kandidater_335(text)'::regprocedure,
                                 'public.zeus_kvitto_startvag_skriva_335(text)'::regprocedure,
                                 'public.zeus_utredning_kontrollprov_behovs_335(jsonb)'::regprocedure,
                                 'public.zeus_utredning_kontrollprov_hinder_335(jsonb)'::regprocedure,
                                 'public.zeus_utredning_kontrollprov_fraga_335(uuid,text,text)'::regprocedure,
                                 'public.zeus_selftest_kontrollprov_335()'::regprocedure,
                                 'public.zeus_selftest_larm_utreds_inte_284()'::regprocedure)
                   and p.proacl::text is distinct from '{postgres=X/postgres}') then
    raise exception 'zeus_spärr: 335: en rättighet blev fel';
  end if;
  select string_agg(test || ': ' || detalj, '; ') into v from public.zeus_selftest_kontrollprov_335() where not ok;
  if v is not null then
    raise exception 'zeus_spärr: 335: självtestet är rött: %', v;
  end if;
  select string_agg(test || ': ' || detalj, '; ') into v from public.zeus_selftest_utredning_till_beslut_269() where not ok;
  if v is not null then
    raise exception 'zeus_spärr: 335: 269:s självtest är rött: %', v;
  end if;
  select string_agg(test || ': ' || detalj, '; ') into v from public.zeus_selftest_larm_utreds_inte_284() where not ok;
  if v is not null then
    raise exception 'zeus_spärr: 335: 284:s självtest är rött: %', v;
  end if;
end $efter335$;
