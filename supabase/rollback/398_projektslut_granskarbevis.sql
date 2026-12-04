-- Historiska underlags-ID och digest finns kvar i uppgiftens agent_events.
lock table public.zeus_projektslut_granskarbindning_398 in access exclusive mode nowait;
do $$ begin
  if exists(select from public.zeus_projektslut_granskarbindning_398 b join public.agent_tasks t on t.id=b.task_id
            where t.status not in ('completed','cancelled')) then
    raise exception '398: avsluta aktiva granskaruppdrag innan läsporten återställs';
  end if;
end $$;
drop function public.zeus_selftest_projektslut_granskarbevis_398();
drop function public.zeus_projektslut_granskarbevis_398(uuid,uuid,timestamptz,bigint,uuid,uuid);
drop table public.zeus_projektslut_granskarbindning_398;
