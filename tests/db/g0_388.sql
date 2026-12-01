-- 388: G0, intaget och statusen (B13, B15, B10). Körs av tests/db/g0_388.sh på en kastbar driftlik databas med 385 och
-- 388 installerade. Allt rullas tillbaka. Fixturen går genom de riktiga funktionerna: zeus_ide_underlag_skicka (ägaren,
-- med och utan begärande-ID), leveranskvittots tabell (med 376:s flagga, som bedömningen) och zeus_steg_auto (Zeus).
\set ON_ERROR_STOP on
begin;
select set_config('request.jwt.claims', '', true);
select set_config('zeus.moln_dispatch_av', '1', true) as dispatch_av \gset
update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
update zeus_installningar set varde = '20' where nyckel = 'ide.underlag_per_dygn';
update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');

create function pg_temp.ok388(villkor boolean, vad text) returns void language plpgsql as $$
begin
  if villkor is not true then raise exception '388 FEL: %', vad; end if;
  raise notice '388 OK: %', vad;
end $$;

-- En fil i lagringen: samma etag och storlek betyder samma innehåll. Ägaren är sub i ägarens jwt.
create function pg_temp.fil388(p_etag text, p_agare uuid default '00000000-0000-0000-0000-000000000000') returns text
language plpgsql as $$
declare
  sokvag text := gen_random_uuid() || '/egen_ide.txt';
begin
  insert into storage.objects (bucket_id, name, owner, metadata)
  values ('zeus-ideunderlag', sokvag, p_agare,
          jsonb_build_object('eTag', '"' || p_etag || '"', 'size', 100, 'mimetype', 'text/plain'));
  return sokvag;
end $$;

-- Ägaren skickar (Kommandobryggan → Idéer → Ny idé), med eller utan begärande-ID.
create function pg_temp.skicka388(p_sokvag text, p_begaran uuid default null) returns jsonb language plpgsql as $$
declare
  svar jsonb;
begin
  perform set_config('request.jwt.claims',
    '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
  if p_begaran is null then
    svar := zeus_ide_underlag_skicka(p_sokvag, null);
  else
    svar := zeus_ide_underlag_skicka(p_sokvag, null, p_begaran);
  end if;
  perform set_config('request.jwt.claims', '', true);
  return svar;
end $$;

create function pg_temp.nekad388(p_sokvag text, p_begaran uuid default null) returns text language plpgsql as $$
begin
  perform pg_temp.skicka388(p_sokvag, p_begaran);
  return null;
exception when others then
  perform set_config('request.jwt.claims', '', true);
  return sqlerrm;
end $$;

-- Flyttar ett underlag bakåt i tiden (bara provet; underlagets spärr tillåter inte det).
create function pg_temp.aldra388(p_underlag uuid) returns void language plpgsql as $$
begin
  perform set_config('session_replication_role', 'replica', true);
  update zeus_ide_underlag set created_at = now() - interval '11 minutes' where id = p_underlag;
  perform set_config('session_replication_role', 'origin', true);
end $$;

-- ================================================================ B13: dubbletter i idéintaget
do $b13$
declare
  e1 constant text := 'f2ceeba106e13b97c8d58a944ab8a09e';
  s1 jsonb; s2 jsonb; s3 jsonb; s4 jsonb;
  n_underlag int := (select count(*) from zeus_ide_underlag);
  n_uppdrag int := (select count(*) from agent_tasks where goal ~ '\[IDÉUNDERLAG\]');
  beg uuid := gen_random_uuid();
  v text;
  u uuid;
begin
  -- 1. G0:s fall: samma mening två gånger med olika filvägar, 20 sekunder isär.
  s1 := pg_temp.skicka388(pg_temp.fil388(e1));
  s2 := pg_temp.skicka388(pg_temp.fil388(e1));
  perform pg_temp.ok388(s2 ->> 'underlag_id' = s1 ->> 'underlag_id' and s2 ->> 'task_id' = s1 ->> 'task_id'
      and (s2 ->> 'aterbrukad')::boolean and s1 ->> 'aterbrukad' is null and s2 ->> 'status' = 'vantar',
    'samma ägare och samma innehåll med en annan filväg ger samma underlag och uppdrag (aterbrukad)');
  perform pg_temp.ok388((select count(*) from zeus_ide_underlag) = n_underlag + 1
      and (select count(*) from agent_tasks where goal ~ '\[IDÉUNDERLAG\]') = n_uppdrag + 1,
    'bara ett underlag och ett uppdrag för två likadana uppladdningar');
  -- 2. Annat innehåll, eller samma innehåll från en annan ägare, är ett nytt underlag.
  s3 := pg_temp.skicka388(pg_temp.fil388('0123456789abcdef0123456789abcdef'));
  s4 := pg_temp.skicka388(pg_temp.fil388(e1, gen_random_uuid()));
  perform pg_temp.ok388(s3 ->> 'underlag_id' <> s1 ->> 'underlag_id' and s3 ->> 'aterbrukad' is null
      and s4 ->> 'underlag_id' <> s1 ->> 'underlag_id' and s4 ->> 'aterbrukad' is null,
    'annat innehåll eller en annan ägare ger ett nytt underlag');
  -- 3. Samma filväg nekas som förut.
  v := pg_temp.nekad388((select sokvag from zeus_ide_underlag where id = (s1 ->> 'underlag_id')::uuid));
  perform pg_temp.ok388(v like 'zeus_spärr: filen är redan lämnad%', 'samma filväg nekas som förut: ' || coalesce(v, 'godtogs'));
  -- 4. Efter tio minuter: väntande underlag med pågående uppdrag ges tillbaka; ett misslyckat uppdrag inte.
  perform pg_temp.aldra388((s1 ->> 'underlag_id')::uuid);
  s2 := pg_temp.skicka388(pg_temp.fil388(e1));
  perform pg_temp.ok388(s2 ->> 'underlag_id' = s1 ->> 'underlag_id',
    'ett äldre underlag som väntar på ett pågående uppdrag ges tillbaka');
  update agent_tasks set status = 'failed' where id = (s1 ->> 'task_id')::uuid;
  s2 := pg_temp.skicka388(pg_temp.fil388(e1));
  perform pg_temp.ok388(s2 ->> 'underlag_id' <> s1 ->> 'underlag_id' and s2 ->> 'aterbrukad' is null,
    'efter ett misslyckat uppdrag och tio minuter blir samma innehåll ett nytt underlag');
  -- 5. Inom tio minuter: ett underlag med pågående uppdrag ges tillbaka med sitt utfall och sin filväg; ett med avslutat
  --    eller misslyckat uppdrag aldrig; ett arkiverat aldrig.
  perform set_config('zeus.ideunderlag_fn', '1', true);
  update zeus_ide_underlag set status = 'ofullstandigt', saknas = array['problem'] where id = (s2 ->> 'underlag_id')::uuid;
  perform set_config('zeus.ideunderlag_fn', '', true);
  s3 := pg_temp.skicka388(pg_temp.fil388(e1));
  perform pg_temp.ok388(s3 ->> 'underlag_id' = s2 ->> 'underlag_id' and s3 ->> 'status' = 'ofullstandigt'
      and (s3 ->> 'aterbrukad')::boolean
      and s3 ->> 'sokvag' = (select sokvag from zeus_ide_underlag where id = (s2 ->> 'underlag_id')::uuid),
    'inom tio minuter, med pågående uppdrag, ges underlaget tillbaka med sitt utfall och sin filväg');
  foreach v in array array['completed', 'failed'] loop
    update agent_tasks set status = v where id = (s2 ->> 'task_id')::uuid;
    s3 := pg_temp.skicka388(pg_temp.fil388(e1));
    perform pg_temp.ok388(s3 ->> 'underlag_id' <> s2 ->> 'underlag_id' and s3 ->> 'aterbrukad' is null,
      'inom tio minuter ges ett underlag med uppdraget ' || v || ' inte tillbaka');
    perform set_config('session_replication_role', 'replica', true);
    update zeus_ide_underlag set arkiverad_at = now() where id = (s3 ->> 'underlag_id')::uuid;  -- nästa varv utan s3
    perform set_config('session_replication_role', 'origin', true);
  end loop;
  s3 := pg_temp.skicka388(pg_temp.fil388(e1));
  perform pg_temp.ok388(s3 ->> 'aterbrukad' is null
      and not exists (select 1 from zeus_ide_underlag where id = (s3 ->> 'underlag_id')::uuid and arkiverad_at is not null),
    'ett arkiverat underlag ges inte tillbaka');
  -- 6. Taket: en dubblett nekas inte av taket, den ges tillbaka.
  update zeus_installningar set varde = '0' where nyckel = 'ide.underlag_per_dygn';
  s4 := pg_temp.skicka388(pg_temp.fil388(e1));
  v := pg_temp.nekad388(pg_temp.fil388('fedcba9876543210fedcba9876543210'));
  perform pg_temp.ok388(s4 ->> 'underlag_id' = s3 ->> 'underlag_id' and v like 'zeus_spärr: dygnets tak%',
    'vid taket ges en dubblett tillbaka och ett nytt innehåll nekas: ' || coalesce(v, 'godtogs'));
  update zeus_installningar set varde = '20' where nyckel = 'ide.underlag_per_dygn';
  -- 7. Begärande-ID: samma ID ger samma underlag, också med en ny fil med annat innehåll eller samma filväg.
  s1 := pg_temp.skicka388(pg_temp.fil388('11111111111111111111111111111111'), beg);
  s2 := pg_temp.skicka388(pg_temp.fil388('22222222222222222222222222222222'), beg);
  s3 := pg_temp.skicka388((select sokvag from zeus_ide_underlag where id = (s1 ->> 'underlag_id')::uuid), beg);
  perform pg_temp.ok388(s3 ->> 'sokvag' = (select sokvag from zeus_ide_underlag where id = (s1 ->> 'underlag_id')::uuid)
      and s2 ->> 'sokvag' = s3 ->> 'sokvag',
    'omsändningen med samma filväg får tillbaka samma sokvag (klienten tar då inte bort filen)');
  perform pg_temp.ok388(s1 ->> 'aterbrukad' is null and s2 ->> 'underlag_id' = s1 ->> 'underlag_id'
      and s3 ->> 'underlag_id' = s1 ->> 'underlag_id' and (s2 ->> 'aterbrukad')::boolean and (s3 ->> 'aterbrukad')::boolean
      and (select begaran_id from zeus_ide_underlag where id = (s1 ->> 'underlag_id')::uuid) = beg,
    'samma begärande-ID ger samma underlag, också vid en omsändning med samma filväg');
  perform pg_temp.ok388(coalesce(current_setting('zeus.ide_underlag_begaran', true), '') = '',
    'begärande-ID:t står inte kvar i transaktionen efter anropet');
  s4 := pg_temp.skicka388(pg_temp.fil388('33333333333333333333333333333333'), gen_random_uuid());
  perform pg_temp.ok388(s4 ->> 'underlag_id' <> s1 ->> 'underlag_id' and s4 ->> 'aterbrukad' is null,
    'ett nytt begärande-ID med nytt innehåll ger ett nytt underlag');
  -- 8. Bara ägaren, också med begärande-ID; anon kan inte anropa.
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"annan@example.com","sub":"11111111-1111-1111-1111-111111111111"}', true);
  begin
    perform zeus_ide_underlag_skicka(pg_temp.fil388('44444444444444444444444444444444'), null, beg);
    v := 'godtogs';
  exception when others then v := sqlerrm;
  end;
  perform set_config('request.jwt.claims', '', true);
  perform pg_temp.ok388(v like 'zeus_spärr: bara ägaren lämnar ett underlag%', 'en annan inloggad nekas, också med ett känt begärande-ID: ' || v);
  perform pg_temp.ok388(not has_function_privilege('anon', 'public.zeus_ide_underlag_skicka(text,text,uuid)', 'execute'),
    'anon kan inte anropa intaget');
end
$b13$;

-- ================================================================ B15 och B10: projektbygget och steget till Bygge
do $b15$
declare
  agare constant text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  tjanst constant text := '{"role":"service_role"}';
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  v_slug text := 'selftest-g0388-' || left(md5(clock_timestamp()::text), 6);
  pid uuid; pid2 uuid; ide uuid; plan uuid; plan_gammal uuid; plan2 uuid;
  o uuid[] := '{}'; o_gammal uuid; o_ny uuid;
  besok bigint;
  r jsonb;
  provstart timestamptz;
  provnyckel text;
  b zeus_projektbyggen;
  fragor int;
begin
  perform set_config('request.jwt.claims', agare, true);
  insert into board_projects (name, thesis, status, phase, next_action, slug)
  values ('Självtest 388', 'Fixtur för 388. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 388.', v_slug) returning id into pid;
  insert into board_projects (name, thesis, status, phase, next_action, slug)
  values ('Självtest 388 b', 'Fixtur för 388. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 388.', v_slug || 'b') returning id into pid2;
  perform set_config('request.jwt.claims', '', true);
  insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
  values (ws, 'Självtest 388', '{"sammanfattning":"Fixtur för 388."}'::jsonb, 'tobias', 'godkand', pid) returning id into ide;
  insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla)
  values (pid, ide, 0, 0, 0, '{publicera}', 'Fixtur för 388.', 'import');
  perform set_config('zeus.projekt_fn', '1', true);
  insert into zeus_projektbyggen (project_id, slug) values (pid, v_slug), (pid2, v_slug || 'b');
  perform set_config('zeus.projekt_fn', '', true);
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering)
  values (pid, 1, '[{"nr":1},{"nr":2}]'::jsonb, 20, repeat('c', 64), 'ersatt', 'Äldre plan, fixtur för 388.') returning id into plan_gammal;
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering)
  values (pid, 2, '[{"nr":1,"klart_nar":["x"]},{"nr":2,"klart_nar":["x"]}]'::jsonb, 20, repeat('d', 64), 'forslag', 'Fixtur för 388.')
  returning id into plan;
  update zeus_byggplaner set status = 'godkand', beslutad_at = now() where id = plan;
  insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status, head_sha, pr_nummer)
  values (plan_gammal, pid, 1, 'Gammal del 1', 'Fixtur för 388 (äldre plan).', array['x'], array['index.html'], 10, 'granskas', repeat('b0', 20), 1)
  returning id into o_gammal;
  update zeus_byggorder set status = 'godkand' where id = o_gammal;
  for i in 1 .. 2 loop
    insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status, head_sha, pr_nummer)
    values (plan, pid, i, 'Del ' || i, 'Fixtur för korsprov 387×388.',
      case when i = 2 then array['WEBBPROV: matt | tal | cm'] else array['x'] end,
      array['index.html'], 10, 'granskas', repeat('a' || i, 20), 10 + i)
    returning id into o_ny;
    o := o || o_ny;
    update zeus_byggorder set status = 'godkand' where id = o_ny;
  end loop;
  perform set_config('zeus.byggorder_fn', '', true);
  perform set_config('zeus.besok_fn', '1', true);
  insert into zeus_projekt_besok (project_id, typ, sokvag, besokare) values (pid, 'sidvisning', '/', repeat('f', 64)) returning id into besok;
  perform set_config('zeus.besok_fn', '', true);
  -- Kvittona skrivs som 376:s funktioner skriver dem (flaggan zeus.leveranskvitto_fn): ofullständigt, sedan klart.
  perform set_config('zeus.leveranskvitto_fn', '1', true);
  insert into zeus_projekt_leveranskvitton (order_id, project_id, nyckel, mergad_sha, adress)
  select x.id, pid, 'lk-' || left(md5(x.id::text), 16), repeat(case y.n when 0 then '9' else y.n::text end, 40),
         'https://zeus-' || v_slug || '.vercel.app'
    from unnest(array[o_gammal] || o) with ordinality as x(id, n0) cross join lateral (select (x.n0 - 1)::int as n) y;
  perform set_config('zeus.leveranskvitto_fn', '', true);

  -- 1. Kvittot för en del i en äldre plan ändrar inte projektbygget.
  perform set_config('zeus.leveranskvitto_fn', '1', true);
  update zeus_projekt_leveranskvitton
     set last_commit = repeat('e', 40), pr_nummer = 1, head_sha = repeat('b0', 20), granskad_sha = repeat('b0', 20),
         vercel_status = 'klar', webblasarprov = '{"gick": true, "priser": 1}', projekt_url = 'https://zeus-' || v_slug || '.vercel.app',
         besok_id = besok, korning = 'gick', saknas = '{}', status = 'klar', klar_at = now() - interval '2 hours'
   where order_id = o_gammal;
  perform set_config('zeus.leveranskvitto_fn', '', true);
  perform pg_temp.ok388((select status from zeus_projektbyggen where project_id = pid) = 'vantar',
    'ett klart kvitto i en äldre plan ändrar inte projektbygget');
  -- 2. Del 1 av 2 klar: projektbygget väntar.
  perform set_config('zeus.leveranskvitto_fn', '1', true);
  update zeus_projekt_leveranskvitton
     set last_commit = repeat('e', 40), pr_nummer = 11, head_sha = repeat('a1', 20), granskad_sha = repeat('a1', 20),
         vercel_status = 'klar', webblasarprov = '{"gick": true, "priser": 1}', projekt_url = 'https://zeus-' || v_slug || '.vercel.app',
         besok_id = besok, korning = 'gick', saknas = '{}', status = 'klar', klar_at = now() - interval '1 hour'
   where order_id = o[1];
  perform set_config('zeus.leveranskvitto_fn', '', true);
  perform pg_temp.ok388((select status = 'vantar' and senaste_commit is null and klar_at is null from zeus_projektbyggen where project_id = pid),
    'en av två delar klar: projektbygget väntar');
  -- Sista delen går via 387:s riktiga publicerings-, webbläsarprovs- och kvittofunktioner.
  perform set_config('request.jwt.claims', tjanst, true);
  r := zeus_projekt_publicerad_moln(o[2], repeat('1', 40), repeat('2', 40), 'klar',
    'https://zeus-' || v_slug || '.vercel.app');
  provstart := (r ->> 'prov_start_at')::timestamptz;
  provnyckel := r ->> 'nyckel';
  r := zeus_projekt_webblasarprov_funktion_moln(o[2], 'https://zeus-' || v_slug || '.vercel.app',
    repeat('2', 40), provstart, true, '{"matt":"42 cm"}'::jsonb);
  perform pg_temp.ok388(r ->> 'status' = 'ofullstandig' and r -> 'saknas' = '["besoksrad"]'::jsonb,
    '387:s godkända mått väntar på riktig besöksrad utan att stänga bygget');
  perform pg_temp.ok388((select status from zeus_projektbyggen where project_id = pid) = 'vantar',
    '388 stänger inte bygget innan funktionskvittot har en besöksrad');
  perform set_config('zeus.besok_fn', '1', true);
  insert into zeus_projekt_besok (project_id, typ, sokvag, utm, besokare, created_at)
  values (pid, 'sidvisning', '/', jsonb_build_object('source', 'zeus-leveranskvitto', 'content', provnyckel),
    repeat('a', 64), clock_timestamp());
  perform set_config('zeus.besok_fn', '', true);
  r := zeus_projekt_leveranskvitto_prova(o[2]);
  perform set_config('request.jwt.claims', '', true);
  perform pg_temp.ok388(r ->> 'status' = 'klar' and r #> '{varden,webblasarprov,funktion,utslag}' = '{"matt":true}'::jsonb
      and not (r #> '{varden,webblasarprov}' ? 'priser'),
    '387 kvitterar 42 cm utan pris och 388 behandlar den sista delen');
  select * into b from zeus_projektbyggen where project_id = pid;
  perform pg_temp.ok388(b.status = 'klar' and b.senaste_commit = repeat('2', 40)
      and b.klar_at = (select klar_at from zeus_projekt_leveranskvitton where order_id = o[2])
      and b.sammanfattning like 'Leveranskvitton klara för alla 2 delar i byggplan v2 (388)%'
      and exists (select 1 from agent_events where event_type = 'projektbygge_klar' and data ->> 'project_id' = pid::text),
    'alla delar i den aktiva planen klara: projektbygget klart med sista merge-commit och klardatum');
  perform pg_temp.ok388((select status from zeus_projekt_leveranskvitton where order_id = o[2]) = 'klar'
      and not exists (select 1 from agent_events where event_type = 'projektbygge388_fel'),
    'kvittot står kvar som klart och inget fel loggades');
  -- 4. Ett projekt utan aktiv plan: inget ändras, inget fel.
  perform pg_temp.ok388(zeus_projektbygge_klar_388(o_gammal) is false
      and (select status from zeus_projektbyggen where project_id = pid2) = 'vantar',
    'utan aktiv plan eller utan klart kvitto ändras inget projektbygge');

  -- 5. B10: Zeus höjer själv Validering -> Bygge (loggat, utan fråga). Lansering är fortfarande en fråga.
  fragor := (select count(*) from zeus_agarbeslut);
  perform set_config('request.jwt.claims', tjanst, true);
  r := zeus_steg_auto(pid);
  perform set_config('request.jwt.claims', '', true);
  perform pg_temp.ok388(r ->> 'status' = 'hojd' and (select phase from board_projects where id = pid) = 'Bygge'
      and exists (select 1 from zeus_sjalvandring where vad = 'fas' and project_id = pid and fran = 'Validering' and till = 'Bygge')
      and (select count(*) from zeus_agarbeslut) = fragor and not exists (select 1 from zeus_steg_begaran where project_id = pid),
    'giltigt projekt med godkänd plan: Zeus höjer Validering -> Bygge utan ägarfråga: ' || r::text);
  perform set_config('request.jwt.claims', tjanst, true);
  r := zeus_steg_auto(pid);
  perform set_config('request.jwt.claims', '', true);
  perform pg_temp.ok388(r ->> 'status' = 'fraga' and (select phase from board_projects where id = pid) = 'Bygge'
      and exists (select 1 from zeus_steg_begaran s join zeus_agarbeslut a on a.id = s.agarbeslut_id
                   where s.project_id = pid and s.till_steg = 3 and a.status = 'vantar' and a.fragat_av = 'fasgrind')
      and not exists (select 1 from zeus_sjalvandring where vad = 'fas' and project_id = pid and till = 'Lansering'),
    'Bygge -> Lansering är fortfarande en fråga till ägaren: ' || r::text);
  -- Ägaren kan ångra Zeus steg till Bygge, och Zeus tar inte om det.
  perform set_config('request.jwt.claims', agare, true);
  perform zeus_sjalvandring_angra((select id from zeus_sjalvandring where vad = 'fas' and project_id = pid and till = 'Bygge'));
  perform set_config('request.jwt.claims', '', true);
  update zeus_agarbeslut a set status = 'inaktuell', verkstalld_at = now(), resultat = 'Prov 388.'
    from zeus_steg_begaran s where s.agarbeslut_id = a.id and s.project_id = pid;
  perform set_config('request.jwt.claims', tjanst, true);
  r := zeus_steg_auto(pid);
  perform set_config('request.jwt.claims', '', true);
  perform pg_temp.ok388((select phase from board_projects where id = pid) = 'Validering' and r ->> 'status' = 'angrad',
    'ägaren kan ångra steget till Bygge, och Zeus tar inte om det: ' || r::text);

  -- 6. 262:s vakt fas_fast med zeus_steg_auto_max() = 2: ett Validering-projekt med godkänd plan räknas bara när grinden
  --    är grön och ingen begäran är öppen. Ett rött krav (som rökprovets sandlåda) eller en fråga med svaret ja håller inte
  --    ett incidentärende öppet.
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering)
  values (pid2, 1, '[{"nr":1}]'::jsonb, 10, repeat('e', 64), 'forslag', 'Fixtur för 388 (fas_fast).');
  update zeus_byggplaner set status = 'godkand', beslutad_at = now() - interval '1 day' where project_id = pid2;
  perform set_config('zeus.byggorder_fn', '', true);
  update board_projects set created_at = now() - interval '30 days', phase_since = now() - interval '30 days' where id = pid2;
  perform pg_temp.ok388((zeus_beteende_fas_fast(array[pid2], now()) -> 'ok')::boolean is false,
    'fas_fast: ett Validering-projekt med grön grind och godkänd plan som står still är ett fel (så som 262 avsåg)');
  insert into zeus_fasgrind (project_id, till_steg, typ, rubrik)
  values (pid2, 2, 'manuellt', 'Prov 388: ett rött eget krav, som rökprovets sandlåda');
  perform pg_temp.ok388((zeus_beteende_fas_fast(array[pid2], now()) -> 'ok')::boolean
      and not (select grind_gron from zeus_cell_styrning where project_id = pid2),
    'fas_fast: ett projekt som hålls av ett rött krav räknas inte');
  delete from zeus_fasgrind where project_id = pid2 and typ = 'manuellt';
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, status, besvarad_at)
  values ('ovrigt', 'Steg upp: Självtest 388 b steg 1 → 2 (Bygge)', 'Prov 388: en fråga om steget till Bygge som ägaren har svarat ja på men inte verkställt.', 'Steget höjs när ägaren trycker Höj steget.', 'Projektet stannar i Validering.', 'fasgrind', pid2, 'ja', now())
  returning id into ide;
  insert into zeus_steg_begaran (project_id, fran_steg, till_steg, agarbeslut_id, bevis) values (pid2, 1, 2, ide, '[]');
  perform pg_temp.ok388((select phase from board_projects where id = pid2) = 'Validering'
      and (select begaran_status from zeus_cell_styrning where project_id = pid2) = 'ja'
      and (zeus_beteende_fas_fast(array[pid2], now()) -> 'ok')::boolean,
    'fas_fast: ett projekt med en öppen begäran (svaret ja, inte verkställt) räknas inte');

  -- 7. 081:s uppdragsväg efter 388: ett projekt som just blivit klart får inget nytt bygguppdrag (143: bara när tillägg
  --    väntar) och, utan organiskt i mandatet, inget marknadsuppdrag (zeus_projekt_dispatch frågar efter marknad).
  perform pg_temp.ok388((select status from zeus_projektbyggen where project_id = pid) = 'klar'
      and zeus_projekt_tillagg_vantar(pid) = 0 and zeus_projekt_uppdrag(pid, 'bygg') is null
      and zeus_projekt_uppdrag(pid, 'marknad') is null
      and not exists (select 1 from agent_tasks where projekt_id = pid),
    'klart projektbygge med bara publicera i mandatet: inget bygg- eller marknadsuppdrag i 081:s väg');
  perform zeus_projekt_dispatch();
  perform pg_temp.ok388(not exists (select 1 from agent_tasks where projekt_id = pid),
    'zeus_projekt_dispatch startar inget uppdrag för projektet');
end
$b15$;

rollback;
