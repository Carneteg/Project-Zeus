-- 373: granskarprov i återprovskedjan. Ersätter den strukna 368 (supabase/migrations/strukna/368_granskarprov.sql),
-- som aldrig kördes i drift: driftens torrkörning stoppade vid självtestet med 7/9. Felet låg i självtestets fixtur
-- för del 6, inte i funktionerna. Del 6 väljer en annan modell (m2) hos granskarens leverantör och skapar en anslutning
-- för den; i drift har den modellen (openai/gpt-6-luna, klassa) redan en anslutning med prov i arbetsytan zeus, som
-- fixturen inte tar bort, så inserten krockade med den unika nyckeln (del 6), och del 9 föll som följd. Funktionerna
-- är 368:s ordagrant utom självtestets del 6, där m2 nu väljs bara bland modeller utan en anslutning med prov i
-- arbetsytan; självtestets md5 är därför ny. Slutfor, kandidatgrinden, versionen och beställningen har samma källa och
-- md5 som i 368, och funktionsnamnen står kvar (zeus_selftest_granskarprov_368), så att diffen mot 368 är liten. Utanför
-- funktionerna har bara huvudet, kontrollblockens namn och felens nummer ändrats. 368 kunde inte rättas på plats,
-- eftersom driftskriptet stoppar en migrationsfil som ändrats efter att den kom in på main.
--
-- Granskarprov i återprovskedjan. Ett kontrollprov för klassen granska prövar att modellen kan granska, och ett
-- klarat prov blir ett godkännande i zeus_modell_godkannande, som 273:s kandidatgrind kräver för en granskare.
--
-- Problemet (belagt i repot): zeus_modell_godkannande är tom i drift. 038 säger att den fylls av provuppgifterna, som
-- ströks 2026-10-15; i dag skriver bara självtester dit (273, 363, 365). 273:s zeus_modellanslutning_kandidat kräver för
-- klassen granska en godkänd rad där, en klar rad i zeus_vaxel_log för samma klass, leverantör och modell, en byggorder i
-- granskas och en annan familj än byggarens. Växeln (index.ts) frågar grinden för varje granskarkandidat när återproven
-- är på (utom för ett kontrollprov), så ingen granskare i en annan familj än anthropic kan väljas. Ägaren har sagt ja
-- till ett kontrollprov.
--
-- Lösningen bor i den befintliga återprovskedjan (273): pg_cron zeus-modellanslutning-aterprov -> zeus_modellanslutning_koa
-- -> molnets kontrolluppdrag (scripts/modellanslutning_aterprov.py) -> Växeln med recovery_probe_id -> Växelns
-- probeRequest och probeCapabilityOK (recovery.ts) -> zeus_modellanslutning_slutfor. Växeln (samma PR) byter för klassen
-- granska nonce-ekot mot ett granskningsprov med prompt_version granskarprov-v1: en kort fast diff med ett känt fel och
-- verktyget utlatande i molnets form; godkänt bara om utlåtandet underkänner diffen och kriterium 1. 373 gör:
--   1. zeus_granskarprov_version(provider, model): provets version och modellens pris i dag,
--      'granskarprov-v1 pris <in>/<ut>' (kr per miljon tokens ur zeus_model_prices_idag, '-' om priset saknas). Värdet
--      sparas som promptversion i godkännandet. Ingen API-roll kör den.
--   2. zeus_modellanslutning_slutfor ersätts (create or replace, samma signatur, ägare, ACL och search_path). För allt
--      utom ett granskarprov är beteendet exakt 273:s. Ett granskarprov är ett prov för en anslutning med klass granska
--      vars kvitto i zeus_vaxel_log har prompt_version granskarprov-v1 (alltså bara från en Växel med provets recovery.ts;
--      ett nonce-eko från en äldre Växel ger inget godkännande). För ett granskarprov:
--        - anslutningen blir tillgänglig när anropet gick igenom (klar, kostnad, tokens ut, samma version, giltig lease
--          och nyckel), också om granskningen underkändes. Annars skulle ett underkänt kvalitetsprov stänga modellen för
--          alla klasser i arbetsytan, och med orsaken unknown utan nytt prov (273:s schema). Kvaliteten bärs av
--          godkännandet, som kandidatgrinden kräver för granska.
--        - zeus_modell_godkannande (klass granska) skrivs bara när anropet gick igenom: godkand = p_capability_ok,
--          totalt + 1, klarade + 1 vid godkänt, promptversion = zeus_granskarprov_version, kontrollerad_at = now().
--          Med en annan promptversion än förut börjar räkningen om (klarade 0 eller 1, totalt 1). Ett transportfel, ett
--          osäkert anrop eller en pausad anslutning skriver ingenting (inget kvalitetsbesked).
--      Valet: en ersättning i stället för en trigger på zeus_modellanslutning_prov, eftersom triggern inte kan ändra
--      slutfor:s beslut om anslutningens status (uppdateringen av anslutningen kommer efter provraden), och utan det
--      stänger ett underkänt granskarprov modellen för alla klasser. Ersättningen är en textersättning av 273:s källa
--      med tre tillägg; källkontrollen överst kräver 273:s md5.
--   3. zeus_modellanslutning_kandidat ersätts (samma signatur, ägare, ACL och search_path). För klassen granska godtas
--      bara ett godkännande vars promptversion är zeus_granskarprov_version för modellen i dag, eller saknas (null:
--      rader som skrivits utanför provet, i dag bara 273:s, 363:s och 365:s självtester, gäller som förut). Ett
--      godkännande från provet blir alltså ogiltigt när provets version eller modellens pris (in/ut) byts. Andra
--      klasser: exakt 273:s villkor.
--   4. zeus_granskarprov_bestall(p_provider, p_model) returns jsonb: ägaren (giltig session), service_role eller ett
--      anrop utan API-roll. Modellen ska stå i zeus_routing för granska, vara implementerad i Växeln, ha aktivt pris i dag
--      (in och ut) och aktiv leverantör, och arbetsytan zeus ska vara aktiv med Växeln på, leverantören tillåten och en
--      aktiv nyckel. Då skapas eller återanvänds anslutningsraden i arbetsytan zeus (klass granska, förmåga tools) och
--      görs redo för prov som ägarens probe_now i 273 (status ready_to_probe, manual_probe, next_probe_at = now(), den
--      aktuella nyckeln bunden), så att zeus_modellanslutning_koa köar ett kontrolluppdrag. Idempotent: pågår ett prov
--      (status probing eller ett prov i claimed, transport eller reconcile) eller är raden redan beställd, ändras
--      ingenting. Nekas (inget ändras): återproven avstängda (vaxel.connection_recovery.v1 inte true, aterprov_av),
--      nödstoppet på (nodstopp), ingen påslagen molnarbetare zeus-cloud med förmågan modellanslutning_aterprov
--      (molnet_saknar_formaga; samma villkor som 273:s zeus_modellanslutning_koa, läst ur agent_workers, som molnet
--      håller aktuell; att arbetaren faktiskt kör prövas inte), en befintlig rad i en annan klass än granska
--      (annan_klass: beställningen skapar bara en ny rad eller återanvänder en granska-rad), en pausad rad eller en som
--      väntar på avstämning, en otillgänglig rad med orsaken credits, en nyckelgrupp som 273:s grind håller stängd (en rad
--      i gruppen pausad, i avstämning eller utan krediter: nyckelgruppen_blockerad) och en modell med osäkra anrop.
--      Följder som är 273:s logik och inte ändras av 373:
--        - Medan raden väntar (ready_to_probe) eller provas (probing) är modellen inte tillgänglig för vanliga anrop i
--          arbetsytan zeus, i alla klasser (273:s grind kräver status available för en spårad rad). Före beställningen är
--          en modell utan rad ospårad och tillgänglig. Väntetiden är normalt någon minut (koa varje minut, en
--          molnkörning); kör molnet inte, står raden kvar som ready_to_probe utan tidsgräns tills ägaren pausar den eller
--          ett prov körs.
--        - Fallerar transporten i provet (HTTP-fel, kvot, krediter) blir raden unavailable, och modellen är då inte
--          tillgänglig i arbetsytan zeus i någon klass tills ett nytt prov lyckas (orsaken avgör om och när, 273:s
--          zeus_modellanslutning_nasta; credits väntar på ägaren och stänger dessutom nyckelgruppen). Enligt
--          migrationerna (zeus_routing i en PG16-kedja i driftens ordning) gäller det för openai/gpt-6.1-sol klasserna
--          granska, koda-liten och koda-stor, och för xiaomi_mimo/mimo-v2.6-pro granska, koda-stor och skriva.
--        - Ett lyckat anrop gör raden available igen, oavsett granskningens utfall.
--   5. zeus_selftest_granskarprov_368(): 9 delar, rullas tillbaka; ingen API-roll kör den.
-- Inga nya tabeller, kolumner, inställningar, triggrar eller cron. Ägare postgres, security definer, search_path public.
-- Källkontroll (md5 av pg_get_functiondef i en PG16-kedja i driftens ordning, scripts/isolerat_prov.bas_ordning; inte
-- läst i drift av Claude):
--   zeus_modellanslutning_slutfor(uuid,uuid,boolean)            918de89c4bc3ea5635dc53da4cb6249f (273)
--   zeus_modellanslutning_kandidat(uuid,text,text,text,uuid)    7709f06b2742c69a8803afca9792adbc (273)
-- Driftordning: kräver 038 och 273 (i drift). Växeln med granskarprovets recovery.ts behövs för att ett prov ska ge ett
-- godkännande; utan den ändrar 373 inget beteende (inget kvitto har prompt_version granskarprov-v1).
-- Självtest: select * from zeus_selftest_granskarprov_368(); Prov: tests/db/granskarprov_373.sh och
-- tests/test_migration_373.py. Återställning: supabase/rollback/373_granskarprov.sql.

-- ================================================================ kontroll överst, innan något ändras
do $kalla373$
declare
  r record;
begin
  if to_regclass('public.zeus_modell_godkannande') is null or to_regclass('public.zeus_modellanslutningar') is null
     or to_regclass('public.zeus_modellanslutning_prov') is null or to_regclass('public.zeus_model_prices_idag') is null
     or to_regprocedure('public.zeus_modellanslutning_claim(uuid)') is null
     or to_regprocedure('public.zeus_modellanslutning_prov_starta(uuid,uuid)') is null
     or to_regprocedure('public.zeus_modellanslutning_koa()') is null
     or to_regprocedure('public.zeus_modellanslutning_nasta(text,timestamptz,timestamptz,integer,timestamptz,timestamptz)') is null
     or to_regprocedure('public.zeus_modellanslutning_nyckel_gallande(uuid)') is null
     or to_regprocedure('public.zeus_modellanslutning_familj(text)') is null
     or to_regprocedure('public.zeus_modellanslutning_service()') is null
     or to_regprocedure('public.zeus_require_owner()') is null or to_regprocedure('public.zeus_agarens_session()') is null
     or to_regprocedure('public.zeus_vaxel_implementerade()') is null then
    raise exception 'zeus_spärr: 373 kräver 038 och 273. Ingenting ändrat.';
  end if;
  if (select count(*) from pg_attribute a where a.attrelid = 'public.zeus_modell_godkannande'::regclass and not a.attisdropped
        and (a.attname, format_type(a.atttypid, a.atttypmod)) in (('klass', 'text'), ('provider', 'text'), ('model', 'text'),
          ('godkand', 'boolean'), ('klarade', 'integer'), ('totalt', 'integer'), ('promptversion', 'text'),
          ('kontrollerad_at', 'timestamp with time zone'))) <> 8
     or not exists (select 1 from pg_attribute a where a.attrelid = 'public.zeus_vaxel_log'::regclass and not a.attisdropped
          and a.attname = 'prompt_version' and format_type(a.atttypid, a.atttypmod) = 'text') then
    raise exception 'zeus_spärr: 373: zeus_modell_godkannande (038) eller zeus_vaxel_log.prompt_version (036) har inte väntad form. Ingenting ändrat.';
  end if;
  for r in select * from (values
      ('public.zeus_modellanslutning_slutfor(uuid,uuid,boolean)', '918de89c4bc3ea5635dc53da4cb6249f'),
      ('public.zeus_modellanslutning_kandidat(uuid,text,text,text,uuid)', '7709f06b2742c69a8803afca9792adbc')) x(fn, md5) loop
    -- 373:s egen källa godtas också, så att filen kan köras igen.
    if md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.md5
       and md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from (case r.fn
         when 'public.zeus_modellanslutning_slutfor(uuid,uuid,boolean)' then 'a6e715dcecf86d8e011b9e34770890cb'
         else '31099423ff07119f5320d3477c9a141e' end) then
      raise exception 'zeus_spärr: 373: okänd källa för % (md5 %). Ingenting ändrat.', r.fn,
        coalesce(md5(pg_get_functiondef(to_regprocedure(r.fn))), 'saknas');
    end if;
    if (select coalesce(p.proacl::text, '') || '|' || pg_get_userbyid(p.proowner) || '|' || p.prosecdef::text || '|'
               || coalesce(array_to_string(p.proconfig, ','), '')
          from pg_proc p where p.oid = to_regprocedure(r.fn))
       is distinct from '{postgres=X/postgres,service_role=X/postgres}|postgres|true|search_path=public' then
      raise exception 'zeus_spärr: 373: oväntad ägare, ACL, security eller search_path för %. Ingenting ändrat.', r.fn;
    end if;
  end loop;
  for r in select * from (values
      ('public.zeus_granskarprov_version(text,text)', '8decb6b6a6769d2df99c0c1d18d413e6'),
      ('public.zeus_granskarprov_bestall(text,text)', '3e39cba41057168564acac36803e5138'),
      ('public.zeus_selftest_granskarprov_368()', '00da5663bed1c8fdb6caaf423ca8196a')) x(fn, efter) loop
    if to_regprocedure(r.fn) is not null and md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter then
      raise exception 'zeus_spärr: 373: % finns redan med en annan källa. Ingenting ändrat.', r.fn;
    end if;
  end loop;
end $kalla373$;

-- ================================================================ 1. provets version och modellens pris
create or replace function public.zeus_granskarprov_version(p_provider text, p_model text)
returns text language sql stable security definer set search_path = public as $$
  select 'granskarprov-v1 pris ' || coalesce((select coalesce(mp.sek_per_mtok_in::text, '-') || '/' || coalesce(mp.sek_per_mtok_out::text, '-')
    from zeus_model_prices_idag mp where mp.provider = p_provider and mp.model = p_model and mp.aktiv), '-/-')
$$;
revoke all on function public.zeus_granskarprov_version(text, text) from public, anon, authenticated, service_role;

-- ================================================================ 2. slutfor: 273:s källa med granskarprovet
create or replace function public.zeus_modellanslutning_slutfor(p_probe uuid,p_anrop_id uuid,p_capability_ok boolean default false)
returns jsonb language plpgsql security definer set search_path=public as $$
declare p zeus_modellanslutning_prov;c zeus_modellanslutningar;l zeus_vaxel_log;good boolean;uncertain boolean;
  granskarprov boolean;transport_ok boolean;v_version text;
begin
  perform zeus_modellanslutning_service();
  select * into p from zeus_modellanslutning_prov where id=p_probe;
  select * into c from zeus_modellanslutningar where id=p.connection_id for update;
  select * into p from zeus_modellanslutning_prov where id=p_probe for update;
  select * into l from zeus_vaxel_log where id=p_anrop_id;
  if p.id is null or p.status not in ('transport','reconcile') or p.anrop_id is distinct from p_anrop_id or l.id is null
    or (l.workspace_id,l.provider,l.model,l.klass,l.idempotency_key)
      is distinct from(c.workspace_id,c.provider,c.model,c.klass,'connection-probe:'||p.id) then
    raise exception 'zeus_spärr: kontrollprovets kvitto matchar inte';end if;
  uncertain:=l.status in ('reserverad','osaker') or l.kostnad_sek is null;
  good:=l.status='klar' and l.kostnad_sek>=0 and l.tokens_out>0 and p_capability_ok is true
    and c.status='probing' and c.version=p.connection_version and p.lease_until>now()
    and zeus_modellanslutning_nyckel_gallande(c.id);
  -- 368: ett granskarprov (klass granska, Växelns granskningsprov) gör anslutningen tillgänglig när anropet gick igenom;
  -- granskningens utfall blir ett godkännande i zeus_modell_godkannande, som kandidatgrinden kräver för granska.
  granskarprov:=c.klass='granska' and l.prompt_version is not distinct from 'granskarprov-v1';
  transport_ok:=l.status='klar' and l.kostnad_sek>=0 and l.tokens_out>0
    and c.status='probing' and c.version=p.connection_version and p.lease_until>now()
    and zeus_modellanslutning_nyckel_gallande(c.id);
  if granskarprov then good:=coalesce(transport_ok,false) and not coalesce(uncertain,false);end if;
  update zeus_modellanslutning_prov set status=case when uncertain then 'reconcile' when good then 'success' else 'failed' end,
    capability_ok=p_capability_ok,finished_at=case when uncertain then null else now() end where id=p.id;
  update zeus_modellanslutningar set
    status=case when status='paused' then 'paused' when uncertain then 'reconcile' when good then 'available' else 'unavailable' end,
    next_probe_at=case when status='paused' or uncertain or good then null else
      zeus_modellanslutning_nasta(reason,provider_reset_at,owner_reset_at,temporary_attempts,now(),p.claimed_at) end,
    last_success_at=case when good then l.created_at else last_success_at end,
    blocked_step=case when uncertain then 'Avstämning av möjlig verkställighet eller kostnad'
      when good then null when status='paused' then 'Anslutningen är pausad av ägaren'
      else 'Kontrollprovet verifierade inte förmågan' end,
    version=version+1,updated_at=now() where id=c.id;
  if granskarprov and good then
    v_version:=zeus_granskarprov_version(c.provider,c.model);
    insert into zeus_modell_godkannande as g(klass,provider,model,godkand,klarade,totalt,promptversion,kontrollerad_at)
      values('granska',c.provider,c.model,p_capability_ok is true,case when p_capability_ok is true then 1 else 0 end,1,v_version,now())
    on conflict (klass,provider,model) do update set godkand=excluded.godkand,
      klarade=case when g.promptversion is not distinct from excluded.promptversion then g.klarade+excluded.klarade else excluded.klarade end,
      totalt=case when g.promptversion is not distinct from excluded.promptversion then g.totalt+1 else 1 end,
      promptversion=excluded.promptversion,kontrollerad_at=excluded.kontrollerad_at;
    return jsonb_build_object('available',true,'reconcile',false,'granskarprov',p_capability_ok is true);
  end if;
  return jsonb_build_object('available',coalesce(good,false),'reconcile',uncertain);
end $$;
-- Rättigheterna är 273:s (create or replace behåller dem; kontrollen efteråt prövar dem).

-- ================================================================ 3. kandidatgrinden: aktuell provversion för granska
create or replace function public.zeus_modellanslutning_kandidat(p_workspace uuid,p_provider text,p_model text,p_klass text,p_task uuid default null)
returns jsonb language plpgsql security definer set search_path=public as $$
declare eligible boolean;o zeus_byggorder;
begin
  perform zeus_modellanslutning_service();
  select exists(select 1 from zeus_modell_godkannande g
    join zeus_model_prices_idag mp on mp.provider=g.provider and mp.model=g.model and mp.aktiv
    join zeus_providers p on p.id=g.provider and p.aktiv
    join zeus_workspaces w on w.id=p_workspace and w.status='aktiv' and w.vaxel_pa and g.provider=any(w.tillatna_leverantorer)
    where g.klass=p_klass and g.provider=p_provider and g.model=p_model and g.godkand
      and p_provider=any(zeus_vaxel_implementerade()) and mp.sek_per_mtok_in is not null and mp.sek_per_mtok_out is not null
      -- 368: ett godkännande från granskarprovet gäller bara för provets version och modellens pris i dag.
      and (p_klass<>'granska' or g.promptversion is null or g.promptversion=zeus_granskarprov_version(g.provider,g.model))
      and exists(select 1 from zeus_routing where klass=p_klass and provider=p_provider and model=p_model)
      and exists(select 1 from zeus_vaxel_log l where l.klass=p_klass and l.provider=p_provider
        and l.model=p_model and l.status='klar' and l.kostnad_sek is not null and l.tokens_out>0)) into eligible;
  if p_klass='granska' then
    select * into o from zeus_byggorder where task_id=p_task and status='granskas';
    eligible:=eligible and o.id is not null and o.head_sha is not null and o.bygg_leverantor is not null
      and zeus_modellanslutning_familj(o.bygg_leverantor)<>zeus_modellanslutning_familj(p_provider);
  end if;
  if p_task is not null and not exists(select 1 from agent_tasks where id=p_task and workspace_id=p_workspace) then eligible:=false;end if;
  return jsonb_build_object('allowed',coalesce(eligible,false));
end $$;
-- Rättigheterna är 273:s (create or replace behåller dem; kontrollen efteråt prövar dem).

-- ================================================================ 4. beställningen
create or replace function public.zeus_granskarprov_bestall(p_provider text, p_model text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  ws zeus_workspaces;
  c zeus_modellanslutningar;
  k record;
  svar jsonb;
begin
  if zeus_request_role() not in ('service_role', '') then
    perform zeus_require_owner();
    if not zeus_agarens_session() then raise exception 'zeus_spärr: bara ägaren med giltig session'; end if;
  end if;
  svar := jsonb_build_object('provider', p_provider, 'model', p_model, 'klass', 'granska');
  -- Samma förutsättningar som 273:s schema (koa och claim): utan dem köas inget prov, och raden skulle bara stå och vänta.
  if not coalesce((zeus_installning('vaxel.connection_recovery.v1') #>> '{}')::boolean, false) then
    return svar || jsonb_build_object('accepted', false, 'reason', 'aterprov_av');
  end if;
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return svar || jsonb_build_object('accepted', false, 'reason', 'nodstopp');
  end if;
  if not exists (select 1 from agent_workers where name = 'zeus-cloud' and enabled and 'modellanslutning_aterprov' = any (capabilities)) then
    return svar || jsonb_build_object('accepted', false, 'reason', 'molnet_saknar_formaga');
  end if;
  if p_provider is null or p_model is null
     or not exists (select 1 from zeus_routing where klass = 'granska' and provider = p_provider and model = p_model) then
    return svar || jsonb_build_object('accepted', false, 'reason', 'saknar_routing');
  end if;
  if not p_provider = any (zeus_vaxel_implementerade())
     or not exists (select 1 from zeus_providers where id = p_provider and aktiv)
     or not exists (select 1 from zeus_model_prices_idag mp where mp.provider = p_provider and mp.model = p_model and mp.aktiv
                      and mp.sek_per_mtok_in is not null and mp.sek_per_mtok_out is not null) then
    return svar || jsonb_build_object('accepted', false, 'reason', 'saknar_pris');
  end if;
  select * into ws from zeus_workspaces where slug = 'zeus';
  if ws.id is null or ws.status <> 'aktiv' or not ws.vaxel_pa or not p_provider = any (ws.tillatna_leverantorer) then
    return svar || jsonb_build_object('accepted', false, 'reason', 'arbetsytan_tillater_inte');
  end if;
  -- Samma serialisering som 273:s claim (nyckelgruppen), så att beställningen och ett pågående prov inte korsar varandra.
  select id, grupp_id, nyckel_satt_den into k from zeus_secrets
   where workspace_id = ws.id and kind = p_provider and aktiv order by nyckel_satt_den desc, id limit 1;
  if k.id is null then
    return svar || jsonb_build_object('accepted', false, 'reason', 'saknar_nyckel');
  end if;
  perform pg_advisory_xact_lock(hashtextextended(k.grupp_id::text, 273));
  select * into c from zeus_modellanslutningar
   where workspace_id = ws.id and provider = p_provider and model = p_model and access_path = 'vaxel' for update;
  if c.id is not null then
    svar := svar || jsonb_build_object('id', c.id);
    -- Bara en ny rad eller en befintlig granska-rad: en rad i en annan klass bär en annan arbetsrolls återprov.
    if c.klass <> 'granska' then
      return svar || jsonb_build_object('accepted', false, 'reason', 'annan_klass', 'nuvarande_klass', c.klass);
    end if;
    if c.status = 'probing' or exists (select 1 from zeus_modellanslutning_prov
         where connection_id = c.id and status in ('claimed', 'transport', 'reconcile')) then
      return svar || jsonb_build_object('accepted', true, 'reason', 'prov_pagar', 'version', c.version);
    end if;
    if c.status = 'ready_to_probe' and c.manual_probe and c.klass = 'granska' and c.secret_id = k.id then
      return svar || jsonb_build_object('accepted', true, 'reason', 'redan_bestalld', 'version', c.version);
    end if;
    if c.status in ('paused', 'reconcile') then
      return svar || jsonb_build_object('accepted', false, 'reason', c.status);
    end if;
    if c.status <> 'available' and c.reason = 'credits' then
      return svar || jsonb_build_object('accepted', false, 'reason', 'credits');
    end if;
  end if;
  -- Som 273:s grind: en pausad rad, en avstämning eller slut på krediter i nyckelgruppen stänger hela gruppen; då nekas.
  if exists (select 1 from zeus_modellanslutningar x where x.secret_group = k.grupp_id and x.access_path = 'vaxel'
               and (x.status in ('paused', 'reconcile') or x.status <> 'available' and x.reason = 'credits')) then
    return svar || jsonb_build_object('accepted', false, 'reason', 'nyckelgruppen_blockerad');
  end if;
  if exists (select 1 from zeus_vaxel_log l where l.workspace_id = ws.id and l.provider = p_provider and l.model = p_model
               and l.status in ('reserverad', 'osaker')) then
    return svar || jsonb_build_object('accepted', false, 'reason', 'osakert_anrop');
  end if;
  if c.id is null then
    insert into zeus_modellanslutningar (workspace_id, provider, model, klass, capability, status, reason, assumption,
      secret_id, secret_group, secret_set_at, next_probe_at, signal_at, manual_probe, blocked_step)
    values (ws.id, p_provider, p_model, 'granska', 'tools', 'ready_to_probe', 'unknown',
      'Granskarprov beställt (368); ingen känd störning', k.id, k.grupp_id, k.nyckel_satt_den, now(), now(), true,
      'Granskarprov väntar på kontrolluppdraget')
    returning * into c;
    return svar || jsonb_build_object('id', c.id, 'accepted', true, 'reason', 'ny', 'version', c.version);
  end if;
  -- Som ägarens probe_now i 273: beredskap för prov, aldrig bevis på tillgänglighet; den aktuella nyckeln binds.
  update zeus_modellanslutningar set status = 'ready_to_probe', next_probe_at = now(), signal_at = now(),
    manual_probe = true, secret_id = k.id, secret_group = k.grupp_id, secret_set_at = k.nyckel_satt_den,
    blocked_step = 'Granskarprov väntar på kontrolluppdraget', version = version + 1, updated_at = now()
   where id = c.id returning * into c;
  return svar || jsonb_build_object('accepted', true, 'reason', 'bestalld', 'version', c.version);
end $$;
revoke all on function public.zeus_granskarprov_bestall(text, text) from public, anon, authenticated, service_role;
grant execute on function public.zeus_granskarprov_bestall(text, text) to authenticated, service_role;

-- ================================================================ 5. självtest
create or replace function public.zeus_selftest_granskarprov_368()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  agare constant text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  tjanst constant text := '{"role":"service_role"}';
  namn text[] := array[
    '1. rättigheter: slutfor och kandidatgrinden har 273:s ägare och ACL; beställningen körs av service_role och ägaren, inte av anon eller en inloggad utan ägarens session; versionen och självtestet av ingen API-roll',
    '2. beställningen: nekar en modell utan routing för granska; skapar en anslutning i arbetsytan zeus som köas (ready_to_probe, manuellt, klass granska); samma beställning igen och under ett pågående prov ändrar ingenting',
    '3. lyckat prov: anslutningen blir tillgänglig och godkännandet skrivs (granska, godkänt, 1 av 1, provets version och pris)',
    '4. kandidatgrinden: släpper granskaren i en annan familj när godkännandet, ett klart kvitto och en order i granskas finns; inte i byggarens familj, inte med en annan provversion eller ett ändrat pris; ett godkännande utan provversion gäller som förut',
    '5. underkänt prov: anslutningen är tillgänglig, godkännandet blir underkänt (1 av 2) och grinden släpper inte granskaren; med en äldre provversion i raden börjar räkningen om (1 av 1)',
    '6. andra klasser och äldre prov: ett prov i en annan klass och ett nonce-eko för granska (äldre Växel) skriver inget godkännande och följer 273',
    '7. transportfel: ett granskarprov med ett fel från leverantören skriver inget godkännande och anslutningen blir otillgänglig som i 273',
    '8. annan klass: en befintlig anslutning i en annan klass än granska nekas med annan_klass och ändras inte',
    '9. förutsättningar: avstängda återprov, nödstoppet, ett moln utan förmågan modellanslutning_aterprov, slut på krediter i raden och en blockerad nyckelgrupp nekas var för sig, och ingen anslutning ändras'];
  fel text[] := array_fill(null::text, array[9]);
  fp text;
  rulla constant text := 'zeus_selftest_368_del';
  ws uuid; gv record; gl text; gm text; c uuid; p uuid; l uuid; r jsonb; n int; tk uuid; pid uuid; plan uuid; o1 uuid;
  g zeus_modell_godkannande; cr zeus_modellanslutningar; m2 text; c2 uuid; j int;
begin
  -- 1
  begin
    for j in 1 .. 2 loop
      if (select coalesce(p2.proacl::text, '') || '|' || pg_get_userbyid(p2.proowner) || '|' || p2.prosecdef::text || '|'
                 || coalesce(array_to_string(p2.proconfig, ','), '') from pg_proc p2
           where p2.oid = to_regprocedure((array['public.zeus_modellanslutning_slutfor(uuid,uuid,boolean)',
                                                  'public.zeus_modellanslutning_kandidat(uuid,text,text,text,uuid)'])[j]))
         is distinct from '{postgres=X/postgres,service_role=X/postgres}|postgres|true|search_path=public' then
        fel[1] := coalesce(fel[1] || '; ', '') || 'slutfor eller kandidatgrinden har fel ägare eller ACL';
      end if;
    end loop;
    if has_function_privilege('anon', 'public.zeus_granskarprov_bestall(text,text)', 'execute')
       or not has_function_privilege('service_role', 'public.zeus_granskarprov_bestall(text,text)', 'execute')
       or has_function_privilege('anon', 'public.zeus_granskarprov_version(text,text)', 'execute')
       or has_function_privilege('authenticated', 'public.zeus_granskarprov_version(text,text)', 'execute')
       or has_function_privilege('service_role', 'public.zeus_granskarprov_version(text,text)', 'execute')
       or has_function_privilege('anon', 'public.zeus_selftest_granskarprov_368()', 'execute')
       or has_function_privilege('authenticated', 'public.zeus_selftest_granskarprov_368()', 'execute')
       or has_function_privilege('service_role', 'public.zeus_selftest_granskarprov_368()', 'execute') then
      fel[1] := coalesce(fel[1] || '; ', '') || 'en API-roll har fel rättighet';
    end if;
    begin
      perform set_config('request.jwt.claims', '{"role":"authenticated","email":"annan@example.com","sub":"00000000-0000-0000-0000-000000000001"}', true);
      perform zeus_granskarprov_bestall('openai', 'gpt-6.1-sol');
      fel[1] := coalesce(fel[1] || '; ', '') || 'en inloggad som inte är ägaren fick beställa';
    exception when others then
      if sqlerrm not like 'zeus_spärr%' then fel[1] := coalesce(fel[1] || '; ', '') || sqlerrm; end if;
    end;
    begin
      perform set_config('request.jwt.claims', agare, true);
      perform zeus_granskarprov_bestall('openai', 'gpt-6.1-sol');
      fel[1] := coalesce(fel[1] || '; ', '') || 'ägaren utan session (session_user authenticator) fick beställa';
    exception when others then
      if sqlerrm not like 'zeus_spärr%' then fel[1] := coalesce(fel[1] || '; ', '') || sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', '', true);
  exception when others then fel[1] := coalesce(fel[1], sqlerrm);
  end;

  -- 2-7: en fixtur i arbetsytan zeus; allt rullas tillbaka.
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = 'true' where nyckel = 'vaxel.connection_recovery.v1';
    update zeus_installningar set varde = '100000' where nyckel = 'budget.manadstak_totalt_sek';
    -- Molnets kontrollarbetare med förmågan, som 273:s schema kräver (rullas tillbaka).
    insert into agent_workers (name, enabled, capabilities) values ('zeus-cloud', true, array['modellanslutning_aterprov'])
    on conflict (name) do update set enabled = true,
      capabilities = case when 'modellanslutning_aterprov' = any (agent_workers.capabilities) then agent_workers.capabilities
                          else array_append(agent_workers.capabilities, 'modellanslutning_aterprov') end;
    select version, sha256 into gv from zeus_styrkontrakt_aktiv();
    select * into cr from zeus_modellanslutningar where false;
    ws := (select id from zeus_workspaces where slug = 'zeus');
    -- Granskaren: den första granskarmodellen i routningen som inte är anthropic och som katalogen tillåter.
    select q.provider, q.model into gl, gm from zeus_routing q
      join zeus_providers pr on pr.id = q.provider and pr.aktiv
      join zeus_model_prices_idag mp on mp.provider = q.provider and mp.model = q.model and mp.aktiv
        and mp.sek_per_mtok_in is not null and mp.sek_per_mtok_out is not null
      join zeus_workspaces w on w.id = ws and w.status = 'aktiv' and w.vaxel_pa and q.provider = any (w.tillatna_leverantorer)
     where q.klass = 'granska' and q.provider = any (zeus_vaxel_implementerade())
       and zeus_modellanslutning_familj(q.provider) <> 'anthropic'
     order by q.ordning, q.provider, q.model limit 1;
    if ws is null or gl is null or gv.version is null then
      raise exception 'katalogen har ingen granskarmodell utanför anthropic (%/%) eller arbetsytan zeus saknas', gl, gm;
    end if;
    -- Inga gamla kvitton eller anslutningar för modellen i fixturen: provets kvitto ska vara det enda.
    perform set_config('zeus.secret_fn', '1', true);
    if not exists (select 1 from zeus_secrets where workspace_id = ws and kind = gl and aktiv) then
      insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
      values (gen_random_uuid(), ws, gl, 'selftest 368', gen_random_uuid(), 'xxxx', 'fungerar');
    end if;
    perform set_config('zeus.secret_fn', '', true);
    delete from zeus_modell_godkannande where klass = 'granska' and provider = gl and model = gm;

    -- 2
    begin
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_granskarprov_bestall(gl, 'finns-inte-368');
      if (r ->> 'accepted')::boolean or r ->> 'reason' <> 'saknar_routing' then
        fel[2] := 'en modell utan routing nekades inte: ' || r::text;
      end if;
      r := zeus_granskarprov_bestall('anthropic', (select model from zeus_routing where klass <> 'granska' and provider = 'anthropic'
        and model not in (select model from zeus_routing where klass = 'granska' and provider = 'anthropic') limit 1));
      if (r ->> 'accepted')::boolean then fel[2] := coalesce(fel[2] || '; ', '') || 'en modell i en annan klass godtogs'; end if;
      r := zeus_granskarprov_bestall(gl, gm);
      c := (r ->> 'id')::uuid;
      select * into cr from zeus_modellanslutningar where id = c;
      if not coalesce((r ->> 'accepted')::boolean, false) or cr.id is null or cr.klass <> 'granska' or cr.status <> 'ready_to_probe'
         or not cr.manual_probe or cr.next_probe_at > now() or cr.workspace_id <> ws then
        fel[2] := coalesce(fel[2] || '; ', '') || 'beställningen köade ingen anslutning: ' || r::text;
      end if;
      n := (select count(*) from zeus_modellanslutningar where workspace_id = ws and provider = gl and model = gm);
      r := zeus_granskarprov_bestall(gl, gm);
      if r ->> 'reason' <> 'redan_bestalld' or (select version from zeus_modellanslutningar where id = c) <> cr.version
         or (select count(*) from zeus_modellanslutningar where workspace_id = ws and provider = gl and model = gm) <> n then
        fel[2] := coalesce(fel[2] || '; ', '') || 'en andra beställning ändrade något: ' || r::text;
      end if;
      perform set_config('request.jwt.claims', '', true);
      if not exists (select 1 from zeus_modellanslutningar x where x.id = c and x.status = 'ready_to_probe' and x.next_probe_at <= now()
                       and zeus_modellanslutning_nyckel_gallande(x.id) and zeus_modellanslutning_prov_tillaten(x.id)) then
        fel[2] := coalesce(fel[2] || '; ', '') || 'kontrollschemat (koa) ser inte anslutningen som redo';
      end if;
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_modellanslutning_claim(c);
      p := (r ->> 'probe_id')::uuid;
      if p is null or r ->> 'klass' <> 'granska' then
        fel[2] := coalesce(fel[2] || '; ', '') || 'claim gav inget granskarprov: ' || coalesce(r::text, 'null');
      else
        n := (select version from zeus_modellanslutningar where id = c);
        r := zeus_granskarprov_bestall(gl, gm);
        if r ->> 'reason' <> 'prov_pagar' or (select version from zeus_modellanslutningar where id = c) <> n
           or (select count(*) from zeus_modellanslutning_prov where connection_id = c) <> 1 then
          fel[2] := coalesce(fel[2] || '; ', '') || 'en beställning under ett pågående prov ändrade något: ' || r::text;
        end if;
      end if;
      perform set_config('request.jwt.claims', '', true);
    exception when others then fel[2] := coalesce(fel[2], sqlerrm);
    end;
    perform set_config('request.jwt.claims', '', true);
    if p is null then raise exception 'del 2 gav inget prov'; end if;

    -- 3: Växelns kvitto med granskarprovets prompt_version, sedan slutfor med godkänt.
    begin
      perform set_config('request.jwt.claims', tjanst, true);
      insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, idempotency_key, exekverare,
                                  prompt_version, styrkontrakt_version, styrkontrakt_sha256)
      values (ws, 'granska', gl, gm, 'reserverad', 0.01, 'connection-probe:' || p, 'connection-recovery', 'granskarprov-v1',
              gv.version, gv.sha256) returning id into l;
      perform zeus_modellanslutning_prov_starta(p, l);
      update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.005, tokens_in = 600, tokens_out = 120 where id = l;
      r := zeus_modellanslutning_slutfor(p, l, true);
      perform set_config('request.jwt.claims', '', true);
      select * into g from zeus_modell_godkannande where klass = 'granska' and provider = gl and model = gm;
      if (r ->> 'available')::boolean is not true or (select status from zeus_modellanslutningar where id = c) <> 'available' then
        fel[3] := 'anslutningen blev inte tillgänglig: ' || r::text;
      elsif g.provider is null or not g.godkand or g.klarade <> 1 or g.totalt <> 1
            or g.promptversion is distinct from zeus_granskarprov_version(gl, gm)
            or g.promptversion not like 'granskarprov-v1 pris %/%' or g.kontrollerad_at < now() then
        fel[3] := 'godkännandet blev fel: ' || coalesce(to_jsonb(g)::text, 'saknas');
      elsif (select status from zeus_modellanslutning_prov where id = p) <> 'success' then
        fel[3] := 'provet står inte som lyckat';
      end if;
    exception when others then fel[3] := coalesce(fel[3], sqlerrm);
    end;
    perform set_config('request.jwt.claims', '', true);

    -- 4: en order i granskas, byggd av anthropic.
    begin
      perform set_config('request.jwt.claims', agare, true);
      insert into board_projects (name, thesis, status, phase, next_action, slug)
      values ('Självtest 368', 'Fixtur för självtest 368. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 368.', 'selftest-granskarprov-368')
      returning id into pid;
      perform set_config('request.jwt.claims', '', true);
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering)
      values (pid, 1, '[{"nr":1,"titel":"Del 1","mal":"Fixtur för 368","klart_nar":["x"],"sokvagar":["a.py"],"budget_sek":10}]'::jsonb,
              10, repeat('a', 64), 'forslag', 'Fixtur för självtest 368.') returning id into plan;
      insert into agent_tasks (goal, workspace_id, status) values ('[TEXTLÄGE] Självtest 368: granskning', ws, 'running')
      returning id into tk;
      insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status, task_id,
                                  bygg_leverantor, bygg_modell, head_sha, pr_nummer)
      values (plan, pid, 1, 'Del 1', 'Fixtur för självtest 368.', array['x'], array['a.py'], 10, 'granskas', tk,
              'anthropic', 'claude-sonnet-5-5', repeat('a1', 20), 1) returning id into o1;
      perform set_config('zeus.byggorder_fn', '', true);
      perform set_config('request.jwt.claims', tjanst, true);
      if not coalesce((zeus_modellanslutning_kandidat(ws, gl, gm, 'granska', tk) ->> 'allowed')::boolean, false) then
        fel[4] := 'grinden släppte inte granskaren i en annan familj';
      end if;
      perform set_config('request.jwt.claims', '', true);
      -- Ett ändrat pris i dag (prisschemat) gör provets version inaktuell.
      insert into zeus_model_price_schedule (provider, model, giltig_fran, sek_per_mtok_in, sek_per_mtok_out, kalla)
      select provider, model, (now() at time zone 'Europe/Stockholm')::date, sek_per_mtok_in + 1, sek_per_mtok_out, 'självtest 368'
        from zeus_model_prices_idag where provider = gl and model = gm
      on conflict do nothing;
      perform set_config('request.jwt.claims', tjanst, true);
      if zeus_granskarprov_version(gl, gm) = g.promptversion then
        fel[4] := coalesce(fel[4] || '; ', '') || 'versionen följde inte priset';
      elsif coalesce((zeus_modellanslutning_kandidat(ws, gl, gm, 'granska', tk) ->> 'allowed')::boolean, false) then
        fel[4] := coalesce(fel[4] || '; ', '') || 'grinden släppte granskaren efter ett ändrat pris';
      end if;
      perform set_config('request.jwt.claims', '', true);
      delete from zeus_model_price_schedule where provider = gl and model = gm and kalla = 'självtest 368';
      update zeus_modell_godkannande set promptversion = 'granskarprov-v0 pris 1/1' where klass = 'granska' and provider = gl and model = gm;
      perform set_config('request.jwt.claims', tjanst, true);
      if coalesce((zeus_modellanslutning_kandidat(ws, gl, gm, 'granska', tk) ->> 'allowed')::boolean, false) then
        fel[4] := coalesce(fel[4] || '; ', '') || 'grinden släppte granskaren med en annan provversion';
      end if;
      perform set_config('request.jwt.claims', '', true);
      update zeus_modell_godkannande set promptversion = null where klass = 'granska' and provider = gl and model = gm;
      perform set_config('request.jwt.claims', tjanst, true);
      if not coalesce((zeus_modellanslutning_kandidat(ws, gl, gm, 'granska', tk) ->> 'allowed')::boolean, false) then
        fel[4] := coalesce(fel[4] || '; ', '') || 'ett godkännande utan provversion gäller inte längre';
      end if;
      perform set_config('request.jwt.claims', '', true);
      update zeus_modell_godkannande set promptversion = g.promptversion where klass = 'granska' and provider = gl and model = gm;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set bygg_leverantor = gl, bygg_modell = gm where id = o1;
      perform set_config('zeus.byggorder_fn', '', true);
      perform set_config('request.jwt.claims', tjanst, true);
      if coalesce((zeus_modellanslutning_kandidat(ws, gl, gm, 'granska', tk) ->> 'allowed')::boolean, false) then
        fel[4] := coalesce(fel[4] || '; ', '') || 'grinden släppte en granskare i byggarens familj';
      end if;
      perform set_config('request.jwt.claims', '', true);
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set bygg_leverantor = 'anthropic', bygg_modell = 'claude-sonnet-5-5' where id = o1;
      perform set_config('zeus.byggorder_fn', '', true);
    exception when others then fel[4] := coalesce(fel[4], sqlerrm);
    end;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '', true);

    -- 5: nytt prov, underkänt.
    begin
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_granskarprov_bestall(gl, gm);
      if r ->> 'reason' <> 'bestalld' then raise exception 'den andra beställningen gick inte: %', r; end if;
      r := zeus_modellanslutning_claim(c);
      p := (r ->> 'probe_id')::uuid;
      insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, idempotency_key, exekverare,
                                  prompt_version, styrkontrakt_version, styrkontrakt_sha256)
      values (ws, 'granska', gl, gm, 'reserverad', 0.01, 'connection-probe:' || p, 'connection-recovery', 'granskarprov-v1',
              gv.version, gv.sha256) returning id into l;
      perform zeus_modellanslutning_prov_starta(p, l);
      update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.005, tokens_in = 600, tokens_out = 120 where id = l;
      r := zeus_modellanslutning_slutfor(p, l, false);
      select * into g from zeus_modell_godkannande where klass = 'granska' and provider = gl and model = gm;
      if (select status from zeus_modellanslutningar where id = c) <> 'available' then
        fel[5] := 'ett underkänt granskarprov stängde anslutningen';
      elsif g.godkand or g.klarade <> 1 or g.totalt <> 2 or g.promptversion is distinct from zeus_granskarprov_version(gl, gm) then
        fel[5] := 'godkännandet blev fel: ' || coalesce(to_jsonb(g)::text, 'saknas');
      elsif coalesce((zeus_modellanslutning_kandidat(ws, gl, gm, 'granska', tk) ->> 'allowed')::boolean, false) then
        fel[5] := 'grinden släppte en underkänd granskare';
      elsif (select capability_ok from zeus_modellanslutning_prov where id = p) is not false then
        fel[5] := 'provets förmåga sparades inte som underkänd';
      end if;
      -- Med en äldre provversion i raden börjar räkningen om: ett klarat prov ger 1 av 1.
      update zeus_modell_godkannande set promptversion = 'granskarprov-v0 pris 1/1' where klass = 'granska' and provider = gl and model = gm;
      r := zeus_granskarprov_bestall(gl, gm);
      r := zeus_modellanslutning_claim(c);
      p := (r ->> 'probe_id')::uuid;
      insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, idempotency_key, exekverare,
                                  prompt_version, styrkontrakt_version, styrkontrakt_sha256)
      values (ws, 'granska', gl, gm, 'reserverad', 0.01, 'connection-probe:' || p, 'connection-recovery', 'granskarprov-v1',
              gv.version, gv.sha256) returning id into l;
      perform zeus_modellanslutning_prov_starta(p, l);
      update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.005, tokens_in = 600, tokens_out = 120 where id = l;
      r := zeus_modellanslutning_slutfor(p, l, true);
      select * into g from zeus_modell_godkannande where klass = 'granska' and provider = gl and model = gm;
      if fel[5] is null and (not g.godkand or g.klarade <> 1 or g.totalt <> 1 or g.promptversion is distinct from zeus_granskarprov_version(gl, gm)) then
        fel[5] := 'räkningen började inte om med en ny provversion: ' || coalesce(to_jsonb(g)::text, 'saknas');
      end if;
      perform set_config('request.jwt.claims', '', true);
    exception when others then fel[5] := coalesce(fel[5], sqlerrm);
    end;
    perform set_config('request.jwt.claims', '', true);

    -- 6: en annan klass och ett nonce-eko för granska skriver inget godkännande och följer 273.
    -- 373: m2 väljs bara bland modeller som inte redan har en anslutning med prov i arbetsytan (en sådan rad tas inte
    -- bort nedan, och inserten skulle krocka med den unika nyckeln; så stoppade 368 i drift).
    begin
      n := (select count(*) from zeus_modell_godkannande);
      select q.model into m2 from zeus_routing q join zeus_model_prices_idag mp on mp.provider = q.provider and mp.model = q.model and mp.aktiv
       where q.klass = 'klassa' and q.provider = gl
         and not exists (select 1 from zeus_modellanslutningar x join zeus_modellanslutning_prov y on y.connection_id = x.id
                          where x.workspace_id = ws and x.provider = gl and x.model = q.model)
       order by q.ordning limit 1;
      if m2 is null then
        select q.model into m2 from zeus_routing q join zeus_model_prices_idag mp on mp.provider = q.provider and mp.model = q.model and mp.aktiv
         where q.klass <> 'granska' and q.klass <> 'topp' and q.provider = gl and q.model <> gm
           and not exists (select 1 from zeus_modellanslutningar x join zeus_modellanslutning_prov y on y.connection_id = x.id
                            where x.workspace_id = ws and x.provider = gl and x.model = q.model)
         order by q.ordning limit 1;
      end if;
      if m2 is null then raise exception 'katalogen har ingen annan modell hos %', gl; end if;
      delete from zeus_modellanslutningar x where x.workspace_id = ws and x.provider = gl and x.model = m2
        and not exists (select 1 from zeus_modellanslutning_prov y where y.connection_id = x.id);
      insert into zeus_modellanslutningar (workspace_id, provider, model, klass, reason, secret_id, secret_group, secret_set_at, next_probe_at)
      select ws, gl, m2, (select q.klass from zeus_routing q where q.provider = gl and q.model = m2 and q.klass not in ('granska', 'topp')
                          order by q.ordning limit 1), 'temporary', s.id, s.grupp_id, s.nyckel_satt_den, now() - interval '1 second'
        from zeus_secrets s where s.workspace_id = ws and s.kind = gl and s.aktiv order by s.nyckel_satt_den desc, s.id limit 1
      returning id into c2;
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_modellanslutning_claim(c2);
      p := (r ->> 'probe_id')::uuid;
      insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, idempotency_key, exekverare,
                                  prompt_version, styrkontrakt_version, styrkontrakt_sha256)
      values (ws, r ->> 'klass', gl, m2, 'reserverad', 0.01, 'connection-probe:' || p, 'connection-recovery', 'granskarprov-v1',
              gv.version, gv.sha256) returning id into l;
      perform zeus_modellanslutning_prov_starta(p, l);
      update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.001, tokens_in = 2, tokens_out = 2 where id = l;
      r := zeus_modellanslutning_slutfor(p, l, false);
      if (select status from zeus_modellanslutningar where id = c2) <> 'unavailable' or r ? 'granskarprov' then
        fel[6] := 'en annan klass utan förmåga blev tillgänglig eller räknades som granskarprov';
      end if;
      update zeus_modellanslutningar set next_probe_at = now() - interval '1 second' where id = c2;
      r := zeus_modellanslutning_claim(c2);
      p := (r ->> 'probe_id')::uuid;
      insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, idempotency_key, exekverare,
                                  prompt_version, styrkontrakt_version, styrkontrakt_sha256)
      values (ws, r ->> 'klass', gl, m2, 'reserverad', 0.01, 'connection-probe:' || p, 'connection-recovery', 'connection-probe-v1',
              gv.version, gv.sha256) returning id into l;
      perform zeus_modellanslutning_prov_starta(p, l);
      update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.001, tokens_in = 2, tokens_out = 2 where id = l;
      r := zeus_modellanslutning_slutfor(p, l, true);
      if (select status from zeus_modellanslutningar where id = c2) <> 'available' or r <> '{"available":true,"reconcile":false}'::jsonb then
        fel[6] := coalesce(fel[6] || '; ', '') || 'en annan klass med förmåga blev inte tillgänglig som i 273: ' || r::text;
      end if;
      -- Ett nonce-eko för granska (prompt_version connection-probe-v1, en Växel före 368).
      r := zeus_granskarprov_bestall(gl, gm);
      r := zeus_modellanslutning_claim(c);
      p := (r ->> 'probe_id')::uuid;
      insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, idempotency_key, exekverare,
                                  prompt_version, styrkontrakt_version, styrkontrakt_sha256)
      values (ws, 'granska', gl, gm, 'reserverad', 0.01, 'connection-probe:' || p, 'connection-recovery', 'connection-probe-v1',
              gv.version, gv.sha256) returning id into l;
      perform zeus_modellanslutning_prov_starta(p, l);
      update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.001, tokens_in = 2, tokens_out = 2 where id = l;
      g := (select x from zeus_modell_godkannande x where klass = 'granska' and provider = gl and model = gm);
      r := zeus_modellanslutning_slutfor(p, l, true);
      if (select x from zeus_modell_godkannande x where klass = 'granska' and provider = gl and model = gm) is distinct from g
         or (select count(*) from zeus_modell_godkannande) <> n then
        fel[6] := coalesce(fel[6] || '; ', '') || 'ett nonce-eko eller en annan klass ändrade godkännandena';
      elsif (select status from zeus_modellanslutningar where id = c) <> 'available' or r <> '{"available":true,"reconcile":false}'::jsonb then
        fel[6] := coalesce(fel[6] || '; ', '') || 'nonce-ekot för granska följde inte 273: ' || r::text;
      end if;
      perform set_config('request.jwt.claims', '', true);
    exception when others then fel[6] := coalesce(fel[6], sqlerrm);
    end;
    perform set_config('request.jwt.claims', '', true);

    -- 7: granskarprovet med ett fel från leverantören (HTTP 429, 0 kr).
    begin
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_granskarprov_bestall(gl, gm);
      r := zeus_modellanslutning_claim(c);
      p := (r ->> 'probe_id')::uuid;
      insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, idempotency_key, exekverare,
                                  prompt_version, styrkontrakt_version, styrkontrakt_sha256)
      values (ws, 'granska', gl, gm, 'reserverad', 0.01, 'connection-probe:' || p, 'connection-recovery', 'granskarprov-v1',
              gv.version, gv.sha256) returning id into l;
      perform zeus_modellanslutning_prov_starta(p, l);
      update zeus_vaxel_log set status = 'fel', kostnad_sek = 0, fel = 'selftest 368: HTTP 429' where id = l;
      g := (select x from zeus_modell_godkannande x where klass = 'granska' and provider = gl and model = gm);
      r := zeus_modellanslutning_slutfor(p, l, false);
      if (select x from zeus_modell_godkannande x where klass = 'granska' and provider = gl and model = gm) is distinct from g then
        fel[7] := 'ett transportfel ändrade godkännandet';
      elsif (select status from zeus_modellanslutningar where id = c) <> 'unavailable' or (r ->> 'available')::boolean then
        fel[7] := 'anslutningen blev inte otillgänglig efter transportfelet: ' || r::text;
      end if;
      perform set_config('request.jwt.claims', '', true);
    exception when others then fel[7] := coalesce(fel[7], sqlerrm);
    end;
    perform set_config('request.jwt.claims', '', true);
    -- 8: en befintlig rad i en annan klass.
    begin
      update zeus_modellanslutningar set klass = 'skriva' where id = c;
      fp := (select md5(string_agg(x::text, ',' order by x.id)) from zeus_modellanslutningar x where x.workspace_id = ws);
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_granskarprov_bestall(gl, gm);
      perform set_config('request.jwt.claims', '', true);
      if (r ->> 'accepted')::boolean or r ->> 'reason' is distinct from 'annan_klass' then
        fel[8] := 'en rad i en annan klass nekades inte: ' || r::text;
      elsif (select md5(string_agg(x::text, ',' order by x.id)) from zeus_modellanslutningar x where x.workspace_id = ws) <> fp then
        fel[8] := 'en nekad beställning ändrade en anslutning';
      end if;
      raise exception 'zeus_368_del';
    exception when others then
      if sqlerrm <> 'zeus_368_del' then fel[8] := coalesce(fel[8], sqlerrm); end if;
    end;
    perform set_config('request.jwt.claims', '', true);

    -- 9: förutsättningarna, en i taget.
    for j in 1 .. 5 loop
      begin
        if j = 1 then update zeus_installningar set varde = 'false' where nyckel = 'vaxel.connection_recovery.v1';
        elsif j = 2 then update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
        elsif j = 3 then update agent_workers set capabilities = array_remove(capabilities, 'modellanslutning_aterprov') where name = 'zeus-cloud';
        elsif j = 4 then update zeus_modellanslutningar set status = 'unavailable', reason = 'credits' where id = c;
        else update zeus_modellanslutningar set status = 'paused' where id = c2;
        end if;
        fp := (select md5(string_agg(x::text, ',' order by x.id)) from zeus_modellanslutningar x where x.workspace_id = ws);
        perform set_config('request.jwt.claims', tjanst, true);
        r := zeus_granskarprov_bestall(gl, gm);
        perform set_config('request.jwt.claims', '', true);
        if (r ->> 'accepted')::boolean or r ->> 'reason' is distinct from
             (array['aterprov_av', 'nodstopp', 'molnet_saknar_formaga', 'credits', 'nyckelgruppen_blockerad'])[j] then
          fel[9] := coalesce(fel[9] || '; ', '') || 'fall ' || j || ' nekades inte rätt: ' || r::text;
        elsif (select md5(string_agg(x::text, ',' order by x.id)) from zeus_modellanslutningar x where x.workspace_id = ws) <> fp then
          fel[9] := coalesce(fel[9] || '; ', '') || 'fall ' || j || ' ändrade en anslutning';
        end if;
        raise exception 'zeus_368_del';
      exception when others then
        if sqlerrm <> 'zeus_368_del' then fel[9] := coalesce(fel[9] || '; ', '') || sqlerrm; end if;
      end;
      perform set_config('request.jwt.claims', '', true);
    end loop;
    raise exception '%', rulla;
  exception when others then
    if sqlerrm <> rulla then
      for j in 2 .. 9 loop fel[j] := coalesce(fel[j], 'fixturen: ' || sqlerrm); end loop;
    end if;
  end;
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.byggorder_fn', '', true);
  perform set_config('zeus.secret_fn', '', true);
  for j in 1 .. 9 loop
    test := namn[j]; ok := fel[j] is null; detalj := coalesce(fel[j], 'ok'); return next;
  end loop;
end $$;
revoke all on function public.zeus_selftest_granskarprov_368() from public, anon, authenticated, service_role;

-- ================================================================ kontroll efteråt: källor, rättigheter och självtestet
do $efter373$
declare
  r record;
  st record;
begin
  for r in select * from (values
      ('public.zeus_modellanslutning_slutfor(uuid,uuid,boolean)', 'a6e715dcecf86d8e011b9e34770890cb', '{postgres=X/postgres,service_role=X/postgres}'),
      ('public.zeus_modellanslutning_kandidat(uuid,text,text,text,uuid)', '31099423ff07119f5320d3477c9a141e', '{postgres=X/postgres,service_role=X/postgres}'),
      ('public.zeus_granskarprov_version(text,text)', '8decb6b6a6769d2df99c0c1d18d413e6', '{postgres=X/postgres}'),
      ('public.zeus_granskarprov_bestall(text,text)', '3e39cba41057168564acac36803e5138', '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'),
      ('public.zeus_selftest_granskarprov_368()', '00da5663bed1c8fdb6caaf423ca8196a', '{postgres=X/postgres}')) x(fn, efter, acl) loop
    if not exists (select 1 from pg_proc p where p.oid = to_regprocedure(r.fn)
                     and md5(pg_get_functiondef(p.oid)) = r.efter and p.prosecdef
                     and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = r.acl
                     and p.proconfig = array['search_path=public']) then
      raise exception 'zeus_spärr: 373: % har inte 373:s källa, ägare, ACL och search_path (md5 %)', r.fn,
        coalesce(md5(pg_get_functiondef(to_regprocedure(r.fn))), 'saknas');
    end if;
  end loop;
  select count(*) filter (where s.ok is true) as gron, count(*) as alla,
         string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true) as roda
    into st from public.zeus_selftest_granskarprov_368() s;
  if st.alla <> 9 or st.gron <> 9 then
    raise exception 'zeus_spärr: 373: självtestet är inte 9/9 (%/%): %', st.gron, st.alla, coalesce(st.roda, '');
  end if;
end $efter373$;
