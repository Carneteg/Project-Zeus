-- Bevara sparade 397-underlag i händelseloggen. Kräv avslutade köposter före återställning.
do $kontroll397$
begin
  -- Samma tabellås som DROP TRIGGER behöver. Ta det före läsningen av kön,
  -- så att en parallell positiv 394-kvittens inte kan skapa ett föräldralöst uppdrag.
  lock table public.agent_tasks in access exclusive mode nowait;
  if (select prosrc from pg_proc where oid='public.zeus_uppdrag_kravd_formaga(text,boolean)'::regprocedure)
     is distinct from $kalla$
  select case when p_source is not distinct from 'modellanslutning_aterprov' then 'modellanslutning_aterprov'
    when p_source in ('projektslut_granskning','projektslut_kravunderlag') then p_source
    when p_source is not distinct from 'ide_underlag' then 'ide_underlag' when coalesce(p_bygge,false) then 'bygge' end
$kalla$ then
    raise exception '397: förmågefunktionen har senare ändrats';
  end if;
  if exists(select from public.zeus_projektslut_kravunderlag_397 u join public.agent_tasks t on t.id=u.task_id
            where t.status not in ('completed','cancelled')) then
    raise exception '397: aktiva eller omtagbara specialuppdrag måste hanteras före återställning';
  end if;
end $kontroll397$;

drop trigger zeus_projektslut_kravunderlag_397 on public.agent_tasks;
drop trigger zeus_zz_projektslut_kravunderlag_budget_397 on public.agent_tasks;
drop function public.zeus_selftest_projektslut_kravunderlag_397();
drop function public.zeus_projektslut_kravunderlag_spara_397(uuid,uuid,timestamptz,jsonb,jsonb,text);
drop function public.zeus_projektslut_kravunderlag_hamta_397(uuid,uuid,timestamptz);
drop function public.zeus_projektslut_kravunderlag_vanta_397(uuid,uuid,timestamptz,text);
drop function public.zeus_projektslut_kravunderlag_efter_release_397();
drop function public.zeus_projektslut_kravunderlag_koa_397(uuid);
drop function public.zeus_projektslut_kravunderlag_grund_397(uuid);
drop function public.zeus_projektslut_byggfamiljer_397(uuid,jsonb);
drop function public.zeus_projektslut_kravunderlag_budget_397();
drop table public.zeus_projektslut_kravunderlag_397;

create or replace function public.zeus_uppdrag_kravd_formaga(p_source text,p_bygge boolean)
returns text language sql immutable set search_path=public as $$
  select case when p_source is not distinct from 'modellanslutning_aterprov' then 'modellanslutning_aterprov'
    when p_source = 'projektslut_granskning' then 'projektslut_granskning'
    when p_source is not distinct from 'ide_underlag' then 'ide_underlag' when coalesce(p_bygge,false) then 'bygge' end
$$;
