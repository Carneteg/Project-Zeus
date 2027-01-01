-- Körs endast i återställd provtransaktion. Startar inga scheman.
create function public.zeus_selftest_budgetvakt_522()
returns table(test text, ok boolean, detalj text)
language plpgsql security invoker set search_path = pg_catalog, pg_temp
as $prov$
declare f pg_proc%rowtype;
begin
  select * into strict f from pg_proc where oid='public.dispatch_due_schedules()'::regprocedure;
  return query select '522 schemaläggare och kampanjvillkor',
    md5(f.prosrc)='4767eda11969483bbd306ca3012f37d8'
    and strpos(f.prosrc,'zeus_utskick_har_arbete_526()')>0, md5(f.prosrc);
  return query select '522 schemaläggarens rättigheter',
    f.prosecdef and f.proconfig is not distinct from array['search_path=public']
    and has_function_privilege('service_role',f.oid,'execute')
    and not has_function_privilege('authenticated',f.oid,'execute')
    and not has_function_privilege('anon',f.oid,'execute'), 'Bevarad körväg';
  return query select '522 interna funktioner',
    count(*)=3 and bool_and(not p.prosecdef and md5(p.prosrc)=v.src
      and p.proconfig is not distinct from array[v.cfg]
      and not has_function_privilege('anon',p.oid,'execute')
      and not has_function_privilege('authenticated',p.oid,'execute')
      and not has_function_privilege('service_role',p.oid,'execute')),
    'Källa, sökväg och API-roller'
  from (values
    ('public.zeus_global_bevakning_522(public.agent_schedules)'::regprocedure,
     '93a00e2d285b1c407894082949c0ecab','search_path=pg_catalog, public, pg_temp'),
    ('public.zeus_budgetniva_522(numeric,numeric)'::regprocedure,
     '764b6a094055c95174714304664dec16','search_path=pg_catalog'),
    ('public.zeus_budgetvakt_522(integer,integer,uuid[])'::regprocedure,
     'b13eee323dfd21b67227e5ae6f36d03e','search_path=pg_catalog, public, pg_temp')
  ) v(fn,src,cfg) join pg_proc p on p.oid=v.fn;
  return query select '522 gränser och saknade värden',
    bool_and(public.zeus_budgetniva_522(v.total,v.tak) is not distinct from v.niva),
    'Under, på och över gränserna'
  from (values (74,100,0),(75,100,75),(89,100,75),(90,100,90),(99,100,90),
               (100,100,100),(101,100,100),(1,0,100),(null,100,100),(1,null,100)) v(total,tak,niva);
end
$prov$;
