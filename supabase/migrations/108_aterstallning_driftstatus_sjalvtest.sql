-- 108: Självtesten för 107. Projekt skapas som i 082 (idé, The board,
-- mandat med publicera). Historiska utfall läggs in direkt med vaktens
-- sessionsflagga. Varje fall rullas tillbaka.

-- Hjälp: ett pågående bygguppdrag i ett publicerat projekt med publicera i mandatet.
create or replace function zeus_at_test_projekt(p_namn text)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  kort jsonb := jsonb_build_object(
    'problem', 'Frisörer tappar bokningar.', 'malgrupp', 'Svenska frisörsalonger',
    'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Frågor i forum', 'kalla', 'forum', 'url', 'https://example.com/a')),
    'konkurrenter', 'Två verktyg', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Få köpare',
    'stoppvillkor', 'Ingen försäljning efter 300 kr');
  svar jsonb;
  ide uuid;
  rad uuid;
  v_sha text;
  pid uuid;
  tid uuid;
begin
  perform set_config('request.jwt.claims', owner_claims, true);
  svar := zeus_ide_skapa(p_namn, kort, null);
  ide := (svar ->> 'ide_id')::uuid; rad := (svar ->> 'rad_id')::uuid;
  perform set_config('request.jwt.claims', '', true);
  update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = rad;
  select x.sha into v_sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1;
  perform set_config('request.jwt.claims', owner_claims, true);
  pid := (zeus_ide_godkann(ide, v_sha, 60, 0, 0, array['publicera', 'organiskt'], null, 0) ->> 'project_id')::uuid;
  perform set_config('request.jwt.claims', '', true);
  select id into tid from agent_tasks where projekt_id = pid;
  update agent_tasks set status = 'running' where id = tid;
  perform zeus_projekt_publicerad(pid, 'prj_t', 'https://' || (select slug from board_projects where id = pid) || '.exempel.se');
  return tid;
end $$;

-- Hjälp: nästa bygguppdrag i samma projekt (det förra avslutas).
create or replace function zeus_at_test_nasta(p_task uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  pid uuid := (select projekt_id from agent_tasks where id = p_task);
  tid uuid;
begin
  perform set_config('request.jwt.claims', '', true);
  update agent_tasks set status = 'completed' where id = p_task;
  update zeus_installningar set varde = '5' where nyckel = 'projekt.uppdrag_per_dygn';
  tid := zeus_projekt_uppdrag(pid, 'bygg');
  if tid is null then
    raise exception 'zeus_at_test_nasta: inget nytt bygguppdrag';
  end if;
  update agent_tasks set status = 'running' where id = tid;
  return tid;
end $$;

-- Hjälp: ett utfall för ett uppdrag, n timmar sedan.
create or replace function zeus_at_test_utfall(p_task uuid, p_steg text, p_utfall text, p_commit text, p_timmar int)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform set_config('zeus.utfall_fn', '1', true);
  insert into zeus_utfall (nyckel, task_id, rot_task_id, project_id, forsok, steg, utfall, kategori, orsak, belagg, created_at)
  values ('attest:' || p_task || ':' || p_steg || ':' || p_utfall || ':' || coalesce(p_commit, '-') || ':' || p_timmar,
          p_task, p_task, (select projekt_id from agent_tasks where id = p_task), 1, p_steg, p_utfall,
          case when p_utfall = 'lyckad' then null when p_utfall = 'blockerad' then 'mandat'
               when p_steg = 'efterkontroll' then 'efterkontroll' else 'annat' end,
          case when p_utfall = 'lyckad' then null else 'startsidan svarade 500' end,
          case when p_commit is null then '{}' else jsonb_build_object('commit', p_commit) end,
          now() - make_interval(hours => p_timmar));
  perform set_config('zeus.utfall_fn', '', true);
end $$;

revoke execute on function zeus_at_test_projekt(text) from public, anon, authenticated, service_role;
revoke execute on function zeus_at_test_nasta(uuid) from public, anon, authenticated, service_role;
revoke execute on function zeus_at_test_utfall(uuid, text, text, text, int) from public, anon, authenticated, service_role;

-- Kör: select * from zeus_selftest_aterstallning();
create or replace function zeus_selftest_aterstallning()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  anna_claims text := '{"role":"authenticated","email":"annan@example.com","sub":"00000000-0000-0000-0000-000000000001"}';
  agent_claims text := '{"role":"service_role"}';
  c_a text := repeat('a', 40);
  c_b text := repeat('b', 40);
  c_c text := repeat('c', 40);
  c_d text := repeat('d', 40);
  c_r text := repeat('e', 40);
  msg text;
  svar jsonb;
  t1 uuid;
  t2 uuid;
  t3 uuid;
  annan uuid;
begin
  -- 1. Målet: senaste lyckade efterkontrollen i samma projekt från ett annat uppdrag.
  msg := null;
  begin
    t1 := zeus_at_test_projekt('Bokningsapp A för frisörer');
    annan := zeus_at_test_projekt('Bokningsapp B för frisörer');
    perform zeus_at_test_utfall(t1, 'efterkontroll', 'lyckad', c_a, 30);
    perform zeus_at_test_utfall(annan, 'efterkontroll', 'lyckad', c_d, 1);  -- annat projekt, nyare
    t2 := zeus_at_test_nasta(t1);
    perform zeus_at_test_utfall(t2, 'efterkontroll', 'lyckad', c_b, 20);
    t3 := zeus_at_test_nasta(t2);
    perform zeus_at_test_utfall(t3, 'efterkontroll', 'misslyckad', c_c, 1);
    perform zeus_at_test_utfall(t3, 'efterkontroll', 'lyckad', c_c, 2);  -- det egna uppdraget räknas aldrig
    perform set_config('request.jwt.claims', agent_claims, true);
    svar := zeus_aterstallning_borja(t3, c_c, jsonb_build_object('fel', array['startsidan svarade 500'],
                                       'url', 'https://x.exempel.se', 'nyckel', 'sk-ant-api03-SYNTETISKT0123456789'));
    if svar ->> 'status' <> 'pagar' or svar ->> 'mal_commit' <> c_b or (svar ->> 'mal_task_id')::uuid <> t2
       or (svar ->> 'ny')::boolean is not true then
      msg := 'fel mål: ' || svar::text;
    elsif (zeus_aterstallning_borja(t3, c_c, '{}') ->> 'ny')::boolean is not false
          or (select count(*) from zeus_aterstallningar where task_id = t3) <> 1 then
      msg := 'ett andra anrop gav en ny återställning';
    elsif (select incident::text from zeus_aterstallningar where task_id = t3) ~ 'SYNTETISKT' then
      msg := 'incidentbeläggen maskerades inte';
    elsif svar ? 'incident' then
      msg := 'svaret till workern innehöll incidenten';
    end if;
    -- Klar: projektets senaste commit blir återställningens, och raden låses.
    if msg is null then
      svar := zeus_aterstallning_klar(t3, c_r, true, jsonb_build_object('ok', true, 'url', 'https://x.exempel.se'));
      if svar ->> 'status' <> 'klar' or (select senaste_commit from zeus_projektbyggen
                                          where project_id = (select projekt_id from agent_tasks where id = t3)) <> c_r then
        msg := 'klar sparades inte: ' || svar::text;
      elsif (zeus_aterstallning_klar(t3, c_a, false, null) ->> 'redan')::boolean is not true
            or (select status from zeus_aterstallningar where task_id = t3) <> 'klar' then
        msg := 'en avslutad återställning kunde ändras';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'återställning: senaste verifierade release i samma projekt, idempotent, maskerad incident, låst när klar';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Utan verifierad release: ingen_release, inget mål.
  msg := null;
  begin
    t1 := zeus_at_test_projekt('Bokningsapp C för frisörer');
    perform zeus_at_test_utfall(t1, 'efterkontroll', 'misslyckad', c_a, 1);
    perform set_config('request.jwt.claims', agent_claims, true);
    svar := zeus_aterstallning_borja(t1, c_a, '{}');
    if svar ->> 'status' <> 'ingen_release' or svar ->> 'mal_commit' is not null then
      msg := 'utan release blev det ' || svar::text;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'återställning: utan verifierad release pushas inget (ingen_release)';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Spärrar: av, pausat projekt, avslutat uppdrag, fel roll, ogiltig commit.
  msg := null;
  begin
    t1 := zeus_at_test_projekt('Bokningsapp D för frisörer');
    perform zeus_at_test_utfall(t1, 'efterkontroll', 'misslyckad', c_a, 1);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '"av"' where nyckel = 'projekt.aterstallning';
    perform set_config('request.jwt.claims', agent_claims, true);
    begin
      perform zeus_aterstallning_borja(t1, c_a, '{}');
      msg := 'återställningen gick fast den var avstängd';
    exception when others then if sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '"pa"' where nyckel = 'projekt.aterstallning';
    if msg is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_projekt_pausa((select projekt_id from agent_tasks where id = t1), true);
      perform set_config('request.jwt.claims', agent_claims, true);
      begin
        perform zeus_aterstallning_borja(t1, c_a, '{}');
        msg := 'ett pausat projekt återställdes';
      exception when others then if sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
      end;
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_projekt_pausa((select projekt_id from agent_tasks where id = t1), false);
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', agent_claims, true);
      begin
        perform zeus_aterstallning_borja(t1, 'inte-en-commit', '{}');
        msg := 'en ogiltig commit godtogs';
      exception when others then if sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
      end;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      begin
        perform zeus_aterstallning_borja(t1, c_a, '{}');
        msg := 'ägarens session kunde börja en återställning';
      exception when others then if sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
      end;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', '', true);
      update agent_tasks set status = 'completed' where id = t1;
      perform set_config('request.jwt.claims', agent_claims, true);
      begin
        perform zeus_aterstallning_borja(t1, c_a, '{}');
        msg := 'ett avslutat uppdrag kunde återställa';
      exception when others then if sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'återställning: av, pausat projekt, ogiltig commit, fel roll och avslutat uppdrag nekas';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 4. Vakten och rättigheterna.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    begin
      insert into zeus_drift_migrationsmarkorer (nummer, objekt, typ, belagg) values ('999', 'public.x', 'tabell', 'y');
      msg := 'markörtabellen kunde skrivas direkt';
    exception when others then if sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
    end;
    if msg is null and (has_function_privilege('anon', 'zeus_aterstallning_borja(uuid, text, jsonb)', 'execute')
                        or has_function_privilege('authenticated', 'zeus_aterstallning_borja(uuid, text, jsonb)', 'execute')
                        or has_function_privilege('authenticated', 'zeus_aterstallning_klar(uuid, text, boolean, jsonb)', 'execute')
                        or has_function_privilege('authenticated', 'zeus_drift_rapportera(uuid, text, text, text[], text)', 'execute')
                        or has_function_privilege('service_role', 'zeus_driftstatus()', 'execute')
                        or has_function_privilege('anon', 'zeus_driftstatus()', 'execute')
                        or has_table_privilege('anon', 'zeus_aterstallningar', 'select')
                        or has_table_privilege('authenticated', 'zeus_aterstallningar', 'insert')) then
      msg := 'fel rättigheter på 107:s funktioner eller tabeller';
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', anna_claims, true);
      begin
        perform zeus_driftstatus();
        msg := 'en annan inloggad såg driftstatusen';
      exception when others then if sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'vakt och rättigheter: bara funktionerna skriver, bara exekveraren återställer, bara ägaren ser driften';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
end $$;

-- Kör: select * from zeus_selftest_driftstatus();
create or replace function zeus_selftest_driftstatus()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  c_a text := repeat('a', 40);
  c_b text := repeat('b', 40);
  msg text;
  s jsonb;
  w uuid;
  t1 uuid;
  t2 uuid;
  lage text;
begin
  -- 1. Worker och commit: konfigurerad, ok, inaktuell och fel.
  msg := null;
  begin
    -- Bara testets egen worker; de riktiga raderna rörs aldrig (ingen UPDATE utan WHERE).
    perform set_config('request.jwt.claims', '', true);
    insert into agent_workers (name, enabled) values ('zeus-drifttest', true) returning id into w;
    perform set_config('request.jwt.claims', owner_claims, true);
    s := zeus_driftstatus();
    if (select x ->> 'lage' from jsonb_array_elements(s -> 'delar') x where x ->> 'del' = 'worker' and x -> 'varde' ->> 'namn' = 'zeus-drifttest') <> 'konfigurerad'
       or (select x ->> 'lage' from jsonb_array_elements(s -> 'delar') x where x ->> 'del' = 'commit' and x -> 'varde' ->> 'namn' = 'zeus-drifttest') <> 'konfigurerad' then
      msg := 'en ny worker utan puls och rapport var inte konfigurerad: ' || (s -> 'delar')::text;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', '', true);
      update agent_workers set last_seen_at = now() where id = w;
      perform set_config('request.jwt.claims', agent_claims, true);
      perform zeus_drift_rapportera(w, c_a, c_a, array['040_matning'], null);
      perform set_config('request.jwt.claims', owner_claims, true);
      s := zeus_driftstatus();
      if (select x ->> 'lage' from jsonb_array_elements(s -> 'delar') x where x ->> 'del' = 'worker' and x -> 'varde' ->> 'namn' = 'zeus-drifttest') <> 'ok'
         or (select x ->> 'lage' from jsonb_array_elements(s -> 'delar') x where x ->> 'del' = 'commit' and x -> 'varde' ->> 'namn' = 'zeus-drifttest') <> 'ok' then
        msg := 'puls och samma commit gav inte ok';
      end if;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', agent_claims, true);
      perform zeus_drift_rapportera(w, c_b, c_a, null, null);
      perform set_config('request.jwt.claims', '', true);
      update agent_workers set last_seen_at = now() - interval '10 minutes' where id = w;
      perform set_config('zeus.aterstallning_fn', '1', true);
      update zeus_drift_rapporter set olika_sedan = now() - interval '20 minutes' where worker_id = w;
      perform set_config('zeus.aterstallning_fn', '', true);
      perform set_config('request.jwt.claims', owner_claims, true);
      s := zeus_driftstatus();
      if (select x ->> 'lage' from jsonb_array_elements(s -> 'delar') x where x ->> 'del' = 'worker' and x -> 'varde' ->> 'namn' = 'zeus-drifttest') <> 'inaktuell'
         or (select x ->> 'lage' from jsonb_array_elements(s -> 'delar') x where x ->> 'del' = 'commit' and x -> 'varde' ->> 'namn' = 'zeus-drifttest') <> 'inaktuell' then
        msg := 'gammal puls och fel commit i 20 min gav inte inaktuell';
      elsif (select migrationer_onskade from zeus_drift_rapporter where worker_id = w) <> array['040_matning'] then
        msg := 'en rapport utan migrationer tömde listan';
      end if;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', agent_claims, true);
      perform zeus_drift_rapportera(w, null, null, null, 'local_changes');
      perform set_config('request.jwt.claims', owner_claims, true);
      s := zeus_driftstatus();
      if (select x ->> 'lage' from jsonb_array_elements(s -> 'delar') x where x ->> 'del' = 'commit' and x -> 'varde' ->> 'namn' = 'zeus-drifttest') <> 'fel' then
        msg := 'en stoppad kodkontroll gav inte fel';
      end if;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', agent_claims, true);
      begin
        perform zeus_drift_rapportera(w, c_a, c_a, null, 'fatal: https://token@github.com/x');
        msg := 'rå git-utdata godtogs som fel';
      exception when others then null;
      end;
      begin
        perform zeus_drift_rapportera(w, c_a, c_a, array['040_matning; drop table x'], null);
        msg := 'en ogiltig migration godtogs';
      exception when others then if sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'driftstatus: worker och commit är konfigurerad, ok, inaktuell och fel; bara fasta felorsaker';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Migrationer: namn med och utan nummer, markörer som finns, resten saknas.
  msg := null;
  begin
    if zeus_drift_migrationer_saknas(array['040_matning', '049_radet', '105_larande', '080_utskick_leverans_sjalvtest',
                                           '079_utskick_leverans', '998_finns_inte'],
                                     array['matning', '049_radet', 'larande', 'utskick_leverans_sjalvtest_080'])
       <> array['998_finns_inte'] then
      msg := 'jämförelsen gav ' || zeus_drift_migrationer_saknas(array['040_matning', '049_radet', '105_larande',
               '080_utskick_leverans_sjalvtest', '079_utskick_leverans', '998_finns_inte'],
               array['matning', '049_radet', 'larande', 'utskick_leverans_sjalvtest_080'])::text;
    end if;
    if msg is null then
      perform set_config('zeus.aterstallning_fn', '1', true);
      insert into zeus_drift_migrationsmarkorer (nummer, objekt, typ, belagg) values ('998', 'public.finns_inte', 'tabell', 'självtest');
      perform set_config('zeus.aterstallning_fn', '', true);
      if zeus_drift_migrationer_saknas(array['998_finns_inte'], '{}') <> array['998_finns_inte'] then
        msg := 'en markör utan objekt räknades som körd';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'driftstatus: migrationer jämförs efter nummer och namn, en markör räknas bara när objektet finns';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Verifierad körning och deployment: konfigurerad, ok, inaktuell, fel och återställd.
  msg := null;
  begin
    t1 := zeus_at_test_projekt('Bokningsapp E för frisörer');
    perform set_config('request.jwt.claims', owner_claims, true);
    s := zeus_driftstatus();
    lage := (select x ->> 'lage' from jsonb_array_elements(s -> 'delar') x where x ->> 'del' = 'deployment'
              and x -> 'varde' ->> 'slug' = (select slug from zeus_projektbyggen where project_id = (select projekt_id from agent_tasks where id = t1)));
    if lage is distinct from 'konfigurerad' then
      msg := 'ett publicerat projekt utan efterkontroll var ' || coalesce(lage, 'null');
    end if;
    if msg is null then
      perform zeus_at_test_utfall(t1, 'efterkontroll', 'lyckad', c_a, 24 * 10);
      perform set_config('request.jwt.claims', owner_claims, true);
      s := zeus_driftstatus();
      if (select x ->> 'lage' from jsonb_array_elements(s -> 'delar') x where x ->> 'del' = 'deployment'
           and x -> 'varde' ->> 'commit' = c_a) <> 'inaktuell' then
        msg := 'en efterkontroll för tio dagar sedan var inte inaktuell';
      end if;
    end if;
    if msg is null then
      t2 := zeus_at_test_nasta(t1);
      perform zeus_at_test_utfall(t2, 'efterkontroll', 'misslyckad', c_b, 0);
      perform zeus_at_test_utfall(t2, 'leverans', 'misslyckad', c_b, 0);
      perform set_config('request.jwt.claims', owner_claims, true);
      s := zeus_driftstatus();
      if (select x ->> 'lage' from jsonb_array_elements(s -> 'delar') x where x ->> 'del' = 'deployment'
           and x -> 'varde' ->> 'commit' = c_b) <> 'fel'
         or (select x ->> 'lage' from jsonb_array_elements(s -> 'delar') x where x ->> 'del' = 'verifierad_korning') <> 'fel' then
        msg := 'en misslyckad efterkontroll gav inte fel';
      end if;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', agent_claims, true);
      perform zeus_aterstallning_borja(t2, c_b, '{}');
      perform zeus_aterstallning_klar(t2, repeat('e', 40), true, '{"ok": true}');
      perform set_config('request.jwt.claims', owner_claims, true);
      s := zeus_driftstatus();
      if (select x ->> 'lage' from jsonb_array_elements(s -> 'delar') x where x ->> 'del' = 'deployment'
           and x -> 'varde' ->> 'commit' = c_b) <> 'ok' then
        msg := 'en lyckad återställning gav inte ok: ' || (s -> 'delar')::text;
      end if;
    end if;
    if msg is null then
      perform zeus_at_test_utfall(t2, 'leverans', 'lyckad', c_b, 0);
      perform zeus_at_test_utfall(t2, 'uppdrag', 'blockerad', null, 0);
      perform set_config('request.jwt.claims', owner_claims, true);
      s := zeus_driftstatus();
      if (select x ->> 'lage' from jsonb_array_elements(s -> 'delar') x where x ->> 'del' = 'verifierad_korning') <> 'ok' then
        msg := 'en lyckad leverans (och ett blockerat uppdrag efter) gav inte ok';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'driftstatus: körning och deployment är konfigurerad, ok, inaktuell, fel och ok efter lyckad återställning';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 4. Formen följer kontraktet: fem lägen, kända delar, gränserna.
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    s := zeus_driftstatus();
    if (s ->> 'version')::int <> 1 or s -> 'granser' <> zeus_drift_granser()
       or (select array_agg(k order by k) from jsonb_object_keys(s -> 'sammanfattning') k)
          <> array['fel', 'inaktuell', 'konfigurerad', 'ok', 'saknas'] then
      msg := 'huvudet följer inte kontraktet: ' || (s - 'delar')::text;
    elsif exists (select 1 from jsonb_array_elements(s -> 'delar') x
                   where x ->> 'lage' not in ('konfigurerad', 'ok', 'inaktuell', 'fel', 'saknas')
                      or x ->> 'del' not in ('worker', 'commit', 'migrationer', 'verifierad_korning', 'deployment', 'sjalvtester')
                      or not (x ? 'varde' and x ? 'kontrollerad_at' and x ? 'kalla' and x ? 'detalj')) then
      msg := 'en del följer inte kontraktet';
    elsif (select count(distinct x ->> 'del') from jsonb_array_elements(s -> 'delar') x) <> 6 then
      msg := 'alla sex delar finns inte med';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'driftstatus: formen följer contracts/drift/driftstatus.schema.json';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
end $$;

revoke execute on function zeus_selftest_aterstallning() from public, anon, authenticated;
grant execute on function zeus_selftest_aterstallning() to service_role;
revoke execute on function zeus_selftest_driftstatus() from public, anon, authenticated;
grant execute on function zeus_selftest_driftstatus() to service_role;
