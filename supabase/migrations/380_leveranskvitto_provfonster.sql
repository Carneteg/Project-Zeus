-- 380: leveranskvittots besöksfönster har en övre gräns från provets start (uppföljning av 376, byggplanen C3, två låga
-- fynd i granskningen av #1167). 376 ändras inte.
--
-- Fynd 1: 376:s bedömning (zeus_projekt_leveranskvitto_bedom) räknar en besöksrad med markören och kvittots nyckel från
-- prov_start_at (satt när molnet lämnar Vercels klar) till två minuter efter webblasarprov_at. zeus_projekt_webblasarprov_moln
-- kan anropas igen så länge kvittot inte är klart och sätter då webblasarprov_at till now(), så fönstrets övre gräns
-- flyttas fram med varje nytt prov och fönstret växer utan gräns. Ett besök som kommer långt efter Vercels klar kunde då
-- räknas, bara genom att molnet lämnade provet en gång till.
-- Rättningen: den övre gränsen mäts också från prov_start_at. En besöksrad räknas från prov_start_at till
-- least(webblasarprov_at, prov_start_at + 3 minuter) + 2 minuter, alltså aldrig senare än fem minuter efter Vercels klar.
-- Molnet (cloud/projektpr.py, registrera_publicering) lämnar Vercels klar just före provet, provet tar högst 60 sekunder
-- (WEBBLASARE_S) och besöket sparas medan sidan laddas; fem minuter rymmer det med god marginal. Ett nytt prov flyttar
-- inte längre fönstret. Ett nytt fönster börjar bara med ett nytt klar från Vercel (zeus_projekt_publicerad_moln sätter
-- prov_start_at till now() och tömmer provet, som i 376). Valet i stället för att neka ett nytt prov: 376:s självtest
-- (del 6) lämnar tre prov efter samma klar, och det ska vara 10/10 också med 380 (nattpasset kör alla självtester).
--
-- Fynd 2: nollställningen vid ett nytt klar saknade prov. Med undre gränsen tillbaka till kvittots created_at (W2), med
-- provet kvar vid ett nytt klar (W3) och med prov_start_at kvar på sitt gamla värde (W4) var 376:s självtest 10/10. 380:s
-- självtest (del 3) låter klar komma två gånger: ett besök från det första provet räknas inte efter det andra klar, och
-- W2-W4 fälls (tests/db/leveranskvitto_380.sh, mutationerna). W3 och W4 gäller zeus_projekt_publicerad_moln, som 380 inte
-- ändrar; provet visar att dess nollställning bär.
--
-- Ändras: zeus_projekt_leveranskvitto_bedom(uuid) (create or replace, samma signatur, ägare postgres, security definer,
-- search_path public, pg_temp, ingen API-roll kör den). Källan är 376:s ordagrant utom fönstrets övre gräns.
-- Nytt: zeus_selftest_leveranskvitto_380() (4 delar, rullas tillbaka; ingen API-roll kör det), körs också sist i filen.
-- Inga nya tabeller, kolumner, triggrar, rättigheter eller cron. Inga rader ändras.
-- Källkontroll (md5 av pg_get_functiondef i en PG16-kedja, tests/db/selftest.sh):
--   zeus_projekt_leveranskvitto_bedom(uuid)   350b477923b97dd789dc1d9e5b7b7f9b (376) -> 33978c5d522c741bf1e1047f8a2b0a79 (380)
--   zeus_selftest_leveranskvitto_380()        finns inte -> d765ef29a9662b3ea1ea1aa207711db6 (380)
-- Driftordning: kräver 376 (i drift före 380). Advisors väntas bli 26/0/163/1 från 26/0/163/1: ingen ny tabell och
-- ingen ny funktion får EXECUTE åt anon eller authenticated.
-- Självtest: select * from zeus_selftest_leveranskvitto_380(); Prov: tests/db/leveranskvitto_380.sh (slutprov i
-- tests/db/selftest.sh) och tests/test_migration_380.py. Återställning: supabase/rollback/380_leveranskvitto_provfonster.sql.

-- ================================================================ kontroll överst (inget ändras vid ett stopp)
do $kalla380$
declare
  v text;
begin
  if to_regclass('public.zeus_projekt_leveranskvitton') is null
     or to_regprocedure('public.zeus_projekt_publicerad_moln(uuid,text,text,text,text)') is null
     or to_regprocedure('public.zeus_projekt_webblasarprov_moln(uuid,text,boolean,integer,text[])') is null
     or to_regprocedure('public.zeus_projekt_leveranskvitto_prova(uuid)') is null
     or to_regprocedure('public.zeus_selftest_leveranskvitto_376()') is null then
    raise exception 'zeus_spärr: 380 kräver 376 (leveranskvittot). Ingenting ändrat.';
  end if;
  v := md5(pg_get_functiondef(to_regprocedure('public.zeus_projekt_leveranskvitto_bedom(uuid)')));
  -- 380:s egen källa godtas också, så att filen kan köras igen.
  if v is distinct from '350b477923b97dd789dc1d9e5b7b7f9b' and v is distinct from '33978c5d522c741bf1e1047f8a2b0a79' then
    raise exception 'zeus_spärr: 380: zeus_projekt_leveranskvitto_bedom har inte 376:s eller 380:s källa (md5 %). Ingenting ändrat.',
      coalesce(v, 'saknas');
  end if;
  if (select coalesce(p.proacl::text, '') || '|' || pg_get_userbyid(p.proowner) || '|' || p.prosecdef::text
        from pg_proc p where p.oid = to_regprocedure('public.zeus_projekt_leveranskvitto_bedom(uuid)'))
     is distinct from '{postgres=X/postgres}|postgres|true' then
    raise exception 'zeus_spärr: 380: zeus_projekt_leveranskvitto_bedom har inte 376:s ägare, ACL eller security definer. Ingenting ändrat.';
  end if;
  if to_regprocedure('public.zeus_selftest_leveranskvitto_380()') is not null and v = '350b477923b97dd789dc1d9e5b7b7f9b' then
    raise exception 'zeus_spärr: 380: zeus_selftest_leveranskvitto_380 finns redan utan 380:s bedömning. Ingenting ändrat.';
  end if;
end $kalla380$;

-- ================================================================ bedömningen
-- Som 376 utom fönstret för besöksraden: från prov_start_at till least(webblasarprov_at, prov_start_at + 3 minuter)
-- + 2 minuter. Ett nytt prov efter samma klar flyttar inte den övre gränsen förbi fem minuter efter Vercels klar.
create or replace function public.zeus_projekt_leveranskvitto_bedom(p_order uuid)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  k zeus_projekt_leveranskvitton;
  o zeus_byggorder;
  v_url text;
  v_besok bigint;
  v_saknas text[] := '{}';
  v_granskad text;
  v_korning text;
begin
  select * into k from zeus_projekt_leveranskvitton where order_id = p_order for update;
  if k.order_id is null then
    raise exception 'zeus_spärr: ordern har inget leveranskvitto; registrera publiceringen först (376)';
  end if;
  if k.status <> 'klar' then
    select * into o from zeus_byggorder where id = p_order;
    select b.url into v_url from zeus_projektbyggen b where b.project_id = k.project_id;
    select x.id into v_besok from zeus_projekt_besok x
     where x.project_id = k.project_id and x.typ = 'sidvisning'
       and k.prov_start_at is not null and k.webblasarprov_at is not null
       and x.created_at >= k.prov_start_at
       and x.created_at <= least(k.webblasarprov_at, k.prov_start_at + interval '3 minutes') + interval '2 minutes'
       and x.utm ->> 'source' = 'zeus-leveranskvitto' and x.utm ->> 'content' = k.nyckel
     order by x.id limit 1;
    v_granskad := case when o.status = 'godkand' and o.verifierad_sha = o.head_sha then o.verifierad_sha end;
    if k.last_commit is null then v_saknas := array_append(v_saknas, 'last_commit'); end if;
    if o.pr_nummer is null then v_saknas := array_append(v_saknas, 'pr_nummer'); end if;
    if o.head_sha is null then v_saknas := array_append(v_saknas, 'head_sha'); end if;
    if v_granskad is null then v_saknas := array_append(v_saknas, 'granskad_sha'); end if;
    if k.vercel_status is distinct from 'klar' then v_saknas := array_append(v_saknas, 'vercel_status'); end if;
    if k.webblasarprov is null or (k.webblasarprov ->> 'gick') is distinct from 'true'
       or coalesce((k.webblasarprov ->> 'priser')::int, 0) < 1 then
      v_saknas := array_append(v_saknas, 'webblasarprov');
    end if;
    if v_url is null or rtrim(v_url, '/') <> k.adress then v_saknas := array_append(v_saknas, 'projekt_url'); end if;
    if v_besok is null then v_saknas := array_append(v_saknas, 'besoksrad'); end if;
    v_korning := case when k.vercel_status = 'fel' or (k.webblasarprov ->> 'gick') = 'false' then 'fel'
                      when k.webblasarprov is not null then 'gick' else 'pagar' end;
    perform set_config('zeus.leveranskvitto_fn', '1', true);
    update zeus_projekt_leveranskvitton
       set pr_nummer = o.pr_nummer, head_sha = o.head_sha, granskad_sha = v_granskad, projekt_url = v_url,
           besok_id = v_besok, saknas = v_saknas, korning = v_korning,
           status = case when cardinality(v_saknas) = 0 then 'klar' else 'ofullstandig' end,
           klar_at = case when cardinality(v_saknas) = 0 then now() end
     where order_id = p_order
    returning * into k;
    perform set_config('zeus.leveranskvitto_fn', '', true);
  end if;
  return jsonb_build_object('order_id', k.order_id, 'project_id', k.project_id, 'nyckel', k.nyckel,
                            'status', k.status, 'korning', k.korning, 'saknas', to_jsonb(k.saknas),
                            'url_registrerad', k.url_registrerad, 'adress', k.adress,
                            'varden', jsonb_build_object('last_commit', k.last_commit, 'pr_nummer', k.pr_nummer,
                                                         'head_sha', k.head_sha, 'granskad_sha', k.granskad_sha,
                                                         'mergad_sha', k.mergad_sha, 'vercel_status', k.vercel_status,
                                                         'adress', k.adress, 'webblasarprov', k.webblasarprov,
                                                         'projekt_url', k.projekt_url, 'besok_id', k.besok_id),
                            'klar_at', k.klar_at);
end $$;

-- ================================================================ självtestet
create or replace function public.zeus_selftest_leveranskvitto_380()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  agare constant text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  tjanst constant text := '{"role":"service_role"}';
  namn text[] := array[
    '1. rättigheter: bedömningen och självtestet kör ingen API-roll; de tre molnfunktionerna har 376:s ACL',
    '2. fönstret växer inte: ett nytt prov långt efter Vercels klar flyttar inte den övre gränsen; ett besök mer än fem minuter efter klar räknas inte, ett inom fönstret gör kvittot klart',
    '3. klar två gånger: det nya klar tömmer provet och flyttar provets start, och ett besök från det första provet räknas inte efter det; ett besök under det nya provet gör kvittot klart',
    '4. 376:s självtest är 10/10 med 380:s bedömning'];
  fel text[] := array_fill(null::text, array[4]);
  rulla constant text := 'zeus_selftest_380_del';
  ws uuid; pid uuid; ide uuid; plan uuid; o1 uuid; v_slug text; v_adress text;
  sha_head constant text := repeat('a1', 20);
  sha_last constant text := repeat('b2', 20);
  sha_merge constant text := repeat('c3', 20);
  r jsonb; k zeus_projekt_leveranskvitton; v text; j int; nyckel text; b_tidig bigint; b_ratt bigint;
begin
  -- 1
  begin
    for v in select unnest(array['public.zeus_projekt_leveranskvitto_bedom(uuid)', 'public.zeus_selftest_leveranskvitto_380()']) loop
      if (select coalesce(p.proacl::text, '') || '|' || pg_get_userbyid(p.proowner) || '|' || p.prosecdef::text || '|'
                 || coalesce(array_to_string(p.proconfig, ','), '') from pg_proc p where p.oid = to_regprocedure(v))
         is distinct from '{postgres=X/postgres}|postgres|true|search_path=public, pg_temp'
         or has_function_privilege('anon', v, 'execute') or has_function_privilege('authenticated', v, 'execute')
         or has_function_privilege('service_role', v, 'execute') then
        fel[1] := coalesce(fel[1] || '; ', '') || v || ' har fel ägare, ACL, security eller search_path';
      end if;
    end loop;
    for v in select unnest(array['public.zeus_projekt_publicerad_moln(uuid,text,text,text,text)',
                                 'public.zeus_projekt_webblasarprov_moln(uuid,text,boolean,integer,text[])',
                                 'public.zeus_projekt_leveranskvitto_prova(uuid)']) loop
      if (select coalesce(p.proacl::text, '') from pg_proc p where p.oid = to_regprocedure(v))
         is distinct from '{postgres=X/postgres,service_role=X/postgres}'
         or has_function_privilege('anon', v, 'execute') or has_function_privilege('authenticated', v, 'execute') then
        fel[1] := coalesce(fel[1] || '; ', '') || v || ' har inte 376:s ACL';
      end if;
    end loop;
  exception when others then fel[1] := coalesce(fel[1], sqlerrm);
  end;

  -- 2-3: ett eget fixturprojekt med publicera i mandatet, ett projektbygge med adressen och en godkänd order.
  begin
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.leveranskvitto_fn', '', true);
    select id into ws from zeus_workspaces where slug = 'zeus';
    v_slug := 'selftest-lk380-' || left(md5(clock_timestamp()::text || random()::text), 6);
    v_adress := 'https://zeus-' || v_slug || '.vercel.app';
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status, phase, next_action, slug)
    values ('Självtest 380', 'Fixtur för självtest 380. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 380.', v_slug)
    returning id into pid;
    perform set_config('request.jwt.claims', '', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values (ws, 'Självtest 380', '{"sammanfattning":"Fixtur för självtest 380."}'::jsonb, 'tobias', 'godkand', pid)
    returning id into ide;
    -- Byggbudget 0: 081:s följd (projektbygge, uppdrag) startar inte; projektbygget läggs här.
    insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla)
    values (pid, ide, 0, 0, 0, '{publicera}', 'Fixtur för självtest 380.', 'import');
    insert into zeus_projektbyggen (project_id, slug) values (pid, v_slug);
    perform set_config('zeus.projekt_fn', '1', true);
    update zeus_projektbyggen set url = v_adress, publicerad_at = now() - interval '30 minutes' where project_id = pid;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering)
    values (pid, 1, '[{"nr":1,"titel":"Del 1","mal":"Fixtur för 380","klart_nar":["x"],"sokvagar":["index.html"],"budget_sek":10}]'::jsonb,
            10, repeat('d', 64), 'forslag', 'Fixtur för självtest 380.') returning id into plan;
    insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status, head_sha, pr_nummer)
    values (plan, pid, 1, 'Del 1', 'Fixtur för självtest 380.', array['x'], array['index.html'], 10, 'granskas', sha_head, 7)
    returning id into o1;
    update zeus_byggorder set status = 'godkand', uppdaterad_at = now() where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    if (select (status, verifierad_sha) is distinct from ('godkand'::text, sha_head) from zeus_byggorder where id = o1) then
      raise exception 'fixturens order är inte godkänd med verifierad_sha = head';
    end if;
    nyckel := 'lk-' || left(md5(clock_timestamp()::text || random()::text), 16);

    -- 2: Vercels klar för tio minuter sedan, ett första prov utan priser en minut senare, och nu ett prov till.
    begin
      perform set_config('zeus.leveranskvitto_fn', '1', true);
      insert into zeus_projekt_leveranskvitton (order_id, project_id, nyckel, last_commit, mergad_sha, vercel_status, adress,
                                                webblasarprov, webblasarprov_at, prov_start_at, created_at, uppdaterad_at)
      values (o1, pid, nyckel, sha_last, sha_merge, 'klar', v_adress,
              '{"gick": true, "priser": 0, "exempel": []}'::jsonb, now() - interval '9 minutes',
              now() - interval '10 minutes', now() - interval '20 minutes', now() - interval '9 minutes');
      perform set_config('zeus.leveranskvitto_fn', '', true);
      -- Rätt markör och nyckel, men nio och fem och en halv minut efter Vercels klar: utanför fönstret (med 376:s
      -- bedömning räknades det första, eftersom det nya provet flyttade den övre gränsen till två minuter efter nu).
      perform set_config('zeus.besok_fn', '1', true);
      insert into zeus_projekt_besok (project_id, typ, sokvag, utm, besokare, created_at)
      values (pid, 'sidvisning', '/', jsonb_build_object('source', 'zeus-leveranskvitto', 'content', nyckel), repeat('1', 64),
              now() - interval '1 minute'),
             (pid, 'sidvisning', '/', jsonb_build_object('source', 'zeus-leveranskvitto', 'content', nyckel), repeat('2', 64),
              now() - interval '4 minutes 30 seconds');
      perform set_config('zeus.besok_fn', '', true);
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_projekt_webblasarprov_moln(o1, v_adress, true, 24, array['31,5 öre']);
      r := zeus_projekt_webblasarprov_moln(o1, v_adress, true, 24, array['31,5 öre']);
      r := zeus_projekt_leveranskvitto_prova(o1);
      perform set_config('request.jwt.claims', '', true);
      if r ->> 'status' <> 'ofullstandig' or r -> 'saknas' <> '["besoksrad"]'::jsonb or r #>> '{varden,besok_id}' is not null then
        fel[2] := 'ett besök mer än fem minuter efter Vercels klar räknades: ' || r::text;
      end if;
      -- Fyra minuter efter Vercels klar: inom fönstret.
      perform set_config('zeus.besok_fn', '1', true);
      insert into zeus_projekt_besok (project_id, typ, sokvag, utm, besokare, created_at)
      values (pid, 'sidvisning', '/', jsonb_build_object('source', 'zeus-leveranskvitto', 'content', nyckel), repeat('3', 64),
              now() - interval '6 minutes')
      returning id into b_ratt;
      perform set_config('zeus.besok_fn', '', true);
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_projekt_leveranskvitto_prova(o1);
      perform set_config('request.jwt.claims', '', true);
      if r ->> 'status' <> 'klar' or (r #>> '{varden,besok_id}')::bigint is distinct from b_ratt then
        fel[2] := coalesce(fel[2] || '; ', '') || 'ett besök inom fönstret räknades inte: ' || r::text;
      end if;
      raise exception '%', rulla;
    exception when others then
      if sqlerrm <> rulla then fel[2] := coalesce(fel[2], sqlerrm); end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.besok_fn', '', true);
    perform set_config('zeus.leveranskvitto_fn', '', true);

    -- 3: kvittot skapades för tjugo minuter sedan, Vercels klar kom för tio minuter sedan och provet gick en minut senare.
    begin
      perform set_config('zeus.leveranskvitto_fn', '1', true);
      insert into zeus_projekt_leveranskvitton (order_id, project_id, nyckel, last_commit, mergad_sha, vercel_status, adress,
                                                webblasarprov, webblasarprov_at, prov_start_at, created_at, uppdaterad_at)
      values (o1, pid, nyckel, sha_last, sha_merge, 'klar', v_adress,
              '{"gick": true, "priser": 24, "exempel": ["31,5 öre"]}'::jsonb, now() - interval '9 minutes',
              now() - interval '10 minutes', now() - interval '20 minutes', now() - interval '9 minutes');
      perform set_config('zeus.leveranskvitto_fn', '', true);
      -- Ett besök under det första provet.
      perform set_config('zeus.besok_fn', '1', true);
      insert into zeus_projekt_besok (project_id, typ, sokvag, utm, besokare, created_at)
      values (pid, 'sidvisning', '/', jsonb_build_object('source', 'zeus-leveranskvitto', 'content', nyckel), repeat('4', 64),
              now() - interval '9 minutes 30 seconds')
      returning id into b_tidig;
      perform set_config('zeus.besok_fn', '', true);
      -- Fixturens kontroll: före det nya klar räknas besöket (rullas tillbaka).
      begin
        perform set_config('request.jwt.claims', tjanst, true);
        r := zeus_projekt_leveranskvitto_prova(o1);
        perform set_config('request.jwt.claims', '', true);
        if r ->> 'status' <> 'klar' or (r #>> '{varden,besok_id}')::bigint is distinct from b_tidig then
          fel[3] := 'fixturen: besöket under det första provet räknades inte före det nya klar: ' || r::text;
        end if;
        raise exception '%', rulla;
      exception when others then
        if sqlerrm <> rulla then fel[3] := coalesce(fel[3], 'fixturen: ' || sqlerrm); end if;
      end;
      -- Vercel lämnar klar en gång till (samma merge-commit).
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_projekt_publicerad_moln(o1, sha_last, sha_merge, 'klar', v_adress);
      perform set_config('request.jwt.claims', '', true);
      select * into k from zeus_projekt_leveranskvitton where order_id = o1;
      if k.prov_start_at is distinct from now() then
        fel[3] := coalesce(fel[3] || '; ', '') || 'prov_start_at flyttades inte till det nya klar: ' || coalesce(k.prov_start_at::text, 'null');
      end if;
      if k.webblasarprov is not null or k.webblasarprov_at is not null or k.korning <> 'pagar'
         or k.saknas <> array['webblasarprov', 'besoksrad'] or r ->> 'status' <> 'ofullstandig' then
        fel[3] := coalesce(fel[3] || '; ', '') || 'det första provet står kvar efter det nya klar: ' || r::text;
      end if;
      -- Det nya provet: besöket från det första provet räknas inte.
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_projekt_webblasarprov_moln(o1, v_adress, true, 24, array['31,5 öre']);
      r := zeus_projekt_leveranskvitto_prova(o1);
      perform set_config('request.jwt.claims', '', true);
      if r ->> 'status' <> 'ofullstandig' or r -> 'saknas' <> '["besoksrad"]'::jsonb or r #>> '{varden,besok_id}' is not null then
        fel[3] := coalesce(fel[3] || '; ', '') || 'ett besök från det första provet räknades efter det nya klar: ' || r::text;
      end if;
      -- Ett besök under det nya provet gör kvittot klart.
      perform set_config('zeus.besok_fn', '1', true);
      insert into zeus_projekt_besok (project_id, typ, sokvag, utm, besokare)
      values (pid, 'sidvisning', '/', jsonb_build_object('source', 'zeus-leveranskvitto', 'content', nyckel), repeat('5', 64))
      returning id into b_ratt;
      perform set_config('zeus.besok_fn', '', true);
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_projekt_leveranskvitto_prova(o1);
      perform set_config('request.jwt.claims', '', true);
      if r ->> 'status' <> 'klar' or (r #>> '{varden,besok_id}')::bigint is distinct from b_ratt then
        fel[3] := coalesce(fel[3] || '; ', '') || 'ett besök under det nya provet räknades inte: ' || r::text;
      end if;
      raise exception '%', rulla;
    exception when others then
      if sqlerrm <> rulla then fel[3] := coalesce(fel[3], sqlerrm); end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.besok_fn', '', true);
    perform set_config('zeus.leveranskvitto_fn', '', true);
    raise exception '%', rulla;
  exception when others then
    if sqlerrm <> rulla then
      for j in 2 .. 3 loop fel[j] := coalesce(fel[j], 'fixturen: ' || sqlerrm); end loop;
    end if;
  end;
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.byggorder_fn', '', true);
  perform set_config('zeus.projekt_fn', '', true);
  perform set_config('zeus.besok_fn', '', true);
  perform set_config('zeus.leveranskvitto_fn', '', true);

  -- 4
  begin
    select string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true),
           count(*) filter (where s.ok is true)::int
      into v, j from public.zeus_selftest_leveranskvitto_376() s;
    if j is distinct from 10 or v is not null then
      fel[4] := '376:s självtest är ' || coalesce(j, 0) || '/10: ' || coalesce(v, '');
    end if;
  exception when others then fel[4] := coalesce(fel[4], sqlerrm);
  end;
  perform set_config('request.jwt.claims', '', true);

  for j in 1 .. 4 loop
    test := namn[j]; ok := fel[j] is null; detalj := coalesce(fel[j], 'ok'); return next;
  end loop;
end $$;

-- ================================================================ rättigheter
revoke all on function public.zeus_projekt_leveranskvitto_bedom(uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_selftest_leveranskvitto_380() from public, anon, authenticated, service_role;

-- ================================================================ kontroll efteråt: källor, rättigheter och självtestet
do $efter380$
declare
  r record;
  st record;
begin
  for r in select * from (values
      ('public.zeus_projekt_leveranskvitto_bedom(uuid)', '33978c5d522c741bf1e1047f8a2b0a79'),
      ('public.zeus_selftest_leveranskvitto_380()', 'd765ef29a9662b3ea1ea1aa207711db6')) x(fn, efter) loop
    if not exists (select 1 from pg_proc p where p.oid = to_regprocedure(r.fn)
                     and md5(pg_get_functiondef(p.oid)) = r.efter and p.prosecdef
                     and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = '{postgres=X/postgres}'
                     and p.proconfig = array['search_path=public, pg_temp']) then
      raise exception 'zeus_spärr: 380: % har inte 380:s källa, ägare, ACL och search_path (md5 %)', r.fn,
        coalesce(md5(pg_get_functiondef(to_regprocedure(r.fn))), 'saknas');
    end if;
  end loop;
  select count(*) filter (where s.ok is true) as gron, count(*) as alla,
         string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true) as roda
    into st from public.zeus_selftest_leveranskvitto_380() s;
  if st.alla <> 4 or st.gron <> 4 then
    raise exception 'zeus_spärr: 380: självtestet är inte 4/4 (%/%): %', st.gron, st.alla, coalesce(st.roda, '');
  end if;
end $efter380$;
