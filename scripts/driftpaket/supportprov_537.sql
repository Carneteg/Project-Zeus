-- Endast i driftflödets återställda provtransaktioner. 537 skapar inget eget självtest; SQL-filen och drift-jaet är oförändrade.
create function public.zeus_selftest_supportprov_svarstext_537()
returns table(test text, ok boolean, detalj text)
language plpgsql security invoker set search_path = pg_catalog, pg_temp
as $prov537$
declare
  f pg_proc%rowtype;
begin
  select * into strict f from pg_proc where oid = 'public.zeus_support_prov_regel_531(uuid,text,jsonb)'::regprocedure;
  return query select '1. Exakta funktioner efter 537',
    md5(pg_get_functiondef(f.oid)) = '75195fb7974829ae71f8f27580ae000d'
    and md5(pg_get_functiondef('public.zeus_support_prov_svar_531(uuid,text,uuid)'::regprocedure)) = 'd151448eff3dbdafd6b07024fae38621',
    md5(pg_get_functiondef(f.oid)) || ' ' || md5(pg_get_functiondef('public.zeus_support_prov_svar_531(uuid,text,uuid)'::regprocedure));
  return query select '2. Utan ett giltigt provärende finns ingen provtext',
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
$prov537$;
