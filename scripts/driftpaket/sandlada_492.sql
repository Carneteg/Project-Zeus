-- Endast i driftflödets återställda provtransaktioner. Inget leveranssvep körs.
create function public.zeus_selftest_sandlada_492()
returns table(test text, ok boolean, detalj text)
language plpgsql security invoker set search_path = pg_catalog, pg_temp
as $prov492$
declare
  f pg_proc%rowtype;
begin
  select * into strict f from pg_proc where oid = 'public.zeus_leveranssvep_475(uuid)'::regprocedure;
  return query select '1. Exakt funktionskälla efter 492',
    md5(f.prosrc) = '0955ff19728edbbbdfa9e05a67b831f9', md5(f.prosrc);
  return query select '2. Sandlådan lämnar kortsteget före ägarbytet',
    strpos(f.prosrc, 'if a.project_id = public.zeus_rokprov_projekt() then' || chr(10) ||
          '        continue;') > 0
    and strpos(f.prosrc, 'continue;') < strpos(f.prosrc, 'update zeus_arende set ansvarig=''agaren'''),
    'Ordinarie kortsteg finns kvar';
  return query select '3. Oförändrad säkerhetskontext',
    f.prosecdef and coalesce(f.proconfig = array['search_path=public, pg_temp'], false),
    'Säkerhetsläge och sökväg enligt 475';
  return query select '4. Ingen direkt körbehörighet för API-roller',
    not has_function_privilege('anon', f.oid, 'EXECUTE')
    and not has_function_privilege('authenticated', f.oid, 'EXECUTE')
    and not has_function_privilege('service_role', f.oid, 'EXECUTE'),
    'Kontroll av effektiva rättigheter';
end
$prov492$;
