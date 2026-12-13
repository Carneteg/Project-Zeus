-- 449: klassprovet (444) väljer klassen granska bara för en modell som är godkänd för granska, annars skriva.
--
-- Läget i drift (läst med SELECT 2026-12-12 13:30 UTC): 444:s första prov (uppdrag 713ff889, Anthropic) lades i klassen
-- granska och föll med "växeln HTTP 409 ingen_modell: 2x lås, 1x saknad rollbehörighet" (0 kr). Orsak: 444 valde granska
-- när leverantören bara stod i zeus_routing för granska. Växelns kandidatgrind (373/430) kräver för granska dessutom ett
-- godkännande i zeus_modell_godkannande för granskarprovets version, och där är bara OpenAI (gpt-6.1-sol) godkänd.
-- Anthropic och Xiaomi MiMo står i granska-rutten men saknar godkännande, så deras prov kan aldrig gå i granska. DeepSeeks
-- prov (klass skriva) gick igenom samma timme. Ett misslyckat prov väntar dessutom 3 dagar innan svepet provar igen.
--
-- 449 gör, och inget annat:
--   1. zeus_forslagsprov_klass_449(leverantör): 'granska' när leverantören har en modell i granska-rutten med godkand
--      för granska och promptversion som är tom eller lika med zeus_granskarprov_version (samma villkor som Växelns
--      kandidatgrind), annars 'skriva' när leverantören står i skriva-rutten, annars null. Ingen API-roll får köra den.
--   2. zeus_forslagsprov_starta_444 (exakt textersättning, källkontroll före): klassen tas från 1.
--   3. zeus_forslagsprov_svep_444 (exakt textersättning, källkontroll före): leverantörens senaste avgjorda prov som
--      inte blev klart räknas bara när det gjordes i den klass som gäller nu. Anthropics och MiMos prov i granska
--      hindrar alltså inte ett nytt prov i skriva.
--   4. zeus_selftest_forslagsprov_444 (exakt textersättning, källkontroll före): del 5 väljer helst en leverantör som är
--      godkänd för granska och väntar sig den klass som 1 ger (i drift OpenAI i granska, som förut).
--   5. zeus_selftest_forslagsprov_klass_449() (3 delar, rullas tillbaka).
-- Ägare, ACL, security och search_path för 444:s funktioner oförändrade (create or replace med samma huvud). Inga nya
-- tabeller, kolumner, triggrar, RLS-policyer, inställningar, rättigheter för API-roller eller cron-jobb; ingen driftdata
-- ändras. Kräver 444 (och därmed 415) och 373 i drift.
-- Prov: tests/db/forslagsprov_449.sh, tests/test_migration_449.py.
-- Återställning: supabase/rollback/449_forslagsprov_klass.sql (444:s källor ordagrant, 449:s funktioner bort).

-- ================================================================ kontroll överst (inget ändras vid ett stopp)
do $kontroll449$
begin
  if to_regprocedure('public.zeus_forslagsprov_klass_449(text)') is not null
     or to_regprocedure('public.zeus_selftest_forslagsprov_klass_449()') is not null then
    raise exception 'zeus_spärr: 449: redan installerad; ingenting ändrat.';
  end if;
  if to_regprocedure('public.zeus_forslagsprov_starta_444(text)') is null
     or to_regprocedure('public.zeus_granskarprov_version(text,text)') is null then
    raise exception 'zeus_spärr: 449: kräver 444 och 373 i drift; ingenting ändrat.';
  end if;
  if md5(pg_get_functiondef('public.zeus_forslagsprov_starta_444(text)'::regprocedure)) is distinct from '079b08912553631d16e67ca892db322c'
     or md5(pg_get_functiondef('public.zeus_forslagsprov_svep_444()'::regprocedure)) is distinct from 'f69bd91bbba81617c2e77c0d1a1068d2'
     or md5(pg_get_functiondef('public.zeus_selftest_forslagsprov_444()'::regprocedure)) is distinct from 'c51224f5c09fdac4ee0dcf6ed100b654' then
    raise exception 'zeus_spärr: 449: okänd källa för 444:s funktioner (starta %, svep %, självtest %). Ingenting ändrat.',
      md5(pg_get_functiondef('public.zeus_forslagsprov_starta_444(text)'::regprocedure)),
      md5(pg_get_functiondef('public.zeus_forslagsprov_svep_444()'::regprocedure)),
      md5(pg_get_functiondef('public.zeus_selftest_forslagsprov_444()'::regprocedure));
  end if;
end $kontroll449$;

-- ================================================================ 1. klassen
create function public.zeus_forslagsprov_klass_449(p_provider text)
returns text language sql stable security invoker set search_path = public, pg_temp as $$
  select case
    when exists (select 1 from zeus_routing r
                   join zeus_modell_godkannande g on g.provider = r.provider and g.model = r.model and g.klass = 'granska'
                  where r.klass = 'granska' and r.provider = p_provider and g.godkand
                    and (g.promptversion is null or g.promptversion = zeus_granskarprov_version(g.provider, g.model)))
      then 'granska'
    when exists (select 1 from zeus_routing where klass = 'skriva' and provider = p_provider) then 'skriva'
  end
$$;
revoke all on function public.zeus_forslagsprov_klass_449(text) from public, anon, authenticated, service_role;

-- ================================================================ 2–4. exakta textersättningar i 444

do $starta449$
declare
  f constant regprocedure := 'public.zeus_forslagsprov_starta_444(text)'::regprocedure;
  s text := pg_get_functiondef(f);
  g1 constant text := $g1$  v_klass := case when exists (select 1 from zeus_routing where klass = 'granska' and provider = p_provider) then 'granska'
                  when exists (select 1 from zeus_routing where klass = 'skriva' and provider = p_provider) then 'skriva' end;
$g1$;
  n1 constant text := $n1$  -- 449: klassen granska bara för en modell som är godkänd för granska i dag, annars skriva.
  v_klass := zeus_forslagsprov_klass_449(p_provider);
$n1$;
begin
  if (length(s) - length(replace(s, g1, ''))) / length(g1) <> 1 then
    raise exception 'zeus_spärr: 449: textstycke 1 finns inte exakt en gång i %', f;
  end if;
  s := replace(s, g1, n1);
  execute s;
end $starta449$;

do $svep449$
declare
  f constant regprocedure := 'public.zeus_forslagsprov_svep_444()'::regprocedure;
  s text := pg_get_functiondef(f);
  g1 constant text := $g1$     where not exists (select 1 from (select e.data ->> 'uppdrag' as uppdrag, e.created_at from agent_events e
$g1$;
  n1 constant text := $n1$     where not exists (select 1 from (select e.data ->> 'uppdrag' as uppdrag, e.data ->> 'klass' as klass, e.created_at from agent_events e
$n1$;
  g2 constant text := $g2$                        where s.created_at > now() - case when s.uppdrag = 'completed'
                                                          then interval '30 days' else interval '3 days' end)
$g2$;
  n2 constant text := $n2$                        where s.created_at > now() - case when s.uppdrag = 'completed'
                                                          then interval '30 days' else interval '3 days' end
                          -- 449: ett prov som inte blev klart i en klass som inte längre gäller väntar inte.
                          and (s.uppdrag = 'completed' or s.klass is not distinct from zeus_forslagsprov_klass_449(x.provider)))
$n2$;
begin
  if (length(s) - length(replace(s, g1, ''))) / length(g1) <> 1 then
    raise exception 'zeus_spärr: 449: textstycke 1 finns inte exakt en gång i %', f;
  end if;
  s := replace(s, g1, n1);
  if (length(s) - length(replace(s, g2, ''))) / length(g2) <> 1 then
    raise exception 'zeus_spärr: 449: textstycke 2 finns inte exakt en gång i %', f;
  end if;
  s := replace(s, g2, n2);
  execute s;
end $svep449$;

do $selftest449$
declare
  f constant regprocedure := 'public.zeus_selftest_forslagsprov_444()'::regprocedure;
  s text := pg_get_functiondef(f);
  g1 constant text := $g1$    select provider into prov from zeus_routing where klass = 'granska' order by ordning limit 1;
    if prov is null then
$g1$;
  n1 constant text := $n1$    -- 449: helst en leverantör som är godkänd för granska; provet väntar sig den klass som 449 ger.
    select provider into prov from zeus_routing where klass = 'granska'
     order by (zeus_forslagsprov_klass_449(provider) = 'granska') desc, ordning limit 1;
    if prov is null or zeus_forslagsprov_klass_449(prov) is null then
$n1$;
  g2 constant text := $g2$      if not coalesce((r ->> 'lagt')::boolean, false) or r ->> 'klass' <> 'granska'
         or (select goal from agent_tasks where id = tid) not like '[TEXTLÄGE] [KLASS:granska] [ROLL:forslagsprov ' || pid || '] [FAMILJ:' || prov || '] Rollpaket%' then
$g2$;
  n2 constant text := $n2$      v := zeus_forslagsprov_klass_449(prov);
      if not coalesce((r ->> 'lagt')::boolean, false) or r ->> 'klass' is distinct from v
         or (select goal from agent_tasks where id = tid) not like '[TEXTLÄGE] [KLASS:' || v || '] [ROLL:forslagsprov ' || pid || '] [FAMILJ:' || prov || '] Rollpaket%' then
$n2$;
begin
  if (length(s) - length(replace(s, g1, ''))) / length(g1) <> 1 then
    raise exception 'zeus_spärr: 449: textstycke 1 finns inte exakt en gång i %', f;
  end if;
  s := replace(s, g1, n1);
  if (length(s) - length(replace(s, g2, ''))) / length(g2) <> 1 then
    raise exception 'zeus_spärr: 449: textstycke 2 finns inte exakt en gång i %', f;
  end if;
  s := replace(s, g2, n2);
  execute s;
end $selftest449$;

-- ================================================================ 5. självtestet
create function public.zeus_selftest_forslagsprov_klass_449()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  agare constant text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  namn text[] := array[
    '1. klassen: granska bara för en godkänd modell (utan version eller i granskarprovets version); utan godkännande, med fel version eller ej godkänd skriva; okänd leverantör null',
    '2. svepet: ett misslyckat prov i granska hindrar inte ett nytt prov i skriva; ett misslyckat prov i skriva gör det',
    '3. källor och rättigheter: starta och svepet använder 449:s klass; ACL oförändrade; 444:s självtest 6/6'];
  fel text[] := array_fill(null::text, array[3]);
  rulla constant text := 'zeus_selftest_449_rulla';
  x text; m text; p text; pid uuid; r jsonb; tid uuid; t uuid; j int; st record;
begin
  -- En leverantör som står i både granska och skriva och inte har något forslagsprov_fel senaste dygnet.
  select g.provider, g.model into x, m from zeus_routing g
   where g.klass = 'granska' and exists (select 1 from zeus_routing s where s.klass = 'skriva' and s.provider = g.provider)
     and not exists (select 1 from agent_events e where e.event_type = 'forslagsprov_fel' and e.data ->> 'provider' = g.provider
                       and e.created_at > now() - interval '24 hours')
   order by g.ordning limit 1;
  -- 1
  begin
    if x is null then raise exception 'ingen leverantör står i både granska och skriva'; end if;
    delete from zeus_modell_godkannande where klass = 'granska' and provider = x;
    if zeus_forslagsprov_klass_449(x) is distinct from 'skriva' then
      fel[1] := 'utan godkännande: ' || coalesce(zeus_forslagsprov_klass_449(x), 'null');
    end if;
    insert into zeus_modell_godkannande (klass, provider, model, godkand, klarade, totalt, promptversion)
      values ('granska', x, m, true, 1, 1, null);
    if zeus_forslagsprov_klass_449(x) is distinct from 'granska' then
      fel[1] := coalesce(fel[1] || '; ', '') || 'godkänd utan version: ' || coalesce(zeus_forslagsprov_klass_449(x), 'null');
    end if;
    update zeus_modell_godkannande set promptversion = zeus_granskarprov_version(x, m)
     where klass = 'granska' and provider = x and model = m;
    if zeus_forslagsprov_klass_449(x) is distinct from 'granska' then
      fel[1] := coalesce(fel[1] || '; ', '') || 'godkänd i granskarprovets version: ' || coalesce(zeus_forslagsprov_klass_449(x), 'null');
    end if;
    update zeus_modell_godkannande set promptversion = 'fel version 449' where klass = 'granska' and provider = x and model = m;
    if zeus_granskarprov_version(x, m) is distinct from 'fel version 449' and zeus_forslagsprov_klass_449(x) is distinct from 'skriva' then
      fel[1] := coalesce(fel[1] || '; ', '') || 'fel version: ' || coalesce(zeus_forslagsprov_klass_449(x), 'null');
    end if;
    update zeus_modell_godkannande set godkand = false, promptversion = null where klass = 'granska' and provider = x and model = m;
    if zeus_forslagsprov_klass_449(x) is distinct from 'skriva' then
      fel[1] := coalesce(fel[1] || '; ', '') || 'ej godkänd: ' || coalesce(zeus_forslagsprov_klass_449(x), 'null');
    end if;
    if zeus_forslagsprov_klass_449('finns_inte_449') is not null or zeus_forslagsprov_klass_449(null) is not null then
      fel[1] := coalesce(fel[1] || '; ', '') || 'en okänd leverantör fick en klass';
    end if;
    raise exception using message = rulla;
  exception when others then
    if sqlerrm <> rulla then fel[1] := coalesce(fel[1], sqlerrm); end if;
  end;
  -- 2
  begin
    if x is null then raise exception 'ingen leverantör står i både granska och skriva'; end if;
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = '100' where nyckel = 'roller.kr_per_dygn';
    update zeus_installningar set varde = '5' where nyckel = 'uppdrag.standardbudget_sek';
    update zeus_installningar set varde = 'true' where nyckel = 'forslagsprov.pa';
    select id into pid from board_projects where slug = 'project-zeus';
    perform set_config('request.jwt.claims', agare, true);
    if pid is null then
      insert into board_projects (name, thesis, status, phase, next_action, slug)
      values ('Självtest 449', 'Fixtur för självtest 449. Rullas tillbaka.', 'aktiv', 'Bygge', 'Prov för 449.', 'project-zeus')
      returning id into pid;
    else
      update board_projects set status = 'aktiv' where id = pid and status is distinct from 'aktiv';
    end if;
    perform set_config('request.jwt.claims', '', true);
    -- Prov som pågår i drift avbryts och avgörs här (rullas tillbaka), så att fixturens händelser är de senaste.
    update agent_tasks tt set status = 'cancelled'
     where tt.status not in ('completed', 'failed', 'cancelled')
       and tt.id in (select e.task_id from agent_events e where e.event_type = 'forslagsprov_startat');
    for t in select e.task_id from agent_events e where e.event_type = 'forslagsprov_startat' and e.task_id is not null
               and not exists (select 1 from agent_events a where a.task_id = e.task_id
                                 and a.event_type in ('forslagsprov_avgjort', 'forslagsprov_fel')) loop
      perform zeus_forslagsprov_avgor_444(t);
    end loop;
    delete from zeus_modell_godkannande where klass = 'granska' and provider = x;
    for p in select distinct provider from zeus_routing where klass in ('granska', 'skriva') and provider <> x loop
      insert into agent_events (event_type, data)
      values ('forslagsprov_avgjort', jsonb_build_object('provider', p, 'klass', zeus_forslagsprov_klass_449(p),
                                                         'uppdrag', 'completed', 'godkand', false));
    end loop;
    insert into agent_events (event_type, data)
    values ('forslagsprov_avgjort', jsonb_build_object('provider', x, 'klass', 'granska', 'uppdrag', 'failed', 'godkand', false));
    r := zeus_forslagsprov_svep_444();
    select (y ->> 'task_id')::uuid into tid from jsonb_array_elements(r -> 'lagda') y
     where y ->> 'provider' = x and (y ->> 'lagt')::boolean and y ->> 'klass' = 'skriva';
    if tid is null or jsonb_array_length(r -> 'lagda') <> 1 then
      fel[2] := 'ett misslyckat prov i granska hindrade ett nytt prov i skriva: ' || r::text;
    end if;
    update agent_tasks set status = 'failed', completed_at = now() where id = tid;
    r := zeus_forslagsprov_svep_444();
    if exists (select 1 from jsonb_array_elements(r -> 'lagda') y where y ->> 'provider' = x) then
      fel[2] := coalesce(fel[2] || '; ', '') || 'ett misslyckat prov i skriva hindrade inte ett nytt: ' || r::text;
    end if;
    raise exception using message = rulla;
  exception when others then
    if sqlerrm <> rulla then fel[2] := coalesce(fel[2], sqlerrm); end if;
  end;
  perform set_config('request.jwt.claims', '', true);
  -- 3
  begin
    if position('zeus_forslagsprov_klass_449(p_provider)' in pg_get_functiondef('public.zeus_forslagsprov_starta_444(text)'::regprocedure)) = 0
       or position('then ''granska''' in pg_get_functiondef('public.zeus_forslagsprov_starta_444(text)'::regprocedure)) > 0 then
      fel[3] := 'starta väljer inte klassen med 449';
    end if;
    if position('zeus_forslagsprov_klass_449(x.provider)' in pg_get_functiondef('public.zeus_forslagsprov_svep_444()'::regprocedure)) = 0 then
      fel[3] := coalesce(fel[3] || '; ', '') || 'svepet jämför inte med 449:s klass';
    end if;
    if (select coalesce(pr.proacl::text, '') || '|' || pr.prosecdef::text || '|' || coalesce(array_to_string(pr.proconfig, ','), '')
          from pg_proc pr where pr.oid = 'public.zeus_forslagsprov_starta_444(text)'::regprocedure)
       is distinct from '{postgres=X/postgres,service_role=X/postgres}|true|search_path=public, pg_temp' then
      fel[3] := coalesce(fel[3] || '; ', '') || 'zeus_forslagsprov_starta_444 har fel ACL, security eller search_path';
    end if;
    for p in select unnest(array['public.zeus_forslagsprov_svep_444()', 'public.zeus_selftest_forslagsprov_444()',
                                 'public.zeus_forslagsprov_klass_449(text)', 'public.zeus_selftest_forslagsprov_klass_449()']) loop
      if (select coalesce(pp.proacl::text, '') from pg_proc pp where pp.oid = to_regprocedure(p)) is distinct from '{postgres=X/postgres}' then
        fel[3] := coalesce(fel[3] || '; ', '') || p || ' kan köras av en API-roll';
      end if;
    end loop;
    select count(*) filter (where s.ok is true) as gron, count(*) as alla,
           string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true) as roda
      into st from public.zeus_selftest_forslagsprov_444() s;
    if st.alla <> 6 or st.gron <> 6 then
      fel[3] := coalesce(fel[3] || '; ', '') || '444:s självtest ' || st.gron || '/' || st.alla || ': ' || coalesce(st.roda, '');
    end if;
  exception when others then fel[3] := coalesce(fel[3], sqlerrm);
  end;
  for j in 1 .. 3 loop
    test := namn[j]; ok := fel[j] is null; detalj := coalesce(fel[j], 'ok'); return next;
  end loop;
end $$;
revoke all on function public.zeus_selftest_forslagsprov_klass_449() from public, anon, authenticated, service_role;

-- ================================================================ kontroll efteråt: självtestet
do $efter449$
declare
  st record;
begin
  select count(*) filter (where s.ok is true) as gron, count(*) as alla,
         string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true) as roda
    into st from public.zeus_selftest_forslagsprov_klass_449() s;
  if st.alla <> 3 or st.gron <> 3 then
    raise exception 'zeus_spärr: 449: självtestet är inte 3/3 (%/%): %', st.gron, st.alla, coalesce(st.roda, '');
  end if;
end $efter449$;
