-- 410: projektledaren (390/C7) före första planen, ägargrinden per åtgärdsklass, produktbevis före lansering och
-- hinder med ägare, nästa försök och klart-kriterium. Vd-provets fynd 2026-12-04 (#1243, kommentar 7416468854) och #1334.
-- Ägarbeslut 4 december 2026 (#1334, docs/zeus/OPERATIVT-MANDAT.md): projektledaren äger utförandet i sin projektcell,
-- Zeus äger teknisk återhämtning, ägaren får bara sitt beslut och ett redan giltigt ja återanvänds. Ingen ny budget, inget
-- nytt mandat, ingen ny ägarspärr, inget nytt godkännande och inga externa anrop. 410 skapar inga ägarkort.
--
-- Läget i drift (läst med SELECT 2026-12-04 15:52–16:10 UTC, inget skrivet):
--   zeus_projektledare_arbete_390 har 0 rader, agent_events har 0 projektledare_ansluten_390 och 0 projektledare_steg_390,
--   och cron-jobbet zeus-projektledare-verkstall-390 (4-59/5) är aktivt. Vatten (6d8f06ac), Elpriskollen (34892b56) och
--   Lokal pantinsamling (88e3febe) är aktiva med projektmandat och har 0 projektledarbeslut.
--   Pant: ingen byggplan, ingen rad i zeus_projektanalys, zeus_projekt_baslinje_godkand = false, ärendet ab97e708
--   (baslinjehinder, ansvarig claude, öppet sedan 2026-11-27) och ägarens ja e4d752d9 (Steg upp 1 → 2) är inte verkställt.
--   390:s start vägrar utan en godkänd byggplan ("390: pilotprojektet kräver en godkänd byggplan").
--   Vatten: plan v1 klar (2 delar, båda ordrarna godkända), två leveranskvitton med status ofullstandig (saknas
--   webblasarprov, fakta.mall = true), fyra väntande kort: tre affar (riktning: avsikt 9 frågor, utredning om
--   leveranskvittot; publicering: "Steg upp 2 → 3 (Lansering)") och ett agaratgard (konto). 390:s steg väntar då på
--   kortet för hela projektet (lage vantar_agare): alla väntande affar-kort räknas, oavsett vad de gäller.
--   Fasgrinden (zeus_fasgrind_status) för Vatten: byggplan_klar "Plan v1: 2 av 2 delar godkända" uppfylld, inga_kill
--   "Inga utlösta" uppfylld trots att inga kill-kriterier är satta, och inget krav på leveranskvitto. Kortet "Steg upp
--   2 → 3 (Lansering)" lades 12:41 på den grunden.
--   Elpriskollen: plan v3 klar, v4 forslag med ett väntande affar-kort (riktning, byggplan_id v4). Mandat: publicera
--   (tillägg 2026-11-27), annonser saknas, budget_annonser_sek 0.
--
-- 410 gör, och inget annat:
--   1. Start före första planen (zeus_projektledare_start_410): ett aktivt projekt med mandat ur en godkänd idé ansluts
--      utan godkänd byggplan. Startraden (zeus_projektledare_start_410) sparar idébeslutet (idé, bedömning, board-sha,
--      mandatets godkännande), baslinjen (senaste godkända analysen och om baslinjen är godkänd) och vilka ägarbeslut med
--      ja för projektet som återanvänds. Med en godkänd plan går starten via 390:s start som förut. Ingen fråga ställs.
--      Före första planen gör steget inget modellanrop: det sparar hindret (baslinje eller plan saknas) med ägare zeus,
--      nästa försök inom en timme och klart-kriteriet, och går vidare som 390 när en godkänd plan finns.
--   2. Ägargrinden per åtgärdsklass: ett väntande affar-kort klassas efter vad det gäller (zeus_agarkort_atgardsklass_410:
--      teknik för ett taktlarm, plan när det är bundet till en plan, fas för "Steg upp", publicera, riktning, annonser,
--      utskick, salja, organiskt, research, pengar, annars okand). Bara okand stoppar hela projektledaren som förut. En order
--      stoppas av ett kort för just den godkända planen, av pengar och av okand (zeus_projektledare_sparr_410). Ett kort för
--      en ersatt eller nekad plan räknas inte, och ett väntande kort behålls bara när det gäller den aktuella planen eller
--      ingen plan. Övriga kort stoppar sin egen klass och sparas som hinder hos tobias med kortet som referens, utan nytt
--      kort; ett taktlarm (teknik) stoppar inget och sparas hos zeus (åtgärdsklass bygge) utan ägarfråga. Hindret stängs
--      först när just det kortet i projektet har ett svar. zeus_projektledare_far_410 prövar en
--      åtgärdsklass mot mandatet (zeus_projekt_mandat_tillater) och mot korten; annonser utan mandat ger inget nytt kort.
--   3. Lanseringsklart kräver produktbevis: ett nytt globalt fasgrindskrav (typ produktbevis, id f4100000-…-000000000410,
--      steg 3, obligatoriskt; vyn visar det med kontraktets typ byggplan_klar och egen rubrik, så att Kommandobryggans
--      kontrakt och validering inte ändras) är
--      uppfyllt först när varje del i den gällande planen har ett fullt leveranskvitto för sin godkända order och kvittona
--      bildar en kedja till en gemensam release (390:s zeus_projektslut_kvitton_390, via zeus_produktbevis_410).
--      inga_kill säger "Inga utlösta (inga kill-kriterier satta)" när projektet saknar kill-kriterier (texten, inte utfallet).
--   4. Hinder (zeus_projektledare_hinder_410): projekt, nyckel, åtgärdsklass, ägare (zeus, projektledare eller tobias),
--      orsak, nästa försök och ett klart-kriterium ur en fast lista som databasen prövar
--      (zeus_projektledare_kriterium_410). Ett hinder stängs bara när kriteriet är sant. Saknade leveranskvitton för en
--      klar plan blir ett hinder hos projektledaren.
--   zeus_projektledare_steg_390 får fyra exakta textersättningar (md5 före och efter prövas): grinden, ordern, före första
--   planen och slutbeviset. Inget annat i 390 ändras; svepet, låsen, starten och tabellen är oförändrade.
--
-- Ersatta (md5 av pg_get_functiondef/pg_get_viewdef, drift 2026-12-04):
--   zeus_projektledare_steg_390(uuid)                f95dea2942a7f9b7ee168f6be3cf2a8d -> 6742daf2ff1ec8d81d44301cc8607157
--   zeus_selftest_nasta_steg_230()                   e3cc4b489342a51bc412ad43b7adb7db -> 6916a43690b65a0d66ce1467744ccf00
--   zeus_fore261_selftest_beslutsrouting_253()       74c69c71fada0d9d5f501d6f036fa642 -> 9c141494b9275ced6dbf02b7735b746b
--   zeus_selftest_beteende_262()                     7223b57880556cbe851de2f12ffcee18 -> 8530c7101e9bf544333827fc556799c8
--   zeus_selftest_g0_388()                           87854081a2b0cb24c9881ba57562c62f -> 36d34296c8769fe803cd4e980a457769
--   vy zeus_fasgrind_status                          d27b57e2af15aea6b970d3b7c5633022 (security_invoker behålls)
--   check zeus_fasgrind_typ_check                    vidgas med produktbevis; en global rad (id f4100000-…-000000000410)
-- Självtesterna 230, 253 och 262 prövar att Lansering blir en fråga när ordrarna är godkända; i deras tillbakarullade
-- delblock görs produktbeviskravet (410:s rad) icke-obligatoriskt, och 388:s självtest får deras nya md5 (prosrc).
-- Rör inte 409:s funktioner (zeus_plan_omforsok_356, zeus_nasta_plan_lagg, zeus_byggplan_planera,
-- zeus_selftest_g0_kedja_400) eller #1233:s (394). Kan installeras före eller efter 409.
-- Anslutningen av ett projekt är en datarad i drift (zeus_projektledare_start_410 eller _390 via driftrollen); 410
-- ansluter inga projekt.
-- Återställning: supabase/rollback/410_projektledare_fore_plan.sql. Prov: tests/db/projektledare_fore_plan_410.sh och
-- .sql (slutprov 410 i tests/db/selftest.sh) och tests/test_migration_410.py.
-- Självtest: select * from zeus_selftest_projektledare_fore_plan_410();

-- ================================================================ kontroll överst, innan något ändras
do $kontroll410$
begin
  if to_regclass('public.zeus_projektledare_hinder_410') is not null
     or to_regprocedure('public.zeus_selftest_projektledare_fore_plan_410()') is not null then
    raise exception '410: redan installerad; ingenting ändrat.';
  end if;
  if to_regclass('public.zeus_projektledare_arbete_390') is null
     or to_regprocedure('public.zeus_projektledare_start_390(uuid)') is null
     or to_regprocedure('public.zeus_projektledare_las_390(uuid)') is null
     or to_regprocedure('public.zeus_projektslut_kvitton_390(uuid,uuid)') is null
     or to_regprocedure('public.zeus_projekt_baslinje_godkand(uuid)') is null
     or to_regprocedure('public.zeus_projekt_mandat_tillater(uuid,text)') is null
     or to_regprocedure('public.zeus_byggplan_gallande(uuid)') is null
     or to_regprocedure('public.zeus_request_role()') is null or to_regprocedure('public.is_admin()') is null
     or to_regclass('public.zeus_projektanalys') is null or to_regclass('public.zeus_fasgrind') is null
     or to_regclass('public.zeus_fasgrind_status') is null or to_regclass('public.zeus_milstolpar') is null then
    raise exception '410 kräver 390 och fasgrinden (195/230/262/357). Ingenting ändrat.';
  end if;
  if md5(pg_get_functiondef('public.zeus_projektledare_steg_390(uuid)'::regprocedure))
     is distinct from 'f95dea2942a7f9b7ee168f6be3cf2a8d' then
    raise exception '410: okänd källa för zeus_projektledare_steg_390. Ingenting ändrat.';
  end if;
  if md5(pg_get_functiondef('public.zeus_projektslut_kvitton_390(uuid,uuid)'::regprocedure))
     is distinct from 'c0cdce3b80b4cc79e590fe1cf85f9667' then
    raise exception '410: okänd källa för zeus_projektslut_kvitton_390. Ingenting ändrat.';
  end if;
  if md5(pg_get_viewdef('public.zeus_fasgrind_status'::regclass)) is distinct from 'd27b57e2af15aea6b970d3b7c5633022' then
    raise exception '410: okänd definition av zeus_fasgrind_status. Ingenting ändrat.';
  end if;
  if (select pg_get_constraintdef(c.oid) from pg_constraint c
       where c.conrelid = 'public.zeus_fasgrind'::regclass and c.conname = 'zeus_fasgrind_typ_check')
     is distinct from $c$CHECK ((typ = ANY (ARRAY['byggplan_klar'::text, 'intakt_verifierad'::text, 'mal_natt'::text, 'inga_kill'::text, 'manuellt'::text])))$c$ then
    raise exception '410: okänd typkontroll på zeus_fasgrind. Ingenting ändrat.';
  end if;
  if exists (select 1 from public.zeus_fasgrind where id = 'f4100000-0000-4000-8000-000000000410' or typ = 'produktbevis') then
    raise exception '410: produktbevisets krav finns redan. Ingenting ändrat.';
  end if;
end $kontroll410$;

-- ================================================================ 1. startraden: sparad baslinje och återanvänt beslut
create table public.zeus_projektledare_start_410 (
  project_id uuid primary key references public.board_projects(id) on delete cascade,
  ide_id uuid,
  ide_bedomning_id uuid,
  board_sha text,
  mandat_godkand_at timestamptz,
  forsta_plan_id uuid,
  baslinje_godkand boolean not null,
  baslinje_analys_id uuid,
  baslinje_version integer,
  ateranvanda_beslut uuid[] not null default '{}',
  startad_at timestamptz not null default now(),
  check (forsta_plan_id is not null or ide_id is not null)
);
alter table public.zeus_projektledare_start_410 enable row level security;
create policy zeus_projektledare_start_410_agare on public.zeus_projektledare_start_410
  for select to authenticated using (public.is_admin());
revoke all on public.zeus_projektledare_start_410 from public, anon, authenticated, service_role;
grant select on public.zeus_projektledare_start_410 to authenticated, service_role;

-- ================================================================ 4. hinder med ägare, nästa försök och klart-kriterium
create table public.zeus_projektledare_hinder_410 (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.board_projects(id) on delete cascade,
  nyckel text not null check (nyckel ~ '^[a-z_]{3,40}(:[0-9a-f-]{36})?$'),
  atgardsklass text not null check (atgardsklass in ('bygge', 'plan', 'baslinje', 'slutbevis', 'fas', 'publicera',
    'riktning', 'organiskt', 'annonser', 'salja', 'utskick', 'research', 'pengar', 'okand')),
  agare text not null check (agare in ('zeus', 'projektledare', 'tobias')),
  orsak text not null check (length(orsak) between 3 and 300),
  nasta_forsok_at timestamptz not null,
  klart_kriterium text not null check (klart_kriterium in ('baslinje_godkand', 'plan_godkand', 'agarbeslut_besvarat',
    'leveranskvitton_fulla', 'mandat_tillater')),
  klart_text text not null check (length(klart_text) between 10 and 400),
  ref jsonb not null default '{}'::jsonb check (jsonb_typeof(ref) = 'object'),
  status text not null default 'oppen' check (status in ('oppen', 'klar')),
  skapad_at timestamptz not null default now(),
  uppdaterad_at timestamptz not null default now(),
  klar_at timestamptz,
  check ((status = 'klar') = (klar_at is not null))
);
create unique index zeus_projektledare_hinder_410_oppen on public.zeus_projektledare_hinder_410(project_id, nyckel)
  where status = 'oppen';
alter table public.zeus_projektledare_hinder_410 enable row level security;
create policy zeus_projektledare_hinder_410_agare on public.zeus_projektledare_hinder_410
  for select to authenticated using (public.is_admin());
revoke all on public.zeus_projektledare_hinder_410 from public, anon, authenticated, service_role;
grant select on public.zeus_projektledare_hinder_410 to authenticated, service_role;

-- Klart-kriterierna databasen kan pröva. Ett okänt kriterium eller projekt är aldrig klart.
create function public.zeus_projektledare_kriterium_410(p_projekt uuid, p_kriterium text, p_ref jsonb)
returns boolean language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  v_kv jsonb;
begin
  if p_projekt is null or not exists (select 1 from board_projects where id = p_projekt) then
    return false;
  end if;
  case p_kriterium
    when 'baslinje_godkand' then
      return coalesce(zeus_projekt_baslinje_godkand(p_projekt), false);
    when 'plan_godkand' then
      return exists (select 1 from zeus_byggplaner b where b.project_id = p_projekt
                     and b.status in ('godkand', 'klar') and b.beslutad_at is not null);
    when 'agarbeslut_besvarat' then
      -- Klart bara när just det refererade kortet hör till projektet och har ett svar (253:s CHECK på status utom vantar).
      -- Saknad referens, saknat kort och ett kort i ett annat projekt är aldrig klart.
      return exists (select 1 from zeus_agarbeslut b where b.id = nullif(p_ref ->> 'agarbeslut_id', '')::uuid
                     and b.project_id = p_projekt and b.status in ('ja', 'nej', 'verkstalld', 'misslyckad', 'inaktuell', 'omklassificerad'));
    when 'leveranskvitton_fulla' then
      v_kv := zeus_projektslut_kvitton_390(p_projekt, nullif(p_ref ->> 'plan_id', '')::uuid);
      return v_kv is not null and (v_kv ->> 'kravs')::int > 0 and v_kv -> 'saknas' = '[]'::jsonb
        and jsonb_array_length(v_kv -> 'klara') = (v_kv ->> 'kravs')::int
        and v_kv ->> 'slutlig_mergad_sha' is not null;
    when 'mandat_tillater' then
      return coalesce(zeus_projekt_mandat_tillater(p_projekt, p_ref ->> 'handling'), false);
    else
      return false;
  end case;
end $$;

-- Stäng hinder vars kriterium är sant. Returnerar antalet stängda.
create function public.zeus_projektledare_hinder_stang_410(p_projekt uuid)
returns integer language plpgsql security definer set search_path = public, pg_temp as $$
declare
  h public.zeus_projektledare_hinder_410;
  n integer := 0;
begin
  for h in select * from zeus_projektledare_hinder_410 where project_id = p_projekt and status = 'oppen'
           order by skapad_at, id for update loop
    if zeus_projektledare_kriterium_410(p_projekt, h.klart_kriterium, h.ref) then
      update zeus_projektledare_hinder_410 set status = 'klar', klar_at = now(), uppdaterad_at = now() where id = h.id;
      insert into agent_events(event_type, data) values ('projektledare_hinder_klart_410',
        jsonb_build_object('project_id', p_projekt, 'hinder_id', h.id, 'nyckel', h.nyckel, 'kriterium', h.klart_kriterium,
          'agare', h.agare, 'atgardsklass', h.atgardsklass));
      n := n + 1;
    end if;
  end loop;
  return n;
end $$;

-- Spara ett hinder. Är kriteriet redan sant sparas inget (null). Ett öppet hinder med samma nyckel uppdateras i stället
-- för att dubbleras; händelsen skrivs när hindret öppnas eller byter ägare eller orsak.
create function public.zeus_projektledare_hinder_satt_410(p_projekt uuid, p_nyckel text, p_klass text, p_agare text,
  p_orsak text, p_nasta timestamptz, p_kriterium text, p_klart_text text, p_ref jsonb)
returns uuid language plpgsql security definer set search_path = public, pg_temp as $$
declare
  h public.zeus_projektledare_hinder_410;
  v_id uuid;
begin
  if zeus_projektledare_kriterium_410(p_projekt, p_kriterium, coalesce(p_ref, '{}'::jsonb)) then
    perform zeus_projektledare_hinder_stang_410(p_projekt);
    return null;
  end if;
  select * into h from zeus_projektledare_hinder_410 where project_id = p_projekt and nyckel = p_nyckel and status = 'oppen'
    for update;
  if h.id is null then
    insert into zeus_projektledare_hinder_410(project_id, nyckel, atgardsklass, agare, orsak, nasta_forsok_at,
      klart_kriterium, klart_text, ref)
    values (p_projekt, p_nyckel, p_klass, p_agare, left(p_orsak, 300), p_nasta, p_kriterium, left(p_klart_text, 400),
      coalesce(p_ref, '{}'::jsonb))
    returning id into v_id;
    insert into agent_events(event_type, data) values ('projektledare_hinder_410', jsonb_build_object('project_id', p_projekt,
      'hinder_id', v_id, 'nyckel', p_nyckel, 'atgardsklass', p_klass, 'agare', p_agare, 'orsak', left(p_orsak, 300),
      'nasta_forsok_at', p_nasta, 'kriterium', p_kriterium, 'ref', coalesce(p_ref, '{}'::jsonb)));
    return v_id;
  end if;
  if (h.agare, h.orsak, h.atgardsklass, h.klart_kriterium, h.ref) is distinct from
     (p_agare, left(p_orsak, 300), p_klass, p_kriterium, coalesce(p_ref, '{}'::jsonb)) then
    insert into agent_events(event_type, data) values ('projektledare_hinder_410', jsonb_build_object('project_id', p_projekt,
      'hinder_id', h.id, 'nyckel', p_nyckel, 'atgardsklass', p_klass, 'agare', p_agare, 'orsak', left(p_orsak, 300),
      'nasta_forsok_at', p_nasta, 'kriterium', p_kriterium, 'ref', coalesce(p_ref, '{}'::jsonb), 'andrat', true));
  end if;
  update zeus_projektledare_hinder_410 set atgardsklass = p_klass, agare = p_agare, orsak = left(p_orsak, 300),
    nasta_forsok_at = p_nasta, klart_kriterium = p_kriterium, klart_text = left(p_klart_text, 400),
    ref = coalesce(p_ref, '{}'::jsonb), uppdaterad_at = now()
   where id = h.id;
  return h.id;
end $$;

-- ================================================================ 2. ägargrinden per åtgärdsklass
-- Vad ett väntande affar-kort gäller, ur kategorin som 253:s beslutsrouting satte (zeus_beslut_regel: BK-B 1–8 och
-- pengar). Väntande affar-kort i drift 2026-12-04 har kategorierna riktning och publicering. Avtal, juridik,
-- personuppgifter och allt okänt är okand och stoppar hela projektledaren som 390 gjorde före 410.
create function public.zeus_agarkort_atgardsklass_410(p_kategori text, p_rubrik text, p_byggplan uuid)
returns text language sql immutable set search_path = public, pg_temp as $$
  select case
    when p_kategori = 'takt_larm' then 'teknik'
    when p_byggplan is not null then 'plan'
    when p_kategori = 'publicering' and p_rubrik like 'Steg upp:%' then 'fas'
    when p_kategori = 'publicering' then 'publicera'
    when p_kategori = 'riktning' then 'riktning'
    when p_kategori in ('annons', 'annonser') then 'annonser'
    when p_kategori in ('utskick', 'kontakt') then 'utskick'
    when p_kategori = 'pengar_in' then 'salja'
    when p_kategori in ('organiskt', 'research') then p_kategori
    when p_kategori in ('pengar_ut', 'budget', 'budget_over_mandat', 'kostnad', 'affar_fritext') then 'pengar'
    else 'okand' end;
$$;

-- Om ett kort av klassen p_kortklass (bundet till p_kortplan) stoppar åtgärden p_atgard i planen p_plan.
-- okand stoppar allt (som 390 före 410). pengar stoppar order och betalda kanaler.
create function public.zeus_agarkort_stoppar_410(p_kortklass text, p_kortplan uuid, p_atgard text, p_plan uuid)
returns boolean language sql immutable set search_path = public, pg_temp as $$
  select case
    when p_kortklass = 'okand' then true
    when p_kortklass = 'pengar' then p_atgard in ('bygge', 'annonser', 'utskick', 'salja')
    when p_kortklass = 'plan' then p_atgard = 'bygge' and p_kortplan is not distinct from p_plan and p_plan is not null
    when p_kortklass = 'riktning' then p_atgard = 'plan'
    else p_kortklass = p_atgard end;
$$;

-- Första väntande affar-kort för projektet som stoppar åtgärden. Kort för en ersatt eller nekad plan räknas inte (som 390).
create function public.zeus_projektledare_sparr_410(p_projekt uuid, p_atgard text, p_plan uuid)
returns uuid language sql stable security definer set search_path = public, pg_temp as $$
  select b.id from zeus_agarbeslut b
   where b.project_id = p_projekt and b.status = 'vantar' and b.beslutsklass = 'affar'
     and (b.byggplan_id is null or exists (select 1 from zeus_byggplaner pl
       where pl.id = b.byggplan_id and pl.project_id = p_projekt and pl.status in ('forslag', 'godkand', 'klar')))
     and zeus_agarkort_stoppar_410(zeus_agarkort_atgardsklass_410(b.kategori, b.rubrik, b.byggplan_id),
                                   b.byggplan_id, p_atgard, p_plan)
   order by b.skapad_at, b.id limit 1;
$$;

-- Får projektledaren utföra åtgärdsklassen nu? Mandatet för de externa klasserna och väntande kort som gäller klassen.
-- Ett nej sparas som hinder hos tobias med kortet eller mandatet som referens. Inget kort skapas.
create function public.zeus_projektledare_far_410(p_projekt uuid, p_atgard text, p_plan uuid)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_kort uuid;
begin
  if p_atgard is null or p_atgard not in ('bygge', 'plan', 'fas', 'publicera', 'organiskt', 'annonser', 'salja',
                                          'utskick', 'research') then
    return jsonb_build_object('tillaten', false, 'orsak', 'okand_atgardsklass');
  end if;
  if not exists (select 1 from board_projects b join zeus_projektmandat m on m.project_id = b.id
                 where b.id = p_projekt and b.status = 'aktiv') then
    return jsonb_build_object('tillaten', false, 'orsak', 'projekt_inaktivt_eller_mandat_saknas');
  end if;
  if p_atgard in ('publicera', 'organiskt', 'annonser', 'salja', 'utskick', 'research')
     and not coalesce(zeus_projekt_mandat_tillater(p_projekt, p_atgard), false) then
    perform zeus_projektledare_hinder_satt_410(p_projekt, 'mandat_' || p_atgard, p_atgard, 'tobias',
      'Projektets mandat saknar ' || p_atgard || '; åtgärden görs inte och inget kort skapas av projektledaren.',
      now() + interval '1 day', 'mandat_tillater',
      'zeus_projekt_mandat_tillater(projekt, ''' || p_atgard || ''') är sant (ägarens mandat eller tillägg).',
      jsonb_build_object('handling', p_atgard));
    return jsonb_build_object('tillaten', false, 'orsak', 'mandat_saknar_' || p_atgard);
  end if;
  v_kort := zeus_projektledare_sparr_410(p_projekt, p_atgard, p_plan);
  if v_kort is not null then
    return jsonb_build_object('tillaten', false, 'orsak', 'agarbeslut_vantar', 'agarbeslut_id', v_kort);
  end if;
  return jsonb_build_object('tillaten', true);
end $$;

-- Grinden i 390:s steg. Behåller ett kort som projektledaren redan väntar på, annars första okand-kortet (stoppar allt).
-- Övriga väntande kort sparas som hinder för sin egen klass. Låser det returnerade kortet som 390 gjorde.
create function public.zeus_projektledare_agargrind_410(p_projekt uuid, p_plan uuid, p_behall uuid)
returns uuid language plpgsql security definer set search_path = public, pg_temp as $$
declare
  b record;
  v_kort uuid;
begin
  perform zeus_projektledare_hinder_stang_410(p_projekt);
  if p_behall is not null then
    select x.id into v_kort from zeus_agarbeslut x
     where x.id = p_behall and x.project_id = p_projekt and x.status = 'vantar' and x.beslutsklass = 'affar'
       and (x.byggplan_id is null or (x.byggplan_id = p_plan and exists (select 1 from zeus_byggplaner pl
         where pl.id = x.byggplan_id and pl.project_id = p_projekt and pl.status in ('forslag', 'godkand', 'klar'))))
       and zeus_agarkort_atgardsklass_410(x.kategori, x.rubrik, x.byggplan_id) <> 'teknik'
     for update nowait;
  end if;
  if v_kort is null then
    select x.id into v_kort from zeus_agarbeslut x
     where x.project_id = p_projekt and x.status = 'vantar' and x.beslutsklass = 'affar'
       and (x.byggplan_id is null or exists (select 1 from zeus_byggplaner pl
         where pl.id = x.byggplan_id and pl.project_id = p_projekt and pl.status in ('forslag', 'godkand', 'klar')))
       and zeus_agarkort_atgardsklass_410(x.kategori, x.rubrik, x.byggplan_id) = 'okand'
     order by x.skapad_at, x.id limit 1 for update nowait;
  end if;
  for b in select x.id, x.kategori, x.rubrik, x.byggplan_id, x.forfaller_at,
                  zeus_agarkort_atgardsklass_410(x.kategori, x.rubrik, x.byggplan_id) as klass
             from zeus_agarbeslut x
            where x.project_id = p_projekt and x.status = 'vantar' and x.beslutsklass = 'affar'
              and (x.byggplan_id is null or exists (select 1 from zeus_byggplaner pl
                where pl.id = x.byggplan_id and pl.project_id = p_projekt and pl.status in ('forslag', 'godkand', 'klar')))
            order by x.skapad_at, x.id loop
    -- Ett tekniskt larm (teknik) är Zeus sak: hindret sparas hos zeus med åtgärdsklassen bygge, utan ägarfråga.
    perform zeus_projektledare_hinder_satt_410(p_projekt, 'agarbeslut:' || b.id::text,
      case when b.klass = 'teknik' then 'bygge' else b.klass end,
      case when b.klass = 'teknik' then 'zeus' else 'tobias' end,
      case when b.klass = 'teknik' then 'Zeus utreder tekniskt larm; begär inget ägarbeslut: '
           else 'Ägarens kort väntar: ' end || b.klass || ': ' || left(coalesce(b.rubrik, ''), 200),
      least(coalesce(b.forfaller_at, now() + interval '1 day'), now() + interval '1 day'), 'agarbeslut_besvarat',
      'Kortet ' || b.id::text || ' har ett svar (status annat än vantar).',
      jsonb_build_object('agarbeslut_id', b.id, 'plan_id', b.byggplan_id, 'stoppar_hela',
        b.klass = 'okand', 'stoppar_order_i_planen', b.klass in ('okand', 'pengar') or (b.klass = 'plan' and b.byggplan_id = p_plan)));
  end loop;
  return v_kort;
end $$;

-- ================================================================ 1. före första planen
-- Steget i 390 när projektet saknar en godkänd plan. Inget modellanrop: sparar hindret och returnerar orsaken.
create function public.zeus_projektledare_fore_plan_410(p_projekt uuid)
returns text language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_analys record;
  v_arende uuid;
  v_forslag record;
  v_riktning uuid;
begin
  if not coalesce(zeus_projekt_baslinje_godkand(p_projekt), false) then
    select a.id, a.version, a.status into v_analys from zeus_projektanalys a
     where a.project_id = p_projekt order by a.version desc, a.skapad_at desc limit 1;
    select z.id into v_arende from zeus_arende z where z.project_id = p_projekt and z.status in ('oppen', 'pagar')
       and (z.kalla like 'baslinje%' or z.kalla like 'projektanalys%')
     order by z.skapad_at desc, z.id limit 1;
    perform zeus_projektledare_hinder_satt_410(p_projekt, 'baslinje', 'baslinje', 'zeus',
      case when v_analys.id is null then 'Ingen baslinjeanalys är sparad för projektet.'
           else 'Senaste baslinjeanalysen (version ' || v_analys.version || ', ' || v_analys.status || ') är inte en gällande baslinje.' end
        || case when v_arende is null then '' else ' Öppet ärende ' || v_arende::text || '.' end,
      now() + interval '1 hour', 'baslinje_godkand',
      'zeus_projekt_baslinje_godkand(projekt) är sant: en gällande målprofil ur en godkänd baslinjeanalys.',
      jsonb_build_object('analys_id', v_analys.id, 'analys_status', v_analys.status, 'arende_id', v_arende));
    return 'fore_plan_baslinje_saknas';
  end if;
  select pl.id, pl.version, pl.status into v_forslag from zeus_byggplaner pl
   where pl.project_id = p_projekt order by pl.version desc limit 1;
  v_riktning := zeus_projektledare_sparr_410(p_projekt, 'plan', null);
  perform zeus_projektledare_hinder_satt_410(p_projekt, 'plan', 'plan', case when v_riktning is null then 'zeus' else 'tobias' end,
    case when v_riktning is not null then 'Planen väntar på ägarens kort ' || v_riktning::text || ' om riktningen.'
         when v_forslag.id is null then 'Baslinjen är godkänd men ingen byggplan är föreslagen.'
         else 'Senaste byggplanen (version ' || v_forslag.version || ', ' || v_forslag.status || ') är inte godkänd.' end,
    now() + interval '1 hour', 'plan_godkand',
    'En byggplan för projektet har status godkand eller klar och ett beslutsdatum.',
    jsonb_build_object('plan_id', v_forslag.id, 'plan_status', v_forslag.status, 'agarbeslut_id', v_riktning));
  return case when v_riktning is not null then 'fore_plan_vantar_agarbeslut' else 'fore_plan_plan_saknas' end;
end $$;

-- Saknade leveranskvitton för en klar plan: hinder hos projektledaren tills kvittona är fulla på samma release.
create function public.zeus_projektledare_slutbevis_hinder_410(p_projekt uuid, p_plan uuid, p_orsak text,
  p_nasta timestamptz, p_arende uuid)
returns uuid language plpgsql security definer set search_path = public, pg_temp as $$
begin
  return zeus_projektledare_hinder_satt_410(p_projekt, 'leveranskvitton:' || p_plan::text, 'slutbevis', 'projektledare',
    'Planens delar saknar fullt leveranskvitto på samma release (' || coalesce(p_orsak, 'okänd orsak') || ').',
    coalesce(p_nasta, now() + interval '15 minutes'), 'leveranskvitton_fulla',
    'Varje del i planen har ett leveranskvitto med status klar för sin godkända order och kvittona bildar en kedja till en gemensam release.',
    jsonb_build_object('plan_id', p_plan, 'arende_id', p_arende));
end $$;

-- ================================================================ 1. starten utan godkänd plan
create function public.zeus_projektledare_start_410(p_projekt uuid)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  m public.zeus_projektmandat;
  v_plan uuid;
  v_analys record;
  v_beslut uuid[];
  v_ny boolean;
  a public.zeus_projektledare_arbete_390;
begin
  if p_projekt is null then raise exception '410: projekt-id krävs'; end if;
  select * into m from zeus_projektmandat where project_id = p_projekt;
  if m.project_id is null or not exists (select 1 from board_projects b where b.id = p_projekt and b.status = 'aktiv')
     or zeus_projekt_pausar(p_projekt) then
    raise exception '410: projektet ska vara aktivt och ha projektmandat';
  end if;
  select pl.id into v_plan from zeus_byggplaner pl where pl.project_id = p_projekt and pl.status in ('godkand', 'klar')
     and pl.beslutad_at is not null order by pl.version desc limit 1;
  if v_plan is null and not exists (select 1 from zeus_ideer i
       where i.id = m.ide_id and i.project_id = p_projekt and i.status = 'godkand') then
    raise exception '410: före första planen krävs ett mandat ur en godkänd idé';
  end if;
  select x.id, x.version into v_analys from zeus_projektanalys x
   where x.project_id = p_projekt and x.status = 'godkand' order by x.version desc, x.skapad_at desc limit 1;
  select coalesce(array_agg(b.id order by b.skapad_at, b.id), '{}') into v_beslut from zeus_agarbeslut b
   where b.project_id = p_projekt and b.status in ('ja', 'verkstalld') and b.svar is distinct from 'nej';
  insert into zeus_projektledare_start_410(project_id, ide_id, ide_bedomning_id, board_sha, mandat_godkand_at,
    forsta_plan_id, baslinje_godkand, baslinje_analys_id, baslinje_version, ateranvanda_beslut)
  values (p_projekt, m.ide_id, m.ide_bedomning_id, m.board_sha, m.godkand_at, v_plan,
    coalesce(zeus_projekt_baslinje_godkand(p_projekt), false), v_analys.id, v_analys.version, v_beslut)
  on conflict (project_id) do nothing;
  v_ny := found;
  if v_plan is not null then
    return zeus_projektledare_start_390(p_projekt) || jsonb_build_object('start_410', v_ny);
  end if;
  select * into a from zeus_projektledare_arbete_390 where project_id = p_projekt for update;
  if a.project_id is not null and a.lage <> 'inaktiv' then return to_jsonb(a) || jsonb_build_object('start_410', v_ny); end if;
  if not zeus_projektledare_las_390(p_projekt) then
    return jsonb_build_object('project_id', p_projekt, 'lage', 'upptagen', 'orsak', 'projekt_saknas_eller_last');
  end if;
  insert into zeus_projektledare_arbete_390(project_id, orsak) values (p_projekt, 'anslutet_fore_plan_410')
  on conflict (project_id) do update set
    lage = 'redo', nasta_at = now(), uppfoljning_at = null, vackt_av = 'agaren', orsak = 'anslutet_fore_plan_410',
    order_id = null, arende_id = null, plan_id = null, plan_sha = null, kravversion = null, kravhash = null, kriterie_sha = null,
    agarbeslut_id = null, underlag_task_id = null, fel_i_rad = 0, updated_at = now()
  where zeus_projektledare_arbete_390.lage = 'inaktiv'
  returning * into a;
  insert into agent_events(event_type, data) values ('projektledare_ansluten_410', jsonb_build_object('project_id', p_projekt,
    'fore_forsta_plan', true, 'ide_id', m.ide_id, 'ide_bedomning_id', m.ide_bedomning_id, 'board_sha', m.board_sha,
    'baslinje_analys_id', v_analys.id, 'ateranvanda_beslut', to_jsonb(v_beslut)));
  return to_jsonb(a) || jsonb_build_object('start_410', v_ny);
end $$;

-- ================================================================ 3. produktbevis i fasgrinden
-- Planens kvittokedja ur 390 (security definer: vyn är security_invoker). Ägaren eller driften läser; andra får null.
create function public.zeus_produktbevis_410(p_projekt uuid)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  v_plan uuid;
  v_kv jsonb;
begin
  if zeus_request_role() in ('anon', 'authenticated') and not coalesce(is_admin(), false) then
    return null;
  end if;
  v_plan := zeus_byggplan_gallande(p_projekt);
  if v_plan is null then return null; end if;
  v_kv := zeus_projektslut_kvitton_390(p_projekt, v_plan);
  return jsonb_build_object('plan_id', v_plan, 'kravs', (v_kv ->> 'kravs')::int,
    'klara', jsonb_array_length(coalesce(v_kv -> 'klara', '[]'::jsonb)),
    'saknas', jsonb_array_length(coalesce(v_kv -> 'saknas', '[]'::jsonb)),
    'slutlig_mergad_sha', v_kv ->> 'slutlig_mergad_sha');
end $$;

-- Tabellen får typen produktbevis. Vyn visar den som byggplan_klar (kontraktets typer i
-- contracts/views/zeus_fasgrind_status.row.schema.json och Kommandobryggans validering ändras inte; rubriken skiljer dem).
alter table public.zeus_fasgrind drop constraint zeus_fasgrind_typ_check;
alter table public.zeus_fasgrind add constraint zeus_fasgrind_typ_check
  check (typ = any (array['byggplan_klar', 'intakt_verifierad', 'mal_natt', 'inga_kill', 'manuellt', 'produktbevis']));
insert into public.zeus_fasgrind(id, typ, rubrik, till_steg, obligatorisk)
values ('f4100000-0000-4000-8000-000000000410', 'produktbevis', 'Fullt leveranskvitto för varje del på samma release (410)', 3, true);

create or replace view public.zeus_fasgrind_status with (security_invoker = true) as
 WITH p AS (
         SELECT bp.id,
            bp.status,
            bp.phase,
            zeus_fas_steg(bp.phase) AS steg
           FROM board_projects bp
          WHERE (bp.status <> 'dödad'::text)
        ), kill AS (
         SELECT x.project_id,
            array_agg(x.orsak ORDER BY x.orsak) AS utlosta
           FROM ( SELECT m.project_id,
                    ((('Milstolpe '::text || m.titel) || ': '::text) || m.kill_orsak) AS orsak
                   FROM zeus_milstolpar_status m
                  WHERE m.kill_utlost
                UNION ALL
                 SELECT s.project_id,
                        CASE k.k
                            WHEN 'ingen_intakt'::text THEN 'Stoppkriterium: ingen verifierad intäkt'::text
                            WHEN 'lag_intakt'::text THEN 'Stoppkriterium: låg intäkt'::text
                            ELSE ('Stoppkriterium: '::text || k.k)
                        END AS "case"
                   FROM (zeus_projekt_status s
                     CROSS JOIN LATERAL unnest(s.stoppkriterier) k(k))
                  WHERE (k.k <> 'ingen_efterfragan'::text)) x
          GROUP BY x.project_id
        ), fakta AS (
         SELECT p_1.id AS project_id,
            COALESCE(ps.intakt_verifierad_sek, (0)::numeric) AS intakt,
            pl.version AS plan_version,
            pl.delar AS plan_delar,
            pl.godkanda AS plan_godkanda,
            pm.mal,
            pm.varde,
            COALESCE(pm.verifierad, false) AS mal_verifierad,
            kill.utlosta,
            pb.klara AS plan_kvitton,
            pb.slutlig AS plan_slutlig,
            km.n AS kill_satta
           FROM ((((p p_1
             LEFT JOIN zeus_projekt_status ps ON ((ps.project_id = p_1.id)))
             LEFT JOIN LATERAL ( SELECT b.version,
                    jsonb_array_length(b.delar) AS delar,
                    ( SELECT count(*) AS count
                           FROM jsonb_array_elements(b.delar) d(value)
                          WHERE (EXISTS ( SELECT 1
                                   FROM zeus_byggorder o
                                  WHERE ((o.plan_id = b.id) AND (o.del_nr = ((d.value ->> 'nr'::text))::integer) AND (o.status = 'godkand'::text))))) AS godkanda
                   FROM zeus_byggplaner b
                  WHERE (b.id = zeus_byggplan_gallande(p_1.id))) pl ON (true))
             LEFT JOIN zeus_projekt_mal pm ON ((pm.project_id = p_1.id)))
             LEFT JOIN kill ON ((kill.project_id = p_1.id)))
             LEFT JOIN LATERAL ( SELECT ((x.j ->> 'klara'::text))::integer AS klara,
                    (x.j ->> 'slutlig_mergad_sha'::text) AS slutlig
                   FROM ( SELECT zeus_produktbevis_410(p_1.id) AS j) x) pb ON (true)
             LEFT JOIN LATERAL ( SELECT count(*) AS n
                   FROM zeus_milstolpar ms
                  WHERE (ms.project_id = p_1.id)) km ON (true)
        ), krav AS (
         SELECT p_1.id AS project_id,
            s.n AS till_steg,
            g.id AS krav_id,
            g.typ,
            g.rubrik,
            g.obligatorisk,
            NULL::text AS m_status,
            NULL::text AS bevis_text,
            NULL::text AS bevis_kalla,
            NULL::timestamp with time zone AS uppfylld_at
           FROM ((p p_1
             CROSS JOIN generate_series(1, 5) s(n))
             JOIN zeus_fasgrind g ON (((g.project_id IS NULL) AND (COALESCE(g.till_steg, s.n) = s.n))))
        UNION ALL
         SELECT g.project_id,
            g.till_steg,
            g.id,
            g.typ,
            g.rubrik,
            g.obligatorisk,
            NULL::text,
            g.bevis_text,
            g.bevis_kalla,
            g.uppfylld_at
           FROM (zeus_fasgrind g
             JOIN p p_1 ON ((p_1.id = g.project_id)))
        UNION ALL
         SELECT m.project_id,
            m.till_steg,
            m.id,
            'milstolpe_nadd'::text,
            ('Milstolpe nådd: '::text || m.titel),
            true,
            m.status,
            m.bevis_text,
            m.bevis_kalla,
            m.markerad_at
           FROM ((zeus_milstolpar m
             JOIN zeus_initiativ i ON ((i.id = m.initiativ_id)))
             JOIN p p_1 ON ((p_1.id = m.project_id)))
          WHERE ((m.till_steg IS NOT NULL) AND (m.status <> 'stoppad'::text) AND (i.status <> 'stoppat'::text))
        ), utfall AS (
         SELECT k.project_id,
            k.till_steg,
            k.krav_id,
            k.typ,
            k.rubrik,
            k.obligatorisk,
            k.m_status,
            k.bevis_text,
            k.bevis_kalla,
            k.uppfylld_at,
            f.intakt,
            f.plan_version,
            f.plan_delar,
            f.plan_godkanda,
            f.mal,
            f.varde,
            f.mal_verifierad,
            f.utlosta,
            f.plan_kvitton,
            f.plan_slutlig,
            f.kill_satta,
                CASE k.typ
                    WHEN 'byggplan_klar'::text THEN COALESCE(((f.plan_delar > 0) AND (f.plan_godkanda = f.plan_delar)), false)
                    WHEN 'produktbevis'::text THEN COALESCE(((f.plan_delar > 0) AND (f.plan_kvitton = f.plan_delar) AND (f.plan_slutlig IS NOT NULL)), false)
                    WHEN 'intakt_verifierad'::text THEN (f.intakt > (0)::numeric)
                    WHEN 'mal_natt'::text THEN COALESCE((f.mal_verifierad AND ((f.varde)::numeric >= f.mal)), false)
                    WHEN 'inga_kill'::text THEN (f.utlosta IS NULL)
                    WHEN 'manuellt'::text THEN (k.uppfylld_at IS NOT NULL)
                    WHEN 'milstolpe_nadd'::text THEN (k.m_status = 'nadd'::text)
                    ELSE false
                END AS ok
           FROM (krav k
             JOIN fakta f ON ((f.project_id = k.project_id)))
        )
 SELECT u.project_id,
    p.steg,
    u.till_steg,
    COALESCE((u.till_steg = (p.steg + 1)), false) AS nasta,
    u.krav_id,
        CASE
            WHEN (u.typ = 'produktbevis'::text) THEN 'byggplan_klar'::text
            ELSE u.typ
        END AS typ,
    u.rubrik,
    u.obligatorisk,
    u.ok AS uppfylld,
        CASE u.typ
            WHEN 'byggplan_klar'::text THEN COALESCE((((((('Plan v'::text || u.plan_version) || ': '::text) || u.plan_godkanda) || ' av '::text) || u.plan_delar) || ' delar godkända'::text), 'Ingen godkänd byggplan'::text)
            WHEN 'produktbevis'::text THEN COALESCE(((((((('Plan v'::text || u.plan_version) || ': '::text) || COALESCE(u.plan_kvitton, 0)) || ' av '::text) || u.plan_delar) || ' delar med fullt leveranskvitto'::text) ||
            CASE
                WHEN (u.plan_slutlig IS NULL) THEN ', ingen gemensam release'::text
                ELSE (' på release '::text || "left"(u.plan_slutlig, 12))
            END), 'Ingen godkänd byggplan'::text)
            WHEN 'intakt_verifierad'::text THEN (('Verifierad intäkt '::text || round(u.intakt, 2)) || ' kr'::text)
            WHEN 'mal_natt'::text THEN
            CASE
                WHEN (u.mal IS NULL) THEN 'Inget mätbart mål satt'::text
                WHEN (NOT u.mal_verifierad) THEN (('Målet '::text || u.mal) || ' saknar verifierad källa'::text)
                ELSE ((('Värde '::text || COALESCE((u.varde)::text, 'okänt'::text)) || ' av målet '::text) || u.mal)
            END
            WHEN 'inga_kill'::text THEN COALESCE(array_to_string(u.utlosta, ' · '::text),
            CASE
                WHEN (COALESCE(u.kill_satta, (0)::bigint) = 0) THEN 'Inga utlösta (inga kill-kriterier satta)'::text
                ELSE 'Inga utlösta'::text
            END)
            WHEN 'manuellt'::text THEN COALESCE(u.bevis_text,
            CASE
                WHEN u.ok THEN 'Bevis inlagt'::text
                ELSE 'Bevis saknas'::text
            END)
            WHEN 'milstolpe_nadd'::text THEN
            CASE u.m_status
                WHEN 'nadd'::text THEN COALESCE(u.bevis_text, 'Nådd'::text)
                WHEN 'utlost'::text THEN 'Kill-kriteriet är utlöst'::text
                ELSE 'Inte nådd än'::text
            END
            ELSE NULL::text
        END AS bevis,
        CASE u.typ
            WHEN 'byggplan_klar'::text THEN 'zeus_byggorder'::text
            WHEN 'produktbevis'::text THEN 'zeus_projekt_leveranskvitton'::text
            WHEN 'intakt_verifierad'::text THEN 'board_revenue'::text
            WHEN 'mal_natt'::text THEN 'zeus_projekt_mal'::text
            WHEN 'inga_kill'::text THEN 'zeus_milstolpar, zeus_projekt_status'::text
            ELSE u.bevis_kalla
        END AS kalla,
        CASE
            WHEN u.ok THEN u.uppfylld_at
            ELSE NULL::timestamp with time zone
        END AS uppfylld_at
   FROM (utfall u
     JOIN p ON ((p.id = u.project_id)));

-- ================================================================ 390:s steg: fyra exakta textersättningar
do $steg410$
declare
  f regprocedure := 'public.zeus_projektledare_steg_390(uuid)'::regprocedure;
  src text := pg_get_functiondef('public.zeus_projektledare_steg_390(uuid)'::regprocedure);
  g1 constant text := $g1$    select b.id into v_agarbeslut from public.zeus_agarbeslut b
     where b.project_id = p_projekt and b.status = 'vantar' and b.beslutsklass = 'affar'
       and (b.byggplan_id is null or exists (select 1 from public.zeus_byggplaner pl
         where pl.id = b.byggplan_id and pl.project_id = p_projekt and pl.status in ('forslag', 'godkand', 'klar')))
     order by b.skapad_at, b.id limit 1 for update nowait;$g1$;
  n1 constant text := $n1$    -- 410: bara ett kort som gäller allt (okand) eller som projektledaren redan väntar på stoppar hela steget.
    v_agarbeslut := public.zeus_projektledare_agargrind_410(p_projekt, p.id, a.agarbeslut_id);$n1$;
  g2 constant text := $g2$        v_order := public.zeus_byggorder_nasta(p_projekt);$g2$;
  n2 constant text := $n2$        -- 410: ett kort för just denna plan, pengar eller okand stoppar ordern, inte projektledaren.
        v_agarbeslut := public.zeus_projektledare_sparr_410(p_projekt, 'bygge', p.id);
        if v_agarbeslut is not null then
          a.lage := 'vantar_agare'; a.agarbeslut_id := v_agarbeslut; a.nasta_at := v_poll;
          a.orsak := 'byggorder_vantar_pa_agarbeslut_410';
          exit overgang;
        end if;
        v_order := public.zeus_byggorder_nasta(p_projekt);$n2$;
  g3 constant text := $g3$      a.orsak := 'godkand_plan_for_aktuella_krav_saknas';$g3$;
  n3 constant text := $n3$      a.orsak := case when p.id is null then public.zeus_projektledare_fore_plan_410(p_projekt)
                      else 'godkand_plan_for_aktuella_krav_saknas' end;$n3$;
  g4 constant text := $g4$      a.orsak := coalesce(v_slutbevis ->> 'orsak', 'projektets_slutverifiering_saknas');$g4$;
  n4 constant text := $n4$      a.orsak := coalesce(v_slutbevis ->> 'orsak', 'projektets_slutverifiering_saknas');
      perform public.zeus_projektledare_slutbevis_hinder_410(p_projekt, p.id, a.orsak, a.nasta_at,
        (v_slutbevis ->> 'arende_id')::uuid);$n4$;
  acl text := (select coalesce(proacl::text, '') from pg_proc where oid = 'public.zeus_projektledare_steg_390(uuid)'::regprocedure);
begin
  if (length(src) - length(replace(src, g1, ''))) / length(g1) <> 1
     or (length(src) - length(replace(src, g2, ''))) / length(g2) <> 1
     or (length(src) - length(replace(src, g3, ''))) / length(g3) <> 1
     or (length(src) - length(replace(src, g4, ''))) / length(g4) <> 1 then
    raise exception '410: 390:s steg har inte exakt en förekomst av varje ersatt rad';
  end if;
  execute replace(replace(replace(replace(src, g1, n1), g2, n2), g3, n3), g4, n4);
  if md5(pg_get_functiondef(f)) is distinct from '6742daf2ff1ec8d81d44301cc8607157' then
    raise exception '410: oväntad zeus_projektledare_steg_390 efter ändring (md5 %)', md5(pg_get_functiondef(f));
  end if;
  if (select coalesce(proacl::text, '') from pg_proc where oid = f) is distinct from acl then
    raise exception '410: rättigheterna på 390:s steg ändrades';
  end if;
end $steg410$;

-- ================================================================ tre äldre självtester: lanseringsfrågan
-- 230, 253 (före 261) och 262 prövar att steget till Lansering blir en fråga när planens ordrar är godkända. Med 410 kräver
-- Lansering också produktbevis, som deras fixturer inte har (och inte ska skriva: ingen fixtur skriver ett positivt
-- leveranskvitto). I deras tillbakarullade delblock görs 410:s globala krav icke-obligatoriskt, så att de prövar fasstegets
-- mekanik som förut. Produktbeviset prövas i tests/db/projektledare_fore_plan_410.sql. En exakt ersättning per funktion.
do $sjalvtester410$
declare
  r record;
  src text;
  ny text;
  acl text;
  inlagg constant text := E'-- 410: fasstegets mekanik; produktbeviset prövas i 410:s prov (delblocket rullas tillbaka).\n'
    || $i$update zeus_fasgrind set obligatorisk = false where id = 'f4100000-0000-4000-8000-000000000410';$i$ || E'\n';
begin
  for r in select * from (values
      ('public.zeus_selftest_nasta_steg_230()', 'e3cc4b489342a51bc412ad43b7adb7db', '6916a43690b65a0d66ce1467744ccf00', '        ',
       $a$        perform set_config('request.jwt.claims', agent_claims, true);
        r := zeus_steg_auto(p);
        perform set_config('request.jwt.claims', '', true);
        if r ->> 'status' <> 'fraga' then
          msg := 'steget till Lansering gav ingen fråga: ' || r::text;$a$),
      ('public.zeus_fore261_selftest_beslutsrouting_253()', '74c69c71fada0d9d5f501d6f036fa642', '9c141494b9275ced6dbf02b7735b746b', '      ',
       $a$      update zeus_agarbeslut set status = 'inaktuell', besvarad_at = now() where project_id = p and status = 'vantar';
      perform set_config('request.jwt.claims', agent_claims, true);
      r := zeus_steg_auto(p);$a$),
      ('public.zeus_selftest_beteende_262()', '7223b57880556cbe851de2f12ffcee18', '8530c7101e9bf544333827fc556799c8', '      ',
       $a$      perform set_config('request.jwt.claims', agent_claims, true);
      r := zeus_steg_auto(p);
      perform set_config('request.jwt.claims', '', true);
      if zeus_steg_auto_max() <> 2 then$a$)) x(fn, fore, efter, indrag, ankare) loop
    src := pg_get_functiondef(to_regprocedure(r.fn));
    if md5(src) is distinct from r.fore then
      raise exception '410: okänd källa för % (md5 %). Ingenting ändrat.', r.fn, md5(src);
    end if;
    if (length(src) - length(replace(src, r.ankare, ''))) / length(r.ankare) <> 1 then
      raise exception '410: % har inte exakt en förekomst av ankaret', r.fn;
    end if;
    acl := (select coalesce(proacl::text, '') from pg_proc where oid = to_regprocedure(r.fn));
    ny := r.indrag || replace(inlagg, E'\n', E'\n' || r.indrag);
    ny := left(ny, length(ny) - length(r.indrag));
    execute replace(src, r.ankare, ny || r.ankare);
    if md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter then
      raise exception '410: oväntad % efter ändring (md5 %)', r.fn, md5(pg_get_functiondef(to_regprocedure(r.fn)));
    end if;
    if (select coalesce(proacl::text, '') from pg_proc where oid = to_regprocedure(r.fn)) is distinct from acl then
      raise exception '410: rättigheterna på % ändrades', r.fn;
    end if;
  end loop;
end $sjalvtester410$;

-- 388:s självtest låser källan (md5 av prosrc) för 230:s och 262:s självtester: de två värdena byts mot 410:s.
do $g0388$
declare
  f regprocedure := 'public.zeus_selftest_g0_388()'::regprocedure;
  src text := pg_get_functiondef('public.zeus_selftest_g0_388()'::regprocedure);
  acl text := (select coalesce(proacl::text, '') from pg_proc where oid = 'public.zeus_selftest_g0_388()'::regprocedure);
begin
  if md5(src) is distinct from '87854081a2b0cb24c9881ba57562c62f'
     or (length(src) - length(replace(src, '941d49cacae9f1c89c01ddeda4b28f6a', ''))) / 32 <> 1
     or (length(src) - length(replace(src, '7e4298251107c0658dfd6fd57416df7d', ''))) / 32 <> 1 then
    raise exception '410: okänd källa för zeus_selftest_g0_388. Ingenting ändrat.';
  end if;
  execute replace(replace(src, '941d49cacae9f1c89c01ddeda4b28f6a', '2cf30613ede1167f1e4c999eac405122'),
                  '7e4298251107c0658dfd6fd57416df7d', '4519614a2573d0013ade1e62d7651a22');
  if md5(pg_get_functiondef(f)) is distinct from '36d34296c8769fe803cd4e980a457769'
     or (select md5(prosrc) from pg_proc where oid = 'public.zeus_selftest_nasta_steg_230()'::regprocedure) <> '2cf30613ede1167f1e4c999eac405122'
     or (select md5(prosrc) from pg_proc where oid = 'public.zeus_selftest_beteende_262()'::regprocedure) <> '4519614a2573d0013ade1e62d7651a22' then
    raise exception '410: oväntad zeus_selftest_g0_388 efter ändring (md5 %)', md5(pg_get_functiondef(f));
  end if;
  if (select coalesce(proacl::text, '') from pg_proc where oid = f) is distinct from acl then
    raise exception '410: rättigheterna på zeus_selftest_g0_388 ändrades';
  end if;
end $g0388$;

-- ================================================================ självtestet (läser bara schemat; inga rader)
create function public.zeus_selftest_projektledare_fore_plan_410()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  return query select '1. 390:s steg'::text,
    md5(pg_get_functiondef('public.zeus_projektledare_steg_390(uuid)'::regprocedure)) = '6742daf2ff1ec8d81d44301cc8607157'
    and (select proacl::text from pg_proc where oid = 'public.zeus_projektledare_steg_390(uuid)'::regprocedure)
        = '{postgres=X/postgres,service_role=X/postgres}',
    'fyra exakta ersättningar, samma rättigheter';
  return query select '2. rättigheter'::text,
    has_function_privilege('service_role', 'public.zeus_projektledare_start_410(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'public.zeus_projektledare_start_410(uuid)', 'execute')
    and not has_function_privilege('anon', 'public.zeus_projektledare_start_410(uuid)', 'execute')
    and has_function_privilege('authenticated', 'public.zeus_produktbevis_410(uuid)', 'execute')
    and not has_function_privilege('anon', 'public.zeus_produktbevis_410(uuid)', 'execute')
    and not has_function_privilege('service_role', 'public.zeus_projektledare_hinder_satt_410(uuid,text,text,text,text,timestamptz,text,text,jsonb)', 'execute')
    and not has_function_privilege('service_role', 'public.zeus_projektledare_agargrind_410(uuid,uuid,uuid)', 'execute')
    and not has_table_privilege('service_role', 'public.zeus_projektledare_hinder_410', 'INSERT,UPDATE,DELETE')
    and not has_table_privilege('service_role', 'public.zeus_projektledare_start_410', 'INSERT,UPDATE,DELETE')
    and not has_table_privilege('anon', 'public.zeus_projektledare_hinder_410', 'SELECT')
    and (select relrowsecurity from pg_class where oid = 'public.zeus_projektledare_hinder_410'::regclass)
    and (select relrowsecurity from pg_class where oid = 'public.zeus_projektledare_start_410'::regclass),
    'start via driftrollen, hinder och start bara genom funktionerna';
  return query select '3. åtgärdsklasser'::text,
    zeus_agarkort_atgardsklass_410('publicering', 'Steg upp: X steg 2 → 3 (Lansering)', null) = 'fas'
    and zeus_agarkort_atgardsklass_410('riktning', 'X', '00000000-0000-0000-0000-000000000410'::uuid) = 'plan'
    and zeus_agarkort_atgardsklass_410('riktning', 'X: ägarens avsikt', null) = 'riktning'
    and zeus_agarkort_atgardsklass_410('annons', 'X', null) = 'annonser'
    and zeus_agarkort_atgardsklass_410('juridik', 'X', null) = 'okand'
    and zeus_agarkort_atgardsklass_410('budget_over_mandat', 'X', null) = 'pengar'
    and zeus_agarkort_atgardsklass_410('takt_larm', 'X', null) = 'teknik'
    and zeus_agarkort_atgardsklass_410('takt_larm', 'X', '00000000-0000-0000-0000-000000000410'::uuid) = 'teknik'
    and not zeus_agarkort_stoppar_410('teknik', null, 'bygge', null)
    and zeus_agarkort_atgardsklass_410(null, 'X', null) = 'okand'
    and not zeus_agarkort_stoppar_410('annonser', null, 'bygge', null)
    and zeus_agarkort_stoppar_410('annonser', null, 'annonser', null)
    and not zeus_agarkort_stoppar_410('fas', null, 'bygge', null)
    and not zeus_agarkort_stoppar_410('riktning', null, 'bygge', '00000000-0000-0000-0000-000000000410'::uuid)
    and zeus_agarkort_stoppar_410('okand', null, 'bygge', null)
    and zeus_agarkort_stoppar_410('plan', '00000000-0000-0000-0000-000000000410'::uuid, 'bygge', '00000000-0000-0000-0000-000000000410'::uuid)
    and not zeus_agarkort_stoppar_410('plan', '00000000-0000-0000-0000-000000000411'::uuid, 'bygge', '00000000-0000-0000-0000-000000000410'::uuid),
    'ett kort stoppar sin egen åtgärdsklass; okand stoppar allt';
  return query select '4. produktbevis'::text,
    exists (select 1 from zeus_fasgrind g where g.id = 'f4100000-0000-4000-8000-000000000410' and g.project_id is null and g.typ = 'produktbevis'
            and g.till_steg = 3 and g.obligatorisk)
    and position('zeus_produktbevis_410' in pg_get_viewdef('public.zeus_fasgrind_status'::regclass)) > 0
    and not exists (select 1 from zeus_fasgrind_status where typ = 'produktbevis')
    and (select reloptions from pg_class where oid = 'public.zeus_fasgrind_status'::regclass) = array['security_invoker=true'],
    'lansering (steg 3) kräver fulla leveranskvitton på samma release';
  return query select '5. okänt är aldrig klart'::text,
    not zeus_projektledare_kriterium_410('00000000-0000-0000-0000-000000000410'::uuid, 'plan_godkand', '{}')
    and not zeus_projektledare_kriterium_410(null, 'baslinje_godkand', '{}')
    and not zeus_projektledare_kriterium_410('00000000-0000-0000-0000-000000000410'::uuid, 'agarbeslut_besvarat', '{}')
    and not zeus_projektledare_kriterium_410('00000000-0000-0000-0000-000000000410'::uuid, 'agarbeslut_besvarat',
      '{"agarbeslut_id": "00000000-0000-0000-0000-000000000411"}')
    and zeus_produktbevis_410('00000000-0000-0000-0000-000000000410'::uuid) is null,
    'ett okänt projekt uppfyller inget kriterium och har inget produktbevis';
end $$;

do $ratt410$
declare
  f text;
begin
  foreach f in array array['zeus_projektledare_kriterium_410(uuid,text,jsonb)', 'zeus_projektledare_hinder_stang_410(uuid)',
      'zeus_projektledare_hinder_satt_410(uuid,text,text,text,text,timestamptz,text,text,jsonb)',
      'zeus_agarkort_atgardsklass_410(text,text,uuid)', 'zeus_agarkort_stoppar_410(text,uuid,text,uuid)',
      'zeus_projektledare_sparr_410(uuid,text,uuid)', 'zeus_projektledare_far_410(uuid,text,uuid)',
      'zeus_projektledare_agargrind_410(uuid,uuid,uuid)', 'zeus_projektledare_fore_plan_410(uuid)',
      'zeus_projektledare_slutbevis_hinder_410(uuid,uuid,text,timestamptz,uuid)', 'zeus_projektledare_start_410(uuid)',
      'zeus_produktbevis_410(uuid)', 'zeus_selftest_projektledare_fore_plan_410()'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated, service_role', f);
  end loop;
end $ratt410$;
grant execute on function public.zeus_projektledare_start_410(uuid) to service_role;
grant execute on function public.zeus_produktbevis_410(uuid) to authenticated, service_role;
