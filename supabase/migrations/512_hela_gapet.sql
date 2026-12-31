-- 512: planeraren ser alltid hela gapet, även när målprofilen är lång.
-- Felet: zeus_projekt_kontext_text klipper projektets underlag vid ett tak (2200 tecken i planeringen, 1500 i en
-- byggorder), och gapet står sist. En lång målprofil trycker ut det. Planeraren ska då ange gap_steg utan att se
-- stegen, gissar efter Zeus Action Plan och nekas ("bygger ett steg som är ägarens"). Efter två nekanden står
-- projektet still (356). Sett i drift 2026-12-25 i två planeringar i rad.
--
-- 512 klipper bara texten före gapet och lägger gapet helt efter. Ryms allt under taket är texten ordagrant som förut,
-- och ett tak under 1500 (stoppvaktens fråga till ägaren) fungerar som förut. Källan byts med md5-kontroll före och
-- efter. Inga tabeller, rader, triggrar, jobb eller gränser ändras, och ingen spärr lättas.
-- Återställning i en transaktion: supabase/rollback/512_hela_gapet.sql. Prov: zeus_selftest_hela_gapet_512 (5 delar)
-- och tests/db/hela_gapet_512.sql.

create function public.zeus_kontext_klipp_512(p_huvud text, p_gap text, p_max integer)
returns text language sql immutable set search_path = public, pg_temp as $klipp512$
  -- Ryms allt, eller är platsen kort (stoppvaktens fråga till ägaren har 1200 tecken), är texten som före 512.
  select case
    when length(p_huvud || p_gap) <= greatest(p_max, 200) or coalesce(p_max, 0) < 1500 then
      left(p_huvud || p_gap, greatest(p_max, 200))
    else
      left(p_huvud, p_max) || E'\n[avkortat]\n'
      || E'gap_steg är numret i gapet här nedanför, inte numret i Zeus Action Plan. Steg märkta ägarens steg byggs inte.\n'
      || p_gap
  end
$klipp512$;
revoke all on function public.zeus_kontext_klipp_512(text, text, integer) from public, anon, authenticated, service_role;

do $byt512$
declare
  k text := pg_get_functiondef('public.zeus_projekt_kontext_text(uuid,integer)'::regprocedure);
begin
  if md5(k) <> '34a5ae06fc3d5cec0dbe9dc13251b07b' then
    raise exception '512: oväntad version av zeus_projekt_kontext_text';
  end if;
  k := replace(k, $a1$  select left(
       case when$a1$,
    $b1$  select zeus_kontext_klipp_512(
       case when$b1$);
  k := replace(k, $a2$    || E'Gapet (as-is → future state):\n'
    || coalesce((select$a2$,
    $b2$    , E'Gapet (as-is → future state):\n'
    || coalesce((select$b2$);
  k := replace(k, $a3$s), ''), greatest(p_max, 200))$a3$,
    $b3$s), ''), p_max)$b3$);
  execute k;
  if md5(pg_get_functiondef('public.zeus_projekt_kontext_text(uuid,integer)'::regprocedure)) <> '699338de31a76e79ecd12746ba3db20a' then
    raise exception '512: fick inte den förväntade versionen av zeus_projekt_kontext_text';
  end if;
end $byt512$;

create function public.zeus_selftest_hela_gapet_512()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $prov512$
declare
  h text := repeat('h', 3000);
  g text := repeat('g', 1200);
  x text;
  fel int;
begin
  return query select '1. Text som ryms är ordagrant som förut',
    zeus_kontext_klipp_512('huvud ', 'gap', 2200) = 'huvud gap'
      and zeus_kontext_klipp_512(left(h, 1000), g, 2200) = left(h, 1000) || g, 'ok';
  x := zeus_kontext_klipp_512(h, g, 2200);
  return query select '2. Ett långt huvud klipps men gapet är helt',
    left(x, 2200) = left(h, 2200) and right(x, 1200) = g and strpos(x, 'gap_steg är numret i gapet') > 0
      and length(x) < 2200 + 1200 + 200, length(x)::text;
  return query select '3. Korta tak är som förut',
    zeus_kontext_klipp_512(h, g, 1200) = left(h, 1200) and zeus_kontext_klipp_512(h, g, 10) = left(h, 200), 'ok';
  -- Alla verkliga projekt med baslinje: varje gapsteg finns ordagrant i planeringens underlag.
  select count(*) into fel
    from zeus_projekt_forstaelse f
    cross join lateral zeus_startprofil_332(f.project_id) m
    cross join lateral jsonb_array_elements(m.gap) s
   where m.status in ('gallande', 'utkast') and s ->> 'steg' is not null and s ->> 'flyttar' is not null
     and s ->> 'utfall' is not null
     and strpos(coalesce(zeus_projekt_kontext_text(f.project_id, 2200), ''), (s ->> 'nr') || '. ' || (s ->> 'steg')) = 0;
  return query select '4. Varje gapsteg står i planeringens underlag', fel = 0, fel::text;
  return query select '5. Rättigheterna är oförändrade',
    has_function_privilege('service_role', 'public.zeus_projekt_kontext_text(uuid,integer)', 'execute')
      and not has_function_privilege('anon', 'public.zeus_projekt_kontext_text(uuid,integer)', 'execute')
      and not has_function_privilege('authenticated', 'public.zeus_projekt_kontext_text(uuid,integer)', 'execute')
      and not has_function_privilege('service_role', 'public.zeus_kontext_klipp_512(text,text,integer)', 'execute')
      and not has_function_privilege('service_role', 'public.zeus_selftest_hela_gapet_512()', 'execute'), 'ok';
end $prov512$;
revoke all on function public.zeus_selftest_hela_gapet_512() from public, anon, authenticated, service_role;
