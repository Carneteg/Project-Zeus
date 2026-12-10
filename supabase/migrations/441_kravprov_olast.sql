-- 441: väg ut för ett felaktigt låst kravprov (435), före kravprov.aktiv = true (Tobias 2026-12-10 "Då gör vi det!
-- Följ din rekommendation": slå på kravprov 435 och sedan flödesprov 437, en spärr i taget; plan docs/zeus/KRAVPROV.md).
--
-- Varför: byggaren får aldrig ändra proven i tests/krav/ (435). Är ett prov fel stoppar det samma del vid varje försök,
-- och det finns ingen väg ut (KRAVPROV.md, "Före kravprov.aktiv = true"). 441 räknar kravprovsstoppen per krav i
-- samma del (samma plan och delnummer). Har ett krav i ordern inte gått igenom vid två stopp låses provet upp: molnet låter
-- en annan familj än byggaren skriva om det, och det stoppar inte ordern (utfallet står kvar i historiken).
--
-- 441 gör, och inget annat:
--   1. zeus_kravprov_olasta_regel_441(texter) (immutable, sql): de krav (K1..K5) som i minst två av grindens
--      stopptexter (zeus_kravprov_grind_435) står som "orderns krav går inte igenom". Ett krav som gick igenom före
--      bygget men inte efter räknas inte (då är provet troligen rätt), inte heller andra stopp som "byggaren ändrade
--      låsta prov".
--   2. zeus_kravprov_olasta_441(order) (stable, security definer, bara service_role): regeln på sammanfattningarna i
--      zeus_forsok för de misslyckade försöken (fel, stoppad) i orderns del. Molnet sparar grindens text som försökets
--      sammanfattning (cloud/projektpr.py, samma PR). En okänd order ger [].
--   3. zeus_selftest_kravprov_olast_441(): sex prov utan data; skriver ingenting.
-- Inga nya tabeller, kolumner, triggrar, RLS-policyer, inställningar, ägarkort eller cron-jobb. Ingen funktion ersätts.
-- Nya rättigheter: execute på zeus_kravprov_olasta_441(uuid) för service_role (som 435:s zeus_kravprov_order_435).
-- Självtest: select * from zeus_selftest_kravprov_olast_441();
-- Återställning: supabase/rollback/441_kravprov_olast.sql. Prov: tests/test_migration_441.py, cloud/test_kravprov.py.

-- ================================================================ kontroll överst, innan något ändras
do $kontroll441$
begin
  if to_regprocedure('public.zeus_selftest_kravprov_olast_441()') is not null then
    raise exception '441: redan installerad; ingenting ändrat.';
  end if;
  if to_regclass('public.zeus_forsok') is null or to_regclass('public.zeus_byggorder') is null
     or to_regprocedure('public.zeus_kravprov_grind_435(jsonb,jsonb,jsonb)') is null then
    raise exception '441 kräver zeus_forsok, zeus_byggorder och 435. Ingenting ändrat.';
  end if;
end $kontroll441$;

-- ================================================================ 1. regeln
create function public.zeus_kravprov_olasta_regel_441(p_texter text[])
returns jsonb
language sql
immutable
set search_path = public, pg_temp
as $fn$
  -- 441: bara grindens krav som inte går igenom (435), läst före "; gick igenom före bygget" och "Kraven i tests/krav/";
  -- varje text räknas en gång per krav.
  select coalesce(jsonb_agg(k.id order by k.id), '[]'::jsonb)
    from (select m[1] as id
            from unnest(coalesce(p_texter, '{}'::text[])) with ordinality t(text, n)
                 cross join lateral regexp_matches(split_part(split_part(t.text, '. Kraven i tests/krav/', 1), '; gick igenom före bygget', 1),
                                              '\m(K[1-5])\M', 'g') m
           where t.text like 'kravprov: orderns krav går inte igenom: %'
           group by m[1]
          having count(distinct t.n) >= 2) k
$fn$;
revoke all on function public.zeus_kravprov_olasta_regel_441(text[]) from public, anon, authenticated, service_role;

-- ================================================================ 2. molnets uppslag
create function public.zeus_kravprov_olasta_441(p_order uuid)
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $fn$
  -- 441: alla försök i orderns del (samma plan och delnummer), även tidigare ordrar för delen.
  select zeus_kravprov_olasta_regel_441(array_agg(f.sammanfattning order by f.id))
    from zeus_byggorder o
    join zeus_byggorder x on x.plan_id = o.plan_id and x.del_nr = o.del_nr
    join zeus_forsok f on f.order_id = x.id
   where o.id = p_order and f.resultat in ('fel', 'stoppad') and f.sammanfattning like 'kravprov: %'
$fn$;
revoke all on function public.zeus_kravprov_olasta_441(uuid) from public, anon, authenticated, service_role;
grant execute on function public.zeus_kravprov_olasta_441(uuid) to service_role;

-- ================================================================ 3. självtestet
create function public.zeus_selftest_kravprov_olast_441()
returns table (test text, ok boolean, detalj text)
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $fn$
declare
  rod1 constant text := 'kravprov: orderns krav går inte igenom: K1, K3. Kraven i tests/krav/ är låsta; ändra koden, inte proven.';
  rod2 constant text := 'kravprov: orderns krav går inte igenom: K1; gick igenom före bygget men inte efter: K2. Kraven i tests/krav/ är låsta; ändra koden, inte proven.';
  tapp constant text := 'kravprov: gick igenom före bygget men inte efter: K2. Kraven i tests/krav/ är låsta; ändra koden, inte proven.';
  r jsonb;
begin
  -- Proven skriver ingenting: regeln prövas direkt, uppslaget med en order som inte finns.
  r := zeus_kravprov_olasta_regel_441(array[rod1, rod2]);
  test := 'ett krav i två stopp låses upp, ett krav i ett stopp gör det inte';
  ok := r = '["K1"]'::jsonb; detalj := coalesce(r::text, 'null'); return next;
  r := zeus_kravprov_olasta_regel_441(array[rod2, tapp, rod1]);
  test := 'ett krav som gick igenom före bygget men inte efter räknas inte';
  ok := r = '["K1"]'::jsonb; detalj := coalesce(r::text, 'null'); return next;
  r := zeus_kravprov_olasta_regel_441(array[rod1, rod1 || ' K4 K4']);
  test := 'ett krav räknas en gång per stopp, och text efter "Kraven i tests/krav/" räknas inte';
  ok := r = '["K1", "K3"]'::jsonb; detalj := coalesce(r::text, 'null'); return next;
  r := zeus_kravprov_olasta_regel_441(array['kravprov: byggaren ändrade låsta prov: tests/krav/K1.krav.mjs',
                                            'kravprov: byggaren ändrade låsta prov: tests/krav/K1.krav.mjs',
                                            'Bygget stoppades: K1', 'kravprov: skribenten gav inte ett giltigt prov för varje krav (K1)',
                                            'kravprov: skribenten gav inte ett giltigt prov för varje krav (K1)']);
  test := 'andra stopp (låsta prov ändrade, skribentfel, annat) räknas inte';
  ok := r = '[]'::jsonb; detalj := coalesce(r::text, 'null'); return next;
  test := 'inga texter eller null ger []; K6 och K10 räknas inte';
  ok := zeus_kravprov_olasta_regel_441(null) = '[]'::jsonb and zeus_kravprov_olasta_regel_441('{}') = '[]'::jsonb
        and zeus_kravprov_olasta_regel_441(array['kravprov: orderns krav går inte igenom: K6, K10.',
                                                 'kravprov: orderns krav går inte igenom: K6, K10.']) = '[]'::jsonb;
  detalj := ''; return next;
  test := 'en order som inte finns ger []';
  r := zeus_kravprov_olasta_441(gen_random_uuid());
  ok := r = '[]'::jsonb; detalj := coalesce(r::text, 'null'); return next;
end
$fn$;
revoke all on function public.zeus_selftest_kravprov_olast_441() from public, anon, authenticated, service_role;

-- ================================================================ kontroll efteråt
do $efter441$
declare
  st record;
begin
  select count(*) filter (where s.ok is true) as gron, count(*) as alla,
         string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true) as roda
    into st from public.zeus_selftest_kravprov_olast_441() s;
  if st.alla <> 6 or st.gron <> 6 then
    raise exception '441: självtestet är inte 6/6 (%/%): %', st.gron, st.alla, coalesce(st.roda, '');
  end if;
end $efter441$;
