-- 358: zeus_drift_dygn billig (CPU 96 % i drift 2026-11-25). Samma kolumner och samma rader, bara billigare.
-- Läget (2026-11-25): databasen låg på cirka 96 % CPU. zeus_audit (283) var den största frågan, och nästan hela dess kostnad låg
--   i vyn zeus_drift_dygn (218): EXPLAIN i drift gav total kostnad cirka 2,4 miljoner. Kommandobryggan läser zeus_audit högst var
--   tionde minut sedan #1083; 358 gör själva vyn billig.
-- Orsaken (218:s vy, oförändrad sedan 2026-11-04):
--   a. Dagarna kommer ur generate_series över timestamptz med argument som beror på now(). Planeraren känner inte antalet och
--      räknar med 1000 rader (vyn ger 60: idag och 59 dagar bakåt, svensk tid).
--   b. budget: för varje (dag, arbetsyta), alltså 60 x 6 = 360 gånger, summeras zeus_vaxel_log med villkoret
--      (created_at at time zone 'Europe/Stockholm')::date mellan månadens början och dagen. Villkoret går inte att använda i
--      indexet zeus_vaxel_log_ws_month (workspace_id, created_at): varje varv läser arbetsytans hela historik.
--   c. st, puls, vax och felko grupperar hela zeus_selftest_logg, zeus_exekverare_puls, zeus_vaxel_log och agent_tasks per
--      dag, också alla dagar som vyn aldrig visar.
-- Rättningen (bara vyn; kolumner, typer, ordning, villkor och fönster oförändrade):
--   1. Fönstret är som förut 60 dagar (idag - 59 .. idag, svensk tid), men ur generate_series(0, 59) med konstanta argument,
--      så att planeraren räknar med 60 rader. Fönstret krymps inte: läsarna (nedan) behöver högst 14 dagar för det de visar,
--      men zeus_dygn_i_rad (grind 0: 14 stabila dygn i rad) räknar stabila dygn efter det senaste ostabila i hela vyn, och
--      zeus_leveransrapport räknar dygn i ett godtyckligt intervall; ett kortare fönster ändrar deras svar. 60 är 218:s fönster
--      och samma som zeus_exekverare_dygn_lage_vid (218) ger.
--   2. zeus_vaxel_log läses en gång: en aggregering per (arbetsyta, dag) från första dagen i fönstrets första månad
--      (created_at >= den tidpunkten, som indexet kan använda). Budgeten per dag är en löpande summa per arbetsyta och månad
--      (fönsterfunktion) över alla dagar från den månadens början, så att varje dag i fönstret får exakt samma summa som förut
--      (från månadens början till och med dagen). vax (bara arbetsytan zeus) tas ur samma aggregering.
--   3. st, puls och felko läser bara raderna från fönstrets första dag (kord_at, timme, felko_at >= midnatt svensk tid den
--      dagen, som är samma sak som att den svenska dagen är >= fönstrets första dag).
--   4. ex (zeus_exekverare_dygn_lage), kontroll och slutraden är ordagrant 218:s.
-- Läsare av zeus_drift_dygn (grep i supabase/migrations, sites-admin, cloud och scripts) och hur många dagar de behöver:
--   zeus_audit (283): de 3 senaste dygnen (order by dag desc limit 3), sju kolumner.
--   zeus_dygn_i_rad() (043): stabila dygn efter det senaste ostabila före idag, i hela vyn (grind 0 kräver 14).
--   zeus_leveransrapport(date, date) (252): dygn, stabila dygn och röda självtester i intervallet.
--   Kommandobryggan: Översikt (sites-admin 02-thin-ui.js) 14 dygn, v3 Drift (44-zeus-drift.js) 7 dygn, alla kolumner.
--   Självtesterna zeus_selftest_exekverare (042), zeus_selftest_exekverare_218 och zeus_selftest_elpris_bort (071): idag,
--   kolumnerna och rättigheterna. tests/db/recovery683_baseline.sql och nattprobens legacy_pass_probe.py: idag.
--   Kontraktet contracts/views/zeus_drift_dygn.row.schema.json (kolumnerna) är oförändrat.
-- Ersätter (md5 av pg_get_viewdef i en PG16-kedja i driftens ordning; driftens md5 läses med kontroll-SELECT före drift-ja):
--   zeus_drift_dygn (vy)   a935f0772af2b4a24e3b74bd19269193 -> cac4d62ead0effba6438a8a1c0dff9d4
-- Nytt: zeus_selftest_drift_dygn_358() aa11d3a4df98b1ed92fd15605bf8359f (5 delar). Ägare, ACL (PG16 utan och PG17 med MAINTAIN, m) och
--   security_invoker är oförändrade (create or replace view behåller dem; kontrolleras före och efter). Vyn har ingen
--   kommentar, varken förut eller efter. Inga tabeller, rader, index eller rättigheter ändras.
-- Likheten med 218: vid införandet (block 2) jämförs vyn med 218:s definition på driftens data i en sats (EXCEPT ALL åt båda
--   hållen); skiljer sig en rad stoppas 358 innan något ändras. 218:s dyra fråga körs alltså en gång, aldrig i nattpasset.
-- Självtest (billiga invarianter, varje jämförelse i en sats): select * from zeus_selftest_drift_dygn_358(); (1) fönstret
--   är 60 dagar med 218:s kolumner, (2) fönstrets första dag och idag som räknat direkt ur tabellerna med 218:s villkor,
--   (3) zeus_dygn_i_rad som formeln på vyns rader och zeus_audit:s rad, (4) planen: dagarna räknas till högst 92 rader
--   (218: 1000), zeus_vaxel_log läses högst en gång per arbetsyta och den beräknade kostnaden (EXPLAIN) är lägre än 218:s,
--   (5) ägare, security_invoker och rättigheter.
-- Prov: tests/db/drift_dygn_358.sh (i tests/db/selftest.sh). Återställning: supabase/rollback/358_drift_dygn_billig.sql (218:s
--   vy ordagrant, självtestet bort).
-- Driftordning: kräver 218 och 283 (i drift). Ändrar inget som en annan migration väntar på.

-- ================================================================ 1. källkontroll (före allt; inget ändras vid ett stopp)
do $kalla358$
declare
  v text;
begin
  if to_regclass('public.zeus_drift_dygn') is null or to_regclass('public.zeus_audit') is null
     or to_regprocedure('public.zeus_exekverare_dygn_lage(date)') is null or to_regclass('public.zeus_exekverare_matt') is null
     or to_regprocedure('public.zeus_dygn_i_rad()') is null then
    raise exception 'zeus_spärr: 358 kräver 218 och 283; ingenting ändrat';
  end if;
  v := md5(pg_get_viewdef('public.zeus_drift_dygn'::regclass));
  if v is distinct from 'a935f0772af2b4a24e3b74bd19269193' and v is distinct from 'cac4d62ead0effba6438a8a1c0dff9d4' then
    raise exception 'zeus_spärr: 358: okänd källa för vyn public.zeus_drift_dygn (md5 %); ingenting ändrat', v;
  end if;
  if not exists (select 1 from pg_class c where c.oid = 'public.zeus_drift_dygn'::regclass and pg_get_userbyid(c.relowner) = 'postgres'
                   and c.reloptions = array['security_invoker=true']
                   -- PG16 (CI) utan MAINTAIN, PG17 (drift) med MAINTAIN (m); inget annat godtas.
                   and c.relacl::text in ('{postgres=arwdDxt/postgres,authenticated=arwdDxt/postgres,service_role=arwdDxt/postgres}',
                                          '{postgres=arwdDxtm/postgres,authenticated=arwdDxtm/postgres,service_role=arwdDxtm/postgres}')) then
    raise exception 'zeus_spärr: 358: oväntad ägare, ACL eller security_invoker för vyn public.zeus_drift_dygn; ingenting ändrat';
  end if;
  if (select string_agg(a.attname || ' ' || format_type(a.atttypid, a.atttypmod), ', ' order by a.attnum) from pg_attribute a
       where a.attrelid = 'public.zeus_drift_dygn'::regclass and a.attnum > 0 and not a.attisdropped)
     is distinct from 'dag date, sjalvtester_ok boolean, exekverare_ok boolean, vaxel_ok boolean, budget_ok boolean, felko_ok boolean, stabil boolean, exekverare_lage text' then
    raise exception 'zeus_spärr: 358: oväntade kolumner i public.zeus_drift_dygn; ingenting ändrat';
  end if;
  if to_regprocedure('public.zeus_selftest_drift_dygn_358()') is not null
     and md5(pg_get_functiondef(to_regprocedure('public.zeus_selftest_drift_dygn_358()'))) is distinct from 'aa11d3a4df98b1ed92fd15605bf8359f' then
    raise exception 'zeus_spärr: 358: okänd källa för public.zeus_selftest_drift_dygn_358(); ingenting ändrat';
  end if;
end $kalla358$;

-- ================================================================ 2. vyn, och likheten med 218 en gång vid införandet
-- Ägare, ACL och security_invoker läses före och efter ersättningen i samma block och ska vara desamma. Efter ersättningen
-- jämförs vyn med 218:s definition i EN sats (samma ögonblicksbild för båda sidor, EXCEPT ALL åt båda hållen) på driftens
-- egna data; skiljer en rad sig stoppas 358 och ingenting ändras. Det är den enda gången 218:s dyra fråga körs: nattens
-- självtest prövar billiga invarianter (del 1–5 nedan).
do $vy358$
declare
  fore text;
  gammal constant text := $gammal218$
with dagar as (
  select d::date as dag
    from generate_series(((now() at time zone 'Europe/Stockholm')::date - 59)::timestamptz,
                         ((now() at time zone 'Europe/Stockholm')::date)::timestamptz, interval '1 day') d
), st as (
  select (kord_at at time zone 'Europe/Stockholm')::date as dag, bool_and(ok = totalt) as ok
    from zeus_selftest_logg group by 1
), puls as (
  select (timme at time zone 'Europe/Stockholm')::date as dag, count(distinct timme) as timmar
    from zeus_exekverare_puls group by 1
), vax as (
  select (l.created_at at time zone 'Europe/Stockholm')::date as dag,
         count(*) filter (where l.status = 'klar') as klara,
         count(*) filter (where l.status = 'fel') as fel
    from zeus_vaxel_log l join zeus_workspaces w on w.id = l.workspace_id and w.slug = 'zeus'
   group by 1
), budget as (
  select d.dag, bool_and(coalesce(s.kostnad, 0) <= w.monthly_budget_sek) as ok
    from dagar d cross join zeus_workspaces w
    left join lateral (
      select sum(l.kostnad_sek) as kostnad from zeus_vaxel_log l
       where l.workspace_id = w.id
         and (l.created_at at time zone 'Europe/Stockholm')::date >= date_trunc('month', d.dag)::date
         and (l.created_at at time zone 'Europe/Stockholm')::date <= d.dag) s on true
   group by d.dag
), felko as (
  select (felko_at at time zone 'Europe/Stockholm')::date as dag, count(*) as n
    from agent_tasks where felko_at is not null group by 1
), ex as (
  select e.dag, e.lage from zeus_exekverare_dygn_lage((select fran from zeus_exekverare_matt)) e
), kontroll as (
  select d.dag,
         coalesce(st.ok, false) as sjalvtester_ok,
         case when ex.lage is not null then ex.lage <> 'fel'
              else coalesce(puls.timmar, 0) >= case when d.dag = (now() at time zone 'Europe/Stockholm')::date
                                                    then extract(hour from now() at time zone 'Europe/Stockholm')
                                                    else 24 end end as exekverare_ok,
         coalesce(vax.klara, 0) >= 1
           and coalesce(vax.fel, 0)::numeric / greatest(coalesce(vax.klara, 0) + coalesce(vax.fel, 0), 1) < 0.05 as vaxel_ok,
         budget.ok as budget_ok,
         coalesce(felko.n, 0) = 0 as felko_ok,
         ex.lage as exekverare_lage
    from dagar d
    left join st on st.dag = d.dag
    left join puls on puls.dag = d.dag
    left join vax on vax.dag = d.dag
    left join budget on budget.dag = d.dag
    left join felko on felko.dag = d.dag
    left join ex on ex.dag = d.dag
)
select dag, sjalvtester_ok, exekverare_ok, vaxel_ok, budget_ok, felko_ok,
       sjalvtester_ok and exekverare_ok and vaxel_ok and coalesce(budget_ok, false) and felko_ok as stabil,
       exekverare_lage
  from kontroll$gammal218$;
  n bigint;
begin
  select pg_get_userbyid(c.relowner) || ' ' || c.relacl::text || ' ' || c.reloptions::text into fore
    from pg_class c where c.oid = 'public.zeus_drift_dygn'::regclass;
  execute $sql358$
create or replace view public.zeus_drift_dygn with (security_invoker = true) as
with grans as (
  select x.idag,
         x.idag - 59 as fran,
         (x.idag - 59)::timestamp at time zone 'Europe/Stockholm' as fran_ts,
         date_trunc('month', (x.idag - 59)::timestamp)::date as manad,
         date_trunc('month', (x.idag - 59)::timestamp) at time zone 'Europe/Stockholm' as manad_ts
    from (select (now() at time zone 'Europe/Stockholm')::date as idag) x
), dagar as (
  select g.fran + i.n as dag from grans g cross join generate_series(0, 59) i(n)
), st as (
  select (s.kord_at at time zone 'Europe/Stockholm')::date as dag, bool_and(s.ok = s.totalt) as ok
    from zeus_selftest_logg s
   where s.kord_at >= (select g.fran_ts from grans g)
   group by 1
), puls as (
  select (p.timme at time zone 'Europe/Stockholm')::date as dag, count(distinct p.timme) as timmar
    from zeus_exekverare_puls p
   where p.timme >= (select g.fran_ts from grans g)
   group by 1
), logg as materialized (
  select l.workspace_id, (l.created_at at time zone 'Europe/Stockholm')::date as dag,
         sum(l.kostnad_sek) as kostnad,
         count(*) filter (where l.status = 'klar') as klara,
         count(*) filter (where l.status = 'fel') as fel
    from zeus_workspaces w
    join zeus_vaxel_log l on l.workspace_id = w.id and l.created_at >= (select g.manad_ts from grans g)
   group by 1, 2
), vax as (
  select lg.dag, lg.klara, lg.fel
    from logg lg join zeus_workspaces w on w.id = lg.workspace_id and w.slug = 'zeus'
), budgetdagar as (
  select g.manad + i.n as dag from grans g cross join generate_series(0, 91) i(n) where g.manad + i.n <= g.idag
), budget as (
  select b.dag, bool_and(coalesce(b.kostnad, 0) <= b.monthly_budget_sek) as ok
    from (select d.dag, w.monthly_budget_sek,
                 sum(lg.kostnad) over (partition by w.id, date_trunc('month', d.dag::timestamp) order by d.dag) as kostnad
            from budgetdagar d cross join zeus_workspaces w
            left join logg lg on lg.workspace_id = w.id and lg.dag = d.dag) b
   where b.dag >= (select g.fran from grans g)
   group by b.dag
), felko as (
  select (t.felko_at at time zone 'Europe/Stockholm')::date as dag, count(*) as n
    from agent_tasks t
   where t.felko_at is not null and t.felko_at >= (select g.fran_ts from grans g)
   group by 1
), ex as (
  select e.dag, e.lage from zeus_exekverare_dygn_lage((select fran from zeus_exekverare_matt)) e
), kontroll as (
  select d.dag,
         coalesce(st.ok, false) as sjalvtester_ok,
         case when ex.lage is not null then ex.lage <> 'fel'
              else coalesce(puls.timmar, 0) >= case when d.dag = (now() at time zone 'Europe/Stockholm')::date
                                                    then extract(hour from now() at time zone 'Europe/Stockholm')
                                                    else 24 end end as exekverare_ok,
         coalesce(vax.klara, 0) >= 1
           and coalesce(vax.fel, 0)::numeric / greatest(coalesce(vax.klara, 0) + coalesce(vax.fel, 0), 1) < 0.05 as vaxel_ok,
         budget.ok as budget_ok,
         coalesce(felko.n, 0) = 0 as felko_ok,
         ex.lage as exekverare_lage
    from dagar d
    left join st on st.dag = d.dag
    left join puls on puls.dag = d.dag
    left join vax on vax.dag = d.dag
    left join budget on budget.dag = d.dag
    left join felko on felko.dag = d.dag
    left join ex on ex.dag = d.dag
)
select dag, sjalvtester_ok, exekverare_ok, vaxel_ok, budget_ok, felko_ok,
       sjalvtester_ok and exekverare_ok and vaxel_ok and coalesce(budget_ok, false) and felko_ok as stabil,
       exekverare_lage
  from kontroll
$sql358$;
  if (select pg_get_userbyid(c.relowner) || ' ' || c.relacl::text || ' ' || c.reloptions::text
        from pg_class c where c.oid = 'public.zeus_drift_dygn'::regclass) is distinct from fore then
    raise exception 'zeus_spärr: 358: ägare, ACL eller security_invoker för zeus_drift_dygn ändrades';
  end if;
  execute 'select (select count(*) from ((select * from public.zeus_drift_dygn) except all (' || gammal || ')) x)'
       || ' + (select count(*) from ((' || gammal || ') except all (select * from public.zeus_drift_dygn)) y)' into n;
  if n <> 0 then
    raise exception 'zeus_spärr: 358: vyn skiljer sig från 218:s definition i % rader; ingenting ändrat', n;
  end if;
  if md5(pg_get_viewdef('public.zeus_drift_dygn'::regclass)) is distinct from 'cac4d62ead0effba6438a8a1c0dff9d4' then
    raise exception 'zeus_spärr: 358: vyn fick inte den väntade källan (md5 %)', md5(pg_get_viewdef('public.zeus_drift_dygn'::regclass));
  end if;
end $vy358$;

-- ================================================================ 3. 358:s självtest (nytt)
-- Billiga invarianter, utan 218:s dyra fråga (den körs en gång, vid införandet, i block 2). Varje jämförelse görs i en sats,
-- så att vyn och tabellerna läses i samma ögonblicksbild.
CREATE OR REPLACE FUNCTION public.zeus_selftest_drift_dygn_358()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  -- 218:s definition, bara för EXPLAIN (del 4; frågan körs aldrig här).
  gammal constant text := $gammal218$
with dagar as (
  select d::date as dag
    from generate_series(((now() at time zone 'Europe/Stockholm')::date - 59)::timestamptz,
                         ((now() at time zone 'Europe/Stockholm')::date)::timestamptz, interval '1 day') d
), st as (
  select (kord_at at time zone 'Europe/Stockholm')::date as dag, bool_and(ok = totalt) as ok
    from zeus_selftest_logg group by 1
), puls as (
  select (timme at time zone 'Europe/Stockholm')::date as dag, count(distinct timme) as timmar
    from zeus_exekverare_puls group by 1
), vax as (
  select (l.created_at at time zone 'Europe/Stockholm')::date as dag,
         count(*) filter (where l.status = 'klar') as klara,
         count(*) filter (where l.status = 'fel') as fel
    from zeus_vaxel_log l join zeus_workspaces w on w.id = l.workspace_id and w.slug = 'zeus'
   group by 1
), budget as (
  select d.dag, bool_and(coalesce(s.kostnad, 0) <= w.monthly_budget_sek) as ok
    from dagar d cross join zeus_workspaces w
    left join lateral (
      select sum(l.kostnad_sek) as kostnad from zeus_vaxel_log l
       where l.workspace_id = w.id
         and (l.created_at at time zone 'Europe/Stockholm')::date >= date_trunc('month', d.dag)::date
         and (l.created_at at time zone 'Europe/Stockholm')::date <= d.dag) s on true
   group by d.dag
), felko as (
  select (felko_at at time zone 'Europe/Stockholm')::date as dag, count(*) as n
    from agent_tasks where felko_at is not null group by 1
), ex as (
  select e.dag, e.lage from zeus_exekverare_dygn_lage((select fran from zeus_exekverare_matt)) e
), kontroll as (
  select d.dag,
         coalesce(st.ok, false) as sjalvtester_ok,
         case when ex.lage is not null then ex.lage <> 'fel'
              else coalesce(puls.timmar, 0) >= case when d.dag = (now() at time zone 'Europe/Stockholm')::date
                                                    then extract(hour from now() at time zone 'Europe/Stockholm')
                                                    else 24 end end as exekverare_ok,
         coalesce(vax.klara, 0) >= 1
           and coalesce(vax.fel, 0)::numeric / greatest(coalesce(vax.klara, 0) + coalesce(vax.fel, 0), 1) < 0.05 as vaxel_ok,
         budget.ok as budget_ok,
         coalesce(felko.n, 0) = 0 as felko_ok,
         ex.lage as exekverare_lage
    from dagar d
    left join st on st.dag = d.dag
    left join puls on puls.dag = d.dag
    left join vax on vax.dag = d.dag
    left join budget on budget.dag = d.dag
    left join felko on felko.dag = d.dag
    left join ex on ex.dag = d.dag
)
select dag, sjalvtester_ok, exekverare_ok, vaxel_ok, budget_ok, felko_ok,
       sjalvtester_ok and exekverare_ok and vaxel_ok and coalesce(budget_ok, false) and felko_ok as stabil,
       exekverare_lage
  from kontroll$gammal218$;
  msg text;
  idag date := (now() at time zone 'Europe/Stockholm')::date;
  n bigint;
  m bigint;
  i_rad_v int;
  i_rad_f int;
  plan jsonb;
  k_ny numeric;
  k_gammal numeric;
  rader numeric;
  varv numeric;
  ytor int;
  fel_dag text;
begin
  -- 1. Fönstret och kolumnerna: 60 rader, idag och 59 bakåt (svensk tid), varje dag en gång; 218:s kolumner i 218:s ordning.
  msg := null;
  begin
    select count(*), count(distinct v.dag) filter (where v.dag between idag - 59 and idag) into n, m from public.zeus_drift_dygn v;
    if n <> 60 or m <> 60 then
      msg := format('vyn gav %s rader, %s olika dagar i fönstret (väntat 60 och 60)', n, m);
    elsif (select string_agg(a.attname || ' ' || format_type(a.atttypid, a.atttypmod), ', ' order by a.attnum) from pg_attribute a
            where a.attrelid = 'public.zeus_drift_dygn'::regclass and a.attnum > 0 and not a.attisdropped)
          is distinct from 'dag date, sjalvtester_ok boolean, exekverare_ok boolean, vaxel_ok boolean, budget_ok boolean, felko_ok boolean, stabil boolean, exekverare_lage text' then
      msg := 'vyns kolumner är inte 218:s';
    end if;
  exception when others then msg := sqlerrm;
  end;
  test := '1. fönstret är 60 dagar (idag och 59 bakåt, svensk tid), varje dag en gång, med 218:s kolumner';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Gränsdagarna (fönstrets första dag och idag) räknade direkt ur tabellerna med 218:s villkor, i samma sats som vyn:
  --    självtester, exekveraren (läget eller pulsen), växeln (arbetsytan zeus), budgeten (varje arbetsyta från månadens
  --    början till och med dagen), felkön och stabil. Fönstrets första dag prövar fönstrets nedre gränser och månadsstarten,
  --    idag den löpande summan över månadsskiftena i fönstret.
  msg := null;
  begin
    with dd as (
      select d.dag, d.dag::timestamp at time zone 'Europe/Stockholm' as fran_ts,
             (d.dag + 1)::timestamp at time zone 'Europe/Stockholm' as till_ts,
             date_trunc('month', d.dag::timestamp) at time zone 'Europe/Stockholm' as manad_ts
        from (values (idag - 59), (idag)) d(dag)
    ), r as (
      select dd.dag,
             coalesce((select bool_and(s.ok = s.totalt) from zeus_selftest_logg s
                        where s.kord_at >= dd.fran_ts and s.kord_at < dd.till_ts), false) as sjalvtester_ok,
             (select e.lage from zeus_exekverare_dygn_lage((select fran from zeus_exekverare_matt)) e where e.dag = dd.dag) as lage,
             (select count(distinct p.timme) from zeus_exekverare_puls p where p.timme >= dd.fran_ts and p.timme < dd.till_ts) as timmar,
             (select count(*) filter (where l.status = 'klar') from zeus_vaxel_log l join zeus_workspaces w on w.id = l.workspace_id and w.slug = 'zeus'
               where l.created_at >= dd.fran_ts and l.created_at < dd.till_ts) as klara,
             (select count(*) filter (where l.status = 'fel') from zeus_vaxel_log l join zeus_workspaces w on w.id = l.workspace_id and w.slug = 'zeus'
               where l.created_at >= dd.fran_ts and l.created_at < dd.till_ts) as fel,
             (select bool_and(coalesce((select sum(l.kostnad_sek) from zeus_vaxel_log l
                                         where l.workspace_id = w.id and l.created_at >= dd.manad_ts and l.created_at < dd.till_ts), 0)
                              <= w.monthly_budget_sek) from zeus_workspaces w) as budget_ok,
             (select count(*) from agent_tasks t where t.felko_at >= dd.fran_ts and t.felko_at < dd.till_ts) as felko
        from dd
    ), f as (
      select r.dag, r.sjalvtester_ok,
             case when r.lage is not null then r.lage <> 'fel'
                  else r.timmar >= case when r.dag = (now() at time zone 'Europe/Stockholm')::date
                                        then extract(hour from now() at time zone 'Europe/Stockholm') else 24 end end as exekverare_ok,
             r.klara >= 1 and r.fel::numeric / greatest(r.klara + r.fel, 1) < 0.05 as vaxel_ok,
             r.budget_ok, r.felko = 0 as felko_ok, r.lage
        from r
    )
    select count(*), string_agg(f.dag::text || ' vyn ' || row(v.sjalvtester_ok, v.exekverare_ok, v.vaxel_ok, v.budget_ok, v.felko_ok, v.stabil, v.exekverare_lage)::text
                                || ' tabellerna ' || row(f.sjalvtester_ok, f.exekverare_ok, f.vaxel_ok, f.budget_ok, f.felko_ok,
                                                         f.sjalvtester_ok and f.exekverare_ok and f.vaxel_ok and coalesce(f.budget_ok, false) and f.felko_ok, f.lage)::text, '; ')
      into n, fel_dag
      from f left join public.zeus_drift_dygn v on v.dag = f.dag
     where row(v.sjalvtester_ok, v.exekverare_ok, v.vaxel_ok, v.budget_ok, v.felko_ok, v.stabil, v.exekverare_lage)
           is distinct from row(f.sjalvtester_ok, f.exekverare_ok, f.vaxel_ok, f.budget_ok, f.felko_ok,
                                f.sjalvtester_ok and f.exekverare_ok and f.vaxel_ok and coalesce(f.budget_ok, false) and f.felko_ok, f.lage);
    if n <> 0 then
      msg := 'vyn och tabellerna skiljer sig: ' || fel_dag;
    end if;
  exception when others then msg := sqlerrm;
  end;
  test := '2. fönstrets första dag och idag: vyn som räknat direkt ur tabellerna med 218:s villkor (alla kolumner)';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Läsarna: zeus_dygn_i_rad svarar som formeln på vyns rader (formeln kopierad ur 043:s zeus_dygn_i_rad,
  --    supabase/migrations/043_publicering_grind0.sql rad 181–190; ändras den funktionen ska den här delen följa med), i samma
  --    sats; zeus_audit har sin rad om stabil drift.
  msg := null;
  begin
    select zeus_dygn_i_rad(),
           coalesce((select count(*) from public.zeus_drift_dygn d
                      where d.dag > coalesce((select max(x.dag) from public.zeus_drift_dygn x where not x.stabil and x.dag < idag), '1900-01-01'::date)
                        and d.stabil), 0)::int
      into i_rad_f, i_rad_v;
    if i_rad_f is distinct from i_rad_v then
      msg := format('zeus_dygn_i_rad() ger %s, formeln på vyns rader %s', i_rad_f, i_rad_v);
    elsif not exists (select 1 from zeus_audit where kalla = 'zeus_drift_dygn') then
      msg := 'zeus_audit har ingen rad om stabil drift';
    end if;
  exception when others then msg := sqlerrm;
  end;
  test := '3. läsarna: zeus_dygn_i_rad som formeln på vyns rader, zeus_audit har sin rad';
  ok := msg is null; detalj := coalesce(msg, format('ok (dygn i rad %s)', i_rad_v)); return next;

  -- 4. Planen: dagarna räknas till högst 92 rader (fönstrets 60 och budgetens dagar från månadens början, högst 92; 218:s
  --    generate_series räknades till 1000), zeus_vaxel_log läses högst en gång per arbetsyta (218: en gång per dag och
  --    arbetsyta plus en; en parallell plan ger arbetare + 1), och den beräknade kostnaden är lägre än 218:s (bara EXPLAIN).
  msg := null;
  begin
    execute 'explain (format json) select * from public.zeus_drift_dygn' into plan;
    k_ny := (plan -> 0 -> 'Plan' ->> 'Total Cost')::numeric;
    rader := (select max((x ->> 'Plan Rows')::numeric) from jsonb_path_query(plan, 'strict $.**') x
               where jsonb_typeof(x) = 'object' and x ->> 'Function Name' = 'generate_series');
    execute 'explain (format json) ' || gammal into plan;
    k_gammal := (plan -> 0 -> 'Plan' ->> 'Total Cost')::numeric;
    execute 'explain (analyze, costs off, timing off, summary off, format json) select * from public.zeus_drift_dygn' into plan;
    varv := (select coalesce(sum((x ->> 'Actual Loops')::numeric), 0) from jsonb_path_query(plan, 'strict $.**') x
              where jsonb_typeof(x) = 'object' and x ->> 'Relation Name' = 'zeus_vaxel_log');
    ytor := (select count(*) from zeus_workspaces);
    if rader is null or rader > 92 then
      msg := format('planeraren räknar dagarna till %s rader (högst 92)', coalesce(rader::text, 'inga'));
    elsif varv > greatest(ytor, 1) then
      msg := format('zeus_vaxel_log lästes %s gånger (högst en per arbetsyta, %s)', varv, ytor);
    elsif k_ny >= k_gammal then
      msg := format('beräknad kostnad %s, inte lägre än 218:s %s', k_ny, k_gammal);
    end if;
  exception when others then msg := sqlerrm;
  end;
  test := '4. planen: dagarna räknas till högst 92 rader, zeus_vaxel_log högst en gång per arbetsyta, lägre beräknad kostnad än 218:s';
  ok := msg is null;
  detalj := coalesce(msg, format('ok (dagar %s, zeus_vaxel_log %s varv, kostnad %s mot 218:s %s)', rader, varv, round(k_ny), round(k_gammal)));
  return next;

  -- 5. Ägare, security_invoker och rättigheter som förut: anon läser inte, authenticated och service_role läser.
  msg := null;
  begin
    if not exists (select 1 from pg_class c where c.oid = 'public.zeus_drift_dygn'::regclass and pg_get_userbyid(c.relowner) = 'postgres'
                     and c.reloptions = array['security_invoker=true']
                     and c.relacl::text in ('{postgres=arwdDxt/postgres,authenticated=arwdDxt/postgres,service_role=arwdDxt/postgres}',
                                            '{postgres=arwdDxtm/postgres,authenticated=arwdDxtm/postgres,service_role=arwdDxtm/postgres}')) then
      msg := 'oväntad ägare, ACL eller security_invoker för zeus_drift_dygn';
    elsif has_table_privilege('anon', 'public.zeus_drift_dygn', 'select') then
      msg := 'anon läser zeus_drift_dygn';
    elsif not (has_table_privilege('authenticated', 'public.zeus_drift_dygn', 'select')
               and has_table_privilege('service_role', 'public.zeus_drift_dygn', 'select')) then
      msg := 'authenticated eller service_role läser inte zeus_drift_dygn';
    end if;
  exception when others then msg := sqlerrm;
  end;
  test := '5. ägare, security_invoker och rättigheter som förut (anon läser inte)';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
end $function$;

revoke all on function public.zeus_selftest_drift_dygn_358() from public, anon, authenticated, service_role;
