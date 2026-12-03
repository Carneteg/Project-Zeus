-- Återställning av 399: zeus_modellanslutning_gate (273) och zeus_modellanslutning_gate_intern_279 (279) får tillbaka
-- sina källor före 399, och zeus_modellanslutning_avklingad_399 och zeus_selftest_avstamning_399 tas bort. md5 före och
-- efter prövas; en okänd källa stoppar innan något ändras. Kan köras igen. Inga rader ändras: ett kort i reconcile spärrar
-- efter återställningen åter alla modeller med samma nyckel tills ägaren stämt av, som före 399.
do $kalla399r$
declare
  g text := (select md5(prosrc) from pg_proc where oid = to_regprocedure('public.zeus_modellanslutning_gate(uuid,text,text,uuid)'));
  gi text := (select md5(prosrc) from pg_proc where oid = to_regprocedure('public.zeus_modellanslutning_gate_intern_279(uuid,text,text,uuid)'));
begin
  if g is distinct from 'fd91345efa0db6fbc6d32b86c6fcfbcb' and g is distinct from '565fe95f4603278dbec3bac69d1f0a15' then
    raise exception '399 återställning: oväntad källa för zeus_modellanslutning_gate (md5 %)', g;
  end if;
  if gi is distinct from 'fb1effe2ccaeba24c12d3feee8b9d775' and gi is distinct from 'bdaaf71640b693f0d6d048db4bbd6515' then
    raise exception '399 återställning: oväntad källa för zeus_modellanslutning_gate_intern_279 (md5 %)', gi;
  end if;
  if (select md5(prosrc) from pg_proc where oid = to_regprocedure('public.zeus_baslinje_omforsok_hantera_386(uuid)'))
     not in ('c2b83702263c7cbd92abacbfc00bed5a', 'ac9544b21b8e78c9eb6f251caa11fb17') then
    raise exception '399 återställning: oväntad källa för zeus_baslinje_omforsok_hantera_386';
  end if;
  if (select md5(prosrc) from pg_proc where oid = to_regprocedure('public.zeus_selftest_kontrollprov_335()'))
     not in ('ffbab8acc6199986b3c8ac7a1107c8da', 'ad0b08cfbb48d63007b6a97497925398') then
    raise exception '399 återställning: oväntad källa för zeus_selftest_kontrollprov_335';
  end if;
end $kalla399r$;

do $cron399r$
begin
  if to_regclass('cron.job') is not null then
    if exists (select 1 from cron.job where jobname = 'zeus-avstamning-baslinje-399') then
      perform cron.unschedule('zeus-avstamning-baslinje-399');
    end if;
  end if;
end $cron399r$;

-- 335:s självtest (363), ordagrant.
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

-- 386:s hantering, ordagrant.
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
  v_skal := case when e.id is not null then
              coalesce(nullif(left(zeus_projektanalys_nekad_orsak_319(p, coalesce(v_omg, 0),
                  case when e.data ->> 'kod' ~ '^[A-Z0-9]{5}$' then e.data ->> 'kod' else 'P0001' end, e.data ->> 'orsak'), 500), ''),
                'Analysen nekades med okänd orsak.')
            else 'Analysuppdraget misslyckades utan sparad rapport.' end;
  v_omg_nu := (select omgang from zeus_projekt_underlag_ko where project_id = p);
  select max(a.skapad_at) into v_sista from zeus_projektanalys a where a.project_id = p;
  select count(*) into v_forsok from agent_tasks x
   where x.goal like '[TEXTLÄGE] [PROJEKTANALYS ' || p || '] omgång ' || coalesce(v_omg_nu, -1) || ' %'
     and x.created_at >= greatest(zeus_baslinje_omforsok_fran_386(), coalesce(v_sista, '-infinity'::timestamptz));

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

-- 273:s grind, ordagrant (rättigheterna består: create or replace).
create or replace function zeus_modellanslutning_gate(p_workspace uuid,p_provider text,p_model text,p_probe uuid default null)
returns jsonb language plpgsql security definer set search_path=public as $$
declare c zeus_modellanslutningar; p zeus_modellanslutning_prov; allowed boolean;
begin
  perform zeus_modellanslutning_service();
  select * into c from zeus_modellanslutningar where workspace_id=p_workspace and provider=p_provider and model=p_model and access_path='vaxel';
  if exists(select 1 from zeus_modellanslutningar x join zeus_secrets s on s.grupp_id=x.secret_group
    where s.workspace_id=p_workspace and s.kind=p_provider and s.aktiv and x.access_path='vaxel' and x.status='reconcile') then
    return jsonb_build_object('allowed',false,'status','reconcile','id',c.id,'last_anrop_id',c.last_anrop_id);end if;
  if not found then
    if exists(select 1 from zeus_modellanslutningar x join zeus_secrets s on s.grupp_id=x.secret_group
      where s.workspace_id=p_workspace and s.kind=p_provider and s.aktiv and x.access_path='vaxel'
      and (x.status in ('paused','reconcile') or x.status<>'available' and x.reason='credits')) then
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
    and x.id<>c.id and (x.status in ('paused','reconcile') or p_probe is null and x.status<>'available' and x.reason='credits')) then allowed:=false;end if;
  return jsonb_build_object('allowed',coalesce(allowed,false),'status',c.status,'id',c.id,'last_anrop_id',c.last_anrop_id);
end $$;

-- 279:s interna grind, ordagrant.
create or replace function zeus_modellanslutning_gate_intern_279(p_workspace uuid,p_provider text,p_model text,p_probe uuid default null)
returns jsonb language plpgsql stable security definer set search_path=public as $$
declare c zeus_modellanslutningar; p zeus_modellanslutning_prov; allowed boolean;
begin
  select * into c from zeus_modellanslutningar where workspace_id=p_workspace and provider=p_provider and model=p_model and access_path='vaxel';
  if exists(select 1 from zeus_modellanslutningar x join zeus_secrets s on s.grupp_id=x.secret_group
    where s.workspace_id=p_workspace and s.kind=p_provider and s.aktiv and x.access_path='vaxel' and x.status='reconcile') then
    return jsonb_build_object('allowed',false,'status','reconcile','id',c.id,'last_anrop_id',c.last_anrop_id);end if;
  if not found then
    if exists(select 1 from zeus_modellanslutningar x join zeus_secrets s on s.grupp_id=x.secret_group
      where s.workspace_id=p_workspace and s.kind=p_provider and s.aktiv and x.access_path='vaxel'
      and (x.status in ('paused','reconcile') or x.status<>'available' and x.reason='credits')) then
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
    and x.id<>c.id and (x.status in ('paused','reconcile') or p_probe is null and x.status<>'available' and x.reason='credits')) then allowed:=false;end if;
  return jsonb_build_object('allowed',coalesce(allowed,false),'status',c.status,'id',c.id,'last_anrop_id',c.last_anrop_id);
end $$;

do $efter399r$
begin
  if (select md5(prosrc) from pg_proc where oid = 'public.zeus_modellanslutning_gate(uuid,text,text,uuid)'::regprocedure)
     is distinct from '565fe95f4603278dbec3bac69d1f0a15'
     or (select md5(prosrc) from pg_proc where oid = 'public.zeus_modellanslutning_gate_intern_279(uuid,text,text,uuid)'::regprocedure)
     is distinct from 'bdaaf71640b693f0d6d048db4bbd6515'
     or (select md5(prosrc) from pg_proc where oid = 'public.zeus_baslinje_omforsok_hantera_386(uuid)'::regprocedure)
     is distinct from 'ac9544b21b8e78c9eb6f251caa11fb17'
     or (select md5(prosrc) from pg_proc where oid = 'public.zeus_selftest_kontrollprov_335()'::regprocedure)
     is distinct from 'ad0b08cfbb48d63007b6a97497925398' then
    raise exception '399 återställning: grindarna fick inte tillbaka sina källor före 399';
  end if;
end $efter399r$;

drop function if exists public.zeus_selftest_avstamning_399();
drop function if exists public.zeus_avstamning_baslinje_svep_399();
drop function if exists public.zeus_modellanslutning_avklingad_399(uuid);
drop function if exists public.zeus_baslinje_tekniskt_fel_399(text, text);
