do $formaga394$
declare fn constant regprocedure := 'public.zeus_uppdrag_kravd_formaga(text,boolean)'::regprocedure;
begin
  if (select prosrc from pg_proc where oid = fn) is distinct from $kalla$
  select case when p_source is not distinct from 'modellanslutning_aterprov' then 'modellanslutning_aterprov'
    when p_source = 'projektslut_granskning' then 'projektslut_granskning'
    when p_source is not distinct from 'ide_underlag' then 'ide_underlag' when coalesce(p_bygge,false) then 'bygge' end
$kalla$ then
    raise exception '394: oväntad källa för exekverarens förmågegrind';
  end if;
end $formaga394$;
create or replace function public.zeus_uppdrag_kravd_formaga(p_source text,p_bygge boolean)
returns text language sql immutable set search_path=public as $$
  select case when p_source is not distinct from 'modellanslutning_aterprov' then 'modellanslutning_aterprov'
    when p_source is not distinct from 'ide_underlag' then 'ide_underlag' when coalesce(p_bygge,false) then 'bygge' end
$$;
drop trigger zeus_projektslut_granskning_394 on public.agent_events;
drop trigger zeus_zz_projektslut_granskning_budget_394 on public.agent_tasks;
drop function public.zeus_projektslut_granskning_budget_394();
drop function public.zeus_projektslut_granskning_efter_prov_394();
drop function public.zeus_selftest_projektslut_granskning_394();
drop function public.zeus_projektslut_granskning_vanta_394(uuid,uuid,timestamptz,text);
drop function public.zeus_projektslut_granskning_spara_394(uuid,uuid,timestamptz,jsonb);
drop function public.zeus_projektslut_granskning_hamta_394(uuid,uuid,timestamptz);
drop function public.zeus_projektslut_granskning_koa_394(uuid);
drop function public.zeus_projektslut_granskningsgrund_394(uuid);
-- Lämna mottagna utfall och uppdrag läsbara genom de vanliga händelserna.
update public.agent_tasks t set status='cancelled', completed_at=clock_timestamp()
  from public.zeus_projektslut_granskning_394 g where t.id=g.task_id and t.status in ('pending','claimed','running');
insert into public.agent_events(event_type,task_id,data)
select 'projektslut_granskning_aterstalld_394',task_id,to_jsonb(g)-'task_id'
  from public.zeus_projektslut_granskning_394 g;
drop table public.zeus_projektslut_granskning_394;
