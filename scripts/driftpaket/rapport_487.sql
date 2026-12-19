-- Endast rollbackbundet driftprov för 487 (skapar inget eget självtest). Ingen SQL härifrån ingår i apply:
-- zeus-drift-godkand skapar funktionen och kör den i en transaktion som rullas tillbaka, både i torrkörningen
-- (efter 487 i samma transaktion) och efter installationen. Läser bara katalogen; anropar inte rapporten.
create function public.zeus_selftest_rapport_487()
returns table(test text, ok boolean, detalj text) language plpgsql security invoker set search_path = public, pg_temp
as $prov487$
declare
  src text;
  cfg text[];
begin
  select prosrc, proconfig into src, cfg from pg_proc where oid = 'public.zeus_projektrapport_skriv(date)'::regprocedure;
  test := '1. rapporten har 487:s särredovisning';
  ok := src like '%Sidvisningar med leveranskvitto%' and src like '%Testköp exkluderade%'
    and src like '%Skickade mejl med leverantörs-id%';
  detalj := coalesce(md5(src), 'saknas');
  return next;
  test := '2. 145:s källa är ersatt';
  ok := md5(src) is distinct from '82b80fe282cc21d8da293a311560c3a6';
  detalj := coalesce(md5(src), 'saknas');
  return next;
  test := '3. låst sökväg med pg_temp sist';
  ok := cfg = array['search_path=public, pg_temp'];
  detalj := coalesce(cfg::text, 'saknas');
  return next;
  test := '4. ingen API-roll kör rapporten';
  ok := not has_function_privilege('anon', 'public.zeus_projektrapport_skriv(date)', 'execute')
    and not has_function_privilege('authenticated', 'public.zeus_projektrapport_skriv(date)', 'execute');
  detalj := 'anon och authenticated';
  return next;
end
$prov487$;
