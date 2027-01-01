-- #1540. Läs den befintliga ordern efter första svar. Inga nya råd till modellen.
-- Byggaren skickar referenser och målets kontrollsumma. Ingen projekttext lämnas tillbaka.
create function public.zeus_byggkvitto_535(
  p_korning uuid, p_run bigint, p_order uuid, p_task uuid, p_forsok int, p_mal_sha text
) returns void language plpgsql security definer
set search_path = pg_catalog, public, pg_temp
set lock_timeout = '250ms'
set statement_timeout = '2s' as $kvitto$
declare
  pl public.zeus_byggplaner;
  o public.zeus_byggorder;
  kodlista jsonb;
  planmal text;
  delmal text;
  rad text;
  i_del jsonb;
  i_order jsonb;
  versioner jsonb;
  loggrad uuid;
begin
  if public.zeus_request_role() not in ('service_role','') then
    raise exception '535: endast molnbygget';
  end if;
  -- Körningen serialiserar samtidiga kvitton. Återanvänd aldrig ett äldre försök.
  perform 1 from public.zeus_moln_korningar
    where id=p_korning and task_id=p_task and byggorder_id=p_order and github_run_id=p_run and status='startad'
    for update;
  if not found or exists(select from public.agent_events e where e.task_id=p_task
      and e.event_type='byggkvitto_535' and e.data->>'korning'=p_korning::text) then
    return;
  end if;
  select b.* into o from public.zeus_byggorder b
    join public.agent_tasks t on t.id=b.task_id and t.projekt_id=b.project_id
    join public.board_projects p on p.id=b.project_id
   where b.id=p_order and b.task_id=p_task and b.forsok=p_forsok and b.status='byggs'
     and t.projekt_typ='bygg' and t.status='running' and p.projektklass in ('prov','intakt')
     and p.id <> 'c0a80343-7f3b-4d2e-9b1a-343000000001'::uuid
     and p.id <> public.zeus_rokprov_projekt()
     and not exists(select from public.zeus_rokprov r where r.project_id=p.id);
  if not found then return; end if;
  select * into pl from public.zeus_byggplaner
    where id=o.plan_id and project_id=o.project_id and status='godkand';
  if not found or pl.foreslagen_av_task is null then return; end if;

  -- Exakt en planeringshändelse och motsvarande förslag i samma projekt.
  select e.data->'planeringsrad_516',t.goal into strict kodlista,planmal
    from public.agent_events e join public.agent_tasks t on t.id=e.task_id
   where e.task_id=pl.foreslagen_av_task and e.event_type='byggplan_planering'
     and e.data->>'project_id'=o.project_id::text and e.data ? 'planeringsrad_516'
     and (t.projekt_id is null or t.projekt_id=o.project_id)
     and t.status='completed'
     and exists(select from public.agent_events f where f.task_id=e.task_id
       and f.event_type='byggplan_foreslagen' and f.data->>'plan_id'=pl.id::text
       and f.created_at>=e.created_at);
  if jsonb_typeof(kodlista) is distinct from 'array' then return; end if;
  if jsonb_array_length(kodlista) not between 1 and 5
     or p_mal_sha is null or p_mal_sha is distinct from
        encode(sha256(convert_to(public.zeus_byggorder_mal(o.id),'UTF8')),'hex') then
    return;
  end if;
  select d->>'mal' into strict delmal from jsonb_array_elements(pl.delar) d
   where d->>'nr'=o.del_nr::text;
  -- Växelns logiska nyckel överlever leverantörsbyte. Ett senare varv
  -- eller ett annat GitHub-jobb på samma uppdrag får inte styrka svaret.
  select v.id into strict loggrad from public.zeus_vaxel_log v
    join public.zeus_vaxel_forsok_324 f on f.log_id=v.id and f.workspace_id=v.workspace_id
   where v.task_id=p_task and v.status='klar' and v.exekverare='zeus-cloud'
     and v.prompt_version='zeus_projektbygge_v1'
     and v.trace_id=p_task::text || ':' || v.klass || ':1'
     and f.request_key=v.trace_id || ':' || p_run::text;
  -- i_ordermal räknar bara råd som finns både i den egna plandelen och
  -- i orderns mål. Text i tidigare utfall, andra delar eller journal räknas inte.
  -- Projekttext och målets hash sparas aldrig.
  select E'\n\nBekräftade tekniska råd för planen:\n' || string_agg('- '||regel,E'\n' order by kod),
         jsonb_object_agg(kod,encode(sha256(convert_to(regel,'UTF8')),'hex')),
         coalesce(jsonb_agg(kod order by kod) filter(where strpos(delmal,regel)>0),'[]'),
         coalesce(jsonb_agg(kod order by kod) filter(where strpos(delmal,regel)>0
           and strpos(o.mal,regel)>0),'[]')
    into rad,versioner,i_del,i_order
    from (select distinct k as kod,public.zeus_lardom_regel_510(k) as regel
            from jsonb_array_elements_text(kodlista) k) s
   where regel is not null
  having jsonb_agg(kod order by kod)=kodlista;
  if rad is null or planmal is null or strpos(planmal,rad)=0 then return; end if;
  insert into public.agent_events(task_id,event_type,data)
    values(p_task,'byggkvitto_535',jsonb_build_object(
      'korning',p_korning,'order',o.id,'forsok',o.forsok,'plan',pl.id,
      'planeringsuppdrag',pl.foreslagen_av_task,'del',o.del_nr,'regelversioner',versioner,
      'planeringsrad_516',kodlista,'i_plandel',i_del,'i_ordermal',i_order,
      'vaxel_log_id',loggrad,'forsta_svar',true));
exception when no_data_found or too_many_rows then
  return;
end $kvitto$;
revoke all on function public.zeus_byggkvitto_535(uuid,bigint,uuid,uuid,int,text)
  from public,anon,authenticated;
grant execute on function public.zeus_byggkvitto_535(uuid,bigint,uuid,uuid,int,text) to service_role;

create function public.zeus_selftest_byggkvitto_535()
returns table(test text,ok boolean,detalj text)
language sql stable set search_path = pg_catalog, public, pg_temp as $prov$
  with f as (select 'public.zeus_byggkvitto_535(uuid,bigint,uuid,uuid,int,text)'::regprocedure id)
  select 'Källa',md5(pg_get_functiondef(id))='6f0eac58ce0f7889655b649fb4bc8907','535' from f
  union all
  select 'Behörighet',has_function_privilege('service_role',id,'execute')
     and not has_function_privilege('anon',id,'execute')
     and not has_function_privilege('authenticated',id,'execute'),'535' from f
$prov$;
revoke all on function public.zeus_selftest_byggkvitto_535() from public,anon,authenticated,service_role;
do $$
begin
  if (select count(*) from public.zeus_selftest_byggkvitto_535() where ok)<>2 then
    raise exception '535: kontrollera källa och behörigheter';
  end if;
end $$;
