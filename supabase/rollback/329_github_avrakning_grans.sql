-- Återställning av 329 (GitHub-avräkningen över en prisgräns och 323:s dubbelkontroll): återger exakt läget före 329.
-- zeus_github_slutavrakna_315 och zeus_selftest_github_prisrad_323 får tillbaka 315:s och 323:s källtext ordagrant
-- (md5 e36f7bf382c543b82a45ddc69af39093 och 834603cad747982993305bb70e2bcada); create or replace behåller ägare och ACL. 329:s prisuppslag och självtest tas bort.
-- Kvitton, körningar och prisrader rörs inte; kvitton som 329 skrev står kvar med sina prisunderlag.
-- Okänd källa (varken 329:s eller före-lägets) stoppar före allt. En andra körning ändrar ingenting.
-- Efter återställningen blir ett jobb över en prisgräns pris_saknas igen (som före 329). Ingen EXECUTE.
-- Körs före 315:s och 323:s återställningar: de stoppar med "okänd källa" så länge 329 är installerad.

do $ater329$
declare
  v text;
begin
  if to_regprocedure('public.zeus_github_slutavrakna_315(jsonb)') is null
     or to_regprocedure('public.zeus_selftest_github_prisrad_323()') is null then
    raise exception 'zeus_spärr: återställning 329: 315:s avräkning eller 323:s självtest saknas. Ingenting ändrat.';
  end if;
  select md5(prosrc) into v from pg_proc where oid = to_regprocedure('public.zeus_github_slutavrakna_315(jsonb)');
  if v not in ('e36f7bf382c543b82a45ddc69af39093', '6194334bbc46c2778da633ca5c3623cc') then
    raise exception 'zeus_spärr: återställning 329: zeus_github_slutavrakna_315 har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
  select md5(prosrc) into v from pg_proc where oid = to_regprocedure('public.zeus_selftest_github_prisrad_323()');
  if v not in ('834603cad747982993305bb70e2bcada', '5914609b6d653c91401f4080eaffa46f') then
    raise exception 'zeus_spärr: återställning 329: zeus_selftest_github_prisrad_323() har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
  select md5(prosrc) into v from pg_proc where oid = to_regprocedure('public.zeus_github_jobbpris_329(text,timestamptz,timestamptz)');
  if v is distinct from '75cea17465645ce34acdb1a4f49ed5c4' and to_regprocedure('public.zeus_github_jobbpris_329(text,timestamptz,timestamptz)') is not null then
    raise exception 'zeus_spärr: återställning 329: zeus_github_jobbpris_329 har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
  select md5(prosrc) into v from pg_proc where oid = to_regprocedure('public.zeus_selftest_github_avrakning_329()');
  if v is distinct from '6864512d3c3d8b0c19f6f6a708bdf634' and to_regprocedure('public.zeus_selftest_github_avrakning_329()') is not null then
    raise exception 'zeus_spärr: återställning 329: zeus_selftest_github_avrakning_329() har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
end $ater329$;

-- 315:s avräkning, ordagrant ur supabase/migrations/315_github_slutavrakning.sql.
create or replace function public.zeus_github_slutavrakna_315(p_receipt jsonb)
returns jsonb language plpgsql security definer set search_path=public,pg_temp as $$
declare k zeus_moln_korningar; j jsonb; price zeus_github_priser_315;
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
    select * into price from public.zeus_github_priser_315
      where runner_label=j->>'runner_label' and giltig_fran<=started and giltig_till>=ended and verifierad_at<=now();
    if not found or (select count(*) from public.zeus_github_priser_315
      where runner_label=j->>'runner_label' and giltig_fran<=started and giltig_till>=ended and verifierad_at<=now())<>1 then
      return jsonb_build_object('status','pris_saknas'); end if;
    latest_end:=greatest(latest_end,ended);
    total:=total+ceil(extract(epoch from ended-started)/60)*price.ore_per_minut/100;
    seconds_total:=seconds_total+ceil(extract(epoch from ended-started))::integer;
    snapshots:=snapshots||jsonb_build_array(to_jsonb(price));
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

-- 323:s självtest, ordagrant ur supabase/migrations/323_github_prisrad.sql.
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
  select string_agg(distinct a.runner_label, ', ') into v_dubbel
    from public.zeus_github_priser_315 a
    join public.zeus_github_priser_315 b on b.runner_label = a.runner_label and b.id <> a.id
     and tstzrange(a.giltig_fran, a.giltig_till, '[)') && tstzrange(b.giltig_fran, b.giltig_till, '[)')
   where a.runner_label in ('ubuntu-latest', 'ubuntu-24.04')
     and tstzrange(a.giltig_fran, a.giltig_till, '[)') && tstzrange(now(), v_krav, '[)')
     and tstzrange(b.giltig_fran, b.giltig_till, '[)') && tstzrange(now(), v_krav, '[)');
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

drop function if exists public.zeus_selftest_github_avrakning_329();
drop function if exists public.zeus_github_jobbpris_329(text, timestamptz, timestamptz);

do $efter_ater329$
begin
  if (select md5(prosrc) from pg_proc where oid = to_regprocedure('public.zeus_github_slutavrakna_315(jsonb)')) is distinct from 'e36f7bf382c543b82a45ddc69af39093'
     or (select md5(prosrc) from pg_proc where oid = to_regprocedure('public.zeus_selftest_github_prisrad_323()')) is distinct from '834603cad747982993305bb70e2bcada'
     or to_regprocedure('public.zeus_github_jobbpris_329(text,timestamptz,timestamptz)') is not null
     or to_regprocedure('public.zeus_selftest_github_avrakning_329()') is not null then
    raise exception 'zeus_spärr: återställning 329: läget före 329 blev inte återställt.';
  end if;
end $efter_ater329$;
