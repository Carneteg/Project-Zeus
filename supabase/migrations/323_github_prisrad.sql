-- 323: prisraden för GitHub Actions som 315:s slutavräkning behöver. [C-listad: kostnad/prisbevis för molnet.]
--
-- Utan en verifierad rad i zeus_github_priser_315 blir varje slutavräkning i zeus_github_slutavrakna_315 'pris_saknas'
-- (uppslaget kräver exakt en rad per runner_label vars [giltig_fran, giltig_till] täcker jobbet och där
-- verifierad_at <= now()). Molnets två arbetsflöden kör på runs-on: ubuntu-latest (i dag Ubuntu 24.04).
--
-- Underlaget:
--   Pris: GitHubs officiella pris för Linux 2-core x64 (SKU actions_linux) är 0,006 USD per minut,
--         https://docs.github.com/en/billing/reference/actions-runner-pricing (läst 2026-11-16).
--         GitHub avrundar varje jobb uppåt till hel minut; 315 gör samma sak med ceil(...)/60.
--   Kurs: Zeus försiktiga kurs marknadsdata.kr_per_usd = 11 i zeus_installningar (läst i drift med select 2026-11-16).
--   0,006 × 11 × 100 = 6,6 öre per minut.
--   Giltighet: 2026-11-16 00:00 UTC till 2027-02-16 00:00 UTC (90 dagar), sedan ny avläsning i en ny migration.
--   Beslut: Tobias 2026-11-16, "det ingår i ditt mandat" (prisraden från GitHubs officiella lista).
--
-- 323 kräver 315. Källkontroll först, innan någon rad skrivs: prisbevistabellen, kvittotabellen och
-- zeus_github_slutavrakna_315 ska finnas, och avräkningens källa ska vara exakt 315:s i drift
-- (md5 e36f7bf382c543b82a45ddc69af39093); 323:s självtest saknas eller är exakt 323:s. Finns redan en rad för
-- ubuntu-latest eller ubuntu-24.04 som överlappar 323:s fönster och inte är exakt 323:s rad (annat pris, annan källa,
-- annat fönster) stoppar 323 med zeus_spärr: två täckande rader ger också pris_saknas. Fönstren jämförs halvöppna,
-- [giltig_fran, giltig_till): en efterföljande rad som börjar 2027-02-16 00:00 överlappar inte. Annars läggs de två
-- raderna in, var och en bara om exakt samma rad inte redan finns (idempotent; en andra körning lägger inte till något).
-- Ingen EXECUTE. Tabellen behåller 315:s rättigheter (inga för anon, authenticated eller service_role; RLS på).
-- Självtest zeus_selftest_github_prisrad_323 (5 delar, bara läsning, security definer, ingen API-roll): 323:s rader,
-- pris, källa, inga rättigheter på tabell eller kolumn för API-rollerna, och en utgångsvarning: blir rött när
-- verifierade rader inte täcker now() och minst 14 dagar framåt (323:s rad eller en efterföljande rad).
-- Återställning: supabase/rollback/323_github_prisrad.sql (bara före trafik på raderna).
-- Kör: select * from zeus_selftest_github_prisrad_323();

-- ================================================================ kontroll och prisrader
do $kalla323$
declare
  v text;
begin
  if to_regclass('public.zeus_github_priser_315') is null
     or to_regclass('public.zeus_github_kvitton_315') is null
     or to_regprocedure('public.zeus_github_slutavrakna_315(jsonb)') is null then
    raise exception 'zeus_spärr: 323 kräver 315 i drift (prisbevis, kvitton och slutavräkning). Ingenting ändrat.';
  end if;
  select md5(prosrc) into v from pg_proc where oid = to_regprocedure('public.zeus_github_slutavrakna_315(jsonb)');
  if v is distinct from 'e36f7bf382c543b82a45ddc69af39093' then
    raise exception 'zeus_spärr: 323: zeus_github_slutavrakna_315 har en okänd källtext (md5 %). Ingenting ändrat.', coalesce(v, 'saknas');
  end if;
  select md5(prosrc) into v from pg_proc where oid = to_regprocedure('public.zeus_selftest_github_prisrad_323()');
  if to_regprocedure('public.zeus_selftest_github_prisrad_323()') is not null and v is distinct from '834603cad747982993305bb70e2bcada' then  -- egen323:sjalvtest
    raise exception 'zeus_spärr: 323: zeus_selftest_github_prisrad_323() har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
  -- Ett stabilt prisläge under kontrollen och inskrivningen (samma lås som slutavräkningen tar).
  lock table public.zeus_github_priser_315 in share row exclusive mode;
  if exists (select 1 from public.zeus_github_priser_315 p
              where p.runner_label in ('ubuntu-latest', 'ubuntu-24.04')
                and p.giltig_fran < '2027-02-16 00:00:00+00'::timestamptz
                and p.giltig_till > '2026-11-16 00:00:00+00'::timestamptz
                and (p.giltig_fran, p.giltig_till, p.ore_per_minut, p.verifierad_at, p.kalla)
                    is distinct from ('2026-11-16 00:00:00+00'::timestamptz, '2027-02-16 00:00:00+00'::timestamptz,
                                      6.6::numeric, '2026-11-16 14:20:00+00'::timestamptz,
                                      'https://docs.github.com/en/billing/reference/actions-runner-pricing'::text)) then
    raise exception 'zeus_spärr: 323: en annan prisrad (annat pris, annan källa eller annat fönster) överlappar 323:s fönster för ubuntu-latest eller ubuntu-24.04. Ingenting ändrat.';
  end if;
  if exists (select 1 from public.zeus_github_priser_315 p
              where p.runner_label in ('ubuntu-latest', 'ubuntu-24.04')
                and p.giltig_fran < '2027-02-16 00:00:00+00'::timestamptz
                and p.giltig_till > '2026-11-16 00:00:00+00'::timestamptz
              group by p.runner_label having count(*) > 1) then
    raise exception 'zeus_spärr: 323: 323:s prisrad finns redan mer än en gång. Ingenting ändrat.';
  end if;
  insert into public.zeus_github_priser_315 (runner_label, giltig_fran, giltig_till, ore_per_minut, verifierad_at, kalla)
  select r.etikett, '2026-11-16 00:00:00+00'::timestamptz, '2027-02-16 00:00:00+00'::timestamptz, 6.6,
         '2026-11-16 14:20:00+00'::timestamptz, 'https://docs.github.com/en/billing/reference/actions-runner-pricing'
    from (values ('ubuntu-latest'), ('ubuntu-24.04')) r(etikett)
   where not exists (select 1 from public.zeus_github_priser_315 p
                      where p.runner_label = r.etikett
                        and p.giltig_fran = '2026-11-16 00:00:00+00'::timestamptz
                        and p.giltig_till = '2027-02-16 00:00:00+00'::timestamptz
                        and p.ore_per_minut = 6.6
                        and p.verifierad_at = '2026-11-16 14:20:00+00'::timestamptz
                        and p.kalla = 'https://docs.github.com/en/billing/reference/actions-runner-pricing');
end $kalla323$;

-- ================================================================ självtest (bara läsning)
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
revoke all on function public.zeus_selftest_github_prisrad_323() from public, anon, authenticated, service_role;

-- ================================================================ efterkontroll
do $efter323$
begin
  if (select md5(prosrc) from pg_proc where oid = to_regprocedure('public.zeus_selftest_github_prisrad_323()'))
     is distinct from '834603cad747982993305bb70e2bcada' then
    raise exception 'zeus_spärr: 323: självtestet fick fel källtext.';
  end if;
  if (select count(*) from public.zeus_github_priser_315 p
       where p.runner_label in ('ubuntu-latest', 'ubuntu-24.04')
         and p.giltig_fran < '2027-02-16 00:00:00+00'::timestamptz
         and p.giltig_till > '2026-11-16 00:00:00+00'::timestamptz
         and p.ore_per_minut = 6.6
         and p.kalla = 'https://docs.github.com/en/billing/reference/actions-runner-pricing') <> 2 then
    raise exception 'zeus_spärr: 323: prisraderna blev inte exakt en per etikett.';
  end if;
end $efter323$;
