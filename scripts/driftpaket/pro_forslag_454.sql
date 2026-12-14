-- Endast rollbackbundet driftprov för 454 (engångsrättning utan eget självtest). Ingen SQL härifrån ingår i apply:
-- zeus-drift-godkand skapar funktionen och kör den i en transaktion som rullas tillbaka, både i torrkörningen (efter
-- 454 i samma transaktion) och efter installationen. Läser bara; ändrar inga rader.
create function public.zeus_selftest_pro_forslag_454()
returns table(test text, ok boolean, detalj text) language plpgsql security invoker set search_path = public, pg_temp
as $prov454$
declare
  f record;
  n int;
begin
  select status, agarens_svar, besvarad_at, agarens_kommentar_ok, project_id, version into f
  from (select p.*, (p.agarens_kommentar like 'Gör om förslaget till Elpriskollen Pro%') as agarens_kommentar_ok
        from public.zeus_produktforslag p where p.id = '735e4991-f757-47aa-abe0-252e93132aa4') x;
  test := '1. förslaget är Ändra (andring/andra)';
  ok := f.status = 'andring' and f.agarens_svar = 'andra';
  detalj := coalesce(f.status, 'saknas') || '/' || coalesce(f.agarens_svar, 'saknas');
  return next;
  test := '2. ägarens kommentar och svarstid står kvar';
  ok := coalesce(f.agarens_kommentar_ok, false) and f.besvarad_at = '2026-12-13 15:57:15.348493+00'::timestamptz;
  detalj := coalesce(f.besvarad_at::text, 'saknas');
  return next;
  select count(*) into n from public.agent_events
  where event_type = 'produktforslag_rattat_454' and data ->> 'forslag_id' = '735e4991-f757-47aa-abe0-252e93132aa4';
  test := '3. rättningen loggad exakt en gång';
  ok := n = 1;
  detalj := n::text || ' händelser';
  return next;
end
$prov454$;
