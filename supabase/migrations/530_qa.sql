-- Komplettera en missad slutrad för själva rökprovet. Leverans bedöms separat.
create function public.zeus_qa_avstam_530() returns boolean
language plpgsql set search_path = pg_catalog, public, pg_temp as $$
declare
  r record;
  referens text;
begin
  if not pg_try_advisory_xact_lock(530,1) then return false; end if;
  select n.natt,n.order_id,n.project_id,b.id as slutorder,b.pr_nummer,b.kedja into r
    from public.zeus_rokprov n
    join public.board_projects p on p.id=n.project_id
    -- Rökprovet behåller första ordern. Följ bara en obruten kedja för samma del.
    cross join lateral (
      with recursive led as (
        select a.id,a.del_nr,a.forsok,a.status,a.pr_nummer,a.head_sha,array[a.id] as kedja
          from public.zeus_byggorder a
         where a.id=n.order_id and a.plan_id=n.plan_id and a.project_id=n.project_id
        union all
        select x.id,x.del_nr,x.forsok,x.status,x.pr_nummer,x.head_sha,l.kedja||x.id
          from led l join public.zeus_byggorder x on x.foregaende=l.id
         where l.status='underkand' and x.plan_id=n.plan_id and x.project_id=n.project_id
           and x.del_nr=l.del_nr and x.forsok=l.forsok+1
           and not exists(select from public.zeus_byggorder y where y.foregaende=l.id and y.id<>x.id)
      )
      select * from led l where not exists(
        select from public.zeus_byggorder y where y.foregaende=l.id
          or (y.plan_id=n.plan_id and y.del_nr=l.del_nr and y.forsok>l.forsok))
    ) b
    join public.zeus_projekt_leveranskvitton k on k.order_id=b.id and k.project_id=p.id
   where n.project_id=public.zeus_rokprov_projekt() and p.slug='rokprov-sandlada'
     and p.status='aktiv' and not public.zeus_projekt_pausar(p.id)
     and n.natt=(now() at time zone 'UTC')::date and n.avslut='klar' and n.steg='mergad'
     and n.avslutad_at between n.startad_at and now()-interval '10 minutes'
     and b.status='godkand' and b.pr_nummer=k.pr_nummer and b.head_sha=k.head_sha
     and k.granskad_sha=k.head_sha and k.head_sha ~ '^[0-9a-f]{40}$'
     and k.mergad_sha ~ '^[0-9a-f]{40}$'
   for update of n;
  if not found then return false; end if;
  referens := 'rökprov '||r.natt||', byggorder '||r.order_id;
  if r.slutorder<>r.order_id then
    referens := referens||', godkänt omförsök '||r.slutorder;
  end if;
  referens := referens||', PR '||r.pr_nummer;
  if exists(select from public.zeus_rollhandelse where projekt_id=r.project_id
       and roll='qa' and kalla='rokprov' and status in ('klar','hinder')
       and exists(select from unnest(r.kedja) as led(id) where belagg like '%'||led.id::text||'%')) then return false; end if;
  perform public.zeus_rollhandelse_lagg(r.project_id,'qa',
    'Efterkontroll av rökprovet. Byggordern nådde merge.',
    'Godkänd order och kvitto har samma projekt, PR och granskade version.',
    'klar',referens,'Pröva publicering, webbläsarkrav och besöksrad separat.','rokprov');
  return true;
end $$;
revoke all on function public.zeus_qa_avstam_530() from public, anon, authenticated, service_role;
do $$
begin
  if to_regclass('cron.job') is not null and to_regprocedure('cron.schedule(text,text,text)') is not null then
    if exists(select from cron.job where jobname in ('zeus-qa-530','zeus-qa-530-05','zeus-qa-530-07')
        or command='select public.zeus_qa_avstam_530()') then raise exception '530: upptaget jobb'; end if;
    -- Hälsokontrollen i 341 känner igen en fast timme per jobb.
    perform cron.schedule('zeus-qa-530-05','12 5 * * *','select public.zeus_qa_avstam_530()');
    perform cron.schedule('zeus-qa-530-07','12 7 * * *','select public.zeus_qa_avstam_530()');
  end if;
end $$;

-- Läsprov för driftflödet. Ingen avstämning eller skrivning av rollhändelser.
create function public.zeus_selftest_qa_530() returns table(test text, ok boolean, detalj text)
language plpgsql stable set search_path = pg_catalog, public, pg_temp as $$
begin
  return query
  select '530 rätt version och låst sökväg'::text,
    coalesce((select md5(p.prosrc)='1a5fff3b664faeb2ebabc7c119df51e1' and not p.prosecdef
      and 'search_path=pg_catalog, public, pg_temp'=any(p.proconfig)
      from pg_proc p where p.oid=to_regprocedure('public.zeus_qa_avstam_530()')),false),
    'Kontroll av installerad QA-funktion'::text
  union all
  select '530 API-roller saknar körbehörighet',
    coalesce(bool_and(not has_function_privilege(r, 'public.zeus_qa_avstam_530()', 'execute')),false),
    'anon, authenticated och service_role'
  from unnest(array['anon','authenticated','service_role']) roller(r);
  if to_regclass('cron.job') is null then
    return query select '530 båda körtiderna'::text, false, 'cron.job saknas'::text;
    return;
  end if;
  return query
    select '530 båda körtiderna'::text,
      count(*)=2 and count(distinct j.jobname)=2 and count(*) filter (
        where (j.jobname,j.schedule) in (('zeus-qa-530-05','12 5 * * *'),('zeus-qa-530-07','12 7 * * *'))
          and j.active and j.database=current_database()
          and j.command='select public.zeus_qa_avstam_530()'
          and public.zeus_halsa_cron_minuter(j.schedule)=1440)=2,
      '05.12 och 07.12 UTC, två aktiva dagliga jobb'::text
    from cron.job j where j.jobname in ('zeus-qa-530','zeus-qa-530-05','zeus-qa-530-07')
      or j.command='select public.zeus_qa_avstam_530()';
end;
$$;
revoke all on function public.zeus_selftest_qa_530() from public, anon, authenticated, service_role;
