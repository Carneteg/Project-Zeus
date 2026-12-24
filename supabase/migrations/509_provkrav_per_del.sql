-- 509: leveranskvittot prövar varje dels egna krav på de sidor delen gäller, och hela planen vid sista delen
-- (Tobias 2026-12-24, "ja till rättning").
--
-- Läget: zeus_order_provkrav_400 läser kraven ur hela den senaste planen, och molnet räknar formulär, betalning och
-- inloggning bara på startsidan. En del som bara skriver villkor får då kravet "betalknapp", och en del som lägger
-- knappen på en undersida underkänns fast knappen finns.
--
-- 509 gör, och inget annat:
--   1. zeus_provkrav_urval_509(delar, nr, klara) (immutable): orderns egen del i planen. När planens alla andra delar är
--      klara gäller hela planen.
--   2. zeus_provkrav_sidor_509(delar) (immutable): undersidorna som delarna gäller, först FLÖDE-radernas "gå till", sedan
--      delens html-filer (sokvagar), sist övriga sökvägar i mål och klart-när. Högst tio; inte startsidan, API:er eller
--      andra filer.
--   3. zeus_provkrav_order_509(order) (stable): texterna och sidorna för en order, ur orderns egen plan. En order utan
--      del i planen läses som förut (zeus_provkrav_texter_400).
--      En annan del är klar när dess order är godkänd och dess kvitto (utan kvitto: godkännandet) är äldre än orderns
--      eget kvitto. Kraven ändras alltså inte av en del som blir klar medan provet pågår, och den del som registreras
--      sist prövar hela planen.
--      Mandatets kriterier gäller hela produkten: priser, värden, markörer och API:er prövas ur dem i varje del, som
--      förut, medan formulär, betalning och inloggning prövas ur dem först vid sista delen.
--   4. zeus_order_provkrav_400 (sex exakta textinsättningar): läser texterna från 3 och skriver "sidor" på kraven
--      formular, betalning och inloggning. Molnet (cloud/projektpr.py) räknar också de sidorna; äldre moln bortser
--      från fältet. En del utan egna provbara krav (till exempel en ren textsida) är inte "oprovbar": startsidan och
--      delens egna sidor ska svara. Bara hela planen kan vara oprovbar. Priser, värden, markörer och WEBBPROV läses på
--      startsidan som förut, så att ett pris på en undersida inte döljer att startsidans data saknas.
--      Mönstren (400, 445, 502), WEBBPROV och FLÖDE är oförändrade.
--   5. zeus_selftest_provkrav_per_del_509(): läser inga projekt och skriver ingenting.
-- Kräver 502. Inga nya tabeller, triggrar, rättigheter eller cron-jobb; inga rader ändras, inte heller sparade kvitton.
-- Självtest: select * from zeus_selftest_provkrav_per_del_509();
-- Återställning: supabase/rollback/509_provkrav_per_del.sql. Prov: tests/db/provkrav_per_del_509.sql.

create function public.zeus_provkrav_urval_509(p_delar jsonb, p_nr integer, p_klara integer[])
returns jsonb language sql immutable set search_path = public, pg_temp as $fn$
  with d as (
    select e.value as del, e.ordinality as n, (e.value ->> 'nr') = p_nr::text as egen,
           (e.value ->> 'nr') = any (coalesce(p_klara, '{}')::text[]) as klar
      from jsonb_array_elements(case when jsonb_typeof(p_delar) = 'array' then p_delar else '[]'::jsonb end)
           with ordinality e
  ), h as (
    select coalesce(bool_or(egen), false) and bool_and(egen or klar) is true as hela from d
  )
  select jsonb_build_object('hela', h.hela, 'delar',
           coalesce((select jsonb_agg(d.del order by d.n) from d where d.egen or h.hela), '[]'::jsonb))
    from h
$fn$;
revoke all on function public.zeus_provkrav_urval_509(jsonb, integer, integer[]) from public, anon, authenticated, service_role;

create function public.zeus_provkrav_sidor_509(p_delar jsonb)
returns jsonb language sql immutable set search_path = public, pg_temp as $fn$
  with d as (
    select e.ordinality as n, coalesce(e.value ->> 'mal', '') as mal,
           array(select jsonb_array_elements_text(case when jsonb_typeof(e.value -> 'klart_nar') = 'array'
                                                       then e.value -> 'klart_nar' else '[]'::jsonb end)) as klart,
           case when jsonb_typeof(e.value -> 'sokvagar') = 'array' then e.value -> 'sokvagar' else '[]'::jsonb end as filer
      from jsonb_array_elements(p_delar) with ordinality e
  ), hittade as (
    select 1 as grupp, d.n, s.ordinality as m, s.value ->> 'mal' as sida
      from d, jsonb_path_query(zeus_flodesprov_regler_437(d.klart), '$[*].steg[*] ? (@.gor == "ga_till")')
              with ordinality s(value, ordinality)
    union all
    select 2, d.n, f.m, '/' || f.fil from d, jsonb_array_elements_text(d.filer) with ordinality f(fil, m)
     where f.fil ~ '^[a-z0-9][a-z0-9/_-]*[.]html$' and f.fil !~ '^(?:tests?|docs|404|500)(?:/|[.])'
    union all
    select 3, d.n, t.m, t.traff[1]
      from d, regexp_matches(concat_ws(E'\n', d.mal, array_to_string(d.klart, E'\n')),
                             '(?:^|[^[:alnum:]/._-])(/[a-z0-9][a-z0-9/_-]*(?:[.]html)?)(?![[:alnum:]/_-]|[.][[:alnum:]])', 'g')
              with ordinality t(traff, m)
  ), sidor as (
    select rensad as sida, min(array[grupp, n, m]) as plats
      from (select grupp, n, m, regexp_replace(rtrim(regexp_replace(sida, '[.]html$', ''), '/'), '/index$', '') as rensad
              from hittade) h
     where rensad ~ '^/[a-z0-9][a-z0-9/_-]{0,99}$' and rensad !~ '^/api(?:/|$)'
     group by 1 order by 2 limit 10
  )
  select coalesce(jsonb_agg(sida order by plats), '[]'::jsonb) from sidor
$fn$;
revoke all on function public.zeus_provkrav_sidor_509(jsonb) from public, anon, authenticated, service_role;

create function public.zeus_provkrav_order_509(p_order uuid)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $fn$
declare
  o zeus_byggorder;
  v_urval jsonb;
  v_mandat text[];
  v_egna text[];
  v_mitt timestamptz;
begin
  select * into o from zeus_byggorder where id = p_order;
  v_mitt := coalesce((select k.created_at from zeus_projekt_leveranskvitton k where k.order_id = p_order), now());
  select zeus_provkrav_urval_509(b.delar, o.del_nr, array(
           select a.del_nr from zeus_byggorder a left join zeus_projekt_leveranskvitton k on k.order_id = a.id
            where a.plan_id = o.plan_id and a.status = 'godkand' and coalesce(k.created_at, a.uppdaterad_at) <= v_mitt))
    into v_urval from zeus_byggplaner b where b.id = o.plan_id;
  if v_urval is null or v_urval -> 'delar' = '[]'::jsonb then
    v_egna := zeus_provkrav_texter_400(o.project_id);
    return jsonb_build_object('hela', true, 'passiva', v_egna, 'interaktiva', v_egna, 'sidor', '[]'::jsonb,
                              'filsidor', '[]'::jsonb);
  end if;
  select coalesce(array_agg(k), '{}') into v_mandat
    from zeus_projektmandat m,
         jsonb_array_elements_text(case when jsonb_typeof(m.acceptanskriterier) = 'array'
                                        then m.acceptanskriterier else '[]'::jsonb end) k
   where m.project_id = o.project_id and btrim(k) <> '' and not zeus_provkrav_styrtext_400(k);
  select coalesce(array_agg(t.txt order by d.ordinality, t.n), '{}') into v_egna
    from jsonb_array_elements(v_urval -> 'delar') with ordinality d,
         lateral (select coalesce(d.value ->> 'mal', '') as txt, 0::bigint as n
                  union all
                  select x.value, x.ordinality
                    from jsonb_array_elements_text(case when jsonb_typeof(d.value -> 'klart_nar') = 'array'
                                                        then d.value -> 'klart_nar' else '[]'::jsonb end)
                         with ordinality x) t
   where btrim(t.txt) <> '' and not zeus_provkrav_styrtext_400(t.txt);
  return jsonb_build_object(
    'hela', v_urval -> 'hela',
    'passiva', v_mandat || v_egna,
    'interaktiva', case when (v_urval ->> 'hela')::boolean then v_mandat || v_egna else v_egna end,
    'sidor', zeus_provkrav_sidor_509(v_urval -> 'delar'),
    -- Bara delens egna html-filer i roten: de ska svara när delen inte har något annat att pröva.
    'filsidor', zeus_provkrav_sidor_509(jsonb_build_array(jsonb_build_object('sokvagar', coalesce((
      select jsonb_agg(f.value) from jsonb_array_elements(v_urval -> 'delar') d,
             jsonb_array_elements(case when jsonb_typeof(d.value -> 'sokvagar') = 'array'
                                       then d.value -> 'sokvagar' else '[]'::jsonb end) f
       where f.value #>> '{}' !~ '/'), '[]'::jsonb)))));
end $fn$;
revoke all on function public.zeus_provkrav_order_509(uuid) from public, anon, authenticated, service_role;

do $install$
declare
  fn constant regprocedure := 'public.zeus_order_provkrav_400(uuid)'::regprocedure;
  def text := pg_get_functiondef(fn);
  r record;
begin
  if md5(def) <> '964297bc6df27c937537d076da84b532' then
    raise exception '509 kräver provkraven efter 502';
  end if;
  for r in select * from (values
    (1, E'  v_webb jsonb;\nbegin\n', E'  v_webb jsonb;\n  v_del jsonb;\nbegin\n'),
    (2, E'  v_texter := zeus_provkrav_texter_400(o.project_id);\n',
        E'  v_del := zeus_provkrav_order_509(p_order);  -- 509: delens egna krav, hela planen vid sista delen\n'
        || E'  v_texter := array(select jsonb_array_elements_text(v_del -> ''passiva''));\n'),
    (3, E'  if v_alla ~* ''(formulär|',
        E'  v_alla := zeus_nya_krav_445(array(select jsonb_array_elements_text(v_del -> ''interaktiva'')));\n'
        || E'  if v_alla ~* ''(formulär|'),
    (4, E'  v_webb := zeus_webbprov_krav_400(o.klart_nar);\n',
        E'  if v_del -> ''sidor'' <> ''[]''::jsonb then\n'
        || E'    select coalesce(jsonb_agg(case when k ->> ''typ'' in (''formular'', ''betalning'', ''inloggning'')\n'
        || E'                                   then k || jsonb_build_object(''sidor'', v_del -> ''sidor'') else k end order by n), ''[]''::jsonb)\n'
        || E'      into v_krav from jsonb_array_elements(v_krav) with ordinality t(k, n);\n'
        || E'  end if;\n'
        || E'  v_webb := zeus_webbprov_krav_400(o.klart_nar);\n'),
    (5, E'  if jsonb_array_length(v_krav) = 0 and cardinality(v_texter) > 0 then\n',
        E'  if jsonb_array_length(v_krav) = 0 and cardinality(v_texter) > 0 and v_del ->> ''hela'' = ''true'' then\n'),
    (6, E'  return jsonb_build_object(''krav'', ''[{"typ": "sida"}]''::jsonb || v_krav,\n'
        || E'                            ''generiskt'', jsonb_array_length(v_krav) = 0,\n',
        E'  return jsonb_build_object(''krav'', jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(''typ'', ''sida'', ''sidor'',\n'
        || E'                              case when jsonb_array_length(v_krav) = 0 and cardinality(v_texter) > 0\n'
        || E'                                   then nullif(v_del -> ''filsidor'', ''[]''::jsonb) end))) || v_krav,\n'
        || E'                            ''generiskt'', jsonb_array_length(v_krav) = 0 and cardinality(v_texter) = 0,\n'))
    v(nr, fore, efter) order by nr loop
    if (length(def) - length(replace(def, r.fore, ''))) <> length(r.fore) then
      raise exception '509: ankare % finns inte exakt en gång', r.nr;
    end if;
    def := replace(def, r.fore, r.efter);
  end loop;
  execute def;
  if md5(pg_get_functiondef(fn)) <> 'c38808db787fc7c47f9b1e696892c92f' then
    raise exception '509 fick inte den förväntade definitionen (%)', md5(pg_get_functiondef(fn));
  end if;
end $install$;

create function public.zeus_selftest_provkrav_per_del_509()
returns table(test text, ok boolean, detalj text)
language sql stable set search_path = public, pg_temp as $test$
  with plan(delar) as (values (jsonb_build_array(
    jsonb_build_object('nr', 1, 'mal', 'Skriv villkoren på `/villkor`.', 'klart_nar', jsonb_build_array('Sidan /villkor.html finns')),
    jsonb_build_object('nr', 2, 'mal', 'Lägg köpknappen på sidan.', 'klart_nar', jsonb_build_array(
      'FLÖDE: kop | gå till /kop; vänta på "Beställ"', 'GET /api/pris svarar, /assets/app.js laddas och priset är 7 kr/månad eller 80 kr /år'),
      'sokvagar', jsonb_build_array('index.html', 'tack.html', 'app.js', 'tests/kop.html')))))
  , urval as (
    select 'första delen: bara den egna' as namn, zeus_provkrav_urval_509(delar, 1, '{}') as fick,
           jsonb_build_object('hela', false, 'delar', jsonb_build_array(delar -> 0)) as vantat from plan
    union all select 'sista delen: hela planen', zeus_provkrav_urval_509(delar, 2, '{1}'),
           jsonb_build_object('hela', true, 'delar', delar) from plan
    union all select 'sista delen före den första: bara den egna', zeus_provkrav_urval_509(delar, 2, '{2}'),
           jsonb_build_object('hela', false, 'delar', jsonb_build_array(delar -> 1)) from plan
    union all select 'en plan med en del: hela planen', zeus_provkrav_urval_509(jsonb_build_array(delar -> 0), 1, '{}'),
           jsonb_build_object('hela', true, 'delar', jsonb_build_array(delar -> 0)) from plan
    union all select 'en del utanför planen: inget urval', zeus_provkrav_urval_509(delar, 9, '{1,2}'),
           '{"hela": false, "delar": []}'::jsonb from plan
    union all select 'FLÖDE-sidan först, sedan delens html-filer, inga API:er', zeus_provkrav_sidor_509(delar), '["/kop", "/tack", "/villkor"]'::jsonb
      from plan
  )
  select namn, fick is not distinct from vantat, fick::text from urval
  union all
  select 'provkraven läser delens krav', position('zeus_provkrav_order_509(p_order)' in def) > 0
         and position('zeus_provkrav_texter_400' in def) = 0, 'zeus_order_provkrav_400'
    from pg_get_functiondef('public.zeus_order_provkrav_400(uuid)'::regprocedure) def
$test$;
revoke all on function public.zeus_selftest_provkrav_per_del_509() from public, anon, authenticated, service_role;
