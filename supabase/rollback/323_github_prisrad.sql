-- Återställning av 323 (prisraden för GitHub Actions): tar bort just 323:s två prisrader (ubuntu-latest och
-- ubuntu-24.04, 6,6 öre per minut, 2026-11-16 till 2027-02-16, GitHubs officiella prislista) och 323:s självtest.
-- Andra prisrader och 315 rörs inte.
--
-- Bara före trafik: finns ett slutkvitto i zeus_github_kvitton_315 vars prisunderlag (priser) innehåller någon av
-- raderna vägrar återställningen med zeus_spärr, så att prisbeviset för en bokförd kostnad står kvar.
-- Ett okänt självtest (annan källtext än 323:s) stoppar också, innan något ändras.
-- En andra körning gör ingenting. Ingen EXECUTE.
-- Efter återställningen blir varje ny slutavräkning för ubuntu-latest pris_saknas igen (som före 323).

do $ater323$
declare
  v text;
begin
  select md5(prosrc) into v from pg_proc where oid = to_regprocedure('public.zeus_selftest_github_prisrad_323()');
  if to_regprocedure('public.zeus_selftest_github_prisrad_323()') is not null and v is distinct from '834603cad747982993305bb70e2bcada' then  -- egen323:sjalvtest
    raise exception 'zeus_spärr: återställning 323: zeus_selftest_github_prisrad_323() har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
  if to_regclass('public.zeus_github_priser_315') is null then
    return;  -- Ingen prisbevistabell: inga rader att ta bort.
  end if;
  lock table public.zeus_github_priser_315 in share row exclusive mode;
  -- Nästlad IF: frågan planeras bara när kvittotabellen finns.
  if to_regclass('public.zeus_github_kvitton_315') is not null then
    lock table public.zeus_github_kvitton_315 in share mode;
    if exists (select 1 from public.zeus_github_kvitton_315 k
                cross join lateral jsonb_array_elements(case when jsonb_typeof(k.priser) = 'array' then k.priser else '[]'::jsonb end) x
                where x->>'runner_label' in ('ubuntu-latest', 'ubuntu-24.04')
                  and (x->>'giltig_fran')::timestamptz = '2026-11-16 00:00:00+00'::timestamptz
                  and (x->>'giltig_till')::timestamptz = '2027-02-16 00:00:00+00'::timestamptz
                  and (x->>'ore_per_minut')::numeric = 6.6
                  and x->>'kalla' = 'https://docs.github.com/en/billing/reference/actions-runner-pricing') then
      raise exception 'zeus_spärr: återställning 323: slutkvitton bygger på 323:s prisrad; prisbeviset står kvar. Ingenting ändrat.';
    end if;
  end if;
  delete from public.zeus_github_priser_315 p
   where p.runner_label in ('ubuntu-latest', 'ubuntu-24.04')
     and p.giltig_fran = '2026-11-16 00:00:00+00'::timestamptz
     and p.giltig_till = '2027-02-16 00:00:00+00'::timestamptz
     and p.ore_per_minut = 6.6
     and p.verifierad_at = '2026-11-16 14:20:00+00'::timestamptz
     and p.kalla = 'https://docs.github.com/en/billing/reference/actions-runner-pricing';
end $ater323$;

drop function if exists public.zeus_selftest_github_prisrad_323();
