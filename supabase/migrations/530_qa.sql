-- Komplettera en missad slutrad för själva rökprovet. Leverans bedöms separat.
create function public.zeus_qa_avstam_530() returns boolean
language plpgsql set search_path = pg_catalog, public, pg_temp as $$
declare
  r record;
  referens text;
begin
  if not pg_try_advisory_xact_lock(530,1) then return false; end if;
  select n.natt,n.order_id,n.project_id into r
    from public.zeus_rokprov n
    join public.board_projects p on p.id=n.project_id
    join public.zeus_byggorder b on b.id=n.order_id and b.plan_id=n.plan_id and b.project_id=p.id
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
  if exists(select from public.zeus_rollhandelse where projekt_id=r.project_id
       and roll='qa' and kalla='rokprov' and status in ('klar','hinder')
       and belagg like '%'||r.order_id::text||'%') then return false; end if;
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
    if exists(select from cron.job where jobname='zeus-qa-530') then raise exception '530: upptaget jobb'; end if;
    perform cron.schedule('zeus-qa-530','12 5,7 * * *','select public.zeus_qa_avstam_530()');
  end if;
end $$;
