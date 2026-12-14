-- 419: ett byggs uppdrag i felkön körs om av Zeus själv när det som saknades finns på projektrepots main
-- (Tobias 2026-12-06, ordagrant: "bygg rättningen så felkön körs om automatiskt"; efter granskningen på PR #1387:
-- "Bygg om först").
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
-- Signalen är inte "en commit efter felet" (granskningen på PR #1387: en rättning som landar medan bygget kör missas, och
-- orelaterade commits ger blinda omkörningar som förbrukar taket). Den är: det blockerade försökets eget, belagda hinder
-- är borta på en annan revision än den försöket läste.
--   * Byggaren anger de saknade filerna i blockerad (saknade_filer). Molnbygget (cloud/projektpr.py) behåller bara de
--     som verkligen saknas i den revision det läste (rev-parse i utcheckningen) och sparar kravet med
--     zeus_felko_krav_spara_419 medan körningen pågår. Utan sådana filer finns inget krav: okänt hinder, ingen omkörning.
--   * cloud/felko_repo.py (ett steg i timjobbet zeus-project-infrastructure.yml, appnyckeln "Zeus byggare", bara läsning)
--     frågar zeus_felko_repo_kandidater_419, läser main (som bygget gör) och, när main inte är den lästa revisionen,
--     varje fil på main:s head med contents-API:t, och lämnar svaret (blob-sha per fil, eller null) till
--     zeus_felko_repo_signal_419. Databasen avgör allt. Högst 120 GitHub-anrop och 240 sekunder per timme.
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
--   2. Kravet: zeus_felko_sokvagar_419 (sökvägarnas normalform, samma regler som arbetsytans), zeus_felko_krav_spara_419
--      (bara service_role, bara en körning som pågår, högst ett krav per körning; händelsen felko_krav_419 med
--      körningen, ordern, den lästa revisionen och de saknade filerna) och zeus_felko_krav_419 (kravet från uppdragets
--      senaste molnkörning, alltså det försök som stoppades, skrivet efter uppdragets senaste omstart; ett senare försök
--      utan krav har inget).
--   3. zeus_felko_repo_kandidater_419(): uppdragen med ett krav och utan hinder, med projektets repo (zeus_projekt_infra
--      klar, projektens egen organisation, inte Zeus egen cell och inte ett importerat repo), den lästa revisionen och
--      sökvägarna, högst 20. Bara service_role.
--   4. zeus_felko_repo_signal_419(uppdrag, läst sha, head-sha, filer): kör om bara när kravet finns, den lästa revisionen
--      är kravets, sökvägarna är exakt kravets, head inte är den lästa revisionen och varje fil finns på head. Annars
--      skrivs ingenting och ingen omkörning räknas (inget_krav, annan_lasning, samma_revision, hinder_kvar). Med ett
--      belagt hinder borta och ett hinder enligt 1 skrivs felko_omkorning_nekad_419 (en gång per head-sha och hinder).
--      Utan hinder startas uppdraget igen som zeus_byggorder_kor_igen gör (status pending, felkön tömd, forsok 0,
--      tidigare kostnad sparad) och händelserna felko_kor_igen (aktor zeus, via felko_repo_419; gränsen som molnets
--      urval räknar körningar från, 174/190) och felko_omkorning_419 med orsaken, shorna, filerna och numret skrivs.
--      Ordern och planen ändras inte. Bara service_role.
-- Inte ändrat: zeus_byggorder_kor_igen (243 kräver att ett nytt svep som kör ur felkön utan den anropar
-- zeus_kanvas_blockerar; 419 gör det), zeus_forsok_logga, stoppvakten, 229:s budgetsvep, 249:s miljösvep, 401:s puls,
-- felklassningen, molnets urval. Inga nya tabeller eller kolumner (kravet är en händelse i agent_events), inställningar,
-- ägarkort eller cron-jobb. Inga rader skrivs vid installationen.
-- Kräver 042 (felkön), 172/188 (molnkörningarna), 203 (zeus_felsignatur), 229 (zeus_byggorder_budget_las), 243
-- (zeus_kanvas_blockerar), 252 (budgeten) och 418 (planstatusen sparrad) i drift.
-- Självtest: select * from zeus_selftest_felko_omkorning_419();
-- Återställning: supabase/rollback/419_felko_kor_om_vid_ny_main.sql. Prov: tests/db/felko_omkorning_419.sh och .sql
-- (slutprov 419 i tests/db/selftest.sh), tests/test_migration_419.py, cloud/test_felko_repo.py och kravets väg i
-- cloud/test_projektbygge.py och cloud/test_projektpr.py.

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
      'public.zeus_felko_omkorning_hinder_419(uuid)', 'public.zeus_felko_sokvagar_419(jsonb)',
      'public.zeus_felko_krav_spara_419(uuid,text,jsonb)', 'public.zeus_felko_krav_419(uuid)',
      'public.zeus_felko_repo_kandidater_419()', 'public.zeus_felko_repo_signal_419(uuid,text,text,jsonb)'] loop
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
  -- Ingen provkrok: proven (tests/db/felko_omkorning_419.sql) byter nattfönstret i sin egen transaktion, som rullas
  -- tillbaka, och självtestet prövar fönstret med fasta tider.
  if zeus_felko_nattfonster_419(now()) then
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

-- ================================================================ 2. det strukturerade kravet från det blockerade försöket
-- Sökvägarna som byggaren angav som saknade (blockerad med saknade_filer), som molnet redan har prövat mot sin utcheckning
-- (cloud/projektpr.py: bara sökvägar som inte fanns i den lästa revisionen). Samma regler som arbetsytans sökvägar
-- (cloud/projektbygge.py, Arbetskatalog._path), i normalform: relativ, 1–300 tecken, utan inledande : (git:s
-- pathspec-magi), \, styrtecken, tomma delar, . eller .., högst 20, sorterade och utan dubletter. Annars null.
create function public.zeus_felko_sokvagar_419(p_sokvagar jsonb)
returns jsonb language sql immutable set search_path = public as $$
  select case
    when jsonb_typeof(p_sokvagar) is distinct from 'array' or jsonb_array_length(p_sokvagar) not between 1 and 20 then null
    when exists (select 1 from jsonb_array_elements(p_sokvagar) x where jsonb_typeof(x) <> 'string') then null
    when exists (select 1 from jsonb_array_elements_text(p_sokvagar) x
                  where length(x) not between 1 and 300 or x ~ '[\\[:cntrl:]]' or x like '/%' or x like ':%'
                     or exists (select 1 from unnest(string_to_array(x, '/')) d where d in ('', '.', '..'))) then null
    when (select count(distinct x) from jsonb_array_elements_text(p_sokvagar) x) <> jsonb_array_length(p_sokvagar) then null
    else (select jsonb_agg(x order by x) from jsonb_array_elements_text(p_sokvagar) x)
  end
$$;
revoke all on function public.zeus_felko_sokvagar_419(jsonb) from public, anon, authenticated, service_role;

-- Molnbygget sparar kravet medan körningen pågår (status startad), innan uppdraget avslutas: körningen, den lästa
-- revisionen (rev-parse i utcheckningen) och de saknade filerna, som händelsen felko_krav_419 i agent_events.
-- Högst ett krav per körning. Bara service_role.
create function public.zeus_felko_krav_spara_419(p_korning uuid, p_las_sha text, p_saknade jsonb)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  k zeus_moln_korningar;
  v_order uuid;
  v_vagar jsonb := zeus_felko_sokvagar_419(p_saknade);
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnbygget sparar kravet (419)';
  end if;
  if p_las_sha is null or p_las_sha !~ '^[0-9a-f]{40}$' then
    raise exception 'zeus_spärr: den lästa revisionen har fel format (419)';
  end if;
  if v_vagar is null then
    raise exception 'zeus_spärr: de saknade filerna har fel format (419)';
  end if;
  select * into k from zeus_moln_korningar where id = p_korning for update;
  if k.id is null or k.status is distinct from 'startad' then
    raise exception 'zeus_spärr: körningen pågår inte (419)';
  end if;
  select o.id into v_order from zeus_byggorder o where o.task_id = k.task_id order by o.created_at desc limit 1;
  if v_order is null then
    raise exception 'zeus_spärr: körningens uppdrag har ingen byggorder (419)';
  end if;
  if exists (select 1 from agent_events e where e.task_id = k.task_id and e.event_type = 'felko_krav_419'
               and e.data ->> 'korning' = k.id::text) then
    return jsonb_build_object('utfall', 'finns_redan', 'korning', k.id);
  end if;
  insert into agent_events (task_id, event_type, data)
  values (k.task_id, 'felko_krav_419', jsonb_build_object('korning', k.id, 'order', v_order, 'las_sha', p_las_sha,
          'saknade_filer', v_vagar));
  return jsonb_build_object('utfall', 'sparad', 'korning', k.id, 'saknade_filer', v_vagar);
end $$;
revoke all on function public.zeus_felko_krav_spara_419(uuid, text, jsonb) from public, anon, authenticated;
grant execute on function public.zeus_felko_krav_spara_419(uuid, text, jsonb) to service_role;

-- Uppdragets krav: bara från den senaste molnkörningen för uppdraget, alltså det försök som stoppades, och bara om
-- kravet skrevs efter uppdragets senaste omstart (felko_kor_igen eller felko_omkorning_419; kravet skrivs alltid medan
-- körningen pågår, zeus_felko_krav_spara_419). Ett senare försök utan strukturerat krav (okänt hinder) har inget krav,
-- och ett äldre försöks krav gäller inte längre, inte heller efter ett Kör igen som stoppades före en ny molnkörning.
create function public.zeus_felko_krav_419(p_task uuid)
returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select e.data
    from agent_events e
   where e.task_id = p_task and e.event_type = 'felko_krav_419'
     and e.data ->> 'korning' = (select k.id::text from zeus_moln_korningar k where k.task_id = p_task
                                  order by k.begard_at desc, k.startad_at desc nulls last limit 1)
     and e.id > coalesce((select max(r.id) from agent_events r where r.task_id = p_task
                            and r.event_type in ('felko_kor_igen', 'felko_omkorning_419')), 0)
   order by e.id desc
   limit 1
$$;
revoke all on function public.zeus_felko_krav_419(uuid) from public, anon, authenticated, service_role;

-- ================================================================ 3. kandidaterna för molnet
create function public.zeus_felko_repo_kandidater_419()
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnet läser kandidaterna (419)';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('task', x.task_id, 'order', x.order_id, 'repo', x.repo,
                                        'las_sha', x.krav ->> 'las_sha', 'sokvagar', x.krav -> 'saknade_filer')
                     order by x.felko_at)
      from (select t.id as task_id, o.id as order_id, i.repo, t.felko_at, zeus_felko_krav_419(t.id) as krav
              from agent_tasks t
              join zeus_byggorder o on o.task_id = t.id
              join zeus_projekt_infra i on i.project_id = o.project_id
             where t.status = 'failed' and t.i_felko and t.felko_at is not null
               and i.status = 'klar' and not coalesce(i.sjalv, false) and not coalesce(i.importerad, false)
               and i.repo ~ '^[A-Za-z0-9][A-Za-z0-9-]{0,38}/[a-z0-9][a-z0-9-]{1,28}[a-z0-9]$'
               and lower(split_part(i.repo, '/', 1)) <> 'carneteg'
               and zeus_felko_krav_419(t.id) is not null
               and zeus_felko_omkorning_hinder_419(t.id) is null
             order by t.felko_at
             limit 20) x), '[]'::jsonb);
end $$;
revoke all on function public.zeus_felko_repo_kandidater_419() from public, anon, authenticated;
grant execute on function public.zeus_felko_repo_kandidater_419() to service_role;

-- ================================================================ 4. signalen och omkörningen
-- p_filer: molnets kontroll på p_head_sha, [{sokvag, blob}] med blob = filens blob-sha på head, eller null när filen
-- saknas. Omkörningen kräver att sökvägarna är exakt kravets, att head inte är den lästa revisionen och att varje fil
-- finns på head. Annars skrivs ingenting och ingen omkörning räknas.
create function public.zeus_felko_repo_signal_419(p_task uuid, p_las_sha text, p_head_sha text, p_filer jsonb)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  t agent_tasks;
  o zeus_byggorder;
  v_krav jsonb;
  v_hinder text;
  v_saknas jsonb;
  v_nr int;
  n int;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnet lämnar en repo-signal (419)';
  end if;
  if p_las_sha is null or p_las_sha !~ '^[0-9a-f]{40}$' or p_head_sha is null or p_head_sha !~ '^[0-9a-f]{40}$' then
    raise exception 'zeus_spärr: sha har fel format (419)';
  end if;
  if jsonb_typeof(p_filer) is distinct from 'array' or jsonb_array_length(p_filer) not between 1 and 20
     or exists (select 1 from jsonb_array_elements(p_filer) f
                 where jsonb_typeof(f) <> 'object' or jsonb_typeof(f -> 'sokvag') is distinct from 'string'
                    or (f ? 'blob' and jsonb_typeof(f -> 'blob') <> 'null'
                        and coalesce(f ->> 'blob', '') !~ '^[0-9a-f]{40}$')) then
    raise exception 'zeus_spärr: filkontrollen har fel format (419)';
  end if;
  select * into o from zeus_byggorder where task_id = p_task order by created_at desc limit 1;
  if o.id is not null then
    perform zeus_byggorder_budget_las(o.id);  -- planen före ordern (229), samma låsordning som 249
  end if;
  select * into t from agent_tasks where id = p_task for update;
  if t.id is null or t.status is distinct from 'failed' or not coalesce(t.i_felko, false) then
    return jsonb_build_object('utfall', 'inte_i_felko', 'task', p_task);
  end if;
  -- Okänt hinder: försöket som stoppades lämnade inget strukturerat krav. Ingen blind omkörning.
  v_krav := zeus_felko_krav_419(p_task);
  if v_krav is null then
    return jsonb_build_object('utfall', 'inget_krav', 'task', p_task);
  end if;
  if v_krav ->> 'las_sha' is distinct from p_las_sha then
    return jsonb_build_object('utfall', 'annan_lasning', 'task', p_task);
  end if;
  if zeus_felko_sokvagar_419((select jsonb_agg(f -> 'sokvag') from jsonb_array_elements(p_filer) f))
     is distinct from v_krav -> 'saknade_filer' then
    raise exception 'zeus_spärr: sökvägarna är inte kravets (419)';
  end if;
  -- Samma revision som det blockerade försöket läste: ingenting har ändrats.
  if p_head_sha = p_las_sha then
    return jsonb_build_object('utfall', 'samma_revision', 'task', p_task);
  end if;
  -- Hindret är oförändrat så länge någon av filerna saknas på head (orelaterade commits räknas inte).
  select jsonb_agg(f ->> 'sokvag' order by f ->> 'sokvag') into v_saknas
    from jsonb_array_elements(p_filer) f where coalesce(f ->> 'blob', '') !~ '^[0-9a-f]{40}$';
  if v_saknas is not null then
    return jsonb_build_object('utfall', 'hinder_kvar', 'task', p_task, 'saknas', v_saknas);
  end if;
  v_hinder := zeus_felko_omkorning_hinder_419(p_task);
  if v_hinder is not null then
    if not exists (select 1 from agent_events e where e.task_id = p_task and e.event_type = 'felko_omkorning_nekad_419'
                     and e.data ->> 'sha' = p_head_sha and e.data ->> 'hinder' = v_hinder) then
      insert into agent_events (task_id, event_type, data)
      values (p_task, 'felko_omkorning_nekad_419', jsonb_build_object('order', o.id, 'sha', p_head_sha,
              'las_sha', p_las_sha, 'korning', v_krav ->> 'korning', 'hinder', v_hinder));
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
         felko_orsak = left(coalesce(felko_orsak, '') || ' Körs igen automatiskt: de saknade filerna finns på '
                            || 'projektrepots main ' || left(p_head_sha, 12) || ' (419, omkörning ' || v_nr || ' av 2).', 2000)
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
       'orsak', 'Byggaren stoppade för att filer saknades; alla finns nu på projektrepots main, så Zeus kör uppdraget igen.',
       'sha', p_head_sha, 'las_sha', p_las_sha, 'korning', v_krav ->> 'korning', 'filer', p_filer,
       'felko_at', t.felko_at));
  return jsonb_build_object('utfall', 'kors_igen', 'task', p_task, 'order', o.id, 'nr', v_nr);
end $$;
revoke all on function public.zeus_felko_repo_signal_419(uuid, text, text, jsonb) from public, anon, authenticated;
grant execute on function public.zeus_felko_repo_signal_419(uuid, text, text, jsonb) to service_role;

-- ================================================================ självtest (läser bara schemat; beteendet i tests/db)
create function public.zeus_selftest_felko_omkorning_419()
returns table(test text, ok boolean, detalj text)
language sql stable security definer set search_path = public, pg_temp as $$
  select 'Funktionerna', (select count(*) = 7 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                            where n.nspname = 'public' and p.proname in ('zeus_felko_nattfonster_419',
                              'zeus_felko_omkorning_hinder_419', 'zeus_felko_sokvagar_419', 'zeus_felko_krav_spara_419',
                              'zeus_felko_krav_419', 'zeus_felko_repo_kandidater_419', 'zeus_felko_repo_signal_419')),
         'Nattfönstret, hindret, sökvägarna, kravet, kandidaterna och signalen finns'
  union all
  select 'Rättigheter',
         has_function_privilege('service_role', 'public.zeus_felko_repo_signal_419(uuid,text,text,jsonb)', 'execute')
     and has_function_privilege('service_role', 'public.zeus_felko_repo_kandidater_419()', 'execute')
     and has_function_privilege('service_role', 'public.zeus_felko_krav_spara_419(uuid,text,jsonb)', 'execute')
     and not has_function_privilege('authenticated', 'public.zeus_felko_repo_signal_419(uuid,text,text,jsonb)', 'execute')
     and not has_function_privilege('anon', 'public.zeus_felko_repo_signal_419(uuid,text,text,jsonb)', 'execute')
     and not has_function_privilege('authenticated', 'public.zeus_felko_repo_kandidater_419()', 'execute')
     and not has_function_privilege('anon', 'public.zeus_felko_repo_kandidater_419()', 'execute')
     and not has_function_privilege('authenticated', 'public.zeus_felko_krav_spara_419(uuid,text,jsonb)', 'execute')
     and not has_function_privilege('anon', 'public.zeus_felko_krav_spara_419(uuid,text,jsonb)', 'execute')
     and not has_function_privilege('service_role', 'public.zeus_felko_omkorning_hinder_419(uuid)', 'execute')
     and not has_function_privilege('authenticated', 'public.zeus_felko_omkorning_hinder_419(uuid)', 'execute')
     and not has_function_privilege('service_role', 'public.zeus_felko_krav_419(uuid)', 'execute')
     and not has_function_privilege('authenticated', 'public.zeus_felko_krav_419(uuid)', 'execute'),
         'Bara service_role sparar kravet, läser kandidaterna och lämnar signalen; hindret och kravet nås inte från API:t'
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
  select 'Sökvägarna', zeus_felko_sokvagar_419('["b/x.json", "a.txt"]') = '["a.txt", "b/x.json"]'::jsonb
     and zeus_felko_sokvagar_419('[]') is null and zeus_felko_sokvagar_419('["../x"]') is null
     and zeus_felko_sokvagar_419('["/x"]') is null and zeus_felko_sokvagar_419('["a//b"]') is null
     and zeus_felko_sokvagar_419('["a/./b"]') is null and zeus_felko_sokvagar_419('["a\\b"]') is null
     and zeus_felko_sokvagar_419('["a", "a"]') is null and zeus_felko_sokvagar_419('[1]') is null
     and zeus_felko_sokvagar_419('"a"') is null and zeus_felko_sokvagar_419('[":(bogus)x"]') is null
     and zeus_felko_sokvagar_419('[":!README.md"]') is null,
         'Kravets sökvägar: relativa, utan inledande :, .., tomma delar eller bakstreck, högst 20, sorterade och unika'
  union all
  select 'Spärrar', (select bool_and(position(x in pg_get_functiondef('public.zeus_felko_omkorning_hinder_419(uuid)'::regprocedure)) > 0)
                       from unnest(array['nodstopp', 'zeus_felko_nattfonster_419', 'zeus_kanvas_blockerar', 'zeus_projekt_pausar',
                                         'zeus_budget_globalt_tak', 'zeus_byggorder_kvar_sek', 'zeus_byggplan_kvar',
                                         '''godkand''', '''begard'', ''startad''', '>= 2']) x),
         'Nödstopp, nattfönster, kanvas, paus, budget, planens status, dubbelkörning och taket två prövas'
$$;
revoke all on function public.zeus_selftest_felko_omkorning_419() from public, anon, authenticated, service_role;
