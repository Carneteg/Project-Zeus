-- 435: låsta kravprov (Tobias 2026-12-08 17:48 UTC "Förslag 1–3"; plan docs/zeus/KRAVPROV.md, förslag 1).
--
-- Varför: byggaren skriver i dag sina egna prov i samma ändring som koden, så ett prov kan anpassas efter koden. Kraven
-- i det produktförslag som ägaren godkänt (431/433: 1–5 mätbara krav, och 433 kräver att varje krav står ordagrant i
-- någon dels klart_nar) blir i stället körbara prov i projektrepots tests/krav/, skrivna av en modell i en annan familj
-- än byggaren, och byggaren får aldrig ändra dem.
--
-- 435 gör, och inget annat:
--   1. Inställningen kravprov.aktiv (bool, av). Av: zeus_kravprov_order_435 ger null och molnet gör som förut.
--   2. zeus_kravprov_regler_435(krav, klart_nar) (immutable, sql): kraven numrerade K1..K5 i förslagets ordning, och de
--      krav vars text står i delens klart_nar (orderns krav).
--   3. zeus_kravprov_grind_435(orderns krav, före, efter) (immutable, sql): null när varje krav i ordern går igenom efter
--      bygget och inget krav som gick igenom före bygget har slutat gå igenom; annars hindret som text.
--   4. zeus_kravprov_order_435(order) (stable, security definer, bara service_role): med spärren på och ett godkänt
--      produktförslag för orderns projekt: {projekt, forslag_version, krav, i_ordern, bygg_leverantor}; annars null.
--   5. zeus_selftest_kravprov_435(): sju prov utan data; skriver ingenting.
-- Molnet (cloud/kravprov.py, samma PR) gör resten, och bara när 4 ger ett svar: skriver saknade prov med en modell i en
-- annan familj än orderns byggare, låser tests/krav/ för byggaren, kör proven före och efter bygget och stoppar ordern
-- med grindens text. Utan 435 i drift ger anropet fel, och molnet gör som förut.
-- Inga nya tabeller, kolumner, triggrar, RLS-policyer, ägarkort eller cron-jobb. Ingen funktion ersätts.
-- Nya rättigheter: execute på zeus_kravprov_order_435(uuid) för service_role (som 428:s zeus_kritisk_kvar).
-- Självtest: select * from zeus_selftest_kravprov_435();
-- Återställning: supabase/rollback/435_kravprov.sql. Prov: tests/test_migration_435.py, cloud/test_kravprov.py.

-- ================================================================ kontroll överst, innan något ändras
do $kontroll435$
begin
  if to_regprocedure('public.zeus_selftest_kravprov_435()') is not null then
    raise exception '435: redan installerad; ingenting ändrat.';
  end if;
  if to_regprocedure('public.zeus_installning(text)') is null or to_regclass('public.zeus_installningar') is null
     or to_regclass('public.zeus_produktforslag') is null or to_regclass('public.zeus_byggorder') is null
     or to_regclass('public.zeus_byggplaner') is null then
    raise exception '435 kräver zeus_installning (038), zeus_byggorder, zeus_byggplaner och 431. Ingenting ändrat.';
  end if;
  if exists (select 1 from public.zeus_installningar where nyckel = 'kravprov.aktiv') then
    raise exception '435: inställningen kravprov.aktiv finns redan. Ingenting ändrat.';
  end if;
end $kontroll435$;

-- ================================================================ 1. spärren
insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('kravprov.aktiv', 'false', 'false', 'bool', null, null, null, null,
   'Låsta kravprov (435, Tobias 2026-12-08 "Förslag 1–3"): när den är på skriver en modell i en annan familj än byggaren prov för kraven i det godkända produktförslaget i tests/krav/, byggaren får inte ändra dem, och en byggorder stoppas om ett krav i ordern inte går igenom eller ett krav som gick igenom slutar gå igenom. Av: ingen sådan kontroll.');

-- ================================================================ 2. kraven och orderns krav
create function public.zeus_kravprov_regler_435(p_krav jsonb, p_klart_nar jsonb)
returns jsonb
language sql
immutable
set search_path = public
as $fn$
  -- 435: K1..K5 i förslagets ordning; i_ordern = de krav vars text står i någon rad i delens klart_nar (433).
  with krav as (
    select 'K' || k.n as id, btrim(k.e ->> 'text') as text, btrim(coalesce(k.e ->> 'matt', '')) as matt, k.n
      from jsonb_array_elements(case when jsonb_typeof(p_krav) = 'array' then p_krav else '[]'::jsonb end)
           with ordinality k(e, n)
     where jsonb_typeof(k.e) = 'object' and length(btrim(coalesce(k.e ->> 'text', ''))) >= 3 and k.n <= 5
  ), rader as (
    select lower(r.e #>> '{}') as rad
      from jsonb_array_elements(case when jsonb_typeof(p_klart_nar) = 'array' then p_klart_nar else '[]'::jsonb end) r(e)
     where jsonb_typeof(r.e) = 'string'
  )
  select case when exists (select 1 from krav) then jsonb_build_object(
    'krav', (select jsonb_agg(jsonb_build_object('id', id, 'text', text, 'matt', matt) order by n) from krav),
    'i_ordern', coalesce((select jsonb_agg(id order by n) from krav
                           where exists (select 1 from rader where strpos(rad, lower(krav.text)) > 0)), '[]'::jsonb))
  end
$fn$;
revoke all on function public.zeus_kravprov_regler_435(jsonb, jsonb) from public, anon, authenticated, service_role;

-- ================================================================ 3. grinden
create function public.zeus_kravprov_grind_435(p_i_ordern jsonb, p_fore jsonb, p_efter jsonb)
returns text
language sql
immutable
set search_path = public
as $fn$
  -- 435: före och efter är {"K1": true|false, ...}. Ett krav som saknas i efter räknas som rött.
  with i_ordern as (
    select x as id from jsonb_array_elements_text(case when jsonb_typeof(p_i_ordern) = 'array'
                                                       then p_i_ordern else '[]'::jsonb end) x
  ), fore as (
    select key as id from jsonb_each(case when jsonb_typeof(p_fore) = 'object' then p_fore else '{}'::jsonb end)
     where value = 'true'::jsonb
  ), efter as (
    select key as id from jsonb_each(case when jsonb_typeof(p_efter) = 'object' then p_efter else '{}'::jsonb end)
     where value = 'true'::jsonb
  ), roda as (
    select id from i_ordern where id not in (select id from efter)
  ), tappade as (
    select id from fore where id not in (select id from efter)
  )
  select case when exists (select 1 from roda) or exists (select 1 from tappade) then
    left('kravprov: '
         || concat_ws('; ',
              (select 'orderns krav går inte igenom: ' || string_agg(id, ', ' order by id) from roda having count(*) > 0),
              (select 'gick igenom före bygget men inte efter: ' || string_agg(id, ', ' order by id)
                 from tappade where id not in (select id from roda) having count(*) > 0))
         || '. Kraven i tests/krav/ är låsta; ändra koden, inte proven.', 1000)
  end
$fn$;
revoke all on function public.zeus_kravprov_grind_435(jsonb, jsonb, jsonb) from public, anon, authenticated, service_role;

-- ================================================================ 4. molnets uppslag
create function public.zeus_kravprov_order_435(p_order uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $fn$
declare
  o record;
  f record;
  r jsonb;
begin
  -- 435: bara med spärren på; null betyder att molnet gör som förut.
  if not coalesce(zeus_installning('kravprov.aktiv') = 'true'::jsonb, false) then
    return null;
  end if;
  select bo.project_id, bo.bygg_leverantor,
         (select e -> 'klart_nar' from jsonb_array_elements(case when jsonb_typeof(p.delar) = 'array' then p.delar else '[]'::jsonb end) e
           where jsonb_typeof(e) = 'object' and (e ->> 'nr') ~ '^[0-9]{1,2}$' and (e ->> 'nr')::int = bo.del_nr
           limit 1) as klart_nar
    into o
    from zeus_byggorder bo join zeus_byggplaner p on p.id = bo.plan_id
   where bo.id = p_order;
  if not found then
    return null;
  end if;
  select pf.version, pf.krav into f
    from zeus_produktforslag pf where pf.project_id = o.project_id and pf.status = 'godkand';
  if not found then
    return null;
  end if;
  r := zeus_kravprov_regler_435(f.krav, o.klart_nar);
  if r is null then
    return null;
  end if;
  return r || jsonb_build_object('projekt', o.project_id, 'forslag_version', f.version,
                                 'bygg_leverantor', o.bygg_leverantor);
end
$fn$;
revoke all on function public.zeus_kravprov_order_435(uuid) from public, anon, authenticated, service_role;
grant execute on function public.zeus_kravprov_order_435(uuid) to service_role;

-- ================================================================ 5. självtestet
create function public.zeus_selftest_kravprov_435()
returns table (test text, ok boolean, detalj text)
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $fn$
declare
  krav constant jsonb := '[{"text": "Sidan visar tre badplatser", "matt": "Räkna platserna"},
                           {"text": "Priset visas i kronor", "matt": "Texten kr finns"},
                           {"text": "Formuläret skickar e-post", "matt": "Provmejl tas emot"}]';
  klart constant jsonb := '["npm test är grönt", "Sidan visar tre badplatser på startsidan", "PRISET VISAS I KRONOR"]';
  r jsonb;
  pa boolean := coalesce(zeus_installning('kravprov.aktiv') = 'true'::jsonb, false);
begin
  -- Proven skriver ingenting: reglerna och grinden prövas direkt, uppslaget genom den inställning som gäller nu.
  test := 'uppslaget följer kravprov.aktiv';
  ok := pa or zeus_kravprov_order_435(gen_random_uuid()) is null; detalj := 'kravprov.aktiv = ' || pa::text; return next;
  r := zeus_kravprov_regler_435(krav, klart);
  test := 'kraven numreras K1..K3 och orderns krav är de som står i klart_nar (skiftläge spelar ingen roll)';
  ok := r -> 'krav' -> 0 ->> 'id' = 'K1' and r -> 'krav' -> 2 ->> 'id' = 'K3' and jsonb_array_length(r -> 'krav') = 3
        and r -> 'i_ordern' = '["K1", "K2"]'::jsonb and r -> 'krav' -> 1 ->> 'matt' = 'Texten kr finns';
  detalj := coalesce(r::text, 'null'); return next;
  test := 'inga krav eller ogiltig form ger null; en del utan krav i klart_nar ger tom i_ordern';
  ok := zeus_kravprov_regler_435('[]', klart) is null and zeus_kravprov_regler_435('"x"', klart) is null
        and zeus_kravprov_regler_435(null, null) is null
        and zeus_kravprov_regler_435(krav, '["annat"]') -> 'i_ordern' = '[]'::jsonb
        and zeus_kravprov_regler_435(krav, '"x"') -> 'i_ordern' = '[]'::jsonb;
  detalj := ''; return next;
  test := 'grinden släpper när orderns krav går igenom och inget tappas';
  ok := zeus_kravprov_grind_435('["K1"]', '{"K1": false, "K2": true}', '{"K1": true, "K2": true}') is null
        and zeus_kravprov_grind_435('[]', '{}', '{}') is null;
  detalj := ''; return next;
  r := to_jsonb(zeus_kravprov_grind_435('["K1", "K3"]', '{"K2": true}', '{"K1": true, "K2": false}'));
  test := 'grinden nekar ett rött eller saknat krav i ordern och ett krav som slutat gå igenom';
  ok := r #>> '{}' like 'kravprov: orderns krav går inte igenom: K3; gick igenom före bygget men inte efter: K2.%';
  detalj := coalesce(r #>> '{}', 'null'); return next;
  test := 'ett krav som både är rött i ordern och tappat nämns en gång';
  ok := zeus_kravprov_grind_435('["K1"]', '{"K1": true}', '{"K1": false}')
        = 'kravprov: orderns krav går inte igenom: K1. Kraven i tests/krav/ är låsta; ändra koden, inte proven.';
  detalj := coalesce(zeus_kravprov_grind_435('["K1"]', '{"K1": true}', '{"K1": false}'), 'null'); return next;
  test := 'högst fem krav räknas, och ett krav utan text hoppas över';
  ok := jsonb_array_length(zeus_kravprov_regler_435(
          (select jsonb_agg(jsonb_build_object('text', 'Krav nummer ' || i)) from generate_series(1, 7) i), '[]')
          -> 'krav') = 5
        and zeus_kravprov_regler_435('[{"text": ""}, {"text": "Ett krav"}]', '[]') -> 'krav' -> 0 ->> 'id' = 'K2';
  detalj := ''; return next;
end
$fn$;
revoke all on function public.zeus_selftest_kravprov_435() from public, anon, authenticated, service_role;

-- ================================================================ kontroll efteråt
do $efter435$
declare
  st record;
begin
  select count(*) filter (where s.ok is true) as gron, count(*) as alla,
         string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true) as roda
    into st from public.zeus_selftest_kravprov_435() s;
  if st.alla <> 7 or st.gron <> 7 then
    raise exception '435: självtestet är inte 7/7 (%/%): %', st.gron, st.alla, coalesce(st.roda, '');
  end if;
  if (select varde from public.zeus_installningar where nyckel = 'kravprov.aktiv') is distinct from 'false'::jsonb then
    raise exception '435: kravprov.aktiv ska vara av efter installationen.';
  end if;
end $efter435$;
