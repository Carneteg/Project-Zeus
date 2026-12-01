-- G0, lokalt SQL-prov. Kör i en ny, nätverksisolerad PostgreSQL 16 med
-- Supabase-stubbar och migrationsordningen från tests/db/x7_lage.py.
-- Databasen ska heta zeus_selftest_g0 och markeras på servern vid skapandet:
-- alter database zeus_selftest_g0 set zeus.g0_fixture = 'local-only';
-- Skapa de lokala rollerna som i tests/db/selftest.sh och läs in supabase_stubs.sql.
-- Kör migrationsfilerna enligt "python3 -I tests/db/x7_lage.py ordning REPO".
-- Ersätt pg_cron med stubben och hantera '-' som 5000-ramen i incidentprov_907.sh.
-- Kör sedan psql -XqAt -v g0_fixture_owner_claims=... -d zeus_selftest_g0
-- med SQL-filen på stdin. Använd agare-fixturen i leveranskvitto_376_driftlik.sql.
-- De villkorliga stegen har märkta provdata för tidigare moment.
-- Resultaten skrivs som JSON-rader. Allt skrivarbete rullas tillbaka.
\set ON_ERROR_STOP on
begin;

do $guard$
begin
  if current_database() <> 'zeus_selftest_g0'
     or current_setting('zeus.g0_fixture', true) is distinct from 'local-only'
     or inet_server_addr() is not null
     or to_regclass('supabase_migrations.schema_migrations') is not null
     or coalesce((select pg_get_functiondef(to_regprocedure('cron.schedule(text,text,text)'))) like '%select 1::bigint%', false) is not true then
    raise exception 'G0: kör endast i den markerade, lokala provdatabasen med Supabase-stubbar';
  end if;
end $guard$;
set local statement_timeout = '30s';
set local zeus.moln_dispatch_av = '1';
\if :{?g0_fixture_owner_claims}
select set_config('zeus.g0_fixture_owner_claims', :'g0_fixture_owner_claims', true) as g0_claims \gset
\else
do $missing$ begin
  raise exception 'G0: sätt g0_fixture_owner_claims från den befintliga lokala ägarfixturen';
end $missing$;
\endif
create temporary table g0_resultat (
  ordning bigint generated always as identity,
  id text, stage text, state text, detail text, conditional boolean
) on commit drop;

-- NOTICE över stderr bevarar redan observerade steg om ett senare prov avbryts.
create function pg_temp.g0_observation() returns trigger language plpgsql as $observed$
begin
  raise notice 'G0 %', to_jsonb(new) - 'ordning';
  return new;
end $observed$;
create trigger g0_bevara_observation after insert on g0_resultat
for each row execute function pg_temp.g0_observation();

do $simulering$
declare
  agare constant text := current_setting('zeus.g0_fixture_owner_claims');
  agare_id constant uuid := (agare::jsonb ->> 'sub')::uuid;
  tjanst constant text := '{"role":"service_role"}';
  mening constant text := 'Bygg en enkel sida som visar aktuellt vattenstånd på en ort.';
  filmetadata constant jsonb := jsonb_build_object('size', octet_length(mening), 'mimetype', 'text/plain',
    'eTag', '"' || md5(mening) || '"');
  adress text;
  sokvag1 text := gen_random_uuid() || '/vattenstand.txt';
  sokvag2 text := gen_random_uuid() || '/vattenstand.txt';
  kort jsonb := jsonb_build_object(
    'problem', mening, 'malgrupp', 'Provpersona för lokal diagnostik',
    'konkurrenter', 'Syntetisk uppgift', 'intaktsmodell', 'Ingen i detta prov',
    'kostnad', 'Syntetisk provbudget', 'risker', 'Inga i isolerat prov',
    'stoppvillkor', 'Ingen extern effekt tillåts', 'efterfragan', '[]'::jsonb);
  kriterier constant jsonb := '["Vattenstånd i centimeter visas.", "Mättid och ort visas.", "Saknad data visas tydligt."]';
  huvud constant text := repeat('1a', 20);
  last_commit constant text := repeat('2b', 20);
  mergad_commit constant text := repeat('3c', 20);
  svar jsonb;
  forsta jsonb;
  andra jsonb;
  kvitto jsonb;
  blockerad text;
  underlag_id uuid;
  uppdrag uuid;
  underlag_fore bigint;
  uppdrag_fore bigint;
  nya_underlag bigint;
  nya_uppdrag bigint;
  samma_lank boolean;
  ide uuid;
  rond uuid;
  beslut_sha text;
  projekt uuid;
  plan uuid;
  byggorder uuid;
  nyckel text;
  baslinjeuppdrag uuid;
  arbetsyta uuid;
  intagskrav boolean;
  stegfraga boolean;
  status_efter_besok text;
  byggstatus text;
begin
  -- Upprepa samma filinnehåll från samma ägare, med varsin sökväg.
  -- Lagringens eTag motsvarar MD5 av innehållet vid vanlig filuppladdning.
  if agare_id is null then
    raise exception 'G0: ägarfixturen saknar identitet för uppladdning';
  end if;
  insert into storage.objects (bucket_id, name, owner, metadata)
  values ('zeus-ideunderlag', sokvag1, agare_id, filmetadata),
         ('zeus-ideunderlag', sokvag2, agare_id, filmetadata);
  select id into strict arbetsyta from zeus_workspaces where slug = 'zeus';
  select count(*) into underlag_fore from zeus_ide_underlag where workspace_id = arbetsyta;
  select count(*) into uppdrag_fore from agent_tasks where workspace_id = arbetsyta;
  perform set_config('request.jwt.claims', agare, true);
  forsta := zeus_ide_underlag_skicka(sokvag1, mening);
  andra := zeus_ide_underlag_skicka(sokvag2, mening);
  underlag_id := (forsta ->> 'underlag_id')::uuid;
  uppdrag := (forsta ->> 'task_id')::uuid;
  if underlag_id is null or uppdrag is null or andra ->> 'underlag_id' is null or andra ->> 'task_id' is null then
    raise exception 'G0: idéintaget gav inget underlag eller uppdrag för provet';
  end if;
  select count(*) - underlag_fore into nya_underlag from zeus_ide_underlag where workspace_id = arbetsyta;
  select count(*) - uppdrag_fore into nya_uppdrag from agent_tasks where workspace_id = arbetsyta;
  samma_lank := andra ->> 'underlag_id' = underlag_id::text and andra ->> 'task_id' = uppdrag::text
    and exists (select 1 from zeus_ide_underlag u join agent_tasks t on t.id = u.task_id
                where u.id = underlag_id and u.sokvag = sokvag1 and t.id = uppdrag
                  and u.workspace_id = arbetsyta and t.workspace_id = arbetsyta);
  insert into g0_resultat (id, stage, state, detail, conditional)
  values ('B13', 'ideintag',
          case when samma_lank and nya_underlag = 1 and nya_uppdrag = 1 then 'pass' else 'block' end,
          format('Samma innehåll och ägare i två filvägar gav %s nya underlag och %s nya uppdrag. Samma kopplade underlag och uppdrag i båda svaren: %s.',
                 nya_underlag, nya_uppdrag, case when samma_lank then 'ja' else 'nej' end),
          false);

  -- Syntetisk workerstart för att följa grenarna i verkliga SQL-funktioner.
  perform set_config('request.jwt.claims', '', true);
  update agent_tasks set status = 'running' where id = uppdrag;
  perform set_config('request.jwt.claims', tjanst, true);
  begin
    svar := zeus_ide_skapa('G0 lokalt vattenstånd', kort, uppdrag);
  exception when raise_exception then
    if sqlerrm not like '%saknar belagd efterfrågan%' then raise; end if;
    blockerad := sqlerrm;
  end;
  insert into g0_resultat (id, stage, state, detail, conditional)
  values ('B2', 'ideintag', case when blockerad is null then 'pass' else 'block' end,
          coalesce(blockerad, 'Idégrinden godtog kortet för ägarens uppdrag med en tom lista för belagd efterfrågan.'), false);
  select position('Belagd efterfrågan kräver' in goal) > 0 into strict intagskrav
  from agent_tasks where id = uppdrag;
  if blockerad is not null then
    perform zeus_ide_underlag_ofullstandigt(uppdrag, array['efterfragan'], null::jsonb);
    if not exists (select 1 from zeus_ide_underlag where id = underlag_id and status = 'ofullstandigt' and ide_id is null) then
      raise exception 'G0: kunde inte läsa utfallet för ofullständigt idéunderlag';
    end if;
  end if;
  insert into g0_resultat (id, stage, state, detail, conditional)
  values ('B1', 'ideintag',
          case when intagskrav and blockerad is not null then 'block'
               when not intagskrav and blockerad is null then 'pass' else 'unknown' end,
          case when intagskrav and blockerad is not null
               then 'Intaget beställer ett belägg. Syntetiskt workerutfall utan belägg lämnar ofullstandigt utan idékort.'
               when intagskrav then 'Intaget beställde belagd efterfrågan och idékortet skapades ändå.'
               when blockerad is not null then 'Kortgrinden nekade trots att intaget tillät en tom lista för belagd efterfrågan.'
               else 'Intaget tillät en tom lista för belagd efterfrågan i ägarens uppdrag och idékortet skapades.' end,
          false);

  -- Felsökning förbi grinden. Ersätt belägg och rådssvar med uttryckliga provdata.
  if blockerad is not null then
    kort := kort || '{"efterfragan":[{"belagg":"SYNTETISKT, inget efterfrågebevis","url":"https://g0.test.invalid/","signal":"kundproblem"}]}'::jsonb;
    perform set_config('request.jwt.claims', agare, true);
    svar := zeus_ide_skapa('G0 endast lokal simulering', kort, null);
  end if;
  ide := (svar ->> 'ide_id')::uuid;
  rond := (svar ->> 'rad_id')::uuid;
  perform set_config('request.jwt.claims', '', true);
  update agent_tasks
     set status = 'completed', result = 'KÖR (hög): SYNTETISKT råds- och styrelseutfall för G0.'
   where rad_id = rond;
  select sha into strict beslut_sha from zeus_ide_bedomningar where ide_id = ide
   order by version desc limit 1;
  perform set_config('request.jwt.claims', agare, true);
  svar := zeus_ide_godkann_kriterier(ide, beslut_sha, 10, 0, 0, 0, array['publicera'],
                                     kriterier, null, 'SYNTETISKT startbeslut för G0.');
  projekt := (svar ->> 'project_id')::uuid;
  if not exists (select 1 from zeus_projektmandat where project_id = projekt and mandat @> array['publicera']) then
    raise exception 'G0: syntetiskt startbeslut skapade inget publiceringsmandat';
  end if;
  insert into g0_resultat (id, stage, state, detail, conditional)
  values ('G0-mandat', 'mandat', 'pass',
          'Mandatfunktionen skapade projektet efter syntetiskt rådssvar, ägarbeslut och tre kriterier.', true);

  perform set_config('request.jwt.claims', '', true);
  perform zeus_projektforstaelse_svep();
  select id into baslinjeuppdrag from agent_tasks
    where goal like '[TEXTLÄGE] [PROJEKTANALYS ' || projekt || ']%'
    order by created_at desc limit 1;
  insert into g0_resultat (id, stage, state, detail, conditional)
  values ('G0-baslinjestart', 'baslinje',
          case when baslinjeuppdrag is not null then 'pass' else 'unknown' end,
          case when baslinjeuppdrag is not null then 'Svepet skapade ett lokalt analysuppdrag utan att köra modellen.'
            else 'Svepet skapade inget analysuppdrag för det syntetiska projektet.' end, true);

  blockerad := null;
  begin
    perform zeus_pastaende_kontroll(projekt, 1, 'nulage.finns',
      jsonb_build_object('text', 'Syntetiskt påstående utan filcitat.'), true);
  exception when raise_exception then
    if sqlerrm not like '%saknar filcitat%' then raise; end if;
    blockerad := sqlerrm;
  end;
  insert into g0_resultat (id, stage, state, detail, conditional)
  values ('B3-citat', 'baslinje',
          case when blockerad is null then 'pass' else 'block' end,
          coalesce(blockerad, 'Citatkontrollen godtog provpåståendet utan citat.'), true);

  perform zeus_fasgrind_svep();
  perform zeus_fasgrind_svep();
  select exists (
    select 1 from zeus_steg_begaran s join zeus_agarbeslut a on a.id = s.agarbeslut_id
    where s.project_id = projekt and s.till_steg = 2 and a.status = 'vantar'
  ) into stegfraga;
  insert into g0_resultat (id, stage, state, detail, conditional)
  values ('B10', 'bygg',
          case when stegfraga then 'wait'
               when (select phase from board_projects where id = projekt) = 'Bygge' then 'pass'
               else 'unknown' end,
          case when stegfraga then 'Svepet skapade en väntande fråga om steget Validering till Bygge.'
               else 'Svepet skapade ingen sådan fråga. Fas: ' || (select phase from board_projects where id = projekt) end,
          true);

  -- Syntetiskt plan-, bygg-, gransknings-, GitHub- och Vercelkvitto. Härifrån
  -- prövas databaskontraktet för publicering och leverans, inte externa tjänster.
  insert into g0_resultat (id, stage, state, detail, conditional)
  values ('G0-fixtur', 'bygg', 'unknown',
          'Separat syntetiskt kvittoprojekt med byggorder, granskning, merge och Vercel-READY.', true);
  perform set_config('request.jwt.claims', agare, true);
  insert into board_projects (name, thesis, status, phase, next_action, slug)
  values ('G0 lokalt kvittoprov', 'Syntetiskt kvitto utan externt bygge.', 'aktiv',
          'Validering', 'Lokalt prov.', 'g0-lokalt-kvittoprov')
  returning id into projekt;
  perform set_config('request.jwt.claims', '', true);
  insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
  values (arbetsyta, 'G0 lokalt kvittoprov', kort, 'tobias', 'godkand', projekt) returning id into ide;
  insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek,
                                  mandat, kommentar, kalla)
  values (projekt, ide, 0, 0, 0, array['publicera'], 'SYNTETISKT kvittomandat.', 'import');
  insert into zeus_projektbyggen (project_id, slug, vercel_projekt)
  values (projekt, 'g0-lokalt-kvittoprov', 'prj_g0_endast_kvitto');
  adress := 'https://zeus-g0-lokalt-kvittoprov.vercel.app';
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering)
  values (projekt, 1, '[{"nr":1,"titel":"Syntetiskt steg","mal":"Visa vattenstånd","klart_nar":["Vattenstånd visas"],"sokvagar":["index.html"],"budget_sek":10}]'::jsonb,
          10, repeat('e', 64), 'forslag', 'SYNTETISK plan för G0.') returning id into plan;
  insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status, head_sha, pr_nummer)
  values (plan, projekt, 1, 'Syntetiskt steg', 'Visa vattenstånd.', array['Vattenstånd visas'],
          array['index.html'], 10, 'granskas', huvud, 3) returning id into byggorder;
  update zeus_byggorder set status = 'godkand' where id = byggorder;
  perform set_config('zeus.byggorder_fn', '', true);
  perform set_config('request.jwt.claims', tjanst, true);
  kvitto := zeus_projekt_publicerad_moln(byggorder, last_commit, mergad_commit, 'klar', adress);
  nyckel := kvitto ->> 'nyckel';
  if nyckel is null or kvitto ->> 'status' <> 'ofullstandig' then
    raise exception 'G0: kunde inte starta syntetiskt leveransprov: %', kvitto;
  end if;
  insert into g0_resultat (id, stage, state, detail, conditional)
  values ('G0-publicering', 'publicering', 'pass',
          'Publiceringsfunktionen registrerade projektets adress med syntetiskt Vercel-READY.', true);

  kvitto := zeus_projekt_webblasarprov_moln(byggorder, adress, true, 1, array['1 kr']);
  if kvitto -> 'saknas' is distinct from '["besoksrad"]'::jsonb then
    raise exception 'G0: besöksprovet hade fler villkor än besöksraden: %', kvitto;
  end if;
  -- Syntetisk sidvisning enligt samma kontrakt som 091, utan Vault eller Edge-anrop.
  perform set_config('zeus.besok_fn', '1', true);
  insert into zeus_projekt_besok (project_id, typ, sokvag, utm, besokare)
  values (projekt, 'sidvisning', '/', jsonb_build_object('source', 'zeus-leveranskvitto', 'content', nyckel), repeat('c', 64));
  perform set_config('zeus.besok_fn', '', true);
  select status into strict status_efter_besok from zeus_projekt_leveranskvitton where order_id = byggorder;
  insert into g0_resultat (id, stage, state, detail, conditional)
  values ('B16', 'leveranskvitto',
          case status_efter_besok when 'ofullstandig' then 'block' when 'klar' then 'pass' else 'unknown' end,
          'Kvittots status direkt efter insättning av korrekt sen besöksrad: ' || status_efter_besok || '.',
          true);

  -- G0-vattenstånd har inget pris. RPC-anropet representerar lyckad sidladdning.
  kvitto := zeus_projekt_webblasarprov_moln(byggorder, adress, true, 0, array[]::text[]);
  insert into g0_resultat (id, stage, state, detail, conditional)
  values ('B18', 'leveranskvitto',
          case when kvitto ->> 'status' = 'ofullstandig' and kvitto -> 'saknas' = '["webblasarprov"]'::jsonb
               then 'block' else 'unknown' end,
          'Sidan laddade utan pris. Kvittostatus: ' || (kvitto ->> 'status') || ', saknas: ' || (kvitto -> 'saknas')::text,
          true);

  -- Positiv kontroll och fortsatt diagnostik förbi prisgrinden. Inget riktigt pris.
  kvitto := zeus_projekt_webblasarprov_moln(byggorder, adress, true, 1, array['1 kr (syntetiskt)']);
  if kvitto ->> 'status' <> 'klar' then
    raise exception 'G0: positiv kontroll kunde inte slutföra kvittot: %', kvitto;
  end if;
  select status into strict byggstatus from zeus_projektbyggen where project_id = projekt;
  insert into g0_resultat (id, stage, state, detail, conditional)
  values ('B15', 'leveranskvitto',
          case byggstatus when 'vantar' then 'block' when 'klar' then 'pass' else 'unknown' end,
          'Projektbyggets status efter klart kvitto med syntetiskt pris: ' || byggstatus || '.',
          true);
  insert into g0_resultat (id, stage, state, detail, conditional)
  values ('G0-kvittokontroll', 'leveranskvitto', 'pass',
          'Positiv kontroll nådde klar endast efter syntetiskt pris och syntetisk sidvisning.', true);
end $simulering$;

select jsonb_build_object('id', id, 'stage', stage, 'state', state, 'detail', detail, 'conditional', conditional)
from g0_resultat order by ordning;
rollback;
