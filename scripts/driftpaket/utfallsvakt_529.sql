-- Endast i återställd provtransaktion. Kör inte den skrivande vakten.
create function public.zeus_selftest_utfallsvakt_529()
returns table(test text, ok boolean, detalj text)
language plpgsql security invoker set search_path = pg_catalog, pg_temp
as $prov$
begin
  return query select '529 funktioner och rättigheter',
    count(*)=2 and bool_and(not p.prosecdef and md5(p.prosrc)=v.src
      and p.proconfig is not distinct from array['search_path=pg_catalog, public, pg_temp']
      and not has_function_privilege('anon',p.oid,'execute')
      and not has_function_privilege('authenticated',p.oid,'execute')
      and not has_function_privilege('service_role',p.oid,'execute')),
    'Källa, sökväg och API-roller'
  from (values
    ('public.zeus_utfall_529(timestamptz)'::regprocedure,'b3ffe0a41781bb31f332d6d58aee87d5'),
    ('public.zeus_utfallsvakt_529()'::regprocedure,'5603afcd1e3547f5faf69246d223426e')
  ) v(fn,src) join pg_proc p on p.oid=v.fn;
  return query select '529 exakt ett aktivt jobb',
    count(*)=1 and count(*) filter (where j.active and j.database=current_database()
      and j.command='select public.zeus_utfallsvakt_529()' and j.schedule='8,23,38,53 * * * *'
      and public.zeus_halsa_cron_minuter(j.schedule)=15)=1,
    'Schema, databas, kommando och intervall'
  from cron.job j where j.jobname='zeus-utfall-529';
  return query select '529 inga ofullständiga fynd',
    not exists(select from public.zeus_utfall_529(now()) u
       where u.kedja is null or u.ref is null or u.lage is null or u.ansvar is null or u.nasta is null),
    'Läsprov av samtliga kedjor';
end
$prov$;
