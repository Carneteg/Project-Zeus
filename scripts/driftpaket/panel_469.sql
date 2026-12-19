-- Endast rollbackbundet driftprov för 469 (skapar inget eget självtest; 470:s självtest kräver 470). Ingen SQL
-- härifrån ingår i apply: zeus-drift-godkand skapar funktionen och kör den i en transaktion som rullas tillbaka, både i
-- torrkörningen (efter 469 i samma transaktion) och efter installationen. Läser bara; ändrar inga rader.
create function public.zeus_selftest_panel_469()
returns table(test text, ok boolean, detalj text) language plpgsql security invoker set search_path = public, pg_temp
as $prov469$
declare
  n int;
  f jsonb := '[{"roll":"qa","kategori":"kvalitet","objekt":"mall","allvar":"stoppar","påstående":"Ofullständig vy","belägg":"vy.html:4","beläggtyp":"fil_rad","verifieringsgrad":"verifierat","åtgärd":"Rätta vyn","prov":"Läs vyn"}]';
begin
  select count(*) into n from public.zeus_rad_skills
  where panel_version_469 = 1 and roll = 'expert' and aktiv is false
    and id in ('jurist','sakerhet','design','kundpanel','qa','seo','support','ekonomi')
    and sha = encode(sha256(convert_to(text, 'UTF8')), 'hex');
  test := '1. åtta versionsbundna experter, alla avstängda';
  ok := n = 8;
  detalj := n::text || ' av 8';
  return next;
  test := '2. ett styrkt stopp ger ÄNDRA';
  ok := public.zeus_panel_bedom_469(f) ->> 'utfall' = 'ÄNDRA';
  detalj := coalesce(public.zeus_panel_bedom_469(f) ->> 'utfall', 'saknas');
  return next;
  test := '3. inga fynd ger KÖR';
  ok := public.zeus_panel_bedom_469('[]') ->> 'utfall' = 'KÖR';
  detalj := coalesce(public.zeus_panel_bedom_469('[]') ->> 'utfall', 'saknas');
  return next;
  test := '4. ingen API-roll kör panelfunktionerna';
  ok := not has_function_privilege('anon', 'public.zeus_panel_bedom_469(jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'public.zeus_panel_bedom_469(jsonb)', 'execute')
    and not has_function_privilege('anon', 'public.zeus_panel_objekt_469()', 'execute')
    and not has_function_privilege('authenticated', 'public.zeus_panel_objekt_469()', 'execute');
  detalj := 'anon och authenticated';
  return next;
end
$prov469$;
