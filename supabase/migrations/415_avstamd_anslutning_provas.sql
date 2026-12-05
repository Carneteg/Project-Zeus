-- 415: en modellanslutning vars osäkra kostnad är avstämd av projektpulsen går vidare till kontrollprov, i stället för att
-- stå kvar i reconcile tills ägaren trycker. Teknisk rättning av rött i drift (kanon 2026-12-01 punkt 1 och 4 i
-- AGENTS.md). Ingen ny budget, inga mandat, inga ägarfrågor, inga tak, inga nycklar ändras.
--
-- Läget i drift (läst med SELECT 2026-12-05 08:30–08:45 UTC, inget skrivet):
--   Anropet 5f791d29 (xiaomi_mimo/mimo-v2.6-pro, 05:35 UTC) fick HTTP 500 och blev osäkert; anslutningskortet 3f0a6ccf
--   (arbetsytan zeus, klass skriva) gick till reconcile med orsaken temporary. Projektpulsen 07:13 stämde av anropet
--   med 403:s regel (0,1806 kr, under tröskeln 5 kr): zeus_avstamning_auto_403 -> zeus_avstamning_agare_401, som
--   bokförde reservationen och sedan begärde kontrollprov genom zeus_modellanslutning_atgard(..., 'probe_now', ...).
--   Den funktionen börjar med zeus_require_owner(), och i pulsen (pg_cron, ingen ägarsession) svarar den
--   "zeus_spärr: bara ägaren hanterar nycklar och tokens" (agent_events 129130). 401 fångar felet, så avstämningen
--   gick igenom men kortet blev kvar i reconcile. zeus_modellanslutning_avstamd(kortet) är sant sedan 07:13, men inget
--   flyttar kortet vidare: Växelns grind (zeus_modellanslutning_gate) ger connection_unavailable, och Växeln loggar
--   MiMo som hoppad med fel 'anslutning' (19 gånger 06:05–08:28, inga riktiga anrop). Kritiska skrivanrop går därför
--   till dyrare modeller (claude-opus-5-5 21,47 kr i dag kl. 08:28) och Elpriskollens planering föll på dygnstaket.
--   403:s avsikt (ägarkrav Tobias 2026-12-03, "fortsätt och bygg den") var "hela reservationen, väntande fråga
--   inaktuell och kontrollprov för anslutningen". Kontrollprovet nås alltså aldrig på pulsens väg.
--
-- 415 gör, och inget annat (ingen befintlig funktion ändras):
--   1. zeus_avstamda_anslutningar_415(): för varje anslutningskort i reconcile (access_path vaxel) där orsaken varken är
--      credits eller quota (kortets och ägarens), kortet redan är bundet till den gällande nyckeln
--      (zeus_modellanslutning_nyckel_gallande; 415 binder aldrig om en nyckel, det är ägarens), inget kontrollprov är
--      claimed, transport eller reconcile och zeus_modellanslutning_avstamd(kortet) är sant: kortet blir unavailable med
--      nästa prov enligt 273:s automatiska takt (zeus_modellanslutning_nasta: temporary efter 5, 15 och 60 minuter och
--      sedan stopp), manual_probe false. Ger takten ingen tid (unknown, eller temporary efter tre
--      försök) står kortet kvar i reconcile hos ägaren som förut. Det är beredskap för ett kontrollprov, aldrig bevis för
--      att modellen fungerar: Växelns grind släpper modellen först när 273:s eget kontrollprov (zeus_modellanslutning_koa,
--      varje minut) har lyckats, och provets kostnad går genom Växelns tak som förut. Varje övergång loggas (agent_events
--      anslutning_avstamd_415). Körs bara av pg_cron (zeus_request_role() = ''), högst 20 kort per varv. Det gäller varje
--      kort vars pengar är avstämda, vare sig pulsen (403) eller ägaren stämde av, och också när ett prov har löpt ut.
--   2. pg_cron-jobbet zeus-avstamda-anslutningar-415 (minut 17 varje timme utom 01 och 02 UTC, som projektpulsen på
--      minut 13, så att det aldrig körs 03:00–03:45 svensk tid) kör funktionen, efter pulsens avstämning. Vid nödstopp
--      gör funktionen ingenting. Ingen befintlig funktion ersätts: 403:s svep (som 407:s självtest låser med md5) är
--      orört.
--
-- Credits och quota rörs inte: där kan kontot vara tomt, och ägarens väg (273, 401) gäller som förut. Ett kort som
-- ägaren pausat står inte i reconcile och rörs inte. zeus_modellanslutning_atgard, zeus_avstamning_agare_401,
-- zeus_avstamning_auto_403, zeus_tekniska_kort_403, grindarna, Växeln, budget, tak och nödstopp ändras inte.
-- Återställning: supabase/rollback/415_avstamd_anslutning_provas.sql (cron-jobbet och 415:s funktioner bort).
-- Prov: tests/db/avstamd_anslutning_415.sh (slutprov 415 i tests/db/selftest.sh).

do $fore412$
declare
  v text;
  v_cron boolean := false;
begin
  foreach v in array array['public.zeus_modellanslutning_avstamd(uuid)', 'public.zeus_request_role()',
      'public.zeus_installning(text)', 'public.zeus_modellanslutning_nyckel_gallande(uuid)',
      'public.zeus_modellanslutning_nasta(text,timestamp with time zone,timestamp with time zone,integer,timestamp with time zone,timestamp with time zone)'] loop
    if to_regprocedure(v) is null then
      raise exception '415 kräver %; ingenting ändrat', v;
    end if;
  end loop;
  if to_regclass('cron.job') is not null then
    execute $q$select exists (select 1 from cron.job where jobname = 'zeus-avstamda-anslutningar-415')$q$ into v_cron;
  end if;
  if to_regprocedure('public.zeus_avstamda_anslutningar_415()') is not null or v_cron then
    raise exception '415: redan installerad; ingenting ändrat.';
  end if;
end $fore412$;

create function public.zeus_avstamda_anslutningar_415()
returns integer language plpgsql security definer set search_path = public as $$
declare
  c zeus_modellanslutningar;
  v_nasta timestamptz;
  n integer := 0;
begin
  if zeus_request_role() <> '' then
    raise exception 'zeus_spärr: avstämda anslutningar flyttas bara av pg_cron (415)';
  end if;
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return 0;
  end if;
  for c in select * from zeus_modellanslutningar m
            where m.status = 'reconcile' and m.access_path = 'vaxel'
              and coalesce(m.reason, 'unknown') not in ('credits', 'quota')
              and coalesce(m.owner_reason, 'unknown') not in ('credits', 'quota')
              -- Nyckeln är ägarens: kortet måste redan vara bundet till den gällande nyckeln (273), 415 binder aldrig om.
              and zeus_modellanslutning_nyckel_gallande(m.id)
              and not exists (select 1 from zeus_modellanslutning_prov p
                               where p.connection_id = m.id and p.status in ('claimed', 'transport', 'reconcile'))
            order by m.updated_at, m.id limit 20 for update skip locked loop
    -- 273:s egen kontroll: inga osäkra eller reserverade rader för modellen, och inga prov kvar att stämma av.
    if not zeus_modellanslutning_avstamd(c.id) then
      continue;
    end if;
    -- 273:s automatiska takt (5, 15 och 60 minuter för temporary, sedan stopp). Ger takten
    -- ingen tid (unknown, eller temporary efter tre försök) står kortet kvar hos ägaren som förut.
    v_nasta := zeus_modellanslutning_nasta(c.reason, c.provider_reset_at, c.owner_reset_at, c.temporary_attempts, now(),
                 (select max(p.finished_at) from zeus_modellanslutning_prov p where p.connection_id = c.id));
    if v_nasta is null then
      continue;
    end if;
    update zeus_modellanslutningar
       set status = 'unavailable', next_probe_at = v_nasta, manual_probe = false, version = version + 1, updated_at = now()
     where id = c.id and status = 'reconcile';
    insert into agent_events (event_type, data)
    values ('anslutning_avstamd_415', jsonb_build_object('anslutning', c.id, 'provider', c.provider, 'model', c.model,
            'klass', c.klass, 'reason', c.reason, 'last_anrop_id', c.last_anrop_id, 'next_probe_at', v_nasta));
    n := n + 1;
  end loop;
  return n;
end $$;
revoke all on function public.zeus_avstamda_anslutningar_415() from public, anon, authenticated, service_role;

-- pg_cron: minut 17, inte 01 och 02 UTC (som projektpulsen 401). Saknas pg_cron (CI:s stubbar) läggs inget jobb.
do $cron415$
begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('zeus-avstamda-anslutningar-415', '17 0,3-23 * * *',
      $c$select set_config('request.jwt.claims', '', false); select public.zeus_avstamda_anslutningar_415()$c$);
  end if;
end $cron415$;

-- Självtest: 5 rader. Skriver inget.
create function public.zeus_selftest_avstamd_anslutning_415()
returns table(test text, ok boolean, detalj text)
language plpgsql stable security definer set search_path = public as $$
declare
  v_fn text := (select prosrc from pg_proc where oid = 'public.zeus_avstamda_anslutningar_415()'::regprocedure);
  v_cron boolean;
begin
  test := 'cron-jobbet kör funktionen'; detalj := null;
  if to_regclass('cron.job') is null then
    ok := true; detalj := 'ingen pg_cron i den här databasen (cron.job saknas)';
  else
    execute $q$select exists (select 1 from cron.job where jobname = 'zeus-avstamda-anslutningar-415' and active
                                and schedule = '17 0,3-23 * * *' and command like '%zeus_avstamda_anslutningar_415()%')$q$
      into v_cron;
    ok := v_cron;
  end if;
  return next;
  detalj := null;
  test := 'credits och quota rörs inte';
  ok := position('coalesce(m.reason, ''unknown'') not in (''credits'', ''quota'')' in v_fn) > 0
        and position('coalesce(m.owner_reason, ''unknown'') not in (''credits'', ''quota'')' in v_fn) > 0;
  return next;
  test := '273:s avstämning, takt och nyckel';
  ok := position('zeus_modellanslutning_avstamd(c.id)' in v_fn) > 0
        and position('p.status in (''claimed'', ''transport'', ''reconcile'')' in v_fn) > 0
        and position('status = ''unavailable'', next_probe_at = v_nasta, manual_probe = false' in v_fn) > 0
        and position('zeus_modellanslutning_nyckel_gallande(m.id)' in v_fn) > 0
        and position('secret_id' in v_fn) = 0;
  return next;
  test := 'bara pg_cron kör, inte vid nödstopp';
  ok := position('if zeus_request_role() <> '''' then' in v_fn) > 0
        and position('zeus_installning(''nodstopp'')' in v_fn) > 0;
  return next;
  test := 'inga rättigheter för webbrollerna';
  select bool_and(not has_function_privilege(r, f, 'execute')) into ok
    from unnest(array['anon', 'authenticated', 'service_role']) r,
         unnest(array['public.zeus_avstamda_anslutningar_415()'::regprocedure,
                      'public.zeus_selftest_avstamd_anslutning_415()'::regprocedure]) f;
  return next;
end $$;
revoke all on function public.zeus_selftest_avstamd_anslutning_415() from public, anon, authenticated, service_role;

do $efter415$
declare
  v_ok int;
  v_n int;
begin
  select count(*) filter (where ok), count(*) into v_ok, v_n from public.zeus_selftest_avstamd_anslutning_415();
  if v_ok <> 5 or v_n <> 5 then
    raise exception '415: självtestet gav %/%', v_ok, v_n;
  end if;
end $efter415$;
