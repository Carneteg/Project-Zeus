-- 500: två ägarbeslut om planreglerna (Tobias 2026-12-22 09:24 UTC i projektchatten, "ja på båda", på koordinatorns
-- frågor 1 och 2; projekttråden "Få Lokal pantinsamling att röra sig").
--
-- 1. Bara det som faktiskt byggs räknas mot produktförslagets kostnad. zeus_produktforslag_planram_433 räknade varje
--    ersatt plan som ägaren sagt ja till med hela sin summa, också när inget av den byggdes. Efter några omplaneringar
--    var ramen därför förbrukad i två projekt (läst i G0 2026-12-22), och planeringsmålet sa "högst 0.00 kr". Nu
--    räknas godkända, klara och spärrade planer som förut med hela sin summa, men en ersatt plan bara med de delar
--    vars order blev godkänd (byggd). Förslagets kostnad, byggbudgeten och alla tak är oförändrade.
--    Ägarens förbehåll i frågan: ramen höjs inte, och risken är att många omplaneringar kostar utan att synas i
--    ramen. Omplaneringarnas kostnad syns fortfarande i agent_tasks och i månadstaken.
-- 2. Exakt .vercelignore i projektets rot får stå i en dels sökvägar. zeus_byggorder_sokvag_ok (185) krävde att en
--    sökväg börjar med bokstav, siffra eller understreck, så ingen plan kunde rätta .vercelignore, som projektmallen
--    har och som K1:s publiceringspaket (robots.txt, sitemap.xml, standardsidorna) behöver släppa ut. Nekat i Lokal
--    pantinsamling 2026-12-19 och Elpriskollen 2026-12-22. Inga andra dolda filer högst upp släpps: .github, .env,
--    .git, .vercel och .vercelignore/x nekas som förut. (Dolda namn längre ner, som a/.x, godtogs redan av 185.) Ägarens förbehåll: risken är att en felskriven fil
--    publicerar något internt eller utelämnar något som behövs; projektmallens eget prov (tests/vercelignore.test.js)
--    och K1 prövar filen.
--
-- Källkontroll: båda funktionerna måste ha källan som i G0 (md5 läst 2026-12-22), annars ändras ingenting. Samma
-- signatur, ägare, rättigheter och inställningar. Inga rader skrivs. Kräver 185 och 433.
-- Nytt: zeus_planram_byggt_500(delar, byggda) och zeus_selftest_planregler_500(), båda utan API-roll; självtest 6/6
-- utan fixturer. Provas på 433:s driftlika bas i
-- tests/db/produktforslag_433.sh (självtest, återställning, mutation). Återställning: supabase/rollback/500_planregler.sql (185:s och 433:s källor).

do $sparr500$
begin
  if to_regprocedure('public.zeus_byggorder_sokvag_ok(text)') is null
     or to_regprocedure('public.zeus_produktforslag_planram_433(uuid)') is null then
    raise exception '500 kräver 185 och 433 (zeus_byggorder_sokvag_ok, zeus_produktforslag_planram_433)';
  end if;
  if to_regprocedure('public.zeus_selftest_planregler_500()') is not null
     or to_regprocedure('public.zeus_planram_byggt_500(jsonb, int[])') is not null then
    raise exception '500 är redan installerad';
  end if;
  if md5(pg_get_functiondef('public.zeus_byggorder_sokvag_ok(text)'::regprocedure)) <> '5e4a81a6f4188ed9307cd870b0aa2eea' then
    raise exception '500: oväntad källa för zeus_byggorder_sokvag_ok (md5 %)',
      md5(pg_get_functiondef('public.zeus_byggorder_sokvag_ok(text)'::regprocedure));
  end if;
  if md5(pg_get_functiondef('public.zeus_produktforslag_planram_433(uuid)'::regprocedure)) <> '8a0aa9c6a5a6b5950864a54c7921a8b6' then
    raise exception '500: oväntad källa för zeus_produktforslag_planram_433 (md5 %)',
      md5(pg_get_functiondef('public.zeus_produktforslag_planram_433(uuid)'::regprocedure));
  end if;
end $sparr500$;

create or replace function public.zeus_byggorder_sokvag_ok(p text)
returns boolean language sql immutable set search_path = public as $sokvag500$
  -- 500 (Tobias 2026-12-22 "ja på båda"): exakt .vercelignore i projektets rot är tillåten, inga andra dolda filer.
  select p is not null and (p = '.vercelignore' or (length(p) between 1 and 200
     and p ~ '^[A-Za-z0-9_][A-Za-z0-9_./*-]*$'
     and p !~ '(^|/)\.\.(/|$)' and p !~ '//'))
$sokvag500$;

-- Summan av de delar i en plan vars nummer finns bland de byggda. Ren funktion så att självtestet kan pröva regeln.
create function public.zeus_planram_byggt_500(p_delar jsonb, p_byggda int[])
returns numeric language sql immutable set search_path = public, pg_temp as $byggt500$
  select coalesce(sum((d ->> 'uppskattad_sek')::numeric), 0)
    from jsonb_array_elements(case when jsonb_typeof(p_delar) = 'array' then p_delar else '[]'::jsonb end) d
   where jsonb_typeof(d -> 'uppskattad_sek') = 'number'
     and case when coalesce(d ->> 'nr', '') ~ '^ *[0-9]{1,3} *$' then btrim(d ->> 'nr')::int end = any(coalesce(p_byggda, '{}'))
$byggt500$;
revoke all on function public.zeus_planram_byggt_500(jsonb, int[]) from public, anon, authenticated, service_role;

create or replace function public.zeus_produktforslag_planram_433(p_projekt uuid)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $ram500$
declare
  f zeus_produktforslag;
  v_anvant numeric;
begin
  select * into f from zeus_produktforslag where project_id = p_projekt and status = 'godkand';
  if f.id is null then
    return null;
  end if;
  select coalesce(sum(pl.total_sek), 0) into v_anvant from zeus_byggplaner pl
   where pl.project_id = p_projekt and pl.beslutad_at >= f.besvarad_at
     and pl.status in ('godkand', 'klar', 'sparrad');
  -- 500 (Tobias 2026-12-22 "ja på båda"): en ersatt plan räknas bara med de delar som faktiskt byggdes under förslaget
  -- (ordern godkänd och skapad efter förslagets ja), inte med hela sin summa. Ramen (förslagets kostnad) höjs inte.
  -- beslutad_at skrivs om när en plan ersätts, därför avgör orderns created_at om delen byggdes under förslaget.
  v_anvant := v_anvant + coalesce((
    select sum(zeus_planram_byggt_500(pl.delar, array(
             select o.del_nr from zeus_byggorder o
              where o.plan_id = pl.id and o.status = 'godkand' and o.created_at >= f.besvarad_at)))
      from zeus_byggplaner pl
     where pl.project_id = p_projekt and pl.beslutad_at >= f.besvarad_at and pl.status = 'ersatt'), 0);
  return jsonb_build_object('forslag_id', f.id, 'version', f.version, 'kostnad_sek', f.kostnad_sek, 'anvant_sek', v_anvant,
                            'kvar_sek', case when f.kostnad_sek is null then null else greatest(f.kostnad_sek - v_anvant, 0) end,
                            'besvarad_at', f.besvarad_at);
end $ram500$;
revoke all on function public.zeus_produktforslag_planram_433(uuid) from public, anon, authenticated, service_role;

create function public.zeus_selftest_planregler_500()
returns table(test text, ok boolean, detalj text)
language plpgsql stable security definer set search_path = public, pg_temp as $prov500$
declare
  ram text := pg_get_functiondef('public.zeus_produktforslag_planram_433(uuid)'::regprocedure);
  v_delar jsonb := '[{"nr": 1, "uppskattad_sek": 10}, {"nr": 2, "uppskattad_sek": 8}, {"nr": 3, "uppskattad_sek": 10}]';
begin
  return query select '1. .vercelignore i roten är tillåten'::text, zeus_byggorder_sokvag_ok('.vercelignore'), null::text;
  return query select '2. andra dolda filer nekas'::text,
    not zeus_byggorder_sokvag_ok('.github/workflows/x.yml') and not zeus_byggorder_sokvag_ok('.env')
    and not zeus_byggorder_sokvag_ok('.git') and not zeus_byggorder_sokvag_ok('.vercel'), null::text;
  return query select '3. bara exakt namnet, inget som börjar likadant'::text,
    not zeus_byggorder_sokvag_ok('.vercelignore/x')
    and not zeus_byggorder_sokvag_ok('.vercelignore ') and not zeus_byggorder_sokvag_ok('./.vercelignore')
    and not zeus_byggorder_sokvag_ok('.Vercelignore'), null::text;
  return query select '4. vanliga sökvägar som förut'::text,
    zeus_byggorder_sokvag_ok('src/*') and zeus_byggorder_sokvag_ok('index.html') and not zeus_byggorder_sokvag_ok('../x')
    and not zeus_byggorder_sokvag_ok('a//b') and not coalesce(zeus_byggorder_sokvag_ok(null), false)
    and not zeus_byggorder_sokvag_ok(''), null::text;
  return query select '5. ramen räknar ersatta planer bara med byggda delar'::text,
    zeus_planram_byggt_500(v_delar, array[1, 2]) = 18 and zeus_planram_byggt_500(v_delar, array[3]) = 10
    and zeus_planram_byggt_500(v_delar, '{}') = 0 and zeus_planram_byggt_500(v_delar, null) = 0
    and zeus_planram_byggt_500(null, array[1]) = 0 and zeus_planram_byggt_500('{}'::jsonb, array[1]) = 0
    and zeus_planram_byggt_500('[{"nr": "2", "uppskattad_sek": 4}, {"nr": "x", "uppskattad_sek": 9},
                                 {"nr": 1, "uppskattad_sek": "7"}]'::jsonb, array[1, 2]) = 4
    and strpos(ram, 'y.svar = ''ja''') = 0 and strpos(ram, 'zeus_planram_byggt_500(pl.delar') > 0
    and strpos(ram, 'o.status = ''godkand'' and o.created_at >= f.besvarad_at') > 0
    and strpos(ram, 'pl.status in (''godkand'', ''klar'', ''sparrad'')') > 0,
    md5(ram);
  return query select '6. rättigheterna är oförändrade'::text,
    (select p.proacl::text from pg_proc p where p.oid = 'public.zeus_produktforslag_planram_433(uuid)'::regprocedure) = '{postgres=X/postgres}'
    and (select p.proacl::text from pg_proc p where p.oid = 'public.zeus_selftest_planregler_500()'::regprocedure) = '{postgres=X/postgres}'
    and (select p.proacl::text from pg_proc p where p.oid = 'public.zeus_planram_byggt_500(jsonb, int[])'::regprocedure) = '{postgres=X/postgres}'
    and not has_function_privilege('anon', 'public.zeus_byggorder_sokvag_ok(text)', 'execute')
    and not has_function_privilege('authenticated', 'public.zeus_byggorder_sokvag_ok(text)', 'execute'),
    (select p.proacl::text from pg_proc p where p.oid = 'public.zeus_byggorder_sokvag_ok(text)'::regprocedure);
end $prov500$;
revoke all on function public.zeus_selftest_planregler_500() from public, anon, authenticated, service_role;
