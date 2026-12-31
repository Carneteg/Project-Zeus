-- Observera enbart. Inga modelluppdrag, externa anrop eller omstarter.
create function public.zeus_utfall_529(p_nu timestamptz)
returns table(kedja text, ref uuid, lage text, ansvar text, nasta text)
language sql stable set search_path = pg_catalog, public, pg_temp as $$
with lokal as (
  select p_nu at time zone 'Europe/Stockholm' as nu
), dags as (
  select s.id,s.workspace_id,s.run_at,d.nu::date as dag,s.last_run_at
  from public.agent_schedules s cross join lokal d
  where s.enabled and (s.run_dow is null or s.run_dow=extract(dow from d.nu))
    and (s.run_dom is null or s.run_dom=extract(day from d.nu))
    and d.nu>=d.nu::date+s.run_at+interval '20 minutes'
    and (position('[UTSKICK]' in s.goal)=0 or public.zeus_utskick_har_arbete_526())
), schemautfall as (
  select s.id,case
    when t.id is null then 'saknar uppdrag'
    when t.status in ('failed','cancelled') or t.i_felko then 'misslyckat'
    when t.status='waiting_approval' then 'ägarbeslut'
    when t.status in ('pending','claimed','running') and t.created_at<=p_nu-interval '60 minutes'
      then 'utred väntan' end as fel
  from dags s left join lateral (
    select a.id,a.status,a.i_felko,a.created_at from public.agent_tasks a
    where a.schedule_id=s.id and a.workspace_id=s.workspace_id and a.created_at<=p_nu
      and (a.created_at>=(s.dag+s.run_at) at time zone 'Europe/Stockholm'
           or a.status in ('pending','claimed','running','waiting_approval')
           -- 526 stämplar även när ett tidigare uppdrag fortfarande pågår.
           or (s.last_run_at between ((s.dag+s.run_at) at time zone 'Europe/Stockholm') and p_nu
               and a.created_at<=s.last_run_at and a.completed_at>=s.last_run_at))
    order by a.created_at desc,a.id limit 1
  ) t on true
)
select 'schema',id,fel,'Zeus','Kontrollera budget, arbetare, kvitto och eventuell ägargrind'
from schemautfall where fel is not null
union all
select 'idé',i.id,'styrelsens beslut saknas','Zeus','Bevara expert- och domarunderlag. Granska endast styrelsesteget'
from public.zeus_ideer i where i.status='analys'
  and exists(select from public.zeus_rad r join public.agent_tasks t on t.rad_id=r.id
    where r.ide_id=i.id and t.rad_roll='board' and t.status='failed' and t.i_felko
      and not exists(select from public.zeus_ide_bedomningar d where d.rad_id=r.id)
      and not exists(select from public.zeus_rad ny where ny.ide_id=i.id
        and ny.id<>r.id and ny.created_at>=r.created_at))
union all
select 'byggorder',b.id,'planerad med avslutat fel','Zeus','Pröva aktuell plan, föregående del och ersättningsorder före omtag'
from public.zeus_byggorder b join public.zeus_byggplaner l on l.id=b.plan_id and l.project_id=b.project_id
join public.board_projects p on p.id=b.project_id join public.agent_tasks t on t.id=b.task_id
where p.status='aktiv' and l.status='godkand' and b.status='planerad'
  and t.status in ('failed','cancelled') and not public.zeus_projekt_pausar(p.id)
  and not exists(select from public.zeus_byggorder x where x.plan_id=b.plan_id and x.del_nr=b.del_nr and x.forsok>b.forsok)
union all
select 'projektarbetare',t.id,'saknar tillgänglig projektarbetare','Zeus','Kontrollera arbetsyta, förmåga, puls och tillåten körväg'
from public.agent_tasks t join public.zeus_workspaces w on w.id=t.workspace_id
join public.board_projects p on p.id=t.projekt_id
where w.slug='projekt' and t.status='pending' and t.projekt_typ in ('komponent','marknad')
  and p.status='aktiv' and not public.zeus_projekt_pausar(p.id)
  and not exists(select from public.agent_workers a where a.enabled and a.name<>'zeus-cloud'
    and 'projekt'=any(a.capabilities) and a.last_seen_at between p_nu-interval '15 minutes' and p_nu)
union all
select 'rökprov',r.order_id,x.fel,'Zeus',x.atgard
from public.zeus_rokprov r
left join public.zeus_projekt_leveranskvitton k on k.order_id=r.order_id and k.project_id=r.project_id
cross join lateral (values
 ('QA-slutrad saknas','Stäm av slutstatus mot rolloggen',not exists(
   select from public.zeus_rollhandelse h where h.projekt_id=r.project_id and h.roll='qa'
   and h.kalla='rokprov' and h.status='klar' and h.tid>=r.startad_at
   and h.belagg like '%'||r.order_id::text||'%')),
 ('ofullständig leverans','Kontrollera publiceringsgrind, webbläsarprov och besöksrad',k.status is distinct from 'klar'
   or not exists(select from public.zeus_projekt_besok v where v.id=k.besok_id and v.project_id=r.project_id))
) x(fel,atgard,saknas)
where r.avslut='klar' and r.avslutad_at<=p_nu-interval '20 minutes' and x.saknas
  and r.natt=(select max(natt) from public.zeus_rokprov where avslut='klar' and avslutad_at<=p_nu-interval '20 minutes')
$$;
revoke all on function public.zeus_utfall_529(timestamptz) from public, anon, authenticated, service_role;

create index zeus_utfall_529_idx on public.agent_events(id desc) where event_type='utfall_529';
create function public.zeus_utfallsvakt_529() returns void
language plpgsql set search_path = pg_catalog, public, pg_temp as $$
declare fynd jsonb;
begin
  if not pg_try_advisory_xact_lock(529,1) then return; end if;
  select coalesce(jsonb_agg(to_jsonb(x) order by kedja,ref,lage),'[]') into fynd
    from public.zeus_utfall_529(now()) x;
  if fynd is distinct from (select data->'fynd' from public.agent_events
       where event_type='utfall_529' order by id desc limit 1) then
    insert into public.agent_events(event_type,data) values ('utfall_529',jsonb_build_object('fynd',fynd));
  end if;
end $$;
revoke all on function public.zeus_utfallsvakt_529() from public, anon, authenticated, service_role;

do $$
begin
  if to_regclass('cron.job') is not null and to_regprocedure('cron.schedule(text,text,text)') is not null then
    if exists(select from cron.job where jobname='zeus-utfall-529') then raise exception '529: upptaget jobb'; end if;
    perform cron.schedule('zeus-utfall-529','8,23,38,53 * * * *','select public.zeus_utfallsvakt_529()');
  end if;
end $$;
