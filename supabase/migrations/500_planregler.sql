-- 500: två ägarbeslut om planreglerna (Tobias 2026-12-22 09:24 UTC i projektchatten, "ja på båda", på koordinatorns
-- frågor 1 och 2; projekttråden "Få Lokal pantinsamling att röra sig").
--
-- 1. Bara det som faktiskt byggs räknas mot produktförslagets kostnad. zeus_produktforslag_planram_433 räknade varje
--    ersatt plan som ägaren sagt ja till med hela sin summa, också när inget av den byggdes. Lokal pantinsamling stod
--    därför på 53 av 30 kr (fyra omplaneringar à 5 kr) och Elpriskollen på 199 av 95 kr, och planeringsmålet sa
--    "högst 0.00 kr". Nu räknas godkända, klara och spärrade planer som förut med hela sin summa, men en ersatt plan
--    bara med de delar vars order blev godkänd (byggd). Förslagets kostnad, byggbudgeten och alla tak är oförändrade.
--    Läst i G0 2026-12-22 med samma uttryck: Pant 28 av 30 kr, Elpriskollen 34 av 95 kr.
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
-- Nytt: zeus_selftest_planregler_500() (ingen API-roll), 6/6 utan fixturer. Provas på 433:s driftlika bas i
-- tests/db/produktforslag_433.sh (självtest, återställning, mutation). Återställning: supabase/rollback/500_planregler.sql (185:s och 433:s källor).

do $sparr500$
begin
  if to_regprocedure('public.zeus_byggorder_sokvag_ok(text)') is null
     or to_regprocedure('public.zeus_produktforslag_planram_433(uuid)') is null then
    raise exception '500 kräver 185 och 433 (zeus_byggorder_sokvag_ok, zeus_produktforslag_planram_433)';
  end if;
  if to_regprocedure('public.zeus_selftest_planregler_500()') is not null then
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
  -- 500 (Tobias 2026-12-22 "ja på båda"): en ersatt plan räknas bara med de delar som faktiskt byggdes (ordern godkänd),
  -- inte med hela sin summa. Ramen (förslagets kostnad) höjs inte.
  v_anvant := v_anvant + coalesce((
    select sum((d ->> 'uppskattad_sek')::numeric)
      from zeus_byggplaner pl, jsonb_array_elements(case when jsonb_typeof(pl.delar) = 'array' then pl.delar else '[]' end) d
     where pl.project_id = p_projekt and pl.beslutad_at >= f.besvarad_at and pl.status = 'ersatt'
       and jsonb_typeof(d -> 'uppskattad_sek') = 'number'
       and exists (select 1 from zeus_byggorder o where o.plan_id = pl.id and o.status = 'godkand'
                     and o.del_nr::text = d ->> 'nr')), 0);
  return jsonb_build_object('forslag_id', f.id, 'version', f.version, 'kostnad_sek', f.kostnad_sek, 'anvant_sek', v_anvant,
                            'kvar_sek', case when f.kostnad_sek is null then null else greatest(f.kostnad_sek - v_anvant, 0) end,
                            'besvarad_at', f.besvarad_at);
end $ram500$;

create function public.zeus_selftest_planregler_500()
returns table(test text, ok boolean, detalj text)
language plpgsql stable security definer set search_path = public, pg_temp as $prov500$
declare
  ram text := pg_get_functiondef('public.zeus_produktforslag_planram_433(uuid)'::regprocedure);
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
    strpos(ram, 'y.svar = ''ja''') = 0 and strpos(ram, 'pl.status = ''ersatt''') > 0
    and strpos(ram, 'o.status = ''godkand''') > 0 and strpos(ram, 'pl.status in (''godkand'', ''klar'', ''sparrad'')') > 0,
    md5(ram);
  return query select '6. rättigheterna är oförändrade'::text,
    (select p.proacl::text from pg_proc p where p.oid = 'public.zeus_produktforslag_planram_433(uuid)'::regprocedure) = '{postgres=X/postgres}'
    and (select p.proacl::text from pg_proc p where p.oid = 'public.zeus_selftest_planregler_500()'::regprocedure) = '{postgres=X/postgres}'
    and not has_function_privilege('anon', 'public.zeus_byggorder_sokvag_ok(text)', 'execute')
    and not has_function_privilege('authenticated', 'public.zeus_byggorder_sokvag_ok(text)', 'execute'),
    (select p.proacl::text from pg_proc p where p.oid = 'public.zeus_byggorder_sokvag_ok(text)'::regprocedure);
end $prov500$;
revoke all on function public.zeus_selftest_planregler_500() from public, anon, authenticated, service_role;
