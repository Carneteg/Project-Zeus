-- 329: GitHub-avräkningen över en prisgräns och 323:s dubbelkontroll (Qodo på #860). [C-listad: kostnad/prisbevis för molnet.]
--
-- Underlag: scratchpad-utredningen UTREDNING-323-QODO (bara SELECT i drift 2026-11-17) och
-- docs/reviews/GRANSKNING-323-2026-11-16.md (delta 938fa02a: Qodo 1 är M, uppföljning före 2027-02-01; Qodo 2 är L;
-- D-L2 ingår i samma prov). Beslut: Tobias 2026-11-17 "kör enligt ditt förslag" och "bra, fortsätt", mandatet
-- 2026-11-16 (pengafynd rättas alltid) och "det ingår i ditt mandat" (323).
--
-- Fynd 1 (Qodo High): zeus_github_slutavrakna_315 kräver att en enda prisrad täcker hela jobbet. När en efterträdare
-- börjar där en rad slutar (323:s rad slutar 2027-02-16 00:00) täcker ingen rad ett jobb som pågår över gränsen:
-- hela körningen blir pris_saknas för alltid, reservationen (2,40 kr per molnkörning) släpps aldrig och inget kvitto
-- skrivs. Ett jobb på 0 sekunder exakt på gränsen täcks av båda raderna och blir också pris_saknas (D-L2).
-- Rättning: prisuppslaget flyttas till zeus_github_jobbpris_329. Först 315:s uppslag oförändrat (exakt en verifierad
-- rad täcker jobbet: samma pris och samma prisunderlag som förut). Annars godtas en obruten kedja av verifierade rader
-- utan inbördes överlapp (halvöppna fönster). Hela jobbet prissätts då med kedjans högsta pris (aldrig
-- underskattning) och alla kedjans rader sparas som prisunderlag i kvittot (så att 323:s återställningsspärr ser dem).
-- Lucka och overifierad rad ger pris_saknas som förut. Två verifierade rader som överlappar varandra inom jobbet ger
-- pris_saknas, också när en av dem ensam täcker jobbet (granskningen L1: annars kunde en dyrare överlappande rad
-- förbises; med korrekta prisdata överlappar inga rader och kvittot är byte-identiskt med 315:s). I avräkningen byts bara uppslaget; kontrollerna,
-- låsen, kostnadsformeln ceil(sekunder/60) × pris / 100 och bokningen är oförändrade.
-- Fynd 2 (Qodo Medium): v_dubbel i zeus_selftest_github_prisrad_323 (del 5) räknade också rader vars verifierad_at
-- ligger i framtiden och gav falskt rött. Rättning: verifierad_at <= now() på båda sidor (som täckningen och
-- avräkningen). Inga kronor påverkas; avräkningen filtrerade redan.
--
-- Historiska kvitton och körningar rörs inte (ingen ombokföring). Inga nya rättigheter: create or replace behåller
-- avräkningens ägare och ACL (postgres och service_role); prisuppslaget och 329:s självtest får inga rättigheter för
-- PUBLIC eller API-rollerna. Ingen ny tabell.
--
-- Ordning:
--   1. Källkontroll före allt: 315:s tabeller och avräkning, 323:s självtest; avräkningen är exakt 315:s
--      (md5 e36f7bf382c543b82a45ddc69af39093) eller redan 329:s, med 315:s ägare, security definer, search_path och ACL; 323:s självtest är
--      exakt 323:s (md5 834603cad747982993305bb70e2bcada) eller redan 329:s; prisuppslaget och 329:s självtest saknas eller är 329:s.
--   2. zeus_github_jobbpris_329 (stable, invoker, bara läsning).
--   3. zeus_github_slutavrakna_315 med det nya uppslaget.
--   4. zeus_selftest_github_prisrad_323 med verifierad_at i v_dubbel (bara den ändringen).
--   5. Självtest zeus_selftest_github_avrakning_329 (3 delar; del 2 och 3 lägger in prisrader och rullar tillbaka dem).
--   6. Efterkontroll: källor, rättigheter och 329:s självtest 3/3.
-- Driftordning: kräver 315 och 323 i drift. Efter 329 går 323 inte att köra om (323:s källkontroll kräver 315:s
-- avräkning). 315:s och 323:s återställningar stoppar efter 329 med "okänd källa" för zeus_github_slutavrakna_315
-- respektive zeus_selftest_github_prisrad_323: återställ 329 först (supabase/rollback/329_github_avrakning_grans.sql).
-- Prov: tests/db/github_avrakning_grans_329.sh (i tests/db/selftest.sh) och tests/test_migration_329.py.
-- Återställning: supabase/rollback/329_github_avrakning_grans.sql (315:s avräkning och 323:s självtest ordagrant).
-- Kör: select * from zeus_selftest_github_avrakning_329(); select * from zeus_selftest_github_prisrad_323();

-- ================================================================ 1. källkontroll
do $kalla329$
declare
  v text;
begin
  if to_regclass('public.zeus_github_priser_315') is null
     or to_regclass('public.zeus_github_kvitton_315') is null
     or to_regprocedure('public.zeus_github_slutavrakna_315(jsonb)') is null
     or to_regprocedure('public.zeus_selftest_github_prisrad_323()') is null then
    raise exception 'zeus_spärr: 329 kräver 315 och 323 i drift (prisbevis, kvitton, slutavräkning och 323:s självtest). Ingenting ändrat.';
  end if;
  select md5(prosrc) into v from pg_proc where oid = to_regprocedure('public.zeus_github_slutavrakna_315(jsonb)');
  if v not in ('e36f7bf382c543b82a45ddc69af39093', '6194334bbc46c2778da633ca5c3623cc') then
    raise exception 'zeus_spärr: 329: zeus_github_slutavrakna_315 har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
  if not exists (select 1 from pg_proc f where f.oid = to_regprocedure('public.zeus_github_slutavrakna_315(jsonb)')
                   and f.prosecdef and pg_get_userbyid(f.proowner) = 'postgres'
                   and f.proacl::text = '{postgres=X/postgres,service_role=X/postgres}'
                   and f.proconfig = array['search_path=public, pg_temp']) then
    raise exception 'zeus_spärr: 329: zeus_github_slutavrakna_315 har fel ägare, security, search_path eller ACL. Ingenting ändrat.';
  end if;
  select md5(prosrc) into v from pg_proc where oid = to_regprocedure('public.zeus_selftest_github_prisrad_323()');
  if v not in ('834603cad747982993305bb70e2bcada', '5914609b6d653c91401f4080eaffa46f') then
    raise exception 'zeus_spärr: 329: zeus_selftest_github_prisrad_323() har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
  select md5(prosrc) into v from pg_proc where oid = to_regprocedure('public.zeus_github_jobbpris_329(text,timestamptz,timestamptz)');
  if v is distinct from '75cea17465645ce34acdb1a4f49ed5c4' and to_regprocedure('public.zeus_github_jobbpris_329(text,timestamptz,timestamptz)') is not null then
    raise exception 'zeus_spärr: 329: zeus_github_jobbpris_329 har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
  select md5(prosrc) into v from pg_proc where oid = to_regprocedure('public.zeus_selftest_github_avrakning_329()');
  if v is distinct from '6864512d3c3d8b0c19f6f6a708bdf634' and to_regprocedure('public.zeus_selftest_github_avrakning_329()') is not null then
    raise exception 'zeus_spärr: 329: zeus_selftest_github_avrakning_329() har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
end $kalla329$;

-- ================================================================ 2. prisuppslaget (bara läsning, inga rättigheter)
create or replace function public.zeus_github_jobbpris_329(p_etikett text, p_start timestamptz, p_slut timestamptz)
returns jsonb language plpgsql stable set search_path=public, pg_temp as $$
declare
  rad public.zeus_github_priser_315;
  n int;
  jobb tstzrange;
  ore numeric;
  kedja jsonb;
  tackt boolean;
begin
  -- Ordningen först: utan start och slut, eller med slut före start, finns inget pris.
  if p_start is null or p_slut is null or p_slut < p_start then
    return null;
  end if;
  -- Fönstren är halvöppna, [giltig_fran, giltig_till); jobbet är [start, slut), och ett jobb på 0 sekunder är punkten
  -- [start, start] (på en gräns gäller raden som börjar där).
  jobb := case when p_slut > p_start then tstzrange(p_start, p_slut, '[)') else tstzrange(p_start, p_start, '[]') end;
  -- Två verifierade rader för etiketten som överlappar varandra och jobbet gör priset tvetydigt: pris_saknas, också
  -- när en av dem ensam täcker hela jobbet (annars kunde en dyrare överlappande rad förbises).
  if exists (
       select 1 from public.zeus_github_priser_315 a
         join public.zeus_github_priser_315 b on b.runner_label = a.runner_label and b.id <> a.id
          and tstzrange(a.giltig_fran, a.giltig_till, '[)') && tstzrange(b.giltig_fran, b.giltig_till, '[)')
        where a.runner_label = p_etikett and a.verifierad_at <= now() and b.verifierad_at <= now()
          and tstzrange(a.giltig_fran, a.giltig_till, '[)') && jobb
          and tstzrange(b.giltig_fran, b.giltig_till, '[)') && jobb) then
    return null;
  end if;
  -- 315:s uppslag, oförändrat: exakt en verifierad rad vars slutna fönster [giltig_fran, giltig_till] täcker hela
  -- jobbet. Då samma pris och samma prisunderlag (en rad) som före 329.
  select count(*) into n from public.zeus_github_priser_315
   where runner_label = p_etikett and giltig_fran <= p_start and giltig_till >= p_slut and verifierad_at <= now();
  if n = 1 then
    select * into rad from public.zeus_github_priser_315
     where runner_label = p_etikett and giltig_fran <= p_start and giltig_till >= p_slut and verifierad_at <= now();
    return jsonb_build_object('ore_per_minut', rad.ore_per_minut, 'priser', jsonb_build_array(to_jsonb(rad)));
  end if;
  -- 329: annars en obruten kedja över en prisgräns: verifierade rader (utan inbördes överlapp, se ovan) som
  -- tillsammans täcker hela jobbet. Hela jobbet prissätts med kedjans högsta pris (aldrig underskattning), och alla
  -- kedjans rader blir prisunderlag.
  select count(*), max(p.ore_per_minut), coalesce(jsonb_agg(to_jsonb(p) order by p.giltig_fran), '[]'::jsonb),
         coalesce(range_agg(tstzrange(p.giltig_fran, p.giltig_till, '[)')) @> jobb, false)
    into n, ore, kedja, tackt
    from public.zeus_github_priser_315 p
   where p.runner_label = p_etikett and p.verifierad_at <= now()
     and tstzrange(p.giltig_fran, p.giltig_till, '[)') && jobb;
  if n = 0 or not tackt then
    return null;  -- lucka eller overifierad rad: pris_saknas som före 329
  end if;
  return jsonb_build_object('ore_per_minut', ore, 'priser', kedja);
end $$;

revoke all on function public.zeus_github_jobbpris_329(text, timestamptz, timestamptz) from public, anon, authenticated, service_role;

-- ================================================================ 3. avräkningen (bara uppslaget byts; ägare och ACL står kvar)
create or replace function public.zeus_github_slutavrakna_315(p_receipt jsonb)
returns jsonb language plpgsql security definer set search_path=public,pg_temp as $$
declare k zeus_moln_korningar; j jsonb; pris jsonb;
  started timestamptz; ended timestamptz; total numeric:=0; seconds_total integer:=0;
  snapshots jsonb:='[]'; latest_end timestamptz; runid bigint; old zeus_github_kvitton_315;
begin
  if public.zeus_request_role()<>'service_role' then raise exception 'zeus_spärr: bara servern slutavräknar'; end if;
  if (p_receipt->>'repository'<>'Carneteg/Project-Zeus' or p_receipt->>'status'<>'completed'
    or p_receipt->>'event'<>'workflow_dispatch' or p_receipt->>'branch'<>'main'
    or (p_receipt->>'attempt')::int<>1 or p_receipt->>'conclusion' not in ('success','failure','cancelled','timed_out','neutral','skipped','startup_failure','action_required','stale')
    or p_receipt->>'sha' !~ '^[0-9a-f]{40}$'
    or p_receipt->>'workflow' not in ('.github/workflows/zeus-cloud-run.yml','.github/workflows/zeus-project-build.yml')
    or jsonb_typeof(p_receipt->'jobs')<>'array' or jsonb_array_length(p_receipt->'jobs')<1
    or jsonb_array_length(p_receipt->'jobs')<> (p_receipt->>'total_count')::int) is not false then
    raise exception 'zeus_spärr: ofullständigt GitHub-avslut'; end if;
  if (p_receipt->>'created_at')::timestamptz is null or (p_receipt->>'updated_at')::timestamptz is null
    or (p_receipt->>'updated_at')::timestamptz>now()+interval '5 minutes' then
    raise exception 'zeus_spärr: ogiltig körningstid'; end if;
  runid:=(p_receipt->>'run_id')::bigint;
  perform public.zeus_budget_globalt_lasa();
  lock table public.zeus_github_priser_315 in share mode; -- One stable price set for the entire receipt.
  select * into k from public.zeus_moln_korningar where github_run_id=runid and avrakning_kravs_315 for update;
  if not found then return jsonb_build_object('status','okopplad'); end if;
  if (k.byggorder_id is not null)<>(p_receipt->>'workflow'='.github/workflows/zeus-project-build.yml') then
    raise exception 'zeus_spärr: fel arbetsflöde'; end if;
  select * into old from public.zeus_github_kvitton_315 where korning_id=k.id;
  if found then
    if old.receipt<>p_receipt then raise exception 'zeus_spärr: annat slutkvitto'; end if;
    return jsonb_build_object('status','bokford','kostnad_sek',old.kostnad_sek,'duplicate',true);
  end if;
  if (select count(distinct x->>'id') from jsonb_array_elements(p_receipt->'jobs') x)
     <>jsonb_array_length(p_receipt->'jobs') then raise exception 'zeus_spärr: dubbla jobb'; end if;
  for j in select value from jsonb_array_elements(p_receipt->'jobs') loop
    if (j->>'status'<>'completed' or (j->>'run_id')::bigint<>runid or (j->>'attempt')::int<>1
      or (j->>'id')::bigint<=0 or j->>'conclusion' not in
      ('success','failure','cancelled','timed_out','neutral','skipped','startup_failure','action_required','stale')) is not false then raise exception 'zeus_spärr: jobbet är inte avslutat'; end if;
    -- Skipped jobs never acquired a runner; every other result, including cancellation, is chargeable.
    if j->>'conclusion'='skipped' and coalesce((j->>'runner_id')::bigint,0)=0 then continue; end if;
    started:=(j->>'started_at')::timestamptz; ended:=(j->>'completed_at')::timestamptz;
    if coalesce((j->>'runner_id')::bigint,0)<=0 or (j->>'runner_group_id')::integer is distinct from 0
       or j->>'runner_group_name' is distinct from 'GitHub Actions' or started is null or ended is null or ended<started or ended>now()+interval '5 minutes'
       or started<(p_receipt->>'created_at')::timestamptz or ended>(p_receipt->>'updated_at')::timestamptz
       or ended-started>interval '24 hours' then raise exception 'zeus_spärr: ogiltiga jobbtider'; end if;
    -- 329: one covering verified row as before, else an unbroken chain across a price boundary (highest price).
    pris:=public.zeus_github_jobbpris_329(j->>'runner_label',started,ended);
    if pris is null then return jsonb_build_object('status','pris_saknas'); end if;
    latest_end:=greatest(latest_end,ended);
    total:=total+ceil(extract(epoch from ended-started)/60)*(pris->>'ore_per_minut')::numeric/100;
    seconds_total:=seconds_total+ceil(extract(epoch from ended-started))::integer;
    snapshots:=snapshots||(pris->'priser');
  end loop;
  if seconds_total>86400 then raise exception 'zeus_spärr: för stor jobbtid'; end if;
  total:=round(total,2); -- Match the stored SEK amount, including fractional-öre prices.
  insert into public.zeus_github_kvitton_315(korning_id,github_run_id,receipt,priser,kostnad_sek,skapad_at)
    values(k.id,runid,p_receipt,snapshots,total,now());
  perform set_config('zeus.moln_korning_fn','1',true);
  perform set_config('zeus.github_avrakning_315','1',true);
  update public.zeus_moln_korningar set kostnad_sek=total,sekunder=seconds_total,ore_per_minut=null,
    slutavraknad_at_315=now(),github_klar_at_315=coalesce(latest_end,(p_receipt->>'updated_at')::timestamptz) where id=k.id;
  perform set_config('zeus.github_avrakning_315','',true);
  perform set_config('zeus.moln_korning_fn','',true);
  return jsonb_build_object('status','bokford','kostnad_sek',total,'duplicate',false);
end $$;

-- ================================================================ 4. 323:s självtest (bara v_dubbel)
create or replace function public.zeus_selftest_github_prisrad_323()
returns table(test text, ok boolean, detalj text) language plpgsql stable security definer set search_path=public,pg_temp as $$
declare
  v_fran constant timestamptz := '2026-11-16 00:00:00+00';
  v_till constant timestamptz := '2027-02-16 00:00:00+00';
  v_kalla constant text := 'https://docs.github.com/en/billing/reference/actions-runner-pricing';
  v_nu timestamptz := now();
  v_krav timestamptz;
  v_tackt timestamptz;
  v_dubbel text;
  n_tack int; n_over int; n_pris int; n_kalla int;
begin
  -- Fönstren är halvöppna, [giltig_fran, giltig_till): en efterföljande rad som börjar exakt när en rad slutar
  -- överlappar inte.
  -- 1: exakt en rad per etikett täcker 323:s fönster och är verifierad, och ingen annan rad överlappar det
  --    (två täckande rader ger pris_saknas i zeus_github_slutavrakna_315).
  select count(*) filter (where p.giltig_fran <= v_fran and p.giltig_till >= v_till and p.verifierad_at <= now()),
         count(*)
    into n_tack, n_over
    from public.zeus_github_priser_315 p
   where p.runner_label in ('ubuntu-latest', 'ubuntu-24.04') and p.giltig_fran < v_till and p.giltig_till > v_fran;
  test := '323 1. exakt en täckande, verifierad prisrad per etikett (ubuntu-latest, ubuntu-24.04)';
  ok := n_tack = 2 and n_over = 2
    and (select count(distinct p.runner_label) = 2 from public.zeus_github_priser_315 p
          where p.runner_label in ('ubuntu-latest', 'ubuntu-24.04') and p.giltig_fran <= v_fran and p.giltig_till >= v_till);
  detalj := 'täckande ' || n_tack || ', överlappande ' || n_over;
  return next;
  -- 2: priset är 6,6 öre per minut (0,006 USD × 11 kr/USD × 100).
  select count(*) into n_pris from public.zeus_github_priser_315 p
   where p.runner_label in ('ubuntu-latest', 'ubuntu-24.04') and p.giltig_fran = v_fran and p.giltig_till = v_till
     and p.ore_per_minut = 6.6 and p.verifierad_at = '2026-11-16 14:20:00+00'::timestamptz;
  test := '323 2. priset är 6,6 öre per minut på båda raderna';
  ok := n_pris = 2; detalj := n_pris || ' av 2'; return next;
  -- 3: källan är GitHubs officiella prislista över https.
  select count(*) into n_kalla from public.zeus_github_priser_315 p
   where p.runner_label in ('ubuntu-latest', 'ubuntu-24.04') and p.giltig_fran = v_fran and p.giltig_till = v_till
     and p.kalla = v_kalla and p.kalla like 'https://docs.github.com/%';
  test := '323 3. källan är https://docs.github.com (GitHubs officiella prislista)';
  ok := n_kalla = 2; detalj := n_kalla || ' av 2'; return next;
  -- 4: inga API-rättigheter på prisbevisen, varken på tabellen eller på någon kolumn (315:s självtest prövar RLS).
  --    Tabellen prövas för varje rättighet som ägaren har som standard (acldefault: alla sju i PG16, också MAINTAIN
  --    i PG17), kolumnerna med has_any_column_privilege; båda ser också rättigheter via rollmedlemskap och PUBLIC.
  test := '323 4. anon, authenticated och service_role saknar rättighet till zeus_github_priser_315 (tabell och kolumner)';
  ok := not exists (select 1 from pg_class c cross join aclexplode(c.relacl) a
                     where c.oid = 'public.zeus_github_priser_315'::regclass
                       and a.grantee in (0::oid, 'anon'::regrole::oid, 'authenticated'::regrole::oid, 'service_role'::regrole::oid))
    and not exists (select 1 from pg_attribute t cross join aclexplode(t.attacl) a
                     where t.attrelid = 'public.zeus_github_priser_315'::regclass and t.attnum > 0
                       and a.grantee in (0::oid, 'anon'::regrole::oid, 'authenticated'::regrole::oid, 'service_role'::regrole::oid))
    and not exists (select 1 from unnest(array['anon', 'authenticated', 'service_role']) r(roll)
                     where has_table_privilege(r.roll, 'public.zeus_github_priser_315', 'SELECT,INSERT,UPDATE,REFERENCES,TRIGGER')
                        or has_any_column_privilege(r.roll, 'public.zeus_github_priser_315', 'SELECT,INSERT,UPDATE,REFERENCES')
                        or exists (select 1 from pg_class c cross join aclexplode(acldefault('r', c.relowner)) d
                                    where c.oid = 'public.zeus_github_priser_315'::regclass
                                      and has_table_privilege(r.roll, c.oid, d.privilege_type)));
  detalj := null; return next;
  -- 5: utgångsvarning. Verifierade prisrader per etikett täcker [now(), now() + 14 dagar) utan lucka och utan
  --    överlapp, med 323:s rad eller en efterföljande rad. Mindre än 14 dagar kvar utan efterträdare ger rött, så
  --    att nattpasset larmar före utgången. Ett prov kan simulera en senare tid med zeus.prov_nu_323; tiden kan
  --    bara flyttas framåt (greatest med now()), och täckningen krävs ändå från now(), så inställningen kan bara
  --    skärpa kontrollen.
  if coalesce(current_setting('zeus.prov_nu_323', true), '') <> '' then
    v_nu := greatest(now(), current_setting('zeus.prov_nu_323', true)::timestamptz);
  end if;
  v_krav := v_nu + interval '14 days';
  select min(coalesce((select upper(r)
                         from unnest((select range_agg(tstzrange(p.giltig_fran, p.giltig_till, '[)'))
                                        from public.zeus_github_priser_315 p
                                       where p.runner_label = e.etikett and p.verifierad_at <= now())) r
                        where r @> now()), now()))
    into v_tackt
    from (values ('ubuntu-latest'), ('ubuntu-24.04')) e(etikett);
  -- 329 (Qodo på #860): bara verifierade rader räknas som dubbla, som i täckningen ovan och i avräkningen.
  select string_agg(distinct a.runner_label, ', ') into v_dubbel
    from public.zeus_github_priser_315 a
    join public.zeus_github_priser_315 b on b.runner_label = a.runner_label and b.id <> a.id
     and tstzrange(a.giltig_fran, a.giltig_till, '[)') && tstzrange(b.giltig_fran, b.giltig_till, '[)')
   where a.runner_label in ('ubuntu-latest', 'ubuntu-24.04')
     and tstzrange(a.giltig_fran, a.giltig_till, '[)') && tstzrange(now(), v_krav, '[)')
     and tstzrange(b.giltig_fran, b.giltig_till, '[)') && tstzrange(now(), v_krav, '[)')
     and a.verifierad_at <= now() and b.verifierad_at <= now();
  test := '323 5. en verifierad prisrad per etikett täcker nu och minst 14 dagar framåt (323:s rad eller en efterföljande)';
  ok := v_tackt >= v_krav and v_dubbel is null;
  detalj := case
    when v_dubbel is not null then 'överlappande prisrader för ' || v_dubbel || ' före '
         || to_char(v_krav at time zone 'UTC', 'YYYY-MM-DD HH24:MI') || ' UTC (ger pris_saknas)'
    when v_tackt < v_krav then 'GitHub-priset går ut: verifierad prisrad täcker bara till '
         || to_char(v_tackt at time zone 'UTC', 'YYYY-MM-DD HH24:MI') || ' UTC, mindre än 14 dagar efter '
         || to_char(v_nu at time zone 'UTC', 'YYYY-MM-DD HH24:MI')
         || ' UTC. Läs av GitHubs prislista och lägg in nästa prisrad i en ny migration före utgången.'
    else 'täckt till ' || to_char(v_tackt at time zone 'UTC', 'YYYY-MM-DD HH24:MI') || ' UTC, minst 14 dagar efter '
         || to_char(v_nu at time zone 'UTC', 'YYYY-MM-DD HH24:MI') || ' UTC' end;
  return next;
end $$;
revoke all on function public.zeus_selftest_github_prisrad_323() from public, anon, authenticated, service_role;

-- ================================================================ 5. självtest
create or replace function public.zeus_selftest_github_avrakning_329()
returns table(test text, ok boolean, detalj text) language plpgsql set search_path=public, pg_temp as $$
declare
  msg text;
  p jsonb;
  d5 text;
  kontroll boolean := false;
  k constant text := 'https://docs.github.com/329-sjalvtest';
begin
  -- 1. Källorna och rättigheterna: avräkningen, prisuppslaget och 323:s självtest är 329:s; avräkningen har kvar 315:s
  --    ägare, security definer, search_path och ACL (bara service_role); prisuppslaget och självtesterna har ingen
  --    rättighet för PUBLIC eller API-rollerna.
  test := '329 1. avräkningen, prisuppslaget och 323:s självtest är 329:s, med oförändrade rättigheter';
  ok := exists (select 1 from pg_proc f where f.oid = to_regprocedure('public.zeus_github_slutavrakna_315(jsonb)')
                  and md5(f.prosrc) = '6194334bbc46c2778da633ca5c3623cc' and f.prosecdef and pg_get_userbyid(f.proowner) = 'postgres'
                  and f.proacl::text = '{postgres=X/postgres,service_role=X/postgres}'
                  and f.proconfig = array['search_path=public, pg_temp'])
    and exists (select 1 from pg_proc f where f.oid = to_regprocedure('public.zeus_github_jobbpris_329(text,timestamptz,timestamptz)')
                  and md5(f.prosrc) = '75cea17465645ce34acdb1a4f49ed5c4' and not f.prosecdef and f.provolatile = 's'
                  and pg_get_userbyid(f.proowner) = 'postgres' and f.proacl::text = '{postgres=X/postgres}'
                  and f.proconfig = array['search_path=public, pg_temp'])
    and exists (select 1 from pg_proc f where f.oid = to_regprocedure('public.zeus_selftest_github_prisrad_323()')
                  and md5(f.prosrc) = '5914609b6d653c91401f4080eaffa46f' and f.prosecdef and f.provolatile = 's'
                  and pg_get_userbyid(f.proowner) = 'postgres' and f.proacl::text = '{postgres=X/postgres}')
    and exists (select 1 from pg_proc f where f.oid = to_regprocedure('public.zeus_selftest_github_avrakning_329()')
                  and not f.prosecdef and pg_get_userbyid(f.proowner) = 'postgres' and f.proacl::text = '{postgres=X/postgres}');
  detalj := case when ok then 'ok' else 'en källa, en ägare eller en rättighet avviker' end; return next;

  -- 2. Jobb över en prisgräns (Qodo High på #860). Prisrader för ubuntu-22.04 år 2099 läggs in och allt rullas tillbaka.
  msg := null;
  begin
    insert into public.zeus_github_priser_315 (runner_label, giltig_fran, giltig_till, ore_per_minut, verifierad_at, kalla) values
      ('ubuntu-22.04', '2099-01-01 00:00:00+00', '2099-02-01 00:00:00+00', 6.6, '2026-11-16 14:20:00+00', k),
      ('ubuntu-22.04', '2099-02-01 00:00:00+00', '2099-03-01 00:00:00+00', 7.7, '2026-11-16 14:20:00+00', k),
      ('ubuntu-22.04', '2099-04-01 00:00:00+00', '2099-05-01 00:00:00+00', 6.6, '2026-11-16 14:20:00+00', k),
      ('ubuntu-22.04', '2099-05-02 00:00:00+00', '2099-06-01 00:00:00+00', 6.6, '2026-11-16 14:20:00+00', k),
      ('ubuntu-22.04', '2099-07-01 00:00:00+00', '2099-08-01 00:00:00+00', 6.6, '2026-11-16 14:20:00+00', k),
      ('ubuntu-22.04', '2099-08-01 00:00:00+00', '2099-09-01 00:00:00+00', 6.6, '2199-01-01 00:00:00+00', k),
      ('ubuntu-22.04', '2099-10-01 00:00:00+00', '2099-10-20 00:00:00+00', 6.6, '2026-11-16 14:20:00+00', k),
      ('ubuntu-22.04', '2099-10-19 12:00:00+00', '2099-10-20 00:02:00+00', 6.6, '2026-11-16 14:20:00+00', k),
      ('ubuntu-22.04', '2099-10-20 00:02:00+00', '2099-11-01 00:00:00+00', 6.6, '2026-11-16 14:20:00+00', k),
      ('ubuntu-22.04', '2099-11-01 00:00:00+00', '2099-12-01 00:00:00+00', 6.6, '2026-11-16 14:20:00+00', k),
      ('ubuntu-22.04', '2099-11-10 00:00:00+00', '2099-11-15 00:00:00+00', 9.9, '2026-11-16 14:20:00+00', k);
    p := public.zeus_github_jobbpris_329('ubuntu-22.04', '2099-01-31 23:55:00+00', '2099-02-01 00:05:00+00');
    if p is null or (p->>'ore_per_minut')::numeric <> 7.7 or jsonb_array_length(p->'priser') <> 2
       or (p->'priser'->0->>'ore_per_minut')::numeric <> 6.6 or (p->'priser'->1->>'ore_per_minut')::numeric <> 7.7 then
      msg := 'jobb över gränsen: ' || coalesce(p::text, 'pris_saknas');
    end if;
    p := public.zeus_github_jobbpris_329('ubuntu-22.04', '2099-01-10 10:00:00+00', '2099-01-10 10:09:30+00');
    if msg is null and (p is null or (p->>'ore_per_minut')::numeric <> 6.6 or jsonb_array_length(p->'priser') <> 1) then
      msg := 'jobb inom en rad: ' || coalesce(p::text, 'pris_saknas');
    end if;
    p := public.zeus_github_jobbpris_329('ubuntu-22.04', '2099-01-31 23:50:00+00', '2099-02-01 00:00:00+00');
    if msg is null and (p is null or (p->>'ore_per_minut')::numeric <> 6.6 or jsonb_array_length(p->'priser') <> 1) then
      msg := 'jobb som slutar på gränsen: ' || coalesce(p::text, 'pris_saknas');
    end if;
    p := public.zeus_github_jobbpris_329('ubuntu-22.04', '2099-02-01 00:00:00+00', '2099-02-01 00:00:00+00');
    if msg is null and (p is null or (p->>'ore_per_minut')::numeric <> 7.7 or jsonb_array_length(p->'priser') <> 1) then
      msg := 'jobb på 0 sekunder på gränsen: ' || coalesce(p::text, 'pris_saknas');
    end if;
    if msg is null and public.zeus_github_jobbpris_329('ubuntu-22.04', '2099-05-01 23:00:00+00', '2099-05-02 01:00:00+00') is not null then
      msg := 'ett jobb över en lucka fick pris';
    elsif msg is null and public.zeus_github_jobbpris_329('ubuntu-22.04', '2099-07-31 23:55:00+00', '2099-08-01 00:05:00+00') is not null then
      msg := 'ett jobb in i en overifierad rad fick pris';
    elsif msg is null and public.zeus_github_jobbpris_329('ubuntu-22.04', '2099-10-19 23:55:00+00', '2099-10-20 00:05:00+00') is not null then
      msg := 'ett jobb över överlappande rader fick pris';
    elsif msg is null and public.zeus_github_jobbpris_329('ubuntu-22.04', '2099-11-14 23:55:00+00', '2099-11-15 00:05:00+00') is not null then
      msg := 'ett jobb som en rad täcker men en dyrare verifierad rad delvis överlappar fick pris';
    elsif msg is null and public.zeus_github_jobbpris_329('ubuntu-22.04', '2099-01-10 10:05:00+00', '2099-01-10 10:00:00+00') is not null then
      msg := 'ett jobb med slut före start fick pris';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '329 2. jobb över en prisgräns får kedjans högsta pris och båda raderna som underlag; lucka, overifierad rad, överlapp och slut före start ger pris_saknas';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Overifierade utkast ger inte "överlappande" i 323:s del 5 (Qodo Medium på #860); en verifierad överlappande
  --    rad gör det fortfarande (kontrollfallet, när en verifierad ubuntu-24.04-rad täcker nu). Allt rullas tillbaka.
  msg := null;
  begin
    kontroll := exists (select 1 from public.zeus_github_priser_315
                         where runner_label = 'ubuntu-24.04' and verifierad_at <= now()
                           and tstzrange(giltig_fran, giltig_till, '[)') @> now());
    insert into public.zeus_github_priser_315 (runner_label, giltig_fran, giltig_till, ore_per_minut, verifierad_at, kalla)
    values ('ubuntu-24.04', now() - interval '1 hour', now() + interval '1 hour', 6.6, now() + interval '365 days', k);
    select t.detalj into d5 from public.zeus_selftest_github_prisrad_323() t where t.test like '323 5.%';
    if d5 like 'överlappande%' then
      msg := 'ett overifierat utkast gav: ' || d5;
    elsif kontroll then
      update public.zeus_github_priser_315 set verifierad_at = now() - interval '1 minute' where kalla = k;
      select t.detalj into d5 from public.zeus_selftest_github_prisrad_323() t where t.test like '323 5.%';
      if coalesce(d5, '') not like 'överlappande%' then
        msg := 'en verifierad överlappande rad fångades inte: ' || coalesce(d5, 'inget svar');
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '329 3. 323:s utgångsvarning räknar bara verifierade rader som överlappande';
  ok := msg is null;
  detalj := coalesce(msg, case when kontroll then 'ok' else 'ok (utan kontrollfall: ingen verifierad ubuntu-24.04-rad täcker nu)' end);
  return next;
end $$;

revoke all on function public.zeus_selftest_github_avrakning_329() from public, anon, authenticated, service_role;

-- ================================================================ 6. efterkontroll
do $efter329$
begin
  if (select md5(prosrc) from pg_proc where oid = to_regprocedure('public.zeus_github_slutavrakna_315(jsonb)')) is distinct from '6194334bbc46c2778da633ca5c3623cc'
     or (select md5(prosrc) from pg_proc where oid = to_regprocedure('public.zeus_github_jobbpris_329(text,timestamptz,timestamptz)')) is distinct from '75cea17465645ce34acdb1a4f49ed5c4'
     or (select md5(prosrc) from pg_proc where oid = to_regprocedure('public.zeus_selftest_github_prisrad_323()')) is distinct from '5914609b6d653c91401f4080eaffa46f'
     or (select md5(prosrc) from pg_proc where oid = to_regprocedure('public.zeus_selftest_github_avrakning_329()')) is distinct from '6864512d3c3d8b0c19f6f6a708bdf634' then
    raise exception 'zeus_spärr: 329: en funktion fick fel källtext.';
  end if;
  if exists (select 1 from public.zeus_selftest_github_avrakning_329() t where not t.ok) then
    raise exception 'zeus_spärr: 329: självtestet är inte grönt: %',
      (select string_agg(t.test || ': ' || coalesce(t.detalj, ''), '; ') from public.zeus_selftest_github_avrakning_329() t where not t.ok);
  end if;
end $efter329$;
