-- 082: Självtestet för projektbygget (081). Varje fall rullas tillbaka.

-- Kör: select * from zeus_selftest_projektbygge();
create or replace function zeus_selftest_projektbygge()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  kort jsonb := jsonb_build_object(
    'problem', 'Frisörer tappar bokningar.', 'malgrupp', 'Svenska frisörsalonger',
    'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Frågor i forum', 'kalla', 'forum', 'url', 'https://example.com/a')),
    'konkurrenter', 'Två verktyg', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Få köpare',
    'stoppvillkor', 'Ingen försäljning efter 300 kr');
  msg text;
  svar jsonb;
  ide uuid;
  rad uuid;
  v_sha text;
  pid uuid;
  tid uuid;
  t2 uuid;
  ws_budget numeric;
  v_slug text;
begin
  msg := null;
  begin
    ws_budget := (select monthly_budget_sek from zeus_workspaces where slug = 'projekt');
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_skapa('Bokningsapp för frisörer', kort, null);
    ide := (svar ->> 'ide_id')::uuid; rad := (svar ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = rad;
    select x.sha into v_sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1;
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_godkann(ide, v_sha, 60, 0, 0, array['publicera', 'organiskt'], null, 0);
    pid := (svar ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);

    -- Mandatet gav mapp, adress, arbetsytans budget och ett första bygguppdrag.
    v_slug := (select slug from board_projects where id = pid);
    if v_slug is distinct from 'bokningsapp-for-frisorer' then
      msg := 'projektet fick inte väntad mapp: ' || coalesce(v_slug, 'null');
    elsif (select monthly_budget_sek from zeus_workspaces where slug = 'projekt') <> ws_budget + 60 then
      msg := 'arbetsytan projekt fick inte byggbudgeten';
    end if;
    select id into tid from agent_tasks where projekt_id = pid;
    if msg is null and (tid is null or (select projekt_typ || '/' || budget_sek::text || '/' || source from agent_tasks where id = tid) <> 'bygg/25.00/projekt'
                        or (select w.slug from agent_tasks t join zeus_workspaces w on w.id = t.workspace_id where t.id = tid) <> 'projekt') then
      msg := 'första bygguppdraget saknas eller har fel budget, typ eller arbetsyta';
    end if;

    -- Bara ett öppet uppdrag per projekt, och bara databasen skapar dem.
    if msg is null and zeus_projekt_uppdrag(pid, 'bygg') is not null then
      msg := 'ett andra uppdrag skapades medan det första var öppet';
    end if;
    if msg is null then
      begin
        insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ)
        values ('[TEXTLÄGE] [PROJEKT] x', (select id from zeus_workspaces where slug = 'projekt'), pid, 'bygg');
        msg := 'ett projektuppdrag kunde skapas utan databasens funktion';
      exception when others then null;
      end;
    end if;

    -- Workerns steg: läge, kvitto bara inom mappen, klar kräver commit.
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    update agent_tasks set status = 'running' where id = tid;
    if msg is null and (zeus_projekt_lage(tid) ->> 'slug') <> v_slug then
      msg := 'läget visar inte projektets mapp';
    end if;
    if msg is null then
      begin
        perform zeus_projekt_klar(tid, 'En färdig bokningssida med pris och kontakt.');
        msg := 'bygget kunde markeras klart utan commit';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_projekt_kvitto(tid, 'abc1234', array['annat-projekt/index.html']);
        msg := 'ett kvitto med filer utanför mappen godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      perform zeus_projekt_kvitto(tid, 'abc1234', array[v_slug || '/index.html']);
      perform zeus_projekt_publicerad(pid, 'prj_1', 'https://' || v_slug || '.exempel.se');
      perform zeus_projekt_klar(tid, 'En färdig bokningssida med pris och kontakt.');
      if (select status || ' ' || url from zeus_projektbyggen where project_id = pid) <> 'klar https://' || v_slug || '.exempel.se' then
        msg := 'kvitto, publicering eller klar sparades inte';
      end if;
    end if;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed' where id = tid;

    -- Efter klar: ett marknadsuppdrag (organiskt), inget nytt bygguppdrag.
    if msg is null then
      t2 := zeus_projekt_uppdrag(pid, 'marknad');
      if t2 is null or zeus_projekt_uppdrag(pid, 'bygg') is not null then
        msg := 'efter klar skapades inte ett marknadsuppdrag, eller ett bygguppdrag skapades';
      end if;
      update agent_tasks set status = 'completed' where id = t2;
      if msg is null and zeus_projekt_uppdrag(pid, 'marknad') is not null then
        msg := 'ett andra marknadsuppdrag skapades samma vecka';
      end if;
    end if;

    -- Budgeten: när projektets budget är förbrukad skapas inga fler uppdrag.
    if msg is null then
      perform set_config('zeus.projekt_fn', '1', true);
      update agent_tasks set cost_sek = 60 where id = t2;
      perform set_config('zeus.projekt_fn', '', true);
      update zeus_projektbyggen set status = 'bygger' where project_id = pid;
      if zeus_projekt_dispatch() <> 0 or exists (select 1 from agent_tasks where projekt_id = pid and status = 'pending') then
        msg := 'ett uppdrag skapades trots att byggbudgeten var förbrukad';
      end if;
    end if;

    -- Uppföljning: vyn, rapporten med förslag att stoppa, och ägarens paus.
    if msg is null and (select forbrukat_bygge_sek from zeus_projekt_drift where project_id = pid) <> 60 then
      msg := 'vyn visar inte förbrukningen';
    end if;
    if msg is null and position('Förslag: stoppa' in (select content from agent_reports where path = zeus_projektrapport_skriv(current_date))) = 0 then
      msg := 'rapporten föreslår inte stopp när budgeten är slut utan intäkter';
    end if;
    perform set_config('request.jwt.claims', owner_claims, true);
    if msg is null then
      perform zeus_projekt_pausa(pid, true);
      if (select status from board_projects where id = pid) <> 'pausad' or zeus_projekt_mandat_tillater(pid, 'publicera') then
        msg := 'pausen stoppade inte projektet';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'projektbygge: mandat ger mapp, budget och uppdrag; ett i taget; kvitto i mappen; klar; marknad; budgettak; rapport; paus';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'Zeus tak räknar inte arbetsytan projekt, och arbetsytan finns';
  ok := exists (select 1 from zeus_workspaces where slug = 'projekt' and status = 'aktiv')
    and position('projekt' in pg_get_functiondef('public.board_budget_status()'::regprocedure)) > 0;
  detalj := case when ok then 'ok' else 'arbetsytan eller undantaget saknas' end; return next;

  test := 'rättigheter: bara exekveraren rör projektsteg, bara ägaren pausar, ingen skriver bygget direkt';
  ok := not has_function_privilege('authenticated', 'zeus_projekt_kvitto(uuid,text,text[])', 'execute')
    and not has_function_privilege('authenticated', 'zeus_projekt_publicerad(uuid,text,text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_projekt_uppdrag(uuid,text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_projekt_pausa(uuid,boolean)', 'execute')
    and not has_function_privilege('anon', 'zeus_projekt_lage(uuid)', 'execute')
    and not has_table_privilege('authenticated', 'zeus_projektbyggen', 'insert')
    and not has_table_privilege('anon', 'zeus_projekt_drift', 'select');
  detalj := case when ok then 'ok' else 'en rättighet är öppen' end; return next;
end $$;

revoke execute on function zeus_selftest_projektbygge() from public, anon, authenticated;
grant execute on function zeus_selftest_projektbygge() to service_role;
