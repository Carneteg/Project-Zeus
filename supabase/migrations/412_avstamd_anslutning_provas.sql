-- 412: en modellanslutning vars osäkra kostnad är avstämd av projektpulsen går vidare till kontrollprov, i stället för att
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
-- 412 gör, och inget annat:
--   1. zeus_avstamda_anslutningar_412(): för varje anslutningskort i reconcile (access_path vaxel) där orsaken varken är
--      credits eller quota (kortets och ägarens), kortet redan är bundet till den gällande nyckeln
--      (zeus_modellanslutning_nyckel_gallande; 412 binder aldrig om en nyckel, det är ägarens), inget kontrollprov är
--      claimed, transport eller reconcile och zeus_modellanslutning_avstamd(kortet) är sant: kortet blir unavailable med
--      nästa prov enligt 273:s automatiska takt (zeus_modellanslutning_nasta: temporary efter 5, 15 och 60 minuter och
--      sedan stopp), manual_probe false. Ger takten ingen tid (unknown, eller temporary efter tre
--      försök) står kortet kvar i reconcile hos ägaren som förut. Det är beredskap för ett kontrollprov, aldrig bevis för
--      att modellen fungerar: Växelns grind släpper modellen först när 273:s eget kontrollprov (zeus_modellanslutning_koa,
--      varje minut) har lyckats, och provets kostnad går genom Växelns tak som förut. Varje övergång loggas (agent_events
--      anslutning_avstamd_412). Körs bara av pulsen (zeus_request_role() = ''), högst 20 kort per varv. Det gäller varje
--      kort vars pengar är avstämda, vare sig pulsen (403) eller ägaren stämde av, och också när ett prov har löpt ut.
--   2. zeus_tekniska_kort_403() får delen anslutningar direkt efter avstämningen, i egen felfångst som de andra delarna,
--      och räknar dem i sin händelse. Resten av svepet är ordagrant 403:s.
--
-- Credits och quota rörs inte: där kan kontot vara tomt, och ägarens väg (273, 401) gäller som förut. Ett kort som
-- ägaren pausat står inte i reconcile och rörs inte. zeus_modellanslutning_atgard, zeus_avstamning_agare_401,
-- zeus_avstamning_auto_403, grindarna, Växeln, budget, tak och nödstopp ändras inte.
-- Återställning: supabase/rollback/412_avstamd_anslutning_provas.sql (403:s svep tillbaka, 412:s funktioner bort).
-- Prov: tests/db/avstamd_anslutning_412.sh (slutprov 412 i tests/db/selftest.sh).

do $fore412$
declare
  v_src text;
  v text;
begin
  foreach v in array array['public.zeus_tekniska_kort_403()', 'public.zeus_modellanslutning_avstamd(uuid)',
      'public.zeus_request_role()', 'public.zeus_modellanslutning_nyckel_gallande(uuid)',
      'public.zeus_modellanslutning_nasta(text,timestamp with time zone,timestamp with time zone,integer,timestamp with time zone,timestamp with time zone)'] loop
    if to_regprocedure(v) is null then
      raise exception '412 kräver %; ingenting ändrat', v;
    end if;
  end loop;
  if to_regprocedure('public.zeus_avstamda_anslutningar_412()') is not null then
    raise exception '412: redan installerad; ingenting ändrat.';
  end if;
  select p.prosrc into v_src from pg_proc p where p.oid = 'public.zeus_tekniska_kort_403()'::regprocedure;
  -- 403:s källa (md5 a72c81987ddb6034d5094b4c59f0ce62, läst i drift 2026-12-05). En annan källa ändras inte.
  if md5(v_src) <> 'a72c81987ddb6034d5094b4c59f0ce62' then
    raise exception '412: zeus_tekniska_kort_403 har en annan källa än 403:s (md5 %); ingenting ändrat.', md5(v_src);
  end if;
end $fore412$;

create function public.zeus_avstamda_anslutningar_412()
returns integer language plpgsql security definer set search_path = public as $$
declare
  c zeus_modellanslutningar;
  v_nasta timestamptz;
  n integer := 0;
begin
  if zeus_request_role() <> '' then
    raise exception 'zeus_spärr: avstämda anslutningar flyttas bara av pulsen (412)';
  end if;
  for c in select * from zeus_modellanslutningar m
            where m.status = 'reconcile' and m.access_path = 'vaxel'
              and coalesce(m.reason, 'unknown') not in ('credits', 'quota')
              and coalesce(m.owner_reason, 'unknown') not in ('credits', 'quota')
              -- Nyckeln är ägarens: kortet måste redan vara bundet till den gällande nyckeln (273), 412 binder aldrig om.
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
    values ('anslutning_avstamd_412', jsonb_build_object('anslutning', c.id, 'provider', c.provider, 'model', c.model,
            'klass', c.klass, 'reason', c.reason, 'last_anrop_id', c.last_anrop_id, 'next_probe_at', v_nasta));
    n := n + 1;
  end loop;
  return n;
end $$;
revoke all on function public.zeus_avstamda_anslutningar_412() from public, anon, authenticated, service_role;

create or replace function public.zeus_tekniska_kort_403()
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  r record;
  v jsonb;
  v_avst int := 0;
  v_ansl int := 0;
  v_cockpit int := 0;
  v_utredning int := 0;
  v_fel int := 0;
begin
  if zeus_request_role() <> '' then
    raise exception 'zeus_spärr: svepet för tekniska kort körs bara av pulsen (403)';
  end if;
  if zeus_avstamning_troskel_403() > 0 then
    for r in select l.id from zeus_vaxel_log l
              where l.status = 'osaker' and l.kostnad_sek < zeus_avstamning_troskel_403()
              order by l.created_at limit 50 loop
      begin
        v := zeus_avstamning_auto_403(r.id);
        if (v ->> 'avstamd')::boolean then
          v_avst := v_avst + 1;
        end if;
      exception when others then
        v_fel := v_fel + 1;
        insert into agent_events (event_type, data)
        values ('tekniska_kort403_fel', jsonb_build_object('del', 'avstamning', 'anrop_id', r.id, 'fel', left(sqlerrm, 300)));
      end;
    end loop;
  end if;
  -- 412: en avstämd anslutning går vidare till kontrollprov (ägarens probe_now nås inte från pulsen).
  begin
    v_ansl := zeus_avstamda_anslutningar_412();
  exception when others then
    v_fel := v_fel + 1;
    insert into agent_events (event_type, data)
    values ('tekniska_kort403_fel', jsonb_build_object('del', 'anslutningar', 'fel', left(sqlerrm, 300)));
  end;
  begin
    v_cockpit := zeus_cockpit_kort_403();
  exception when others then
    v_fel := v_fel + 1;
    insert into agent_events (event_type, data)
    values ('tekniska_kort403_fel', jsonb_build_object('del', 'cockpit', 'fel', left(sqlerrm, 300)));
  end;
  begin
    v_utredning := zeus_utredning_kort_403();
  exception when others then
    v_fel := v_fel + 1;
    insert into agent_events (event_type, data)
    values ('tekniska_kort403_fel', jsonb_build_object('del', 'utredning', 'fel', left(sqlerrm, 300)));
  end;
  v := jsonb_build_object('avstamda', v_avst, 'anslutningar', v_ansl, 'cockpit', v_cockpit, 'utredning', v_utredning,
                          'fel', v_fel);
  if v_avst + v_ansl + v_cockpit + v_utredning + v_fel > 0 then
    insert into agent_events (event_type, data) values ('tekniska_kort_403', v);
  end if;
  return v;
end $$;
revoke all on function public.zeus_tekniska_kort_403() from public, anon, authenticated, service_role;

-- Självtest: 5 rader. Skriver inget.
create function public.zeus_selftest_avstamd_anslutning_412()
returns table(test text, ok boolean, detalj text)
language plpgsql stable security definer set search_path = public as $$
declare
  v_svep text := (select prosrc from pg_proc where oid = 'public.zeus_tekniska_kort_403()'::regprocedure);
  v_fn text := (select prosrc from pg_proc where oid = 'public.zeus_avstamda_anslutningar_412()'::regprocedure);
begin
  test := 'svepet anropar 412 efter avstämningen'; detalj := null;
  ok := position('zeus_avstamda_anslutningar_412()' in v_svep) > position('zeus_avstamning_auto_403(r.id)' in v_svep)
        and position('zeus_avstamning_auto_403(r.id)' in v_svep) > 0
        and position('zeus_avstamda_anslutningar_412()' in v_svep) < position('zeus_cockpit_kort_403()' in v_svep);
  return next;
  test := 'credits och quota rörs inte';
  ok := position('not in (''credits'', ''quota'')' in v_fn) > 0
        and position('coalesce(m.owner_reason, ''unknown'') not in (''credits'', ''quota'')' in v_fn) > 0;
  return next;
  test := '273:s avstämning, takt och nyckel';
  ok := position('zeus_modellanslutning_avstamd(c.id)' in v_fn) > 0
        and position('p.status in (''claimed'', ''transport'', ''reconcile'')' in v_fn) > 0
        and position('status = ''unavailable'', next_probe_at = v_nasta, manual_probe = false' in v_fn) > 0
        and position('zeus_modellanslutning_nyckel_gallande(m.id)' in v_fn) > 0
        and position('secret_id' in v_fn) = 0;
  return next;
  test := 'bara pulsen kör';
  ok := position('if zeus_request_role() <> '''' then' in v_fn) > 0;
  return next;
  test := 'inga rättigheter för webbrollerna';
  select bool_and(not has_function_privilege(r, f, 'execute')) into ok
    from unnest(array['anon', 'authenticated', 'service_role']) r,
         unnest(array['public.zeus_avstamda_anslutningar_412()'::regprocedure,
                      'public.zeus_tekniska_kort_403()'::regprocedure,
                      'public.zeus_selftest_avstamd_anslutning_412()'::regprocedure]) f;
  return next;
end $$;
revoke all on function public.zeus_selftest_avstamd_anslutning_412() from public, anon, authenticated, service_role;

do $efter412$
declare
  v_ok int;
  v_n int;
begin
  select count(*) filter (where ok), count(*) into v_ok, v_n from public.zeus_selftest_avstamd_anslutning_412();
  if v_ok <> 5 or v_n <> 5 then
    raise exception '412: självtestet gav %/%', v_ok, v_n;
  end if;
end $efter412$;
