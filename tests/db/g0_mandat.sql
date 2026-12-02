-- G0-mandat med samma idé som #1207. Kör via scripts/g0_mandat.sh.
-- PostgRESTs roller och statusuppdateringar prövas i PG. Bytesinnehåll i
-- Storage och modellernas sluttexter är fixturer. Varje fall har en egen
-- kastbar DB med riktiga transaktionsgränser mellan workerns RPC-anrop.
\set ON_ERROR_STOP on
do $guard$
begin
  if current_database() not in ('zeus_selftest_g0_med_produkttester', 'zeus_selftest_g0_med_delprov',
       'zeus_selftest_g0_utan_produkttester', 'zeus_selftest_g0_styrelsen_vantar', 'zeus_selftest_g0_styrelsen_stoppar')
     or current_setting('zeus.g0_fixture', true) is distinct from 'local-only'
     or inet_server_addr() is not null
     or to_regclass('supabase_migrations.schema_migrations') is not null
     or coalesce((select pg_get_functiondef(to_regprocedure('cron.schedule(text,text,text)'))) like '%select 1::bigint%', false) is not true then
    raise exception 'G0: kör endast i den markerade, lokala provdatabasen med Supabase-stubbar';
  end if;
end $guard$;
set statement_timeout = '30s';
set zeus.moln_dispatch_av = '1';
select set_config('zeus.g0_fixture_owner_claims', :'g0_fixture_owner_claims', false) as owner_claims,
       set_config('zeus.g0_fixture_fall', :'g0_fixture_fall', false) as probe_case,
       set_config('zeus.g0_fixture_rolloutputs', :'g0_fixture_rolloutputs', false) as role_outputs,
       set_config('zeus.g0_fixture_boardsvar', :'g0_fixture_boardsvar', false) as board_result,
       set_config('zeus.g0_fixture_kriterier', :'g0_fixture_kriterier', false) as owner_criteria \gset

create procedure pg_temp.zeus_g0_mandat_prova()
language plpgsql as $mandat$
declare
  agare constant text := current_setting('zeus.g0_fixture_owner_claims');
  agare_id constant uuid := (agare::jsonb ->> 'sub')::uuid;
  fall constant text := current_setting('zeus.g0_fixture_fall');
  tjanst constant text := '{"role":"service_role"}';
  mening constant text := 'Bygg en sida som visar dagens vattenstånd och badtemperatur vid tre svenska badplatser, med prov.';
  metadata constant jsonb := jsonb_build_object('size', octet_length(mening), 'mimetype', 'text/plain',
    'eTag', '"' || md5(mening) || '"');
  v_forslag constant jsonb := current_setting('zeus.g0_fixture_kriterier')::jsonb;
  kriterier jsonb;
  v_maskin jsonb;
  v_omtag jsonb;
  v_rond int := 1;
  v_maxtak int := (zeus_installning('ide.max_ronder') #>> '{}')::int;
  v_sista_beslut uuid;
  v_arende uuid;
  v_last_record jsonb;
  v_kod text := case fall when 'styrelsen_vantar' then 'VÄNTA' when 'styrelsen_stoppar' then 'STOPPA' else 'KÖR' end;
  boardsvar constant text := current_setting('zeus.g0_fixture_boardsvar');
  kort constant jsonb := jsonb_build_object('problem', mening, 'malgrupp', 'Provpersona för lokal diagnostik',
    'konkurrenter', 'Syntetisk uppgift', 'intaktsmodell', 'Ingen i detta prov', 'kostnad', 'Syntetisk provbudget',
    'risker', 'Inga i isolerat prov', 'stoppvillkor', 'Ingen extern effekt tillåts', 'efterfragan', '[]'::jsonb);
  sokvag1 text := gen_random_uuid()::text || '/vattenstand.txt';
  sokvag2 text := gen_random_uuid()::text || '/vattenstand.txt';
  forsta jsonb;
  andra jsonb;
  skapad jsonb;
  beslut jsonb;
  uppdrag uuid;
  rad uuid;
  ide uuid;
  board uuid;
  domare uuid;
  worker uuid;
  b_sha text;
  projekt uuid;
  radresultat text;
  t record;
  v record;
  q record;
  m record;
  expertantal int;
  updaterade int;
  ko_id uuid;
  v_annan_id uuid;
  v_annan_kalla text;
  v_mal_id uuid;
  v_roll text;
  steg int;
begin
  -- Fixtur för vanlig Storage-uppladdning. Inget idé-, rond-, besluts- eller mandatobjekt sätts in för hand.
  insert into storage.objects (bucket_id, name, owner, metadata)
  values ('zeus-ideunderlag', sokvag1, agare_id, metadata),
         ('zeus-ideunderlag', sokvag2, agare_id, metadata);

  execute 'set local role authenticated';
  perform set_config('request.jwt.claims', agare, true);
  forsta := zeus_ide_underlag_skicka(sokvag1, mening);
  andra := zeus_ide_underlag_skicka(sokvag2, mening);
  if andra ->> 'underlag_id' is distinct from forsta ->> 'underlag_id'
     or andra ->> 'task_id' is distinct from forsta ->> 'task_id' then
    raise exception '388: två uppladdningar gav skilda idéobjekt';
  end if;
  uppdrag := (forsta ->> 'task_id')::uuid;
  execute 'reset role';

  -- Workerns registrering och uppdragsuppdatering följer worker_v1_2.py;
  -- endast modellernas sluttexter är ersatta med syntetiska svar.
  execute 'set local role service_role';
  perform set_config('request.jwt.claims', tjanst, true);
  insert into agent_workers (name, enabled, capabilities)
  values ('g0-mandat-fixture', true, array['board','nudge','ide_underlag','bygge'])
  returning id into worker;
  select id into ko_id from claim_next_task_ws(worker, array['zeus']);
  if ko_id is distinct from uppdrag then
    raise exception 'ordinarie kö gav fel intagsuppdrag (% i stället för %)', ko_id, uppdrag;
  end if;
  update agent_tasks set status = 'running', started_at = now() where id = uppdrag and claimed_by = worker;
  skapad := zeus_ide_skapa('G0 lokalt vattenstånd', kort, uppdrag);
  ide := (skapad ->> 'ide_id')::uuid;
  rad := (skapad ->> 'rad_id')::uuid;
  update agent_tasks set status = 'completed', result = 'SYNTETISKT: idékort skapat i isolerat prov.', completed_at = now()
  where id = uppdrag and claimed_by = worker;
  if not exists (select 1 from zeus_ide_underlag u where u.id = (forsta ->> 'underlag_id')::uuid
     and u.task_id = uppdrag and u.ide_id = ide)
     or not exists (select 1 from zeus_rad r where r.id = rad and r.ide_id = ide) then
    raise exception 'kort eller råd tappade identitet';
  end if;
  execute 'reset role';
  commit;
  execute 'set local role service_role';
  perform set_config('request.jwt.claims', tjanst, true);
  loop
    select id into strict board from agent_tasks where rad_id = rad and rad_roll = 'board';
    select id into strict domare from agent_tasks where rad_id = rad and rad_roll = 'domare';
    select count(*) into expertantal from agent_tasks where rad_id = rad and rad_roll = 'expert';
    if expertantal = 0 or exists (select 1 from claim_specific_task_ws(worker, array['zeus'], domare))
       or exists (select 1 from claim_specific_task_ws(worker, array['zeus'], board)) then
      raise exception 'rådets arbetsordning kringgicks';
    end if;
    raise notice 'G0 %', jsonb_build_object('fall',fall, 'stage','idékort', 'status',skapad->>'status',
      'expertuppdrag',expertantal, 'tidig_domare_nekad',true, 'tidig_board_nekad',true, 'conditional',true);

    for steg in 1..expertantal + 2 loop
      v_roll := case when steg <= expertantal then 'expert' when steg = expertantal + 1 then 'domare' else 'board' end;
      begin
        select id, rad_roll, rad_id, source into t from claim_next_task_ws(worker, array['zeus']);
        if t.id is not null and t.rad_id is distinct from rad then
          v_annan_id := t.id;
          v_annan_kalla := t.source;
          raise sqlstate 'P0391' using message = 'ett annat arbetsuppdrag ligger före i den globala kön';
        end if;
      exception when sqlstate 'P0391' then
        -- Återställ den spekulativa claimen. Molnworkerns ordinarie riktade
        -- claim använder samma arbetsyta, behörighet och rådsberoenden.
        raise notice 'G0: rond % använd riktad köclaim eftersom % (%) ligger först globalt.',
          v_rond, v_annan_id, v_annan_kalla;
        select x.id into v_mal_id from agent_tasks x where x.rad_id = rad and x.rad_roll = v_roll and x.status = 'pending'
        order by x.created_at, x.id limit 1;
        select id, rad_roll, rad_id, source into t from claim_specific_task_ws(worker, array['zeus'], v_mal_id);
      end;
      if t.rad_id is distinct from rad or t.rad_roll is distinct from v_roll then
        raise exception 'ordinarie kö gav fel rådsskede (rond %, steg %, uppdrag %, källa %, roll %, råd %): %',
          v_rond, steg, t.id, t.source, t.rad_roll, t.rad_id,
          jsonb_build_object(
            'worker_enabled', (select y.enabled from agent_workers y where y.id = worker),
            'uppdrag', (select jsonb_agg(jsonb_build_object(
              'roll', x.rad_roll, 'status', x.status, 'kalla', x.source, 'arbetsyta', w.slug,
              'arbetsstatus', w.status, 'formaga_saknas', zeus_uppdrag_formaga_saknas(x.source,
                  x.bygg_godkannande_id is not null or x.projekt_id is not null, worker),
              'nasta_forsok_at', x.nasta_forsok_at, 'vantar_pa', x.vantar_pa, 'kategori', x.datakategori,
              'felko', x.i_felko, 'felkod', left(x.felko_orsak, 120), 'uppdragshandelser',
                (select jsonb_agg(distinct e.event_type) from agent_events e where e.task_id = x.id))
              order by x.rad_roll, x.rad_skill)
              from agent_tasks x left join zeus_workspaces w on w.id = x.workspace_id where x.rad_id = rad),
            'claim_kalla', pg_get_functiondef('public.claim_next_task_ws(uuid,text[])'::regprocedure));
      end if;
      update agent_tasks set status = 'running', started_at = now() where id = t.id and claimed_by = worker;
      radresultat := case when t.rad_roll = 'board' then boardsvar when fall = 'med_produkttester' then current_setting('zeus.g0_fixture_rolloutputs')::jsonb ->> t.rad_roll when t.rad_roll = 'domare' then
        'KÖR (medel): SYNTETISKT domarsvar, villkor för källbelagd mätning.'
        else 'SYNTETISKT expertsvar för det isolerade provet.' end;
      update agent_tasks set status = 'completed', result = radresultat, completed_at = now()
      where id = t.id and claimed_by = worker;
      get diagnostics updaterade = row_count;
      if updaterade <> 1 then raise exception 'workerns ordinarie slutförande skrev % rader', updaterade; end if;
      if t.rad_roll = 'domare'
         and exists (select 1 from zeus_ide_bedomningar b where b.ide_id = ide and b.rad_id = rad) then
        raise exception 'styrelsens bedömning sparades före styrelsens svar';
      end if;
    end loop;
    -- Slutförandet och omtags-RPC:n är separata anrop i workern.
    execute 'reset role';
    commit;
    execute 'set local role service_role';
    perform set_config('request.jwt.claims', tjanst, true);
    v_omtag := zeus_ide_auto_rond(board);
    if fall in ('med_produkttester', 'styrelsen_vantar', 'styrelsen_stoppar') then
      if (v_omtag ->> 'startad')::boolean is distinct from false or v_omtag ? 'arende_id'
         or (select count(*) from zeus_rad r where r.ide_id = ide) <> 1 then
        raise exception 'oväntat omtag eller ärende vid komplett underlag eller VÄNTA/STOPPA: %', v_omtag;
      end if;
      exit;
    end if;
    if v_rond = v_maxtak then
      v_arende := (v_omtag ->> 'arende_id')::uuid;
      if (v_omtag ->> 'startad')::boolean is distinct from false
         or v_omtag ->> 'orsak' is distinct from 'produktprov saknas efter sista ronden'
         or v_arende is null
         or zeus_ide_auto_rond(board) ->> 'arende_id' is distinct from v_arende::text
         or not exists (select 1 from zeus_arende a where a.id = v_arende
           and a.kalla = 'ide_produktprov' and a.klass = 'arbete' and a.ansvarig = 'codex'
           and a.task_id = board and a.antal = 1 and a.underlag ->> 'ide_id' = ide::text
           and a.underlag ->> 'ronder' = v_rond::text
           and a.underlag -> 'befintliga_produktprov' = v_forslag) then
        raise exception 'rondtaket gav inte ett versionsbundet, idempotent tekniskt ärende: %', v_omtag;
      end if;
      exit;
    end if;
    if (v_omtag ->> 'startad')::boolean is distinct from true
       or (zeus_ide_auto_rond(board) ->> 'startad')::boolean is distinct from false then
      raise exception 'ofullständigt underlag gav inget omtag eller ett upprepat omtag: %', v_omtag;
    end if;
    rad := (v_omtag ->> 'rad_id')::uuid;
    if not exists (select 1 from zeus_rad r where r.id = rad and r.ide_id = ide
        and r.fraga like '%Komplettera styrelseunderlaget med 3–5 separata rader märkta Produktprov:%'
        and (fall <> 'med_delprov' or r.fraga like '%Vattenstånd i centimeter visas%')) then
      raise exception 'omtaget saknar teknisk uppgift eller tidigare delprov';
    end if;
    v_rond := v_rond + 1;
    -- Nästa köclaim måste kunna läsa den nya rondens committade uppdrag.
    execute 'reset role';
    commit;
    execute 'set local role service_role';
    perform set_config('request.jwt.claims', tjanst, true);
  end loop;
  execute 'reset role';
  commit;

  execute 'set local role authenticated';
  perform set_config('request.jwt.claims', agare, true);
  select * into strict v from zeus_ide_status where ide_id = ide;
  select * into strict q from zeus_beslutsko where id = ide and kalla = 'ide';
  b_sha := v.board_sha;
  if v.status <> 'vantar_godkannande' or v.project_id is not null
     or v.board_version <> v_rond or v.board_kod <> v_kod or v.domare_utlatande is null
     or b_sha is distinct from encode(sha256(convert_to(boardsvar,'UTF8')), 'hex')
     or q.beskrivning is distinct from boardsvar
     or exists (select 1 from zeus_projektmandat where ide_id = ide) then
    raise exception 'väntande idé visar inte exakt fryst, orsaksbunden bedömning (status %, kod %, sha %)', v.status, v.board_kod, b_sha;
  end if;
  select b.id into strict v_sista_beslut from zeus_ide_bedomningar b
  where b.ide_id = ide and b.rad_id = rad and b.board_task_id = board and b.sha = b_sha;
  kriterier := case fall when 'med_produkttester' then v_forslag
    else '["Vattenstånd i centimeter visas","Mättid och ort visas","Stoppa om sensorn står fel och visa varningen"]'::jsonb end;
  if v_arende is not null then
    -- Skicka den gamla klientens tidigare accepterade förslag genom RPC:n.
    v_maskin := jsonb_build_array('Stoppa om mätstationen inte kan anges',
      'Kostnaden överstiger  aldrig den godkända budgeten .',
      case fall when 'med_delprov' then v_forslag ->> 0
           else 'Inga siffror eller prestandapåståenden publiceras utan källa eller mätning' end);
    begin
      perform zeus_ide_godkann_kriterier(ide, b_sha, 10,0,0,0,array['publicera'],v_maskin,null,null);
      raise exception 'den gamla klientens utfyllnad godtogs';
    exception when raise_exception then
      if sqlerrm not like 'zeus_spärr: ange minst tre produkttester%' then raise; end if;
    end;
    begin
      perform zeus_ide_godkann_kriterier(ide, b_sha, 10,0,0,0,array['publicera'],
        '["Vattenstånd i centimeter visas","VATTENSTÅND I CENTIMETER VISAS.","Vattenstånd  i centimeter visas ;"]'::jsonb,
        null,null);
      raise exception 'formvarianter av ett enda prov godtogs';
    exception when raise_exception then
      if sqlerrm not like 'zeus_spärr: ange minst tre produkttester%' then raise; end if;
    end;
    if exists (select 1 from board_projects where name = 'G0 lokalt vattenstånd')
       or exists (select 1 from zeus_projektmandat where ide_id = ide)
       or not exists (select 1 from zeus_beslutsko where id = ide and kalla = 'ide') then
      raise exception 'nekad attest lämnade en halv projekt- eller beslutsrad';
    end if;
  end if;
  raise notice 'G0 %', jsonb_build_object('fall',fall, 'stage','före simulerad attest', 'ide_id',ide, 'status',v.status,
    'board_version',v.board_version, 'board_sha',b_sha, 'i_beslutsko',true,
    'projektrad',false, 'mandatrad',false, 'owner_input','budget, mandat och låsta kriterier', 'conditional',true);

  begin
    perform zeus_ide_godkann_kriterier(ide, repeat('0',64), 10,0,0,0,array['publicera'],kriterier,null,null);
    raise exception 'stale_sha_godtogs';
  exception when raise_exception then
    if sqlerrm not like '%gäller inte The boards senaste utlåtande%' then raise; end if;
  end;
  execute 'reset role';

  execute 'set local role service_role';
  perform set_config('request.jwt.claims', tjanst, true);
  begin
    perform zeus_ide_godkann_kriterier(ide, b_sha, 10,0,0,0,array['publicera'],kriterier,null,null);
    raise exception 'service_role_attest_godtogs';
  exception when insufficient_privilege then
    null;
  end;
  execute 'reset role';

  execute 'set local role authenticated';
  perform set_config('request.jwt.claims', agare, true);
  beslut := zeus_ide_godkann_kriterier(ide, b_sha, 10,0,0,0,array['publicera'],kriterier,null,
    'SYNTETISK ägarattest i det isolerade mandatprovet.');
  projekt := (beslut ->> 'project_id')::uuid;
  select * into strict v from zeus_ide_status where ide_id = ide;
  select * into strict m from zeus_projektmandat where ide_id = ide and project_id = projekt;
  if v.status <> 'godkand' or v.project_id is distinct from projekt or v.acceptanskriterier is distinct from kriterier
     or m.board_sha is distinct from b_sha or m.budget_bygge_sek <> 10
     or not m.mandat @> array['publicera']
     or not exists (select 1 from zeus_ide_bedomningar b where b.id=m.ide_bedomning_id and b.ide_id=ide
           and b.rad_id=rad and b.board_task_id=board and b.sha=b_sha and b.id=v_sista_beslut)
     or not exists (select 1 from board_projects p where p.id=projekt and p.status='aktiv')
     or exists (select 1 from zeus_beslutsko where id = ide and kalla = 'ide') then
    raise exception 'ordinarie ägarattest sparade fel objekt eller bindning';
  end if;
  raise notice 'G0 %', jsonb_build_object('fall',fall, 'stage','efter simulerad attest', 'ide_id',ide, 'status',v.status,
    'projekt_id',projekt, 'board_sha',m.board_sha, 'budget_bygge_sek',m.budget_bygge_sek, 'mandat',m.mandat,
    'acceptanskriterier',jsonb_array_length(m.acceptanskriterier), 'i_beslutsko',false,
    'service_role_nekad',true, 'fel_sha_nekad',true, 'conditional',true,
    'gammal_utfyllnad_nekad',v_arende is not null, 'ronder',v_rond, 'tekniskt_arende',v_arende is not null);
  v_last_record := to_jsonb(m);
  execute 'reset role';
  commit;
  execute 'set local role service_role';
  perform set_config('request.jwt.claims', tjanst, true);
  if (zeus_ide_auto_rond(board) ->> 'startad')::boolean is distinct from false
     or (select count(*) from zeus_rad r where r.ide_id = ide) <> v_rond
     or (select to_jsonb(x) from zeus_projektmandat x where x.ide_id = ide) is distinct from v_last_record
     or (select count(*) from zeus_arende a where a.kalla = 'ide_produktprov' and a.underlag ->> 'ide_id' = ide::text)
       <> (case when v_arende is null then 0 else 1 end) then
    raise exception 'efterspel av en godkänd idé ändrade historiskt mandat, ronder eller tekniskt ärende';
  end if;
  execute 'reset role';
end $mandat$;

call pg_temp.zeus_g0_mandat_prova();
