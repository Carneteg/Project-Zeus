-- 113: Självtestet för egen idé från en fil (111) beror inte längre på dygnets
-- riktiga underlag. 111 satte ide.underlag_per_dygn till 1; med riktiga
-- uppladdningar samma dygn nekades testets första underlag. Nu sätts taket till
-- dygnets antal + 1 inom det rullade blocket. Allt annat är som i 111.
-- Varje fall rullas tillbaka.

-- Kör: select * from zeus_selftest_ide_fran_fil();
create or replace function zeus_selftest_ide_fran_fil()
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
  sokvag text := gen_random_uuid() || '/offertmallar.md';
  msg text;
  svar jsonb;
  u uuid;
  tid uuid;
  t agent_tasks;
  ide uuid;
  riktiga int;
begin
  -- 1. Ägaren lämnar ett underlag: ett uppdrag vars mål bär id:t men aldrig filens namn, innehåll eller anteckning.
  msg := null;
  begin
    -- 113: fallet lämnar egna underlag; taket ligger över dygnets riktiga (rullas tillbaka).
    update zeus_installningar set varde = to_jsonb(least(20, (select count(*) from zeus_ide_underlag
                                                            where created_at > now() - interval '24 hours') + 5))
     where nyckel = 'ide.underlag_per_dygn';
    insert into storage.objects (bucket_id, name, metadata)
    values ('zeus-ideunderlag', sokvag, '{"size": 1200, "mimetype": "text/markdown"}');
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_underlag_skicka(sokvag, 'Hemlig anteckning om idén');
    u := (svar ->> 'underlag_id')::uuid;
    tid := (svar ->> 'task_id')::uuid;
    select * into t from agent_tasks where id = tid;
    if svar ->> 'status' <> 'vantar' or not exists (select 1 from zeus_ide_underlag where id = u and task_id = tid
                                                      and typ = 'md' and storlek = 1200 and filnamn = 'offertmallar.md') then
      msg := 'underlaget sparades inte rätt: ' || svar::text;
    elsif t.goal !~ ('^\[TEXTLÄGE\] \[IDÉUNDERLAG\] ' || u) or t.source <> 'ide_underlag' or t.status <> 'pending' then
      msg := 'uppdraget har fel mål, källa eller status';
    elsif t.goal ~ 'Hemlig' or t.goal ~ 'offertmallar' then
      msg := 'målet bär anteckningen eller filnamnet';
    elsif (select lage from zeus_ide_underlag_status where underlag_id = u) <> 'analyseras' then
      msg := 'vyn visar inte analyseras';
    end if;
    if msg is null then
      begin
        perform zeus_ide_underlag_skicka(sokvag, null);
        msg := 'samma fil lämnades två gånger';
      exception when others then null;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ägaren lämnar ett underlag: ett uppdrag utan filens innehåll, och samma fil bara en gång';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Nekas: någon annan, okänd fil, fel typ, för stor fil och dygnets tak.
  msg := null;
  begin
    insert into storage.objects (bucket_id, name, metadata) values
      ('zeus-ideunderlag', sokvag, '{"size": 1200, "mimetype": "text/markdown"}'),
      ('zeus-ideunderlag', '22222222-2222-4222-8222-222222222222/program.exe', '{"size": 10, "mimetype": "application/octet-stream"}'),
      ('zeus-ideunderlag', '33333333-3333-4333-8333-333333333333/forkladd.pdf', '{"size": 10, "mimetype": "text/plain"}'),
      ('zeus-ideunderlag', '44444444-4444-4444-8444-444444444444/stor.pdf', '{"size": 20971520, "mimetype": "application/pdf"}'),
      ('zeus-ideunderlag', '55555555-5555-4555-8555-555555555555/andra.txt', '{"size": 10, "mimetype": "text/plain; charset=utf-8"}');
    perform set_config('request.jwt.claims', other_claims, true);
    begin
      perform zeus_ide_underlag_skicka(sokvag, null);
      msg := 'någon annan än ägaren fick lämna ett underlag';
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    if msg is null then
      begin
        perform zeus_ide_underlag_skicka('77777777-7777-4777-8777-777777777777/finns-inte.txt', null);
        msg := 'en fil som inte finns i bucketen godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_ide_underlag_skicka('../' || sokvag, null);
        msg := 'en sökväg utanför mönstret godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_ide_underlag_skicka(split_part(sokvag, '/', 1) || '/Idé.md', null);
        msg := 'ett filnamn utanför ASCII godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_ide_underlag_skicka('22222222-2222-4222-8222-222222222222/program.exe', null);
        msg := 'en exe godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_ide_underlag_skicka('33333333-3333-4333-8333-333333333333/forkladd.pdf', null);
        msg := 'en pdf med fel filtyp godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_ide_underlag_skicka('44444444-4444-4444-8444-444444444444/stor.pdf', null);
        msg := 'en fil över 10 MB godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_ide_underlag_skicka(sokvag, repeat('x', 501));
        msg := 'en anteckning över 500 tecken godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      -- 113: taket sätts över dygnets riktiga underlag, så att testet prövar
      -- taket och inte driftens läge (samma räkning som zeus_ide_underlag_skicka).
      riktiga := (select count(*) from zeus_ide_underlag where created_at > now() - interval '24 hours');
      if riktiga + 1 > 20 then
        raise exception 'taket kan inte prövas nu: % riktiga underlag senaste dygnet och inställningens max är 20', riktiga;
      end if;
      update zeus_installningar set varde = to_jsonb(riktiga + 1) where nyckel = 'ide.underlag_per_dygn';
      perform zeus_ide_underlag_skicka(sokvag, null);
      begin
        perform zeus_ide_underlag_skicka('55555555-5555-4555-8555-555555555555/andra.txt', null);
        msg := 'dygnets tak höll inte';
      exception when others then
        if sqlerrm !~ 'ide.underlag_per_dygn' then msg := 'fel orsak vid taket: ' || sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'nekas: någon annan, okänd fil, fel sökväg, fel typ, för stor fil, lång anteckning och dygnets tak';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Agenten lämnar kortet: idén blir Tobias, kopplas till underlaget och räknas inte mot veckans tak.
  msg := null;
  begin
    -- 113: fallet lämnar egna underlag; taket ligger över dygnets riktiga (rullas tillbaka).
    update zeus_installningar set varde = to_jsonb(least(20, (select count(*) from zeus_ide_underlag
                                                            where created_at > now() - interval '24 hours') + 5))
     where nyckel = 'ide.underlag_per_dygn';
    insert into storage.objects (bucket_id, name, metadata)
    values ('zeus-ideunderlag', sokvag, '{"size": 1200, "mimetype": "text/markdown"}');
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_underlag_skicka(sokvag, null);
    u := (svar ->> 'underlag_id')::uuid;
    tid := (svar ->> 'task_id')::uuid;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    begin
      perform zeus_ide_skapa('Offertmallar för småföretag', kort, tid);
      msg := 'ett uppdrag som inte har startat fick lämna en idé';
    exception when others then null;
    end;
    if msg is null then
      update agent_tasks set status = 'running' where id = tid;
      perform set_config('request.jwt.claims', owner_claims, true);
      update zeus_installningar set varde = '0' where nyckel = 'ide.per_vecka';
      perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
      svar := zeus_ide_skapa('Offertmallar för småföretag', kort, tid);
      ide := (svar ->> 'ide_id')::uuid;
      if (select kalla from zeus_ideer where id = ide) <> 'tobias' then
        msg := 'idén är inte Tobias';
      elsif not exists (select 1 from zeus_ide_underlag where id = u and status = 'ide_skapad' and ide_id = ide) then
        msg := 'underlaget kopplades inte till idén';
      elsif not exists (select 1 from agent_tasks a join zeus_rad r on r.id = a.rad_id
                        where r.ide_id = ide and a.rad_roll = 'board') then
        msg := 'rådet och The board startade inte';
      elsif (select lage from zeus_ide_underlag_status where underlag_id = u) <> 'ide_skapad' then
        msg := 'vyn visar inte ide_skapad';
      end if;
    end if;
    if msg is null then
      begin
        perform zeus_ide_skapa('En idé till', kort, tid);
        msg := 'samma underlag gav två idéer';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_ide_underlag_ofullstandigt(tid, array['kostnad']);
        msg := 'ett underlag med idé blev ofullständigt';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_ide_skapa('Utan efterfrågan', kort - 'efterfragan', tid);
        msg := 'kortkravet gällde inte för underlaget';
      exception when others then null;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'agenten lämnar kortet: idén blir Tobias, kopplas till underlaget, startar rådet och räknas inte mot veckotaket';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 4. Ofullständigt: bara fältnamn, bara exekveraren, bara ett pågående uppdrag.
  msg := null;
  begin
    -- 113: fallet lämnar egna underlag; taket ligger över dygnets riktiga (rullas tillbaka).
    update zeus_installningar set varde = to_jsonb(least(20, (select count(*) from zeus_ide_underlag
                                                            where created_at > now() - interval '24 hours') + 5))
     where nyckel = 'ide.underlag_per_dygn';
    insert into storage.objects (bucket_id, name, metadata)
    values ('zeus-ideunderlag', sokvag, '{"size": 1200, "mimetype": "text/markdown"}');
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_underlag_skicka(sokvag, null);
    u := (svar ->> 'underlag_id')::uuid;
    tid := (svar ->> 'task_id')::uuid;
    update agent_tasks set status = 'running' where id = tid;
    begin
      perform zeus_ide_underlag_ofullstandigt(tid, array['efterfragan']);
      msg := 'ägaren fick rapportera som exekveraren';
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    if msg is null then
      begin
        perform zeus_ide_underlag_ofullstandigt(tid, array['Kunderna är frisörer i Malmö']);
        msg := 'fritext godtogs som fältnamn';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_ide_underlag_ofullstandigt(tid, array[]::text[]);
        msg := 'en tom lista godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      perform zeus_ide_underlag_ofullstandigt(tid, array['kostnad', 'efterfragan', 'kostnad']);
      if not exists (select 1 from zeus_ide_underlag where id = u and status = 'ofullstandigt'
                       and saknas = array['efterfragan', 'kostnad']) then
        msg := 'statusen eller fälten sparades fel';
      end if;
    end if;
    if msg is null then
      begin
        perform zeus_ide_skapa('Offertmallar för småföretag', kort, tid);
        msg := 'ett ofullständigt underlag gav en idé';
      exception when others then null;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ofullständigt: bara fältnamn, bara exekveraren, och underlaget låses';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 5. Vakterna: märkningen, tabellen och borttagning.
  msg := null;
  begin
    -- 113: fallet lämnar egna underlag; taket ligger över dygnets riktiga (rullas tillbaka).
    update zeus_installningar set varde = to_jsonb(least(20, (select count(*) from zeus_ide_underlag
                                                            where created_at > now() - interval '24 hours') + 5))
     where nyckel = 'ide.underlag_per_dygn';
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] [IDÉUNDERLAG] egen', (select id from zeus_workspaces where slug = 'zeus'));
      msg := 'ägaren skapade ett [IDÉUNDERLAG]-uppdrag direkt';
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    if msg is null then
      begin
        insert into zeus_ide_underlag (workspace_id, sokvag, filnamn, typ, storlek)
        values ((select id from zeus_workspaces where slug = 'zeus'), sokvag, 'offertmallar.md', 'md', 10);
        msg := 'exekveraren skrev ett underlag direkt';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] självtest', (select id from zeus_workspaces where slug = 'zeus'))
        returning id into tid;
        update agent_tasks set goal = goal || ' [IDÉUNDERLAG]' where id = tid;
        msg := 'ett uppdrag fick märkningen i efterhand';
      exception when others then null;
      end;
    end if;
    perform set_config('request.jwt.claims', '', true);
    if msg is null then
      insert into storage.objects (bucket_id, name, metadata)
      values ('zeus-ideunderlag', sokvag, '{"size": 1200, "mimetype": "text/markdown"}');
      perform set_config('request.jwt.claims', owner_claims, true);
      u := (zeus_ide_underlag_skicka(sokvag, null) ->> 'underlag_id')::uuid;
      perform set_config('request.jwt.claims', '', true);
      begin
        delete from zeus_ide_underlag where id = u;
        msg := 'ett underlag togs bort';
      exception when others then null;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'vakterna: märkningen [IDÉUNDERLAG] och underlagen skapas bara av databasen och tas aldrig bort';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'bucketen är privat med gränser, bara ägaren laddar upp och läser, och rättigheterna är stängda';
  ok := exists (select 1 from storage.buckets where id = 'zeus-ideunderlag' and not public and file_size_limit = 10485760)
    and (select count(*) from pg_policies where schemaname = 'storage' and tablename = 'objects'
           and policyname like 'zeus_ideunderlag_%') = 2
    and not exists (select 1 from pg_policies where schemaname = 'storage' and tablename = 'objects'
                      and policyname like 'zeus_ideunderlag_%' and cmd in ('UPDATE', 'DELETE', 'ALL'))
    and not has_function_privilege('anon', 'zeus_ide_underlag_skicka(text,text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_ide_underlag_skicka(text,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_ide_underlag_ofullstandigt(uuid,text[])', 'execute')
    and not has_table_privilege('authenticated', 'zeus_ide_underlag', 'insert')
    and not has_table_privilege('service_role', 'zeus_ide_underlag', 'update')
    and not has_table_privilege('anon', 'zeus_ide_underlag', 'select')
    and not has_table_privilege('anon', 'zeus_ide_underlag_status', 'select');
  detalj := case when ok then 'ok' else 'bucket, policy eller rättighet är fel' end; return next;
end $$;

revoke execute on function zeus_selftest_ide_fran_fil() from public, anon, authenticated;
grant execute on function zeus_selftest_ide_fran_fil() to service_role;
