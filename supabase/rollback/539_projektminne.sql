-- Återställer byggarens och planerarens urval exakt. Sparade arbetssätt tas bort med tabellen. Kör i en transaktion.
do $ater539$
declare
  ny text := md5(pg_get_functiondef('public.zeus_bygg_lardomar(uuid,integer,uuid)'::regprocedure));
begin
  execute replace(pg_get_functiondef('public.zeus_byggorder_mal(uuid)'::regprocedure),
    $ny$                  || public.zeus_byggarens_lardomar_539(o.id), '')$ny$,
    $gammal$                  || (select string_agg('- ' || left(x.utfall, 300), E'\n')
                        from (select u.utfall from zeus_byggorder u
                               where u.project_id = o.project_id and u.del_nr <> o.del_nr
                                 and u.status in ('underkand', 'stoppad') and u.utfall is not null
                                 and u.utfall not like 'Planen ersattes%' and u.utfall not like 'Ägaren avfärdade%'
                               order by u.uppdaterad_at desc limit 3) x), '')$gammal$);
  execute replace(pg_get_functiondef('public.zeus_selftest_projektlardomar_456()'::regprocedure), ny, '9817acc3bc327ce9edb814354ac07434');
end $ater539$;

create or replace function public.zeus_bygg_lardomar(p_projekt uuid, p_antal integer default 3, p_utom uuid default null)
returns text language sql stable set search_path = public, pg_temp as $function$
  select string_agg('- ' || left(x.utfall, 300), E'\n')
  from (select o.utfall from public.zeus_byggorder o join public.zeus_byggplaner b on b.id = o.plan_id and b.project_id = o.project_id
         where o.status in ('underkand', 'stoppad') and o.utfall is not null
           and o.utfall not like 'Planen ersattes%' and o.utfall not like 'Ägaren avfärdade%'
           and o.id is distinct from p_utom
           and o.project_id = p_projekt
         order by o.uppdaterad_at desc, o.id desc limit least(5, greatest(p_antal, 0))) x
$function$;

do $efter539$
begin
  if md5(pg_get_functiondef('public.zeus_byggorder_mal(uuid)'::regprocedure)) <> 'b2187cfb891eac19f1b22c7a2506444a'
     or md5(pg_get_functiondef('public.zeus_bygg_lardomar(uuid,integer,uuid)'::regprocedure)) <> '9817acc3bc327ce9edb814354ac07434'
     or md5(pg_get_functiondef('public.zeus_selftest_projektlardomar_456()'::regprocedure)) <> '393104c07669895bd059842253188c5d' then
    raise exception 'zeus_spärr: 539: återställningen gav inte den ursprungliga källan; ingenting ändrat.';
  end if;
end $efter539$;

drop function public.zeus_selftest_projektminne_539();
drop function public.zeus_projektlardom_aterkalla_539(uuid, text);
drop function public.zeus_projektlardom_spara_539(uuid, text);
drop function public.zeus_byggarens_lardomar_539(uuid);
drop function public.zeus_filtraff_539(text[], text[], text);
drop function public.zeus_lardom_orsak_539(text);
drop table public.zeus_projektlardom;
