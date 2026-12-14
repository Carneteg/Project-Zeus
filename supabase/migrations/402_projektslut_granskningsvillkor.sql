-- 143 sparar även granskningar av ännu opublicerade byggen. Det särskilda
-- slutprovet gäller en separat uppgift som granskar en redan observerad release.
do $$ begin
  if to_regprocedure('public.zeus_projektslut_granskarbevis_398(uuid,uuid,timestamptz,bigint,uuid,uuid)') is null then
    raise exception '402 kräver granskarens underlagsbindning från 398';
  end if;
end $$;

-- Identifiera den publicerade releasen även för en äldre uppgift utan 398-bindning.
create function public.zeus_projektslut_tidigare_release_402(p_task uuid,p_project uuid,p_sha text)
returns boolean language sql stable set search_path=pg_catalog,public,pg_temp as $$
  select p_project is not null
    and not exists(select from public.zeus_byggorder o where o.task_id=p_task)
    and exists(select from public.zeus_projektslut_granskning_394 r join public.agent_events e on e.task_id=r.task_id
          where r.project_id=p_project and r.utfall='release_styrkt'
            and e.event_type='projektslut_granskat_394' and e.data->>'utfall'='release_styrkt'
            and e.data->>'project_id'=r.project_id::text and e.data->>'arende_id'=r.arende_id::text
            and starts_with(e.data#>>'{release,sha}',p_sha));
$$;
revoke all on function public.zeus_projektslut_tidigare_release_402(uuid,uuid,text) from public,anon,authenticated,service_role;

create function public.zeus_projektslut_prova_402(p_task uuid,p_sha text,p_granskning uuid,p_url text default null)
returns void language plpgsql security definer set search_path=pg_catalog,public,pg_temp as $$
declare
  uppgift public.agent_tasks;
  underlag bigint;
  lasning jsonb;
  bevis jsonb;
  release jsonb;
begin
  select * into strict uppgift from public.agent_tasks where id=p_task;
  select b.underlag_event_id into underlag from public.zeus_projektslut_granskarbindning_398 b
    where b.task_id=uppgift.id;
  if underlag is null then
    if not public.zeus_projektslut_tidigare_release_402(uppgift.id,uppgift.projekt_id,p_sha) then
      return;
    end if;
    raise sqlstate 'P0402' using message='402: en separat granskning av publicerad release kräver 398-bindning';
  end if;

  -- Samma återläsning efter avbrott och i den ursprungliga skrivtransaktionen.
  -- Den hittar 324:s avslutade anrop för precis denna arbetare och claim.
  lasning := public.zeus_projektslut_granskarbevis_398(
    uppgift.id,uppgift.claimed_by,uppgift.claimed_at,underlag);
  if lasning->>'code'='review_exists' and lasning->>'granskning_id'=p_granskning::text
     and lasning->>'anrop_id' is not null then
    bevis := public.zeus_projektslut_granskarbevis_398(uppgift.id,uppgift.claimed_by,uppgift.claimed_at,
      underlag,p_granskning,(lasning->>'anrop_id')::uuid);
  end if;
  if (bevis->>'code',bevis->>'release_sha',bevis->>'project_id') is distinct from
       ('review_observed',p_sha,uppgift.projekt_id::text) then
    raise sqlstate 'P0402' using message='402: 398 kunde inte styrka granskningen för aktuell claim, krav och release';
  end if;
  if p_url is not null then
    select e.data->'release' into strict release from public.agent_events e where e.id=underlag;
    if rtrim(p_url,'/') is distinct from ('https://'||(release->>'alias'))
       and rtrim(p_url,'/') is distinct from release->>'deployment_url' then
      raise sqlstate 'P0402' using message='402: adressen stämmer inte med den granskade releasen';
    end if;
  end if;
end $$;
revoke all on function public.zeus_projektslut_prova_402(uuid,text,uuid,text) from public,anon,authenticated,service_role;

create function public.zeus_projektslut_granskningsvillkor_402()
returns trigger language plpgsql security definer set search_path=pg_catalog,public,pg_temp as $$
begin
  if tg_table_name='zeus_granskningar' then
    perform public.zeus_projektslut_prova_402(new.task_id,new.commit_sha,new.id);
  else
    perform public.zeus_projektslut_prova_402(new.task_id,new.commit_sha,new.granskning_id);
  end if;
  return new;
end $$;
revoke all on function public.zeus_projektslut_granskningsvillkor_402() from public,anon,authenticated,service_role;

-- AFTER gör omdömet synligt för 398. Ett nej återställer hela 143-anropet.
create trigger zeus_projektslut_sparvillkor_402 after insert on public.zeus_granskningar
  for each row when (new.typ='projekt' and new.godkand)
  execute function public.zeus_projektslut_granskningsvillkor_402();
-- Även tidigare sparade omdömen ska styrkas när 143 först fryser leveransen.
create trigger zeus_projektslut_frysvillkor_402 before insert on public.zeus_projekt_kravbindning
  for each row execute function public.zeus_projektslut_granskningsvillkor_402();

-- 143 kan återläsa en redan frusen tupel utan INSERT. Kontrollera vad 143
-- faktiskt återlämnar även vid omtag. Ny frysning passerade redan triggern.
alter function public.zeus_projekt_frys_kravbindning(uuid,uuid,text,uuid) rename to zeus_projekt_frys_original_402;
revoke all on function public.zeus_projekt_frys_original_402(uuid,uuid,text,uuid) from public,anon,authenticated,service_role;
create function public.zeus_projekt_frys_kravbindning(p_task uuid,p_worker uuid,p_commit text,p_granskning uuid)
returns jsonb language plpgsql security definer set search_path=pg_catalog,public,pg_temp as $$
declare
  svar jsonb;
  kb public.zeus_projekt_kravbindning;
begin
  svar := public.zeus_projekt_frys_original_402(p_task,p_worker,p_commit,p_granskning);
  if svar->'ny'='false'::jsonb then
    select * into strict kb from public.zeus_projekt_kravbindning where id=(svar->>'kravbindning_id')::bigint;
    perform public.zeus_projektslut_prova_402(kb.task_id,kb.commit_sha,kb.granskning_id);
  end if;
  return svar;
end $$;
revoke all on function public.zeus_projekt_frys_kravbindning(uuid,uuid,text,uuid) from public,anon,authenticated,service_role;
grant execute on function public.zeus_projekt_frys_kravbindning(uuid,uuid,text,uuid) to service_role;

-- Vid leverans kan arbetaren redan ha tupelns ID. En ny kontroll behövs här
-- även när frysningen och pushkvittot kom före en avbruten körning.
alter function public.zeus_projekt_leverans_satt(bigint,text) rename to zeus_projekt_leverans_original_402;
create function public.zeus_projekt_leverans_satt(p_kravbindning bigint,p_url text)
returns void language plpgsql security definer set search_path=pg_catalog,public,pg_temp as $$
declare
  kb public.zeus_projekt_kravbindning;
begin
  select * into strict kb from public.zeus_projekt_kravbindning where id=p_kravbindning;
  perform public.zeus_projektslut_prova_402(kb.task_id,kb.commit_sha,kb.granskning_id,p_url);
  perform public.zeus_projekt_leverans_original_402(p_kravbindning,p_url);
end $$;
revoke all on function public.zeus_projekt_leverans_satt(bigint,text) from public,anon,authenticated,service_role;

create function public.zeus_selftest_projektslut_granskningsvillkor_402()
returns table(test text,ok boolean,detalj text) language sql set search_path=pg_catalog,public,pg_temp as $$
  select 'Båda 143-skrivningarna kontrolleras',
    (select count(*)=2 from pg_trigger where tgfoid='public.zeus_projektslut_granskningsvillkor_402()'::regprocedure
      and tgenabled='O' and tgrelid in ('public.zeus_granskningar'::regclass,'public.zeus_projekt_kravbindning'::regclass)),null::text
  union all select 'Kontrollerna kan endast köras internt',
    not exists(select from (values('anon'),('authenticated'),('service_role')) r(namn)
      where has_function_privilege(r.namn,'public.zeus_projektslut_granskningsvillkor_402()','execute')
         or has_function_privilege(r.namn,'public.zeus_projektslut_prova_402(uuid,text,uuid,text)','execute')
         or has_function_privilege(r.namn,'public.zeus_projekt_frys_original_402(uuid,uuid,text,uuid)','execute')
         or has_function_privilege(r.namn,'public.zeus_projekt_leverans_original_402(bigint,text)','execute')
         or has_function_privilege(r.namn,'public.zeus_projekt_leverans_satt(bigint,text)','execute')
         or has_function_privilege(r.namn,'public.zeus_projektslut_tidigare_release_402(uuid,uuid,text)','execute')),null::text;
$$;
revoke all on function public.zeus_selftest_projektslut_granskningsvillkor_402() from public,anon,authenticated,service_role;
