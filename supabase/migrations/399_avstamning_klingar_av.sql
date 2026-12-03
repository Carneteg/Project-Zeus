-- 399: ett osäkert anrop på en modell låser inte längre leverantörens alla modeller i arbetsytan för alltid.
-- Omnumrerad från 396 (2026-12-03): 396 är reserverat av #1252 (codex/agarvy-realtid-396); 400 och 401 är andra byggares.
--
-- Läget i drift 2026-12-02 (G0-körning 2, projekt 6d8f06ac): baslinjeanalysen (uppdragen 9163d50b, e07d9f1b och 04e22120)
-- nekades tre gånger av Växeln med 409 ingen_modell. Modellvalet (agent_events 116877, 116919, 116931) visar varför:
-- claude-sonnet-5-5 och claude-opus-5-5 hade connection_unavailable, och alla andra kandidater kan inte ta output_config.
-- connection_unavailable kom från zeus_modellanslutning_gate: anslutningskortet anthropic/claude-opus-5-5 (skriva) i
-- arbetsytan zeus stod i reconcile sedan 2026-12-02 03:33 UTC. Anropet 3eabdbd8 (uppdraget 8809d4c6, failed) fick
-- HTTP 200 men bokföringen föll (bokforing_misslyckades); 264 släppte raden som osaker efter 67 minuter med hela
-- reservationen, 4,4430 kr, kvar som osäker kostnad i taket (uppdatering 2026-12-03: raden är nu avstämd, klar med
-- 4,44 kr, och båda Anthropic-korten står som available; 399 behövs för nästa gång). 273:s grind låter ett kort i
-- reconcile stänga ALLA modeller som delar nyckelgruppen (första kontrollen och syskonkontrollen), och reconcile släpps bara när ägaren stämmer av
-- (zeus_vaxel_avstam och zeus_modellanslutning_atgard). Därför stängdes även claude-sonnet-5-5 ute, i 23 timmar och
-- framåt, fast inget anrop pågick och ingen kostnad var okontrollerad.
--
-- Valet (Tobias 2026-11-13-regeln och objective-routing-2, som Växelns selection.ts sedan 2026-11-25 där ett okvitterat
-- fel klingar av efter UNACKNOWLEDGED_HOLD_MS = 60 minuter): kortet i reconcile står kvar, och modellen själv får inget
-- mer arbete förrän ägaren stämt av. Bara SYSKONEN (andra modeller med samma nyckel) släpps, och bara när osäkerheten
-- är avgränsad:
--   * kortets orsak är inte credits eller quota (då kan kontot vara tomt; 273:s kreditspärr gäller som förut). Ett kort
--     utan orsak (reason null) räknas som 'unknown' (coalesce) och SLÄPPER alltså syskonen när övriga villkor håller,
--     eftersom ingen känd kontobrist finns; bara credits och quota håller kvar syskonen,
--   * inget kontrollprov på kortet är claimed, transport eller reconcile (ett pågående eller utgånget prov spärrar som förut),
--   * kortets senaste anrop finns, står inte som reserverad och har ett belopp (värsta fallet ligger i taket, 264),
--   * ingen rad för modellen i arbetsytan står som reserverad (inget levande anrop),
--   * varje osaker rad för modellen i arbetsytan är minst 60 minuter gammal (samma fönster som Växelns kvittoregel och
--     264:s gräns) och hör till ett avslutat uppdrag eller inget uppdrag.
-- Varför 60 minuter: samma fönster som Växelns kvittoregel (selection.ts UNACKNOWLEDGED_HOLD_MS) och 264:s gräns för att
-- släppa en reservation (minst 2 × molnkörningens tidstak på 30 minuter och minst 2 × vaxel.timeout_s). Ett växelanrop
-- lever bara så länge som ett HTTP-anrop till leverantören (vaxel.timeout_s, 120 s i drift) och en molnkörning högst
-- 30 minuter, så en rad som är äldre än 60 minuter tillhör inget levande anrop. Pågår ändå ett anrop på den osäkra
-- modellen står dess rad som reserverad, och då spärrar kortet syskonen som före 399 (villkoret "ingen reserverad rad"),
-- tills raden är avräknad eller 264 har släppt den. Ett yngre osaker-anrop eller ett osaker-anrop i ett uppdrag som
-- fortfarande pågår spärrar också som förut. Spärren gäller modellen, inte modell och klass: ett anslutningskort är per
-- arbetsyta, leverantör och modell (273), så klassen ändrar inte vilken nyckel och vilket konto anropet gick mot.
-- Kostnaden är fortsatt kontrollerad: den osäkra raden står kvar med hela reservationen i månadstaket tills ägaren stämmer
-- av, varje nytt anrop reserverar mot uppdragets, arbetsytans och totalens tak som förut, och modellen som inte kvitterat
-- får inget mer. Uppdragets egen grind (279:s zeus_modellanslutning_opgate_intern_279) stoppar fortfarande ett nytt betalt
-- försök i det uppdrag som har den osäkra raden.
--
-- Ändrat: zeus_modellanslutning_gate (273, Växelns grind) och zeus_modellanslutning_gate_intern_279 (279, rankningen i
-- SQL) får samma undantag för avklingade syskon. Nytt: zeus_modellanslutning_avklingad_399(uuid) (bara ägaren postgres
-- kör den, via grindarna). 335:s självtest (senast i 363), som låser grindens källa, godtar 399:s grind (en rad).
--
-- Baslinjen (386): ett tekniskt fel är inget nej. De tre analysuppdragen föll på Växelns 409 ingen_modell; 386 räknade
-- dem som tre förbrukade försök, beställde om direkt (tre försök på åtta minuter) och öppnade ärendet "Baslinjeanalysen
-- nekades igen". Nu: zeus_baslinje_tekniskt_fel_399 (failed med "växeln HTTP 409 ingen_modell:") räknas inte som försök
-- och beställs inte om av 386:s trigger; zeus_baslinje_omforsok_hantera_386 ersätts ordagrant utom två rader märkta 399.
-- Svepet zeus_avstamning_baslinje_svep_399 (pg_cron minut 23) beställer om ett sådant projekt i lugn takt (högst en gång
-- per 55 minuter och sex gånger per dygn och projekt), stänger projektets öppna 386-ärende och avfärdar originalet ur
-- felkön. Vid taket blir det ett ärende hos claude (slutsteg) och 386-ärendet stängs. Ett projekts tekniska fel rör
-- aldrig ett annat projekts kö.
-- Samma svep gör en anslutning i reconcile äldre än en timme till ett ärende hos claude (ägaren stämmer av pengarna).
--
-- Självtestet zeus_selftest_avstamning_399() (5 delar) läser bara schemat; beteendet prövas i tests/db/avstamning_399.sh.
-- Inga rader ändras vid installationen, inga nya tabeller, inställningar eller rättigheter för anon, authenticated eller
-- service_role utöver självtestet för service_role. Växeln anropar grinden som förut. Återställning:
-- supabase/rollback/399_avstamning_klingar_av.sql.
--
-- md5(prosrc) före -> efter:
--   zeus_modellanslutning_gate(uuid,text,text,uuid)               565fe95f4603278dbec3bac69d1f0a15 -> fd91345efa0db6fbc6d32b86c6fcfbcb
--   zeus_modellanslutning_gate_intern_279(uuid,text,text,uuid)    bdaaf71640b693f0d6d048db4bbd6515 -> fb1effe2ccaeba24c12d3feee8b9d775
--   zeus_baslinje_omforsok_hantera_386(uuid)                       ac9544b21b8e78c9eb6f251caa11fb17 -> c2b83702263c7cbd92abacbfc00bed5a
--   zeus_selftest_kontrollprov_335()                               ad0b08cfbb48d63007b6a97497925398 -> ffbab8acc6199986b3c8ac7a1107c8da
-- (Efter-värdena prövas i blocket efter installationen och i självtestet; tests/test_migration_399.py räknar fram dem ur filen.)
--
-- Väntad effekt i drift: zeus_modellanslutning_gate(zeus, 'anthropic', 'claude-sonnet-5-5') ger allowed=true och status
-- available (2026-12-03 redan så: 3eabdbd8 är klar med 4,44 kr och claude-opus-5-5 står som available; före avstämningen
-- stod opus kvar som reconcile och spärrad medan sonnet släpptes). Kontroll-SELECT:
--   select zeus_modellanslutning_gate(w.id,'anthropic',m) from zeus_workspaces w,
--          unnest(array['claude-sonnet-5-5','claude-opus-5-5']) m where w.slug='zeus';
-- (kräver service_role; i SQL-redigeraren: select * from zeus_selftest_avstamning_399()).

do $kalla399$
begin
  if to_regprocedure('public.zeus_modellanslutning_avklingad_399(uuid)') is not null
     or to_regprocedure('public.zeus_selftest_avstamning_399()') is not null then
    raise exception '399: redan installerad';
  end if;
  if (select md5(prosrc) from pg_proc where oid = to_regprocedure('public.zeus_modellanslutning_gate(uuid,text,text,uuid)'))
     is distinct from '565fe95f4603278dbec3bac69d1f0a15' then
    raise exception '399: oväntad källa för zeus_modellanslutning_gate';
  end if;
  if (select md5(prosrc) from pg_proc where oid = to_regprocedure('public.zeus_modellanslutning_gate_intern_279(uuid,text,text,uuid)'))
     is distinct from 'bdaaf71640b693f0d6d048db4bbd6515' then
    raise exception '399: oväntad källa för zeus_modellanslutning_gate_intern_279';
  end if;
  if (select md5(prosrc) from pg_proc where oid = to_regprocedure('public.zeus_baslinje_omforsok_hantera_386(uuid)'))
     is distinct from 'ac9544b21b8e78c9eb6f251caa11fb17' then
    raise exception '399: oväntad källa för zeus_baslinje_omforsok_hantera_386';
  end if;
  if (select md5(prosrc) from pg_proc where oid = to_regprocedure('public.zeus_selftest_kontrollprov_335()'))
     is distinct from 'ad0b08cfbb48d63007b6a97497925398' then
    raise exception '399: oväntad källa för zeus_selftest_kontrollprov_335';
  end if;
  if to_regprocedure('public.zeus_arende_oppna(jsonb)') is null or to_regprocedure('public.zeus_projektanalys_begar(uuid,text)') is null
     or to_regprocedure('public.zeus_projekt_baslinje_godkand(uuid)') is null or to_regprocedure('public.zeus_projekt_pausar(uuid)') is null then
    raise exception '399 kräver 253 (ärenden), 328 (zeus_projektanalys_begar) och 386';
  end if;
end $kalla399$;

-- Ett kort i reconcile vars osäkerhet är avgränsad (se ovan). Spärrar inte längre andra modeller med samma nyckel.
-- coalesce(c.reason,'unknown'): ett kort utan orsak släpper syskonen (bara credits och quota håller kvar dem).
create function public.zeus_modellanslutning_avklingad_399(p_id uuid)
returns boolean language sql stable security definer set search_path=public as $$
  select exists(
    select 1 from zeus_modellanslutningar c
     where c.id=p_id and c.status='reconcile' and c.access_path='vaxel'
       and coalesce(c.reason,'unknown') not in ('credits','quota')
       and not exists(select 1 from zeus_modellanslutning_prov p
                       where p.connection_id=c.id and p.status in ('claimed','transport','reconcile'))
       and exists(select 1 from zeus_vaxel_log s
                   where s.id=c.last_anrop_id and s.status<>'reserverad' and s.kostnad_sek is not null)
       and not exists(select 1 from zeus_vaxel_log l
                       where l.workspace_id=c.workspace_id and l.provider=c.provider and l.model=c.model
                         and l.status='reserverad')
       and not exists(select 1 from zeus_vaxel_log l left join agent_tasks t on t.id=l.task_id
                       where l.workspace_id=c.workspace_id and l.provider=c.provider and l.model=c.model
                         and l.status='osaker'
                         and (l.created_at>now()-interval '60 minutes'
                              or l.task_id is not null
                                 and t.status is distinct from 'completed' and t.status is distinct from 'failed'
                                 and t.status is distinct from 'cancelled' and t.status is distinct from 'done_test')))
$$;
revoke all on function public.zeus_modellanslutning_avklingad_399(uuid) from public,anon,authenticated,service_role;

create or replace function zeus_modellanslutning_gate(p_workspace uuid,p_provider text,p_model text,p_probe uuid default null)
returns jsonb language plpgsql security definer set search_path=public as $$
declare c zeus_modellanslutningar; p zeus_modellanslutning_prov; allowed boolean;
begin
  perform zeus_modellanslutning_service();
  select * into c from zeus_modellanslutningar where workspace_id=p_workspace and provider=p_provider and model=p_model and access_path='vaxel';
  -- 399: ett syskon i reconcile med avgränsad osäkerhet spärrar inte; kortet självt spärras nedan av sin status.
  if exists(select 1 from zeus_modellanslutningar x join zeus_secrets s on s.grupp_id=x.secret_group
    where s.workspace_id=p_workspace and s.kind=p_provider and s.aktiv and x.access_path='vaxel' and x.status='reconcile'
      and (x.id is not distinct from c.id or not zeus_modellanslutning_avklingad_399(x.id))) then
    return jsonb_build_object('allowed',false,'status','reconcile','id',c.id,'last_anrop_id',c.last_anrop_id);end if;
  if not found then
    if exists(select 1 from zeus_modellanslutningar x join zeus_secrets s on s.grupp_id=x.secret_group
      where s.workspace_id=p_workspace and s.kind=p_provider and s.aktiv and x.access_path='vaxel'
      and (x.status='paused' or x.status='reconcile' and not zeus_modellanslutning_avklingad_399(x.id)
           or x.status<>'available' and x.reason='credits')) then
      return jsonb_build_object('allowed',false,'status','shared_connection_blocked','id',null,'last_anrop_id',null);end if;
    return jsonb_build_object('allowed',p_probe is null,'status','untracked','id',null,'last_anrop_id',null);end if;
  allowed:=c.status='available' and zeus_modellanslutning_nyckel_gallande(c.id);
  if p_probe is not null then
    select * into p from zeus_modellanslutning_prov where id=p_probe and connection_id=c.id;
    allowed:=p.id is not null and p.status in ('claimed','transport') and p.lease_until>now()
      and c.status='probing' and p.connection_version=c.version and zeus_modellanslutning_nyckel_gallande(c.id)
      and zeus_modellanslutning_prov_tillaten(c.id);
  end if;
  if exists(select 1 from zeus_modellanslutningar x where x.secret_group=c.secret_group and x.access_path=c.access_path
    and x.id<>c.id and (x.status='paused' or x.status='reconcile' and not zeus_modellanslutning_avklingad_399(x.id)
      or p_probe is null and x.status<>'available' and x.reason='credits')) then allowed:=false;end if;
  return jsonb_build_object('allowed',coalesce(allowed,false),'status',c.status,'id',c.id,'last_anrop_id',c.last_anrop_id);
end $$;

create or replace function zeus_modellanslutning_gate_intern_279(p_workspace uuid,p_provider text,p_model text,p_probe uuid default null)
returns jsonb language plpgsql stable security definer set search_path=public as $$
declare c zeus_modellanslutningar; p zeus_modellanslutning_prov; allowed boolean;
begin
  select * into c from zeus_modellanslutningar where workspace_id=p_workspace and provider=p_provider and model=p_model and access_path='vaxel';
  -- 399: samma undantag för avklingade syskon som zeus_modellanslutning_gate.
  if exists(select 1 from zeus_modellanslutningar x join zeus_secrets s on s.grupp_id=x.secret_group
    where s.workspace_id=p_workspace and s.kind=p_provider and s.aktiv and x.access_path='vaxel' and x.status='reconcile'
      and (x.id is not distinct from c.id or not zeus_modellanslutning_avklingad_399(x.id))) then
    return jsonb_build_object('allowed',false,'status','reconcile','id',c.id,'last_anrop_id',c.last_anrop_id);end if;
  if not found then
    if exists(select 1 from zeus_modellanslutningar x join zeus_secrets s on s.grupp_id=x.secret_group
      where s.workspace_id=p_workspace and s.kind=p_provider and s.aktiv and x.access_path='vaxel'
      and (x.status='paused' or x.status='reconcile' and not zeus_modellanslutning_avklingad_399(x.id)
           or x.status<>'available' and x.reason='credits')) then
      return jsonb_build_object('allowed',false,'status','shared_connection_blocked','id',null,'last_anrop_id',null);end if;
    return jsonb_build_object('allowed',p_probe is null,'status','untracked','id',null,'last_anrop_id',null);end if;
  allowed:=c.status='available' and zeus_modellanslutning_nyckel_gallande(c.id);
  if p_probe is not null then
    select * into p from zeus_modellanslutning_prov where id=p_probe and connection_id=c.id;
    allowed:=p.id is not null and p.status in ('claimed','transport') and p.lease_until>now()
      and c.status='probing' and p.connection_version=c.version and zeus_modellanslutning_nyckel_gallande(c.id)
      and zeus_modellanslutning_prov_tillaten(c.id);
  end if;
  if exists(select 1 from zeus_modellanslutningar x where x.secret_group=c.secret_group and x.access_path=c.access_path
    and x.id<>c.id and (x.status='paused' or x.status='reconcile' and not zeus_modellanslutning_avklingad_399(x.id)
      or p_probe is null and x.status<>'available' and x.reason='credits')) then allowed:=false;end if;
  return jsonb_build_object('allowed',coalesce(allowed,false),'status',c.status,'id',c.id,'last_anrop_id',c.last_anrop_id);
end $$;

-- ================================================================ baslinjen: ett tekniskt fel är inget nej (386)
-- G0-körning 2: de tre analysuppdragen föll på Växelns 409 ingen_modell (ingen modell gick att anropa) och 386 räknade
-- dem som tre förbrukade försök, beställde om direkt (tre försök på åtta minuter) och öppnade sedan ärendet
-- 32a61604 ("Baslinjeanalysen nekades igen"). Ett sådant fel säger inget om underlaget.
create function public.zeus_baslinje_tekniskt_fel_399(p_status text, p_error text)
returns boolean language sql immutable set search_path = public, pg_temp as $$
  select p_status = 'failed' and coalesce(p_error, '') like 'växeln HTTP 409 ingen_modell:%'
$$;
revoke all on function public.zeus_baslinje_tekniskt_fel_399(text, text) from public, anon, authenticated, service_role;

-- 386:s hantering, ordagrant utom två rader märkta 399: ett tekniskt fel lämnas åt 399:s svep och räknas inte som
-- försök. md5(prosrc) ac9544b21b8e78c9eb6f251caa11fb17 -> c2b83702263c7cbd92abacbfc00bed5a.
create or replace function public.zeus_baslinje_omforsok_hantera_386(p_task uuid)
returns text language plpgsql security definer set search_path = public, pg_temp as $$
declare
  t agent_tasks;
  e agent_events;
  bp board_projects;
  p uuid;
  v_omg int;
  v_omg_nu int;
  v_sista timestamptz;
  v_forsok int;
  v_skal text;
  v_ny uuid;
  v_orsak text;
  max_forsok constant int := 3;  -- originalet och högst två omförsök
begin
  select * into t from agent_tasks where id = p_task;
  if t.id is null or t.created_at < zeus_baslinje_omforsok_fran_386() or t.status not in ('completed', 'failed') then
    return null;
  end if;
  p := substring(t.goal from '^\[TEXTLÄGE\] \[PROJEKTANALYS ([0-9a-f-]{36})\]')::uuid;
  v_omg := substring(t.goal from '^\[TEXTLÄGE\] \[PROJEKTANALYS [0-9a-f-]{36}\] omgång ([0-9]+)')::int;
  if p is null then
    return null;
  end if;
  select * into bp from board_projects where id = p for update;
  if bp.id is null or bp.status <> 'aktiv' or bp.phase in ('Pausat', 'Avvecklat') or zeus_projekt_pausar(p)
     or zeus_projekt_baslinje_godkand(p) then
    return null;
  end if;
  -- Bara projektets senaste analysuppdrag, och bara utan sparad rapport (ur uppdraget eller senare).
  if exists (select 1 from agent_tasks x where x.goal like '[TEXTLÄGE] [PROJEKTANALYS ' || p || ']%'
               and (x.created_at, x.id) > (t.created_at, t.id))
     or exists (select 1 from zeus_projektanalys a where a.project_id = p and (a.task_id = t.id or a.skapad_at >= t.created_at)) then
    return null;
  end if;
  select * into e from agent_events where task_id = t.id and event_type = 'projektanalys_nekad'
   order by created_at desc, id desc limit 1;
  if t.status = 'completed' and e.id is null then
    return null;  -- avslutat utan nej och utan rapport: inte ett nej (270 som förut)
  end if;
  -- Redan hanterat (trigger och svep): samma uppdrag ger aldrig två nästa steg.
  if exists (select 1 from agent_events x where x.task_id = t.id
               and x.event_type in ('baslinje_omforsok_386', 'baslinje_omforsok_386_arende')) then
    return null;
  end if;
  -- 399: ett tekniskt fel (Växeln hade ingen modell) är inget nej och förbrukar inget försök. 399:s svep beställer
  -- om i lugn takt (högst en gång i timmen och sex gånger per dygn), annars beställde triggern om direkt i en tät loop.
  if zeus_baslinje_tekniskt_fel_399(t.status, t.error) then
    return null;
  end if;
  v_skal := case when e.id is not null then
              coalesce(nullif(left(zeus_projektanalys_nekad_orsak_319(p, coalesce(v_omg, 0),
                  case when e.data ->> 'kod' ~ '^[A-Z0-9]{5}$' then e.data ->> 'kod' else 'P0001' end, e.data ->> 'orsak'), 500), ''),
                'Analysen nekades med okänd orsak.')
            else 'Analysuppdraget misslyckades utan sparad rapport.' end;
  v_omg_nu := (select omgang from zeus_projekt_underlag_ko where project_id = p);
  select max(a.skapad_at) into v_sista from zeus_projektanalys a where a.project_id = p;
  select count(*) into v_forsok from agent_tasks x
   where x.goal like '[TEXTLÄGE] [PROJEKTANALYS ' || p || '] omgång ' || coalesce(v_omg_nu, -1) || ' %'
     and x.created_at >= greatest(zeus_baslinje_omforsok_fran_386(), coalesce(v_sista, '-infinity'::timestamptz))
     and not zeus_baslinje_tekniskt_fel_399(x.status, x.error);

  if v_forsok < max_forsok then
    if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
      return null;  -- nödstoppet: inget nytt försök och inget ärende; svepet tar det sedan
    end if;
    v_ny := zeus_projektanalys_begar(p, null);
    if v_ny is not null then
      insert into agent_events (task_id, event_type, data)
      values (t.id, 'baslinje_omforsok_386', jsonb_build_object(
        'project_id', p, 'omgang', v_omg_nu, 'forsok', v_forsok + 1, 'max_forsok', max_forsok,
        'fran_uppdrag', t.id, 'nytt_uppdrag', v_ny, 'skal', v_skal));
      -- Granskningen av 4ebe2947: ett misslyckat original ligger annars kvar i ägarens felkö, där Kör igen ger en
      -- andra analys och kortet blir en ägarfråga. Zeus avfärdar det som 042:s avfärda (i_felko av, händelsen
      -- felko_avfarda), men statusen står kvar som failed: uppdraget är historik, och omförsöket är nästa steg.
      perform set_config('zeus.uppdrag_fn', '1', true);
      update agent_tasks
         set i_felko = false,
             felko_orsak = left(coalesce(felko_orsak || ' ', '') || 'Avfärdad av Zeus (386): ett nytt försök är beställt ('
                                || v_ny || ').', 2000)
       where id = t.id and i_felko and status = 'failed';
      if found then
        insert into agent_events (task_id, event_type, data)
        values (t.id, 'felko_avfarda', jsonb_build_object('aktor', 'zeus', 'migration', '386', 'nytt_uppdrag', v_ny));
      end if;
      perform set_config('zeus.uppdrag_fn', '', true);
      return 'omforsok';
    end if;
    if exists (select 1 from agent_tasks x where x.goal like '[TEXTLÄGE] [PROJEKTANALYS ' || p || ']%'
                 and x.status in ('pending', 'claimed', 'running', 'waiting_approval')) then
      return null;  -- ett annat analysuppdrag väntar redan
    end if;
    v_orsak := 'ett nytt försök kunde inte beställas';
  else
    v_orsak := 'försöken är slut (' || v_forsok || ' av ' || max_forsok || ')';
  end if;

  perform zeus_arende_oppna(jsonb_build_object(
    'klass', 'arbete', 'kalla', 'baslinje_omforsok', 'signatur', 'baslinje386:' || p || ':' || coalesce(v_omg_nu, 0),
    'ansvarig', 'claude', 'project_id', p, 'task_id', t.id, 'migration', '386',
    'rubrik', left('Baslinjeanalysen nekades igen: ' || bp.name, 200),
    'beskrivning', 'Baslinjeanalysen för projektet avslutades utan sparad rapport, och 386 beställde inget nytt försök ('
                   || v_orsak || '). Senaste skäl: ' || v_skal,
    'nasta_atgard', 'Rätta orsaken (mallen, kontrollen eller underlaget) och beställ en ny baslinje. Ingen fråga till ägaren.',
    'underlag', jsonb_build_object('omgang', v_omg_nu, 'forsok', v_forsok, 'max_forsok', max_forsok, 'orsak', v_orsak,
                                   'skal', v_skal, 'status', t.status)));
  insert into agent_events (task_id, event_type, data)
  values (t.id, 'baslinje_omforsok_386_arende', jsonb_build_object('project_id', p, 'omgang', v_omg_nu,
                                                                   'forsok', v_forsok, 'orsak', v_orsak, 'skal', v_skal));
  return 'arende';
end $$;
revoke all on function public.zeus_baslinje_omforsok_hantera_386(uuid) from public, anon, authenticated, service_role;

-- Svepet (pg_cron zeus-avstamning-baslinje-399, minut 23 varje timme):
-- 1. P2: en modellanslutning som stått i reconcile mer än en timme blir ett ärende hos claude (klass arbete), ett per
--    anslutning och anrop; ärendet stängs när anslutningen inte längre står i reconcile. Zeus stämmer aldrig av pengar.
-- 2. Ett projekt vars senaste analysuppdrag (efter 386) föll på ett tekniskt fel får ett nytt analysuppdrag genom
--    zeus_projektanalys_begar, högst en gång per 55 minuter och sex gånger per dygn och projekt. Ett öppet 386-ärende för
--    projektet stängs (lost) med det nya uppdraget, och det gamla uppdraget avfärdas ur felkön som i 386. Vid taket
--    öppnas ett ärende hos claude, som är slutsteget, och projektets öppna 386-ärende stängs (lost) så att det bara
--    finns ett; inget mer beställs förrän ett dygn har gått.
-- Nödstoppet stoppar allt; ett fel på en rad loggas och nästa rad hanteras.
create function public.zeus_avstamning_baslinje_svep_399()
returns int language plpgsql security definer set search_path = public, pg_temp as $$
declare
  c record;
  r record;
  bp board_projects;
  v_n int := 0;
  v_24 int;
  v_sist timestamptz;
  v_ny uuid;
begin
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return 0;
  end if;
  for c in select x.id, x.provider, x.model, x.klass, x.last_anrop_id, x.updated_at
             from zeus_modellanslutningar x
            where x.status = 'reconcile' and x.access_path = 'vaxel' and x.updated_at < now() - interval '1 hour'
  loop
    begin
      perform zeus_arende_oppna(jsonb_build_object(
        'klass', 'arbete', 'kalla', 'vaxel_avstamning',
        'signatur', 'avstamning399:' || c.id || ':' || coalesce(c.last_anrop_id::text, '-'),
        'ansvarig', 'claude', 'migration', '399',
        'rubrik', left('Modellanslutningen väntar på avstämning: ' || c.provider || '/' || c.model, 200),
        'beskrivning', 'Anslutningen ' || c.provider || '/' || c.model || ' (' || coalesce(c.klass, '-')
                       || ') står i reconcile sedan ' || to_char(c.updated_at at time zone 'UTC', 'YYYY-MM-DD HH24:MI')
                       || ' UTC. Modellen får inget arbete. Andra modeller med samma nyckel släpps efter 60 minuter (399). '
                       || 'Anropet ' || coalesce(c.last_anrop_id::text, 'okänt')
                       || ' har en osäker kostnad som står kvar i månadstaket tills ägaren stämt av.',
        'nasta_atgard', 'Utred varför avräkningen föll för anropet i zeus_vaxel_log. Ägaren stämmer av beloppet '
                        || '(zeus_vaxel_avstam); Zeus stämmer aldrig av pengar själv.',
        'underlag', jsonb_build_object('connection_id', c.id, 'anrop_id', c.last_anrop_id)));
    exception when others then
      insert into agent_events (event_type, data)
      values ('avstamning399_fel', jsonb_build_object('fel', left(sqlerrm, 300), 'connection_id', c.id));
    end;
  end loop;
  update zeus_arende z set status = 'lost', stangd_at = clock_timestamp(), uppdaterad_at = clock_timestamp(),
         utfall = 'Anslutningen står inte längre i reconcile.'
   where z.kalla = 'vaxel_avstamning' and z.status in ('oppen', 'pagar')
     and not exists (select 1 from zeus_modellanslutningar x
                      where x.id::text = z.underlag ->> 'connection_id' and x.status = 'reconcile');

  for r in
    select l.id, l.p, l.error
      from (select distinct on (substring(t.goal from '^\[TEXTLÄGE\] \[PROJEKTANALYS ([0-9a-f-]{36})\]'))
                   t.id, t.status, t.error, t.created_at,
                   substring(t.goal from '^\[TEXTLÄGE\] \[PROJEKTANALYS ([0-9a-f-]{36})\]')::uuid p
              from agent_tasks t
             where t.goal like '[TEXTLÄGE] [PROJEKTANALYS %' and t.created_at >= zeus_baslinje_omforsok_fran_386()
             order by substring(t.goal from '^\[TEXTLÄGE\] \[PROJEKTANALYS ([0-9a-f-]{36})\]'), t.created_at desc, t.id desc) l
     where zeus_baslinje_tekniskt_fel_399(l.status, l.error)
       and not exists (select 1 from zeus_projektanalys a where a.project_id = l.p and a.skapad_at >= l.created_at)
  loop
    begin
      select * into bp from board_projects where id = r.p for update;
      if bp.id is null or bp.status <> 'aktiv' or bp.phase in ('Pausat', 'Avvecklat') or zeus_projekt_pausar(r.p)
         or zeus_projekt_baslinje_godkand(r.p) then
        continue;
      end if;
      select count(*), max(e.created_at) into v_24, v_sist from agent_events e
       where e.event_type = 'baslinje_omforsok_399' and e.data ->> 'project_id' = r.p::text
         and e.created_at > now() - interval '24 hours';
      if v_sist > now() - interval '55 minutes' then
        continue;
      end if;
      if v_24 >= 6 then
        perform zeus_arende_oppna(jsonb_build_object(
          'klass', 'arbete', 'kalla', 'baslinje_tekniskt', 'signatur', 'baslinje399:' || r.p,
          'ansvarig', 'claude', 'migration', '399', 'project_id', r.p, 'task_id', r.id,
          'rubrik', left('Baslinjen stoppas av ett tekniskt fel: ' || bp.name, 200),
          'beskrivning', 'Sex nya analysuppdrag på ett dygn föll på samma tekniska fel. Senaste: ' || left(r.error, 500),
          'nasta_atgard', 'Rätta orsaken (Växelns modellval i agent_events, modellval) innan nästa försök. Ingen fråga till ägaren.'));
        -- Projektets öppna 386-ärende stängs (lost, som 386 själv stänger), så att taket ger ett ärende och inte två.
        update zeus_arende z set status = 'lost', stangd_at = clock_timestamp(), uppdaterad_at = clock_timestamp(),
               utfall = 'Ett tekniskt fel stoppade analysen, inte underlaget; ärendet följs i 399:s ärende (baslinje399).'
         where z.kalla = 'baslinje_omforsok' and z.migration = '386' and z.project_id = r.p and z.status in ('oppen', 'pagar');
        continue;
      end if;
      v_ny := zeus_projektanalys_begar(r.p, null);
      if v_ny is null then
        continue;
      end if;
      insert into agent_events (task_id, event_type, data)
      values (r.id, 'baslinje_omforsok_399', jsonb_build_object('project_id', r.p, 'fran_uppdrag', r.id,
              'nytt_uppdrag', v_ny, 'forsok_dygn', v_24 + 1, 'fel', left(r.error, 300)));
      update zeus_arende z set status = 'lost', stangd_at = clock_timestamp(), uppdaterad_at = clock_timestamp(),
             utfall = left('Ett tekniskt fel stoppade analysen, inte underlaget; 399 beställde ett nytt försök (' || v_ny || ').', 2000)
       where z.kalla = 'baslinje_omforsok' and z.migration = '386' and z.project_id = r.p and z.status in ('oppen', 'pagar');
      perform set_config('zeus.uppdrag_fn', '1', true);
      update agent_tasks
         set i_felko = false,
             felko_orsak = left(coalesce(felko_orsak || ' ', '') || 'Avfärdad av Zeus (399): tekniskt fel, ett nytt försök är beställt ('
                                || v_ny || ').', 2000)
       where id = r.id and i_felko and status = 'failed';
      if found then
        insert into agent_events (task_id, event_type, data)
        values (r.id, 'felko_avfarda', jsonb_build_object('aktor', 'zeus', 'migration', '399', 'nytt_uppdrag', v_ny));
      end if;
      perform set_config('zeus.uppdrag_fn', '', true);
      v_n := v_n + 1;
    exception when others then
      begin
        insert into agent_events (task_id, event_type, data)
        values (r.id, 'baslinje399_fel', jsonb_build_object('fel', left(sqlerrm, 300)));
      exception when others then null;
      end;
    end;
  end loop;
  return v_n;
end $$;
revoke all on function public.zeus_avstamning_baslinje_svep_399() from public, anon, authenticated, service_role;

do $cron399$
begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('zeus-avstamning-baslinje-399', '23 * * * *',
      $c$select set_config('request.jwt.claims', '', false); select zeus_avstamning_baslinje_svep_399()$c$);
  end if;
end $cron399$;

-- 335:s självtest (senast i 363) låser grindens källa; det godtar nu också 399:s grind. Ordagrant utom den raden.
-- md5(prosrc) ad0b08cfbb48d63007b6a97497925398 -> ffbab8acc6199986b3c8ac7a1107c8da.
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
    '5. kostnadstaket: högst 2,00 kr i värsta fall per arbetsyta och dygn; dyra vägar provas inte',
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
  w_undan uuid;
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
          and md5((select prosrc from pg_proc where oid = 'zeus_utredning_valj_modell(jsonb)'::regprocedure)) <> '4f13eac80ef46397226ab407cf21e13f'  -- 363
        or md5((select prosrc from pg_proc where oid = 'zeus_utredning_agarfraga_269(uuid)'::regprocedure)) <> '51e8a2693029681173a395b99f5c5754'
        or md5((select prosrc from pg_proc where oid = 'zeus_modell_ranking(text,text,boolean)'::regprocedure)) <> 'ccbb8ebb3babd2005dfef84f98cfc0fd'
        or md5((select prosrc from pg_proc where oid = 'zeus_modellanslutning_gate(uuid,text,text,uuid)'::regprocedure)) not in ('565fe95f4603278dbec3bac69d1f0a15', 'fd91345efa0db6fbc6d32b86c6fcfbcb') then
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
        -- Urvalet: varje kandidat står i skriva, har fungerande nyckel, saknar kvitto och kostar högst 2,00 kr (363).
        if exists (select 1 from zeus_kvitto_startvag_kandidater_335(v_slug) k
                    where not exists (select 1 from zeus_routing r where r.klass = 'skriva' and r.provider = k.provider and r.model = k.model)
                       or k.varsta_kr > 2.00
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
        -- Dyra vägar är aldrig kandidater, och summan av startade provs värsta fall är högst 2,00 kr per dygn (363).
        if exists (select 1 from zeus_routing r join zeus_model_prices_idag mp on mp.provider = r.provider and mp.model = r.model
                    where r.klass = 'skriva' and 3 * (1000 * mp.sek_per_mtok_in + 1000 * mp.sek_per_mtok_out) / 1000000 > 2.00
                      and exists (select 1 from zeus_kvitto_startvag_kandidater_335(v_slug) k where k.provider = r.provider and k.model = r.model)) then
          raise exception 'en väg med värsta fall över 2,00 kr är kandidat';
        end if;
        update zeus_installningar set varde = '6' where nyckel = 'kvitto.startvag_335_per_dygn';
        v := zeus_kvitto_startvag_skriva_335(v_slug);
        v2 := zeus_kvitto_startvag_skriva_335(v_slug);
        select count(*), coalesce(sum((bevis ->> 'varsta_kr')::numeric), 0) into n, v_kr
          from zeus_sjalvandring where nyckel like 'startvag335:' || v_slug || ':%';
        if (v ->> 'lagda')::int < 1 or (v ->> 'dygn_kr')::numeric > 2.00 or (v2 ->> 'dygn_kr')::numeric > 2.00
           or (v2 ->> 'lagda')::int <> 0 or n <> (v ->> 'lagda')::int then
          raise exception 'kostnadstaket höll inte: %, %', v, v2;
        end if;
        -- Varje väg som inte provades hade gått över taket.
        if exists (select 1 from zeus_kvitto_startvag_kandidater_335(v_slug) k
                    where k.behov = 'prov' and k.tyst and (v2 ->> 'dygn_kr')::numeric + k.varsta_kr <= 2.00) then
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
      -- ryms i taket), som kostar mer än taket och aldrig provas (en tredje leverantör, vars nyckel saknas i del 17). 363:
      -- taket är 2,00 kr och fable kostar i dag 1,98 kr; dess pris höjs därför i delen till 2,13 kr i värsta fall.
      update zeus_routing set klass = 'research', ordning = ordning + 100000 where klass = 'skriva';
      insert into zeus_routing (klass, ordning, provider, model)
      select 'skriva', f.n, f.p, f.m
        from (values (1, 'mistral', 'ministral-3b-2512'), (2, 'mistral', 'ministral-8b-2512'), (3, 'openai', 'gpt-6.1-sol'),
                     (4, 'anthropic', 'claude-fable-5-1')) f(n, p, m)
       where f.n <> 2 or del = 8;
      update zeus_model_prices set sek_per_mtok_out = 600 where provider = 'anthropic' and model = 'claude-fable-5-1';
      wz := (select id from zeus_workspaces where slug = 'zeus');
      -- 363 (L14 och ägarlåset i granskningen av 8bbe5be4): driftens modellås och kort i zeus flyttas till en testyta,
      -- och driftens nycklar i zeus är inte aktiva i provet (ett kort med samma nyckelgrupp, pausat eller utan krediter,
      -- stoppar annars provets vägar).
      insert into zeus_workspaces (slug, name, mandate, monthly_budget_sek, status, is_test, vaxel_pa, tillatna_leverantorer)
      values ('selftest-335-' || left(gen_random_uuid()::text, 20), '335 lås och kort undan', 'autonom', 100, 'aktiv', true, false, '{}')
      returning id into w_undan;
      update zeus_model_locks set workspace_id = w_undan where workspace_id = wz;
      update zeus_modellanslutningar set workspace_id = w_undan where workspace_id = wz;
      update zeus_workspaces set status = 'aktiv', vaxel_pa = true,
             tillatna_leverantorer = array(select distinct x from unnest(tillatna_leverantorer
                                       || array(select r.provider from zeus_routing r where r.klass = 'skriva')) x)
       where id = wz;
      perform set_config('zeus.secret_fn', '1', true);
      update zeus_secrets set aktiv = false where workspace_id = wz and aktiv;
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

-- create or replace behåller rättigheterna (273: bara service_role på grinden; 279: ingen på den interna).
do $efter399$
begin
  if (select md5(prosrc) from pg_proc where oid = 'public.zeus_modellanslutning_gate(uuid,text,text,uuid)'::regprocedure)
     is distinct from 'fd91345efa0db6fbc6d32b86c6fcfbcb' then
    raise exception '399: zeus_modellanslutning_gate fick oväntad källa';
  end if;
  if (select md5(prosrc) from pg_proc where oid = 'public.zeus_modellanslutning_gate_intern_279(uuid,text,text,uuid)'::regprocedure)
     is distinct from 'fb1effe2ccaeba24c12d3feee8b9d775' then
    raise exception '399: zeus_modellanslutning_gate_intern_279 fick oväntad källa';
  end if;
  if (select md5(prosrc) from pg_proc where oid = 'public.zeus_baslinje_omforsok_hantera_386(uuid)'::regprocedure)
     is distinct from 'c2b83702263c7cbd92abacbfc00bed5a' then
    raise exception '399: zeus_baslinje_omforsok_hantera_386 fick oväntad källa';
  end if;
  if (select md5(prosrc) from pg_proc where oid = 'public.zeus_selftest_kontrollprov_335()'::regprocedure)
     is distinct from 'ffbab8acc6199986b3c8ac7a1107c8da' then
    raise exception '399: zeus_selftest_kontrollprov_335 fick oväntad källa';
  end if;
  if has_function_privilege('anon', 'public.zeus_modellanslutning_gate(uuid,text,text,uuid)', 'execute')
     or has_function_privilege('authenticated', 'public.zeus_modellanslutning_gate(uuid,text,text,uuid)', 'execute')
     or not has_function_privilege('service_role', 'public.zeus_modellanslutning_gate(uuid,text,text,uuid)', 'execute')
     or has_function_privilege('service_role', 'public.zeus_modellanslutning_avklingad_399(uuid)', 'execute')
     or has_function_privilege('authenticated', 'public.zeus_modellanslutning_avklingad_399(uuid)', 'execute')
     or has_function_privilege('service_role', 'public.zeus_avstamning_baslinje_svep_399()', 'execute')
     or has_function_privilege('service_role', 'public.zeus_baslinje_omforsok_hantera_386(uuid)', 'execute') then
    raise exception '399: oväntade rättigheter efter installationen';
  end if;
end $efter399$;

-- Driftprovet läser bara schemat och kör ingen fixtur; beteendet prövas i tests/db/avstamning_399.sql.
-- Security definer med fast search_path (som 395): del 4 anropar zeus_baslinje_tekniskt_fel_399, som är återkallad
-- från service_role; som invoker gav självtestet permission denied för service_role.
create function public.zeus_selftest_avstamning_399()
returns table(test text, ok boolean, detalj text)
language sql stable security definer set search_path = public, pg_temp as $test399$
  select 'Växelns grind', exists (
    select 1 from pg_proc p where p.oid = to_regprocedure('public.zeus_modellanslutning_gate(uuid,text,text,uuid)')
       and md5(p.prosrc) = 'fd91345efa0db6fbc6d32b86c6fcfbcb' and p.prosecdef),
    'Ett avklingat syskon i reconcile spärrar inte; kortet självt spärras av sin status'
  union all
  select 'Rankningens grind', exists (
    select 1 from pg_proc p where p.oid = to_regprocedure('public.zeus_modellanslutning_gate_intern_279(uuid,text,text,uuid)')
       and md5(p.prosrc) = 'fb1effe2ccaeba24c12d3feee8b9d775' and p.prosecdef),
    'Samma undantag i SQL-rankningen'
  union all
  select 'Avklingningens rättigheter',
    to_regprocedure('public.zeus_modellanslutning_avklingad_399(uuid)') is not null
      and not has_function_privilege('service_role', 'public.zeus_modellanslutning_avklingad_399(uuid)', 'execute')
      and not has_function_privilege('authenticated', 'public.zeus_modellanslutning_avklingad_399(uuid)', 'execute')
      and not has_function_privilege('anon', 'public.zeus_modellanslutning_avklingad_399(uuid)', 'execute'),
    'Bara grindarna (ägaren) kör avklingningen'
  union all
  select 'Baslinjens tekniska fel', exists (
    select 1 from pg_proc p where p.oid = to_regprocedure('public.zeus_baslinje_omforsok_hantera_386(uuid)')
       and md5(p.prosrc) = 'c2b83702263c7cbd92abacbfc00bed5a')
      and zeus_baslinje_tekniskt_fel_399('failed', 'växeln HTTP 409 ingen_modell: ingen kandidat')
      and not zeus_baslinje_tekniskt_fel_399('completed', 'växeln HTTP 409 ingen_modell: x')
      and not zeus_baslinje_tekniskt_fel_399('failed', 'zeus_spärr: nuläget beläggs inte'),
    'Ett tekniskt fel förbrukar inget baslinjeförsök i 386'
  union all
  select 'Svepets rättigheter',
    to_regprocedure('public.zeus_avstamning_baslinje_svep_399()') is not null
      and not has_function_privilege('service_role', 'public.zeus_avstamning_baslinje_svep_399()', 'execute')
      and not has_function_privilege('authenticated', 'public.zeus_avstamning_baslinje_svep_399()', 'execute'),
    'Bara pg_cron (ägaren) kör svepet'
$test399$;
revoke all on function public.zeus_selftest_avstamning_399() from public, anon, authenticated;
grant execute on function public.zeus_selftest_avstamning_399() to service_role;
do $sjalvtest399$
begin
  if not (select p.prosecdef and p.proconfig @> array['search_path=public, pg_temp'] from pg_proc p
           where p.oid = 'public.zeus_selftest_avstamning_399()'::regprocedure)
     or has_function_privilege('anon', 'public.zeus_selftest_avstamning_399()', 'execute')
     or has_function_privilege('authenticated', 'public.zeus_selftest_avstamning_399()', 'execute')
     or not has_function_privilege('service_role', 'public.zeus_selftest_avstamning_399()', 'execute') then
    raise exception '399: självtestet är inte security definer med search_path, eller har fel rättigheter';
  end if;
end $sjalvtest399$;
