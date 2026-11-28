-- 372: teknisk körstatus och resultatets acceptans är två skilda fakta.
-- #1140, etapp 2 punkt 3. Befintlig status och behörigheter ändras inte.

alter table public.agent_tasks
  add column teknisk_status text not null default 'ej_kord'
    check (teknisk_status in ('ej_kord','pagar','klar','fel','noop')),
  add column acceptans_status text not null default 'ej_bedomd'
    check (acceptans_status in ('ej_bedomd','godkand','underkand','ej_tillampbar'));
alter table public.zeus_byggplaner
  add column teknisk_status text not null default 'klar'
    check (teknisk_status in ('ej_kord','pagar','klar','fel','noop')),
  add column acceptans_status text not null default 'ej_bedomd'
    check (acceptans_status in ('ej_bedomd','godkand','underkand','ej_tillampbar'));
alter table public.zeus_byggorder
  add column teknisk_status text not null default 'ej_kord'
    check (teknisk_status in ('ej_kord','pagar','klar','fel','noop')),
  add column acceptans_status text not null default 'ej_bedomd'
    check (acceptans_status in ('ej_bedomd','godkand','underkand','ej_tillampbar'));
alter table public.zeus_moln_korningar
  add column teknisk_status text not null default 'ej_kord'
    check (teknisk_status in ('ej_kord','pagar','klar','fel','noop')),
  add column acceptans_status text not null default 'ej_bedomd'
    check (acceptans_status in ('ej_bedomd','godkand','underkand','ej_tillampbar'));

comment on column public.agent_tasks.teknisk_status is '372: om körningen tekniskt gick; säger inget om resultatet godtogs.';
comment on column public.agent_tasks.acceptans_status is '372: om resultatet godtogs; separat från agent_tasks.status.';
comment on column public.zeus_byggplaner.teknisk_status is '372: om plansteget tekniskt kördes.';
comment on column public.zeus_byggplaner.acceptans_status is '372: om planen godtogs med sitt evidens.';
comment on column public.zeus_byggorder.teknisk_status is '372: om ordersteget tekniskt kördes.';
comment on column public.zeus_byggorder.acceptans_status is '372: om leveransen godtogs; en klar plan utan adress är underkänd.';
comment on column public.zeus_moln_korningar.teknisk_status is '372: workflowutfall; tom kö är noop, inte leverans.';
comment on column public.zeus_moln_korningar.acceptans_status is '372: acceptans av workflowets effekt.';

create or replace function public.zeus_statuspar_sammanstall_372()
returns integer language plpgsql security definer set search_path = public as $$
declare n integer := 0; x integer;
begin
  update agent_tasks t set
    teknisk_status = case t.status
      when 'completed' then 'klar' when 'failed' then 'fel' when 'cancelled' then 'fel'
      when 'claimed' then 'pagar' when 'running' then 'pagar' when 'waiting_approval' then 'pagar'
      else 'ej_kord' end,
    acceptans_status = case
      when exists (select 1 from agent_events e where e.task_id=t.id and e.event_type='projektanalys_nekad') then 'underkand'
      when exists (select 1 from agent_events e where e.task_id=t.id and e.event_type='projektanalys_sparad') then 'godkand'
      else t.acceptans_status end
   where (t.teknisk_status, t.acceptans_status) is distinct from
         (case t.status when 'completed' then 'klar' when 'failed' then 'fel' when 'cancelled' then 'fel'
            when 'claimed' then 'pagar' when 'running' then 'pagar' when 'waiting_approval' then 'pagar' else 'ej_kord' end,
          case when exists (select 1 from agent_events e where e.task_id=t.id and e.event_type='projektanalys_nekad') then 'underkand'
               when exists (select 1 from agent_events e where e.task_id=t.id and e.event_type='projektanalys_sparad') then 'godkand'
               else t.acceptans_status end);
  get diagnostics x = row_count; n := n + x;

  update zeus_moln_korningar k set
    teknisk_status = case when k.status in ('begard','startad') then 'pagar'
      when k.status = 'klar' and k.task_id is null and k.byggorder_id is null then 'noop'
      when k.status = 'klar' then 'klar' when k.status in ('fel','avbruten') then 'fel' else 'ej_kord' end,
    acceptans_status = case when k.status = 'klar' and k.task_id is null and k.byggorder_id is null then 'ej_tillampbar'
      when k.status = 'klar' then 'ej_bedomd' when k.status in ('fel','avbruten') then 'underkand' else 'ej_bedomd' end
   where (k.teknisk_status, k.acceptans_status) is distinct from
    (case when k.status in ('begard','startad') then 'pagar'
      when k.status = 'klar' and k.task_id is null and k.byggorder_id is null then 'noop'
      when k.status = 'klar' then 'klar' when k.status in ('fel','avbruten') then 'fel' else 'ej_kord' end,
     case when k.status = 'klar' and k.task_id is null and k.byggorder_id is null then 'ej_tillampbar'
      when k.status = 'klar' then 'ej_bedomd' when k.status in ('fel','avbruten') then 'underkand' else 'ej_bedomd' end);
  get diagnostics x = row_count; n := n + x;

  update zeus_byggplaner p set
    teknisk_status = 'klar',
    acceptans_status = case
      when p.status in ('avslagen','ersatt') then 'underkand'
      when p.status in ('godkand','klar') and p.foreslagen_av_task is not null
       and not exists (select 1 from zeus_repo_lasningar r where r.task_id=p.foreslagen_av_task and r.status='ok')
       then 'underkand'
      when p.status in ('godkand','klar') then 'godkand'
      else 'ej_bedomd' end
   where (p.teknisk_status, p.acceptans_status) is distinct from ('klar', case
      when p.status in ('avslagen','ersatt') then 'underkand'
      when p.status in ('godkand','klar') and p.foreslagen_av_task is not null
       and not exists (select 1 from zeus_repo_lasningar r where r.task_id=p.foreslagen_av_task and r.status='ok')
       then 'underkand'
      when p.status in ('godkand','klar') then 'godkand' else 'ej_bedomd' end);
  get diagnostics x = row_count; n := n + x;

  update zeus_byggorder o set
    teknisk_status = case when o.status in ('byggs','granskas') then 'pagar'
      when o.status in ('godkand','underkand','stoppad') then 'klar' else 'ej_kord' end,
    acceptans_status = case
      when o.status in ('underkand','stoppad') then 'underkand'
      when o.status='godkand' and exists (select 1 from zeus_byggplaner p where p.id=o.plan_id and p.status='klar')
       and not exists (select 1 from zeus_projektbyggen b where b.project_id=o.project_id and b.status='klar' and nullif(b.url,'') is not null)
       then 'underkand'
      when o.status='godkand' then 'godkand' else 'ej_bedomd' end
   where (o.teknisk_status, o.acceptans_status) is distinct from
    (case when o.status in ('byggs','granskas') then 'pagar' when o.status in ('godkand','underkand','stoppad') then 'klar' else 'ej_kord' end,
     case when o.status in ('underkand','stoppad') then 'underkand'
      when o.status='godkand' and exists (select 1 from zeus_byggplaner p where p.id=o.plan_id and p.status='klar')
       and not exists (select 1 from zeus_projektbyggen b where b.project_id=o.project_id and b.status='klar' and nullif(b.url,'') is not null)
       then 'underkand' when o.status='godkand' then 'godkand' else 'ej_bedomd' end);
  get diagnostics x = row_count; n := n + x;
  return n;
end $$;
revoke all on function public.zeus_statuspar_sammanstall_372() from public, anon, authenticated, service_role;

do $migration372$
declare v text;
begin
  v := pg_get_functiondef('public.zeus_stopp_svep_339()'::regprocedure);
  if position('zeus_stopp_omplanera_svep_367' in v) = 0 or length(v) - length(replace(v, 'return n;', '')) <> length('return n;') then
    raise exception '372: zeus_stopp_svep_339 har inte produktionens form efter 367';
  end if;
  if position('zeus_statuspar_sammanstall_372' in v) = 0 then
    v := replace(v, 'return n;', E'n := n + zeus_statuspar_sammanstall_372();\n  return n;');
    execute v;
  end if;
end
$migration372$;

create or replace view public.zeus_stegstatus_372 with (security_invoker=true) as
select 'uppdrag'::text as stegtyp, id, projekt_id, teknisk_status, acceptans_status from agent_tasks
union all select 'plan', id, project_id, teknisk_status, acceptans_status from zeus_byggplaner
union all select 'order', id, project_id, teknisk_status, acceptans_status from zeus_byggorder
union all select 'molnkorning', id, null::uuid, teknisk_status, acceptans_status from zeus_moln_korningar;
revoke all on public.zeus_stegstatus_372 from public, anon;

create or replace function public.zeus_selftest_tva_statusar_372()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
begin
  test := 'fyra tabeller har två separata statusfält';
  ok := (select count(*) from information_schema.columns where table_schema='public'
          and table_name in ('agent_tasks','zeus_byggplaner','zeus_byggorder','zeus_moln_korningar')
          and column_name in ('teknisk_status','acceptans_status')) = 8;
  detalj := null; return next;
  test := 'nekad baslinje kan inte vara accepterad';
  ok := position('projektanalys_nekad' in pg_get_functiondef('public.zeus_statuspar_sammanstall_372()'::regprocedure)) > 0;
  detalj := null; return next;
  test := 'tom grön workflow är noop';
  ok := position($needle$then 'noop'$needle$ in pg_get_functiondef('public.zeus_statuspar_sammanstall_372()'::regprocedure)) > 0;
  detalj := null; return next;
  test := 'plan kräver repo och klar leverans kräver adress';
  ok := position('zeus_repo_lasningar' in pg_get_functiondef('public.zeus_statuspar_sammanstall_372()'::regprocedure)) > 0
    and position('zeus_projektbyggen' in pg_get_functiondef('public.zeus_statuspar_sammanstall_372()'::regprocedure)) > 0;
  detalj := null; return next;
end $$;
revoke all on function public.zeus_selftest_tva_statusar_372() from public, anon, authenticated, service_role;
