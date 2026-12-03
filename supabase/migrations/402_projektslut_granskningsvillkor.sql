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

-- 143 återläser en befintlig frysning utan ny INSERT. Låt pågående äldre
-- frysningar få en uttrycklig avstämning före installationen. NOWAIT medger omtag.
lock table public.zeus_projekt_kravbindning in share row exclusive mode nowait;
do $$ begin
  if exists(select from public.zeus_projekt_kravbindning kb join public.agent_tasks t on t.id=kb.task_id
            where t.status not in ('completed','cancelled') and
              (exists(select from public.zeus_projektslut_granskarbindning_398 b where b.task_id=t.id)
               or public.zeus_projektslut_tidigare_release_402(t.id,t.projekt_id,kb.commit_sha))) then
    raise exception '402: stäm av tidigare frusen och ännu omtagbar slutgranskning före installation';
  end if;
end $$;

create function public.zeus_projektslut_granskningsvillkor_402()
returns trigger language plpgsql security definer set search_path=pg_catalog,public,pg_temp as $$
declare
  uppgift public.agent_tasks;
  omdome uuid;
  underlag bigint;
  lasning jsonb;
  bevis jsonb;
begin
  select * into strict uppgift from public.agent_tasks where id=new.task_id;
  select b.underlag_event_id into underlag from public.zeus_projektslut_granskarbindning_398 b
    where b.task_id=uppgift.id;
  if underlag is null then
    if not public.zeus_projektslut_tidigare_release_402(uppgift.id,uppgift.projekt_id,new.commit_sha) then
      return new;
    end if;
    raise sqlstate 'P0402' using message='402: en separat granskning av publicerad release kräver 398-bindning';
  end if;

  if tg_table_name='zeus_granskningar' then omdome := new.id;
  else omdome := new.granskning_id;
  end if;
  -- Samma återläsning efter avbrott och i den ursprungliga skrivtransaktionen.
  -- Den hittar 324:s avslutade anrop för precis denna arbetare och claim.
  lasning := public.zeus_projektslut_granskarbevis_398(
    uppgift.id,uppgift.claimed_by,uppgift.claimed_at,underlag);
  if lasning->>'code'='review_exists' and (lasning->>'granskning_id')::uuid=omdome
     and lasning->>'anrop_id' is not null then
    bevis := public.zeus_projektslut_granskarbevis_398(uppgift.id,uppgift.claimed_by,uppgift.claimed_at,
      underlag,omdome,(lasning->>'anrop_id')::uuid);
  end if;
  if (bevis->>'code',bevis->>'release_sha',bevis->>'project_id') is distinct from
       ('review_observed',new.commit_sha,uppgift.projekt_id::text) then
    raise sqlstate 'P0402' using message='402: 398 kunde inte styrka granskningen för aktuell claim, krav och release';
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

create function public.zeus_selftest_projektslut_granskningsvillkor_402()
returns table(test text,ok boolean,detalj text) language sql set search_path=pg_catalog,public,pg_temp as $$
  select 'Båda 143-skrivningarna kontrolleras',
    (select count(*)=2 from pg_trigger where tgfoid='public.zeus_projektslut_granskningsvillkor_402()'::regprocedure
      and tgenabled='O' and tgrelid in ('public.zeus_granskningar'::regclass,'public.zeus_projekt_kravbindning'::regclass)),null::text
  union all select 'Kontrollerna kan endast köras internt',
    not exists(select from (values('anon'),('authenticated'),('service_role')) r(namn)
      where has_function_privilege(r.namn,'public.zeus_projektslut_granskningsvillkor_402()','execute')
         or has_function_privilege(r.namn,'public.zeus_projektslut_tidigare_release_402(uuid,uuid,text)','execute')),null::text;
$$;
revoke all on function public.zeus_selftest_projektslut_granskningsvillkor_402() from public,anon,authenticated,service_role;
