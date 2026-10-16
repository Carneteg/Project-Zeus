-- 078: Självtestet för utskicksagenten (077). Varje fall rullas tillbaka.

-- Kör: select * from zeus_selftest_utskick();
create or replace function zeus_selftest_utskick()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  kort jsonb := jsonb_build_object(
    'problem', 'Byggfirmor tappar offerter.', 'malgrupp', 'Svenska byggföretag med 10–50 anställda',
    'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Frågor i branschforum', 'kalla', 'forum', 'url', 'https://example.com/a')),
    'konkurrenter', 'Två verktyg', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Låg svarsfrekvens',
    'stoppvillkor', 'Inga möten efter 200 kr');
  utkast jsonb;
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  msg text;
  svar jsonb;
  ide uuid;
  rad uuid;
  v_sha text;
  pid uuid;
  kid uuid;
  sched uuid;
  ut uuid;
  mid uuid;
  text_ok text;
begin
  utkast := jsonb_build_array(
    jsonb_build_object('amne', 'Fråga om offerter', 'text', 'Hej {{namn}} på {{foretag}}, jag heter Tobias på Exempel AB, Gatan 1, 111 22 Stockholm. Vill du inte få fler mejl: {{avregistrera}}'),
    jsonb_build_object('amne', 'Uppföljning', 'text', 'Hej igen {{namn}}, en kort påminnelse från Exempel AB, Gatan 1, 111 22 Stockholm. Avregistrera: {{avregistrera}}'),
    jsonb_build_object('amne', 'Sista mejlet', 'text', 'Hej {{namn}}, detta är sista mejlet från Exempel AB, Gatan 1, 111 22 Stockholm. Avregistrera: {{avregistrera}}'));
  text_ok := 'Hej Anna på Bygg AB, jag heter Tobias på Exempel AB, Gatan 1, 111 22 Stockholm. Vill du inte få fler mejl: {{avregistrera}}';

  msg := null;
  begin
    -- En godkänd idé med utskick i mandatet.
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_skapa('Offertverktyg för byggfirmor', kort, null);
    ide := (svar ->> 'ide_id')::uuid; rad := (svar ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = rad;
    select x.sha into v_sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_ide_godkann(ide, v_sha, 100, 0, 0, array['utskick'], null, 0);
      msg := 'utskick utan utskicksbudget godtogs';
    exception when others then null;
    end;
    if msg is null then
      svar := zeus_ide_godkann(ide, v_sha, 100, 0, 0, array['publicera', 'utskick'], null, 200);
      pid := (svar ->> 'project_id')::uuid;
      select id into kid from zeus_utskick_kampanjer where project_id = pid;
      if kid is null then msg := 'ingen kampanj skapades för mandatet'; end if;
    end if;
    if msg is null and (select budget_utskick_sek from zeus_ide_status where ide_id = ide) <> 200 then
      msg := 'statusvyn visar inte utskicksbudgeten';
    end if;

    -- Förslaget kommer bara från ett pågående utskicksuppdrag och kräver avregistrering.
    perform set_config('request.jwt.claims', '', true);
    insert into agent_schedules (name, goal, run_at, enabled, workspace_id)
    values ('selftest-utskick', '[TEXTLÄGE] [UTSKICK] test', '08:00', false, ws) returning id into sched;
    insert into agent_tasks (goal, workspace_id, schedule_id, status)
    values ('[TEXTLÄGE] [UTSKICK] test', ws, sched, 'running') returning id into ut;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    if msg is null then
      begin
        perform zeus_utskick_forslag(kid, '{"beskrivning": "Byggföretag 10–50 anställda, VD", "land": "SE"}',
                                     jsonb_set(utkast, '{0,text}', '"Hej {{namn}}, ett mejl utan avregistrering men långt nog för kontrollen."'), ut);
        msg := 'ett utkast utan avregistrering godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      perform zeus_utskick_forslag(kid, '{"beskrivning": "Byggföretag 10–50 anställda, VD", "land": "SE"}', utkast, ut);
      if (select status from zeus_utskick_kampanjer where id = kid) <> 'vantar_granskning' then msg := 'förslaget väntar inte på granskning'; end if;
    end if;
    -- Inget skickas eller läggs innan granskningen.
    if msg is null then
      begin
        perform zeus_utskick_mottagare_lagg(kid, 'Bygg AB', '556677-8899', 'Aktiebolag', 'anna@byggab.se', 'Anna', 'VD', 'test', ut);
        msg := 'en mottagare lades innan granskningen';
      exception when others then null;
      end;
    end if;
    -- Granskning: avsändaren krävs, sedan aktiv.
    perform set_config('request.jwt.claims', owner_claims, true);
    if msg is null then
      begin
        perform zeus_utskick_granska(kid, true, null);
        msg := 'kampanjen blev aktiv utan avsändare';
      exception when others then null;
      end;
    end if;
    if msg is null then
      perform zeus_utskick_avsandare(kid, 'Tobias', 'Exempel AB', 'Gatan 1, 111 22 Stockholm', 'kontakt.exempel.se');
      perform zeus_utskick_granska(kid, true, 'ok');
      if (select status from zeus_utskick_kampanjer where id = kid) <> 'aktiv' then msg := 'kampanjen blev inte aktiv'; end if;
    end if;

    -- Mottagarspärrar: enskild firma, privat adress, spärrlistan.
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    if msg is null then
      begin
        perform zeus_utskick_mottagare_lagg(kid, 'Eriks Bygg', '850101-1234', 'Enskild näringsidkare', 'erik@eriksbygg.se', 'Erik', 'Ägare', 'test', ut);
        msg := 'en enskild firma (personnummer) godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_utskick_mottagare_lagg(kid, 'Bygg AB', '556677-8899', 'Aktiebolag', 'anna.bygg@gmail.com', 'Anna', 'VD', 'test', ut);
        msg := 'en privat adress godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      perform zeus_sparra('sparrad.se', 'avregistrering');
      begin
        perform zeus_utskick_mottagare_lagg(kid, 'Spärrad AB', '556000-0001', 'Aktiebolag', 'vd@sparrad.se', 'Ola', 'VD', 'test', ut);
        msg := 'en spärrad domän godtogs';
      exception when others then null;
      end;
    end if;

    -- Köa: avsändare och avregistrering krävs; dagstak; avregistrering stoppar köade mejl.
    if msg is null then
      mid := zeus_utskick_mottagare_lagg(kid, 'Bygg AB', '556677-8899', 'Aktiebolag', 'Anna@ByggAB.se', 'Anna', 'VD', 'test', ut);
      begin
        perform zeus_utskick_koa(mid, 1, 'Fråga om offerter', 'Hej Anna, ett mejl utan avsändare och utan länk, men långt nog för kontrollen.', ut);
        msg := 'ett mejl utan avsändare eller avregistrering köades';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_utskick_koa(mid, 2, 'Uppföljning', text_ok, ut);
        msg := 'en uppföljning köades före första mejlet';
      exception when others then null;
      end;
    end if;
    if msg is null then
      perform zeus_utskick_koa(mid, 1, 'Fråga om offerter', text_ok, ut);
      perform set_config('request.jwt.claims', '', true);
      update zeus_utskick_kampanjer set dagstak = 1 where id = kid;
      perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
      begin
        perform zeus_utskick_koa(zeus_utskick_mottagare_lagg(kid, 'Annat AB', '556111-2222', 'Aktiebolag', 'vd@annatab.se', 'Per', 'VD', 'test', ut),
                                 1, 'Fråga om offerter', text_ok, ut);
        msg := 'dagstaket höll inte';
      exception when others then null;
      end;
    end if;
    if msg is null then
      perform zeus_sparra('anna@byggab.se', 'avregistrering');
      if (select status from zeus_utskick_mottagare where id = mid) <> 'avregistrerad'
         or exists (select 1 from zeus_utskick_mejl where mottagare_id = mid and status = 'koad') then
        msg := 'avregistreringen stoppade inte mottagaren och de köade mejlen';
      end if;
    end if;

    -- Paus stoppar allt.
    perform set_config('request.jwt.claims', owner_claims, true);
    if msg is null then
      perform zeus_utskick_pausa(kid, true);
      if zeus_utskick_kampanj_ok(kid) then msg := 'en pausad kampanj får fortfarande arbeta'; end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'utskick: mandat och budget, granskning först, bara juridiska personer och jobbadresser, spärrlista, dagstak, avregistrering och paus';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'spärrlistan går inte att tömma eller ändra, och schemat för utskick finns';
  ok := exists (select 1 from agent_schedules where name = 'Utskick (daglig)' and enabled and goal ~ '\[UTSKICK\]')
    and exists (select 1 from pg_trigger where tgname = 'zeus_utskick_guard' and tgrelid = 'zeus_sparrlista'::regclass);
  detalj := case when ok then 'ok' else 'schemat eller spärrlistans skydd saknas' end; return next;

  test := 'rättigheter: bara ägaren granskar och pausar, bara exekveraren köar, ingen skriver tabellerna direkt';
  ok := not has_function_privilege('service_role', 'zeus_utskick_granska(uuid,boolean,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_utskick_koa(uuid,integer,text,text,uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_utskick_forslag(uuid,jsonb,jsonb,uuid)', 'execute')
    and not has_function_privilege('anon', 'zeus_sparra(text,text)', 'execute')
    and not has_table_privilege('authenticated', 'zeus_utskick_mejl', 'insert')
    and not has_table_privilege('authenticated', 'zeus_sparrlista', 'select')
    and not has_table_privilege('anon', 'zeus_utskick_status', 'select');
  detalj := case when ok then 'ok' else 'en rättighet är öppen' end; return next;
end $$;

revoke execute on function zeus_selftest_utskick() from public, anon, authenticated;
grant execute on function zeus_selftest_utskick() to service_role;

-- 074:s självtest för idéer med 077:s signatur för zeus_ide_godkann (en parameter till,
-- p_budget_utskick_sek). Annars blir nattens självtest rött när 077 är i drift.
create or replace function zeus_selftest_ideer()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  other_claims text := '{"role":"authenticated","email":"nagon.annan@example.com","sub":"11111111-1111-1111-1111-111111111111"}';
  kort jsonb := jsonb_build_object(
    'problem', 'Småföretag hittar inte rätt mall för offerter.', 'malgrupp', 'Svenska enskilda firmor',
    'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Många frågor i forum', 'kalla', 'forum', 'url', 'https://example.com/a')),
    'konkurrenter', 'Två stora mallsajter', 'intaktsmodell', 'Engångsköp 99 kr', 'kostnad', 'Cirka 50 kr i modeller',
    'risker', 'Låg efterfrågan', 'stoppvillkor', 'Ingen försäljning efter 200 kr i annonser');
  msg text;
  svar jsonb;
  sched uuid;
  bt uuid;
  ide uuid;
  rad uuid;
  n int;
  v_sha text;
  pid uuid;
begin
  -- 1. Bevakningen: bara från ett pågående bevakningsuppdrag, och varje idé får alla experter, Domaren och The board.
  msg := null;
  begin
    insert into agent_schedules (name, goal, run_at, enabled, workspace_id)
    values ('selftest-bevakning', '[TEXTLÄGE] [IDÉBEVAKNING] test', '06:00', false, (select id from zeus_workspaces where slug = 'zeus'))
    returning id into sched;
    insert into agent_tasks (goal, workspace_id, schedule_id, status)
    values ('[TEXTLÄGE] [IDÉBEVAKNING] test', (select id from zeus_workspaces where slug = 'zeus'), sched, 'running')
    returning id into bt;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    svar := zeus_ide_skapa('Offertmallar för småföretag', kort, bt);
    ide := (svar ->> 'ide_id')::uuid;
    rad := (svar ->> 'rad_id')::uuid;
    select count(*) into n from agent_tasks where rad_id = rad and rad_roll = 'expert';
    if n <> (select count(*) from zeus_rad_skills where roll = 'expert' and aktiv and 'zeus' = any(tillatna_arbetsytor)) then
      msg := 'inte alla aktiva skills analyserar idén (' || n || ')';
    elsif not exists (select 1 from agent_tasks where rad_id = rad and rad_roll = 'domare') then
      msg := 'Domaren saknas';
    elsif not exists (select 1 from agent_tasks where rad_id = rad and rad_roll = 'board' and rad_skill = 'the-board') then
      msg := 'The board saknas';
    elsif (select kalla from zeus_ideer where id = ide) <> 'bevakning' then
      msg := 'idén är inte märkt som bevakning';
    end if;
    if msg is null then
      update agent_tasks set status = 'completed' where id = bt;
      begin
        perform zeus_ide_skapa('En idé till', kort, bt);
        msg := 'ett avslutat bevakningsuppdrag fick lägga en idé';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_ide_skapa('En idé utan uppdrag', kort, null);
        msg := 'service_role fick lägga en idé utan bevakningsuppdrag';
      exception when others then null;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'bevakningen: bara ett pågående bevakningsuppdrag lägger idéer, och varje idé får alla skills, Domaren och The board';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Ägaren lägger en idé; andra nekas och ett kort utan belagd efterfrågan nekas.
  msg := null;
  begin
    perform set_config('request.jwt.claims', other_claims, true);
    begin
      perform zeus_ide_skapa('Någon annans idé', kort, null);
      msg := 'en annan inloggad lade en idé';
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    if msg is null then
      begin
        perform zeus_ide_skapa('Utan efterfrågan', kort - 'efterfragan', null);
        msg := 'ett kort utan belagd efterfrågan godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_ide_skapa('Källa utan url', jsonb_set(kort, '{efterfragan}', '[{"belagg": "tro mig", "kalla": "x", "url": "ingen"}]'), null);
        msg := 'en källa utan url godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      svar := zeus_ide_skapa('Ägarens idé', kort, null);
      if (select kalla from zeus_ideer where id = (svar ->> 'ide_id')::uuid) <> 'tobias' then msg := 'ägarens idé är fel märkt'; end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ägarens idé analyseras på samma sätt; andra nekas och kortet kräver belagd efterfrågan med källa';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. The board väntar på experterna och Domaren; utlåtandet fryses; godkännandet kräver senaste sha.
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_skapa('Offertmallar för småföretag', kort, null);
    ide := (svar ->> 'ide_id')::uuid;
    rad := (svar ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    if not zeus_rad_board_vantar(rad) then msg := 'The board väntade inte på experterna'; end if;
    update agent_tasks set status = 'completed', result = 'Slutsats: rimligt.' where rad_id = rad and rad_roll = 'expert';
    if msg is null and not zeus_rad_board_vantar(rad) then msg := 'The board väntade inte på Domaren'; end if;
    update agent_tasks set status = 'completed', result = 'KÖR (medel): underlaget räcker.' where rad_id = rad and rad_roll = 'domare';
    if msg is null and zeus_rad_board_vantar(rad) then msg := 'The board väntar fast alla är klara'; end if;
    if msg is null and (select status from zeus_ideer where id = ide) <> 'analys' then msg := 'idén väntar på godkännande före The board'; end if;
    update agent_tasks set status = 'completed', result = 'KÖR (hög). Budget: bygge 100, verktyg 50, annonser 200.'
     where rad_id = rad and rad_roll = 'board';
    select x.sha into v_sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1;
    if msg is null and (v_sha is null or (select status from zeus_ideer where id = ide) <> 'vantar_godkannande') then
      msg := 'The boards utlåtande frystes inte';
    end if;
    if msg is null and (select utlatande_kod from zeus_ide_bedomningar where zeus_ide_bedomningar.sha = v_sha limit 1) <> 'KÖR' then
      msg := 'utlåtandets kod lästes fel';
    end if;
    perform set_config('request.jwt.claims', owner_claims, true);
    if msg is null then
      begin
        perform zeus_ide_godkann(ide, repeat('0', 64), 100, 50, 200, array['publicera'], null);
        msg := 'fel sha godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_ide_godkann(ide, v_sha, 100, 50, 0, array['annonser'], null);
        msg := 'annonser utan annonsbudget godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_ide_godkann(ide, v_sha, 100, 50, 0, array['skicka_pengar'], null);
        msg := 'ett okänt mandat godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', other_claims, true);
      begin
        perform zeus_ide_godkann(ide, v_sha, 100, 50, 0, array['publicera'], null);
        msg := 'en annan inloggad godkände';
      exception when others then null;
      end;
      perform set_config('request.jwt.claims', owner_claims, true);
    end if;
    if msg is null then
      svar := zeus_ide_godkann(ide, v_sha, 100, 50, 0, array['publicera', 'organiskt', 'salja'], 'självtest');
      pid := (svar ->> 'project_id')::uuid;
      if (select status from zeus_ideer where id = ide) <> 'godkand' then msg := 'idén blev inte godkänd';
      elsif not zeus_projekt_mandat_tillater(pid, 'publicera') then msg := 'mandatet tillåter inte publicera';
      elsif zeus_projekt_mandat_tillater(pid, 'annonser') then msg := 'mandatet tillåter annonser utan godkännande';
      end if;
    end if;
    if msg is null then
      begin
        update zeus_projektmandat set budget_annonser_sek = 1000 where project_id = pid;
        msg := 'mandatets budget gick att höja';
      exception when others then null;
      end;
    end if;
    if msg is null then
      update board_projects set status = 'pausad' where id = pid;
      if zeus_projekt_mandat_tillater(pid, 'publicera') then msg := 'ett pausat projekt får fortfarande publicera'; end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'The board efter Domaren, utlåtandet fryses och bara ägaren godkänner mot senaste sha med budget och mandat';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 4. Mer research: en ny rond, den gamla versionen går inte att godkänna, och taket gäller.
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_skapa('Offertmallar för småföretag', kort, null);
    ide := (svar ->> 'ide_id')::uuid;
    rad := (svar ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'ÄNDRA: mer underlag.' where rad_id = rad and rad_roll in ('expert', 'domare');
    update agent_tasks set status = 'completed', result = 'ÄNDRA (låg): efterfrågan är tunn.' where rad_id = rad and rad_roll = 'board';
    select x.sha into v_sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1;
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_besluta(ide, 'mer_research', 'Undersök betalningsviljan bättre.');
    if (select count(*) from zeus_rad where ide_id = ide) <> 2 then msg := 'ingen ny rond startades'; end if;
    if msg is null and (select status from zeus_ideer where id = ide) <> 'analys' then msg := 'idén står inte i analys'; end if;
    if msg is null then
      begin
        perform zeus_ide_besluta(ide, 'mer_research', 'En rond till innan The board svarat.');
        msg := 'en ny rond startades innan The board svarat';
      exception when others then null;
      end;
    end if;
    if msg is null then
      svar := zeus_ide_besluta(ide, 'avslagen', null);
      if (select status from zeus_ideer where id = ide) <> 'avslagen' then msg := 'idén avslogs inte'; end if;
    end if;
    if msg is null then
      begin
        perform zeus_ide_godkann(ide, v_sha, 0, 0, 0, array[]::text[], null);
        msg := 'en avslagen idé gick att godkänna';
      exception when others then null;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'mer research ger en ny rond med ägarens fråga; en avslagen idé kan inte godkännas';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'veckobevakningen är schemalagd och The board finns i katalogen';
  ok := exists (select 1 from agent_schedules where name = 'Idébevakning (måndag)' and enabled and run_dow = 1
                  and goal ~ '\[IDÉBEVAKNING\]')
    and exists (select 1 from zeus_rad_skills where id = 'the-board' and roll = 'board' and aktiv);
  detalj := case when ok then 'ok' else 'schemat eller The board saknas' end; return next;

  test := 'rättigheter: bara ägaren beslutar, ingen skriver tabellerna direkt, anon ser inget';
  ok := not has_function_privilege('service_role', 'zeus_ide_godkann(uuid,text,numeric,numeric,numeric,text[],text,numeric)', 'execute')
    and not has_function_privilege('service_role', 'zeus_ide_besluta(uuid,text,text)', 'execute')
    and not has_function_privilege('anon', 'zeus_ide_skapa(text,jsonb,uuid)', 'execute')
    and not has_table_privilege('authenticated', 'zeus_ideer', 'insert')
    and not has_table_privilege('service_role', 'zeus_projektmandat', 'insert')
    and not has_table_privilege('anon', 'zeus_ide_status', 'select')
    and not has_table_privilege('anon', 'zeus_ideer', 'select');
  detalj := case when ok then 'ok' else 'en rättighet är öppen' end; return next;
end $$;
