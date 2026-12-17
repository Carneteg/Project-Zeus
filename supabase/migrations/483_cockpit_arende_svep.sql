-- 483: Cockpits PR-ärenden stängs när PR:en är klar (Tobias 2026-12-17 i projekttråden, kort "Ska jag städa bort de
-- inaktuella ärendena i Zeus?": "Ja, städa och rätta felet").
--
-- Felet: zeus_cockpit_rapportera_272 (395) lämnar ärendet (kalla cockpit_arbetslage) öppet för en PR som stängts
-- utan merge ("Zeus stämmer av avbrutet arbete") och för en mergad PR vars merge-CI aldrig verifieras ("Zeus
-- verifierar CI på den faktiska merge-commiten"). Ingen läser de raderna, och scripts/cockpit_atgarder.py läser om
-- varje öppet ärende vid varje synk (tracked_prs, tak 200 rader, över taket stoppar synken). 2026-12-17 var 182 av
-- 364 öppna ärenden sådana; 174 gällde PR:er som redan var stängda (118) eller mergade (56). De stängdes för hand
-- samma dag med zeus_arende_uppdatera (199 ärenden, utfall per rad).
--
-- 483 rör inte 272 (C-listad, Claudes grindar) och inte synken. Ett nytt svep stänger varje timme med
-- zeus_arende_uppdatera (status stangd, utfall med orsak, ingen radering):
--   a) ett öppet cockpit-ärende vars senaste lästa underlag (kallor_ok true) säger pr_lage stangd, och
--   b) ett öppet cockpit-ärende vars underlag säger pr_lage mergad med merge_identity.merged_at äldre än 3 dygn
--      (merge_vakt bevakar mergar utan kvitto separat; ett löst ärende med verifierad merge rörs aldrig).
-- Öppnas PR:en igen läser synken den som öppen PR och 272 öppnar ett nytt ärende som förut.
--
-- Kräver 253 (zeus_arende, zeus_arende_uppdatera). Inga rader raderas. Nytt: zeus_cockpit_arende_svep_483 och
-- zeus_selftest_cockpit_svep_483 (security definer, ingen API-roll) och cron-jobbet zeus-cockpit-svep-483 (minut 37).
-- Prov: zeus_selftest_cockpit_svep_483 (6 delar, rullas tillbaka). Återställning: supabase/rollback/483_cockpit_arende_svep.sql.

do $sparr483$
begin
  if to_regprocedure('public.zeus_arende_uppdatera(uuid,text,text,text,text)') is null
     or to_regprocedure('public.zeus_arende_oppna(jsonb)') is null
     or to_regclass('public.zeus_arende') is null then
    raise exception '483 kräver 253 (zeus_arende, zeus_arende_oppna och zeus_arende_uppdatera)';
  end if;
  if to_regprocedure('public.zeus_cockpit_arende_svep_483(timestamp with time zone)') is not null then
    raise exception '483 är redan installerad';
  end if;
end $sparr483$;

create function public.zeus_cockpit_arende_svep_483(p_nu timestamptz default now())
returns integer
language plpgsql security definer set search_path = public, pg_temp as $svep483$
declare
  r record;
  n integer := 0;
begin
  for r in
    select a.id, a.pr_nummer, a.underlag ->> 'pr_lage' as lage, a.underlag #>> '{merge_identity,merged_at}' as merged_at
      from zeus_arende a
     where a.kalla = 'cockpit_arbetslage' and a.status in ('oppen', 'pagar') and a.pr_nummer is not null
       and a.underlag ->> 'kallor_ok' = 'true'
       and (a.underlag ->> 'pr_lage' = 'stangd'
            or (a.underlag ->> 'pr_lage' = 'mergad'
                and coalesce(a.underlag #>> '{merge_identity,merged_at}', '')
                      ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$'))
     order by a.skapad_at
  loop
    -- Granskningen av #1642: en omöjlig tid (till exempel månad 13) hoppas över i stället för att stoppa svepet.
    if r.lage = 'mergad' then
      begin
        continue when r.merged_at::timestamptz >= p_nu - interval '3 days';
      exception when others then
        continue;
      end;
    end if;
    -- Granskningen av #1642: samma lås per PR som 272, så att svepet och synken aldrig skriver samma ärende samtidigt.
    perform pg_advisory_xact_lock(hashtextextended('cockpit272:pr:' || r.pr_nummer, 0));
    continue when not exists (select 1 from zeus_arende x where x.id = r.id and x.status in ('oppen', 'pagar')
                                and x.underlag ->> 'kallor_ok' = 'true'
                                and x.underlag ->> 'pr_lage' is not distinct from r.lage);
    perform zeus_arende_uppdatera(r.id, 'stangd',
      case when r.lage = 'stangd'
        then 'PR #' || r.pr_nummer || ' är stängd utan merge. Inget arbete återstår i ärendet (483).'
        else 'PR #' || r.pr_nummer || ' mergades för mer än 3 dygn sedan utan verifierat CI-kvitto på merge-commiten. '
             || 'merge_vakt bevakar mergar utan kvitto separat (483).' end,
      null, null);
    n := n + 1;
  end loop;
  return n;
end $svep483$;
revoke all on function public.zeus_cockpit_arende_svep_483(timestamptz) from public, anon, authenticated, service_role;

create function public.zeus_selftest_cockpit_svep_483()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $prov483$
declare
  nu constant timestamptz := now();
  gammal constant text := to_char((now() - interval '5 days') at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"');
  ny constant text := to_char((now() - interval '1 day') at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"');
  ids uuid[] := '{}';
  st text[];
  n integer;
begin
  begin
    -- 1 stängd, 2 mergad gammal, 3 mergad ny, 4 öppen PR, 5 stängd men oläst källa, 6 löst (rörs inte), 7 omöjlig tid.
    ids := array[
      zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'cockpit_arbetslage', 'signatur', 'pr:9483001',
        'rubrik', 'Merge #9483001: självtest 483', 'pr_nummer', 9483001,
        'underlag', jsonb_build_object('kallor_ok', true, 'pr_lage', 'stangd'))),
      zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'cockpit_arbetslage', 'signatur', 'pr:9483002',
        'rubrik', 'Merge #9483002: självtest 483', 'pr_nummer', 9483002,
        'underlag', jsonb_build_object('kallor_ok', true, 'pr_lage', 'mergad',
                                       'merge_identity', jsonb_build_object('merged_at', gammal)))),
      zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'cockpit_arbetslage', 'signatur', 'pr:9483003',
        'rubrik', 'Merge #9483003: självtest 483', 'pr_nummer', 9483003,
        'underlag', jsonb_build_object('kallor_ok', true, 'pr_lage', 'mergad',
                                       'merge_identity', jsonb_build_object('merged_at', ny)))),
      zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'cockpit_arbetslage', 'signatur', 'pr:9483004',
        'rubrik', 'Merge #9483004: självtest 483', 'pr_nummer', 9483004,
        'underlag', jsonb_build_object('kallor_ok', true, 'pr_lage', 'oppen'))),
      zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'cockpit_arbetslage', 'signatur', 'pr:9483005',
        'rubrik', 'Merge #9483005: självtest 483', 'pr_nummer', 9483005,
        'underlag', jsonb_build_object('kallor_ok', false, 'pr_lage', 'stangd'))),
      zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'cockpit_arbetslage', 'signatur', 'pr:9483006',
        'rubrik', 'Merge #9483006: självtest 483', 'pr_nummer', 9483006,
        'underlag', jsonb_build_object('kallor_ok', true, 'pr_lage', 'mergad',
                                       'merge_identity', jsonb_build_object('merged_at', gammal)))),
      zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'cockpit_arbetslage', 'signatur', 'pr:9483007',
        'rubrik', 'Merge #9483007: självtest 483', 'pr_nummer', 9483007,
        'underlag', jsonb_build_object('kallor_ok', true, 'pr_lage', 'mergad',
                                       'merge_identity', jsonb_build_object('merged_at', '2026-13-45T99:00:00Z'))))];
    perform zeus_arende_uppdatera(ids[6], 'lost', 'Merge verifierad (självtest 483).', null, null);
    n := zeus_cockpit_arende_svep_483(nu);
    select array_agg(a.status order by x.i) into st
      from unnest(ids) with ordinality x(id, i) join zeus_arende a on a.id = x.id;
    return query select '1. Stängd PR stängs', st[1] = 'stangd', st[1];
    return query select '2. Mergad PR äldre än 3 dygn stängs', st[2] = 'stangd', st[2];
    return query select '3. Mergad PR yngre än 3 dygn står kvar', st[3] = 'oppen', st[3];
    return query select '4. Öppen PR och oläst källa står kvar', st[4] = 'oppen' and st[5] = 'oppen', st[4] || '/' || st[5];
    return query select '5. Löst ärende rörs inte, utfall med orsak',
      st[6] = 'lost' and (select utfall like '%483%' from zeus_arende where id = ids[1]), st[6];
    return query select '6. Svepet räknar sina stängningar, och en omöjlig merge-tid hoppas över utan fel',
      n >= 2 and st[7] = 'oppen', n::text || '/' || st[7];
    raise sqlstate 'Z0483' using message = 'Återställ självtest 483';
  exception when sqlstate 'Z0483' then null;
  end;
end $prov483$;
revoke all on function public.zeus_selftest_cockpit_svep_483() from public, anon, authenticated, service_role;

do $cron483$
begin
  if to_regprocedure('cron.schedule(text,text,text)') is not null then
    perform cron.schedule('zeus-cockpit-svep-483', '37 * * * *', 'select public.zeus_cockpit_arende_svep_483()');
  end if;
end $cron483$;
