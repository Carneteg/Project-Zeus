-- 503: mandatprovet (334) får det mätkontrakt som 466 kräver (nattpasset rött sedan 2026-12-18).
-- Bara fixturerna ändras: inga kontroller, spärrar eller regler. Kräver 466. Kör i en transaktion.
create function pg_temp.byt_503(p_fn text, p_fore text, p_efter text, p_kalla text) returns void language plpgsql as $f$
declare d text; s text; h text;
begin
  select pg_get_functiondef(p.oid), p.prosrc, md5(p.prosrc) into strict d, s, h
    from pg_proc p where p.oid = ('public.' || p_fn)::regprocedure;
  if h = p_efter then return; end if;
  if h <> p_fore then raise exception '503: okänd källa för % (md5 %). Ingenting ändrat.', p_fn, h; end if;
  execute replace(d, s, p_kalla);
  if (select md5(prosrc) from pg_proc where oid = ('public.' || p_fn)::regprocedure) <> p_efter then
    raise exception '503: fel resultat för %', p_fn;
  end if;
end $f$;
do $k$
begin
  perform pg_temp.byt_503('zeus_selftest_mandat_tillagg_334()', '099f3f013e8f4cd27e71d31149f304f5', '71552757725d6a4aa3d2c8ff595de397', $p503$
declare
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  annan text := '{"role":"authenticated","email":"nagon.annan@example.com","sub":"00000000-0000-0000-0000-000000000001"}';
  msg text;
  pid uuid;
  pid2 uuid;
  ide uuid;
  svar jsonb;
  n int;
begin
  -- 1. Tomt basmandat: tillater false; ägaren lägger tillägg; tillater true för de handlingarna.
  msg := null;
  begin
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status)
    values ('Självtest 334 A', 'Fixtur för mandattillägg 334. Rullas tillbaka.', 'aktiv')
    returning id into pid;
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values ((select id from zeus_workspaces where slug = 'zeus'), 'Självtest 334 A',
            '{"problem":"Prov för 334."}'::jsonb, 'import', 'godkand', pid)
    returning id into ide;
    -- 503: 466 kräver klass, mätmål och mätkontrakt för salja och organiskt.
    update board_projects set projektklass = 'intakt' where id = pid;
    insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek,
                                    budget_verktyg_sek, budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla, intakt_modell, primart_matt, mal, matkontrakt)
    values (pid, ide, null, null, 0, 0, 0, 0, '{}'::text[], 'Prov för 334.', 'import', 'abonnemang', 'prov', 'prov', jsonb_build_object('besok','prov','start','prov','anmalan','prov','konto','prov','aktiv','prov','utm','prov','kalla','prov'));
    perform set_config('zeus.ide_fn', '', true);
    if zeus_projekt_mandat_tillater(pid, 'publicera')
       or zeus_projekt_mandat_tillater(pid, 'organiskt')
       or zeus_projekt_mandat_tillater(pid, 'salja') then
      msg := 'tomt basmandat tillät handling';
    end if;
    if msg is null then
      svar := zeus_projektmandat_tillagg_lagg(pid, array['publicera', 'organiskt', 'salja'], 'Självtest 334');
      if svar ->> 'id' is null then msg := 'tillägget saknade id'; end if;
    end if;
    if msg is null then
      if not zeus_projekt_mandat_tillater(pid, 'publicera') then msg := 'publicera nekades efter tillägg';
      elsif not zeus_projekt_mandat_tillater(pid, 'organiskt') then msg := 'organiskt nekades efter tillägg';
      elsif not zeus_projekt_mandat_tillater(pid, 'salja') then msg := 'salja nekades efter tillägg';
      elsif zeus_projekt_mandat_tillater(pid, 'annonser') then msg := 'annonser tilläts utan tillägg';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '1. tomt basmandat nekas; ägarens tillägg öppnar publicera, organiskt och salja';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Basmandat med handling: tillater true utan tillägg; tillägg lägger till fler.
  msg := null;
  begin
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status)
    values ('Självtest 334 B', 'Fixtur för mandattillägg 334. Rullas tillbaka.', 'aktiv')
    returning id into pid;
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values ((select id from zeus_workspaces where slug = 'zeus'), 'Självtest 334 B',
            '{"problem":"Prov för 334."}'::jsonb, 'import', 'godkand', pid)
    returning id into ide;
    -- 503: 466 kräver klass, mätmål och mätkontrakt för salja och organiskt.
    update board_projects set projektklass = 'intakt' where id = pid;
    insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek,
                                    budget_verktyg_sek, budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla, intakt_modell, primart_matt, mal, matkontrakt)
    values (pid, ide, null, null, 0, 0, 0, 0, array['publicera']::text[], 'Prov för 334.', 'import', 'abonnemang', 'prov', 'prov', jsonb_build_object('besok','prov','start','prov','anmalan','prov','konto','prov','aktiv','prov','utm','prov','kalla','prov'));
    perform set_config('zeus.ide_fn', '', true);
    if not zeus_projekt_mandat_tillater(pid, 'publicera') then msg := 'basmandat publicera nekades'; end if;
    if msg is null and zeus_projekt_mandat_tillater(pid, 'salja') then msg := 'salja tilläts utan tillägg'; end if;
    if msg is null then
      perform zeus_projektmandat_tillagg_lagg(pid, array['salja'], 'Självtest 334 B');
      if not zeus_projekt_mandat_tillater(pid, 'salja') then msg := 'salja nekades efter tillägg'; end if;
      if not zeus_projekt_mandat_tillater(pid, 'publicera') then msg := 'bas publicera försvann'; end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '2. basmandat gäller kvar; tillägg lägger till handling utan att skriva över';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Bara ägaren får lägga tillägg.
  msg := null;
  begin
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status)
    values ('Självtest 334 C', 'Fixtur för mandattillägg 334. Rullas tillbaka.', 'aktiv')
    returning id into pid;
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values ((select id from zeus_workspaces where slug = 'zeus'), 'Självtest 334 C',
            '{"problem":"Prov för 334."}'::jsonb, 'import', 'godkand', pid)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek,
                                    budget_verktyg_sek, budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
    values (pid, ide, null, null, 0, 0, 0, 0, '{}'::text[], 'Prov för 334.', 'import');
    perform set_config('zeus.ide_fn', '', true);
    perform set_config('request.jwt.claims', annan, true);
    begin
      perform zeus_projektmandat_tillagg_lagg(pid, array['publicera'], 'ska nekas');
      msg := 'annan inloggad fick lägga tillägg';
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', '', true);
    begin
      perform zeus_projektmandat_tillagg_lagg(pid, array['publicera'], 'ska nekas');
      msg := coalesce(msg, 'utan session fick lägga tillägg');
    exception when others then null;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '3. bara ägaren lägger tillägg';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 4. Tabellen är INSERT-only; direkt INSERT utan flagga nekas.
  msg := null;
  begin
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status)
    values ('Självtest 334 D', 'Fixtur för mandattillägg 334. Rullas tillbaka.', 'aktiv')
    returning id into pid;
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values ((select id from zeus_workspaces where slug = 'zeus'), 'Självtest 334 D',
            '{"problem":"Prov för 334."}'::jsonb, 'import', 'godkand', pid)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek,
                                    budget_verktyg_sek, budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
    values (pid, ide, null, null, 0, 0, 0, 0, '{}'::text[], 'Prov för 334.', 'import');
    perform set_config('zeus.ide_fn', '', true);
    svar := zeus_projektmandat_tillagg_lagg(pid, array['publicera'], 'D');
    begin
      update zeus_projektmandat_tillagg set kommentar = 'ändrad' where id = (svar ->> 'id')::uuid;
      msg := 'UPDATE av tillägg gick igenom';
    exception when others then null;
    end;
    if msg is null then
      begin
        delete from zeus_projektmandat_tillagg where id = (svar ->> 'id')::uuid;
        msg := 'DELETE av tillägg gick igenom';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        insert into zeus_projektmandat_tillagg (project_id, mandat) values (pid, array['salja']);
        msg := 'direkt INSERT utan flagga gick igenom';
      exception when others then null;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '4. tilläggstabellen tar bara INSERT via lagg-funktionen';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 5. Pausat projekt: tillater false trots tillägg.
  msg := null;
  begin
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status)
    values ('Självtest 334 E', 'Fixtur för mandattillägg 334. Rullas tillbaka.', 'aktiv')
    returning id into pid;
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values ((select id from zeus_workspaces where slug = 'zeus'), 'Självtest 334 E',
            '{"problem":"Prov för 334."}'::jsonb, 'import', 'godkand', pid)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek,
                                    budget_verktyg_sek, budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
    values (pid, ide, null, null, 0, 0, 0, 0, '{}'::text[], 'Prov för 334.', 'import');
    perform set_config('zeus.ide_fn', '', true);
    perform zeus_projektmandat_tillagg_lagg(pid, array['publicera'], 'E');
    update board_projects set status = 'pausad' where id = pid;
    if zeus_projekt_mandat_tillater(pid, 'publicera') then msg := 'pausat projekt fick publicera'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '5. pausat projekt får ingenting trots tillägg';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 6. Utan basmandat: lagg nekas.
  msg := null;
  begin
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status)
    values ('Självtest 334 F', 'Fixtur för mandattillägg 334. Rullas tillbaka.', 'aktiv')
    returning id into pid;
    begin
      perform zeus_projektmandat_tillagg_lagg(pid, array['publicera'], 'F');
      msg := 'tillägg utan basmandat godtogs';
    exception when others then null;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '6. tillägg utan basmandat nekas';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 7. Ogiltigt mandat och annonser utan budget nekas.
  msg := null;
  begin
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status)
    values ('Självtest 334 G', 'Fixtur för mandattillägg 334. Rullas tillbaka.', 'aktiv')
    returning id into pid;
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values ((select id from zeus_workspaces where slug = 'zeus'), 'Självtest 334 G',
            '{"problem":"Prov för 334."}'::jsonb, 'import', 'godkand', pid)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek,
                                    budget_verktyg_sek, budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
    values (pid, ide, null, null, 0, 0, 0, 0, '{}'::text[], 'Prov för 334.', 'import');
    perform set_config('zeus.ide_fn', '', true);
    begin
      perform zeus_projektmandat_tillagg_lagg(pid, array['skicka_pengar'], 'G');
      msg := 'okänt mandat godtogs';
    exception when others then null;
    end;
    if msg is null then
      begin
        perform zeus_projektmandat_tillagg_lagg(pid, array['publicera', null], 'G');
        msg := 'mandat med NULL-element godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_projektmandat_tillagg_lagg(pid, array['annonser'], 'G');
        msg := 'annonser utan basbudget godtogs';
      exception when others then null;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '7. ogiltigt mandat och NULL-element nekas; annonser utan basbudget nekas';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 8. Flera tillägg staplas (union av handlingar).
  msg := null;
  begin
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status)
    values ('Självtest 334 H', 'Fixtur för mandattillägg 334. Rullas tillbaka.', 'aktiv')
    returning id into pid;
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values ((select id from zeus_workspaces where slug = 'zeus'), 'Självtest 334 H',
            '{"problem":"Prov för 334."}'::jsonb, 'import', 'godkand', pid)
    returning id into ide;
    -- 503: 466 kräver klass, mätmål och mätkontrakt för salja och organiskt.
    update board_projects set projektklass = 'intakt' where id = pid;
    insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek,
                                    budget_verktyg_sek, budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla, intakt_modell, primart_matt, mal, matkontrakt)
    values (pid, ide, null, null, 0, 0, 0, 0, '{}'::text[], 'Prov för 334.', 'import', 'abonnemang', 'prov', 'prov', jsonb_build_object('besok','prov','start','prov','anmalan','prov','konto','prov','aktiv','prov','utm','prov','kalla','prov'));
    perform set_config('zeus.ide_fn', '', true);
    perform zeus_projektmandat_tillagg_lagg(pid, array['publicera'], 'H1');
    perform zeus_projektmandat_tillagg_lagg(pid, array['salja'], 'H2');
    select count(*) into n from zeus_projektmandat_tillagg where project_id = pid;
    if n <> 2 then msg := 'förväntade 2 tilläggsrader, fick ' || n; end if;
    if msg is null then
      if not zeus_projekt_mandat_tillater(pid, 'publicera')
         or not zeus_projekt_mandat_tillater(pid, 'salja') then
        msg := 'staplade tillägg lästes inte';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '8. flera tillägg staplas och läses som union';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 9. ACL: tillater öppen för authenticated/service_role; lagg bara authenticated; guard stängd.
  msg := null;
  begin
    if not has_function_privilege('authenticated', 'zeus_projekt_mandat_tillater(uuid,text)', 'execute')
       or not has_function_privilege('service_role', 'zeus_projekt_mandat_tillater(uuid,text)', 'execute') then
      msg := 'tillater saknar execute';
    elsif has_function_privilege('anon', 'zeus_projekt_mandat_tillater(uuid,text)', 'execute') then
      msg := 'anon har tillater';
    elsif not has_function_privilege('authenticated',
              'zeus_projektmandat_tillagg_lagg(uuid,text[],text)', 'execute') then
      msg := 'authenticated saknar lagg';
    elsif has_function_privilege('anon',
              'zeus_projektmandat_tillagg_lagg(uuid,text[],text)', 'execute')
       or has_function_privilege('service_role',
              'zeus_projektmandat_tillagg_lagg(uuid,text[],text)', 'execute') then
      msg := 'lagg öppen för fel roll';
    elsif has_function_privilege('authenticated', 'zeus_projektmandat_tillagg_guard()', 'execute') then
      msg := 'guard är anropbar';
    elsif not has_table_privilege('authenticated', 'zeus_projektmandat_tillagg', 'select')
       or has_table_privilege('authenticated', 'zeus_projektmandat_tillagg', 'insert') then
      msg := 'tabellrättigheter fel';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '9. ACL för tillater, lagg, guard och tabellen';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 10. Definitionen av tillater är 334:s (md5) och tabellen finns.
  msg := null;
  begin
    if md5(pg_get_functiondef('zeus_projekt_mandat_tillater(uuid,text)'::regprocedure))
         is distinct from '28801eb26cd7c2ba82aa4ac3d129b586' then
      msg := 'tillater har fel md5';
    elsif to_regclass('public.zeus_projektmandat_tillagg') is null then
      msg := 'tabellen saknas';
    elsif to_regprocedure('public.zeus_projektmandat_tillagg_lagg(uuid,text[],text)') is null then
      msg := 'lagg saknas';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '10. tillater, tabell och lagg är 334:s';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
end $p503$);
end $k$;
drop function pg_temp.byt_503(text,text,text,text);
