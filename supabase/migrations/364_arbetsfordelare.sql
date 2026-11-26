-- 364: arbetsfördelaren och självständighetsmåttet (Tobias 2026-11-25 cirka 19:45 CET: "ja enig, kör på detta men glöm
-- inte det andra du skall göra", docs/zeus/AGARBESLUT.md). Punkt 2: alla platser fyllda och ett omförsök med en annan
-- modellfamilj när något fallerar. Punkt 4: ett dagligt mått på självständighet i Kommandobryggan.
--
-- Mätt i drift: 17 uppdrag per dygn, en tredjedel fallerar, och [PROJEKT]-uppdraget 5f5f21d6 (firecrawl, arbetsytan
-- projekt) har inte plockats upp sedan 2026-11-24. Orsaken: zeus_moln_nasta_uppdrag (210) väljer bara arbetsytan zeus,
-- datorarbetaren är avstängd (218), och molnflödet zeus-cloud-run.yml tar bara arbetsytan zeus
-- (cloud_runtime.claim_workspaces: projekt kräver ZEUS_PRODUKTER_REPO och ZEUS_BYGGE_UT, som bara det manuella,
-- V5-grindade och riktade zeus-build-live.yml sätter).
--
-- (a) Ett [PROJEKT]-uppdrag från dispatcharna i arbetsytan projekt som ingen exekverare kan ta blir aldrig en molnkörning (att vidga
--     urvalet skulle begära körningar som löparen inte kan ta, och tre sådana på en timme ger starter_uteblir, som
--     stoppar hela molnet) och inte heller en byggorder (en order kräver en godkänd plan, en del och ett eget repo;
--     ett fritt projektmål har ingetdera). zeus_fordelare_projekt_364 avbryter det i stället när det har legat i kö
--     längre än fordelare.ko_max_min, med 261:s mönster (zeus.uppdrag_fn, orsaken i felko_orsak), skriver dess
--     inplanerade tillägg som hinder (143) och öppnar ett ärende, ett per projekt (kalla fordelare, signatur
--     fordelare364:projekt:<projekt>, klass arbete, ansvarig zeus, så att Zeus egen utredning (261) tar det; tabellen
--     tillåter varje ansvarig som matchar ^[a-z_-]{2,40}$). Ärendet säger varför och vad som tar över: byggvägen när en
--     godkänd plan finns, annars planeringen i (b) eller hindret som stoppar den (zeus_nasta_plan_hinder), och hur
--     arbetet återupptas. Ägarens arbete avbryts aldrig: bara uppdrag som dispatcharna har lagt avbryts. Ägarens enda väg
--     till ett [PROJEKT]-uppdrag är godkännandet (zeus_ide_godkann; 081:s trigger lägger det första uppdraget i samma
--     transaktion som mandatet, så created_at = zeus_projektmandat.godkand_at), och ett uppdrag som en riktad körning av
--     zeus-build-live.yml väntar på (en V5-pilot i 167 med uppdraget som bygg_task_id) har en exekverare. En exekverare är
--     en påslagen arbetare med förmågan projekt (131), inte ett namn. Det avbrutna uppdraget startas inte igen.
--     Dispatchen kl. 07:15 (cron-jobbet zeus-projekt-dispatch, 081) och komponentdispatchen onsdag 12:15
--     (zeus-projekt-komponenter, 097) skapar inget nytt [PROJEKT]-uppdrag så länge ingen exekverare kan ta arbetsytan
--     projekt: jobbens kommandon får ett villkor (till exempel 'select zeus_projekt_dispatch() where
--     zeus_projekt_exekverare_finns_364()'; villkoret är ett engångsfilter som prövas före anropet). Jobben ändras med
--     cron.alter_job på sitt id, efter en kontroll av att det är exakt ett jobb per namn, påslaget och ägt av rollen som
--     kör migrationen; efteråt ska det finnas exakt ett jobb per namn. Komponentjobbet får saknas. Funktionerna
--     zeus_projekt_dispatch och zeus_projekt_komponent_dispatch ändras inte, eftersom 343:s självtest binder deras källa.
--     Utan exekverare körs alltså inte heller dispatchens hinderrader för väntande tillägg.
-- (b) zeus_parallelbygge_fyll (212, varje minut) får ett sista steg i ett eget felblock: var tionde minut
--     (zeus_fordelare_logg) körs zeus_fordelare_svep_364. Svepet anropar zeus_byggplan_planera (230) en gång per ledig
--     byggplats (bygge.max_parallel_globalt minus aktiva byggkörningar) tills den inte planerar något mer. Alla
--     befintliga spärrar gäller, eftersom de ligger i planera: bygge.planera_auto, nödstoppet, mandatets byggbudget,
--     byggplanens återstod, ingen plan i förslag eller godkänd, inget planeringsuppdrag på 24 timmar och
--     zeus_nasta_plan_hinder (där baslinjen ingår, 237). Steget ligger efter begäransloopen, så att 342:s låsordning
--     (A, sedan B) är oförändrad, och ett fel stoppar aldrig fyllningen.
-- (c) Omförsök med en annan familj. Triggern zeus_uppdrag_zz_familj_364 (before update, efter 042:s
--     zeus_uppdrag_forsok_guard i namnordning) gäller uppdrag med modellval, alltså en pågående utredning (261:s
--     zeus_utredning, där växelns grind låser modellen). När uppdraget fallerar på grund av modellen
--     (zeus_fordelare_modellfel_364: fordelare.modellfel, utan spärrar) läggs den fallerade familjen till de inblandade
--     och 279/353:s zeus_utredning_valj_modell väljer (anropas bara; 363 äger den). Ger valet en annan familj skrivs
--     låset om (zeus_utredning.leverantor/modell, uteslutna), låset per uppdrag sparas i zeus_familjebyte_364 och
--     uppdraget får ett nytt försök om en minut, också om 042 lade det i felkön. Finns ingen annan familj och har 042 lagt
--     uppdraget för omförsök (tillfälligt fel, status pending), avgör 042 (N-M2). Finns ingen annan familj och ligger
--     uppdraget i felkön, eller fallerar det igen efter bytet, ligger det i felkön och ett ärende öppnas hos claude (signatur
--     fordelare364:familj:<uppdrag>). Efter bytet räknas bara status failed eller ett nytt modellfel som det andra
--     misslyckandet; en omstart eller annan återköning avgör 042 som förut. Byggordrar har redan familjebyte genom
--     199/203 och 339 och omfattas inte.
-- (d) Ett uppdrag som har legat i kö (pending, inte taget, förfallet, inte väntande på beroende, råd eller paus,
--     ingen aktiv molnkörning) längre än fordelare.ko_max_min (standard 30) blir ett ärende (signatur
--     fordelare364:ko:<uppdrag>) med orsaken från zeus_moln_hinder (byggorder: zeus_moln_bygghinder), eller köläget.
--     Ansvarig claude, alltid: ett köärende startar ingen betald utredning (261/269 utreder ärenden hos zeus). Samma
--     mönster som 341: zeus_arende_oppna är idempotent på källa och signatur (ett öppet ärende räknas upp), högst
--     fordelare.max_nya_per_svep nya per svep, och ärendet blir löst när uppdraget inte längre ligger i kö. Har en
--     människa eller en utredning stängt ett ärende för uppdraget medan uppdraget låg kvar i kö öppnas inget nytt (356:s
--     mönster). 364:s egna stängningar räknas inte: ett uppdrag som togs (ärendet löst av 364) och kom i kö igen genom en
--     omstart eller ägarens "kör igen" (042:281) får ett nytt ärende fordelare.ko_max_min efter stängningen (N-M1).
--     Bortre gräns: ett uppdrag i kö över 24 timmar får alltid ett öppet ärende, oavsett tidigare stängningar, högst ett
--     nytt per dygn.
--     Projekt- och familjeärenden stängs (lost) när orsaken försvinner (309:s mönster, zeus_fordelare_stang_364): en
--     exekverare finns eller projektet är inte aktivt, respektive uppdraget har lämnat felkön.
-- (e) Vyn zeus_sjalvstandighet_dygn (security_invoker, bara authenticated läser; RLS släpper bara ägaren): de senaste
--     14 dygnen i Europe/Stockholm med uppdrag skapade, klara, fallerade (felkön) och avbrutna av 364, andel fel, tomma
--     byggplatsminuter (dagens tak bygge.max_parallel_globalt gånger dygnets minuter minus byggkörningarnas minuter;
--     taket är dagens värde eftersom historiken inte sparas), ägarbeslut (besvarade i zeus_agarbeslut) mot Zeus egna
--     beslut (zeus_sjalvandring utom ärenden), och kostnad (växelns logg och molnkörningarna). Varje tabell läses en gång
--     för hela fönstret och grupperas per dag (358:s mönster).
--
-- Ersätts (en exakt textersättning som i 339, så ägare, ACL, säkerhet, volatilitet och search_path står kvar):
--   zeus_parallelbygge_fyll()  527cc0141c0af82cf6be7e3e28740aaf -> ed529829fce0d932640d8c7bab41cf57
-- md5(pg_get_functiondef) i en PG16-kedja i driftens ordning (scripts/isolerat_prov.bas_ordning); driftens värden är
-- inte lästa härifrån. Cron-jobbet zeus-projekt-dispatch: schemat '15 7 * * *' och kommandot
-- 'select zeus_projekt_dispatch()' (081) blir 'select zeus_projekt_dispatch() where zeus_projekt_exekverare_finns_364()';
-- zeus-projekt-komponenter ('15 12 * * 3', 'select zeus_projekt_komponent_dispatch()', 097) på samma sätt. Ett annat
-- schema eller kommando, ett avstängt jobb, ett jobb som en annan roll äger eller fler än ett jobb per namn stoppar allt. Utan cron.job (lokala prov) ändras inget jobb. 042:s zeus_uppdrag_forsok_guard (94fa7c6c5fd7c0236852f7f984c54a2c) ersätts inte men måste ha
-- den källan, eftersom (c) bygger på dess beslut. Okänd källa stoppar allt innan något ändras.
-- Nya inställningar: fordelare.pa, fordelare.ko_max_min, fordelare.max_nya_per_svep, fordelare.modellfel.
-- Självtest: zeus_selftest_arbetsfordelare_364() (rullas tillbaka). Prov: tests/db/arbetsfordelare_364.sh (i
-- tests/db/selftest.sh) och tests/test_migration_364.py. Återställning: supabase/rollback/364_arbetsfordelare.sql.
-- Driftordning: kräver 042, 073, 081, 097, 143, 167, 212, 230, 252, 253, 261 och 341. 363 är inget krav: 364 fungerar med och utan den.

-- ================================================================ 1. källkontroll (före allt; inget ändras vid ett stopp)
do $kalla364$
declare
  r record;
  v text;
begin
  for r in select * from (values
      ('public.zeus_parallelbygge_fyll()', '527cc0141c0af82cf6be7e3e28740aaf', 'ed529829fce0d932640d8c7bab41cf57'),
      ('public.zeus_uppdrag_forsok_guard()', '94fa7c6c5fd7c0236852f7f984c54a2c', '94fa7c6c5fd7c0236852f7f984c54a2c')
    ) x(fn, fore, efter) loop
    if to_regprocedure(r.fn) is null then
      raise exception 'zeus_spärr: 364: % saknas; ingenting ändrat', r.fn;
    end if;
    v := md5(pg_get_functiondef(to_regprocedure(r.fn)));
    if v is distinct from r.fore and v is distinct from r.efter then
      raise exception 'zeus_spärr: 364: okänd källa för % (md5 %); ingenting ändrat', r.fn, v;
    end if;
    if not exists (select 1 from pg_proc p where p.oid = to_regprocedure(r.fn)
                     and pg_get_userbyid(p.proowner) = 'postgres' and p.prosecdef and p.provolatile = 'v'
                     and p.proconfig = array['search_path=public']
                     and coalesce(p.proacl::text, '') = case when r.fn like '%forsok_guard%' then coalesce(p.proacl::text, '')
                                                             else '{postgres=X/postgres}' end) then
      raise exception 'zeus_spärr: 364: oväntad ägare, ACL, security, volatilitet eller search_path för %; ingenting ändrat', r.fn;
    end if;
  end loop;
  if (select count(*) from pg_trigger t where t.tgrelid = 'public.agent_tasks'::regclass and t.tgname = 'zeus_uppdrag_forsok_guard'
        and t.tgfoid = 'public.zeus_uppdrag_forsok_guard()'::regprocedure and t.tgenabled = 'O') <> 1 then
    raise exception 'zeus_spärr: 364: 042:s trigger zeus_uppdrag_forsok_guard saknas eller är avstängd; ingenting ändrat';
  end if;
  -- 081:s och 097:s cron-jobb för dispatcharna, på namn: exakt ett jobb (097:s får saknas), påslaget, ägt av rollen som
  -- kör migrationen (pg_cron:s cron.schedule gör upsert på namn och roll, så ett jobb som en annan roll äger skulle ge ett
  -- andra jobb; därför ändras jobbet med cron.alter_job på sitt id), med 081:s respektive 097:s schema och kommando eller
  -- redan 364:s villkor.
  if to_regclass('cron.job') is not null then
    if to_regprocedure('cron.alter_job(bigint,text,text,text,text,boolean)') is null then
      raise exception 'zeus_spärr: 364: cron.alter_job saknas; ingenting ändrat';
    end if;
    for r in select * from (values
        ('zeus-projekt-dispatch', '15 7 * * *', 'select zeus_projekt_dispatch()', true),
        ('zeus-projekt-komponenter', '15 12 * * 3', 'select zeus_projekt_komponent_dispatch()', false)) j(namn, tid, kommando, kravs) loop
      execute 'select count(*) from cron.job where jobname = $1' into v using r.namn;
      -- pg_cron:s RLS på cron.job visar bara rollens egna jobb för en roll utan BYPASSRLS (superuser, BYPASSRLS eller
      -- tabellens ägare utan FORCE ser alla). Ser rollen alla jobb är "finns 0 gånger" säkert; annars kan jobbet ägas av en
      -- annan roll och vara dolt.
      if v = '0' then
        if (select r2.rolsuper or r2.rolbypassrls or (c.relowner = r2.oid and not c.relforcerowsecurity) or not c.relrowsecurity
              from pg_roles r2, pg_class c where r2.rolname = current_user and c.oid = 'cron.job'::regclass) then
          continue when not r.kravs;
          raise exception 'zeus_spärr: 364: cron-jobbet % finns 0 gånger (rollen % ser alla jobb i cron.job); ingenting ändrat', r.namn, current_user;
        elsif r.kravs then
          raise exception 'zeus_spärr: 364: cron-jobbet % finns 0 gånger för rollen %: rollen har inte BYPASSRLS, så pg_cron:s RLS döljer jobb som en annan roll äger; jobbet kan finnas och ägas av en annan roll. Läs select jobid, jobname, username, active from cron.job som en roll som ser alla jobb; ingenting ändrat', r.namn, current_user;
        else
          -- Komponentjobbet får saknas, men här går det inte att avgöra om det saknas eller ägs av en annan roll.
          raise warning '364: cron-jobbet % syns inte för rollen % (ingen BYPASSRLS, pg_cron:s RLS): det saknas eller ägs av en annan roll och ändras inte; kontrollera cron.job före drift', r.namn, current_user;
          continue;
        end if;
      end if;
      if v <> '1' then
        raise exception 'zeus_spärr: 364: cron-jobbet % finns % gånger; ingenting ändrat', r.namn, v;
      end if;
      execute 'select count(*) from cron.job where jobname = $1 and active and username = current_user' into v using r.namn;
      if v <> '1' then
        raise exception 'zeus_spärr: 364: cron-jobbet % är avstängt eller ägs av en annan roll än %; ingenting ändrat', r.namn, current_user;
      end if;
      execute 'select count(*) from cron.job where jobname = $1 and schedule = $2 and command in ($3, $3 || '' where zeus_projekt_exekverare_finns_364()'')'
        into v using r.namn, r.tid, r.kommando;
      if v <> '1' then
        raise exception 'zeus_spärr: 364: cron-jobbet % har inte sitt schema och kommando (081/097); ingenting ändrat', r.namn;
      end if;
    end loop;
  end if;
  if to_regprocedure('public.zeus_utredning_valj_modell(jsonb)') is null
     or to_regprocedure('public.zeus_utredning_inblandade(uuid)') is null
     or to_regprocedure('public.zeus_byggplan_planera()') is null
     or to_regprocedure('public.zeus_nasta_plan_hinder(uuid)') is null
     or to_regprocedure('public.zeus_moln_hinder(uuid)') is null
     or to_regprocedure('public.zeus_moln_bygghinder(uuid)') is null
     or to_regprocedure('public.zeus_arende_oppna(jsonb)') is null
     or to_regprocedure('public.zeus_arende_uppdatera(uuid,text,text,text,text)') is null
     or to_regprocedure('public.zeus_projekt_tillagg_handelse(bigint,text,uuid,integer,text,text,text)') is null
     or to_regprocedure('public.zeus_projekt_tillagg_senaste(bigint)') is null
     or to_regprocedure('public.zeus_projekt_pausar(uuid)') is null
     or to_regprocedure('public.zeus_uppdrag_vantar(uuid)') is null
     or to_regprocedure('public.zeus_rad_domaren_vantar(uuid)') is null
     or to_regprocedure('public.zeus_rad_board_vantar(uuid)') is null
     or to_regclass('public.zeus_utredning') is null or to_regclass('public.zeus_arende') is null
     or to_regclass('public.zeus_byggorder') is null or to_regclass('public.zeus_moln_korningar') is null
     or to_regclass('public.zeus_projektmandat') is null or to_regclass('public.zeus_v5_piloter') is null
     or to_regclass('public.zeus_agarbeslut') is null or to_regclass('public.zeus_sjalvandring') is null then
    raise exception 'zeus_spärr: 364 kräver 073, 143, 167, 230, 252, 253 och 261 (mandaten, V5-piloterna, planeringen, molnets hinder, ärendena, tilläggen och utredningen); ingenting ändrat';
  end if;
  -- Nya objekt: saknas, eller har exakt 364:s källa.
  for r in select * from (values
      ('public.zeus_projekt_exekverare_finns_364()', 'f9e23b654a42082a40db755145bf2aad'),
      ('public.zeus_fordelare_modellfel_364(text)', '7ac663a40c4757314a827d54017a2e58'),
      ('public.zeus_fordelare_lediga_364()', '415cad9921dfc764216cfeab6357f3f2'),
      ('public.zeus_fordelare_avbrytbart_364(uuid)', 'f2185be5fc6c29d55fd93f9aee6d4ad8'),
      ('public.zeus_fordelare_projekt_364()', '3170ca213845fe1a7b2dcdf304e049ae'),
      ('public.zeus_fordelare_planera_364()', '2ff878f94cb1bd5dca3f9165c5cfd6b3'),
      ('public.zeus_fordelare_ko_364()', '14d32b16b9ea9c1ca067b53c9cbc262c'),
      ('public.zeus_fordelare_stang_364()', '41a334df1fbbd90961f2eed52e072969'),
      ('public.zeus_fordelare_svep_364()', '0410e5fa8a3bab7fd4d9959b1e545f42'),
      ('public.zeus_uppdrag_familj_364()', '648a365d94315909222862d5f28f1888'),
      ('public.zeus_selftest_arbetsfordelare_364()', '9430033273e70e3634cdfb45eef0d032')) x(fn, efter) loop
    if to_regprocedure(r.fn) is not null and md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter then
      raise exception 'zeus_spärr: 364: okänd källa för %; ingenting ändrat', r.fn;
    end if;
  end loop;
  if exists (select 1 from pg_trigger t where t.tgrelid = 'public.agent_tasks'::regclass and t.tgname = 'zeus_uppdrag_zz_familj_364'
               and t.tgfoid <> coalesce(to_regprocedure('public.zeus_uppdrag_familj_364()'), 0)) then
    raise exception 'zeus_spärr: 364: en annan trigger heter zeus_uppdrag_zz_familj_364; ingenting ändrat';
  end if;
end $kalla364$;

-- ================================================================ 2. inställningar och tabeller
insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('fordelare.pa', 'true', 'true', 'bool', null, null, null, null,
   'På: arbetsfördelaren (364) avbryter [PROJEKT]-uppdrag som ingen exekverare kan ta, planerar projekt när byggplatser är lediga, byter modellfamilj när en utredning fallerar på modellen och gör uppdrag som legat för länge i kö till ärenden. Av: inget av det.'),
  ('fordelare.ko_max_min', '30', '30', 'heltal', 5, 1440, null, 'minuter',
   'Så länge ett uppdrag får ligga i kö utan att någon tar det innan arbetsfördelaren (364) gör det till ett ärende med orsaken.'),
  ('fordelare.max_nya_per_svep', '10', '10', 'heltal', 1, 100, null, null,
   'Högst så många nya köärenden per svep i arbetsfördelaren (364); resten tas nästa svep.'),
  ('fordelare.modellfel', to_jsonb('HTTP [0-9]{3}|overloaded|rate.?limit|insufficient_(quota|balance)|model_invalid|not_found_error|provider_error|max_tokens|slutade utan att anropa klar|blev inte klar på [0-9]+ varv'::text),
   to_jsonb('HTTP [0-9]{3}|overloaded|rate.?limit|insufficient_(quota|balance)|model_invalid|not_found_error|provider_error|max_tokens|slutade utan att anropa klar|blev inte klar på [0-9]+ varv'::text),
   'text', null, null, null, null,
   'Reguljärt uttryck (skiftlägesokänsligt) för fel som beror på modellen; arbetsfördelaren (364) byter då modellfamilj för en utredning. Spärrar (zeus_spärr, vaxel_spärr, budget_spärr) räknas aldrig.')
on conflict (nyckel) do nothing;

create table if not exists public.zeus_fordelare_logg (
  id bigint generated always as identity primary key,
  at timestamptz not null default now(),
  resultat jsonb not null default '{}'::jsonb
);
create index if not exists zeus_fordelare_logg_at on public.zeus_fordelare_logg (at);
alter table public.zeus_fordelare_logg enable row level security;
drop policy if exists zeus_fordelare_logg_agaren on public.zeus_fordelare_logg;
create policy zeus_fordelare_logg_agaren on public.zeus_fordelare_logg for select to authenticated using (public.is_admin());
revoke all on public.zeus_fordelare_logg from public, anon, authenticated, service_role;  -- bara databasens funktioner läser och skriver

create table if not exists public.zeus_familjebyte_364 (
  id bigint generated always as identity primary key,
  task_id uuid not null references public.agent_tasks(id) on delete cascade,
  utredning_id uuid references public.zeus_utredning(id) on delete set null,
  forsok int not null,
  fran_familj text not null,
  fran_modell text not null,
  till_familj text,
  till_modell text,
  fel text check (fel is null or length(fel) <= 300),
  skapad_at timestamptz not null default now(),
  unique (task_id, forsok)
);
alter table public.zeus_familjebyte_364 enable row level security;
drop policy if exists zeus_familjebyte_364_agaren on public.zeus_familjebyte_364;
create policy zeus_familjebyte_364_agaren on public.zeus_familjebyte_364 for select to authenticated using (public.is_admin());
revoke all on public.zeus_familjebyte_364 from public, anon, authenticated, service_role;  -- bara databasens funktioner läser och skriver

-- ================================================================ 3. hjälpare
-- Finns en påslagen exekverare som kan ta arbetsytan projekt? En arbetare med förmågan projekt (131: zeus-produkter
-- utcheckat; datorarbetaren rapporterar den), inte på namn: en arbetare utan förmågan (till exempel en kodarbetare utan
-- zeus-produkter) räknas inte. Molnet (zeus-cloud) räknas inte här: zeus-cloud-run.yml tar bara arbetsytan zeus, och
-- förmågan projekt får molnet bara under en riktad körning av zeus-build-live.yml (cloud_capabilities), som alltid gäller
-- ett enda uppdrag med en V5-pilot (167, zeus_v5_piloter.bygg_task_id); det prövas per uppdrag i (a).
create or replace function public.zeus_projekt_exekverare_finns_364()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from agent_workers w
                  where w.enabled and w.name <> 'zeus-cloud' and 'projekt' = any(coalesce(w.capabilities, '{}')))
$$;
revoke all on function public.zeus_projekt_exekverare_finns_364() from public, anon, authenticated, service_role;

-- Felet beror på modellen (fordelare.modellfel), aldrig en spärr. Ett ogiltigt uttryck ger false.
create or replace function public.zeus_fordelare_modellfel_364(p_fel text)
returns boolean language plpgsql stable set search_path = public as $$
begin
  if p_fel is null or p_fel ~* '(zeus_spärr|vaxel_spärr|budget_spärr|avbrutet av omstart|avvecklat schema)' then
    return false;
  end if;
  return p_fel ~* coalesce(zeus_installning('fordelare.modellfel') #>> '{}', 'HTTP [0-9]{3}');
exception when others then
  return false;
end $$;
revoke all on function public.zeus_fordelare_modellfel_364(text) from public, anon, authenticated, service_role;

-- Lediga byggplatser: 212:s globala tak minus byggkörningar som är begärda eller startade.
create or replace function public.zeus_fordelare_lediga_364()
returns int language sql stable security definer set search_path = public as $$
  select greatest(0, coalesce((zeus_installning('bygge.max_parallel_globalt') #>> '{}')::int, 4)
                     - (select count(*)::int from zeus_moln_korningar k
                         where k.status in ('begard', 'startad') and k.byggorder_id is not null))
$$;
revoke all on function public.zeus_fordelare_lediga_364() from public, anon, authenticated, service_role;

-- Får (a) avbryta uppdraget? Bara uppdrag som dispatcharna har lagt (081/210:s zeus_projekt_dispatch 07:15 och 097:s
-- komponentdispatch, båda genom zeus_projekt_uppdrag från cron). Ägarens enda väg till ett [PROJEKT]-uppdrag är
-- godkännandet: zeus_ide_godkann lägger mandatet, och 081:s trigger zeus_projekt_folj_mandat lägger det första uppdraget i
-- samma transaktion, alltså med created_at = zeus_projektmandat.godkand_at (båda now(); 073:s zeus_ide_guard låter
-- ingen ändra mandatet efteråt). Det uppdraget avbryts aldrig. En riktad körning av zeus-build-live.yml (en V5-pilot i 167
-- med uppdraget som bygg_task_id som inte är avslutad) är en exekverare för just det uppdraget.
create or replace function public.zeus_fordelare_avbrytbart_364(p_task uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from agent_tasks a where a.id = p_task)
     and not exists (select 1 from agent_tasks a join zeus_projektmandat pm on pm.project_id = a.projekt_id
                      where a.id = p_task and pm.godkand_at = a.created_at)
     and not exists (select 1 from zeus_v5_piloter vp where vp.bygg_task_id = p_task
                       and vp.lage in ('bygge', 'dispatch_reserverad', 'dispatch_bunden'))
$$;
revoke all on function public.zeus_fordelare_avbrytbart_364(uuid) from public, anon, authenticated, service_role;

-- ================================================================ 4. (a) [PROJEKT]-uppdrag som ingen exekverare kan ta
create or replace function public.zeus_fordelare_projekt_364()
returns int language plpgsql security definer set search_path = public as $$
declare
  t record;
  n int := 0;
  k int;
  v_min int := greatest(coalesce((zeus_installning('fordelare.ko_max_min') #>> '{}')::int, 30), 1);
  v_vag text;
  v_namn text;
  v_hinder text;
begin
  if zeus_projekt_exekverare_finns_364() then
    return 0;  -- en exekverare kan ta arbetsytan projekt; (d) säger till om uppdraget ändå blir liggande
  end if;
  for t in select a.id, a.projekt_id, a.projekt_typ, a.goal, a.created_at
             from agent_tasks a join zeus_workspaces w on w.id = a.workspace_id
            where w.slug = 'projekt' and a.status = 'pending' and a.claimed_by is null
              and a.goal like '[TEXTLÄGE] [PROJEKT]%'
              and a.created_at < now() - make_interval(mins => v_min)
              and not exists (select 1 from zeus_byggorder o where o.task_id = a.id)
              and not exists (select 1 from zeus_moln_korningar m where m.task_id = a.id and m.status in ('begard', 'startad'))
              and not (a.projekt_id is not null and zeus_projekt_pausar(a.projekt_id))
              and zeus_fordelare_avbrytbart_364(a.id)  -- bara dispatchens uppdrag, inget som en riktad körning väntar på
            order by a.created_at
            for update of a skip locked loop
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks
       set status = 'cancelled', i_felko = false, completed_at = coalesce(completed_at, now()),
           felko_orsak = left(coalesce(felko_orsak || ' ', '')
                              || 'Avbrutet av arbetsfördelaren (364): ingen exekverare kan ta arbetsytan projekt.', 2000)
     where id = t.id and status = 'pending' and claimed_by is null;
    get diagnostics k = row_count;
    perform set_config('zeus.uppdrag_fn', '', true);
    continue when k = 0;
    n := n + 1;
    -- 143: tillägg som var inplanerade i uppdraget väntar igen, med orsaken.
    perform zeus_projekt_tillagg_handelse(h.tillagg_id, 'hinder', null, h.kravversion, null, null,
              '[exekverare] Uppdraget avbröts av arbetsfördelaren (364): ingen exekverare kan ta arbetsytan projekt.')
       from (select distinct i.tillagg_id, (zeus_projekt_tillagg_senaste(i.tillagg_id)).kravversion as kravversion,
                    (zeus_projekt_tillagg_senaste(i.tillagg_id)).status as status,
                    (zeus_projekt_tillagg_senaste(i.tillagg_id)).task_id as task_id
               from zeus_projekt_krav_innehall i where i.project_id = t.projekt_id) h
      where h.status = 'inplanerad' and h.task_id = t.id;
    select name into v_namn from board_projects where id = t.projekt_id;
    v_hinder := case when t.projekt_id is not null then zeus_nasta_plan_hinder(t.projekt_id) end;
    v_vag := case
      when exists (select 1 from zeus_byggplaner pl where pl.project_id = t.projekt_id and pl.status = 'godkand')
        then 'Projektet har en godkänd byggplan: byggordrarna går molnets byggväg (188/212) och tar över arbetet.'
      when v_hinder is not null
        then 'Projektet saknar godkänd byggplan och planeringen hindras: ' || v_hinder
      else 'Projektet saknar godkänd byggplan: arbetsfördelaren (364) låter zeus_byggplan_planera planera det när en byggplats är ledig och planeringens spärrar (bygge.planera_auto, mandat, baslinje, budget) tillåter.' end;
    perform zeus_arende_oppna(jsonb_build_object(
      'klass', 'arbete', 'kalla', 'fordelare', 'ansvarig', 'zeus',
      'signatur', 'fordelare364:projekt:' || coalesce(t.projekt_id::text, t.id::text),
      'project_id', t.projekt_id, 'task_id', t.id,
      'rubrik', left('Projektuppdrag utan exekverare: ' || coalesce(v_namn, 'okänt projekt'), 200),
      'beskrivning', left('Vad: [PROJEKT]-uppdraget ' || t.id || ' (' || coalesce(t.projekt_typ, '?') || ') i arbetsytan projekt har legat i kö sedan '
                          || to_char(t.created_at at time zone 'Europe/Stockholm', 'YYYY-MM-DD HH24:MI') || ' (svensk tid) och har avbrutits.' || chr(10)
                          || 'Orsak: ingen exekverare kan ta arbetsytan projekt. Datorarbetaren är avstängd (218), molnet tar bara arbetsytan zeus '
                          || '(zeus-cloud-run.yml; projekt bara riktat och V5-grindat i zeus-build-live.yml), och ett fritt projektmål kan inte bli en byggorder utan en godkänd plan.' || chr(10)
                          || 'Vägen framåt: ' || v_vag || chr(10)
                          || 'Dispatcharna (07:15 och komponenterna onsdag 12:15) skapar inga nya [PROJEKT]-uppdrag så länge ingen exekverare finns (364). '
                          || 'Ägarens eget uppdrag från godkännandet avbryts aldrig.' || chr(10)
                          || 'Återuppta: när en arbetare med förmågan projekt är påslagen (datorarbetaren med zeus-produkter) lägger dispatchen 07:15 ett nytt uppdrag '
                          || 'för projektet, och ärendet stängs av arbetsfördelaren; ägaren kan också köra ett uppdrag riktat (zeus-build-live.yml med en V5-pilot). '
                          || 'Det avbrutna uppdraget startas inte igen (inte heller av återställningen).', 4000),
      'nasta_atgard', left('Utred om projektet ska drivas med byggplan och byggordrar, och vad som i så fall stoppar planeringen. ' || v_vag, 1000),
      'underlag', jsonb_build_object('task', t.id, 'projekt', t.projekt_id, 'typ', t.projekt_typ, 'skapad', t.created_at,
                                     'vag', v_vag, 'plan_hinder', v_hinder, 'vakt', 364)));
    insert into agent_events (task_id, event_type, data)
    values (t.id, 'fordelare364_projekt_avbrutet', jsonb_build_object('projekt', t.projekt_id, 'vag', v_vag));
  end loop;
  return n;
end $$;
revoke all on function public.zeus_fordelare_projekt_364() from public, anon, authenticated, service_role;

-- ================================================================ 5. (b) planering när byggplatser är lediga
create or replace function public.zeus_fordelare_planera_364()
returns int language plpgsql security definer set search_path = public as $$
declare
  v_lediga int := zeus_fordelare_lediga_364();
  n int := 0;
  i int;
  v uuid;
begin
  for i in 1..v_lediga loop
    v := zeus_byggplan_planera();  -- 230: alla planeringens spärrar, ett projekt per anrop
    exit when v is null;
    n := n + 1;
  end loop;
  return n;
end $$;
revoke all on function public.zeus_fordelare_planera_364() from public, anon, authenticated, service_role;

-- ================================================================ 6. (d) kö längre än fordelare.ko_max_min
create or replace function public.zeus_fordelare_ko_364()
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t record;
  a record;
  v_min int := greatest(coalesce((zeus_installning('fordelare.ko_max_min') #>> '{}')::int, 30), 1);
  v_max int := greatest(coalesce((zeus_installning('fordelare.max_nya_per_svep') #>> '{}')::int, 10), 1);
  v_orsak text;
  v_fore int;
  v_ny boolean;
  nya int := 0;
  uppd int := 0;
  losta int := 0;
  vantar int := 0;
  -- 364:s egna stängningar (löst när uppdraget togs, och återställningens): de undertrycker aldrig ett nytt ärende.
  v_auto constant text := 'Uppdraget togs, avslutades eller ligger inte längre i kö (364).';
  v_ater constant text := 'Arbetsfördelaren (364) återställdes; köärendet följs inte längre.';
begin
  for t in select x.id, x.goal, x.projekt_id, x.created_at, x.nasta_forsok_at, w.slug, s.sedan,
                  exists (select 1 from zeus_byggorder o where o.task_id = x.id) as bygge
             from agent_tasks x join zeus_workspaces w on w.id = x.workspace_id
             -- I kö sedan: 042:s nasta_forsok_at eller skapandet, men tidigast när 364 senast stängde ärendet själv (uppdraget
             -- togs och kom i kö igen genom en omstart eller ägarens "kör igen", som inte alltid flyttar nasta_forsok_at).
             cross join lateral (select greatest(coalesce(x.nasta_forsok_at, x.created_at),
                                                 (select max(z.stangd_at) from zeus_arende z
                                                   where z.kalla = 'fordelare' and z.signatur = 'fordelare364:ko:' || x.id
                                                     and z.status = 'lost' and z.utfall = v_auto)) as sedan) s
            where x.status = 'pending' and x.claimed_by is null and not coalesce(x.i_felko, false)
              and s.sedan < now() - make_interval(mins => v_min)
              and not (x.vantar_pa is not null and zeus_uppdrag_vantar(x.id))
              and not (x.rad_roll is not distinct from 'domare' and zeus_rad_domaren_vantar(x.rad_id))
              and not (x.rad_roll is not distinct from 'board' and zeus_rad_board_vantar(x.rad_id))
              and not (x.projekt_id is not null and zeus_projekt_pausar(x.projekt_id))
              and not exists (select 1 from zeus_moln_korningar m where m.task_id = x.id and m.status in ('begard', 'startad'))
              and (
                -- Ett öppet ärende räknas alltid upp.
                exists (select 1 from zeus_arende z where z.kalla = 'fordelare' and z.signatur = 'fordelare364:ko:' || x.id
                          and z.status in ('oppen', 'pagar'))
                -- Inget nytt ärende när en människa eller en utredning har stängt ett ärende med samma signatur medan
                -- uppdraget låg kvar i kö, som 356 ("inte igen för samma nekade uppdrag"). 364:s egna stängningar räknas inte.
                or not exists (select 1 from zeus_arende z where z.kalla = 'fordelare' and z.signatur = 'fordelare364:ko:' || x.id
                                 and z.status in ('lost', 'stangd') and coalesce(z.utfall, '') not in (v_auto, v_ater)
                                 and z.stangd_at >= s.sedan)
                -- Bortre gräns: i kö över 24 timmar ger alltid ett öppet ärende, oavsett tidigare stängningar, högst ett nytt
                -- per dygn (inget avslutat ärende med samma signatur skapat de senaste 24 timmarna).
                or (coalesce(x.nasta_forsok_at, x.created_at) < now() - interval '24 hours'
                    and not exists (select 1 from zeus_arende z where z.kalla = 'fordelare' and z.signatur = 'fordelare364:ko:' || x.id
                                      and z.status in ('lost', 'stangd') and z.skapad_at > now() - interval '24 hours')))
            order by coalesce(x.nasta_forsok_at, x.created_at) loop
    v_ny := not exists (select 1 from zeus_arende z where z.kalla = 'fordelare' and z.signatur = 'fordelare364:ko:' || t.id
                                                     and z.status in ('oppen', 'pagar'));
    if v_ny and nya >= v_max then
      vantar := vantar + 1;
      continue;
    end if;
    begin
      if t.bygge then
        v_orsak := coalesce('zeus_moln_bygghinder: ' || zeus_moln_bygghinder(), null);
      elsif t.slug <> 'zeus' and not zeus_projekt_exekverare_finns_364() then
        v_orsak := 'ingen exekverare kan ta arbetsytan ' || t.slug || ' (molnet tar bara arbetsytan zeus)';
      else
        v_orsak := coalesce('zeus_moln_hinder: ' || zeus_moln_hinder(), null);
      end if;
      if v_orsak is null then
        select count(*) into v_fore from agent_tasks y
         where y.status = 'pending' and y.claimed_by is null and not coalesce(y.i_felko, false)
           and y.workspace_id = (select id from zeus_workspaces where slug = t.slug)
           and coalesce(y.nasta_forsok_at, y.created_at) < coalesce(t.nasta_forsok_at, t.created_at);
        v_orsak := 'inget hinder i zeus_moln_hinder; kön: ' || v_fore || ' äldre uppdrag före i arbetsytan ' || t.slug
                   || ' (molnet tar ett vanligt uppdrag i taget)';
      end if;
      perform zeus_arende_oppna(jsonb_build_object(
        -- Alltid claude: ett köärende startar ingen betald utredning (261/269 utreder ärenden hos zeus).
        'klass', 'arbete', 'kalla', 'fordelare', 'ansvarig', 'claude', 'signatur', 'fordelare364:ko:' || t.id,
        'project_id', t.projekt_id, 'task_id', t.id,
        'rubrik', left('Uppdrag i kö över ' || v_min || ' min: ' || regexp_replace(coalesce(t.goal, ''), '\s+', ' ', 'g'), 200),
        'beskrivning', left('Vad: uppdraget ' || t.id || ' i arbetsytan ' || t.slug || ' har väntat sedan '
                            || to_char(coalesce(t.nasta_forsok_at, t.created_at) at time zone 'Europe/Stockholm', 'YYYY-MM-DD HH24:MI')
                            || ' (svensk tid) utan att någon har tagit det.' || chr(10) || 'Orsak: ' || v_orsak || chr(10)
                            || 'Regeln: fordelare.ko_max_min = ' || v_min || ' minuter (364). Ärendet blir löst när uppdraget tas eller avslutas. '
                            || 'Stängs det medan uppdraget ligger kvar i kö öppnas inget nytt för samma uppdrag, utom när uppdraget har legat i kö '
                            || 'över 24 timmar: då öppnas ett nytt, högst ett per dygn. Kommer uppdraget i kö igen efter att det tagits får det ett nytt.', 4000),
        'nasta_atgard', left('Undanröj orsaken (' || v_orsak || ') eller avbryt uppdraget.', 1000),
        'underlag', jsonb_build_object('task', t.id, 'arbetsyta', t.slug, 'orsak', v_orsak, 'sedan', coalesce(t.nasta_forsok_at, t.created_at),
                                       'vakt', 364)));
      if v_ny then nya := nya + 1; else uppd := uppd + 1; end if;
    exception when others then
      insert into agent_events (task_id, event_type, data)
      values (t.id, 'fordelare364_fel', jsonb_build_object('del', 'ko', 'kod', sqlstate, 'fel', left(sqlerrm, 300)));
    end;
  end loop;
  -- Ett köärende vars uppdrag inte längre ligger i kö blir löst.
  for a in select z.id from zeus_arende z
            where z.kalla = 'fordelare' and z.signatur like 'fordelare364:ko:%' and z.status in ('oppen', 'pagar')
              and not exists (select 1 from agent_tasks x where x.id = z.task_id and x.status = 'pending' and x.claimed_by is null
                                and not coalesce(x.i_felko, false)) loop
    perform zeus_arende_uppdatera(a.id, 'lost', v_auto);
    losta := losta + 1;
  end loop;
  return jsonb_build_object('nya', nya, 'uppdaterade', uppd, 'losta', losta, 'vantar', vantar);
end $$;
revoke all on function public.zeus_fordelare_ko_364() from public, anon, authenticated, service_role;

-- ================================================================ 6b. projekt- och familjeärenden stängs när orsaken försvinner
-- 309:s mönster: bara öppna ärenden (ett ärende med en pågående utredning, status pagar, rörs inte), och en väntande
-- ägarfråga från 269 om ärendet (bunt utredning269:<ärende>) blir inaktuell. Högst 50 per svep.
--   projekt: en exekverare kan ta arbetsytan projekt, eller projektet är inte längre aktivt.
--   familj: uppdraget ligger inte längre i felkön (det kördes igen, blev klart eller avbröts).
create or replace function public.zeus_fordelare_stang_364()
returns int language plpgsql security definer set search_path = public as $$
declare
  a record;
  n int := 0;
  v_exek boolean := zeus_projekt_exekverare_finns_364();
begin
  for a in select z.id,
                  case when z.signatur like 'fordelare364:projekt:%'
                       then 'En exekverare kan ta arbetsytan projekt, eller projektet är inte längre aktivt (364).'
                       else 'Uppdraget ligger inte längre i felkön: det kördes igen, blev klart eller avbröts (364).' end as utfall
             from zeus_arende z
            where z.kalla = 'fordelare' and z.status = 'oppen'
              and ((z.signatur like 'fordelare364:projekt:%'
                    and (v_exek or not exists (select 1 from board_projects b where b.id = z.project_id and b.status = 'aktiv')))
                or (z.signatur like 'fordelare364:familj:%'
                    and not exists (select 1 from agent_tasks x where x.id = z.task_id and x.status = 'failed' and coalesce(x.i_felko, false))))
            order by z.skapad_at
            limit 50 loop
    perform zeus_arende_uppdatera(a.id, 'lost', a.utfall);
    update zeus_agarbeslut
       set status = 'inaktuell', verkstalld_at = now(),
           resultat = 'Arbetsfördelaren (364): orsaken till ärendet finns inte längre; ärendet är stängt och frågan behövs inte.'
     where bunt = 'utredning269:' || a.id and status = 'vantar';
    n := n + 1;
  end loop;
  return n;
end $$;
revoke all on function public.zeus_fordelare_stang_364() from public, anon, authenticated, service_role;

-- ================================================================ 7. svepet (anropas sist i zeus_parallelbygge_fyll)
create or replace function public.zeus_fordelare_svep_364()
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  r jsonb := '{}'::jsonb;
  v int;
  j jsonb;
begin
  if not pg_try_advisory_xact_lock(364364) then
    return jsonb_build_object('upptagen', true);
  end if;
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    r := jsonb_build_object('nodstopp', true);
  elsif not coalesce((zeus_installning('fordelare.pa') #>> '{}')::boolean, true) then
    r := jsonb_build_object('av', true);
  else
    begin
      v := zeus_fordelare_projekt_364();
      r := r || jsonb_build_object('projekt_avbrutna', v);
    exception when others then
      insert into agent_events (event_type, data) values ('fordelare364_fel', jsonb_build_object('del', 'projekt', 'kod', sqlstate, 'fel', left(sqlerrm, 300)));
      r := r || jsonb_build_object('projekt_fel', sqlstate);
    end;
    begin
      v := zeus_fordelare_planera_364();
      r := r || jsonb_build_object('planerade', v);
    exception when others then
      insert into agent_events (event_type, data) values ('fordelare364_fel', jsonb_build_object('del', 'planera', 'kod', sqlstate, 'fel', left(sqlerrm, 300)));
      r := r || jsonb_build_object('planera_fel', sqlstate);
    end;
    begin
      j := zeus_fordelare_ko_364();
      r := r || jsonb_build_object('ko', j);
    exception when others then
      insert into agent_events (event_type, data) values ('fordelare364_fel', jsonb_build_object('del', 'ko', 'kod', sqlstate, 'fel', left(sqlerrm, 300)));
      r := r || jsonb_build_object('ko_fel', sqlstate);
    end;
    begin
      v := zeus_fordelare_stang_364();
      r := r || jsonb_build_object('stangda', v);
    exception when others then
      insert into agent_events (event_type, data) values ('fordelare364_fel', jsonb_build_object('del', 'stang', 'kod', sqlstate, 'fel', left(sqlerrm, 300)));
      r := r || jsonb_build_object('stang_fel', sqlstate);
    end;
  end if;
  insert into zeus_fordelare_logg (resultat) values (r);
  return r;
end $$;
revoke all on function public.zeus_fordelare_svep_364() from public, anon, authenticated, service_role;

-- ================================================================ 8. (c) omförsök med en annan familj
create or replace function public.zeus_uppdrag_familj_364()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  u zeus_utredning;
  v_byten int;
  v_inbl jsonb;
  v_val jsonb;
  v_atgard text := null;  -- 'byte' eller 'felko'
  v_orsak text;
  v_fel text := left(coalesce(new.error, ''), 300);
begin
  if not coalesce((zeus_installning('fordelare.pa') #>> '{}')::boolean, true) then
    return new;
  end if;
  select * into u from zeus_utredning where task_id = new.id and status = 'pagar';
  if u.id is null then
    return new;  -- inget modellval på uppdraget
  end if;
  select count(*) into v_byten from zeus_familjebyte_364 where task_id = new.id;
  if v_byten = 0 and not zeus_fordelare_modellfel_364(new.error) then
    return new;  -- inte modellens fel: 042 avgör som förut
  end if;
  if v_byten > 0 and new.status is distinct from 'failed' and not zeus_fordelare_modellfel_364(new.error) then
    return new;  -- efter bytet: en omstart eller annan återköning (inte failed, inget modellfel) avgör 042 som förut
  end if;
  -- Allt som skriver ligger i ett felblock; new ändras först efteråt, så att ett fel lämnar 042:s beslut orört.
  begin
    if v_byten = 0 then
      v_inbl := coalesce(zeus_utredning_inblandade(u.arende_id), '{}'::jsonb);
      v_inbl := jsonb_build_object(
        'leverantorer', coalesce(v_inbl -> 'leverantorer', '[]'::jsonb) || to_jsonb(u.leverantor),
        'modeller', coalesce(v_inbl -> 'modeller', '[]'::jsonb) || to_jsonb(u.leverantor || '/' || u.modell));
      v_val := zeus_utredning_valj_modell(v_inbl);  -- 279/353 (363 äger den): anropas bara
      if v_val ->> 'leverantor' is not null and v_val ->> 'modell' is not null and v_val ->> 'leverantor' <> u.leverantor then
        update zeus_utredning
           set leverantor = v_val ->> 'leverantor', modell = v_val ->> 'modell',
               uteslutna = array(select distinct x from unnest(uteslutna || array[u.leverantor]) x order by 1),
               avslappad = coalesce((v_val ->> 'avslappad')::boolean, avslappad)
         where id = u.id;
        insert into zeus_familjebyte_364 (task_id, utredning_id, forsok, fran_familj, fran_modell, till_familj, till_modell, fel)
        values (new.id, u.id, new.forsok, u.leverantor, u.modell, v_val ->> 'leverantor', v_val ->> 'modell', v_fel);
        insert into agent_events (task_id, worker_id, event_type, data)
        values (new.id, old.claimed_by, 'fordelare364_familjebyte',
                jsonb_build_object('utredning', u.id, 'fran', u.leverantor || '/' || u.modell,
                                   'till', (v_val ->> 'leverantor') || '/' || (v_val ->> 'modell'), 'fel', v_fel, 'forsok', new.forsok));
        v_atgard := 'byte';
      elsif new.status = 'pending' then
        -- Ingen annan familj, men 042 har redan lagt uppdraget för omförsök (tillfälligt fel): 042 avgör. Faller det till
        -- slut i felkön prövas bytet igen, och blir det ändå ingen annan familj blir det ett ärende.
        insert into agent_events (task_id, worker_id, event_type, data)
        values (new.id, old.claimed_by, 'fordelare364_ingen_familj',
                jsonb_build_object('utredning', u.id, 'familj', u.leverantor || '/' || u.modell, 'fel', v_fel, 'forsok', new.forsok,
                                   'beslut', '042: omförsök'));
      else
        v_orsak := 'Utredningens modell ' || u.leverantor || '/' || u.modell || ' fallerade på modellen, och ingen annan modellfamilj kan anropas (zeus_utredning_valj_modell gav '
                   || coalesce(v_val ->> 'leverantor', 'ingen') || ').';
        v_atgard := 'felko';
      end if;
    else
      v_orsak := 'Andra misslyckandet efter familjebytet (364): ' || coalesce((select f.fran_familj || '/' || f.fran_modell || ' -> ' || coalesce(f.till_familj || '/' || f.till_modell, '?')
                   from zeus_familjebyte_364 f where f.task_id = new.id order by f.id desc limit 1), '?') || ' föll också.';
      v_atgard := 'felko';
    end if;
    if v_atgard = 'felko' then
      perform zeus_arende_oppna(jsonb_build_object(
        'klass', 'arbete', 'kalla', 'fordelare', 'ansvarig', 'claude',
        'signatur', 'fordelare364:familj:' || new.id, 'task_id', new.id,
        'rubrik', left('Utredningen fallerar på modellen: ' || u.leverantor || '/' || u.modell, 200),
        'beskrivning', left('Vad: utredningsuppdraget ' || new.id || ' (ärende ' || u.arende_id || ') fallerade: ' || coalesce(nullif(v_fel, ''), 'inget fel angivet') || chr(10)
                            || 'Orsak: ' || v_orsak || chr(10)
                            || 'Uppdraget ligger i felkön. Arbetsfördelaren (364) byter familj en gång per uppdrag; det andra misslyckandet blir det här ärendet.', 4000),
        'nasta_atgard', 'Utred varför modellfamiljerna faller (nycklar, växelns kvitton, kandidater i zeus_utredning_valj_modell) och kör uppdraget igen eller avbryt det.',
        'underlag', jsonb_build_object('task', new.id, 'utredning', u.id, 'arende', u.arende_id, 'fel', v_fel, 'byten', v_byten, 'vakt', 364)));
      insert into agent_events (task_id, worker_id, event_type, data)
      values (new.id, old.claimed_by, 'fordelare364_familj_arende', jsonb_build_object('utredning', u.id, 'orsak', v_orsak, 'byten', v_byten));
    end if;
  exception when others then
    insert into agent_events (task_id, event_type, data)
    values (new.id, 'fordelare364_fel', jsonb_build_object('del', 'familj', 'kod', sqlstate, 'fel', left(sqlerrm, 300)));
    return new;
  end;
  if v_atgard = 'byte' then
    new.status := 'pending';
    new.i_felko := false;
    new.felko_at := null;
    new.felko_orsak := null;
    new.nasta_forsok_at := now() + interval '1 minute';
    new.claimed_by := null;
    new.claimed_at := null;
    new.started_at := null;
    new.completed_at := null;
    new.tidigare_kostnad_sek := coalesce(new.cost_sek, 0);
    new.tidigare_tokens_in := coalesce(new.tokens_in, 0);
    new.tidigare_tokens_out := coalesce(new.tokens_out, 0);
  elsif v_atgard = 'felko' then
    new.status := 'failed';
    new.i_felko := true;
    new.felko_at := coalesce(new.felko_at, now());
    new.nasta_forsok_at := null;
    new.felko_orsak := left(coalesce(new.felko_orsak || ' ', '') || v_orsak || ' Ärende hos claude (364).', 2000);
  end if;
  return new;
end $$;
revoke all on function public.zeus_uppdrag_familj_364() from public, anon, authenticated, service_role;

drop trigger if exists zeus_uppdrag_zz_familj_364 on public.agent_tasks;
create trigger zeus_uppdrag_zz_familj_364 before update on public.agent_tasks
  for each row when (old.status in ('claimed', 'running', 'waiting_approval') and new.status in ('pending', 'failed'))
  execute function public.zeus_uppdrag_familj_364();

-- ================================================================ 9. (e) självständighet per dygn
-- Varje tabell läses och grupperas en gång för hela fönstret (358:s mönster): dagarna ur en konstant generate_series, och
-- agent_tasks, zeus_agarbeslut, zeus_sjalvandring, zeus_vaxel_log och zeus_moln_korningar läses en gång var från
-- fönstrets första dag och grupperas per svensk dag. Inga korrelerade läsningar per dygn.
create or replace view public.zeus_sjalvstandighet_dygn with (security_invoker = true) as
with grans as (
  select x.idag, x.idag - 13 as fran,
         ((x.idag - 13)::timestamp at time zone 'Europe/Stockholm') as fran_ts,
         coalesce((select (i.varde #>> '{}')::int from public.zeus_installningar i where i.nyckel = 'bygge.max_parallel_globalt'), 4) as platser
    from (select (now() at time zone 'Europe/Stockholm')::date as idag) x
), dagar as (
  select g.fran + i.n as dag,
         ((g.fran + i.n)::timestamp at time zone 'Europe/Stockholm') as fran_ts,
         ((g.fran + i.n + 1)::timestamp at time zone 'Europe/Stockholm') as till_ts
    from grans g cross join generate_series(0, 13) i(n)
), uppdrag as materialized (
  select (t.created_at at time zone 'Europe/Stockholm')::date as skapad_dag,
         case when t.status = 'completed' then (t.completed_at at time zone 'Europe/Stockholm')::date end as klar_dag,
         (t.felko_at at time zone 'Europe/Stockholm')::date as felko_dag,
         case when t.status = 'cancelled' and t.felko_orsak like '%Avbrutet av arbetsfördelaren (364)%'
              then (coalesce(t.completed_at, t.created_at) at time zone 'Europe/Stockholm')::date end as avbruten_dag
    from public.agent_tasks t cross join grans g
   where t.created_at >= g.fran_ts or t.completed_at >= g.fran_ts or t.felko_at >= g.fran_ts
), u_skapade as (
  select u.skapad_dag as dag, count(*) as n from uppdrag u group by 1
), u_klara as (
  select u.klar_dag as dag, count(*) as n from uppdrag u where u.klar_dag is not null group by 1
), u_fallerade as (
  select u.felko_dag as dag, count(*) as n from uppdrag u where u.felko_dag is not null group by 1
), u_avbrutna as (
  select u.avbruten_dag as dag, count(*) as n from uppdrag u where u.avbruten_dag is not null group by 1
), agare as (
  select (b.besvarad_at at time zone 'Europe/Stockholm')::date as dag, count(*) as n
    from public.zeus_agarbeslut b cross join grans g where b.besvarad_at >= g.fran_ts group by 1
), egna as (
  -- Zeus egna beslut: rader i zeus_sjalvandring utom ärenden (253 skriver vad 'arende' för varje nytt ärende, också 364:s).
  select (s.skapad_at at time zone 'Europe/Stockholm')::date as dag, count(*) as n
    from public.zeus_sjalvandring s cross join grans g where s.skapad_at >= g.fran_ts and s.vad <> 'arende' group by 1
), modeller as (
  select (v.created_at at time zone 'Europe/Stockholm')::date as dag, sum(v.kostnad_sek) as kr
    from public.zeus_vaxel_log v cross join grans g where v.created_at >= g.fran_ts group by 1
), korningar as materialized (
  select k.byggorder_id is not null as bygg, k.kostnad_sek, k.klar_at,
         coalesce(k.startad_at, k.begard_at) as start_at, coalesce(k.klar_at, now()) as slut_at
    from public.zeus_moln_korningar k cross join grans g
   where coalesce(k.klar_at, now()) >= g.fran_ts
), moln as (
  select (k.klar_at at time zone 'Europe/Stockholm')::date as dag, sum(k.kostnad_sek) as kr from korningar k where k.klar_at is not null group by 1
), upptagna as (
  select d.dag, sum(extract(epoch from (least(k.slut_at, d.till_ts) - greatest(k.start_at, d.fran_ts))) / 60) as minuter
    from dagar d join korningar k on k.bygg and k.start_at < d.till_ts and k.slut_at > d.fran_ts
   group by 1
), tal as (
  select d.dag, g.platser,
         coalesce(us.n, 0)::integer as skapade, coalesce(uk.n, 0)::integer as klara, coalesce(uf.n, 0)::integer as fallerade,
         coalesce(ua.n, 0)::integer as avbrutna,
         round(greatest(0, g.platser * extract(epoch from (least(d.till_ts, now()) - d.fran_ts)) / 60 - coalesce(up.minuter, 0)))::integer as tomma_platsminuter,
         coalesce(ag.n, 0)::integer as agarbeslut, coalesce(eg.n, 0)::integer as zeus_beslut,
         coalesce(mo.kr, 0)::numeric(12, 2) as kostnad_modeller_sek, coalesce(ml.kr, 0)::numeric(12, 2) as kostnad_moln_sek
    from dagar d cross join grans g
    left join u_skapade us on us.dag = d.dag
    left join u_klara uk on uk.dag = d.dag
    left join u_fallerade uf on uf.dag = d.dag
    left join u_avbrutna ua on ua.dag = d.dag
    left join upptagna up on up.dag = d.dag
    left join agare ag on ag.dag = d.dag
    left join egna eg on eg.dag = d.dag
    left join modeller mo on mo.dag = d.dag
    left join moln ml on ml.dag = d.dag
)
select dag, skapade, klara, fallerade, avbrutna,
       case when klara + fallerade + avbrutna > 0 then round((fallerade + avbrutna)::numeric / (klara + fallerade + avbrutna), 3) end as andel_fel,
       tomma_platsminuter, platser,
       agarbeslut, zeus_beslut,
       case when agarbeslut + zeus_beslut > 0 then round(zeus_beslut::numeric / (agarbeslut + zeus_beslut), 3) end as andel_zeus_beslut,
       kostnad_modeller_sek, kostnad_moln_sek, (kostnad_modeller_sek + kostnad_moln_sek)::numeric(12, 2) as kostnad_sek
  from tal;
comment on view public.zeus_sjalvstandighet_dygn is '364: självständighet per dygn i svensk tid, 14 dygn (RLS: bara ägaren). Fallerade = uppdrag som lades i felkön det dygnet. Avbrutna = uppdrag som arbetsfördelaren (364) avbröt det dygnet; andel fel = (fallerade + avbrutna) av (klara + fallerade + avbrutna). Tomma platsminuter = dagens tak bygge.max_parallel_globalt gånger dygnets (hittills förflutna) minuter minus byggkörningarnas minuter; taket är dagens värde eftersom historiken inte sparas, och den vanliga molnplatsen (ett uppdrag i taget) räknas inte. Ägarbeslut = besvarade frågor i zeus_agarbeslut; Zeus beslut = rader i zeus_sjalvandring utom ärenden (vad arende). Varje tabell läses en gång för fönstret. Kostnad = växelns logg plus molnkörningarna.';
revoke all on public.zeus_sjalvstandighet_dygn from public, anon, authenticated, service_role;
grant select on public.zeus_sjalvstandighet_dygn to authenticated;

-- ================================================================ 10. ersättningen (en exakt textersättning, som 339)
do $andra364$
declare
  r record;
  v_def text;
  v_md5 text;
  v_agare oid;
  v_acl text;
  v_sec boolean;
  v_vol "char";
  v_cfg text[];
  n int;
begin
  for r in select * from (values
    ('public.zeus_parallelbygge_fyll()', '527cc0141c0af82cf6be7e3e28740aaf', 'ed529829fce0d932640d8c7bab41cf57',
     $g$    n := n + 1;
  end loop;
  return n;$g$,
     $n$    n := n + 1;
  end loop;
  -- 364: arbetsfördelaren var tionde minut (zeus_fordelare_logg), efter begäransloopen så att 342:s låsordning står kvar.
  -- Ett fel här stoppar aldrig fyllningen.
  if not exists (select 1 from zeus_fordelare_logg l where l.at > now() - interval '9 minutes') then
    begin
      perform zeus_fordelare_svep_364();
    exception when others then
      insert into agent_events (event_type, data) values ('fordelare364_fel', jsonb_build_object('del', 'svep', 'kod', sqlstate, 'fel', left(sqlerrm, 300)));
    end;
  end if;
  return n;$n$)
  ) x(sig, fore, efter, gammal, ny) loop
    v_def := pg_get_functiondef(to_regprocedure(r.sig));
    v_md5 := md5(v_def);
    if v_md5 = r.efter then
      continue;  -- redan 364:s källa (andra körningen)
    end if;
    if v_md5 is distinct from r.fore then
      raise exception 'zeus_spärr: 364: % har en okänd definition (md5 %, väntad %). Ingenting ändrat.', r.sig, v_md5, r.fore;
    end if;
    n := (length(v_def) - length(replace(v_def, r.gammal, ''))) / length(r.gammal);
    if n <> 1 then
      raise exception 'zeus_spärr: 364: texten att ersätta finns % gånger i %. Ingenting ändrat.', n, r.sig;
    end if;
    select p.proowner, coalesce(p.proacl::text, ''), p.prosecdef, p.provolatile, p.proconfig
      into v_agare, v_acl, v_sec, v_vol, v_cfg from pg_proc p where p.oid = to_regprocedure(r.sig);
    execute replace(v_def, r.gammal, r.ny);
    if md5(pg_get_functiondef(to_regprocedure(r.sig))) is distinct from r.efter then
      raise exception 'zeus_spärr: 364: % fick inte väntad källa efter ändringen (md5 %)', r.sig,
        md5(pg_get_functiondef(to_regprocedure(r.sig)));
    end if;
    if exists (select 1 from pg_proc p where p.oid = to_regprocedure(r.sig)
                 and (p.proowner <> v_agare or coalesce(p.proacl::text, '') <> v_acl or p.prosecdef <> v_sec
                      or p.provolatile <> v_vol or p.proconfig is distinct from v_cfg)) then
      raise exception 'zeus_spärr: 364: % ändrade ägare, rättigheter, säkerhet, volatilitet eller search_path', r.sig;
    end if;
  end loop;
end $andra364$;

-- ================================================================ 10b. dispatcharna får ett villkor
-- 081:s dispatch 07:15 och 097:s komponentdispatch onsdag 12:15 (L1; den skapar också [PROJEKT]-uppdrag i arbetsytan
-- projekt, som (a) annars skulle avbryta). Jobbet ändras med cron.alter_job på sitt id (källkontrollen har prövat att det
-- är exakt ett, påslaget och ägt av rollen som kör migrationen), aldrig med cron.schedule, som gör upsert på namn och roll.
-- Efteråt ska det finnas exakt ett jobb med namnet, och det ska ha villkoret.
do $cron364$
declare
  r record;
  v_id bigint;
  v_ny text;
  n int;
begin
  if to_regclass('cron.job') is null then
    return;  -- lokala prov utan pg_cron
  end if;
  for r in select * from (values
      ('zeus-projekt-dispatch', '15 7 * * *', 'select zeus_projekt_dispatch()', true),
      ('zeus-projekt-komponenter', '15 12 * * 3', 'select zeus_projekt_komponent_dispatch()', false)) j(namn, tid, kommando, kravs) loop
    v_ny := r.kommando || ' where zeus_projekt_exekverare_finns_364()';
    execute 'select count(*) from cron.job where jobname = $1' into n using r.namn;
    continue when n = 0 and not r.kravs;
    v_id := null;
    execute 'select jobid from cron.job where jobname = $1 and active and username = current_user and schedule = $2 and command in ($3, $4)'
      into v_id using r.namn, r.tid, r.kommando, v_ny;
    if n <> 1 or v_id is null then
      raise exception 'zeus_spärr: 364: cron-jobbet % är inte exakt ett påslaget jobb med sitt schema och kommando', r.namn;
    end if;
    perform cron.alter_job(job_id := v_id, command := v_ny);
    execute 'select count(*) from cron.job where jobname = $1' into n using r.namn;
    if n <> 1 then
      raise exception 'zeus_spärr: 364: cron-jobbet % finns % gånger efter ändringen', r.namn, n;
    end if;
    execute 'select count(*) from cron.job where jobid = $1 and jobname = $2 and active and username = current_user and schedule = $3 and command = $4'
      into n using v_id, r.namn, r.tid, v_ny;
    if n <> 1 then
      raise exception 'zeus_spärr: 364: cron-jobbet % fick inte villkoret', r.namn;
    end if;
  end loop;
end $cron364$;

-- ================================================================ 11. självtest
-- Varje del arbetar med egna fixturer i ett block som rullas tillbaka (raise med rulla). Fixturerna är äldre än alla
-- riktiga uppdrag, så att de kommer först i svepens ordning; riktiga rader kan också påverkas i blocket men rullas tillbaka.
-- Självtestet prövar och räknar bara sina egna rader, så att riktiga uppdrag, projekt, modellfamiljer, molnkörningar,
-- ärenden och cron-jobb får finnas samtidigt (rättat 2026-11-26 efter den stoppade torrkörningen mot drift, 6/8):
--   * Molnet: i drift är molnexekveraren på (exekverare.molnet, exekverare.via_vaxel, zeus-cloud), så varje väntande
--     uppdrag i arbetsytan zeus begär en molnkörning (172:s trigger zeus_moln_uppdrag_vantar). Ett uppdrag med en begärd
--     körning är inte i kö för (d). Del 6 prövar först just det (bara när körningen finns) och slår sedan av
--     exekverare.molnet i blocket, som 174:s, 237:s och 252:s självtest; delarna 5 gör detsamma. Inget anrop till GitHub
--     görs från självtestet (zeus.moln_dispatch_av, som 349).
--   * Modellfamiljer: med en annan valbar familj (färska kvitton i drift) byter del 5 familj; utan (tom databas) lämnas
--     omförsöket åt 042. Båda grenarna körs i tests/db/arbetsfordelare_364.sh (det driftlika provet).
--   * Räkningar: stängningar, ärenden och loggrader räknas på självtestets egna rader, inte på alla rader i tabellen.
create or replace function public.zeus_selftest_arbetsfordelare_364()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  rubriker text[] := array[
    '1. källorna och rättigheterna: fyllningen har 364:s källa, dispatcharnas cron-jobb (när cron.job finns) har 364:s villkor, triggern för familjebyte ligger efter 042:s vakt, ingen API-roll kör de nya funktionerna, vyn är security_invoker och bara authenticated läser',
    '2. (a) ett [PROJEKT]-uppdrag från dispatchen (inte ägarens) som ingen exekverare kan ta avbryts efter fordelare.ko_max_min och blir ett ärende hos zeus, ett per projekt; ett nytt uppdrag eller en arbetare med förmågan projekt ändrar det inte (en utan förmågan räknas inte), och ärendet stängs när exekveraren finns',
    '3. (a) dispatchen 07:15 (cron-jobbets kommando) skapar inget [PROJEKT]-uppdrag utan exekverare, men gör det med en; ägarens uppdrag från godkännandet avbryts aldrig',
    '4. (b) planeringen anropas högst en gång per ledig byggplats, med planeringens egna spärrar',
    '5. (c) ett modellfel i en utredning byter familj en gång (utan annan familj lämnas 042:s omförsök vid ett tillfälligt fel åt 042, och i felkön blir det ett ärende); efter bytet lämnas en omstart åt 042, och det andra misslyckandet (failed) blir ett ärende hos claude som stängs när uppdraget lämnar felkön; andra fel lämnas åt 042',
    '6. (d) ett uppdrag i kö längre än fordelare.ko_max_min blir ett ärende hos claude (också i ett projekt) med orsaken från zeus_moln_hinder, en gång; stängt medan uppdraget ligger kvar i kö öppnas inget nytt, och ärendet blir löst när uppdraget inte längre ligger i kö; ett uppdrag som togs och kom i kö igen får ett nytt efter fordelare.ko_max_min, och över 24 timmar i kö får det alltid ett, högst ett per dygn; ett uppdrag som molnet har begärt en körning för är inte i kö',
    '7. (e) vyn har 14 dygn i svensk tid med dagens uppdrag och 364:s avbrutna, räknar inte ärenden som Zeus beslut och läser varje tabell en gång; svepet loggar, respekterar nödstoppet och avstängningen',
    '8. inget blir kvar: inga fixturer, ärenden eller loggrader, och inställningarna är oförändrade'];
  m text[] := array[null, null, null, null, null, null, null, null];
  rulla constant text := 'zeus_selftest_rollback';
  owner_claims constant text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  fore_inst text;
  fore_arende int;
  fore_logg int;
  k int;
  n int;
  pid uuid;
  tid uuid;
  t2 uuid;
  aid uuid;
  uid uuid;
  wid uuid;
  ws_projekt uuid := (select id from zeus_workspaces where slug = 'projekt');
  ws_zeus uuid := (select id from zeus_workspaces where slug = 'zeus');
  gammal constant timestamptz := now() - interval '400 days';
  v_val jsonb;
  v_lev text;
  v text;
  r jsonb;
  svar jsonb;
  ide uuid;
  rad uuid;
  v_sha text;
  fn text;
  kommando constant text := 'select zeus_projekt_dispatch() where zeus_projekt_exekverare_finns_364()';
  kommando_k constant text := 'select zeus_projekt_komponent_dispatch() where zeus_projekt_exekverare_finns_364()';
  v_cmd text := kommando;
  v_kcmd text := kommando_k;
  v_plan text;
  rel text;
  tid_agare uuid;
  t3 uuid;
  v_dispatch constant text := coalesce(current_setting('zeus.moln_dispatch_av', true), '');
begin
  -- Inget anrop till GitHub från självtestet (349:s spärr); värdet återställs sist.
  perform set_config('zeus.moln_dispatch_av', '1', true);
  if to_regclass('cron.job') is not null then
    execute $q$select string_agg(command, ' | ') from cron.job where jobname = 'zeus-projekt-dispatch'$q$ into v_cmd;
    execute $q$select coalesce(string_agg(command, ' | '), 'saknas') from cron.job where jobname = 'zeus-projekt-komponenter'$q$ into v_kcmd;
  end if;
  select md5(string_agg(x.nyckel || '=' || x.varde::text, '|' order by x.nyckel)) into fore_inst from zeus_installningar x;
  -- Självtestets egna spår: fixturärenden (kalla selftest_fordelare), 364:s ärenden vars uppdrag eller projekt inte finns
  -- (fixturerna rullas tillbaka; ett riktigt ärende pekar på ett uppdrag eller projekt som finns) och loggrader från den
  -- här transaktionen (at = now()). Andra vakters ärenden och ett svep i en annan transaktion räknas inte.
  select count(*) into fore_arende from zeus_arende z
   where z.kalla = 'selftest_fordelare'
      or (z.kalla = 'fordelare' and z.signatur like 'fordelare364:%'
          and not exists (select 1 from agent_tasks x where x.id::text = split_part(z.signatur, ':', 3))
          and not exists (select 1 from board_projects b where b.id::text = split_part(z.signatur, ':', 3)));
  select count(*) into fore_logg from zeus_fordelare_logg l where l.at = now();

  -- 1 (läser bara)
  if md5(pg_get_functiondef('public.zeus_parallelbygge_fyll()'::regprocedure)) <> 'ed529829fce0d932640d8c7bab41cf57' then
    m[1] := 'zeus_parallelbygge_fyll har inte 364:s källa';
  elsif v_cmd is distinct from kommando then
    m[1] := 'cron-jobbet zeus-projekt-dispatch har inte 364:s villkor: ' || coalesce(v_cmd, 'saknas');
  elsif v_kcmd not in (kommando_k, 'saknas') then
    m[1] := 'cron-jobbet zeus-projekt-komponenter har inte 364:s villkor: ' || v_kcmd;
  elsif not exists (select 1 from pg_trigger t where t.tgrelid = 'agent_tasks'::regclass and t.tgname = 'zeus_uppdrag_zz_familj_364'
                      and t.tgfoid = 'zeus_uppdrag_familj_364()'::regprocedure and t.tgenabled = 'O') then
    m[1] := 'triggern zeus_uppdrag_zz_familj_364 saknas eller är avstängd';
  elsif 'zeus_uppdrag_zz_familj_364' <= 'zeus_uppdrag_forsok_guard' then
    m[1] := 'triggern körs inte efter 042:s vakt';
  elsif (select coalesce(array_to_string(c.reloptions, ','), '') from pg_class c where c.oid = 'zeus_sjalvstandighet_dygn'::regclass) <> 'security_invoker=true'
        or (select c.relacl::text from pg_class c where c.oid = 'zeus_sjalvstandighet_dygn'::regclass) <> '{postgres=arwdDxtm/postgres,authenticated=r/postgres}'
           and (select c.relacl::text from pg_class c where c.oid = 'zeus_sjalvstandighet_dygn'::regclass) <> '{postgres=arwdDxt/postgres,authenticated=r/postgres}' then
    m[1] := 'vyn är inte security_invoker med bara authenticated som läsare';
  else
    foreach fn in array array['zeus_projekt_exekverare_finns_364()', 'zeus_fordelare_modellfel_364(text)', 'zeus_fordelare_lediga_364()',
                              'zeus_fordelare_avbrytbart_364(uuid)',
                              'zeus_fordelare_projekt_364()', 'zeus_fordelare_planera_364()', 'zeus_fordelare_ko_364()',
                              'zeus_fordelare_stang_364()', 'zeus_fordelare_svep_364()', 'zeus_uppdrag_familj_364()', 'zeus_selftest_arbetsfordelare_364()'] loop
      if has_function_privilege('anon', fn, 'execute') or has_function_privilege('authenticated', fn, 'execute')
         or has_function_privilege('service_role', fn, 'execute') then
        m[1] := coalesce(m[1], 'en API-roll kan köra ' || fn);
      end if;
    end loop;
  end if;

  -- 2 (a) avbryts och blir ett ärende
  begin
    update agent_workers set enabled = false where name <> 'zeus-cloud' and enabled;
    insert into board_projects (name, thesis, status) values ('Självtest 364', 'Fixtur för självtest 364. Rullas tillbaka.', 'aktiv')
    returning id into pid;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, created_at)
    values ('[TEXTLÄGE] [PROJEKT] Bygg vidare på projektet sjalvtest-364', ws_projekt, 'projekt', 1, pid, 'bygg', gammal)
    returning id into tid;
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ)
    values ('[TEXTLÄGE] [PROJEKT] Organisk marknadsföring för sjalvtest-364', ws_projekt, 'projekt', 1, pid, 'marknad')
    returning id into t2;
    -- Ett uppdrag som ägarens godkännande har lagt: mandatet och uppdraget i samma ögonblick (som 081:s trigger gör).
    -- Mandatet ger ingen publicering, så 081:s trigger lägger inget eget uppdrag.
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values (ws_zeus, 'Självtest 364', jsonb_build_object('problem', 'Fixtur för självtest 364.'), 'import', 'godkand', pid)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek, budget_verktyg_sek,
                                    budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla, godkand_at)
    values (pid, ide, null, null, 0, 0, 0, 0, '{}'::text[], 'Fixtur för självtest 364.', 'import', gammal + interval '1 second');
    perform set_config('zeus.ide_fn', '', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, created_at)
    values ('[TEXTLÄGE] [PROJEKT] Bygg vidare på projektet sjalvtest-364 (ägaren)', ws_projekt, 'projekt', 1, pid, 'bygg', gammal + interval '1 second')
    returning id into tid_agare;
    perform set_config('zeus.projekt_fn', '', true);
    k := zeus_fordelare_projekt_364();
    if (select status from agent_tasks where id = tid_agare) <> 'pending' then
      m[2] := 'ägarens uppdrag (samma ögonblick som mandatet) avbröts';
    end if;
    if m[2] is not null then
      null;
    elsif (select status from agent_tasks where id = tid) <> 'cancelled' then
      m[2] := 'det gamla uppdraget avbröts inte (' || (select status from agent_tasks where id = tid) || ')';
    elsif (select felko_orsak from agent_tasks where id = tid) not like '%Avbrutet av arbetsfördelaren (364)%' then
      m[2] := 'orsaken står inte på uppdraget';
    elsif (select status from agent_tasks where id = t2) <> 'pending' then
      m[2] := 'ett nytt uppdrag (yngre än fordelare.ko_max_min) avbröts';
    elsif (select count(*) from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:projekt:' || pid
             and a.ansvarig = 'zeus' and a.klass = 'arbete' and a.status = 'oppen' and a.project_id = pid
             and a.beskrivning like '%ingen exekverare kan ta arbetsytan projekt%' and a.beskrivning like '%Vägen framåt:%'
             and a.beskrivning like '%Återuppta:%') <> 1 then
      m[2] := 'ärendet hos zeus med orsaken saknas';
    elsif not exists (select 1 from agent_events e where e.task_id = tid and e.event_type = 'fordelare364_projekt_avbrutet') then
      m[2] := 'händelsen saknas';
    end if;
    if m[2] is null then
      update agent_tasks set created_at = gammal where id = t2;
      k := zeus_fordelare_projekt_364();
      if (select status from agent_tasks where id = t2) <> 'cancelled' then
        m[2] := 'det andra gamla uppdraget avbröts inte';
      elsif (select count(*) from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:projekt:' || pid) <> 1
            or (select antal from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:projekt:' || pid) <> 2 then
        m[2] := 'samma projekt fick ett andra ärende i stället för antal 2';
      end if;
    end if;
    if m[2] is null then
      perform set_config('zeus.projekt_fn', '1', true);
      insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, created_at)
      values ('[TEXTLÄGE] [PROJEKT] Bygg vidare på projektet sjalvtest-364 igen', ws_projekt, 'projekt', 1, pid, 'bygg', gammal)
      returning id into tid;
      perform set_config('zeus.projekt_fn', '', true);
      -- En påslagen arbetare utan förmågan projekt (som en kodarbetare utan zeus-produkter) är ingen exekverare.
      insert into agent_workers (name, enabled, capabilities) values ('sjalvtest-364-kod', true, array['board', 'bygge']);
      k := zeus_fordelare_stang_364();  -- egen sats: villkoret nedan ska se stängningen
      -- Bara det egna ärendet prövas: stängningen får samtidigt stänga riktiga ärenden vars orsak har försvunnit.
      if zeus_projekt_exekverare_finns_364() then
        m[2] := 'en arbetare utan förmågan projekt räknas som exekverare';
      elsif (select status from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:projekt:' || pid) is distinct from 'oppen' then
        m[2] := 'projektärendet stängdes fast ingen exekverare finns';
      end if;
    end if;
    if m[2] is null then
      insert into agent_workers (name, enabled, capabilities) values ('sjalvtest-364-dator', true, array['board', 'bygge', 'projekt']);
      n := zeus_fordelare_projekt_364();
      k := zeus_fordelare_stang_364();
      if not zeus_projekt_exekverare_finns_364() or n <> 0
         or (select status from agent_tasks where id = tid) <> 'pending' then
        m[2] := 'ett uppdrag avbröts fast en exekverare kan ta arbetsytan projekt';
      elsif k < 1
            or (select status from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:projekt:' || pid) is distinct from 'lost' then
        m[2] := 'projektärendet stängdes inte när en exekverare finns';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> rulla then m[2] := coalesce(m[2], 'fixturen föll: ' || sqlerrm); end if;
  end;

  -- 3 (a) dispatchen 07:15
  begin
    update agent_workers set enabled = false where name <> 'zeus-cloud' and enabled;
    update zeus_installningar set varde = '5' where nyckel = 'projekt.uppdrag_per_dygn';
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_skapa('Självtest 364 dispatch', jsonb_build_object(
      'problem', 'Frisörer tappar bokningar.', 'malgrupp', 'Svenska frisörsalonger',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Frågor i forum', 'kalla', 'forum', 'url', 'https://example.com/a')),
      'konkurrenter', 'Två verktyg', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Få köpare',
      'stoppvillkor', 'Ingen försäljning efter 300 kr'), null);
    ide := (svar ->> 'ide_id')::uuid; rad := (svar ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = rad;
    select x.sha into v_sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1;
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_godkann(ide, v_sha, 60, 0, 0, array['publicera', 'organiskt'], null, 0);
    pid := (svar ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    -- Ägarens uppdrag från godkännandet (created_at = mandatets godkand_at) avbryts aldrig, också när det är gammalt.
    select id into tid_agare from agent_tasks where projekt_id = pid and status = 'pending' and goal like '[TEXTLÄGE] [PROJEKT]%';
    if tid_agare is null or (select created_at from agent_tasks where id = tid_agare)
                             is distinct from (select godkand_at from zeus_projektmandat where project_id = pid) then
      m[3] := 'godkännandet lade inget uppdrag i samma transaktion som mandatet (fixturen prövar inte vakten)';
    end if;
    -- (Mandatet går inte att ändra (073:s zeus_ide_guard), så uppdraget kan inte åldras här; tests/db/arbetsfordelare_364.sh
    -- prövar hela vägen med ett gammalt mandat.)
    if m[3] is null and zeus_fordelare_avbrytbart_364(tid_agare) then
      m[3] := 'ägarens uppdrag från godkännandet räknas som dispatchens och skulle avbrytas';
    end if;
    -- Det första uppdraget (från godkännandet) tas bort ur vägen, så att dispatchen får skapa ett nytt.
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set status = 'cancelled' where projekt_id = pid and status = 'pending';
    perform set_config('zeus.uppdrag_fn', '', true);
    select count(*) into n from agent_tasks where projekt_id = pid;
    execute coalesce(v_cmd, kommando);
    if (select count(*) from agent_tasks where projekt_id = pid) <> n then
      m[3] := coalesce(m[3], 'dispatchen skapade ett [PROJEKT]-uppdrag fast ingen exekverare kan ta det');
    else
      insert into agent_workers (name, enabled, capabilities) values ('sjalvtest-364-dator', true, array['board', 'bygge', 'projekt']);
      execute coalesce(v_cmd, kommando);
      select id into tid from agent_tasks where projekt_id = pid and status = 'pending' and goal like '[TEXTLÄGE] [PROJEKT]%';
      if (select count(*) from agent_tasks where projekt_id = pid and status = 'pending' and goal like '[TEXTLÄGE] [PROJEKT]%') <> 1 then
        m[3] := coalesce(m[3], 'med en exekverare skapade dispatchen inget uppdrag (fixturen prövar inte vakten)');
      else
        -- Dispatchens uppdrag avbryts när exekveraren försvinner och det har legat i kö för länge.
        update agent_workers set enabled = false where name = 'sjalvtest-364-dator';
        update agent_tasks set created_at = gammal + interval '1 minute' where id = tid;
        if not zeus_fordelare_avbrytbart_364(tid) then
          m[3] := coalesce(m[3], 'dispatchens uppdrag räknas som ägarens');
        end if;
        perform zeus_fordelare_projekt_364();
        if (select status from agent_tasks where id = tid) <> 'cancelled' then
          m[3] := coalesce(m[3], 'dispatchens uppdrag avbröts inte (' || (select status from agent_tasks where id = tid) || ')');
        end if;
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> rulla then m[3] := coalesce(m[3], 'fixturen föll: ' || sqlerrm); end if;
  end;

  -- 4 (b) planeringen
  begin
    update zeus_installningar set varde = 'false' where nyckel = 'bygge.planera_auto';
    if zeus_fordelare_lediga_364() <> greatest(0, coalesce((zeus_installning('bygge.max_parallel_globalt') #>> '{}')::int, 4)
         - (select count(*)::int from zeus_moln_korningar where status in ('begard', 'startad') and byggorder_id is not null)) then
      m[4] := 'lediga platser räknas inte som taket minus aktiva byggkörningar';
    elsif zeus_fordelare_planera_364() <> 0 then
      m[4] := 'planeringen gick förbi bygge.planera_auto';
    end if;
    if m[4] is null then
      update zeus_installningar set varde = 'true' where nyckel = 'bygge.planera_auto';
      select count(*) into n from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN %';
      k := zeus_fordelare_planera_364();
      if k > zeus_fordelare_lediga_364() + 0 and k > coalesce((zeus_installning('bygge.max_parallel_globalt') #>> '{}')::int, 4) then
        m[4] := 'planeringen anropades fler gånger än det finns platser';
      elsif (select count(*) from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN %') - n <> k then
        m[4] := 'antalet planeringsuppdrag stämmer inte med svaret (' || k || ')';
      end if;
    end if;
    if m[4] is null then
      update zeus_installningar set varde = '1' where nyckel = 'bygge.max_parallel_globalt';
      if zeus_fordelare_lediga_364() = 0 and zeus_fordelare_planera_364() <> 0 then
        m[4] := 'planeringen anropades utan ledig plats';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> rulla then m[4] := coalesce(m[4], 'fixturen föll: ' || sqlerrm); end if;
  end;

  -- 5 (c) familjebyte
  begin
    -- Molnet av i blocket: annars begär varje fixturuppdrag i arbetsytan zeus en molnkörning i drift (172:s trigger).
    update zeus_installningar set varde = 'false' where nyckel = 'exekverare.molnet';
    insert into agent_workers (name, enabled) values ('sjalvtest-364-familj', false) returning id into wid;
    aid := zeus_arende_oppna(jsonb_build_object('klass', 'arbete', 'kalla', 'selftest_fordelare', 'signatur', 'prov364:familj',
                                                'ansvarig', 'claude', 'rubrik', 'Självtest 364', 'beskrivning', 'Fixtur för självtest 364.'));
    -- Uppdrag 1: modellfel, inget tidigare byte.
    insert into agent_tasks (goal, workspace_id, created_at) values ('[TEXTLÄGE] Självtest 364 utredning 1', ws_zeus, gammal) returning id into tid;
    insert into zeus_utredning (arende_id, forsok, task_id, leverantor, modell, tak_sek)
    values (aid, 1, tid, 'sjalvtest364a', 'modell-a', 20) returning id into uid;
    v_val := zeus_utredning_valj_modell(jsonb_build_object(
      'leverantorer', coalesce(zeus_utredning_inblandade(aid) -> 'leverantorer', '[]'::jsonb) || '["sjalvtest364a"]'::jsonb,
      'modeller', coalesce(zeus_utredning_inblandade(aid) -> 'modeller', '[]'::jsonb) || '["sjalvtest364a/modell-a"]'::jsonb));
    update agent_tasks set status = 'running', claimed_by = wid, claimed_at = now(), started_at = now() where id = tid;
    update agent_tasks set status = 'failed', error = 'modell-a: HTTP 529 overloaded_error' where id = tid;
    if v_val ->> 'leverantor' is not null and v_val ->> 'leverantor' <> 'sjalvtest364a' then
      if (select status || '/' || coalesce(i_felko, false)::text from agent_tasks where id = tid) <> 'pending/false' then
        m[5] := 'uppdraget fick inget nytt försök efter bytet';
      -- (uteslutna är text[]: "x = any ((select ...))" är underfrågeformen och jämför x med hela arrayen; därför exists.)
      elsif (select leverantor from zeus_utredning where id = uid) is distinct from v_val ->> 'leverantor'
            or (select modell from zeus_utredning where id = uid) is distinct from v_val ->> 'modell'
            or not exists (select 1 from zeus_utredning u where u.id = uid and 'sjalvtest364a' = any (u.uteslutna))
            or (select count(*) from zeus_familjebyte_364 f where f.task_id = tid and f.fran_familj = 'sjalvtest364a'
                  and f.fran_modell = 'modell-a' and f.till_familj = v_val ->> 'leverantor' and f.till_modell = v_val ->> 'modell') <> 1 then
        m[5] := 'låset bytte inte till en annan familj';
      elsif exists (select 1 from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:familj:' || tid) then
        m[5] := 'familjebytet gav ett ärende redan vid det första misslyckandet';
      elsif not exists (select 1 from agent_events e where e.task_id = tid and e.event_type = 'fordelare364_familjebyte') then
        m[5] := 'händelsen för familjebytet saknas';
      else
        -- Det andra misslyckandet efter det riktiga bytet (status failed, vilket fel som helst): felkön och ett ärende hos claude.
        update agent_tasks set status = 'running', claimed_by = wid, claimed_at = now(), started_at = now() where id = tid;
        update agent_tasks set status = 'failed', error = 'ValueError: ogiltigt svar från verktyget' where id = tid;
        if (select status || '/' || coalesce(i_felko, false)::text from agent_tasks where id = tid) <> 'failed/true'
           or not exists (select 1 from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:familj:' || tid
                            and a.ansvarig = 'claude' and a.status = 'oppen' and a.beskrivning like '%Andra misslyckandet%') then
          m[5] := 'det andra misslyckandet efter det riktiga bytet blev inte ett ärende hos claude i felkön';
        elsif (select count(*) from zeus_familjebyte_364 f where f.task_id = tid) <> 1 then
          m[5] := 'familjen byttes mer än en gång för samma uppdrag';
        end if;
      end if;
    elsif zeus_tillfalligt_fel('modell-a: HTTP 529 overloaded_error') and coalesce((zeus_installning('exekverare.omforsok') #>> '{}')::int, 0) >= 1 then
      -- N-M2: ingen annan familj och ett tillfälligt fel som 042 har lagt för omförsök (status pending): 042 avgör. (Förväntan
      -- från 042:s egna regler och inställningar.)
      if (select status || '/' || coalesce(i_felko, false)::text from agent_tasks where id = tid) <> 'pending/false'
         or exists (select 1 from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:familj:' || tid)
         or exists (select 1 from zeus_familjebyte_364 where task_id = tid) then
        m[5] := 'utan annan familj tog 364 över 042:s omförsök vid ett tillfälligt fel';
      elsif not zeus_tillfalligt_fel('modell-a: model_invalid') then
        -- Ett modellfel som 042 inte kör igen (felkön): utan annan familj blir det ett ärende hos claude.
        update agent_tasks set status = 'running', claimed_by = wid, claimed_at = now(), started_at = now() where id = tid;
        update agent_tasks set status = 'failed', error = 'modell-a: model_invalid' where id = tid;
        if (select status || '/' || coalesce(i_felko, false)::text from agent_tasks where id = tid) <> 'failed/true'
           or not exists (select 1 from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:familj:' || tid
                            and a.ansvarig = 'claude' and a.beskrivning like '%ingen annan modellfamilj%') then
          m[5] := 'utan annan familj blev uppdraget i felkön inte ett ärende hos claude';
        end if;
      end if;
    else
      if (select status || '/' || coalesce(i_felko, false)::text from agent_tasks where id = tid) <> 'failed/true'
         or not exists (select 1 from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:familj:' || tid
                          and a.ansvarig = 'claude' and a.beskrivning like '%ingen annan modellfamilj%') then
        m[5] := 'utan annan familj blev uppdraget inte ett ärende hos claude i felkön';
      end if;
    end if;
    -- Uppdrag 2: redan ett byte. En omstart (running -> pending utan modellfel) lämnas åt 042; nästa misslyckande med status
    -- failed (vilket fel som helst) blir ett ärende, som stängs när uppdraget lämnar felkön.
    if m[5] is null then
      insert into agent_tasks (goal, workspace_id, created_at) values ('[TEXTLÄGE] Självtest 364 utredning 2', ws_zeus, gammal) returning id into t2;
      aid := zeus_arende_oppna(jsonb_build_object('klass', 'arbete', 'kalla', 'selftest_fordelare', 'signatur', 'prov364:familj2',
                                                  'ansvarig', 'claude', 'rubrik', 'Självtest 364', 'beskrivning', 'Fixtur för självtest 364.'));
      insert into zeus_utredning (arende_id, forsok, task_id, leverantor, modell, tak_sek, status, avslutad_at)
      values (aid, 1, t2, 'sjalvtest364b', 'modell-b', 20, 'pagar', null);
      insert into zeus_familjebyte_364 (task_id, forsok, fran_familj, fran_modell, till_familj, till_modell)
      values (t2, 0, 'sjalvtest364a', 'modell-a', 'sjalvtest364b', 'modell-b');
      update agent_tasks set status = 'running', claimed_by = wid, claimed_at = now(), started_at = now() where id = t2;
      update agent_tasks set status = 'pending', claimed_by = null, claimed_at = null, error = '[avbrutet av omstart]' where id = t2;
      if (select status || '/' || coalesce(i_felko, false)::text from agent_tasks where id = t2) <> 'pending/false'
         or exists (select 1 from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:familj:' || t2) then
        m[5] := 'en omstart efter familjebytet räknades som det andra misslyckandet';
      end if;
    end if;
    if m[5] is null and zeus_tillfalligt_fel('timeout') and coalesce((zeus_installning('exekverare.omforsok') #>> '{}')::int, 0) >= 1 then
      -- 042:s omförsök vid ett tillfälligt fel (failed blir pending igen) lämnas också åt 042. (Förväntan från 042:s egna
      -- regler och inställningar, som för uppdrag 1.)
      update agent_tasks set status = 'running', claimed_by = wid, claimed_at = now(), started_at = now() where id = t2;
      update agent_tasks set status = 'failed', error = 'timeout' where id = t2;
      if (select status || '/' || coalesce(i_felko, false)::text from agent_tasks where id = t2) <> 'pending/false'
         or exists (select 1 from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:familj:' || t2) then
        m[5] := '042:s omförsök efter familjebytet räknades som det andra misslyckandet';
      end if;
    end if;
    if m[5] is null then
      update agent_tasks set status = 'running', claimed_by = wid, claimed_at = now(), started_at = now() where id = t2;
      update agent_tasks set status = 'failed', error = 'ValueError: ogiltigt svar från verktyget' where id = t2;
      if (select status || '/' || coalesce(i_felko, false)::text from agent_tasks where id = t2) <> 'failed/true'
         or not exists (select 1 from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:familj:' || t2
                          and a.ansvarig = 'claude' and a.beskrivning like '%Andra misslyckandet%') then
        m[5] := 'det andra misslyckandet blev inte ett ärende hos claude i felkön';
      else
        -- Bara det egna ärendet prövas: stängningen får samtidigt stänga riktiga ärenden vars orsak har försvunnit.
        perform zeus_fordelare_stang_364();
        if (select status from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:familj:' || t2) is distinct from 'oppen' then
          m[5] := 'familjeärendet stängdes medan uppdraget ligger i felkön';
        end if;
      end if;
    end if;
    if m[5] is null then
      perform set_config('zeus.uppdrag_fn', '1', true);
      update agent_tasks set status = 'cancelled', i_felko = false where id = t2;
      perform set_config('zeus.uppdrag_fn', '', true);
      k := zeus_fordelare_stang_364();
      if k < 1
         or (select status from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:familj:' || t2) is distinct from 'lost' then
        m[5] := 'familjeärendet stängdes inte när uppdraget lämnade felkön';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> rulla then m[5] := coalesce(m[5], 'fixturen föll: ' || sqlerrm); end if;
  end;
  -- Uppdrag 3: ett fel som inte är modellens lämnas åt 042 (ingen åtgärd, inget ärende).
  begin
    update zeus_installningar set varde = 'false' where nyckel = 'exekverare.molnet';
    insert into agent_workers (name, enabled) values ('sjalvtest-364-familj', false) returning id into wid;
    aid := zeus_arende_oppna(jsonb_build_object('klass', 'arbete', 'kalla', 'selftest_fordelare', 'signatur', 'prov364:familj3',
                                                'ansvarig', 'claude', 'rubrik', 'Självtest 364', 'beskrivning', 'Fixtur för självtest 364.'));
    insert into agent_tasks (goal, workspace_id, created_at) values ('[TEXTLÄGE] Självtest 364 utredning 3', ws_zeus, gammal) returning id into tid;
    insert into zeus_utredning (arende_id, forsok, task_id, leverantor, modell, tak_sek) values (aid, 1, tid, 'sjalvtest364a', 'modell-a', 20);
    update agent_tasks set status = 'running', claimed_by = wid, claimed_at = now(), started_at = now() where id = tid;
    update agent_tasks set status = 'failed', error = 'zeus_spärr: självtest 364' where id = tid;
    if exists (select 1 from zeus_familjebyte_364 where task_id = tid)
       or exists (select 1 from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:familj:' || tid)
       or (select leverantor from zeus_utredning where task_id = tid) <> 'sjalvtest364a' then
      m[5] := coalesce(m[5], 'ett fel som inte är modellens bytte familj eller gav ett ärende');
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> rulla then m[5] := coalesce(m[5], 'fixturen (3) föll: ' || sqlerrm); end if;
  end;

  -- 6 (d) kön
  -- Först med molnet som det är. I drift är molnexekveraren på, och fixturuppdraget (äldst i arbetsytan zeus) får då en
  -- begärd molnkörning i samma sats (172:s trigger zeus_moln_uppdrag_vantar). Ett uppdrag som molnet har begärt en körning
  -- för är inte i kö: (d) ger inget ärende för det. Utan körning (molnet av, ett hinder eller en annan körning först)
  -- finns inget att pröva här.
  begin
    insert into agent_tasks (goal, workspace_id, created_at) values ('[TEXTLÄGE] Självtest 364 kö med molnkörning', ws_zeus, gammal) returning id into tid;
    if exists (select 1 from zeus_moln_korningar mk where mk.task_id = tid and mk.status in ('begard', 'startad')) then
      r := zeus_fordelare_ko_364();
      if exists (select 1 from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:ko:' || tid) then
        m[6] := 'ett uppdrag med en begärd molnkörning blev ett köärende';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> rulla then m[6] := coalesce(m[6], 'fixturen (molnkörning) föll: ' || sqlerrm); end if;
  end;
  begin
    -- Resten med molnet av i blocket: fixturuppdragen får ingen molnkörning och ligger i kö, och orsaken i ärendet är
    -- zeus_moln_hinder (molnet_av).
    update zeus_installningar set varde = 'false' where nyckel = 'exekverare.molnet';
    insert into agent_tasks (goal, workspace_id, created_at) values ('[TEXTLÄGE] Självtest 364 kö', ws_zeus, gammal) returning id into tid;
    if exists (select 1 from zeus_moln_korningar mk where mk.task_id = tid) then
      m[6] := 'fixturuppdraget fick en molnkörning fast exekverare.molnet är av (fixturen prövar inte kön)';
    end if;
    r := zeus_fordelare_ko_364();
    v := (select a.ansvarig || '|' || a.status || '|' || a.antal || '|' || a.beskrivning from zeus_arende a
           where a.kalla = 'fordelare' and a.signatur = 'fordelare364:ko:' || tid);
    if m[6] is not null then
      null;
    elsif v is null then
      m[6] := 'inget ärende för uppdraget i kö (' || r::text || ')';
    elsif v not like 'claude|oppen|1|%' then
      m[6] := 'ärendet har fel ansvarig, status eller antal: ' || left(v, 40);
    elsif v not like '%Orsak: ' || coalesce('zeus_moln_hinder: ' || zeus_moln_hinder(), 'inget hinder i zeus_moln_hinder') || '%' then
      m[6] := 'orsaken är inte zeus_moln_hinder: ' || left(v, 300);
    end if;
    if m[6] is null then
      r := zeus_fordelare_ko_364();
      if (select count(*) from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:ko:' || tid) <> 1
         or (select antal from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:ko:' || tid) <> 2 then
        m[6] := 'ett andra svep skapade ett nytt ärende i stället för antal 2';
      end if;
    end if;
    -- Stängt medan uppdraget ligger kvar i kö: inget nytt ärende (och ingen ny utredning) för samma uppdrag.
    if m[6] is null then
      perform zeus_arende_uppdatera((select a.id from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:ko:' || tid
                                       and a.status = 'oppen'), 'stangd', 'Självtest 364: stängt av en utredning.');
      r := zeus_fordelare_ko_364();
      r := zeus_fordelare_ko_364();
      if (select count(*) from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:ko:' || tid) <> 1
         or (select status from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:ko:' || tid) <> 'stangd' then
        m[6] := 'ett stängt köärende öppnades igen för samma uppdrag i kö';
      end if;
    end if;
    -- Kommer uppdraget i kö på nytt efter stängningen (042:s nasta_forsok_at) får det ett nytt ärende.
    if m[6] is null then
      update zeus_arende a set stangd_at = gammal - interval '1 day' where a.kalla = 'fordelare' and a.signatur = 'fordelare364:ko:' || tid;
      r := zeus_fordelare_ko_364();
      if (select count(*) from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:ko:' || tid and a.status = 'oppen') <> 1 then
        m[6] := 'uppdraget fick inget nytt ärende när det kom i kö efter stängningen';
      end if;
    end if;
    if m[6] is null then
      perform set_config('zeus.uppdrag_fn', '1', true);
      update agent_tasks set status = 'cancelled' where id = tid;
      perform set_config('zeus.uppdrag_fn', '', true);
      r := zeus_fordelare_ko_364();
      if exists (select 1 from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:ko:' || tid and a.status in ('oppen', 'pagar')) then
        m[6] := 'ärendet blev inte löst när uppdraget lämnade kön';
      end if;
    end if;
    -- N-M1: kö -> ärende -> taget -> löst av 364 -> i kö igen (omstart; 042 behåller nasta_forsok_at) -> ett nytt ärende
    -- fordelare.ko_max_min efter 364:s stängning, inte förr.
    if m[6] is null then
      insert into agent_workers (name, enabled) values ('sjalvtest-364-ko', false) returning id into wid;
      insert into agent_tasks (goal, workspace_id, created_at) values ('[TEXTLÄGE] Självtest 364 kö igen', ws_zeus, gammal) returning id into t3;
      r := zeus_fordelare_ko_364();
      update agent_tasks set status = 'claimed', claimed_by = wid, claimed_at = now() where id = t3;
      r := zeus_fordelare_ko_364();
      update agent_tasks set status = 'pending', claimed_by = null, claimed_at = null, error = '[avbrutet av omstart]' where id = t3;
      r := zeus_fordelare_ko_364();
      if (select string_agg(a.status, ',' order by a.skapad_at, a.status) from zeus_arende a
           where a.kalla = 'fordelare' and a.signatur = 'fordelare364:ko:' || t3) is distinct from 'lost' then
        m[6] := 'kedjan före fordelare.ko_max_min: ' || coalesce((select string_agg(a.status, ',') from zeus_arende a
                                                                where a.kalla = 'fordelare' and a.signatur = 'fordelare364:ko:' || t3), 'inget ärende');
      end if;
    end if;
    if m[6] is null then
      update zeus_arende a set stangd_at = now() - make_interval(mins => coalesce((zeus_installning('fordelare.ko_max_min') #>> '{}')::int, 30) + 1)
       where a.kalla = 'fordelare' and a.signatur = 'fordelare364:ko:' || t3;
      r := zeus_fordelare_ko_364();
      if (select count(*) from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:ko:' || t3 and a.status = 'oppen') <> 1 then
        m[6] := 'ett uppdrag som togs och kom i kö igen fick inget nytt ärende efter fordelare.ko_max_min (364:s egen stängning undertryckte det)';
      end if;
    end if;
    -- Bortre gräns: i kö över 24 timmar ger alltid ett öppet ärende, också när en människa har stängt det, högst ett per dygn.
    if m[6] is null then
      perform zeus_arende_uppdatera((select a.id from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:ko:' || t3
                                       and a.status = 'oppen'), 'stangd', 'Självtest 364: stängt av ägaren.');
      r := zeus_fordelare_ko_364();
      if exists (select 1 from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:ko:' || t3 and a.status = 'oppen') then
        m[6] := 'ett ärende som stängts i dag öppnades igen samma dygn';
      else
        update zeus_arende a set skapad_at = now() - interval '25 hours'
         where a.kalla = 'fordelare' and a.signatur = 'fordelare364:ko:' || t3;
        r := zeus_fordelare_ko_364();
        if (select count(*) from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:ko:' || t3 and a.status = 'oppen'
              and a.ansvarig = 'claude') <> 1 then
          m[6] := 'ett uppdrag i kö över 24 timmar fick inget öppet ärende efter en stängning för mer än ett dygn sedan';
        end if;
      end if;
    end if;
    -- Ett projektuppdrag i kö får också ett ärende hos claude (inget hos zeus, som skulle starta en betald utredning).
    if m[6] is null then
      insert into board_projects (name, thesis, status) values ('Självtest 364 kö', 'Fixtur för självtest 364. Rullas tillbaka.', 'aktiv')
      returning id into pid;
      perform set_config('zeus.projekt_fn', '1', true);
      insert into agent_tasks (goal, workspace_id, budget_sek, projekt_id, projekt_typ, created_at)
      values ('[TEXTLÄGE] Självtest 364 kö i projekt', ws_zeus, 1, pid, 'bygg', gammal) returning id into t2;
      perform set_config('zeus.projekt_fn', '', true);
      r := zeus_fordelare_ko_364();
      if (select a.ansvarig from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:ko:' || t2) is distinct from 'claude' then
        m[6] := 'köärendet för ett projektuppdrag är inte hos claude: '
                || coalesce((select a.ansvarig from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:ko:' || t2), 'inget ärende');
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> rulla then m[6] := coalesce(m[6], 'fixturen föll: ' || sqlerrm); end if;
  end;

  -- 7 (e) vyn och svepet
  begin
    insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] Självtest 364 vy', ws_zeus);
    if (select count(*) from zeus_sjalvstandighet_dygn) <> 14 then
      m[7] := 'vyn har inte 14 dygn';
    elsif (select max(dag) from zeus_sjalvstandighet_dygn) <> (now() at time zone 'Europe/Stockholm')::date
          or (select min(dag) from zeus_sjalvstandighet_dygn) <> (now() at time zone 'Europe/Stockholm')::date - 13 then
      m[7] := 'dygnen är inte de 14 senaste i svensk tid';
    elsif (select skapade from zeus_sjalvstandighet_dygn where dag = (now() at time zone 'Europe/Stockholm')::date)
          < (select count(*) from agent_tasks where created_at >= ((now() at time zone 'Europe/Stockholm')::date::timestamp at time zone 'Europe/Stockholm')) then
      m[7] := 'dagens uppdrag räknas inte';
    elsif exists (select 1 from zeus_sjalvstandighet_dygn where tomma_platsminuter < 0 or platser < 1) then
      m[7] := 'tomma platsminuter eller platser är negativa';
    end if;
    -- Ett uppdrag som 364 avbryter räknas som avbrutet, och ett nytt ärende (253:s rad vad arende) är inget eget beslut.
    if m[7] is null then
      select avbrutna, zeus_beslut into k, n from zeus_sjalvstandighet_dygn where dag = (now() at time zone 'Europe/Stockholm')::date;
      perform set_config('zeus.uppdrag_fn', '1', true);
      update agent_tasks set status = 'cancelled', completed_at = now(),
             felko_orsak = 'Avbrutet av arbetsfördelaren (364): ingen exekverare kan ta arbetsytan projekt.'
       where id = (select id from agent_tasks where goal = '[TEXTLÄGE] Självtest 364 vy');
      perform set_config('zeus.uppdrag_fn', '', true);
      perform zeus_arende_oppna(jsonb_build_object('klass', 'arbete', 'kalla', 'selftest_fordelare', 'signatur', 'prov364:vy',
                                                   'ansvarig', 'claude', 'rubrik', 'Självtest 364', 'beskrivning', 'Fixtur för självtest 364.'));
      if (select avbrutna from zeus_sjalvstandighet_dygn where dag = (now() at time zone 'Europe/Stockholm')::date) <> k + 1 then
        m[7] := 'ett uppdrag som 364 avbröt räknas inte som avbrutet';
      elsif (select zeus_beslut from zeus_sjalvstandighet_dygn where dag = (now() at time zone 'Europe/Stockholm')::date) <> n then
        m[7] := 'ett nytt ärende räknades som Zeus eget beslut';
      end if;
    end if;
    if m[7] is null then
      execute 'explain (format json) select * from zeus_sjalvstandighet_dygn' into v_plan;
      foreach rel in array array['agent_tasks', 'zeus_agarbeslut', 'zeus_sjalvandring', 'zeus_vaxel_log', 'zeus_moln_korningar'] loop
        k := (length(v_plan) - length(replace(v_plan, '"Relation Name": "' || rel || '"', ''))) / length('"Relation Name": "' || rel || '"');
        if k <> 1 then
          m[7] := coalesce(m[7], 'vyn läser ' || rel || ' ' || k || ' gånger (väntat en)');
        end if;
      end loop;
    end if;
    if m[7] is null then
      update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
      r := zeus_fordelare_svep_364();
      if r is distinct from '{"nodstopp": true}'::jsonb then
        m[7] := 'svepet arbetade under nödstopp: ' || r::text;
      end if;
      update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
      update zeus_installningar set varde = 'false' where nyckel = 'fordelare.pa';
      r := zeus_fordelare_svep_364();
      if r is distinct from '{"av": true}'::jsonb then
        m[7] := coalesce(m[7], 'svepet arbetade fast fordelare.pa är av: ' || r::text);
      elsif (select count(*) from zeus_fordelare_logg l where l.at = now()) <> fore_logg + 2 then
        m[7] := 'svepet loggade inte';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> rulla then m[7] := coalesce(m[7], 'fixturen föll: ' || sqlerrm); end if;
  end;

  -- 8 (läser bara)
  if exists (select 1 from agent_tasks where goal like '[TEXTLÄGE] Självtest 364%' or goal like '%sjalvtest-364%')
     or exists (select 1 from board_projects where name like 'Självtest 364%')
     or exists (select 1 from agent_workers where name like 'sjalvtest-364%') then
    m[8] := 'en fixtur blev kvar';
  elsif (select count(*) from zeus_arende z
          where z.kalla = 'selftest_fordelare'
             or (z.kalla = 'fordelare' and z.signatur like 'fordelare364:%'
                 and not exists (select 1 from agent_tasks x where x.id::text = split_part(z.signatur, ':', 3))
                 and not exists (select 1 from board_projects b where b.id::text = split_part(z.signatur, ':', 3)))) <> fore_arende
        or (select count(*) from zeus_fordelare_logg l where l.at = now()) <> fore_logg then
    m[8] := 'ett ärende eller en loggrad blev kvar';
  elsif (select md5(string_agg(x.nyckel || '=' || x.varde::text, '|' order by x.nyckel)) from zeus_installningar x) is distinct from fore_inst then
    m[8] := 'inställningarna ändrades';
  end if;

  perform set_config('zeus.moln_dispatch_av', v_dispatch, true);
  for k in 1..8 loop
    test := rubriker[k]; ok := m[k] is null; detalj := coalesce(m[k], 'ok'); return next;
  end loop;
end $$;
revoke all on function public.zeus_selftest_arbetsfordelare_364() from public, anon, authenticated, service_role;

-- ================================================================ 12. efterkontroll
do $efter364$
declare
  r record;
  st record;
begin
  for r in select * from (values
      ('public.zeus_parallelbygge_fyll()', 'ed529829fce0d932640d8c7bab41cf57', true, 'v'),
      ('public.zeus_projekt_exekverare_finns_364()', 'f9e23b654a42082a40db755145bf2aad', true, 's'),
      ('public.zeus_fordelare_modellfel_364(text)', '7ac663a40c4757314a827d54017a2e58', false, 's'),
      ('public.zeus_fordelare_lediga_364()', '415cad9921dfc764216cfeab6357f3f2', true, 's'),
      ('public.zeus_fordelare_avbrytbart_364(uuid)', 'f2185be5fc6c29d55fd93f9aee6d4ad8', true, 's'),
      ('public.zeus_fordelare_projekt_364()', '3170ca213845fe1a7b2dcdf304e049ae', true, 'v'),
      ('public.zeus_fordelare_planera_364()', '2ff878f94cb1bd5dca3f9165c5cfd6b3', true, 'v'),
      ('public.zeus_fordelare_ko_364()', '14d32b16b9ea9c1ca067b53c9cbc262c', true, 'v'),
      ('public.zeus_fordelare_stang_364()', '41a334df1fbbd90961f2eed52e072969', true, 'v'),
      ('public.zeus_fordelare_svep_364()', '0410e5fa8a3bab7fd4d9959b1e545f42', true, 'v'),
      ('public.zeus_uppdrag_familj_364()', '648a365d94315909222862d5f28f1888', true, 'v'),
      ('public.zeus_selftest_arbetsfordelare_364()', '9430033273e70e3634cdfb45eef0d032', false, 'v')) x(fn, efter, secdef, vol) loop
    if not exists (select 1 from pg_proc p where p.oid = to_regprocedure(r.fn)
                     and md5(pg_get_functiondef(p.oid)) = r.efter
                     and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = '{postgres=X/postgres}'
                     and p.prosecdef = r.secdef and p.provolatile = r.vol and p.proconfig = array['search_path=public']) then
      raise exception '364: % har inte 364:s källa, ägare, ACL, security, volatilitet och search_path', r.fn;
    end if;
  end loop;
  select count(*) filter (where s.ok is true) as gron, count(*) as alla,
         string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true) as roda
    into st from public.zeus_selftest_arbetsfordelare_364() s;
  if st.gron <> st.alla or st.alla = 0 then
    raise exception '364: självtestet är %/% efter installationen: %', st.gron, st.alla, left(coalesce(st.roda, ''), 1500);
  end if;
end $efter364$;
