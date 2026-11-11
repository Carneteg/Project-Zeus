-- 287: startväg för kvittona (ägarbeslut Tobias 2026-11-11, åtgärdsplanen K3).
-- Kräver 273 och 279. Rör inga spärrar, tak, behörigheter eller larm: den lägger kontrollprov i 273:s befintliga kö.
--
-- Varför: sedan 279 väljs en byggare bara om vägen har ett färskt kvitto, det vill säga ett klart anrop som är
-- högst 24 timmar gammalt för samma arbetsyta, leverantör, modell och klass. Ett kvitto uppstår bara ur ett anrop,
-- och ett anrop görs bara till en väg som har ett kvitto. Efter ett dygn utan byggtrafik är därför ingen byggare
-- valbar, och ingenting i systemet ändrar på det (docs/granskning/ZEUS_GRANSKNING.md, B02). Så har det stått sedan
-- 7 november.
--
-- Vad: zeus_kvitto_startvag_287() lägger eller väcker ett kontrollprov (273) för varje byggväg i arbetsytan projekt
-- vars enda hinder är att kvittot saknas. Det återprov som 273 redan kör varje minut gör provet genom Växeln, och det
-- klara provanropet är kvittot. Funktionen körs av cron var femtonde minut, så att en väg som har stått utan
-- trafik i ett dygn får ett nytt prov i stället för att låsas igen.
--
-- Ett kontrollprov spärrar parets vanliga anrop i arbetsytan tills provet är klart (273). Därför läggs ett prov bara
-- när det inte finns något att spärra och provet kan göras:
--   - vägen är inte valbar i någon byggklass, så byggarvalet kan inte välja den;
--   - paret har inget anrop alls i arbetsytan de senaste 24 timmarna;
--   - paret har minst ett klart anrop i arbetsytan de senaste 30 dygnen, så vägen har fungerat;
--   - paret har inget osäkert eller reserverat anrop i arbetsytan. Ett sådant gör att 273 ställer kortet i avstämning
--     i stället för att prova det, och ett kort i avstämning spärrar leverantörens alla modeller i arbetsytan (279).
--     Osäkra anrop stäms bara av av ägaren (164).
-- Högst tre prov läggs per körning.
--
-- Vad som inte ändras: 273:s kort, prov, grindar och återprov, 279:s rankning och kravet på färskt kvitto, och
-- Växeln. Ett prov som faller hanteras av 273 som förut: tre automatiska försök, därefter står kortet som
-- otillgängligt tills ägaren ger en ny signal i Kommandobryggan.
--
-- Återställning: supabase/rollback/287_startvag_for_kvitton.sql tar bort cronjobbet och funktionerna. Kort som redan
-- är lagda ligger kvar och sköts av 273.

do $ordning287$ begin
  if to_regclass('zeus_modellanslutningar') is null
     or to_regprocedure('zeus_modellanslutning_prov_tillaten(uuid)') is null
     or to_regprocedure('zeus_modellanslutning_nyckel_gallande(uuid)') is null then
    raise exception '287 kräver 273';
  end if;
  if to_regprocedure('zeus_modell_ranking(text,text,boolean)') is null then
    raise exception '287 kräver 279';
  end if;
end $ordning287$;

-- De byggvägar i arbetsytan som startvägen får lägga ett prov för, med den byggklass där vägen står högst.
-- p_nu är klockan som tidsfönstren räknas från (som p_now i 273:s zeus_modellanslutning_nasta). I drift är den nu.
-- Självtestet ställer fram den, eftersom en loggrad inte kan skapas bakåt i tiden (033).
create or replace function zeus_kvitto_startvag_kandidater_287(p_workspace text, p_nu timestamptz default now())
returns table (provider text, model text, klass text, ordning int)
language sql stable security definer set search_path = public as $$
  with rader as (
    select k.klass, x.provider, x.model, x.ordning, x.eligible, x.reason
      from unnest(array['koda-liten', 'koda-stor']) as k(klass)
      cross join lateral zeus_modell_ranking(p_workspace, k.klass, true) x
  ), par as (
    select r.provider, r.model,
           bool_or(r.eligible) as valbar,
           (array_agg(r.klass order by r.ordning, r.klass) filter (where r.reason = 'fresh_role_receipt_missing'))[1] as klass,
           min(r.ordning) filter (where r.reason = 'fresh_role_receipt_missing') as ordning
      from rader r group by r.provider, r.model
  )
  select p.provider, p.model, p.klass, p.ordning
    from par p join zeus_workspaces w on w.slug = p_workspace
   where not p.valbar and p.klass is not null
     and exists (select 1 from zeus_vaxel_log l
                  where l.workspace_id = w.id and l.provider = p.provider and l.model = p.model
                    and l.status = 'klar' and l.tokens_out > 0 and l.created_at > p_nu - interval '30 days')
     and not exists (select 1 from zeus_vaxel_log l
                      where l.workspace_id = w.id and l.provider = p.provider and l.model = p.model
                        and l.created_at > p_nu - interval '24 hours')
     and not exists (select 1 from zeus_vaxel_log l
                      where l.workspace_id = w.id and l.provider = p.provider and l.model = p.model
                        and l.status in ('reserverad', 'osaker'))
   order by p.ordning, p.provider, p.model
$$;
revoke all on function zeus_kvitto_startvag_kandidater_287(text, timestamptz) from public, anon, authenticated, service_role;

create or replace function zeus_kvitto_startvag_287(p_workspace text default 'projekt', p_nu timestamptz default now())
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  w zeus_workspaces;
  r record;
  s record;
  c zeus_modellanslutningar;
  v_lagda int := 0;
  v_vackta int := 0;
  v_antagande constant text := 'Startprov (287): vägen saknar ett färskt kvitto för bygguppgifter och har ingen trafik. Zeus provar den en gång, så att den kan väljas igen.';
begin
  if not coalesce((zeus_installning('vaxel.connection_recovery.v1') #>> '{}')::boolean, false)
     or coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return jsonb_build_object('av', true, 'lagda', 0, 'vackta', 0);
  end if;
  -- En körning i taget: två samtidiga körningar får inte lägga fler än tre prov tillsammans.
  if not pg_try_advisory_xact_lock(287, 287) then
    return jsonb_build_object('upptagen', true, 'lagda', 0, 'vackta', 0);
  end if;
  select * into w from zeus_workspaces where slug = p_workspace and status = 'aktiv' and vaxel_pa;
  if w.id is null then
    return jsonb_build_object('arbetsyta', false, 'lagda', 0, 'vackta', 0);
  end if;
  for r in select * from zeus_kvitto_startvag_kandidater_287(p_workspace, p_nu) k order by k.ordning, k.provider, k.model limit 3 loop
    select k.id, k.grupp_id, k.nyckel_satt_den into s
      from zeus_secrets k
     where k.workspace_id = w.id and k.kind = r.provider and k.aktiv
     order by k.nyckel_satt_den desc, k.id limit 1;
    if s.id is null then
      continue;
    end if;
    select * into c from zeus_modellanslutningar
     where workspace_id = w.id and provider = r.provider and model = r.model and access_path = 'vaxel'
       for update;
    -- Kortets egna tider (next_probe_at, detected_at) följer den riktiga klockan, inte p_nu: 273 avgör med now() om
    -- ett kort är förfallet och vilka anrop som räknas som bevis. p_nu styr bara urvalet av kandidater.
    if c.id is null then
      -- access_path skrivs ut, så att raden hamnar på den väg som frågan ovan och konfliktmålet nedan gäller, också
      -- om kolumnens standardvärde ändras.
      insert into zeus_modellanslutningar (workspace_id, provider, model, access_path, klass, capability, status, reason,
                                           assumption, secret_id, secret_group, secret_set_at, next_probe_at, blocked_step)
      values (w.id, r.provider, r.model, 'vaxel', r.klass, 'tools', 'ready_to_probe', 'temporary', v_antagande,
              s.id, s.grupp_id, s.nyckel_satt_den, now(), 'Startprov väntar på molnets kontroll')
      on conflict (workspace_id, provider, model, access_path) do nothing;
      if found then
        v_lagda := v_lagda + 1;
      end if;
    elsif c.status = 'available' and zeus_modellanslutning_nyckel_gallande(c.id) then
      -- Kortet finns sedan ett tidigare prov eller fel och är tillgängligt, men kvittot har gått ut: prova igen.
      update zeus_modellanslutningar
         set status = 'ready_to_probe', klass = r.klass, capability = 'tools', reason = 'temporary',
             temporary_attempts = 0, manual_probe = false, next_probe_at = now(), detected_at = now(),
             provider_reason = null, provider_reset_at = null, owner_reason = null, owner_reset_at = null,
             signal_at = null, assumption = v_antagande, blocked_step = 'Startprov väntar på molnets kontroll',
             affected_tasks = '{}', version = version + 1, updated_at = now()
       where id = c.id;
      v_vackta := v_vackta + 1;
    end if;
  end loop;
  return jsonb_build_object('lagda', v_lagda, 'vackta', v_vackta);
end $$;
revoke all on function zeus_kvitto_startvag_287(text, timestamptz) from public, anon, authenticated, service_role;

-- Var femtonde minut. pg_cron byter ut ett jobb med samma namn, så en omkörning ger inte två.
select cron.schedule('zeus-kvitto-startvag-287', '*/15 * * * *', 'select public.zeus_kvitto_startvag_287()');

-- ================================================================ självtest
-- Körs i en isolerad testarbetsyta med påhittade nycklar och rullas tillbaka. Vägarna hämtas ur routningen som den
-- är, så att testet inte beror på vilka modeller som finns. Det kräver minst fem byggvägar. Klockan ställs fram två
-- dygn i anropen, så att testets egna loggrader räknas som två dygn gamla.
create or replace function zeus_selftest_kvitto_startvag_287()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  namn text[] := array[
    '1. kandidaterna är byggvägar som bara saknar kvitto och har fungerat, med vägens bästa byggklass',
    '2. högst tre prov läggs per körning, i rankningens ordning, och lagda kort rörs inte av nästa körning',
    '3. ett klart kontrollprov ger kvittot: vägen blir valbar och får inget nytt prov',
    '4. ett osäkert anrop, anrop det senaste dygnet eller inget tidigare lyckat anrop ger inget prov',
    '5. ett tillgängligt kort vars kvitto har gått ut väcks',
    '6. brytaren för återprov och nödstoppet stänger av startvägen',
    '7. rättigheter: bara databasen kör startvägen'];
  utfall boolean[] := array[false, false, false, false, false, false, false];
  fel text[] := array['ej körd', 'ej körd', 'ej körd', 'ej körd', 'ej körd', 'ej körd', 'ej körd'];
  steg int := 1;
  gv record;
  slug text;
  v_nu timestamptz := now() + interval '2 days';
  w uuid;
  w2 uuid;
  q record;
  l uuid;
  p uuid;
  v jsonb;
  n int;
  n_kand int;
  n_nu int;
  n_kort_nu int;
  v_nu_svar jsonb;
  k_prov text[];
  k_modell text[];
  k_klass text[];
  c zeus_modellanslutningar;
  v_version bigint[];
  i int;
begin
  begin
    select version, sha256 into gv from zeus_styrkontrakt_aktiv();
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('zeus.modellbudget_prov', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = 'true' where nyckel = 'vaxel.connection_recovery.v1';
    slug := 'selftest-287-' || left(gen_random_uuid()::text, 20);
    insert into zeus_workspaces (slug, name, mandate, monthly_budget_sek, status, is_test, vaxel_pa, tillatna_leverantorer)
    values (slug, '287 isolerad testyta', 'autonom', 100, 'aktiv', true, true,
            array(select distinct r.provider from zeus_routing r where r.klass in ('koda-liten', 'koda-stor')))
    returning id into w;
    insert into zeus_workspaces (slug, name, mandate, monthly_budget_sek, status, is_test, vaxel_pa, tillatna_leverantorer)
    values (slug || '-b', '287 testyta utan anrop', 'autonom', 100, 'aktiv', true, true,
            array(select distinct r.provider from zeus_routing r where r.klass in ('koda-liten', 'koda-stor')))
    returning id into w2;
    perform set_config('zeus.secret_fn', '1', true);
    insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
    select gen_random_uuid(), x.ws, r.provider, 'selftest 287', gen_random_uuid(), 'xxxx', 'fungerar'
      from (select distinct provider from zeus_routing where klass in ('koda-liten', 'koda-stor')) r
      cross join (values (w), (w2)) as x(ws);
    perform set_config('zeus.secret_fn', '', true);
    -- Varje byggväg som bara saknar kvitto får ett klart anrop i den första arbetsytan. Anropet läggs i klassen
    -- klassa, så att det visar att vägen har fungerat utan att vara ett kvitto för en byggklass.
    for q in
      select distinct r.provider, r.model
        from (select x.* from zeus_modell_ranking(slug, 'koda-liten', true) x
              union all
              select x.* from zeus_modell_ranking(slug, 'koda-stor', true) x) r
       where r.reason = 'fresh_role_receipt_missing'
    loop
      insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, idempotency_key, exekverare,
                                  styrkontrakt_version, styrkontrakt_sha256)
      values (w, 'klassa', q.provider, q.model, 'reserverad', 0.0001, gen_random_uuid()::text, 'selftest287',
              gv.version, gv.sha256) returning id into l;
      update zeus_vaxel_log set status = 'klar', kostnad_sek = 0, tokens_in = 2, tokens_out = 2 where id = l;
    end loop;

    -- 1. Kandidaterna.
    select array_agg(k.provider order by k.ordning, k.provider, k.model), array_agg(k.model order by k.ordning, k.provider, k.model),
           array_agg(k.klass order by k.ordning, k.provider, k.model), count(*)
      into k_prov, k_modell, k_klass, n_kand
      from zeus_kvitto_startvag_kandidater_287(slug, v_nu) k;
    if coalesce(n_kand, 0) < 5 then
      raise exception 'provet kräver minst fem byggvägar som bara saknar kvitto, fann %', coalesce(n_kand, 0);
    end if;
    if exists (
      select 1 from zeus_kvitto_startvag_kandidater_287(slug, v_nu) k
       where k.klass is distinct from (
         select r.klass
           from (select 'koda-liten' as klass, x.* from zeus_modell_ranking(slug, 'koda-liten', true) x
                 union all
                 select 'koda-stor', x.* from zeus_modell_ranking(slug, 'koda-stor', true) x) r
          where r.provider = k.provider and r.model = k.model and r.reason = 'fresh_role_receipt_missing'
          order by r.ordning, r.klass limit 1)) then
      raise exception 'en kandidat har inte sin bästa byggklass';
    end if;
    if (select count(*) from (select distinct k.provider, k.model from zeus_kvitto_startvag_kandidater_287(slug, v_nu) k) d) <> n_kand then
      raise exception 'ett par står två gånger bland kandidaterna';
    end if;
    utfall[1] := true; fel[1] := 'ok'; steg := 2;

    -- Med den riktiga klockan är testets loggrader anrop från det senaste dygnet: då finns inga kandidater och inget
    -- prov läggs (fall 4). Väg 4 får dessutom ett osäkert anrop och ska aldrig få något prov.
    n_nu := (select count(*) from zeus_kvitto_startvag_kandidater_287(slug));
    v := zeus_kvitto_startvag_287(slug);
    n_kort_nu := (select count(*) from zeus_modellanslutningar where workspace_id = w);
    v_nu_svar := v;
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, idempotency_key, exekverare,
                                styrkontrakt_version, styrkontrakt_sha256)
    values (w, k_klass[4], k_prov[4], k_modell[4], 'reserverad', 0.0001, gen_random_uuid()::text, 'selftest287',
            gv.version, gv.sha256) returning id into l;
    update zeus_vaxel_log set status = 'osaker' where id = l;

    -- 2. Första körningen lägger tre prov, för väg 1 till 3.
    v := zeus_kvitto_startvag_287(slug, v_nu);
    if (v ->> 'lagda')::int <> 3 or (v ->> 'vackta')::int <> 0 then
      raise exception 'första körningen gav %, väntade tre lagda', v;
    end if;
    for i in 1..3 loop
      select * into c from zeus_modellanslutningar
       where workspace_id = w and provider = k_prov[i] and model = k_modell[i] and access_path = 'vaxel';
      if c.id is null or c.status <> 'ready_to_probe' or c.klass <> k_klass[i] or c.capability <> 'tools' or c.reason <> 'temporary'
         or c.next_probe_at is null or c.next_probe_at > now() or c.assumption not like 'Startprov (287)%'
         or not zeus_modellanslutning_nyckel_gallande(c.id) or not zeus_modellanslutning_prov_tillaten(c.id) then
        raise exception 'kortet för väg % (%/%) är inte ett provbart startprov', i, k_prov[i], k_modell[i];
      end if;
      v_version[i] := c.version;
    end loop;
    if (select count(*) from zeus_modellanslutningar where workspace_id = w) <> 3 then
      raise exception 'fler eller färre än tre kort efter första körningen';
    end if;
    -- Andra körningen lägger nästa vägar (högst tre, väg 4 undantagen) och rör inte de tre första.
    v := zeus_kvitto_startvag_287(slug, v_nu);
    if (v ->> 'lagda')::int <> least(3, n_kand - 4) or (v ->> 'vackta')::int <> 0 then
      raise exception 'andra körningen gav %, väntade % lagda', v, least(3, n_kand - 4);
    end if;
    for i in 1..3 loop
      if (select version from zeus_modellanslutningar
           where workspace_id = w and provider = k_prov[i] and model = k_modell[i] and access_path = 'vaxel') <> v_version[i] then
        raise exception 'kortet för väg % ändrades av nästa körning', i;
      end if;
    end loop;
    utfall[2] := true; fel[2] := 'ok'; steg := 3;

    -- 3. Provet för väg 1 görs som i 273: molnet tar det, Växeln reserverar, anropet blir klart och provet avslutas.
    select * into c from zeus_modellanslutningar
     where workspace_id = w and provider = k_prov[1] and model = k_modell[1] and access_path = 'vaxel';
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    p := (zeus_modellanslutning_claim(c.id) ->> 'probe_id')::uuid;
    if p is null then raise exception 'molnet kunde inte ta startprovet'; end if;
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, idempotency_key, exekverare,
                                styrkontrakt_version, styrkontrakt_sha256)
    values (w, c.klass, c.provider, c.model, 'reserverad', 0.01, 'connection-probe:' || p, 'connection-recovery',
            gv.version, gv.sha256) returning id into l;
    perform zeus_modellanslutning_prov_starta(p, l);
    update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.01, tokens_in = 40, tokens_out = 12 where id = l;
    v := zeus_modellanslutning_slutfor(p, l, true);
    perform set_config('request.jwt.claims', '', true);
    if not coalesce((v ->> 'available')::boolean, false) then
      raise exception 'provet avslutades inte som tillgängligt: %', v;
    end if;
    if not exists (select 1 from zeus_modell_ranking(slug, c.klass, true) r
                    where r.provider = c.provider and r.model = c.model and r.eligible and r.receipt_id = l) then
      raise exception 'vägen blev inte valbar på provets kvitto';
    end if;
    if exists (select 1 from zeus_kvitto_startvag_kandidater_287(slug, v_nu) k where k.provider = c.provider and k.model = c.model) then
      raise exception 'en valbar väg står kvar som kandidat';
    end if;
    n := (select version from zeus_modellanslutningar where id = c.id);
    v := zeus_kvitto_startvag_287(slug, v_nu);
    if (select version from zeus_modellanslutningar where id = c.id) <> n then
      raise exception 'en valbar vägs kort ändrades';
    end if;
    utfall[3] := true; fel[3] := 'ok'; steg := 4;

    -- 4. Väg 4 (osäkert anrop) har inget kort. Med den riktiga klockan, då alla anrop var färska, fanns inga
    --    kandidater och inget prov lades. Arbetsytan utan anrop får inga prov.
    if exists (select 1 from zeus_modellanslutningar
                where workspace_id = w and provider = k_prov[4] and model = k_modell[4]) then
      raise exception 'en väg med osäkert anrop fick ett prov';
    end if;
    if n_nu <> 0 or n_kort_nu <> 0 or (v_nu_svar ->> 'lagda')::int <> 0 or (v_nu_svar ->> 'vackta')::int <> 0 then
      raise exception 'vägar med anrop det senaste dygnet var kandidater eller fick prov (% kandidater, % kort, %)', n_nu, n_kort_nu, v_nu_svar;
    end if;
    if exists (select 1 from zeus_kvitto_startvag_kandidater_287(slug || '-b', v_nu)) then
      raise exception 'en väg utan tidigare lyckat anrop är kandidat';
    end if;
    v := zeus_kvitto_startvag_287(slug || '-b', v_nu);
    if (v ->> 'lagda')::int <> 0 or (v ->> 'vackta')::int <> 0 or exists (select 1 from zeus_modellanslutningar where workspace_id = w2) then
      raise exception 'arbetsytan utan tidigare anrop fick ett prov: %', v;
    end if;
    utfall[4] := true; fel[4] := 'ok'; steg := 5;

    -- 5. Väg 2:s kort görs tillgängligt utan kvitto, som efter ett prov för mer än ett dygn sedan: det ska väckas.
    select * into c from zeus_modellanslutningar
     where workspace_id = w and provider = k_prov[2] and model = k_modell[2] and access_path = 'vaxel';
    update zeus_modellanslutningar set status = 'available', next_probe_at = null, temporary_attempts = 2, version = version + 1
     where id = c.id;
    v := zeus_kvitto_startvag_287(slug, v_nu);
    select * into c from zeus_modellanslutningar where id = c.id;
    if (v ->> 'vackta')::int <> 1 or c.status <> 'ready_to_probe' or c.klass <> k_klass[2] or c.temporary_attempts <> 0
       or c.next_probe_at is null or c.next_probe_at > now() or c.reason <> 'temporary' then
      raise exception 'kortet väcktes inte: % (status %, försök %)', v, c.status, c.temporary_attempts;
    end if;
    utfall[5] := true; fel[5] := 'ok'; steg := 6;

    -- 6. Brytaren av, sedan nödstopp: en väg som annars skulle väckas lämnas.
    update zeus_modellanslutningar set status = 'available', next_probe_at = null, version = version + 1 where id = c.id;
    n := (select version from zeus_modellanslutningar where id = c.id);
    update zeus_installningar set varde = 'false' where nyckel = 'vaxel.connection_recovery.v1';
    v := zeus_kvitto_startvag_287(slug, v_nu);
    if not coalesce((v ->> 'av')::boolean, false) or (select version from zeus_modellanslutningar where id = c.id) <> n then
      raise exception 'startvägen gick med brytaren av: %', v;
    end if;
    update zeus_installningar set varde = 'true' where nyckel = 'vaxel.connection_recovery.v1';
    update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
    v := zeus_kvitto_startvag_287(slug, v_nu);
    if not coalesce((v ->> 'av')::boolean, false) or (select version from zeus_modellanslutningar where id = c.id) <> n then
      raise exception 'startvägen gick under nödstopp: %', v;
    end if;
    utfall[6] := true; fel[6] := 'ok'; steg := 7;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      fel[steg] := left(sqlerrm, 500);
    end if;
  end;
  perform set_config('request.jwt.claims', '', true);

  -- 7. Rättigheter.
  if has_function_privilege('anon', 'zeus_kvitto_startvag_287(text,timestamptz)', 'execute')
     or has_function_privilege('authenticated', 'zeus_kvitto_startvag_287(text,timestamptz)', 'execute')
     or has_function_privilege('service_role', 'zeus_kvitto_startvag_287(text,timestamptz)', 'execute')
     or has_function_privilege('anon', 'zeus_kvitto_startvag_kandidater_287(text,timestamptz)', 'execute')
     or has_function_privilege('authenticated', 'zeus_kvitto_startvag_kandidater_287(text,timestamptz)', 'execute')
     or has_function_privilege('service_role', 'zeus_kvitto_startvag_kandidater_287(text,timestamptz)', 'execute') then
    fel[7] := 'en roll utanför databasen får köra startvägen';
  else
    utfall[7] := true; fel[7] := 'ok';
  end if;

  for i in 1..7 loop
    test := namn[i]; ok := utfall[i]; detalj := fel[i];
    return next;
  end loop;
end $$;
revoke all on function zeus_selftest_kvitto_startvag_287() from public, anon, authenticated, service_role;
