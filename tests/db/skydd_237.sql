-- 237: den gemensamma provtabellen för skyddade sökvägar (tests/fixtures/skyddade_sokvagar_237.json) mot
-- zeus_sokvag_skyddad. Samma tabell körs mot byggarens path_allowed i tests/test_skydd_237.py.
-- Körs av tests/db/selftest.sh med -v tabell=<filens innehåll>.
\set ON_ERROR_STOP 1
select set_config('zeus.provtabell_237', :'tabell', false);
do $$
declare
  f jsonb;
  fel text := '';
  n int := 0;
begin
  for f in select value from jsonb_array_elements((current_setting('zeus.provtabell_237'))::jsonb -> 'fall') loop
    n := n + 1;
    if zeus_sokvag_skyddad(f ->> 'order', f ->> 'skyddad') is distinct from (f ->> 'konflikt')::boolean then
      fel := fel || format(' %s mot %s (väntat %s);', f ->> 'order', f ->> 'skyddad', f ->> 'konflikt');
    end if;
  end loop;
  if n < 30 or fel <> '' then
    raise exception 'skyddade sökvägar 237: % fall, fel:%', n, fel;
  end if;
  raise notice 'skyddade sökvägar 237: %/% fall', n, n;
end $$;
