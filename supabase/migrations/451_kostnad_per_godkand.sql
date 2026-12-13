-- 451: kostnad per godkänt resultat som ett tal (H6 i docs/zeus/HARNESS-PLAN.md; Tobias 2026-12-10 "Ja, i planens
-- ordning" och 2026-12-13 "Kör"). Projektinstruktionens mål är AI via Växeln "till lägsta kostnad per godkänt
-- resultat", men talet fanns inte. Den här vyn ger det per vecka och projekt, uppdelat på planering, bygge och
-- granskning, och visar hur stor del av indatat som inte kom från leverantörens cache.
--
-- 451 gör, och inget annat:
--   1. zeus_kostnad_del_451(boolean, text) (immutable): vilken del ett anrop i Växeln hör till. Planeringsuppdraget
--      (zeus_byggplaner.foreslagen_av_task) är planering; i en byggorders uppdrag är klassen granska granskning och
--      allt annat (koda-liten, koda-stor, klassa, kravprovets skribent) bygge.
--   2. Vyn zeus_kostnad_per_godkand_vecka (security_invoker, bara ägaren läser genom RLS på tabellerna under): de
--      senaste 8 veckorna i svensk tid, en rad per vecka och projekt och en rad per vecka för alla projekt
--      (project_id null). Kostnaden är Växelns kostnad (zeus_vaxel_log.kostnad_sek, utom hoppade anrop) veckan då
--      anropet gjordes, för byggordrarnas och byggplanernas uppdrag, oavsett om ordern sedan godkändes eller stoppades.
--      Godkända är byggordrar med status godkand, veckan för uppdaterad_at. kr_per_godkand = kr_totalt / godkanda,
--      tomt när inga godkändes. cachemiss_procent = andelen indatatokens som inte lästes från cachen
--      (tokens_in innehåller cache_las_tokens enligt 129), tomt utan indata.
--   3. zeus_selftest_kostnad_451() (5 delar, skriver inget).
-- Utanför vyn: rolluppdrag (pm, QA, support, förslagspanelen), idé- och baslinjeuppdrag och planeringsförsök som inte
-- gav någon byggplan. De har ingen byggorder eller plan att räknas mot.
-- Inga ersatta funktioner, inga tabeller, triggrar, inställningar eller cron-jobb, ingen driftdata ändras.
-- Kostnad: ingen (inga modellanrop). Kräver 185 (zeus_byggorder, zeus_byggplaner) och 129 (cache_las_tokens).
-- Självtest: select * from zeus_selftest_kostnad_451(); väntat 5/5.
-- Prov: tests/db/kostnad_451.sql (räknade värden på egna rader, i nummerloopen), tests/test_migration_451.py.
-- Återställning: supabase/rollback/451_kostnad_per_godkand.sql.

-- ================================================================ kontroll överst, innan något ändras
do $kontroll451$
begin
  if to_regprocedure('public.zeus_selftest_kostnad_451()') is not null
     or to_regclass('public.zeus_kostnad_per_godkand_vecka') is not null
     or to_regprocedure('public.zeus_kostnad_del_451(boolean,text)') is not null then
    raise exception '451: redan installerad; ingenting ändrat.';
  end if;
  if to_regclass('public.zeus_byggorder') is null or to_regclass('public.zeus_byggplaner') is null
     or to_regclass('public.zeus_vaxel_log') is null or to_regclass('public.board_projects') is null
     or not exists (select 1 from information_schema.columns
                     where table_schema = 'public' and table_name = 'zeus_vaxel_log' and column_name = 'cache_las_tokens')
     or not exists (select 1 from information_schema.columns
                     where table_schema = 'public' and table_name = 'zeus_byggplaner'
                       and column_name = 'foreslagen_av_task') then
    raise exception '451 kräver 185 (zeus_byggorder, zeus_byggplaner med foreslagen_av_task) och 129 (cache_las_tokens). Ingenting ändrat.';
  end if;
end $kontroll451$;

-- ================================================================ 1. delen
create function public.zeus_kostnad_del_451(p_planering boolean, p_klass text)
returns text
language sql
immutable
set search_path = public, pg_temp
as $fn$
  select case when p_planering then 'planering' when p_klass = 'granska' then 'granskning' else 'bygge' end
$fn$;
comment on function public.zeus_kostnad_del_451(boolean, text) is '451: planering för byggplanens uppdrag; i en byggorders uppdrag granskning för klassen granska och bygge för allt annat.';
revoke all on function public.zeus_kostnad_del_451(boolean, text) from public, anon, authenticated, service_role;
grant execute on function public.zeus_kostnad_del_451(boolean, text) to authenticated, service_role;

-- ================================================================ 2. vyn
create view public.zeus_kostnad_per_godkand_vecka with (security_invoker = true) as
with grans as (
  select fran, (fran::timestamp at time zone 'Europe/Stockholm') as fran_ts
    from (select (date_trunc('week', now() at time zone 'Europe/Stockholm'))::date - 49 as fran) g
), veckor as (
  select g.fran + 7 * i.n as vecka from grans g cross join generate_series(0, 7) i(n)
), uppdrag as (
  -- Ett uppdrag hör till en byggorder eller till en byggplan; finns båda räknas det som bygge.
  select distinct on (u.task_id) u.task_id, u.project_id, u.planering
    from (select o.task_id, o.project_id, false as planering
            from public.zeus_byggorder o where o.task_id is not null
          union all
          select p.foreslagen_av_task, p.project_id, true
            from public.zeus_byggplaner p where p.foreslagen_av_task is not null) u
   order by u.task_id, u.planering
), rader as materialized (
  select u.project_id,
         (date_trunc('week', v.created_at at time zone 'Europe/Stockholm'))::date as vecka,
         public.zeus_kostnad_del_451(u.planering, v.klass) as del,
         coalesce(v.kostnad_sek, 0) as kr,
         coalesce(v.tokens_in, 0) as tokens_in,
         least(coalesce(v.cache_las_tokens, 0), coalesce(v.tokens_in, 0)) as cache_las,
         0 as godkand
    from public.zeus_vaxel_log v
    join uppdrag u on u.task_id = v.task_id
    cross join grans g
   where v.created_at >= g.fran_ts and v.status is distinct from 'hoppad' and u.project_id is not null
  union all
  select o.project_id, (date_trunc('week', o.uppdaterad_at at time zone 'Europe/Stockholm'))::date, null, 0, 0, 0, 1
    from public.zeus_byggorder o cross join grans g
   where o.status = 'godkand' and o.uppdaterad_at >= g.fran_ts and o.project_id is not null
), summor as (
  select r.vecka, r.project_id, grouping(r.project_id) = 1 as alla,
         sum(r.godkand)::int as godkanda,
         round(coalesce(sum(r.kr) filter (where r.del = 'planering'), 0), 2) as kr_planering,
         round(coalesce(sum(r.kr) filter (where r.del = 'bygge'), 0), 2) as kr_bygge,
         round(coalesce(sum(r.kr) filter (where r.del = 'granskning'), 0), 2) as kr_granskning,
         sum(r.kr) as kr,
         sum(r.tokens_in) as tokens_in,
         sum(r.cache_las) as cache_las
    from rader r
   group by grouping sets ((r.vecka, r.project_id), (r.vecka))
)
select v.vecka,
       s.project_id,
       case when s.alla is false then b.name end as projekt,
       coalesce(s.godkanda, 0) as godkanda,
       coalesce(s.kr_planering, 0) as kr_planering,
       coalesce(s.kr_bygge, 0) as kr_bygge,
       coalesce(s.kr_granskning, 0) as kr_granskning,
       round(coalesce(s.kr, 0), 2) as kr_totalt,
       case when s.godkanda > 0 then round(s.kr / s.godkanda, 2) end as kr_per_godkand,
       case when s.tokens_in > 0 then round(100.0 * (s.tokens_in - s.cache_las) / s.tokens_in, 1) end
         as cachemiss_procent
  from veckor v
  left join summor s on s.vecka = v.vecka
  left join public.board_projects b on b.id = s.project_id
 where s.vecka is null or s.alla or s.project_id is not null
 order by v.vecka, s.alla desc nulls first, b.name, s.project_id;
comment on view public.zeus_kostnad_per_godkand_vecka is '451 (H6): Växelns kostnad per godkänd byggorder, per vecka i svensk tid (8 veckor) och projekt; project_id null = alla projekt. Kostnaden räknas veckan då anropet gjordes, för byggordrarnas och byggplanernas uppdrag (planering, bygge, granskning), också för ordrar som stoppades. Godkända = byggordrar med status godkand, veckan för uppdaterad_at. cachemiss_procent = andelen indatatokens som inte lästes från cachen. Utanför: rolluppdrag, idé- och baslinjeuppdrag och planeringsförsök utan plan. RLS på tabellerna under: bara ägaren läser.';
revoke all on public.zeus_kostnad_per_godkand_vecka from public, anon, authenticated, service_role;
grant select on public.zeus_kostnad_per_godkand_vecka to authenticated;

-- ================================================================ 3. självtestet
create function public.zeus_selftest_kostnad_451()
returns table (test text, ok boolean, detalj text)
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $fn$
declare
  r record;
begin
  test := 'vyn är security_invoker; anon får inte läsa vyn eller köra delen, authenticated läser';
  ok := coalesce((select 'security_invoker=true' = any (c.reloptions) from pg_class c
                   where c.oid = 'public.zeus_kostnad_per_godkand_vecka'::regclass), false)
        and not has_table_privilege('anon', 'public.zeus_kostnad_per_godkand_vecka', 'select')
        and not has_function_privilege('anon', 'public.zeus_kostnad_del_451(boolean,text)', 'execute')
        and has_table_privilege('authenticated', 'public.zeus_kostnad_per_godkand_vecka', 'select')
        and not has_table_privilege('authenticated', 'public.zeus_kostnad_per_godkand_vecka', 'insert');
  detalj := ''; return next;

  test := 'delen: plan = planering, granska = granskning, annat och okänt = bygge';
  ok := zeus_kostnad_del_451(true, 'granska') = 'planering'
        and zeus_kostnad_del_451(true, 'koda-stor') = 'planering'
        and zeus_kostnad_del_451(false, 'granska') = 'granskning'
        and zeus_kostnad_del_451(false, 'koda-liten') = 'bygge'
        and zeus_kostnad_del_451(false, 'klassa') = 'bygge'
        and zeus_kostnad_del_451(false, null) = 'bygge';
  detalj := ''; return next;

  test := 'vyn ger 8 veckor med en rad för alla projekt i varje vecka';
  select count(distinct k.vecka) as veckor, count(*) filter (where k.project_id is null) as alla
    into r from zeus_kostnad_per_godkand_vecka k;
  ok := r.veckor = 8 and r.alla = 8;
  detalj := r.veckor || ' veckor, ' || r.alla || ' rader för alla'; return next;

  test := 'raden för alla = summan av projekten, och totalen = planering + bygge + granskning';
  select count(*) as fel into r
    from (select k.vecka,
                 max(k.godkanda) filter (where k.project_id is null) as g_alla,
                 coalesce(sum(k.godkanda) filter (where k.project_id is not null), 0) as g_proj,
                 max(k.kr_totalt) filter (where k.project_id is null) as kr_alla,
                 coalesce(sum(k.kr_totalt) filter (where k.project_id is not null), 0) as kr_proj
            from zeus_kostnad_per_godkand_vecka k group by k.vecka) x
   where x.g_alla <> x.g_proj or abs(x.kr_alla - x.kr_proj) > 0.01 * (1 + (select count(*) from board_projects));
  ok := r.fel = 0
        and not exists (select 1 from zeus_kostnad_per_godkand_vecka k
                         where abs(k.kr_totalt - (k.kr_planering + k.kr_bygge + k.kr_granskning)) > 0.02);
  detalj := r.fel || ' veckor stämmer inte'; return next;

  test := 'kr per godkänd bara med godkända; cachemissen mellan 0 och 100';
  ok := not exists (select 1 from zeus_kostnad_per_godkand_vecka k
                     where (k.godkanda = 0) <> (k.kr_per_godkand is null)
                        or (k.godkanda > 0 and abs(k.kr_per_godkand * k.godkanda - k.kr_totalt) > 0.01 * k.godkanda + 0.01)
                        or k.cachemiss_procent < 0 or k.cachemiss_procent > 100);
  detalj := ''; return next;
end
$fn$;
revoke all on function public.zeus_selftest_kostnad_451() from public, anon, authenticated, service_role;

-- ================================================================ kontroll efteråt
do $efter451$
declare
  st record;
begin
  select count(*) filter (where s.ok is true) as gron, count(*) as alla,
         string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true) as roda
    into st from public.zeus_selftest_kostnad_451() s;
  if st.alla <> 5 or st.gron <> 5 then
    raise exception '451: självtestet är inte 5/5 (%/%): %', st.gron, st.alla, coalesce(st.roda, '');
  end if;
end $efter451$;
