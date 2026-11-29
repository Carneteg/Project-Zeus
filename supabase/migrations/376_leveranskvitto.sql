-- 376: leveranskvittot (byggplanen C3, planens punkt 1.5 skärpt av Kimis analys 28/11). En byggorder i ett projektrepo
-- är levererad först när samma order bär tio värden: läst commit, PR, head, granskad sha, mergad sha, Vercels
-- produktionsstatus på merge-commiten, adressen, ett webbläsarprov med priser, zeus_projektbyggen.url och en besöksrad.
-- Saknas ett värde är kvittot inte klart.
--
-- Läget (drift 2026-11-29, läst med SELECT): Elpriskollen har adressen https://zeus-elpriskollen.vercel.app i
-- zeus_projektbyggen sedan 2026-11-28 03:46 UTC, status vantar, ingen senaste_commit och två besöksrader; dess enda
-- byggorder (del 1, PR 2) står som stoppad. Molnet (#1134/#1137, cloud/projektpr.py, registrera_publicering) skriver i
-- dag adressen med zeus_projekt_publicerad (081) efter merge, och när Vercel inte ger någon status räcker ett 200-svar.
-- Ingenting binder adressen till ordern, merge-commiten, ett prov av sidan eller ett besök, och inget säger att
-- leveransen är godtagen.
--
-- Två statusar per kvitto (planens 2.6): korning är det tekniska (pagar, gick, fel: Vercels deploy misslyckades eller
-- webbläsaren kunde inte köra provet) och status är det godtagna (ofullstandig, klar). Bara status = klar betyder att
-- leveransen är gjord, och den sätts bara när alla tio värden finns. Ett klart kvitto ändras aldrig.
--
-- Var värdena kommer ifrån och vem som skriver dem:
--    1. last_commit    molnet: projektrepots main som bygget läste (run_order, base). Bara molnet vet vilken commit
--                      det klonade; databasen prövar formen (40 hex).
--    2. pr_nummer      databasen: zeus_byggorder.pr_nummer, som zeus_byggorder_inlamnad (365) skrev vid inlämningen.
--    3. head_sha       databasen: zeus_byggorder.head_sha (365).
--    4. granskad_sha   databasen: zeus_byggorder.verifierad_sha, som triggern zeus_byggorder_verifierad (209) sätter
--                      till head när ordern godkänns för merge; den ska vara lika med head och ordern ska stå som
--                      godkand. Namnet betyder "godkänd för merge": i projektrepon är granskningen från en annan familj
--                      ett råd (ägarbeslutet 2026-11-28), så värdet säger inte att en granskare godkände ändringen.
--    5. mergad_sha     molnet: GitHubs svar på mergen (40 hex). Ett kvitto binds till en merge-commit och byter aldrig.
--    6. vercel_status  molnet: Vercels commit-status för projektet zeus-<slug> på merge-commiten (klar, vantar, fel).
--                      Bara klar räknas. Ett 200-svar ersätter den aldrig.
--    7. adress         molnet, prövad av databasen: exakt https://zeus-<slug>.vercel.app för orderns projekt.
--    8. webblasarprov  molnet: Chrome i körningen öppnar adressen med en markör (utm_source=zeus-leveranskvitto,
--                      utm_content=<kvittots nyckel>) och räknar priserna på den färdiga sidan. Räknas när provet gick
--                      och minst ett pris syntes. Får bara lämnas när vercel_status är klar.
--    9. projekt_url    databasen: zeus_projektbyggen.url när kvittot bedöms; ska vara lika med adressen.
--   10. besok_id       databasen: en sidvisning i zeus_projekt_besok (091) för projektet med markören och kvittots
--                      nyckel, sparad under webbläsarprovet: från prov_start_at (satt när molnet lämnar Vercels klar,
--                      just före provet) till två minuter efter webblasarprov_at. Den ska komma från sajtens egen
--                      zeus-besok.js under provet, via Edge Function besok och zeus_besok_registrera. Molnet har
--                      nyckeln och skulle kunna skicka en sidvisning till besok utan att sajten laddas; databasen kan
--                      inte skilja den från en riktig, men fönstret gör att bara ett besök under just det här provet
--                      räknas, inte ett äldre eller ett som kommer långt efteråt. Molnet kan inte skriva raden direkt.
--
-- Molnet skriver bara genom tre smala funktioner (security definer, bara service_role, inga andra rättigheter):
--   zeus_projekt_publicerad_moln(p_order, p_last_commit, p_mergad_sha, p_vercel, p_adress)
--       efter en lyckad merge. Kräver att ordern är godkand, att projektet har ett projektbygge och publicera i mandatet
--       (som 081), en giltig merge-commit och projektets egen adress. Skapar kvittot (eller uppdaterar ett ofullständigt
--       för samma merge-commit) och skriver adressen i zeus_projektbyggen bara när Vercel sa klar och url saknas; en
--       befintlig url skrivs aldrig över. Returnerar kvittot med nyckeln.
--   zeus_projekt_webblasarprov_moln(p_order, p_adress, p_gick, p_priser, p_exempel)
--       webbläsarprovets utfall (gick, antal priser 0-100000, högst fem exempel på högst 80 tecken).
--   zeus_projekt_leveranskvitto_prova(p_order)
--       bedömer kvittot igen (besöksraden kommer en stund efter provet).
-- Bedömningen (zeus_projekt_leveranskvitto_bedom) och spärren (zeus_projekt_leveranskvitto_guard) kan ingen API-roll
-- köra. Kvittotabellen ändras bara genom funktionerna (inställningen zeus.leveranskvitto_fn), tas aldrig bort, och ett
-- klart kvitto ändras aldrig. Ägaren läser tabellen (RLS, is_admin(), som zeus_projektbyggen).
--
-- Gränser: zeus_projekt_publicerad (081, Edge Function publicera) och zeus_projektbyggen.status (projektets slutgrind i
-- 143) ändras inte; kvittot gäller en order, inte hela projektet. Molnet slutar anropa zeus_projekt_publicerad (samma
-- PR, cloud/projektpr.py). Inga rader i befintliga tabeller ändras av installationen.
--
-- Kräver 081, 091, 209 och 365 (i drift). Ersätter ingen funktion. Advisors väntas bli 26/0/163/1 från 26/0/163/1:
-- tabellen har RLS med en policy för ägaren (ingen ny rls_enabled_no_policy), och ingen ny security definer-funktion
-- får EXECUTE åt anon eller authenticated (ingen ny authenticated_security_definer_function_executable).
-- Självtest: zeus_selftest_leveranskvitto_376() (10 delar, rullas tillbaka; ingen API-roll kör det). Det körs också
-- sist i den här filen. Prov: tests/db/leveranskvitto_376.sh (slutprov i tests/db/selftest.sh) och
-- tests/test_migration_376.py. Återställning: supabase/rollback/376_leveranskvitto.sql.

-- ================================================================ kontroll överst (inget ändras vid ett stopp)
do $kalla376$
begin
  if to_regclass('public.zeus_projektbyggen') is null or to_regclass('public.zeus_projekt_besok') is null
     or to_regclass('public.zeus_byggorder') is null or to_regclass('public.board_projects') is null
     or to_regprocedure('public.zeus_request_role()') is null or to_regprocedure('public.is_admin()') is null
     or to_regprocedure('public.zeus_projekt_mandat_tillater(uuid,text)') is null
     or to_regprocedure('public.zeus_besok_registrera(text,text,text,text,jsonb,text,text,text)') is null
     or to_regprocedure('public.zeus_byggorder_verifierad()') is null then
    raise exception 'zeus_spärr: 376 kräver 081, 091, 209 och 365 (projektbyggen, besöken, byggordern). Ingenting ändrat.';
  end if;
  if (select count(*) from information_schema.columns
       where table_schema = 'public' and table_name = 'zeus_byggorder'
         and column_name in ('project_id', 'status', 'pr_nummer', 'head_sha', 'verifierad_sha')) <> 5 then
    raise exception 'zeus_spärr: 376: zeus_byggorder saknar PR, head eller verifierad_sha. Ingenting ändrat.';
  end if;
  if to_regclass('public.zeus_projekt_leveranskvitton') is not null
     or to_regprocedure('public.zeus_projekt_publicerad_moln(uuid,text,text,text,text)') is not null
     or to_regprocedure('public.zeus_projekt_webblasarprov_moln(uuid,text,boolean,integer,text[])') is not null
     or to_regprocedure('public.zeus_projekt_leveranskvitto_prova(uuid)') is not null
     or to_regprocedure('public.zeus_projekt_leveranskvitto_bedom(uuid)') is not null
     or to_regprocedure('public.zeus_projekt_leveranskvitto_guard()') is not null
     or to_regprocedure('public.zeus_selftest_leveranskvitto_376()') is not null then
    raise exception 'zeus_spärr: 376 finns redan (helt eller delvis). Ingenting ändrat.';
  end if;
end $kalla376$;

-- ================================================================ kvittot
create table public.zeus_projekt_leveranskvitton (
  order_id uuid primary key references public.zeus_byggorder (id),
  project_id uuid not null references public.board_projects (id),
  nyckel text not null unique check (nyckel ~ '^lk-[0-9a-f]{16}$'),
  last_commit text check (last_commit is null or last_commit ~ '^[0-9a-f]{40}$'),
  pr_nummer integer check (pr_nummer is null or pr_nummer > 0),
  head_sha text check (head_sha is null or head_sha ~ '^[0-9a-f]{40}$'),
  granskad_sha text check (granskad_sha is null or granskad_sha ~ '^[0-9a-f]{40}$'),
  mergad_sha text not null check (mergad_sha ~ '^[0-9a-f]{40}$'),
  vercel_status text check (vercel_status is null or vercel_status in ('klar', 'vantar', 'fel')),
  adress text not null check (adress ~ '^https://zeus-[a-z0-9][a-z0-9-]*[a-z0-9]\.vercel\.app$'),
  webblasarprov jsonb check (webblasarprov is null or jsonb_typeof(webblasarprov) = 'object'),
  webblasarprov_at timestamptz,
  prov_start_at timestamptz,
  projekt_url text,
  besok_id bigint references public.zeus_projekt_besok (id),
  url_registrerad boolean not null default false,
  korning text not null default 'pagar' check (korning in ('pagar', 'gick', 'fel')),
  status text not null default 'ofullstandig' check (status in ('ofullstandig', 'klar')),
  saknas text[] not null default '{}',
  created_at timestamptz not null default now(),
  uppdaterad_at timestamptz not null default now(),
  klar_at timestamptz,
  check ((status = 'klar') = (klar_at is not null)),
  check (status <> 'klar' or (cardinality(saknas) = 0 and korning = 'gick' and last_commit is not null
                              and pr_nummer is not null and head_sha is not null and granskad_sha = head_sha
                              and vercel_status = 'klar' and webblasarprov is not null and projekt_url is not null
                              and besok_id is not null))
);
create index zeus_projekt_leveranskvitton_projekt on public.zeus_projekt_leveranskvitton (project_id, created_at desc);
comment on table public.zeus_projekt_leveranskvitton is
  'Leveranskvittot per byggorder (376): tio värden, korning (tekniskt) och status (godtaget). Klar först när alla tio finns. Ändras bara av databasens funktioner; ett klart kvitto ändras aldrig.';

create or replace function public.zeus_projekt_leveranskvitto_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'zeus_spärr: ett leveranskvitto tas aldrig bort (376)';
  end if;
  if coalesce(current_setting('zeus.leveranskvitto_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: leveranskvittot skrivs bara av databasens funktioner (376)';
  end if;
  if tg_op = 'UPDATE' then
    if old.status = 'klar' then
      raise exception 'zeus_spärr: ett klart leveranskvitto ändras aldrig (376)';
    end if;
    if (new.order_id, new.project_id, new.nyckel, new.mergad_sha, new.adress, new.created_at)
       is distinct from (old.order_id, old.project_id, old.nyckel, old.mergad_sha, old.adress, old.created_at) then
      raise exception 'zeus_spärr: kvittots order, nyckel, merge-commit och adress ändras aldrig (376)';
    end if;
    new.uppdaterad_at := now();
  end if;
  return new;
end $$;

create trigger zeus_projekt_leveranskvitto_guard before insert or update or delete on public.zeus_projekt_leveranskvitton
  for each row execute function public.zeus_projekt_leveranskvitto_guard();

-- Bedömningen: läser databasens fem värden, räknar vad som saknas och sätter de två statusarna. Ett klart kvitto
-- lämnas orört. Returnerar kvittot som jsonb.
create or replace function public.zeus_projekt_leveranskvitto_bedom(p_order uuid)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  k zeus_projekt_leveranskvitton;
  o zeus_byggorder;
  v_url text;
  v_besok bigint;
  v_saknas text[] := '{}';
  v_granskad text;
  v_korning text;
begin
  select * into k from zeus_projekt_leveranskvitton where order_id = p_order for update;
  if k.order_id is null then
    raise exception 'zeus_spärr: ordern har inget leveranskvitto; registrera publiceringen först (376)';
  end if;
  if k.status <> 'klar' then
    select * into o from zeus_byggorder where id = p_order;
    select b.url into v_url from zeus_projektbyggen b where b.project_id = k.project_id;
    select x.id into v_besok from zeus_projekt_besok x
     where x.project_id = k.project_id and x.typ = 'sidvisning'
       and k.prov_start_at is not null and k.webblasarprov_at is not null
       and x.created_at >= k.prov_start_at and x.created_at <= k.webblasarprov_at + interval '2 minutes'
       and x.utm ->> 'source' = 'zeus-leveranskvitto' and x.utm ->> 'content' = k.nyckel
     order by x.id limit 1;
    v_granskad := case when o.status = 'godkand' and o.verifierad_sha = o.head_sha then o.verifierad_sha end;
    if k.last_commit is null then v_saknas := array_append(v_saknas, 'last_commit'); end if;
    if o.pr_nummer is null then v_saknas := array_append(v_saknas, 'pr_nummer'); end if;
    if o.head_sha is null then v_saknas := array_append(v_saknas, 'head_sha'); end if;
    if v_granskad is null then v_saknas := array_append(v_saknas, 'granskad_sha'); end if;
    if k.vercel_status is distinct from 'klar' then v_saknas := array_append(v_saknas, 'vercel_status'); end if;
    if k.webblasarprov is null or (k.webblasarprov ->> 'gick') is distinct from 'true'
       or coalesce((k.webblasarprov ->> 'priser')::int, 0) < 1 then
      v_saknas := array_append(v_saknas, 'webblasarprov');
    end if;
    if v_url is null or rtrim(v_url, '/') <> k.adress then v_saknas := array_append(v_saknas, 'projekt_url'); end if;
    if v_besok is null then v_saknas := array_append(v_saknas, 'besoksrad'); end if;
    v_korning := case when k.vercel_status = 'fel' or (k.webblasarprov ->> 'gick') = 'false' then 'fel'
                      when k.webblasarprov is not null then 'gick' else 'pagar' end;
    perform set_config('zeus.leveranskvitto_fn', '1', true);
    update zeus_projekt_leveranskvitton
       set pr_nummer = o.pr_nummer, head_sha = o.head_sha, granskad_sha = v_granskad, projekt_url = v_url,
           besok_id = v_besok, saknas = v_saknas, korning = v_korning,
           status = case when cardinality(v_saknas) = 0 then 'klar' else 'ofullstandig' end,
           klar_at = case when cardinality(v_saknas) = 0 then now() end
     where order_id = p_order
    returning * into k;
    perform set_config('zeus.leveranskvitto_fn', '', true);
  end if;
  return jsonb_build_object('order_id', k.order_id, 'project_id', k.project_id, 'nyckel', k.nyckel,
                            'status', k.status, 'korning', k.korning, 'saknas', to_jsonb(k.saknas),
                            'url_registrerad', k.url_registrerad, 'adress', k.adress,
                            'varden', jsonb_build_object('last_commit', k.last_commit, 'pr_nummer', k.pr_nummer,
                                                         'head_sha', k.head_sha, 'granskad_sha', k.granskad_sha,
                                                         'mergad_sha', k.mergad_sha, 'vercel_status', k.vercel_status,
                                                         'adress', k.adress, 'webblasarprov', k.webblasarprov,
                                                         'projekt_url', k.projekt_url, 'besok_id', k.besok_id),
                            'klar_at', k.klar_at);
end $$;

-- Molnet efter en lyckad merge (cloud/projektpr.py, registrera_publicering).
create or replace function public.zeus_projekt_publicerad_moln(p_order uuid, p_last_commit text, p_mergad_sha text,
                                                              p_vercel text, p_adress text)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  o zeus_byggorder;
  b zeus_projektbyggen;
  k zeus_projekt_leveranskvitton;
  v_adress text;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnet registrerar en leverans (376)';
  end if;
  if coalesce(p_mergad_sha, '') !~ '^[0-9a-f]{40}$' then
    raise exception 'zeus_spärr: merge-commiten ska vara 40 hexadecimala tecken med gemener (376)';
  end if;
  if p_last_commit is not null and p_last_commit !~ '^[0-9a-f]{40}$' then
    raise exception 'zeus_spärr: den lästa commiten ska vara 40 hexadecimala tecken med gemener (376)';
  end if;
  if p_vercel is not null and p_vercel not in ('klar', 'vantar', 'fel') then
    raise exception 'zeus_spärr: Vercels status är klar, vantar, fel eller saknas (376)';
  end if;
  select * into o from zeus_byggorder where id = p_order;
  if o.id is null or o.status <> 'godkand' then
    raise exception 'zeus_spärr: ordern är inte godkänd; ingen leverans registreras (376)';
  end if;
  select * into b from zeus_projektbyggen where project_id = o.project_id for update;
  if b.project_id is null then
    raise exception 'zeus_spärr: orderns projekt har inget projektbygge (376)';
  end if;
  if not zeus_projekt_mandat_tillater(o.project_id, 'publicera') then
    raise exception 'zeus_spärr: projektet saknar publicera i mandatet eller är inte aktivt';
  end if;
  v_adress := 'https://zeus-' || b.slug || '.vercel.app';
  if p_adress is null or rtrim(p_adress, '/') <> v_adress then
    raise exception 'zeus_spärr: adressen ska vara projektets egen, %, inte % (376)', v_adress, left(coalesce(p_adress, '-'), 200);
  end if;
  select * into k from zeus_projekt_leveranskvitton where order_id = p_order for update;
  if k.order_id is not null and k.mergad_sha <> p_mergad_sha then
    raise exception 'zeus_spärr: kvittot gäller merge-commiten %, inte % (376)', k.mergad_sha, p_mergad_sha;
  end if;
  if k.status = 'klar' then
    return zeus_projekt_leveranskvitto_bedom(p_order);  -- samma merge igen: ett klart kvitto ändras aldrig
  end if;
  perform set_config('zeus.leveranskvitto_fn', '1', true);
  if k.order_id is null then
    insert into zeus_projekt_leveranskvitton (order_id, project_id, nyckel, last_commit, mergad_sha, vercel_status, adress,
                                              prov_start_at)
    values (o.id, o.project_id, 'lk-' || left(replace(gen_random_uuid()::text, '-', ''), 16), p_last_commit,
            p_mergad_sha, p_vercel, v_adress, case when p_vercel = 'klar' then now() end);
  else
    -- Vercels klar startar ett nytt webbläsarprov: ett tidigare prov och dess fönster för besöksraden gäller inte längre.
    update zeus_projekt_leveranskvitton set last_commit = coalesce(p_last_commit, last_commit), vercel_status = p_vercel,
           prov_start_at = case when p_vercel = 'klar' then now() end,
           webblasarprov = null, webblasarprov_at = null
     where order_id = o.id;
  end if;
  -- Adressen skrivs bara när Vercel har publicerat merge-commiten och projektet saknar en adress.
  if p_vercel = 'klar' and b.url is null then
    perform set_config('zeus.projekt_fn', '1', true);
    update zeus_projektbyggen set url = v_adress, publicerad_at = coalesce(publicerad_at, now())
     where project_id = b.project_id;
    perform set_config('zeus.projekt_fn', '', true);
    update zeus_projekt_leveranskvitton set url_registrerad = true where order_id = o.id;
  end if;
  perform set_config('zeus.leveranskvitto_fn', '', true);
  return zeus_projekt_leveranskvitto_bedom(p_order);
end $$;

-- Molnet efter webbläsarprovet av adressen.
create or replace function public.zeus_projekt_webblasarprov_moln(p_order uuid, p_adress text, p_gick boolean,
                                                                 p_priser integer, p_exempel text[])
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  k zeus_projekt_leveranskvitton;
  e text;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnet lämnar webbläsarprovet (376)';
  end if;
  select * into k from zeus_projekt_leveranskvitton where order_id = p_order for update;
  if k.order_id is null then
    raise exception 'zeus_spärr: ordern har inget leveranskvitto; registrera publiceringen först (376)';
  end if;
  if k.status = 'klar' then
    return zeus_projekt_leveranskvitto_bedom(p_order);
  end if;
  if k.vercel_status is distinct from 'klar' then
    raise exception 'zeus_spärr: webbläsarprovet görs först när Vercel har publicerat merge-commiten (376)';
  end if;
  if p_adress is null or rtrim(p_adress, '/') <> k.adress then
    raise exception 'zeus_spärr: webbläsarprovet ska gälla kvittots adress % (376)', k.adress;
  end if;
  if p_gick is null or p_priser is null or p_priser not between 0 and 100000
     or coalesce(cardinality(p_exempel), 0) > 5 then
    raise exception 'zeus_spärr: webbläsarprovet anger gick, antal priser (0-100000) och högst fem exempel (376)';
  end if;
  foreach e in array coalesce(p_exempel, '{}') loop
    if e is null or length(e) not between 1 and 80 then
      raise exception 'zeus_spärr: ett exempel på ett pris har 1-80 tecken (376)';
    end if;
  end loop;
  perform set_config('zeus.leveranskvitto_fn', '1', true);
  update zeus_projekt_leveranskvitton
     set webblasarprov = jsonb_build_object('gick', p_gick, 'priser', case when p_gick then p_priser else 0 end,
                                            'exempel', to_jsonb(case when p_gick then coalesce(p_exempel, '{}') else '{}' end)),
         webblasarprov_at = now()
   where order_id = p_order;
  perform set_config('zeus.leveranskvitto_fn', '', true);
  return zeus_projekt_leveranskvitto_bedom(p_order);
end $$;

-- Molnet frågar igen (besöksraden kommer en stund efter provet).
create or replace function public.zeus_projekt_leveranskvitto_prova(p_order uuid)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnet bedömer ett leveranskvitto (376)';
  end if;
  return zeus_projekt_leveranskvitto_bedom(p_order);
end $$;

-- ================================================================ självtestet
create or replace function public.zeus_selftest_leveranskvitto_376()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  agare constant text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  inloggad constant text := '{"role":"authenticated","email":"annan@example.com","sub":"00000000-0000-0000-0000-000000000001"}';
  anon constant text := '{"role":"anon"}';
  tjanst constant text := '{"role":"service_role"}';
  namn text[] := array[
    '1. rättigheter: de tre molnfunktionerna kör bara service_role; bedömningen, spärren och självtestet ingen API-roll; tabellen har RLS med ägarens policy och bara läsrätt för authenticated',
    '2. behörighet: anon och en inloggad (också ägaren) nekas alla tre molnfunktionerna; kvittot kan inte skrivas, ändras eller tas bort utan funktionerna',
    '3. kontroller: en order som inte är godkänd, en annan adress, en ogiltig merge-commit, läst commit eller Vercel-status, och ett webbläsarprov före registreringen eller före Vercels klar nekas',
    '4. ett 200-svar utan Vercel: kvittot skapas men står ofullständigt, adressen registreras inte och vercel_status, webbläsarprovet, url och besöksraden saknas',
    '5. utan besöksrad: Vercel klar registrerar adressen, webbläsarprovet med priser gick, men kvittot står ofullständigt med bara besöksraden saknad, också när det bedöms igen',
    '6. fel besök och inga priser: ett besök utan markören, med en annan nyckel, i ett annat projekt, före provets start eller mer än två minuter efter provet räknas inte, och ett prov utan priser räknas inte',
    '7. alla tio värden: med en sidvisning som bär markören och kvittots nyckel blir kvittot klart med alla tio värden',
    '8. klart är slutgiltigt: en annan merge-commit nekas, samma merge, ett nytt prov och en ny bedömning ändrar inget, och spärren nekar en ändring också med flaggan',
    '9. befintlig adress och misslyckad deploy: en annan url skrivs inte över och kvittot blir inte klart; Vercels fel ger korning fel',
    '10. ordern lämnar godkänd: när ordern inte längre står som godkand efter att kvittot skapats saknas granskad_sha och kvittot blir inte klart, också med besöksraden'];
  fel text[] := array_fill(null::text, array[10]);
  rulla constant text := 'zeus_selftest_376_del';
  ws uuid; pid uuid; pid2 uuid; ide uuid; plan uuid; o1 uuid; o2 uuid; v_slug text; v_slug2 text; v_adress text;
  sha_head constant text := repeat('a1', 20);
  sha_last constant text := repeat('b2', 20);
  sha_merge constant text := repeat('c3', 20);
  r jsonb; k zeus_projekt_leveranskvitton; v text; j int; nyckel text;
begin
  -- 1
  begin
    for v in select unnest(array['public.zeus_projekt_publicerad_moln(uuid,text,text,text,text)',
                                 'public.zeus_projekt_webblasarprov_moln(uuid,text,boolean,integer,text[])',
                                 'public.zeus_projekt_leveranskvitto_prova(uuid)']) loop
      if (select coalesce(p.proacl::text, '') || '|' || pg_get_userbyid(p.proowner) || '|' || p.prosecdef::text || '|'
                 || coalesce(array_to_string(p.proconfig, ','), '') from pg_proc p where p.oid = to_regprocedure(v))
         is distinct from '{postgres=X/postgres,service_role=X/postgres}|postgres|true|search_path=public, pg_temp'
         or has_function_privilege('anon', v, 'execute') or has_function_privilege('authenticated', v, 'execute') then
        fel[1] := coalesce(fel[1] || '; ', '') || v || ' har fel ägare, ACL, security eller search_path';
      end if;
    end loop;
    for v in select unnest(array['public.zeus_projekt_leveranskvitto_bedom(uuid)', 'public.zeus_projekt_leveranskvitto_guard()',
                                 'public.zeus_selftest_leveranskvitto_376()']) loop
      if (select coalesce(p.proacl::text, '') from pg_proc p where p.oid = to_regprocedure(v)) is distinct from '{postgres=X/postgres}'
         or has_function_privilege('anon', v, 'execute') or has_function_privilege('authenticated', v, 'execute')
         or has_function_privilege('service_role', v, 'execute') then
        fel[1] := coalesce(fel[1] || '; ', '') || v || ' kan köras av en API-roll';
      end if;
    end loop;
    if not (select c.relrowsecurity from pg_class c where c.oid = 'public.zeus_projekt_leveranskvitton'::regclass)
       or (select count(*) from pg_policies where schemaname = 'public' and tablename = 'zeus_projekt_leveranskvitton') <> 1
       or not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'zeus_projekt_leveranskvitton'
                        and cmd = 'SELECT' and roles = '{authenticated}' and qual = 'is_admin()')
       or has_table_privilege('anon', 'public.zeus_projekt_leveranskvitton', 'select')
       or has_table_privilege('service_role', 'public.zeus_projekt_leveranskvitton', 'select')
       or not has_table_privilege('authenticated', 'public.zeus_projekt_leveranskvitton', 'select')
       or has_table_privilege('authenticated', 'public.zeus_projekt_leveranskvitton', 'insert,update,delete,truncate,references,trigger')
       or has_table_privilege('service_role', 'public.zeus_projekt_leveranskvitton', 'insert,update,delete,truncate,references,trigger') then
      fel[1] := coalesce(fel[1] || '; ', '') || 'tabellens RLS, policy eller rättigheter är fel';
    end if;
  exception when others then fel[1] := coalesce(fel[1], sqlerrm);
  end;

  -- 2-9: ett eget fixturprojekt med publicera i mandatet, ett projektbygge utan adress, en godkänd och en granskad order.
  begin
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.leveranskvitto_fn', '', true);
    select id into ws from zeus_workspaces where slug = 'zeus';
    v_slug := 'selftest-lk376-' || left(md5(clock_timestamp()::text || random()::text), 6);
    v_slug2 := v_slug || 'b';
    v_adress := 'https://zeus-' || v_slug || '.vercel.app';
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status, phase, next_action, slug)
    values ('Självtest 376', 'Fixtur för självtest 376. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 376.', v_slug)
    returning id into pid;
    insert into board_projects (name, thesis, status, phase, next_action, slug)
    values ('Självtest 376 b', 'Andra fixturen för självtest 376. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 376.', v_slug2)
    returning id into pid2;
    perform set_config('request.jwt.claims', '', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values (ws, 'Självtest 376', '{"sammanfattning":"Fixtur för självtest 376."}'::jsonb, 'tobias', 'godkand', pid)
    returning id into ide;
    -- Byggbudget 0: 081:s följd (projektbygge, uppdrag) startar inte; projektbygget läggs här.
    insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla)
    values (pid, ide, 0, 0, 0, '{publicera}', 'Fixtur för självtest 376.', 'import');
    insert into zeus_projektbyggen (project_id, slug) values (pid, v_slug);
    insert into zeus_projektbyggen (project_id, slug) values (pid2, v_slug2);
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering)
    values (pid, 1, '[{"nr":1,"titel":"Del 1","mal":"Fixtur för 376","klart_nar":["x"],"sokvagar":["index.html"],"budget_sek":10},'
                    '{"nr":2,"titel":"Del 2","mal":"Fixtur för 376","klart_nar":["x"],"sokvagar":["index.html"],"budget_sek":10}]'::jsonb,
            20, repeat('d', 64), 'forslag', 'Fixtur för självtest 376.') returning id into plan;
    insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status, head_sha, pr_nummer)
    values (plan, pid, 1, 'Del 1', 'Fixtur för självtest 376.', array['x'], array['index.html'], 10, 'granskas', sha_head, 7)
    returning id into o1;
    insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status, head_sha, pr_nummer)
    values (plan, pid, 2, 'Del 2', 'Fixtur för självtest 376.', array['x'], array['index.html'], 10, 'granskas', repeat('e5', 20), 8)
    returning id into o2;
    update zeus_byggorder set status = 'godkand', uppdaterad_at = now() where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    if (select (status, verifierad_sha) is distinct from ('godkand'::text, sha_head) from zeus_byggorder where id = o1) then
      raise exception 'fixturens order är inte godkänd med verifierad_sha = head';
    end if;
    if (select url from zeus_projektbyggen where project_id = pid) is not null then
      raise exception 'fixturens projektbygge har redan en adress';
    end if;

    -- 2
    begin
      for v in select unnest(array[anon, inloggad, agare]) loop
        for j in 1 .. 3 loop
          begin
            perform set_config('request.jwt.claims', v, true);
            if j = 1 then perform zeus_projekt_publicerad_moln(o1, sha_last, sha_merge, 'klar', v_adress);
            elsif j = 2 then perform zeus_projekt_webblasarprov_moln(o1, v_adress, true, 3, '{}');
            else perform zeus_projekt_leveranskvitto_prova(o1);
            end if;
            fel[2] := coalesce(fel[2] || '; ', '') || 'molnfunktion ' || j || ' godtogs för ' || v;
          exception when others then
            if sqlerrm not like 'zeus_spärr: bara molnet%' then fel[2] := coalesce(fel[2] || '; ', '') || sqlerrm; end if;
          end;
        end loop;
      end loop;
      perform set_config('request.jwt.claims', '', true);
      begin
        insert into zeus_projekt_leveranskvitton (order_id, project_id, nyckel, mergad_sha, adress)
        values (o1, pid, 'lk-0123456789abcdef', sha_merge, v_adress);
        fel[2] := coalesce(fel[2] || '; ', '') || 'ett kvitto skrevs utan funktionerna';
      exception when others then
        if sqlerrm not like 'zeus_spärr: leveranskvittot skrivs bara%' then fel[2] := coalesce(fel[2] || '; ', '') || sqlerrm; end if;
      end;
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_projekt_publicerad_moln(o1, sha_last, sha_merge, 'vantar', v_adress);
      perform set_config('request.jwt.claims', '', true);
      begin
        update zeus_projekt_leveranskvitton set vercel_status = 'klar' where order_id = o1;
        fel[2] := coalesce(fel[2] || '; ', '') || 'kvittot ändrades utan funktionerna';
      exception when others then
        if sqlerrm not like 'zeus_spärr: leveranskvittot skrivs bara%' then fel[2] := coalesce(fel[2] || '; ', '') || sqlerrm; end if;
      end;
      begin
        perform set_config('zeus.leveranskvitto_fn', '1', true);
        delete from zeus_projekt_leveranskvitton where order_id = o1;
        fel[2] := coalesce(fel[2] || '; ', '') || 'kvittot togs bort';
      exception when others then
        if sqlerrm not like 'zeus_spärr: ett leveranskvitto tas aldrig bort%' then fel[2] := coalesce(fel[2] || '; ', '') || sqlerrm; end if;
      end;
      perform set_config('zeus.leveranskvitto_fn', '', true);
      raise exception '%', rulla;
    exception when others then
      if sqlerrm <> rulla then fel[2] := coalesce(fel[2], sqlerrm); end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.leveranskvitto_fn', '', true);

    -- 3
    begin
      perform set_config('request.jwt.claims', tjanst, true);
      for j in 1 .. 9 loop
        begin
          if j = 1 then perform zeus_projekt_publicerad_moln(o2, sha_last, sha_merge, 'klar', v_adress);
          elsif j = 2 then perform zeus_projekt_publicerad_moln(o1, sha_last, sha_merge, 'klar', 'https://zeus-annat.vercel.app');
          elsif j = 3 then perform zeus_projekt_publicerad_moln(o1, sha_last, sha_merge, 'klar', 'http://zeus-' || v_slug || '.vercel.app');
          elsif j = 4 then perform zeus_projekt_publicerad_moln(o1, sha_last, upper(sha_merge), 'klar', v_adress);
          elsif j = 5 then perform zeus_projekt_publicerad_moln(o1, 'main', sha_merge, 'klar', v_adress);
          elsif j = 6 then perform zeus_projekt_publicerad_moln(o1, sha_last, sha_merge, 'success', v_adress);
          elsif j = 7 then perform zeus_projekt_webblasarprov_moln(o1, v_adress, true, 3, '{}');
          elsif j = 8 then
            perform zeus_projekt_publicerad_moln(o1, sha_last, sha_merge, 'vantar', v_adress);
            perform zeus_projekt_webblasarprov_moln(o1, v_adress, true, 3, '{}');
          else perform zeus_projekt_publicerad_moln(null, sha_last, sha_merge, 'klar', v_adress);
          end if;
          fel[3] := coalesce(fel[3] || '; ', '') || 'kontroll ' || j || ' godtogs';
        exception when others then
          if sqlerrm not like 'zeus_spärr:%' then fel[3] := coalesce(fel[3] || '; ', '') || 'kontroll ' || j || ': ' || sqlerrm; end if;
        end;
      end loop;
      if exists (select 1 from zeus_projekt_leveranskvitton where order_id in (o1, o2)) then
        fel[3] := coalesce(fel[3] || '; ', '') || 'ett nekat anrop lämnade ett kvitto';
      end if;
      if (select url from zeus_projektbyggen where project_id = pid) is not null then
        fel[3] := coalesce(fel[3] || '; ', '') || 'ett nekat anrop skrev adressen';
      end if;
      raise exception '%', rulla;
    exception when others then
      if sqlerrm <> rulla then fel[3] := coalesce(fel[3], sqlerrm); end if;
    end;
    perform set_config('request.jwt.claims', '', true);

    -- 4
    begin
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_projekt_publicerad_moln(o1, sha_last, sha_merge, null, v_adress || '/');
      perform set_config('request.jwt.claims', '', true);
      select * into k from zeus_projekt_leveranskvitton where order_id = o1;
      if r ->> 'status' <> 'ofullstandig' or k.status <> 'ofullstandig' or k.korning <> 'pagar' or k.url_registrerad
         or k.saknas <> array['vercel_status', 'webblasarprov', 'projekt_url', 'besoksrad']
         or (select url from zeus_projektbyggen where project_id = pid) is not null
         or k.nyckel !~ '^lk-[0-9a-f]{16}$' or r ->> 'nyckel' <> k.nyckel or k.adress <> v_adress then
        fel[4] := 'kvittot utan Vercel blev ' || r::text;
      end if;
      raise exception '%', rulla;
    exception when others then
      if sqlerrm <> rulla then fel[4] := coalesce(fel[4], sqlerrm); end if;
    end;
    perform set_config('request.jwt.claims', '', true);

    -- 5
    begin
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_projekt_publicerad_moln(o1, sha_last, sha_merge, 'klar', v_adress);
      r := zeus_projekt_webblasarprov_moln(o1, v_adress, true, 24, array['31,5 öre', '28 öre']);
      r := zeus_projekt_leveranskvitto_prova(o1);
      perform set_config('request.jwt.claims', '', true);
      select * into k from zeus_projekt_leveranskvitton where order_id = o1;
      if r ->> 'status' <> 'ofullstandig' or k.status <> 'ofullstandig' or k.korning <> 'gick' or k.klar_at is not null
         or k.saknas <> array['besoksrad'] or not k.url_registrerad or k.projekt_url <> v_adress
         or (select url from zeus_projektbyggen where project_id = pid) <> v_adress
         or (select publicerad_at from zeus_projektbyggen where project_id = pid) is null
         or (k.last_commit, k.pr_nummer, k.head_sha, k.granskad_sha, k.mergad_sha, k.vercel_status)
            is distinct from (sha_last, 7, sha_head, sha_head, sha_merge, 'klar'::text)
         or (k.webblasarprov ->> 'priser')::int <> 24 then
        fel[5] := 'kvittot utan besöksrad blev ' || r::text;
      end if;
      raise exception '%', rulla;
    exception when others then
      if sqlerrm <> rulla then fel[5] := coalesce(fel[5], sqlerrm); end if;
    end;
    perform set_config('request.jwt.claims', '', true);

    -- 6
    begin
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_projekt_publicerad_moln(o1, sha_last, sha_merge, 'klar', v_adress);
      nyckel := r ->> 'nyckel';
      perform set_config('request.jwt.claims', '', true);
      perform set_config('zeus.besok_fn', '1', true);
      insert into zeus_projekt_besok (project_id, typ, sokvag, utm, besokare)
      values (pid, 'sidvisning', '/', '{}'::jsonb, repeat('1', 64)),
             (pid, 'sidvisning', '/', jsonb_build_object('source', 'zeus-leveranskvitto', 'content', 'lk-ffffffffffffffff'), repeat('2', 64)),
             (pid2, 'sidvisning', '/', jsonb_build_object('source', 'zeus-leveranskvitto', 'content', nyckel), repeat('3', 64)),
             (pid, 'sidvisning', '/', jsonb_build_object('source', 'annan', 'content', nyckel), repeat('4', 64));
      -- Rätt markör och nyckel men utanför provets fönster: före prov_start_at och mer än två minuter efter provet.
      insert into zeus_projekt_besok (project_id, typ, sokvag, utm, besokare, created_at)
      values (pid, 'sidvisning', '/', jsonb_build_object('source', 'zeus-leveranskvitto', 'content', nyckel), repeat('8', 64),
              now() - interval '1 minute'),
             (pid, 'sidvisning', '/', jsonb_build_object('source', 'zeus-leveranskvitto', 'content', nyckel), repeat('9', 64),
              now() + interval '3 minutes');
      perform set_config('zeus.besok_fn', '', true);
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_projekt_webblasarprov_moln(o1, v_adress, true, 3, '{}');
      r := zeus_projekt_leveranskvitto_prova(o1);
      if r ->> 'status' <> 'ofullstandig' or r -> 'saknas' <> '["besoksrad"]'::jsonb then
        fel[6] := 'fel besök räknades: ' || r::text;
      end if;
      -- Rätt besök, men ett prov utan priser.
      perform set_config('request.jwt.claims', '', true);
      perform set_config('zeus.besok_fn', '1', true);
      insert into zeus_projekt_besok (project_id, typ, sokvag, utm, besokare)
      values (pid, 'sidvisning', '/', jsonb_build_object('source', 'zeus-leveranskvitto', 'content', nyckel), repeat('5', 64));
      perform set_config('zeus.besok_fn', '', true);
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_projekt_webblasarprov_moln(o1, v_adress, true, 0, '{}');
      if r ->> 'status' <> 'ofullstandig' or r -> 'saknas' <> '["webblasarprov"]'::jsonb or r ->> 'korning' <> 'gick' then
        fel[6] := coalesce(fel[6] || '; ', '') || 'ett prov utan priser räknades: ' || r::text;
      end if;
      r := zeus_projekt_webblasarprov_moln(o1, v_adress, false, 5, array['3 öre']);
      if r ->> 'status' <> 'ofullstandig' or r -> 'saknas' <> '["webblasarprov"]'::jsonb or r ->> 'korning' <> 'fel'
         or (r #>> '{varden,webblasarprov,priser}')::int <> 0 then
        fel[6] := coalesce(fel[6] || '; ', '') || 'ett prov som inte gick räknades: ' || r::text;
      end if;
      perform set_config('request.jwt.claims', '', true);
      raise exception '%', rulla;
    exception when others then
      if sqlerrm <> rulla then fel[6] := coalesce(fel[6], sqlerrm); end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.besok_fn', '', true);

    -- 7 och 8
    begin
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_projekt_publicerad_moln(o1, sha_last, sha_merge, 'klar', v_adress);
      nyckel := r ->> 'nyckel';
      r := zeus_projekt_webblasarprov_moln(o1, v_adress, true, 24, array['31,5 öre']);
      perform set_config('request.jwt.claims', '', true);
      -- Sajtens zeus-besok.js under provet: Edge Function besok anropar zeus_besok_registrera utan API-roll.
      r := zeus_besok_registrera(v_slug, 'sidvisning', v_adress || '/?utm_source=zeus-leveranskvitto&utm_content=' || nyckel,
                                 null, jsonb_build_object('source', 'zeus-leveranskvitto', 'content', nyckel), null,
                                 '192.0.2.76', 'Zeus självtest 376');
      if not coalesce((r ->> 'sparad')::boolean, false) then
        -- Utan saltet i Vault (en kedja utan Vault) sparar 091 inget; samma rad läggs då som 091 skulle lägga den.
        if exists (select 1 from vault.secrets where name = 'zeus/besok/salt') then
          raise exception 'zeus_besok_registrera sparade inte besöket: %', r;
        end if;
        perform set_config('zeus.besok_fn', '1', true);
        insert into zeus_projekt_besok (project_id, typ, sokvag, utm, besokare)
        values (pid, 'sidvisning', '/', jsonb_build_object('source', 'zeus-leveranskvitto', 'content', nyckel), repeat('6', 64));
        perform set_config('zeus.besok_fn', '', true);
      end if;
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_projekt_leveranskvitto_prova(o1);
      perform set_config('request.jwt.claims', '', true);
      select * into k from zeus_projekt_leveranskvitton where order_id = o1;
      if r ->> 'status' <> 'klar' or k.status <> 'klar' or k.korning <> 'gick' or k.klar_at is null or k.saknas <> '{}'
         or k.besok_id is null or k.besok_id <> (select max(x.id) from zeus_projekt_besok x where x.project_id = pid)
         or (k.last_commit, k.pr_nummer, k.head_sha, k.granskad_sha, k.mergad_sha, k.vercel_status, k.adress, k.projekt_url)
            is distinct from (sha_last, 7, sha_head, sha_head, sha_merge, 'klar'::text, v_adress, v_adress)
         or (k.webblasarprov ->> 'priser')::int <> 24
         or (select count(*) from jsonb_each(r -> 'varden') e where e.value <> 'null'::jsonb) <> 10 then
        fel[7] := 'kvittot med alla värden blev ' || r::text;
      end if;

      -- 8
      begin
        perform set_config('request.jwt.claims', tjanst, true);
        begin
          perform zeus_projekt_publicerad_moln(o1, sha_last, repeat('d4', 20), 'klar', v_adress);
          fel[8] := 'en annan merge-commit godtogs';
        exception when others then
          if sqlerrm not like 'zeus_spärr: kvittot gäller merge-commiten%' then fel[8] := sqlerrm; end if;
        end;
        r := zeus_projekt_publicerad_moln(o1, repeat('f6', 20), sha_merge, 'fel', v_adress);
        r := zeus_projekt_webblasarprov_moln(o1, v_adress, false, 0, '{}');
        r := zeus_projekt_leveranskvitto_prova(o1);
        perform set_config('request.jwt.claims', '', true);
        if r ->> 'status' <> 'klar' or (select (last_commit, vercel_status, korning, webblasarprov ->> 'priser', klar_at)
                                          is distinct from (sha_last, 'klar'::text, 'gick'::text, '24'::text, k.klar_at)
                                          from zeus_projekt_leveranskvitton where order_id = o1) then
          fel[8] := coalesce(fel[8] || '; ', '') || 'det klara kvittot ändrades: ' || r::text;
        end if;
        begin
          perform set_config('zeus.leveranskvitto_fn', '1', true);
          update zeus_projekt_leveranskvitton set saknas = '{x}' where order_id = o1;
          fel[8] := coalesce(fel[8] || '; ', '') || 'spärren släppte en ändring av ett klart kvitto';
        exception when others then
          if sqlerrm not like 'zeus_spärr: ett klart leveranskvitto ändras aldrig%' then fel[8] := coalesce(fel[8] || '; ', '') || sqlerrm; end if;
        end;
        perform set_config('zeus.leveranskvitto_fn', '', true);
      exception when others then fel[8] := coalesce(fel[8], sqlerrm);
      end;
      raise exception '%', rulla;
    exception when others then
      if sqlerrm <> rulla then fel[7] := coalesce(fel[7], sqlerrm); fel[8] := coalesce(fel[8], 'del 7 föll: ' || sqlerrm); end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.besok_fn', '', true);
    perform set_config('zeus.leveranskvitto_fn', '', true);

    -- 9
    begin
      perform set_config('zeus.projekt_fn', '1', true);
      update zeus_projektbyggen set url = 'https://egen.example.se/' where project_id = pid;
      perform set_config('zeus.projekt_fn', '', true);
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_projekt_publicerad_moln(o1, sha_last, sha_merge, 'klar', v_adress);
      nyckel := r ->> 'nyckel';
      r := zeus_projekt_webblasarprov_moln(o1, v_adress, true, 24, '{}');
      perform set_config('request.jwt.claims', '', true);
      perform set_config('zeus.besok_fn', '1', true);
      insert into zeus_projekt_besok (project_id, typ, sokvag, utm, besokare)
      values (pid, 'sidvisning', '/', jsonb_build_object('source', 'zeus-leveranskvitto', 'content', nyckel), repeat('7', 64));
      perform set_config('zeus.besok_fn', '', true);
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_projekt_leveranskvitto_prova(o1);
      perform set_config('request.jwt.claims', '', true);
      if r ->> 'status' <> 'ofullstandig' or r -> 'saknas' <> '["projekt_url"]'::jsonb or (r ->> 'url_registrerad')::boolean
         or (select url from zeus_projektbyggen where project_id = pid) <> 'https://egen.example.se/' then
        fel[9] := 'en annan url gav ' || r::text;
      end if;
      raise exception '%', rulla;
    exception when others then
      if sqlerrm <> rulla then fel[9] := coalesce(fel[9], sqlerrm); end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.besok_fn', '', true);
    perform set_config('zeus.projekt_fn', '', true);
    begin
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_projekt_publicerad_moln(o1, sha_last, sha_merge, 'fel', v_adress);
      perform set_config('request.jwt.claims', '', true);
      if r ->> 'korning' <> 'fel' or r ->> 'status' <> 'ofullstandig' or (r ->> 'url_registrerad')::boolean
         or (select url from zeus_projektbyggen where project_id = pid) is not null then
        fel[9] := coalesce(fel[9] || '; ', '') || 'en misslyckad deploy gav ' || r::text;
      end if;
      raise exception '%', rulla;
    exception when others then
      if sqlerrm <> rulla then fel[9] := coalesce(fel[9] || '; ', '') || sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', '', true);

    -- 10
    begin
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_projekt_publicerad_moln(o1, sha_last, sha_merge, 'klar', v_adress);
      nyckel := r ->> 'nyckel';
      r := zeus_projekt_webblasarprov_moln(o1, v_adress, true, 24, '{}');
      perform set_config('request.jwt.claims', '', true);
      perform set_config('zeus.besok_fn', '1', true);
      insert into zeus_projekt_besok (project_id, typ, sokvag, utm, besokare)
      values (pid, 'sidvisning', '/', jsonb_build_object('source', 'zeus-leveranskvitto', 'content', nyckel), repeat('a', 64));
      perform set_config('zeus.besok_fn', '', true);
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'underkand', uppdaterad_at = now() where id = o1;
      perform set_config('zeus.byggorder_fn', '', true);
      if (select verifierad_sha from zeus_byggorder where id = o1) is distinct from sha_head then
        raise exception 'fixturen: verifierad_sha står inte kvar när ordern lämnar godkänd';
      end if;
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_projekt_leveranskvitto_prova(o1);
      perform set_config('request.jwt.claims', '', true);
      if r ->> 'status' <> 'ofullstandig' or r -> 'saknas' <> '["granskad_sha"]'::jsonb
         or r #>> '{varden,granskad_sha}' is not null then
        fel[10] := 'en order som lämnat godkänd gav ' || r::text;
      end if;
      raise exception '%', rulla;
    exception when others then
      if sqlerrm <> rulla then fel[10] := coalesce(fel[10], sqlerrm); end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.besok_fn', '', true);
    perform set_config('zeus.byggorder_fn', '', true);
    raise exception '%', rulla;
  exception when others then
    if sqlerrm <> rulla then
      for j in 2 .. 10 loop fel[j] := coalesce(fel[j], 'fixturen: ' || sqlerrm); end loop;
    end if;
  end;
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.byggorder_fn', '', true);
  perform set_config('zeus.projekt_fn', '', true);
  perform set_config('zeus.besok_fn', '', true);
  perform set_config('zeus.leveranskvitto_fn', '', true);
  for j in 1 .. 10 loop
    test := namn[j]; ok := fel[j] is null; detalj := coalesce(fel[j], 'ok'); return next;
  end loop;
end $$;

-- ================================================================ rättigheter
alter table public.zeus_projekt_leveranskvitton enable row level security;
create policy zeus_projekt_leveranskvitton_agare on public.zeus_projekt_leveranskvitton
  for select to authenticated using (public.is_admin());
revoke all on public.zeus_projekt_leveranskvitton from public, anon, authenticated, service_role;
grant select on public.zeus_projekt_leveranskvitton to authenticated;

revoke all on function public.zeus_projekt_leveranskvitto_guard() from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_leveranskvitto_bedom(uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_publicerad_moln(uuid, text, text, text, text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_webblasarprov_moln(uuid, text, boolean, integer, text[]) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_leveranskvitto_prova(uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_selftest_leveranskvitto_376() from public, anon, authenticated, service_role;
grant execute on function public.zeus_projekt_publicerad_moln(uuid, text, text, text, text) to service_role;
grant execute on function public.zeus_projekt_webblasarprov_moln(uuid, text, boolean, integer, text[]) to service_role;
grant execute on function public.zeus_projekt_leveranskvitto_prova(uuid) to service_role;

-- ================================================================ kontroll efteråt: källor, rättigheter och självtestet
do $efter376$
declare
  r record;
  st record;
begin
  for r in select * from (values
      ('public.zeus_projekt_leveranskvitto_guard()', 'd332dcd4650a3ccda69c5dcf3fef54aa', '{postgres=X/postgres}', false),
      ('public.zeus_projekt_leveranskvitto_bedom(uuid)', '350b477923b97dd789dc1d9e5b7b7f9b', '{postgres=X/postgres}', true),
      ('public.zeus_projekt_publicerad_moln(uuid,text,text,text,text)', '7050fc87159bb029a7205b51c1b66696', '{postgres=X/postgres,service_role=X/postgres}', true),
      ('public.zeus_projekt_webblasarprov_moln(uuid,text,boolean,integer,text[])', '71b8b270758d40e768aac9b5cefed94c', '{postgres=X/postgres,service_role=X/postgres}', true),
      ('public.zeus_projekt_leveranskvitto_prova(uuid)', 'e156f0cf78c86470a76aabc2124f1826', '{postgres=X/postgres,service_role=X/postgres}', true),
      ('public.zeus_selftest_leveranskvitto_376()', '0656f57c2670ea38f56cde40e84b116c', '{postgres=X/postgres}', true)) x(fn, efter, acl, secdef) loop
    if not exists (select 1 from pg_proc p where p.oid = to_regprocedure(r.fn)
                     and md5(pg_get_functiondef(p.oid)) = r.efter and p.prosecdef = r.secdef
                     and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = r.acl
                     and p.proconfig = array[case when r.secdef then 'search_path=public, pg_temp' else 'search_path=public' end]) then
      raise exception 'zeus_spärr: 376: % har inte 376:s källa, ägare, ACL och search_path (md5 %)', r.fn,
        coalesce(md5(pg_get_functiondef(to_regprocedure(r.fn))), 'saknas');
    end if;
  end loop;
  select count(*) filter (where s.ok is true) as gron, count(*) as alla,
         string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true) as roda
    into st from public.zeus_selftest_leveranskvitto_376() s;
  if st.alla <> 10 or st.gron <> 10 then
    raise exception 'zeus_spärr: 376: självtestet är inte 10/10 (%/%): %', st.gron, st.alla, coalesce(st.roda, '');
  end if;
end $efter376$;
