lock table public.zeus_projektslut_granskarbindning_398 in access exclusive mode nowait;
do $$ begin
  if exists(select from public.zeus_projektslut_granskarbindning_398 b join public.agent_tasks t on t.id=b.task_id
            where t.status not in ('completed','cancelled')) then
    raise exception '402: avsluta aktiva granskaruppdrag före återställning';
  end if;
end $$;
drop trigger zeus_projektslut_frysvillkor_402 on public.zeus_projekt_kravbindning;
drop trigger zeus_projektslut_sparvillkor_402 on public.zeus_granskningar;
drop function public.zeus_projektslut_granskningsvillkor_402();
drop function public.zeus_selftest_projektslut_granskningsvillkor_402();
drop function public.zeus_projektslut_tidigare_release_402(uuid,uuid,text);
