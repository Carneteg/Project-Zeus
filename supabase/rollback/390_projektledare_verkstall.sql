-- Återställ 390. Bevara ordinarie kö, beslut, ärenden, order och genomförda händelser.
do $markor390r$
declare
  f regprocedure := 'public.zeus_projektledare_mal(uuid,text,jsonb)'::regprocedure;
  src text := pg_get_functiondef(f);
begin
  if md5(src) is distinct from '4b93c49f9f0918cdf02be2280a91deaf' then
    raise exception '390 återställning: oväntad källa för 377:s projektledarmål';
  end if;
  src := replace(src, $old$replace(left(coalesce(p.name, '?'), 120), '[IDÉUNDERLAG]', '［IDÉUNDERLAG］')$old$,
    $new$left(coalesce(p.name, '?'), 120)$new$);
  src := replace(src, $old$replace(left(v_fraga, 1000), '[IDÉUNDERLAG]', '［IDÉUNDERLAG］')$old$,
    $new$left(v_fraga, 1000)$new$);
  src := replace(src, $old$replace(left(v_underlag::text, 10000), '[IDÉUNDERLAG]', E'\\u005bIDÉUNDERLAG\\u005d')$old$,
    $new$left(v_underlag::text, 10000)$new$);
  execute src;
  if md5(pg_get_functiondef(f)) is distinct from '0b2b74cbfead97c58dff0faf6a18896f' then
    raise exception '390 återställning: 377:s exakta projektledarmål kunde inte återställas';
  end if;
end $markor390r$;

do $cron390$
begin
  if to_regclass('cron.job') is not null and to_regprocedure('cron.unschedule(text)') is not null then
    if exists (select 1 from cron.job where jobname = 'zeus-projektledare-verkstall-390') then
      perform cron.unschedule('zeus-projektledare-verkstall-390');
    end if;
  end if;
end $cron390$;

-- Hindra ett pågående svep från att verkställa en ändring mellan arkivering och borttagning.
lock table public.zeus_projektledare_arbete_390 in access exclusive mode;
insert into public.agent_events(task_id, event_type, data)
select a.task_id, 'projektledare_aterstallning_390', to_jsonb(a)
  from public.zeus_projektledare_arbete_390 a;

drop function public.zeus_selftest_projektledare_390();
drop function public.zeus_projektledare_svep_390();
drop function public.zeus_projektledare_steg_390(uuid);
drop function public.zeus_projektledare_kravunderlag_390(uuid, uuid, integer);
drop function public.zeus_projektslut_atgard_390(uuid, uuid);
drop function public.zeus_projektslut_kvitton_390(uuid, uuid);
drop function public.zeus_projektledare_legacykrav_390(uuid);
drop function public.zeus_projektledare_stopp_390(uuid);
drop function public.zeus_projektledare_start_390(uuid);
drop function public.zeus_projektledare_las_390(uuid);
drop table public.zeus_projektledare_arbete_390;
