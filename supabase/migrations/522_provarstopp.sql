-- 522: en del som provaren (514) stoppar behandlas som andra riktiga fel, också av Zeus egen omstart (521).
--
-- Provaren kör den publicerade delen. Hittar den ett fel får ordern utfallet "Provaren: ...". 508, 513, 515 och 521 känner bara
-- igen "Granskaren: Sakfel: ..." och "K1 stoppar ...". Utan 522 skulle ett sådant stopp
--   * aldrig startas om av Zeus, också när felet är nytt för delen,
--   * planeras om i stället för att bli en fråga om ett nytt försök, och
--   * efter ett tidigare sakfel visas för ägaren som det gamla, rättade sakfelet med orden "Inget är mergat", som då är fel.
--
-- Med 522:
--   * "Provaren: ..." är ett fel som inte är rättat, tills provaren har godkänt delen. Får ett senare försök ett annat fel gäller det, och
--     är det i sin tur rättat gäller provarens igen. "Godkänd men ..." (mergen gick inte) rättar inte provarens fel.
--   * Nådde ett senare försök fram till provaren hade granskaren godkänt koden: ett tidigare sakfel är då rättat, också när provet
--     inte gick att göra. Hann provet börja var även K1 godkänd.
--   * 521 räknar provarens fel som nytt en gång per del. Provarens text är fri, så två fel från provaren jämförs inte: de
--     räknas som samma, och då avgör ägaren. En omstart per del gäller som förut.
--   * Ägarens kort säger vem som hittade felet, och att en version är inlagd så snart något försök av delen har mergats.
-- Rökprovets sandlåda omfattas inte, som i 515.
--
-- Tio funktioner från 508, 513, 515 och 521 byts, med md5-kontroll före och efter. Tre nya utan API-roll. Inga tabeller, triggrar,
-- policyer, inställningar eller cron-jobb. Inget startas. provarloop.aktiv läses eller ändras inte; medan den är av
-- finns inga sådana stopp, och allt annat ger samma svar som före 522. Kräver 515 och 521, inte 514. Kör i en transaktion.
-- Återställning: supabase/rollback/522_provarstopp.sql, före en återställning av 521 eller 515. Prov: tests/db/provarstopp_522.sql.

do $sparr522$
begin
  if to_regprocedure('public.zeus_selftest_provarstopp_522()') is not null then
    raise exception '522: redan installerad';
  end if;
end $sparr522$;

-- Hann provaren börja? Då är koden mergad och K1 godkänd (cloud/projektpr.py). Övriga hinder som börjar "Provaren kunde inte starta"
-- anmäls före mergen.
create function public.zeus_provad_522(p_utfall text) returns boolean
language sql immutable set search_path = public, pg_temp as $fn$
  select coalesce(p_utfall ~ '^(Provaren: |Granskningshinder \(365\): Provaren (?!kunde inte starta: (?!Vercel)))', false)
$fn$;
revoke all on function public.zeus_provad_522(text) from public, anon, authenticated, service_role;

-- Vad som redan är inlagt av en stoppad del, i klartext till ägaren. Null när inget försök har mergats.
create function public.zeus_inlagd_522(p_order uuid) returns text
language sql stable security definer set search_path = public, pg_temp as $fn$
  select case when count(*) = 0 then null
              when max(x.utfall) filter (where x.utfall like 'Provaren: %') is null
                then 'En version av delen är redan inlagd, men den är inte provad.'
              when zeus_sakfel_kvar_508(p_order) like 'Provaren: %'
                then 'Koden är redan inlagd, så felet kan finnas på den publika sidan.'
              else 'En tidigare version är redan inlagd och har ett fel som provaren fann: '
                   || left(regexp_replace((array_agg(zeus_stoppfel_515(x.utfall) order by x.forsok desc) filter (where x.utfall like 'Provaren: %'))[1], '\s+', ' ', 'g'), 200) end
    from zeus_byggorder o join zeus_byggorder x on x.plan_id = o.plan_id and x.del_nr = o.del_nr and x.forsok <= o.forsok
   where o.id = p_order and zeus_provad_522(x.utfall)
$fn$;
revoke all on function public.zeus_inlagd_522(uuid) from public, anon, authenticated, service_role;

do $byt522$
declare
  r record;
  k text;
begin
  for r in select * from (values
    -- Det senaste felet som inte är rättat. Provarens fel gäller tills ett nyare fel tar över; är det nyare rättat gäller provarens igen.
    ('public.zeus_sakfel_kvar_508(uuid)', '61ea95cd986ebe4530dca7860de4b62c', 'b015ba57f2614d144d1a555ddd470c0f', array[
      $a$  select case when x.utfall like 'K1 stoppar %'$a$,
      $b$  -- 522: svaret är det senaste felet efter provarens senaste, annars provarens. Provaren kommer sist, så nådde ett senare försök dit
  -- är sakfelet rättat, och K1:s fel om provet hann börja. Rökprovets sandlåda omfattas inte.
  select coalesce((
  select case when x.utfall like 'K1 stoppar %'$b$,
      $a$    from zeus_byggorder o join zeus_byggorder x on x.plan_id = o.plan_id and x.del_nr = o.del_nr and x.forsok <= o.forsok
   where o.id = p_order
     and ($a$,
      $b$    from zeus_byggorder x
   where x.plan_id = o.plan_id and x.del_nr = o.del_nr and x.forsok <= o.forsok and x.forsok > coalesce(p.forsok, -1)
     and not exists (select 1 from zeus_byggorder y where y.plan_id = x.plan_id and y.del_nr = x.del_nr
                       and y.forsok > x.forsok and y.forsok <= o.forsok
                       and (x.utfall like 'Granskaren: Sakfel: %' and y.utfall like 'Granskningshinder (365): Provaren %'
                            or x.utfall like 'K1 stoppar %' and zeus_provad_522(y.utfall)))
     and ($b$,
      $a$   order by x.forsok desc limit 1
$a$,
      $b$   order by x.forsok desc limit 1), case when o.project_id is distinct from zeus_rokprov_projekt() then p.utfall end)
    from zeus_byggorder o left join lateral (
      select z.forsok, z.utfall from zeus_byggorder z
       where z.plan_id = o.plan_id and z.del_nr = o.del_nr and z.forsok <= o.forsok and z.utfall like 'Provaren: %'
       order by z.forsok desc limit 1) p on true
   where o.id = p_order
$b$]),
    -- Frågan till ägaren, eller ärendet när den inte går att ställa.
    ('public.zeus_sakfel_till_agaren_508()', '3f8ecf23fbfaf8f1b40c6112d0773b58', '33942964b6ef09fb560053d2f4174109', array[
      $a$      || 'Inget är mergat; du avgör hur delen går vidare.'$a$,
      $b$      || coalesce(zeus_inlagd_522(o.id) || ' Du', 'Inget är mergat; du') || ' avgör hur delen går vidare.'$b$,
      $a$then 'Publiceringskontrollen' else 'Sakfel' end$a$,
      $b$then 'Publiceringskontrollen' when v_sakfel like 'Provaren: %' then 'Provaren' else 'Sakfel' end$b$]),
    ('public.zeus_omstart_text_513(uuid)', 'c6770458e0c358d9bf28db8b8ff7a312', '6317fda6a3c26d10e0718bb1255f8306', array[
      $a$ then ' på sidorna' else ' i koden' end$a$,
      $b$ then ' på sidorna' when f.fel like 'Provaren: %' then ' i den färdiga produkten' else ' i koden' end$b$,
      $a$, och Zeus egna försök är slut. Inget av koden är inlagt.' || E'\n'$a$,
      $b$, och Zeus egna försök är slut. ' || coalesce(zeus_inlagd_522(o.id), 'Inget av koden är inlagt.') || E'\n'$b$]),
    ('public.zeus_omstart_hinder_513(uuid)', '4c3cad21a9a023a98b466701b37940d3', '2c60558da204925f308d491cf2e04447', array[
      $a$från granskaren eller publiceringskontrollen.$a$, $b$från granskaren, publiceringskontrollen eller provaren.$b$]),
    -- Byggarens uppdrag efter ägarens ja.
    ('public.zeus_omstart_mal_513(text,text,text,text)', 'a12f28a0d843ee79d9fbf606f758cfdf', 'c5246a97d9882d837ebd58ec0414f4bd', array[
      $a$'Publiceringskontrollens fel: ' else$a$,
      $b$'Publiceringskontrollens fel: ' when p_sakfel like 'Provaren: %' then 'Provarens fel i den färdiga produkten: ' else$b$,
      $a$'^Granskaren: Sakfel: '$a$, $b$'^(Granskaren: Sakfel|Provaren): '$b$]),
    ('public.zeus_omstart_senast_513(text)', '11bb55d0344a236c78be069883a3ead5', 'fd19ac65e0d9c496c994d66f4fc61d00', array[
      $a$K1 stoppar[^.:]*)$a$, $b$K1 stoppar[^.:]*|Provaren)$b$]),
    ('public.zeus_stoppkalla_515(text)', '3fa3ecb43db70259918092ed8c84ded1', '9278b8e21aad6409b7e415040591d0ac', array[
      $a$then 'Publiceringskontrollen' else$a$, $b$then 'Publiceringskontrollen' when p_fel like 'Provaren: %' then 'Provaren' else$b$]),
    ('public.zeus_stoppfel_515(text)', '12b431afcb4a857fd6b52f6625d53313', '2ccdc79c793ee3024e7f3e4bf670c9f5', array[
      $a$'^Granskaren: Sakfel: '$a$, $b$'^(Granskaren: Sakfel|Provaren): '$b$]),
    -- Zeus egen omstart: provarens fel är nytt en gång per del.
    ('public.zeus_felpunkter_521(text)', 'c16d034ed72f7a60d628986336e9316c', 'be2a464d23ea3bba5366c9d3e8fd1ca4', array[
      $a$  elsif coalesce(p_utfall, '') not like$a$,
      $b$  elsif p_utfall like 'Provaren: %' then
    return array['Provaren'];  -- 522: fri text, så två fel från provaren räknas som samma
  elsif coalesce(p_utfall, '') not like$b$]),
    ('public.zeus_sjalvstart_skal_521(uuid)', 'f81cacac049b5b976ca98c6021944e57', '881bb854e6354a8199b4bcd3043b742f', array[
      $a$ or x.utfall like 'Granskaren: Sakfel: %')$a$, $b$ or x.utfall like 'Granskaren: Sakfel: %' or x.utfall like 'Provaren: %')$b$])
    ) v(fn, fore, efter, byten) loop
    if to_regprocedure(r.fn) is null or md5(pg_get_functiondef(to_regprocedure(r.fn))) <> r.fore then
      raise exception '522: oväntad version av %', r.fn;
    end if;
    k := pg_get_functiondef(to_regprocedure(r.fn));
    for i in 1..cardinality(r.byten) by 2 loop
      k := replace(k, r.byten[i], r.byten[i + 1]);
    end loop;
    execute k;
    if md5(pg_get_functiondef(to_regprocedure(r.fn))) <> r.efter then
      raise exception '522: fick inte den förväntade versionen av %', r.fn;
    end if;
    execute format('revoke all on function %s from public, anon, authenticated, service_role', r.fn);
  end loop;
end $byt522$;

create function public.zeus_selftest_provarstopp_522() returns table(test text, ok boolean, detalj text)
language plpgsql set search_path = public, pg_temp as $prov522$
declare
  p text := 'Provaren: Bokningen sparas två gånger. Gjorde: klicka "Boka". | Sidan slutar svara.';
begin
  return query select '1. Ingen API-roll får funktionerna',
    not exists (select 1 from pg_proc f cross join unnest(array['anon', 'authenticated', 'service_role']) r
                 where f.pronamespace = 'public'::regnamespace
                   and (f.proname ~ '_(513|515|521|522)$' or f.proname in ('zeus_sakfel_kvar_508', 'zeus_sakfel_till_agaren_508'))
                   and has_function_privilege(r, f.oid, 'execute')), null::text;
  return query select '2. Provarens fel är en egen punkt, och de andra är som förut',
    zeus_felpunkter_521(p) = array['Provaren'] and zeus_felpunkter_521('K1 stoppar publicering. målytor') = array['K1 målytor']
      and zeus_felpunkter_521('Granskaren: Sakfel: a.js: fel') = array['a.js']
      and zeus_felpunkter_521('Granskningshinder (365): Provaren kunde inte starta') is null, zeus_felpunkter_521(p)::text;
  return query select '3. Ägaren och byggaren får veta vem som fann felet',
    zeus_stoppkalla_515(p) = 'Provaren' and zeus_stoppfel_515(p) like 'Bokningen sparas%svara.' and zeus_omstart_senast_513(p) is null
      and zeus_omstart_mal_513('Bygg.', p, null, null) like E'Bygg.\n\n%Provarens fel i den färdiga produkten: Bokningen sparas%svara.\nRätta det%'
      and zeus_stoppkalla_515('Granskaren: Sakfel: x') = 'Granskaren', zeus_stoppfel_515(p);
end $prov522$;
revoke all on function public.zeus_selftest_provarstopp_522() from public, anon, authenticated, service_role;

do $slut522$
declare r record;
begin
  for r in select * from public.zeus_selftest_provarstopp_522() union all select * from public.zeus_selftest_sjalvstart_521()
           union all select * from public.zeus_selftest_omstart_513() union all select * from public.zeus_selftest_omstart_k1_515()
           union all select * from public.zeus_selftest_granskningens_utfall_508() loop
    if r.ok is not true then
      raise exception '522: självtestet faller: % (%)', r.test, coalesce(r.detalj, '');
    end if;
  end loop;
end $slut522$;
