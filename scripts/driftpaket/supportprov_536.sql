-- Endast i driftflödets återställda provtransaktioner. 536 skapar inget eget självtest; SQL-filen och drift-jaet är oförändrade.
create function public.zeus_selftest_supportprov_godkannande_536()
returns table(test text, ok boolean, detalj text)
language plpgsql security invoker set search_path = pg_catalog, pg_temp
as $prov536$
declare
  f pg_proc%rowtype;
begin
  select * into strict f from pg_proc where oid = 'public.zeus_support_prov_regel_531(uuid,text,jsonb)'::regprocedure;
  return query select '1. Exakt funktion efter 536',
    md5(pg_get_functiondef(f.oid)) = '5c0659403d94bf99a990f4d552d6aea9', md5(pg_get_functiondef(f.oid));
  return query select '2. Utan ett giltigt provärende finns ingen text om godkännande',
    coalesce(public.zeus_support_prov_regel_531(gen_random_uuid(), 'supportchef',
      jsonb_build_object('support_id', gen_random_uuid())) = '', false), 'Tom text för ett okänt ärende';
  return query select '3. Ingen direkt körbehörighet för API-roller',
    not has_function_privilege('anon', f.oid, 'EXECUTE')
    and not has_function_privilege('authenticated', f.oid, 'EXECUTE')
    and not has_function_privilege('service_role', f.oid, 'EXECUTE'), 'Kontroll av effektiva rättigheter';
  -- 531:s självtest går hela vägen från rapport till hämtad och återställer själv sina rader.
  return query select '4. 531:s självtest 3/3 med den nya texten',
    count(*) = 3 and bool_and(coalesce(s.ok, false)), count(*) filter (where s.ok) || ' av ' || count(*)
    from public.zeus_selftest_support_privat_prov_531() s;
end
$prov536$;
