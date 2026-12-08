-- Privat repo före första plan-ja. Håll detta kvitto skilt från Vercels provisioneringskö.
create table if not exists public.zeus_planrepo_383 (
  project_id uuid primary key references public.board_projects(id),
  repo text not null unique,
  setup_token uuid not null default gen_random_uuid(),
  lease uuid,
  run_id bigint,
  retry_at timestamptz not null default now(),
  repo_id text check (repo_id ~ '^[1-9][0-9]{0,19}$'),
  sha text check (sha ~ '^[0-9a-f]{40}$'),
  check ((repo_id is null) = (sha is null))
);
alter table public.zeus_planrepo_383 enable row level security;
revoke all on public.zeus_planrepo_383 from public, anon, authenticated, service_role;

-- En aktiv och uttryckligen godkänd målprofil krävs även för äldre projekt.
create function public.zeus_planrepo_mal_383(p_project uuid)
returns table(slug text, repo text)
language sql stable set search_path = public, pg_temp as $$
  select s.slug, o.org || '/' || s.slug
    from board_projects p
    join zeus_projektmandat m on m.project_id = p.id and m.budget_bygge_sek > 0
    cross join lateral (select coalesce(p.slug, zeus_projekt_slug(p.name)) slug) s
    cross join lateral (select zeus_installning('projekt.github_org') #>> '{}' org) o
   where p.id = p_project and p.status = 'aktiv'
     and exists (select 1 from zeus_malprofil m where m.project_id = p.id and m.status = 'gallande')
     and zeus_projekt_repo_giltigt(o.org || '/' || s.slug, s.slug)
     and not exists (select 1 from zeus_projekt_infra i where i.project_id = p.id)
     and not exists (select 1 from zeus_byggplaner b where b.project_id = p.id and b.status in ('godkand', 'klar'));
$$;
revoke all on function public.zeus_planrepo_mal_383(uuid) from public, anon, authenticated, service_role;

create function public.zeus_planrepo_ta_383(p_run_id bigint)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v record;
  v_kvitto zeus_planrepo_383;
  flagga text := coalesce(current_setting('zeus.projekt_fn', true), '');
begin
  if zeus_request_role() is distinct from 'service_role' or coalesce(p_run_id, 0) <= 0 then
    raise exception 'zeus_spärr: bara den betrodda provisioneringen';
  end if;
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then return null; end if;
  select p.id, m.slug, m.repo into v
    from board_projects p cross join lateral zeus_planrepo_mal_383(p.id) m
    left join zeus_planrepo_383 k on k.project_id = p.id
   where (k.project_id is null or (k.repo = m.repo and k.sha is null and k.retry_at <= clock_timestamp()))
     and not exists (select 1 from zeus_planrepo_383 x where x.repo = m.repo and x.project_id <> p.id)
   order by p.created_at, p.id limit 1 for update of p skip locked;
  if not found then return null; end if;
  -- Boka samma slug som den ordinarie provisioneringen senare använder.
  perform set_config('zeus.projekt_fn', '1', true);
  update board_projects set slug = v.slug where id = v.id and slug is null;
  perform set_config('zeus.projekt_fn', flagga, true);
  insert into zeus_planrepo_383(project_id, repo, lease, run_id, retry_at)
  values (v.id, v.repo, gen_random_uuid(), p_run_id, clock_timestamp() + interval '5 minutes')
  on conflict (project_id) do update set lease = excluded.lease, run_id = excluded.run_id, retry_at = excluded.retry_at
    where zeus_planrepo_383.sha is null and zeus_planrepo_383.retry_at <= clock_timestamp()
  returning * into v_kvitto;
  if not found then return null; end if;
  return jsonb_build_object('project_id', v.id, 'slug', split_part(v.repo, '/', 2), 'repo', v.repo,
                            'lease', v_kvitto.lease, 'run_id', p_run_id, 'setup_token', v_kvitto.setup_token);
exception when unique_violation then
  -- Ett parallellt jobb kan ha hunnit boka samma namn. Nästa svep läser om kön.
  return null;
end $$;
revoke all on function public.zeus_planrepo_ta_383(bigint) from public, anon, authenticated, service_role;
grant execute on function public.zeus_planrepo_ta_383(bigint) to service_role;

create function public.zeus_planrepo_kontrollera_383(p_project uuid, p_lease uuid, p_run_id bigint)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  k zeus_planrepo_383;
begin
  if zeus_request_role() is distinct from 'service_role' then raise exception 'zeus_spärr: bara den betrodda provisioneringen'; end if;
  select * into k from zeus_planrepo_383 where project_id = p_project for update;
  if not found or p_lease is null or coalesce(p_run_id, 0) <= 0
     or k.lease is distinct from p_lease or k.run_id is distinct from p_run_id
     or k.retry_at <= clock_timestamp() or k.sha is not null
     or coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false)
     or not exists (select 1 from zeus_planrepo_mal_383(p_project) m where m.repo = k.repo) then
    raise exception 'zeus_spärr: repots provisioneringslease är inte giltig';
  end if;
  return jsonb_build_object('project_id', p_project, 'slug', split_part(k.repo, '/', 2), 'repo', k.repo,
                            'lease', p_lease, 'run_id', p_run_id, 'setup_token', k.setup_token);
end $$;
revoke all on function public.zeus_planrepo_kontrollera_383(uuid,uuid,bigint) from public, anon, authenticated, service_role;
grant execute on function public.zeus_planrepo_kontrollera_383(uuid,uuid,bigint) to service_role;

create function public.zeus_planrepo_resultat_383(p_project uuid, p_lease uuid, p_run_id bigint, p_result jsonb)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_status text := p_result ->> 'status';
begin
  perform zeus_planrepo_kontrollera_383(p_project, p_lease, p_run_id);
  if v_status = 'repo_klar' and p_result ->> 'repo_id' ~ '^[1-9][0-9]{0,19}$'
     and p_result ->> 'repo_sha' ~ '^[0-9a-f]{40}$' then
    update zeus_planrepo_383 set repo_id = p_result ->> 'repo_id', sha = p_result ->> 'repo_sha',
      lease = null, run_id = null where project_id = p_project;
  elsif v_status = 'blockerad' then
    update zeus_planrepo_383 set lease = null, run_id = null, retry_at = now() + interval '1 hour'
     where project_id = p_project;
  else
    raise exception 'zeus_spärr: ogiltigt resultat för privat repo';
  end if;
  insert into agent_events(event_type, data)
  values ('planrepo_383', jsonb_build_object('project_id', p_project, 'status', v_status, 'orsak', p_result ->> 'code'));
  return jsonb_build_object('project_id', p_project, 'status', v_status);
end $$;
revoke all on function public.zeus_planrepo_resultat_383(uuid,uuid,bigint,jsonb) from public, anon, authenticated, service_role;
grant execute on function public.zeus_planrepo_resultat_383(uuid,uuid,bigint,jsonb) to service_role;

-- Den ordinarie leveransplatsen ska använda samma GitHub-repo som planeringen fick.
create function public.zeus_projekt_infra_repokvitto_383()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare
  k zeus_planrepo_383;
begin
  if new.sjalv or new.importerad or new.repo = 'Carneteg/zeus-produkter' then return new; end if;
  select * into k from zeus_planrepo_383 where project_id = new.project_id and sha is not null;
  if found then
    if new.repo is distinct from k.repo or (new.repo_id is not null and new.repo_id is distinct from k.repo_id) then
      raise exception 'zeus_spärr: infrastrukturen matchar inte projektets förberedelserepo';
    end if;
    new.repo_id := k.repo_id;
  end if;
  return new;
end $$;
revoke all on function public.zeus_projekt_infra_repokvitto_383() from public, anon, authenticated, service_role;

create trigger zeus_projekt_infra_repokvitto_383
  before insert or update of repo, repo_id on public.zeus_projekt_infra
  for each row execute function public.zeus_projekt_infra_repokvitto_383();

-- Den vanliga källgrinden ser ett läsbart förberedelserepo innan Vercel är kopplat.
do $kallrepo383$
declare
  f regprocedure := 'public.zeus_projekt_kallrepo(uuid)'::regprocedure;
  v text := pg_get_functiondef(f);
  fore constant text := '43d873ed4eebb1575adfe22750d59f5e';
  efter constant text := '1d20d90b132ec8b26d49bc13a173b2dc';
  plan regprocedure := 'public.zeus_byggplan_kalla_327(jsonb)'::regprocedure;
  prov regprocedure := 'public.zeus_selftest_kallrepo_import_330()'::regprocedure;
  -- 330 bär 327:s ursprungliga kontrollsumma även efter 425, som lägger till en andra.
  plan_fore constant text := '293098611e9dcbee8b59138dc074cb4c';
  plan_efter constant text := 'b2d8e67a045cf919b7c25aba8260efaf';
  plan_425_fore constant text := '52de19078d0bf309ed82a4f5a6c9e0bc';
  plan_425_efter constant text := '4e23f9276c4cb432c35cfd58e39b25d1';
  par record;
  tillagg constant text := $kod$  -- 383: privat repo för läsning före första plan-ja.
  union all
  select k.repo from zeus_planrepo_383 k
    join board_projects p on p.id = k.project_id
   where k.project_id = p_projekt and k.sha is not null and p.status = 'aktiv'
     and exists (select 1 from zeus_malprofil m where m.project_id = p.id and m.status = 'gallande')
     and zeus_projekt_repo_giltigt(k.repo, coalesce(p.slug, zeus_projekt_slug(p.name)))
     and not exists (select 1 from zeus_projekt_infra i where i.project_id = p.id
                      and (i.sjalv or i.importerad or i.repo is distinct from k.repo))
$kod$;
begin
  select * into par from (values
    (plan_fore, plan_efter, 'a0e7c42dc732af613e8e132200460e73', '051237b6ecdc9989d6ce13e4270614d9'),
    (plan_425_fore, plan_425_efter, '624eacba63d3d714e7354411d413c76f', 'a8567a12fc75b6e9534bfffa25efba04')
  ) p(plan_fore, plan_efter, prov_fore, prov_efter)
  where p.plan_fore = md5(pg_get_functiondef(plan)) and p.prov_fore = md5(pg_get_functiondef(prov));
  if not found or md5(v) <> fore then
    raise exception '383: oväntad källgrind eller källpar för 327 och 330 före installation';
  end if;
  execute replace(v, '  limit 1', tillagg || '  limit 1');
  execute replace(pg_get_functiondef(plan), fore, efter);
  execute replace(replace(replace(pg_get_functiondef(prov), fore, efter),
                          plan_fore, plan_efter), plan_425_fore, plan_425_efter);
  if md5(pg_get_functiondef(f)) <> efter or md5(pg_get_functiondef(plan)) <> par.plan_efter
     or md5(pg_get_functiondef(prov)) <> par.prov_efter then
    raise exception '383: oväntade källor efter installation';
  end if;
end
$kallrepo383$;

-- X6. Bind uppdragsgenererade planer till 250:s läskvitto när förslaget sparas.
alter table public.zeus_byggplaner
  add column repo_last_sha text check (repo_last_sha ~ '^[0-9a-f]{40}$');

create function public.zeus_byggplan_repokvitto_383()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if tg_op = 'INSERT' then
    -- Triggern körs efter zeus_byggplaner_kalla, som binder kvittots id.
    select l.sha into new.repo_last_sha
      from zeus_repo_lasningar l
     where l.id = new.repo_lasning_id and l.task_id = new.foreslagen_av_task
       and l.project_id = new.project_id and l.status = 'ok'
       and l.repo = zeus_projekt_kallrepo(new.project_id)
     for share;
  elsif new.repo_last_sha is distinct from old.repo_last_sha
        or new.repo_lasning_id is distinct from old.repo_lasning_id
        or new.foreslagen_av_task is distinct from old.foreslagen_av_task
        or (old.foreslagen_av_task is not null and new.project_id is distinct from old.project_id) then
    raise exception 'zeus_spärr: byggplanens källbindning får inte skrivas om';
  elsif old.status = 'godkand' then
    return new;
  end if;

  if new.status = 'godkand' and new.foreslagen_av_task is not null then
    perform 1 from zeus_repo_lasningar l
     where l.id = new.repo_lasning_id and l.task_id = new.foreslagen_av_task
       and l.project_id = new.project_id and l.status = 'ok'
       and l.sha = new.repo_last_sha and l.repo = zeus_projekt_kallrepo(new.project_id)
     for share;
    if not found then
      raise exception 'zeus_spärr: byggplanen saknar ett giltigt läskvitto för sin commit; läs repot och lämna ett nytt planförslag';
    end if;
  end if;
  return new;
end $$;
revoke all on function public.zeus_byggplan_repokvitto_383() from public, anon, authenticated, service_role;

create trigger zeus_byggplaner_z_repokvitto_383
  before insert or update on public.zeus_byggplaner
  for each row execute function public.zeus_byggplan_repokvitto_383();

create function public.zeus_selftest_planens_repokvitto_383()
returns table(test text, ok boolean, detalj text)
language sql stable set search_path = public, pg_temp as $$
  select 'Källbindning', exists (
    select 1 from pg_attribute where attrelid = 'public.zeus_byggplaner'::regclass
      and attname = 'repo_last_sha' and not attisdropped
  ), 'Planen kan spara repots commit'
  union all
  select 'Godkännande', exists (
    select 1 from pg_trigger where tgrelid = 'public.zeus_byggplaner'::regclass
      and tgname = 'zeus_byggplaner_z_repokvitto_383' and tgenabled = 'O'
      and tgfoid = 'public.zeus_byggplan_repokvitto_383()'::regprocedure
  ), 'Databasgrinden prövar planens läskvitto';
$$;
revoke all on function public.zeus_selftest_planens_repokvitto_383() from public, anon, authenticated, service_role;

-- En oläsbar plan hindrar inte ett nytt uppdrag när repot väl är läsbart.
-- Behåll förslaget om ordinarie planering inte kan lägga ett nytt uppdrag.
create function public.zeus_planrepo_forlagg_383()
returns uuid language plpgsql security definer set search_path = public, pg_temp as $$
declare
  p record;
  uppdrag uuid;
  gammal_fraga uuid;
  flagga text := coalesce(current_setting('zeus.byggorder_fn', true), '');
begin
  if zeus_request_role() is distinct from 'service_role' then raise exception 'zeus_spärr: bara betrodd provisionering'; end if;
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false)
     or not coalesce((zeus_installning('bygge.planera_auto') #>> '{}')::boolean, false) then return null; end if;
  for p in
    select b.id, b.project_id from zeus_byggplaner b
    join board_projects pr on pr.id = b.project_id and pr.status = 'aktiv'
    where b.status = 'forslag' and b.foreslagen_av_task is not null
      and zeus_projekt_kallrepo(b.project_id) is not null
      and not exists (select 1 from zeus_repo_lasningar l
                       where l.id = b.repo_lasning_id and l.task_id = b.foreslagen_av_task
                         and l.project_id = b.project_id and l.status = 'ok'
                         and l.repo = zeus_projekt_kallrepo(b.project_id) and l.sha = b.repo_last_sha)
    order by b.created_at, b.id limit 20
  loop
    begin
      -- Samma ordning som ägarsvaret, som låser frågan före planen.
      select id into gammal_fraga from zeus_agarbeslut
       where byggplan_id = p.id and status = 'vantar'
       order by id limit 1 for update skip locked;
      if gammal_fraga is null and exists (
        select 1 from zeus_agarbeslut where byggplan_id = p.id and status = 'vantar'
      ) then continue; end if;
      perform 1 from board_projects where id = p.project_id and status = 'aktiv' for update skip locked;
      if not found then continue; end if;
      perform 1 from zeus_byggplaner b where b.id = p.id and b.status = 'forslag'
        and zeus_projekt_kallrepo(b.project_id) is not null
        and not exists (select 1 from zeus_repo_lasningar l where l.id = b.repo_lasning_id
                         and l.task_id = b.foreslagen_av_task and l.project_id = b.project_id
                         and l.status = 'ok' and l.repo = zeus_projekt_kallrepo(b.project_id) and l.sha = b.repo_last_sha)
        for update skip locked;
      if not found then continue; end if;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggplaner set status = 'ersatt', beslutad_at = now() where id = p.id;
      perform set_config('zeus.byggorder_fn', flagga, true);
      uppdrag := zeus_nasta_plan_lagg(p.project_id, 'nytt_repokvitto_383');
      if uppdrag is null then raise sqlstate 'P0383'; end if;
      update zeus_agarbeslut set status = 'inaktuell', verkstalld_at = now(),
              resultat = 'Ersätts efter en ny repoläsning. Zeus tar fram ett nytt planförslag.'
       where id = gammal_fraga and status = 'vantar';
      return uppdrag;
    exception when sqlstate 'P0383' then
      null;
    end;
  end loop;
  return null;
end $$;
revoke all on function public.zeus_planrepo_forlagg_383() from public, anon, authenticated, service_role;
grant execute on function public.zeus_planrepo_forlagg_383() to service_role;
