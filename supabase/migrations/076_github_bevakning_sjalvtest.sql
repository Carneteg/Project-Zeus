-- 076: Självtestet för den dagliga GitHub-bevakningen (075). Varje fall rullas tillbaka.

-- Kör: select * from zeus_selftest_github_bevakning();
create or replace function zeus_selftest_github_bevakning()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  kort jsonb := jsonb_build_object(
    'problem', 'Team vill köra modellen utan egen drift.', 'malgrupp', 'Små utvecklingsteam',
    'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Många issues om hostad version', 'kalla', 'GitHub issues', 'url', 'https://github.com/exempel/repo/issues')),
    'konkurrenter', 'Två hostade alternativ', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Hosting och modeller',
    'risker', 'Projektet kan sluta trenda', 'stoppvillkor', 'Inga betalande efter 300 kr',
    'github', jsonb_build_object('repo', 'https://github.com/exempel/repo', 'licens', 'MIT', 'trend', 'Trending idag, cirka 2 000 nya stjärnor på en vecka'));
  msg text;
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  sched uuid;
  bt uuid;
  svar jsonb;
  ide uuid;
  i int;
begin
  msg := null;
  begin
    insert into agent_schedules (name, goal, run_at, enabled, workspace_id)
    values ('selftest-github', '[TEXTLÄGE] [IDÉBEVAKNING] [GITHUB] test', '07:00', false, ws) returning id into sched;
    insert into agent_tasks (goal, workspace_id, schedule_id, status)
    values ('[TEXTLÄGE] [IDÉBEVAKNING] [GITHUB] test', ws, sched, 'running') returning id into bt;
    update zeus_installningar set varde = '2' where nyckel = 'ide.github_per_dag';
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    svar := zeus_ide_skapa('Hostad version av exempelrepot', kort, bt);
    ide := (svar ->> 'ide_id')::uuid;
    if (select kalla from zeus_ideer where id = ide) <> 'github' then msg := 'idén är inte märkt github'; end if;
    if msg is null and position('GitHub-projekt: https://github.com/exempel/repo' in (select fraga from zeus_rad where ide_id = ide)) = 0 then
      msg := 'rådets fråga saknar GitHub-delen';
    end if;
    if msg is null and not exists (select 1 from agent_tasks t join zeus_rad r on r.id = t.rad_id
                                    where r.ide_id = ide and t.rad_roll = 'board') then
      msg := 'The board analyserar inte GitHub-idén';
    end if;
    if msg is null then
      begin
        perform zeus_ide_skapa('Samma repo igen', jsonb_set(kort, '{github,repo}', '"https://github.com/Exempel/Repo/"'), bt);
        msg := 'samma repo föreslogs två gånger';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_ide_skapa('Utan GitHub-del', kort - 'github', bt);
        msg := 'en GitHub-idé utan kort.github godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_ide_skapa('Fel värd', jsonb_set(kort, '{github,repo}', '"https://gitlab.com/x/y"'), bt);
        msg := 'ett repo utanför github.com godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      perform zeus_ide_skapa('Andra repot', jsonb_set(kort, '{github,repo}', '"https://github.com/exempel/annat"'), bt);
      begin
        perform zeus_ide_skapa('Tredje repot', jsonb_set(kort, '{github,repo}', '"https://github.com/exempel/tredje"'), bt);
        msg := 'dygnstaket för GitHub-idéer höll inte';
      exception when others then null;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'GitHub-bevakningen: märkt github, samma process med The board, kräver repo, licens och trend, inga dubbletter, dygnstak';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'den dagliga GitHub-bevakningen är schemalagd och veckobevakningen finns kvar';
  ok := exists (select 1 from agent_schedules where name = 'GitHub-bevakning (daglig)' and enabled and run_dow is null
                  and goal ~ '\[IDÉBEVAKNING\] \[GITHUB\]')
    and exists (select 1 from agent_schedules where name = 'Idébevakning (måndag)' and enabled);
  detalj := case when ok then 'ok' else 'ett schema saknas' end; return next;
end $$;

revoke execute on function zeus_selftest_github_bevakning() from public, anon, authenticated;
grant execute on function zeus_selftest_github_bevakning() to service_role;
