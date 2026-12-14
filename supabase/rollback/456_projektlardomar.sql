-- Säker återställning, i en transaktion. Behåll isolering, textankare och
-- stängda API-anrop. Återgå till 189:s sortering och antal, utan global läsning.
-- Varken ett äldre null-anrop eller en order på fel plan får ge råa utfall.
do $fore$
begin
  if md5(pg_get_functiondef('public.zeus_bygg_lardomar(uuid,integer,uuid)'::regprocedure))
     is distinct from '9817acc3bc327ce9edb814354ac07434' then
    raise exception '456: okänd källa vid återställning';
  end if;
end $fore$;
create or replace function public.zeus_bygg_lardomar(p_projekt uuid, p_antal integer default 3, p_utom uuid default null)
returns text language sql stable security invoker set search_path = public, pg_temp as $fn$
  select string_agg('- ' || left(x.utfall, 300), E'\n')
  from (select o.utfall from public.zeus_byggorder o
         where o.status in ('underkand', 'stoppad') and o.utfall is not null
           and o.utfall not like 'Planen ersattes%' and o.utfall not like 'Ägaren avfärdade%'
           and o.id is distinct from p_utom and o.project_id = p_projekt
           and exists (select 1 from public.zeus_byggplaner b where b.id=o.plan_id and b.project_id=p_projekt)
         order by o.uppdaterad_at desc limit greatest(p_antal, 0)) x
$fn$;
drop function public.zeus_selftest_projektlardomar_456();
