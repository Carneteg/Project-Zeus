-- K4: färdig provisionering och lyckad produktionsdrift har separata kvitton.
create function public.zeus_produktionsurl_ta(p_run_id bigint) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  jobb zeus_projekt_infra;
  granskad zeus_byggorder;
begin
  if zeus_request_role() is distinct from 'service_role' or coalesce(p_run_id, 0) <= 0 then
    raise exception 'zeus_spärr: bara betrodd provisionering';
  end if;
  if (zeus_installning('nodstopp')#>>'{}')::boolean then return null; end if;

  select q.* into jobb
  from zeus_projekt_infra q
  join zeus_projektbyggen b on b.project_id = q.project_id
  join zeus_moln_deployment_mal m on m.scope_key = q.project_id::text
  where q.status = 'klar' and not q.importerad
    and q.repo ~ '^[A-Za-z0-9][A-Za-z0-9-]{0,38}/[a-z0-9][a-z0-9-]{1,28}[a-z0-9]$'
    and lower(split_part(q.repo, '/', 1)) <> 'carneteg'
    and split_part(q.repo, '/', 2) = q.slug
    and q.slug = b.slug and b.url is null
    and m.projekt_id = q.project_id and m.root_directory is null
    and (m.team_id, m.project_id, m.repo_id) = (q.team_id, q.vercel_project, q.repo_id)
    and b.vercel_projekt = q.vercel_project
    and exists (select 1 from zeus_byggorder o where o.project_id = q.project_id
      and o.status = 'godkand' and o.pr_nummer > 0 and o.head_sha ~ '^[0-9a-f]{40}$')
    and q.owner_run is distinct from p_run_id
    and (q.lease_until is null or q.lease_until <= clock_timestamp())
    and zeus_projekt_mandat_tillater(q.project_id, 'publicera')
  order by q.checked_at nulls first, q.project_id
  limit 1 for update of q skip locked;
  if not found then return null; end if;

  select * into granskad from zeus_byggorder o
    where o.project_id = jobb.project_id and o.status = 'godkand'
      and o.pr_nummer > 0 and o.head_sha ~ '^[0-9a-f]{40}$'
    order by o.uppdaterad_at desc, o.id desc limit 1;
  if not found then return null; end if;

  update zeus_projekt_infra
  set lease = gen_random_uuid(), owner_run = p_run_id, checked_at = clock_timestamp(),
      lease_until = clock_timestamp() + interval '5 minutes'
  where project_id = jobb.project_id returning * into jobb;

  return jsonb_build_object('repo', jobb.repo, 'pr_nummer', granskad.pr_nummer,
    'head_sha', granskad.head_sha, 'project_id', jobb.project_id, 'lease', jobb.lease,
    'slug', jobb.slug, 'team_id', jobb.team_id, 'repo_id', jobb.repo_id,
    'vercel_project', jobb.vercel_project, 'token', zeus_edge_read_secret('zeus', 'vercel'));
end $$;

create function public.zeus_produktionsurl_kvitto(
  p_project uuid, p_lease uuid, p_run_id bigint, p_url text
) returns boolean
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  jobb zeus_projekt_infra;
  bygge zeus_projektbyggen;
begin
  if zeus_request_role() is distinct from 'service_role' then
    raise exception 'zeus_spärr: bara betrodd provisionering';
  end if;
  select * into jobb from zeus_projekt_infra where project_id = p_project for update;
  if not found or jobb.status <> 'klar' or jobb.importerad
    or jobb.owner_run is distinct from p_run_id or jobb.lease is distinct from p_lease
    or jobb.lease_until is null or jobb.lease_until <= clock_timestamp() then
    raise exception 'zeus_spärr: ogiltig produktionskontroll';
  end if;

  update zeus_projekt_infra set lease_until = null where project_id = p_project;
  if p_url is null or (zeus_installning('nodstopp')#>>'{}')::boolean then return false; end if;
  if p_url <> 'https://zeus-' || jobb.slug || '.vercel.app' then
    raise exception 'zeus_spärr: fel produktionsadress';
  end if;

  select * into bygge from zeus_projektbyggen where project_id = p_project for update;
  if not found or bygge.url is not null or bygge.slug is distinct from jobb.slug
    or bygge.vercel_projekt is distinct from jobb.vercel_project
    or not exists (select 1 from zeus_moln_deployment_mal m
      where m.scope_key = p_project::text and m.projekt_id = p_project
        and m.root_directory is null
      and (m.team_id, m.project_id, m.repo_id) = (jobb.team_id, jobb.vercel_project, jobb.repo_id))
    or not zeus_projekt_mandat_tillater(p_project, 'publicera') then return false; end if;

  perform zeus_projekt_publicerad(p_project, jobb.vercel_project, p_url);
  return true;
end $$;

revoke all on function public.zeus_produktionsurl_ta(bigint),
  public.zeus_produktionsurl_kvitto(uuid, uuid, bigint, text)
  from public, anon, authenticated, service_role;
grant execute on function public.zeus_produktionsurl_ta(bigint),
  public.zeus_produktionsurl_kvitto(uuid, uuid, bigint, text) to service_role;

-- Driftprovet läser bara katalogen och hämtar aldrig en Vercel-nyckel.
create function public.zeus_selftest_produktionsurl_351()
returns table(test text, ok boolean, detalj text)
language sql stable set search_path = public, pg_temp as $$
  select 'bara service_role får hämta och kvittera produktionsjobb',
         count(*) = 2 and coalesce(bool_and(
           has_function_privilege('service_role', f.oid, 'EXECUTE')
           and not has_function_privilege('anon', f.oid, 'EXECUTE')
           and not has_function_privilege('authenticated', f.oid, 'EXECUTE')
           and f.prosecdef
           and 'search_path=public, pg_temp' = any(f.proconfig)
         ), false), null::text
  from pg_proc f
  where f.oid in (
    to_regprocedure('public.zeus_produktionsurl_ta(bigint)'),
    to_regprocedure('public.zeus_produktionsurl_kvitto(uuid,uuid,bigint,text)')
  )
$$;
revoke all on function public.zeus_selftest_produktionsurl_351()
  from public, anon, authenticated, service_role;
