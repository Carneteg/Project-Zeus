-- 419: ett byggs uppdrag i felkön körs om av Zeus själv när projektrepots main har ändrats efter felet
-- (Tobias 2026-12-06, ordagrant: "bygg rättningen så felkön körs om automatiskt").
--
-- Fallet (läst med SELECT 2026-12-06 16:40–17:10 UTC, inget skrivet): Vattens order 2edffd4e (projekt 6d8f06ac,
-- repo zeus-projekt/dagens-vattenstand-och-bad), uppdraget 6d28501b. Andra körningen stoppades 2026-12-05 16:39:13 UTC
-- med "Bygget stoppades: byggaren stoppade: ordern går inte att bygga: Två förutsättningar saknas" (zeus_felsignatur
-- 'blockerad', felko_orsak "Felet går inte att lösa genom att köra igen."). Förutsättningarna kom på main 17:10 UTC
-- (PR #6, commit 412e79da), men ingenting i databasen fick veta det: zeus_kodhandelser har bara Carneteg/Project-Zeus
-- (361:s webhook), zeus_projekt_infra.repo_sha är provisioneringens f487521b, zeus_repo_lasningar senast 2026-12-05
-- 15:39 (före felet), och ingen rad i någon tabell nämner 412e79da. Claude körde om med zeus_byggorder_kor_igen
-- 2026-12-06 16:35 UTC (händelsen felko_kor_igen, via felko_efter_pr6_kallsvar), ett tekniskt ingrepp.
--
-- Signalen kommer därför från molnet: cloud/felko_repo.py körs som ett steg i det befintliga timjobbet
-- zeus-project-infrastructure.yml (samma jobb, samma appnyckel "Zeus byggare", bara läsning). Det frågar databasen
-- vilka uppdrag som kan köras om (zeus_felko_repo_kandidater_419), läser standardgrenens head och commitens tid
-- (committer.date) i projektets eget repo och lämnar dem till zeus_felko_repo_signal_419. Databasen avgör allt.
--
-- 419 gör, och inget annat:
--   1. zeus_felko_omkorning_hinder_419(uppdrag): hindret mot en automatisk omkörning, eller null. Bara ett uppdrag som
--      ligger i felkön (failed och i_felko) efter att byggaren stoppade för att ordern inte går att bygga
--      (zeus_felsignatur 'blockerad', alltså inte modellkvot, CI-fel, tidsgräns, budget eller miljöfel), med en byggorder
--      som planeras eller byggs (inte stoppad, granskas eller klar), i en godkänd plan (inte sparrad 418, ersatt,
--      förslag eller avslagen), i ett projekt som inte pausar, utan kanvasens spärr (243:s zeus_kanvas_blockerar), under
--      månadstaket (252), med budget kvar på ordern och i cellen (som 249), utan en pågående molnkörning för ordern eller
--      uppdraget (ingen dubbelkörning), med färre än två tidigare automatiska omkörningar, utan nödstopp och utanför
--      03:00–03:45 svensk tid (vinter- och sommartid).
--   2. zeus_felko_repo_kandidater_419(): uppdragen utan hinder och projektets repo (zeus_projekt_infra klar, projektens
--      egen organisation, inte Zeus egen cell och inte ett importerat repo), högst 20. Bara service_role.
--   3. zeus_felko_repo_signal_419(uppdrag, sha, commit_at): en ny signal är en commit på main vars tid är efter
--      uppdragets felko_at (commiten fanns inte när bygget hämtade main). Annars händer ingenting och ingen rad skrivs.
--      Med en ny signal och ett hinder skrivs händelsen felko_omkorning_nekad_419 (en gång per uppdrag, sha och hinder).
--      Utan hinder startas uppdraget igen som zeus_byggorder_kor_igen gör (status pending, felkön tömd, forsok 0,
--      tidigare kostnad sparad) och händelserna felko_kor_igen (aktor zeus, via felko_repo_419; gränsen som molnets
--      urval räknar körningar från, 174/190) och felko_omkorning_419 med orsaken, sha, commitens tid och numret skrivs.
--      Ordern och planen ändras inte. Bara service_role.
-- Inte ändrat: zeus_byggorder_kor_igen (243 kräver att ett nytt svep som kör ur felkön utan den anropar
-- zeus_kanvas_blockerar; 419 gör det), stoppvakten, 229:s budgetsvep, 249:s miljösvep, 401:s puls, felklassningen,
-- molnets urval. Inga nya tabeller, inställningar, ägarkort eller cron-jobb. Inga rader skrivs vid installationen.
-- Kräver 042 (felkön), 203 (zeus_felsignatur), 229 (zeus_byggorder_budget_las), 243 (zeus_kanvas_blockerar), 252
-- (budgeten) och 418 (planstatusen sparrad) i drift.
-- Självtest: select * from zeus_selftest_felko_omkorning_419();
-- Återställning: supabase/rollback/419_felko_kor_om_vid_ny_main.sql. Prov: tests/db/felko_omkorning_419.sh och .sql
-- (slutprov 419 i tests/db/selftest.sh), tests/test_migration_419.py och cloud/test_felko_repo.py.

-- ================================================================ kontroll överst, innan något ändras
do $kontroll419$
declare
  f text;
begin
  if to_regprocedure('public.zeus_selftest_felko_omkorning_419()') is not null then
    raise exception '419: redan installerad; ingenting ändrat.';
  end if;
  foreach f in array array['public.zeus_felsignatur(text)', 'public.zeus_installning(text)', 'public.zeus_request_role()',
      'public.zeus_byggorder_budget_las(uuid)', 'public.zeus_kanvas_blockerar(uuid)', 'public.zeus_projekt_pausar(uuid)',
      'public.zeus_budget_global_total()', 'public.zeus_budget_globalt_tak()', 'public.zeus_byggorder_kvar_sek(uuid)',
      'public.zeus_byggplan_kvar(uuid)', 'public.zeus_byggplan_sparra(uuid,text)'] loop
    if to_regprocedure(f) is null then
      raise exception '419 kräver %. Ingenting ändrat.', f;
    end if;
  end loop;
  if to_regclass('public.zeus_projekt_infra') is null or to_regclass('public.zeus_moln_korningar') is null then
    raise exception '419 kräver zeus_projekt_infra och zeus_moln_korningar. Ingenting ändrat.';
  end if;
  foreach f in array array['public.zeus_felko_nattfonster_419(timestamp with time zone)',
      'public.zeus_felko_omkorning_hinder_419(uuid)', 'public.zeus_felko_repo_kandidater_419()',
      'public.zeus_felko_repo_signal_419(uuid,text,timestamp with time zone)'] loop
    if to_regprocedure(f) is not null then
      raise exception '419: % finns redan. Ingenting ändrat.', f;
    end if;
  end loop;
end $kontroll419$;

-- ================================================================ 1. nattfönstret och hindret
-- 03:00–03:45 svensk tid (Europe/Stockholm: CET på vintern, CEST på sommaren), då ingenting körs.
create function public.zeus_felko_nattfonster_419(p_at timestamptz)
returns boolean language sql stable set search_path = public as $$
  select (p_at at time zone 'Europe/Stockholm')::time >= time '03:00'
     and (p_at at time zone 'Europe/Stockholm')::time < time '03:45'
$$;
revoke all on function public.zeus_felko_nattfonster_419(timestamptz) from public, anon, authenticated, service_role;

create function public.zeus_felko_omkorning_hinder_419(p_task uuid)
returns text language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  t agent_tasks;
  o zeus_byggorder;
  v_plan text;
begin
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return 'nödstopp gäller';
  end if;
  -- zeus.felko_419_prov_tid: bara proven (tests/db/felko_omkorning_419.sql) sätter klockan, så att provet inte beror
  -- på när det körs; nattprovet går 03:41 svensk tid.
  if zeus_felko_nattfonster_419(coalesce(nullif(current_setting('zeus.felko_419_prov_tid', true), '')::timestamptz, now())) then
    return 'nattfönstret 03:00–03:45 svensk tid';
  end if;
  select * into t from agent_tasks where id = p_task;
  if t.id is null or t.status is distinct from 'failed' or not coalesce(t.i_felko, false) then
    return 'uppdraget ligger inte i felkön';
  end if;
  if zeus_felsignatur(t.error) is distinct from 'blockerad' then
    return 'felet är inte att byggaren stoppade för att ordern inte går att bygga (' || zeus_felsignatur(t.error) || ')';
  end if;
  select * into o from zeus_byggorder where task_id = p_task order by created_at desc limit 1;
  if o.id is null then
    return 'uppdraget har ingen byggorder';
  end if;
  if o.status not in ('planerad', 'byggs') then
    return 'ordern är ' || o.status;
  end if;
  select pl.status into v_plan from zeus_byggplaner pl where pl.id = o.plan_id;
  if v_plan is distinct from 'godkand' then
    return 'planen är ' || coalesce(v_plan, 'borta');
  end if;
  if zeus_projekt_pausar(o.project_id) then
    return 'projektet är pausat';
  end if;
  if zeus_kanvas_blockerar(o.id) then
    return 'delen är pausad eller stoppad på kanvasen';
  end if;
  if zeus_budget_global_total() >= zeus_budget_globalt_tak() then
    return 'månadstaket är nått';
  end if;
  if coalesce(zeus_byggorder_kvar_sek(o.id), 0) <= 0 then
    return 'orderns budget är slut';
  end if;
  if zeus_byggplan_kvar(o.project_id) < 0 then
    return 'cellens budget är överbokad';
  end if;
  if exists (select 1 from zeus_moln_korningar k where (k.byggorder_id = o.id or k.task_id = p_task)
                and k.status in ('begard', 'startad')) then
    return 'en molnkörning pågår redan';
  end if;
  if (select count(*) from agent_events e where e.task_id = p_task and e.event_type = 'felko_omkorning_419') >= 2 then
    return 'uppdraget har redan körts om automatiskt två gånger';
  end if;
  return null;
end $$;
revoke all on function public.zeus_felko_omkorning_hinder_419(uuid) from public, anon, authenticated, service_role;

-- ================================================================ 2. kandidaterna för molnet
create function public.zeus_felko_repo_kandidater_419()
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnet läser kandidaterna (419)';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('task', x.task_id, 'order', x.order_id, 'repo', x.repo,
                                        'felko_at', x.felko_at) order by x.felko_at)
      from (select t.id as task_id, o.id as order_id, i.repo, t.felko_at
              from agent_tasks t
              join zeus_byggorder o on o.task_id = t.id
              join zeus_projekt_infra i on i.project_id = o.project_id
             where t.status = 'failed' and t.i_felko and t.felko_at is not null
               and i.status = 'klar' and not coalesce(i.sjalv, false) and not coalesce(i.importerad, false)
               and i.repo ~ '^[A-Za-z0-9][A-Za-z0-9-]{0,38}/[a-z0-9][a-z0-9-]{1,28}[a-z0-9]$'
               and lower(split_part(i.repo, '/', 1)) <> 'carneteg'
               and zeus_felko_omkorning_hinder_419(t.id) is null
             order by t.felko_at
             limit 20) x), '[]'::jsonb);
end $$;
revoke all on function public.zeus_felko_repo_kandidater_419() from public, anon, authenticated;
grant execute on function public.zeus_felko_repo_kandidater_419() to service_role;

-- ================================================================ 3. signalen och omkörningen
create function public.zeus_felko_repo_signal_419(p_task uuid, p_sha text, p_commit_at timestamptz)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  t agent_tasks;
  o zeus_byggorder;
  v_hinder text;
  v_nr int;
  n int;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnet lämnar en repo-signal (419)';
  end if;
  if p_sha is null or p_sha !~ '^[0-9a-f]{40}$' then
    raise exception 'zeus_spärr: sha har fel format (419)';
  end if;
  if p_commit_at is null or p_commit_at > now() + interval '10 minutes' then
    raise exception 'zeus_spärr: commitens tid saknas eller ligger i framtiden (419)';
  end if;
  select * into o from zeus_byggorder where task_id = p_task order by created_at desc limit 1;
  if o.id is not null then
    perform zeus_byggorder_budget_las(o.id);  -- planen före ordern (229), samma låsordning som 249
  end if;
  select * into t from agent_tasks where id = p_task for update;
  if t.id is null or t.status is distinct from 'failed' or not coalesce(t.i_felko, false) then
    return jsonb_build_object('utfall', 'inte_i_felko', 'task', p_task);
  end if;
  -- Ny signal: commiten på main är gjord efter att uppdraget gick till felkön, så bygget som stoppades såg den inte.
  if t.felko_at is null or p_commit_at <= t.felko_at then
    return jsonb_build_object('utfall', 'ingen_ny_signal', 'task', p_task);
  end if;
  v_hinder := zeus_felko_omkorning_hinder_419(p_task);
  if v_hinder is not null then
    if not exists (select 1 from agent_events e where e.task_id = p_task and e.event_type = 'felko_omkorning_nekad_419'
                     and e.data ->> 'sha' = p_sha and e.data ->> 'hinder' = v_hinder) then
      insert into agent_events (task_id, event_type, data)
      values (p_task, 'felko_omkorning_nekad_419', jsonb_build_object('order', o.id, 'sha', p_sha,
              'commit_at', p_commit_at, 'felko_at', t.felko_at, 'hinder', v_hinder));
    end if;
    return jsonb_build_object('utfall', 'nekad', 'task', p_task, 'hinder', v_hinder);
  end if;
  v_nr := 1 + (select count(*) from agent_events e where e.task_id = p_task and e.event_type = 'felko_omkorning_419');
  perform set_config('zeus.uppdrag_fn', '1', true);
  update agent_tasks
     set status = 'pending', i_felko = false, forsok = 0, nasta_forsok_at = null,
         claimed_by = null, claimed_at = null, started_at = null, completed_at = null,
         tidigare_kostnad_sek = coalesce(cost_sek, 0),
         tidigare_tokens_in = coalesce(tokens_in, 0),
         tidigare_tokens_out = coalesce(tokens_out, 0),
         felko_orsak = left(coalesce(felko_orsak, '') || ' Körs igen automatiskt: projektrepots main fick commit '
                            || left(p_sha, 12) || ' efter felet (419, omkörning ' || v_nr || ' av 2).', 2000)
   where id = p_task and status = 'failed' and i_felko;
  get diagnostics n = row_count;
  perform set_config('zeus.uppdrag_fn', '', true);
  if n <> 1 then
    raise exception 'zeus_spärr: uppdraget kunde inte startas om (419)';
  end if;
  -- felko_kor_igen är gränsen som molnets urval räknar körningar från (174/190), som i zeus_byggorder_kor_igen.
  insert into agent_events (task_id, event_type, data) values
    (p_task, 'felko_kor_igen', jsonb_build_object('aktor', 'zeus', 'via', 'felko_repo_419', 'order', o.id)),
    (p_task, 'felko_omkorning_419', jsonb_build_object('order', o.id, 'project_id', o.project_id, 'nr', v_nr,
       'orsak', 'Projektrepots main fick en commit efter att byggaren stoppade för att ordern inte gick att bygga; '
                || 'hindret kan vara borta, så Zeus kör uppdraget igen.',
       'sha', p_sha, 'commit_at', p_commit_at, 'felko_at', t.felko_at));
  return jsonb_build_object('utfall', 'kors_igen', 'task', p_task, 'order', o.id, 'nr', v_nr);
end $$;
revoke all on function public.zeus_felko_repo_signal_419(uuid, text, timestamptz) from public, anon, authenticated;
grant execute on function public.zeus_felko_repo_signal_419(uuid, text, timestamptz) to service_role;

-- ================================================================ självtest (läser bara schemat; beteendet i tests/db)
create function public.zeus_selftest_felko_omkorning_419()
returns table(test text, ok boolean, detalj text)
language sql stable security definer set search_path = public, pg_temp as $$
  select 'Funktionerna', (select count(*) = 4 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                            where n.nspname = 'public' and p.proname in ('zeus_felko_nattfonster_419',
                              'zeus_felko_omkorning_hinder_419', 'zeus_felko_repo_kandidater_419', 'zeus_felko_repo_signal_419')),
         'Nattfönstret, hindret, kandidaterna och signalen finns'
  union all
  select 'Rättigheter',
         has_function_privilege('service_role', 'public.zeus_felko_repo_signal_419(uuid,text,timestamptz)', 'execute')
     and has_function_privilege('service_role', 'public.zeus_felko_repo_kandidater_419()', 'execute')
     and not has_function_privilege('authenticated', 'public.zeus_felko_repo_signal_419(uuid,text,timestamptz)', 'execute')
     and not has_function_privilege('anon', 'public.zeus_felko_repo_signal_419(uuid,text,timestamptz)', 'execute')
     and not has_function_privilege('authenticated', 'public.zeus_felko_repo_kandidater_419()', 'execute')
     and not has_function_privilege('anon', 'public.zeus_felko_repo_kandidater_419()', 'execute')
     and not has_function_privilege('service_role', 'public.zeus_felko_omkorning_hinder_419(uuid)', 'execute')
     and not has_function_privilege('authenticated', 'public.zeus_felko_omkorning_hinder_419(uuid)', 'execute'),
         'Bara service_role lämnar signalen och läser kandidaterna; hindret nås inte från API:t'
  union all
  select 'Nattfönstret',
         zeus_felko_nattfonster_419('2026-12-06 02:00:00+00') and zeus_felko_nattfonster_419('2026-12-06 02:44:59+00')
     and not zeus_felko_nattfonster_419('2026-12-06 02:45:00+00') and not zeus_felko_nattfonster_419('2026-12-06 01:59:59+00')
     and zeus_felko_nattfonster_419('2026-07-01 01:10:00+00') and not zeus_felko_nattfonster_419('2026-07-01 02:10:00+00'),
         '03:00–03:45 svensk tid, vintertid (02 UTC) och sommartid (01 UTC)'
  union all
  select 'Felklassen', zeus_felsignatur('Bygget stoppades: byggaren stoppade: ordern går inte att bygga: x') = 'blockerad'
     and zeus_felsignatur('CI är röd') <> 'blockerad' and zeus_felsignatur('växeln HTTP 429') <> 'blockerad',
         'Bara byggarens stopp för en order som inte går att bygga körs om, inte CI-fel eller modellkvot'
  union all
  select 'Spärrar', (select bool_and(position(x in pg_get_functiondef('public.zeus_felko_omkorning_hinder_419(uuid)'::regprocedure)) > 0)
                       from unnest(array['nodstopp', 'zeus_felko_nattfonster_419', 'zeus_kanvas_blockerar', 'zeus_projekt_pausar',
                                         'zeus_budget_globalt_tak', 'zeus_byggorder_kvar_sek', 'zeus_byggplan_kvar',
                                         '''godkand''', '''begard'', ''startad''', '>= 2']) x),
         'Nödstopp, nattfönster, kanvas, paus, budget, planens status, dubbelkörning och taket två prövas'
$$;
revoke all on function public.zeus_selftest_felko_omkorning_419() from public, anon, authenticated, service_role;
