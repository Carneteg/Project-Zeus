-- 489 i X7:s driftlika bas (installerad efter 466 och 485 enligt x7_lage.py). Allt rullas tillbaka.
-- Prövar 489:s självtest, att de självtester som rör planeringsmålet och zeus_nasta_plan_lagg inte får något nytt
-- underkänt prov när flodesprov.aktiv slås på (367 läser tillbaka målet; granskningen av 2bb93d2a), att 409:s och
-- 439:s självtester är gröna med de flyttade kontrollsummorna, och att återställningen (två gånger) ger exakt
-- källorna före 489 och att 489 går att installera igen.
begin;
create temp table prov489(sjalvtest text, lage text, fel text[], antal int) on commit drop;
do $$
declare fel text; s text; f text[]; n int; l text;
begin
  if to_regprocedure('public.zeus_selftest_flodesprov_planerare_489()') is null then
    raise exception '489 installerades inte i X7';
  end if;
  select string_agg(test, ', ') filter (where ok is not true) into fel from zeus_selftest_flodesprov_planerare_489();
  if fel is not null or (select count(*) from zeus_selftest_flodesprov_planerare_489()) <> 6 then
    raise exception '489 föll: %', fel;
  end if;
  foreach l in array array['av', 'på'] loop
    update zeus_installningar set varde = to_jsonb(l = 'på') where nyckel = 'flodesprov.aktiv';
    if zeus_installning('flodesprov.aktiv') is distinct from to_jsonb(l = 'på') then
      raise exception '489: kunde inte sätta flodesprov.aktiv %', l;
    end if;
    foreach s in array array['stoppad_omplanering_367', 'omplanering_baslinje_427', 'planstopp_409',
                             'kritisk_omforsok_439', 'k1_466'] loop
      if to_regprocedure('public.zeus_selftest_' || s || '()') is null then continue; end if;
      execute format('select array_agg(test::text order by test::text) filter (where ok is not true), count(*) from public.%I()',
                     'zeus_selftest_' || s) into f, n;
      insert into prov489 values (s, l, coalesce(f, '{}'), n);
    end loop;
  end loop;
  -- Med spärren på: inget nytt underkänt prov jämfört med av, och 409 och 439 helt gröna med fyra prov var.
  select string_agg(p.sjalvtest || ': ' || array_to_string(p.fel, ', '), '; ') into fel
    from prov489 p join prov489 a on a.sjalvtest = p.sjalvtest and a.lage = 'av'
   where p.lage = 'på' and (not p.fel <@ a.fel or p.antal <> a.antal);
  if fel is not null then raise exception '489: nytt underkänt prov med flodesprov.aktiv på: %', fel; end if;
  select string_agg(p.sjalvtest || ' ' || p.lage || ' ' || p.antal || ' ' || array_to_string(p.fel, ', '), '; ') into fel
    from prov489 p where p.sjalvtest in ('planstopp_409', 'kritisk_omforsok_439') and (p.antal <> 4 or p.fel <> '{}');
  if fel is not null then raise exception '489 bröt 409/439: %', fel; end if;
  if not exists (select from prov489 where sjalvtest = 'stoppad_omplanering_367') then
    raise exception '489: 367:s självtest finns inte i X7';
  end if;
  raise notice '489 X7: %', (select string_agg(p.sjalvtest || ' ' || p.lage || ' ' || (p.antal - cardinality(p.fel)) || '/' || p.antal, ', ') from prov489 p);
end $$;
-- 363 kapar målet vid 8000 tecken, också mitt i svarsformatet, och 367 bygger om sådana mål (granskningen av b2e93525).
-- 489:s svarsformat måste vara exakt 367:s v_format, och ett mål som slutar mitt i formatet lämnas oförändrat.
do $$
declare
  k367 text := pg_get_functiondef('public.zeus_stopp_omplanera_367(uuid)'::regprocedure);
  kinf text := pg_get_functiondef('public.zeus_flodesprov_infoga_489(text)'::regprocedure);
  d text;
  f text;
  m text;
begin
  d := substring(k367 from E'v_format constant text := (E''[^;]*);');
  if d is null or position(d in kinf) = 0 then
    raise exception '489: svarsformatet i infoga är inte 367:s v_format';
  end if;
  execute 'select ' || d into f;
  m := E'Krav\n\nLärdomar från tidigare byggordrar (detta projekt):\n- L\n\nRegler: 1–20 delar i ordning. B' || f;
  if public.zeus_flodesprov_infoga_489(m) = m then
    raise exception '489: helt mål fick ingen instruktion';
  end if;
  -- 367:s egen lärdomsrubrik ("(alla projekt)" utan 456, "(detta projekt)" med 456) står efter instruktionen.
  execute 'select ' || substring(k367 from E'v_hdr constant text := (E''[^;]*);') into d;
  m := E'Krav' || d || E'- L\n\nRegler: 1–20 delar i ordning. B' || f;
  if public.zeus_flodesprov_infoga_489(m)
     is distinct from E'Krav' || public.zeus_flodesprov_instruktion_489() || d || E'- L\n\nRegler: 1–20 delar i ordning. B' || f then
    raise exception '489: instruktionen står inte före 367:s lärdomsrubrik';
  end if;
  m := E'Krav\n\nLärdomar från tidigare byggordrar (detta projekt):\n- L\n\nRegler: 1–20 delar i ordning. B' || f;
  for n in 1 .. length(f) - 1 loop
    if public.zeus_flodesprov_infoga_489(left(m, length(m) - n)) is distinct from left(m, length(m) - n) then
      raise exception '489: mål kapat % tecken in i svarsformatet ändrades', length(f) - n;
    end if;
  end loop;
end $$;
\ir ../../supabase/rollback/489_flodesprov_planerare.sql
\ir ../../supabase/rollback/489_flodesprov_planerare.sql
do $$
begin
  if md5(pg_get_functiondef('public.zeus_nasta_plan_lagg(uuid,text)'::regprocedure)) <> '68f7b4c4d22a6dcb7028a8c7be78d5b8'
     or to_regprocedure('public.zeus_flodesprov_instruktion_489()') is not null
     or to_regprocedure('public.zeus_flodesprov_infoga_489(text)') is not null
     or (to_regprocedure('public.zeus_selftest_planstopp_409()') is not null
         and md5(pg_get_functiondef(to_regprocedure('public.zeus_selftest_planstopp_409()'))) <> '631a5cf2cdc943bf1de8117176b9ff8c')
     or (to_regprocedure('public.zeus_selftest_kritisk_omforsok_439()') is not null
         and md5(pg_get_functiondef(to_regprocedure('public.zeus_selftest_kritisk_omforsok_439()'))) <> 'cc958088a2014522240e6178c1b32194') then
    raise exception '489: återställningen gav inte källorna före 489';
  end if;
end $$;
\ir ../../supabase/migrations/489_flodesprov_planerare.sql
rollback;
