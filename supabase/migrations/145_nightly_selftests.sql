-- 145: nattens rolltester körs direkt som cronägaren, utan SECURITY DEFINER-ram.
-- Genererad med Supabase CLI; numrerad enligt Zeus befintliga migrationsordning.
-- Ingen budget, produktkö, åtkomstpolicy eller gammal testlogg ändras.

CREATE OR REPLACE FUNCTION public.zeus_kor_sjalvtester_natt()
 RETURNS TABLE(funktion text, ok integer, totalt integer)
 LANGUAGE plpgsql
 SECURITY INVOKER
 SET search_path TO 'public'
AS $$
declare
  f text;
  n_ok int;
  n_tot int;
  felrader jsonb;
begin
  for f in select p.proname from pg_proc p join pg_namespace s on s.oid = p.pronamespace
           where s.nspname = 'public' and p.proname like 'zeus\_selftest\_%' order by 1 loop
    begin
      if f = 'zeus_selftest_rattigheter' then
        execute format('select count(*) filter (where ok), count(*), coalesce(jsonb_agg(funktion) filter (where not ok), ''[]'') from %I()', f)
          into n_ok, n_tot, felrader;
      else
        execute format('select count(*) filter (where ok), count(*), coalesce(jsonb_agg(jsonb_build_object(''test'', test, ''detalj'', detalj)) filter (where ok is not true), ''[]'') from %I()', f)
          into n_ok, n_tot, felrader;
      end if;
    exception when others then
      n_ok := 0; n_tot := 1; felrader := jsonb_build_array(sqlerrm);
    end;
    insert into zeus_selftest_logg (funktion, ok, totalt, fel) values (f, n_ok, n_tot, felrader);
    funktion := f; ok := n_ok; totalt := n_tot; return next;
  end loop;
end $$;

revoke all on function public.zeus_kor_sjalvtester_natt() from public, anon, authenticated, service_role;
comment on function public.zeus_kor_sjalvtester_natt() is 'Cron/DB-owner only: invoker runner permits real role-isolation selftests. Legacy worker runner is unchanged.';

do $cron$ begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('zeus-sjalvtester', '15 2 * * *', 'select public.zeus_kor_sjalvtester_natt()');
  end if;
end $cron$;

-- Rapporten körs även utan ägar-JWT. Använd intern kostnadsläsare i den redan privilegierade rapportfunktionen.
CREATE OR REPLACE FUNCTION public.zeus_projektrapport_skriv(p_till date)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $$
declare
  vecka text := to_char(p_till, 'IYYY-"V"IW');
  v_path text := 'docs/rapporter/projekt-' || to_char(p_till, 'IYYY-"V"IW') || '.md';
  md text := '# Projektrapport ' || to_char(p_till, 'IYYY-"V"IW') || E'\n\nSkriven av databasen. Inga modellanrop, 0 kr.\n';
  r record;
  s zeus_projekt_besok_7d;
  n int := 0;
begin
  for r in select * from zeus_projekt_drift order by godkand_at loop
    n := n + 1;
    select * into s from zeus_projekt_besok_7d where project_id = r.project_id;
    md := md || E'\n## ' || r.projekt || ' (' || coalesce(r.slug, '–') || E')\n'
       || '- Läge: projektet ' || r.projekt_status || ', bygget ' || coalesce(r.bygg_status, 'ej startat')
       || coalesce(', ' || r.url, '') || E'\n'
       || '- Bygge: ' || public.zeus_projekt_forbrukat(r.project_id) || ' av ' || r.budget_bygge_sek || E' kr\n'
       || '- Utskick: ' || r.forbrukat_utskick_sek || ' av ' || r.budget_utskick_sek || E' kr\n'
       || '- Verifierade intäkter: ' || r.intakt_verifierad_sek || E' kr\n'
       || '- Senaste 7 dagarna: ' || coalesce(s.unika_besokare, 0) || ' besökare, ' || coalesce(s.sidvisningar, 0)
       || ' sidvisningar, ' || coalesce(s.kopklick, 0) || ' köpklick, ' || coalesce(s.kop, 0) || ' köp ('
       || coalesce(s.kop_fran_klick, 0) || ' från ett klick på sajten)'
       || case when coalesce(s.kallor, '{}') <> '{}' then '. Källor: ' || (select string_agg(key || ' ' || value, ', ')
                                                                          from jsonb_each_text(s.kallor)) else '' end || E'\n'
       || '- Stoppvillkor: ' || coalesce(r.stoppvillkor, '–') || E'\n';
    if r.projekt_status = 'aktiv' and r.budget_bygge_sek > 0 and public.zeus_projekt_forbrukat(r.project_id) >= 0.9 * r.budget_bygge_sek
       and r.intakt_verifierad_sek = 0 then
      md := md || E'- **Förslag: stoppa.** Byggbudgeten är nästan slut och inga intäkter är verifierade. Pausa i Kommandobryggan, eller godkänn mer budget med en ny idérond.\n';
    end if;
  end loop;
  if n = 0 then
    md := md || E'\nInga godkända projekt än.\n';
  end if;
  insert into agent_reports (path, title, content)
  values (v_path, 'Projektrapport ' || vecka, md)
  on conflict (path) do update set title = excluded.title, content = excluded.content, updated_at = now();
  return v_path;
end $$;

-- Dispatch kan även skapa arbete för andra projekt i den återställda testtransaktionen.
-- Budgetasserten gäller endast testprojektet; ägarläsningen ska ge exakt 60, aldrig ett tyst NULL.
CREATE OR REPLACE FUNCTION public.zeus_selftest_projektbygge()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $$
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
      perform zeus_projekt_dispatch();
      if exists (select 1 from agent_tasks where projekt_id = pid and status = 'pending') then
        msg := 'ett uppdrag skapades trots att byggbudgeten var förbrukad';
      end if;
    end if;

    -- Uppföljning: vyn, rapporten med förslag att stoppa, och ägarens paus.
    perform set_config('request.jwt.claims', owner_claims, true);
    if msg is null and (select forbrukat_bygge_sek from zeus_projekt_drift where project_id = pid) is distinct from 60 then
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


