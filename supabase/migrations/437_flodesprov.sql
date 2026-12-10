-- 437: flödesprov mot den publicerade adressen (Tobias 2026-12-08 17:48, "Förslag 1–3"; plan docs/zeus/KRAVPROV.md).
--
-- Läget: 400:s innehållsprov läser bara den färdiga sidan (text, tal, data-zeus-prov, API-svar). Det kan inte se om
-- ett flöde fungerar: att en besökare kan fylla i ett fält, klicka och få ett svar. En produkt kan alltså få ett klart
-- leveranskvitto fast kärnfunktionen är trasig.
--
-- 437 gör, och inget annat:
--   1. Inställningen flodesprov.aktiv (bool, av). Av: ingenting ändras i kedjan.
--   2. zeus_flodesprov_regler_437(text[]) (immutable): orderns klart-när-rader i formen
--        FLÖDE: <id> | <steg>; <steg>; ...
--      där ett steg är  gå till /sökväg  |  klicka "text"  |  fyll i "fält" = "värde"  |  vänta på "text".
--      Ger 400-krav {"typ": "flode", "id", "steg": [{"gor": ga_till|klicka|fyll_i|vanta, "mal", "varde"}]}.
--      Högst 5 flöden och 8 steg per flöde; varje flöde måste sluta med vänta på. En ogiltig, tvetydig eller för lång
--      rad ger kravet flode_ogiltig (samma regel som 387:s WEBBPROV). Null: inga FLÖDE-rader.
--      zeus_flodesprov_krav_437(text[]) (stable) ger reglerna bara när spärren är på.
--   3. zeus_order_provkrav_400 (en exakt textinsättning, efter WEBBPROV): flödeskraven läggs till orderns provkrav.
--      Molnet får dem genom zeus_projekt_provkrav_moln_400 och kör dem i Chrome (cloud/flodesprov.py) mot projektets
--      Vercel-adress efter merge, i samma körning som 400:s prov.
--   4. zeus_projekt_innehallsprov_moln_400 (en exakt textinsättning före kraven fryses): molnets utfall per flöde
--      (fakta.flode {id: sant/falskt} och fakta.flode_orsak {id: text}) sparas i kvittot, rensat av
--      zeus_flodesprov_fakta_437(jsonb). Utan flödesfakta ändras inget i det som sparas.
--   5. zeus_leveranskvitto_innehall_400 (en exakt textinsättning före oprovbart): ett flöde som inte gick igenom är en
--      brist i kvittot ("FLÖDE id gick inte igenom ..."), och flode_ogiltig ger bristen att raderna är ogiltiga. Ett
--      ofullständigt kvitto ger 400:s ärende, som förut.
--   6. zeus_selftest_flodesprov_437(): sju prov utan data; skriver ingenting.
-- Ersätter (md5(pg_get_functiondef), lika med driftens 2026-12-09):
--   zeus_order_provkrav_400(uuid)                         3d56266b469b5045ac4a32c4c02e6026 (400)
--   zeus_projekt_innehallsprov_moln_400(uuid,text,jsonb)  ec36438794b7695351350e2b4af31879 (400)
--   zeus_leveranskvitto_innehall_400(jsonb)               8c35c080a7d80b77559249866d04644c (400)
-- Rör inte zeus_projekt_leveranskvitto_bedom (400:s md5 ac95395d… står kvar) eller zeus_webbprov_krav_400.
-- Nya: zeus_flodesprov_regler_437(text[]), zeus_flodesprov_krav_437(text[]), zeus_flodesprov_fakta_437(jsonb),
--   zeus_selftest_flodesprov_437(); ingen API-roll får köra dem.
-- Inga nya rättigheter, tabeller, kolumner, triggrar, ägarkort eller cron-jobb. Ingen driftdata ändras.
-- Självtest: select * from zeus_selftest_flodesprov_437();
-- Återställning: supabase/rollback/437_flodesprov.sql. Prov: tests/test_migration_437.py.

-- ================================================================ kontroll överst, innan något ändras
do $kontroll437$
declare
  r record;
begin
  if to_regprocedure('public.zeus_selftest_flodesprov_437()') is not null then
    raise exception '437: redan installerad; ingenting ändrat.';
  end if;
  if to_regprocedure('public.zeus_installning(text)') is null or to_regclass('public.zeus_installningar') is null then
    raise exception '437 kräver zeus_installning (038). Ingenting ändrat.';
  end if;
  if exists (select 1 from public.zeus_installningar where nyckel = 'flodesprov.aktiv') then
    raise exception '437: inställningen flodesprov.aktiv finns redan. Ingenting ändrat.';
  end if;
  for r in select * from (values
      ('public.zeus_order_provkrav_400(uuid)', '3d56266b469b5045ac4a32c4c02e6026',
       '{postgres=X/postgres}|postgres|true|s|search_path=public, pg_temp'),
      ('public.zeus_projekt_innehallsprov_moln_400(uuid,text,jsonb)', 'ec36438794b7695351350e2b4af31879',
       '{postgres=X/postgres,service_role=X/postgres}|postgres|true|v|search_path=public, pg_temp'),
      ('public.zeus_leveranskvitto_innehall_400(jsonb)', '8c35c080a7d80b77559249866d04644c',
       '{postgres=X/postgres}|postgres|false|i|search_path=public, pg_temp')) v(f, m, meta) loop
    if to_regprocedure(r.f) is null
       or md5(pg_get_functiondef(to_regprocedure(r.f))) is distinct from r.m then
      raise exception '437: okänd källa för % (md5 %). Ingenting ändrat.', r.f,
        coalesce(md5(pg_get_functiondef(to_regprocedure(r.f))), 'saknas');
    end if;
    if (select coalesce(p.proacl::text, '') || '|' || pg_get_userbyid(p.proowner) || '|' || p.prosecdef::text || '|'
               || p.provolatile::text || '|' || coalesce(array_to_string(p.proconfig, ','), '')
          from pg_proc p where p.oid = to_regprocedure(r.f)) is distinct from r.meta then
      raise exception '437: oväntad ägare, ACL, security, volatilitet eller search_path för %. Ingenting ändrat.', r.f;
    end if;
  end loop;
end $kontroll437$;

-- ================================================================ 1. spärren
insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('flodesprov.aktiv', 'false', 'false', 'bool', null, null, null, null,
   'Flödesprov (437, Tobias 2026-12-08 "Förslag 1–3"): när den är på blir orderns FLÖDE-rader i klart-när (gå till, klicka, fyll i, vänta på) krav i leveranskvittot. Molnet kör dem i Chrome mot projektets publicerade adress efter merge, och ett flöde som inte går igenom gör kvittot ofullständigt. Av: inga flödesprov.');

-- ================================================================ 2. reglerna
create function public.zeus_flodesprov_regler_437(p_klart_nar text[])
returns jsonb
language plpgsql
immutable
set search_path = public, pg_temp
as $fn$
-- 437: FLÖDE-rader -> 400-krav. Null: inga FLÖDE-rader. Ogiltigt eller tvetydigt: [{"typ": "flode_ogiltig"}].
declare
  rad text;
  delar text[];
  s text;
  m text[];
  steg jsonb;
  krav jsonb := '[]'::jsonb;
  ids text[] := '{}';
  hittad boolean := false;
begin
  foreach rad in array coalesce(p_klart_nar, '{}'::text[]) loop
    rad := btrim(coalesce(rad, ''));
    if left(rad, 6) not in ('FLÖDE:', 'Flöde:', 'flöde:') then
      continue;
    end if;
    hittad := true;
    delar := regexp_match(rad, '^FLÖDE: ([a-z][a-z0-9_-]{0,62}) [|] ([^|[:cntrl:]]+)$');
    if delar is null or length(rad) > 900 or delar[1] = any(ids) or cardinality(ids) >= 5 then
      return '[{"typ": "flode_ogiltig"}]'::jsonb;
    end if;
    steg := '[]'::jsonb;
    foreach s in array string_to_array(delar[2], ';') loop
      s := btrim(s);
      m := regexp_match(s, '^(gå till) (/[A-Za-z0-9._~/-]{0,200})$');
      if m is null then
        m := regexp_match(s, '^(klicka|vänta på) "([^"[:cntrl:]]{1,80})"$');
      end if;
      if m is null then
        m := regexp_match(s, '^(fyll i) "([^"[:cntrl:]]{1,80})" = "([^"[:cntrl:]]{0,80})"$');
      end if;
      if m is not null then
        steg := steg || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
          'gor', case m[1] when 'gå till' then 'ga_till' when 'klicka' then 'klicka' when 'fyll i' then 'fyll_i'
                           else 'vanta' end,
          'mal', m[2], 'varde', case when m[1] = 'fyll i' then m[3] end)));
      else
        return '[{"typ": "flode_ogiltig"}]'::jsonb;
      end if;
    end loop;
    if jsonb_array_length(steg) > 8 or steg -> -1 ->> 'gor' is distinct from 'vanta' then
      return '[{"typ": "flode_ogiltig"}]'::jsonb;
    end if;
    ids := ids || delar[1];
    krav := krav || jsonb_build_array(jsonb_build_object('typ', 'flode', 'id', delar[1], 'steg', steg));
  end loop;
  return case when hittad then krav end;
end $fn$;
revoke all on function public.zeus_flodesprov_regler_437(text[]) from public, anon, authenticated, service_role;

create function public.zeus_flodesprov_krav_437(p_klart_nar text[])
returns jsonb
language sql
stable
set search_path = public, pg_temp
as $fn$
  -- 437: reglerna bara när spärren flodesprov.aktiv är på.
  select case when coalesce(zeus_installning('flodesprov.aktiv') = 'true'::jsonb, false)
              then zeus_flodesprov_regler_437(p_klart_nar) end
$fn$;
revoke all on function public.zeus_flodesprov_krav_437(text[]) from public, anon, authenticated, service_role;

-- Molnets utfall, rensat: högst 5 flöden, id som i reglerna, sant/falskt och en orsak på högst 160 tecken.
-- '{}' när fakta saknar flöden (då ändras inget i det som sparas).
create function public.zeus_flodesprov_fakta_437(p_fakta jsonb)
returns jsonb
language sql
immutable
set search_path = public, pg_temp
as $fn$
  with f as (
    select e.key, e.value
      from jsonb_each(case when jsonb_typeof(p_fakta -> 'flode') = 'object' then p_fakta -> 'flode' else '{}'::jsonb end) e
     where e.key ~ '^[a-z][a-z0-9_-]{0,62}$' and jsonb_typeof(e.value) = 'boolean'
     order by e.key limit 5
  )
  select case when exists (select 1 from f) then jsonb_build_object(
    'flode', (select jsonb_object_agg(key, value) from f),
    'flode_orsak', coalesce((select jsonb_object_agg(f.key, left(p_fakta -> 'flode_orsak' ->> f.key, 160)) from f
                              where jsonb_typeof(p_fakta -> 'flode_orsak' -> f.key) = 'string'), '{}'::jsonb))
    else '{}'::jsonb end
$fn$;
revoke all on function public.zeus_flodesprov_fakta_437(jsonb) from public, anon, authenticated, service_role;

-- ================================================================ 3–5. 400:s funktioner, exakta textinsättningar
do $ersatt437$
declare
  r record;
  v_def text;
begin
  for r in select * from (values
      (1, 'public.zeus_order_provkrav_400(uuid)',
       E'  if v_webb is not null then\n    v_krav := v_krav || v_webb;\n  end if;\n',
       E'  v_krav := v_krav || coalesce(zeus_flodesprov_krav_437(o.klart_nar), ''[]''::jsonb);  -- 437: flödesprov bakom spärren\n',
       false),
      (2, 'public.zeus_projekt_innehallsprov_moln_400(uuid,text,jsonb)',
       E'  v_krav := zeus_order_provkrav_400(p_order);\n',
       E'  v_fakta := v_fakta || zeus_flodesprov_fakta_437(p_fakta);  -- 437: flödenas utfall\n',
       true),
      (3, 'public.zeus_leveranskvitto_innehall_400(jsonb)',
       E'      when ''oprovbart'' then\n',
       E'      when ''flode'' then  -- 437\n'
       || E'        if (f -> ''flode'' ->> (k ->> ''id'')) is distinct from ''true'' then\n'
       || E'          b := array_append(b, ''FLÖDE '' || (k ->> ''id'') || '' gick inte igenom på den publicerade sidan''\n'
       || E'                               || coalesce('': '' || (f -> ''flode_orsak'' ->> (k ->> ''id'')), ''''));\n'
       || E'        end if;\n'
       || E'      when ''flode_ogiltig'' then  -- 437\n'
       || E'        b := array_append(b, ''orderns FLÖDE-rader är ogiltiga eller tvetydiga'');\n',
       true)) v(n, f, ankare, ny, fore) order by n loop
    v_def := pg_get_functiondef(to_regprocedure(r.f));
    if (length(v_def) - length(replace(v_def, r.ankare, ''))) / length(r.ankare) <> 1 then
      raise exception '437: ankaret i % står inte exakt en gång. Ingenting ändrat.', r.f;
    end if;
    execute replace(v_def, r.ankare, case when r.fore then r.ny || r.ankare else r.ankare || r.ny end);
  end loop;
end $ersatt437$;

-- ================================================================ 6. självtest
create function public.zeus_selftest_flodesprov_437()
returns table(test text, ok boolean, detalj text)
language plpgsql
security definer
set search_path = public, pg_temp
as $fn$
declare
  r jsonb;
  pa boolean := coalesce(zeus_installning('flodesprov.aktiv') = 'true'::jsonb, false);
  rad constant text := 'FLÖDE: sok | gå till /; fyll i "Ort" = "Göteborg"; klicka "Sök"; vänta på "badplatser"';
  prov jsonb;
  d1 text := pg_get_functiondef('public.zeus_order_provkrav_400(uuid)'::regprocedure);
  d2 text := pg_get_functiondef('public.zeus_projekt_innehallsprov_moln_400(uuid,text,jsonb)'::regprocedure);
begin
  test := 'spärren följer flodesprov.aktiv';
  ok := (zeus_flodesprov_krav_437(array[rad]) is null) = not pa; detalj := 'flodesprov.aktiv = ' || pa::text; return next;

  r := zeus_flodesprov_regler_437(array['Sidan visar badplatser', rad]);
  test := 'en FLÖDE-rad blir ett krav med fyra steg; andra rader rörs inte';
  ok := r = '[{"typ": "flode", "id": "sok", "steg": [{"gor": "ga_till", "mal": "/"},
             {"gor": "fyll_i", "mal": "Ort", "varde": "Göteborg"}, {"gor": "klicka", "mal": "Sök"},
             {"gor": "vanta", "mal": "badplatser"}]}]'::jsonb
        and zeus_flodesprov_regler_437(array['Sidan visar badplatser']) is null
        and zeus_flodesprov_regler_437(null) is null;
  detalj := coalesce(r::text, 'null'); return next;

  test := 'ogiltiga rader: okänt steg, dubbelt id, inget vänta på sist, fel form, fler än 8 steg';
  ok := zeus_flodesprov_regler_437(array['FLÖDE: a | dra "x"; vänta på "y"']) = '[{"typ": "flode_ogiltig"}]'::jsonb
        and zeus_flodesprov_regler_437(array['FLÖDE: a | vänta på "y"', 'FLÖDE: a | vänta på "z"']) = '[{"typ": "flode_ogiltig"}]'::jsonb
        and zeus_flodesprov_regler_437(array['FLÖDE: a | klicka "y"']) = '[{"typ": "flode_ogiltig"}]'::jsonb
        and zeus_flodesprov_regler_437(array['FLÖDE: A | vänta på "y"']) = '[{"typ": "flode_ogiltig"}]'::jsonb
        and zeus_flodesprov_regler_437(array['FLÖDE: a | gå till https://annan.se; vänta på "y"']) = '[{"typ": "flode_ogiltig"}]'::jsonb
        and zeus_flodesprov_regler_437(array['FLÖDE: a | ' || repeat('klicka "x"; ', 8) || 'vänta på "y"']) = '[{"typ": "flode_ogiltig"}]'::jsonb;
  detalj := ''; return next;

  prov := jsonb_build_object('gick', true, 'generiskt', false,
            'krav', '[{"typ": "flode", "id": "sok"}, {"typ": "flode", "id": "kop"}]'::jsonb,
            'fakta', jsonb_build_object('konsolfel', 0, 'flode', '{"sok": true, "kop": false}'::jsonb,
                                        'flode_orsak', '{"kop": "steg 2 (klicka \"Köp\"): hittades inte"}'::jsonb));
  r := zeus_leveranskvitto_innehall_400(prov);
  test := 'bedömningen: ett flöde som inte gick igenom är en brist med orsak, ett som gick är ingen';
  ok := (r ->> 'ok') = 'false' and r -> 'brister' = '["FLÖDE kop gick inte igenom på den publicerade sidan: steg 2 (klicka \"Köp\"): hittades inte"]'::jsonb
        and (zeus_leveranskvitto_innehall_400(jsonb_set(prov, '{fakta,flode,kop}', 'true')) ->> 'ok') = 'true'
        and zeus_leveranskvitto_innehall_400(jsonb_set(prov, '{krav}', '[{"typ": "flode_ogiltig"}]'))
              -> 'brister' = '["orderns FLÖDE-rader är ogiltiga eller tvetydiga"]'::jsonb;
  detalj := r::text; return next;

  test := 'molnets fakta rensas: högst 5 flöden, giltiga id, sant/falskt, orsak högst 160 tecken; inga flöden ger {}';
  r := zeus_flodesprov_fakta_437(jsonb_build_object(
         'flode', '{"a": true, "b": false, "B": true, "c": "ja", "d": true, "e": true, "f": true, "g": true}'::jsonb,
         'flode_orsak', jsonb_build_object('b', repeat('x', 300), 'a', 7)));
  ok := r -> 'flode' = '{"a": true, "b": false, "d": true, "e": true, "f": true}'::jsonb
        and length(r -> 'flode_orsak' ->> 'b') = 160 and not (r -> 'flode_orsak' ? 'a')
        and zeus_flodesprov_fakta_437('{"gick": true}'::jsonb) = '{}'::jsonb
        and zeus_flodesprov_fakta_437(null) = '{}'::jsonb;
  detalj := coalesce(r::text, 'null'); return next;

  test := 'provkraven frågar flödesreglerna en gång, efter WEBBPROV';
  ok := (length(d1) - length(replace(d1, 'zeus_flodesprov_krav_437(o.klart_nar)', ''))) / length('zeus_flodesprov_krav_437(o.klart_nar)') = 1
        and strpos(d1, 'zeus_flodesprov_krav_437') > strpos(d1, 'zeus_webbprov_krav_400(o.klart_nar)')
        and strpos(d1, 'zeus_flodesprov_krav_437') < strpos(d1, '''oprovbart''');
  detalj := ''; return next;

  test := 'innehållsprovet sparar flödenas utfall en gång, innan kraven fryses';
  ok := (length(d2) - length(replace(d2, 'zeus_flodesprov_fakta_437(p_fakta)', ''))) / length('zeus_flodesprov_fakta_437(p_fakta)') = 1
        and strpos(d2, 'zeus_flodesprov_fakta_437') < strpos(d2, 'v_krav := zeus_order_provkrav_400(p_order)')
        and strpos(d2, 'zeus_flodesprov_fakta_437') > strpos(d2, '''webbprov'', v_webb');
  detalj := ''; return next;
end $fn$;
revoke all on function public.zeus_selftest_flodesprov_437() from public, anon, authenticated, service_role;

-- ================================================================ kontroll efteråt
do $efter437$
declare
  st record;
begin
  select count(*) filter (where s.ok is true) as gron, count(*) as alla,
         string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true) as roda
    into st from public.zeus_selftest_flodesprov_437() s;
  if st.alla <> 7 or st.gron <> 7 then
    raise exception '437: självtestet är inte 7/7 (%/%): %', st.gron, st.alla, coalesce(st.roda, '');
  end if;
  if (select varde from public.zeus_installningar where nyckel = 'flodesprov.aktiv') is distinct from 'false'::jsonb then
    raise exception '437: flodesprov.aktiv ska vara av efter installationen.';
  end if;
end $efter437$;
