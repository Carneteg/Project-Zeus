lock table public.zeus_projektslut_granskarbindning_398 in access exclusive mode nowait;
do $$ begin
  if exists(select from public.zeus_projektslut_granskarbindning_398 b join public.agent_tasks t on t.id=b.task_id
            where t.status not in ('completed','cancelled')) then
    raise exception '402: avsluta aktiva granskaruppdrag före återställning';
  end if;
end $$;
drop function public.zeus_projekt_leverans_satt(bigint,text);
alter function public.zeus_projekt_leverans_original_402(bigint,text) rename to zeus_projekt_leverans_satt;
drop function public.zeus_projekt_frys_kravbindning(uuid,uuid,text,uuid);
alter function public.zeus_projekt_frys_original_402(uuid,uuid,text,uuid) rename to zeus_projekt_frys_kravbindning;
grant execute on function public.zeus_projekt_frys_kravbindning(uuid,uuid,text,uuid) to service_role;
drop trigger zeus_projektslut_frysvillkor_402 on public.zeus_projekt_kravbindning;
drop trigger zeus_projektslut_sparvillkor_402 on public.zeus_granskningar;
drop function public.zeus_projektslut_granskningsvillkor_402();
drop function public.zeus_selftest_projektslut_granskningsvillkor_402();
drop function public.zeus_projektslut_tidigare_release_402(uuid,uuid,text);
drop function public.zeus_projektslut_prova_402(uuid,text,uuid,text);
