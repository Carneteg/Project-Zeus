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
-- (a) Ett [PROJEKT]-uppdrag i arbetsytan projekt som ingen exekverare kan ta blir aldrig en molnkörning (att vidga
--     urvalet skulle begära körningar som löparen inte kan ta, och tre sådana på en timme ger starter_uteblir, som
--     stoppar hela molnet) och inte heller en byggorder (en order kräver en godkänd plan, en del och ett eget repo;
--     ett fritt projektmål har ingetdera). zeus_fordelare_projekt_364 avbryter det i stället när det har legat i kö
--     längre än fordelare.ko_max_min, med 261:s mönster (zeus.uppdrag_fn, orsaken i felko_orsak), skriver dess
--     inplanerade tillägg som hinder (143) och öppnar ett ärende, ett per projekt (kalla fordelare, signatur
--     fordelare364:projekt:<projekt>, klass arbete, ansvarig zeus, så att Zeus egen utredning (261) tar det; tabellen
--     tillåter varje ansvarig som matchar ^[a-z_-]{2,40}$). Ärendet säger varför och vad som tar över: byggvägen när en
--     godkänd plan finns, annars planeringen i (b) eller hindret som stoppar den (zeus_nasta_plan_hinder).
--     Dispatchen kl. 07:15 (cron-jobbet zeus-projekt-dispatch, 081) skapar inget nytt [PROJEKT]-uppdrag så länge ingen
--     exekverare kan ta arbetsytan projekt: jobbets kommando får ett villkor ('select zeus_projekt_dispatch() where
--     zeus_projekt_exekverare_finns_364()'; villkoret är ett engångsfilter som prövas före anropet). Funktionen
--     zeus_projekt_dispatch ändras inte, eftersom 343:s självtest binder dess källa och 210:s självtest väntar sig att
--     den skapar uppdrag. Utan exekverare körs alltså inte heller dispatchens hinderrader för väntande tillägg.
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
--     uppdraget får ett nytt försök om en minut, också om 042 lade det i felkön. Finns ingen annan familj, eller
--     fallerar uppdraget igen efter bytet, ligger det i felkön och ett ärende öppnas hos claude (signatur
--     fordelare364:familj:<uppdrag>). Byggordrar har redan familjebyte genom 199/203 och 339 och omfattas inte.
-- (d) Ett uppdrag som har legat i kö (pending, inte taget, förfallet, inte väntande på beroende, råd eller paus,
--     ingen aktiv molnkörning) längre än fordelare.ko_max_min (standard 30) blir ett ärende (signatur
--     fordelare364:ko:<uppdrag>) med orsaken från zeus_moln_hinder (byggorder: zeus_moln_bygghinder), eller köläget.
--     Ansvarig zeus när uppdraget hör till ett projekt (ett fastnat projekt), annars claude. Samma mönster som 341:
--     zeus_arende_oppna är idempotent på källa och signatur (ett öppet ärende räknas upp), högst
--     fordelare.max_nya_per_svep nya per svep, och ärendet blir löst när uppdraget inte längre ligger i kö.
-- (e) Vyn zeus_sjalvstandighet_dygn (security_invoker, bara authenticated läser; RLS släpper bara ägaren): de senaste
--     14 dygnen i Europe/Stockholm med uppdrag skapade, klara och fallerade (felkön), andel fel, tomma
--     byggplatsminuter (dagens tak bygge.max_parallel_globalt gånger dygnets minuter minus byggkörningarnas minuter;
--     taket är dagens värde eftersom historiken inte sparas), ägarbeslut (besvarade i zeus_agarbeslut) mot Zeus egna
--     beslut (zeus_sjalvandring), och kostnad (växelns logg och molnkörningarna).
--
-- Ersätts (en exakt textersättning som i 339, så ägare, ACL, säkerhet, volatilitet och search_path står kvar):
--   zeus_parallelbygge_fyll()  527cc0141c0af82cf6be7e3e28740aaf -> ed529829fce0d932640d8c7bab41cf57
-- md5(pg_get_functiondef) i en PG16-kedja i driftens ordning (scripts/isolerat_prov.bas_ordning); driftens värden är
-- inte lästa härifrån. Cron-jobbet zeus-projekt-dispatch: schemat '15 7 * * *' och kommandot
-- 'select zeus_projekt_dispatch()' (081) blir 'select zeus_projekt_dispatch() where zeus_projekt_exekverare_finns_364()';
-- ett annat schema eller kommando stoppar allt. Utan cron.job (lokala prov) ändras inget jobb. 042:s zeus_uppdrag_forsok_guard (94fa7c6c5fd7c0236852f7f984c54a2c) ersätts inte men måste ha
-- den källan, eftersom (c) bygger på dess beslut. Okänd källa stoppar allt innan något ändras.
-- Nya inställningar: fordelare.pa, fordelare.ko_max_min, fordelare.max_nya_per_svep, fordelare.modellfel.
-- Självtest: zeus_selftest_arbetsfordelare_364() (rullas tillbaka). Prov: tests/db/arbetsfordelare_364.sh (i
-- tests/db/selftest.sh) och tests/test_migration_364.py. Återställning: supabase/rollback/364_arbetsfordelare.sql.
-- Driftordning: kräver 042, 081, 143, 212, 230, 252, 253, 261 och 341; körs efter 363.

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
  -- 081:s cron-jobb för dispatchen: exakt ett, med 081:s schema och kommando eller redan 364:s.
  if to_regclass('cron.job') is not null then
    execute $q$select count(*) from cron.job where jobname = 'zeus-projekt-dispatch'$q$ into v;
    if v <> '1' then
      raise exception 'zeus_spärr: 364: cron-jobbet zeus-projekt-dispatch finns % gånger; ingenting ändrat', v;
    end if;
    execute $q$select count(*) from cron.job where jobname = 'zeus-projekt-dispatch' and schedule = '15 7 * * *'
                 and command in ('select zeus_projekt_dispatch()',
                                 'select zeus_projekt_dispatch() where zeus_projekt_exekverare_finns_364()')$q$ into v;
    if v <> '1' then
      raise exception 'zeus_spärr: 364: cron-jobbet zeus-projekt-dispatch har inte 081:s schema och kommando; ingenting ändrat';
    end if;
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
     or to_regclass('public.zeus_byggorder') is null or to_regclass('public.zeus_moln_korningar') is null then
    raise exception 'zeus_spärr: 364 kräver 143, 230, 252, 253 och 261 (planeringen, molnets hinder, ärendena, tilläggen och utredningen); ingenting ändrat';
  end if;
  -- Nya objekt: saknas, eller har exakt 364:s källa.
  for r in select * from (values
      ('public.zeus_projekt_exekverare_finns_364()', 'b1a39077c81c8f0259eb3a83cf3be854'),
      ('public.zeus_fordelare_modellfel_364(text)', '7ac663a40c4757314a827d54017a2e58'),
      ('public.zeus_fordelare_lediga_364()', '415cad9921dfc764216cfeab6357f3f2'),
      ('public.zeus_fordelare_projekt_364()', '40410fcffdcd1562d9bcf7b258cc9270'),
      ('public.zeus_fordelare_planera_364()', '2ff878f94cb1bd5dca3f9165c5cfd6b3'),
      ('public.zeus_fordelare_ko_364()', 'b3268fb31b9e4bc0d0b5d47bb2ef2fb9'),
      ('public.zeus_fordelare_svep_364()', 'd7559bee9eeb457dd2adcde90e0c3845'),
      ('public.zeus_uppdrag_familj_364()', '3b51acbcd0d8a7dcb14b4e1b132372a1'),
      ('public.zeus_selftest_arbetsfordelare_364()', '27c37b9d2c4e063ecfb8f6f21fa4e545')) x(fn, efter) loop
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
-- Finns en påslagen exekverare som kan ta arbetsytan projekt? Bara en datorarbetare gör det: molnet (zeus-cloud) tar
-- bara arbetsytan zeus i zeus-cloud-run.yml, och projekt bara riktat och V5-grindat i zeus-build-live.yml.
create or replace function public.zeus_projekt_exekverare_finns_364()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from agent_workers w where w.enabled and w.name <> 'zeus-cloud')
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
            order by a.created_at
            for update of a skip locked loop
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks
       set status = 'cancelled', i_felko = false,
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
                          || 'Dispatchen 07:15 skapar inga nya [PROJEKT]-uppdrag så länge ingen exekverare finns (364).', 4000),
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
begin
  for t in select x.id, x.goal, x.projekt_id, x.created_at, x.nasta_forsok_at, w.slug,
                  exists (select 1 from zeus_byggorder o where o.task_id = x.id) as bygge
             from agent_tasks x join zeus_workspaces w on w.id = x.workspace_id
            where x.status = 'pending' and x.claimed_by is null and not coalesce(x.i_felko, false)
              and coalesce(x.nasta_forsok_at, x.created_at) < now() - make_interval(mins => v_min)
              and not (x.vantar_pa is not null and zeus_uppdrag_vantar(x.id))
              and not (x.rad_roll is not distinct from 'domare' and zeus_rad_domaren_vantar(x.rad_id))
              and not (x.rad_roll is not distinct from 'board' and zeus_rad_board_vantar(x.rad_id))
              and not (x.projekt_id is not null and zeus_projekt_pausar(x.projekt_id))
              and not exists (select 1 from zeus_moln_korningar m where m.task_id = x.id and m.status in ('begard', 'startad'))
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
        'klass', 'arbete', 'kalla', 'fordelare', 'ansvarig', case when t.projekt_id is not null then 'zeus' else 'claude' end,
        'signatur', 'fordelare364:ko:' || t.id, 'project_id', t.projekt_id, 'task_id', t.id,
        'rubrik', left('Uppdrag i kö över ' || v_min || ' min: ' || regexp_replace(coalesce(t.goal, ''), '\s+', ' ', 'g'), 200),
        'beskrivning', left('Vad: uppdraget ' || t.id || ' i arbetsytan ' || t.slug || ' har väntat sedan '
                            || to_char(coalesce(t.nasta_forsok_at, t.created_at) at time zone 'Europe/Stockholm', 'YYYY-MM-DD HH24:MI')
                            || ' (svensk tid) utan att någon har tagit det.' || chr(10) || 'Orsak: ' || v_orsak || chr(10)
                            || 'Regeln: fordelare.ko_max_min = ' || v_min || ' minuter (364). Ärendet blir löst när uppdraget tas eller avslutas.', 4000),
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
    perform zeus_arende_uppdatera(a.id, 'lost', 'Uppdraget togs, avslutades eller ligger inte längre i kö (364).');
    losta := losta + 1;
  end loop;
  return jsonb_build_object('nya', nya, 'uppdaterade', uppd, 'losta', losta, 'vantar', vantar);
end $$;
revoke all on function public.zeus_fordelare_ko_364() from public, anon, authenticated, service_role;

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
create or replace view public.zeus_sjalvstandighet_dygn with (security_invoker = true) as
with tak as (
  select coalesce((select (x.varde #>> '{}')::int from public.zeus_installningar x where x.nyckel = 'bygge.max_parallel_globalt'), 4) as platser
), dagar as (
  select d::date as dag, (d::date::timestamp at time zone 'Europe/Stockholm') as fran,
         ((d::date + 1)::timestamp at time zone 'Europe/Stockholm') as till
    from generate_series((now() at time zone 'Europe/Stockholm')::date - 13, (now() at time zone 'Europe/Stockholm')::date, interval '1 day') d
), tal as (
  select g.dag, g.fran, g.till,
    (select count(*) from public.agent_tasks t where t.created_at >= g.fran and t.created_at < g.till)::integer as skapade,
    (select count(*) from public.agent_tasks t where t.status = 'completed' and t.completed_at >= g.fran and t.completed_at < g.till)::integer as klara,
    (select count(*) from public.agent_tasks t where t.felko_at >= g.fran and t.felko_at < g.till)::integer as fallerade,
    (select count(*) from public.zeus_agarbeslut b where b.besvarad_at >= g.fran and b.besvarad_at < g.till)::integer as agarbeslut,
    (select count(*) from public.zeus_sjalvandring s where s.skapad_at >= g.fran and s.skapad_at < g.till)::integer as zeus_beslut,
    round(greatest(0, (select platser from tak) * extract(epoch from (least(g.till, now()) - g.fran)) / 60
      - coalesce((select sum(extract(epoch from (least(coalesce(k.klar_at, now()), g.till) - greatest(coalesce(k.startad_at, k.begard_at), g.fran))) / 60)
                    from public.zeus_moln_korningar k
                   where k.byggorder_id is not null and coalesce(k.startad_at, k.begard_at) < g.till
                     and coalesce(k.klar_at, now()) > g.fran), 0)))::integer as tomma_platsminuter,
    coalesce((select sum(v.kostnad_sek) from public.zeus_vaxel_log v where v.created_at >= g.fran and v.created_at < g.till), 0)::numeric(12, 2) as kostnad_modeller_sek,
    coalesce((select sum(k.kostnad_sek) from public.zeus_moln_korningar k where k.klar_at >= g.fran and k.klar_at < g.till), 0)::numeric(12, 2) as kostnad_moln_sek
  from dagar g
)
select dag, skapade, klara, fallerade,
       case when klara + fallerade > 0 then round(fallerade::numeric / (klara + fallerade), 3) end as andel_fel,
       tomma_platsminuter, (select platser from tak) as platser,
       agarbeslut, zeus_beslut,
       case when agarbeslut + zeus_beslut > 0 then round(zeus_beslut::numeric / (agarbeslut + zeus_beslut), 3) end as andel_zeus_beslut,
       kostnad_modeller_sek, kostnad_moln_sek, (kostnad_modeller_sek + kostnad_moln_sek)::numeric(12, 2) as kostnad_sek
  from tal;
comment on view public.zeus_sjalvstandighet_dygn is '364: självständighet per dygn i svensk tid, 14 dygn (RLS: bara ägaren). Fallerade = uppdrag som lades i felkön det dygnet. Tomma platsminuter = dagens tak bygge.max_parallel_globalt gånger dygnets (hittills förflutna) minuter minus byggkörningarnas minuter; taket är dagens värde eftersom historiken inte sparas, och den vanliga molnplatsen (ett uppdrag i taget) räknas inte. Ägarbeslut = besvarade frågor i zeus_agarbeslut; Zeus beslut = rader i zeus_sjalvandring. Kostnad = växelns logg plus molnkörningarna.';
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

-- ================================================================ 10b. dispatchen 07:15 får ett villkor
do $cron364$
begin
  if to_regclass('cron.job') is not null then
    perform cron.schedule('zeus-projekt-dispatch', '15 7 * * *',
                          'select zeus_projekt_dispatch() where zeus_projekt_exekverare_finns_364()');
    if (select count(*) from cron.job where jobname = 'zeus-projekt-dispatch' and schedule = '15 7 * * *'
          and command = 'select zeus_projekt_dispatch() where zeus_projekt_exekverare_finns_364()') <> 1 then
      raise exception 'zeus_spärr: 364: cron-jobbet zeus-projekt-dispatch fick inte villkoret';
    end if;
  end if;
end $cron364$;

-- ================================================================ 11. självtest
-- Varje del arbetar med egna fixturer i ett block som rullas tillbaka (raise med rulla). Fixturerna är äldre än alla
-- riktiga uppdrag, så att de kommer först i svepens ordning; riktiga rader kan också påverkas i blocket men rullas tillbaka.
create or replace function public.zeus_selftest_arbetsfordelare_364()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  rubriker text[] := array[
    '1. källorna och rättigheterna: fyllningen har 364:s källa, dispatchens cron-jobb (när cron.job finns) har 364:s villkor, triggern för familjebyte ligger efter 042:s vakt, ingen API-roll kör de nya funktionerna, vyn är security_invoker och bara authenticated läser',
    '2. (a) ett [PROJEKT]-uppdrag som ingen exekverare kan ta avbryts efter fordelare.ko_max_min och blir ett ärende hos zeus, ett per projekt; ett nytt uppdrag eller en exekverare som finns ändrar det inte',
    '3. (a) dispatchen 07:15 (cron-jobbets kommando) skapar inget [PROJEKT]-uppdrag utan exekverare, men gör det med en',
    '4. (b) planeringen anropas högst en gång per ledig byggplats, med planeringens egna spärrar',
    '5. (c) ett modellfel i en utredning byter familj en gång (eller blir ett ärende när ingen annan familj finns); det andra misslyckandet blir ett ärende hos claude; andra fel lämnas åt 042',
    '6. (d) ett uppdrag i kö längre än fordelare.ko_max_min blir ett ärende med orsaken från zeus_moln_hinder, en gång, och ärendet blir löst när uppdraget inte längre ligger i kö',
    '7. (e) vyn har 14 dygn i svensk tid med dagens uppdrag, och svepet loggar, respekterar nödstoppet och avstängningen',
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
  v_cmd text := kommando;
begin
  if to_regclass('cron.job') is not null then
    execute $q$select string_agg(command, ' | ') from cron.job where jobname = 'zeus-projekt-dispatch'$q$ into v_cmd;
  end if;
  select md5(string_agg(x.nyckel || '=' || x.varde::text, '|' order by x.nyckel)) into fore_inst from zeus_installningar x;
  select count(*) into fore_arende from zeus_arende;
  select count(*) into fore_logg from zeus_fordelare_logg;

  -- 1 (läser bara)
  if md5(pg_get_functiondef('public.zeus_parallelbygge_fyll()'::regprocedure)) <> 'ed529829fce0d932640d8c7bab41cf57' then
    m[1] := 'zeus_parallelbygge_fyll har inte 364:s källa';
  elsif v_cmd is distinct from kommando then
    m[1] := 'cron-jobbet zeus-projekt-dispatch har inte 364:s villkor: ' || coalesce(v_cmd, 'saknas');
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
                              'zeus_fordelare_projekt_364()', 'zeus_fordelare_planera_364()', 'zeus_fordelare_ko_364()',
                              'zeus_fordelare_svep_364()', 'zeus_uppdrag_familj_364()', 'zeus_selftest_arbetsfordelare_364()'] loop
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
    perform set_config('zeus.projekt_fn', '', true);
    k := zeus_fordelare_projekt_364();
    if (select status from agent_tasks where id = tid) <> 'cancelled' then
      m[2] := 'det gamla uppdraget avbröts inte (' || (select status from agent_tasks where id = tid) || ')';
    elsif (select felko_orsak from agent_tasks where id = tid) not like '%Avbrutet av arbetsfördelaren (364)%' then
      m[2] := 'orsaken står inte på uppdraget';
    elsif (select status from agent_tasks where id = t2) <> 'pending' then
      m[2] := 'ett nytt uppdrag (yngre än fordelare.ko_max_min) avbröts';
    elsif (select count(*) from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:projekt:' || pid
             and a.ansvarig = 'zeus' and a.klass = 'arbete' and a.status = 'oppen' and a.project_id = pid
             and a.beskrivning like '%ingen exekverare kan ta arbetsytan projekt%' and a.beskrivning like '%Vägen framåt:%') <> 1 then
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
      insert into agent_workers (name, enabled) values ('sjalvtest-364-dator', true);
      if not zeus_projekt_exekverare_finns_364() or zeus_fordelare_projekt_364() <> 0
         or (select status from agent_tasks where id = tid) <> 'pending' then
        m[2] := 'ett uppdrag avbröts fast en exekverare kan ta arbetsytan projekt';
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
    -- Det första uppdraget (från godkännandet) tas bort ur vägen, så att dispatchen får skapa ett nytt.
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set status = 'cancelled' where projekt_id = pid and status = 'pending';
    perform set_config('zeus.uppdrag_fn', '', true);
    select count(*) into n from agent_tasks where projekt_id = pid;
    execute coalesce(v_cmd, kommando);
    if (select count(*) from agent_tasks where projekt_id = pid) <> n then
      m[3] := 'dispatchen skapade ett [PROJEKT]-uppdrag fast ingen exekverare kan ta det';
    else
      insert into agent_workers (name, enabled) values ('sjalvtest-364-dator', true);
      execute coalesce(v_cmd, kommando);
      if (select count(*) from agent_tasks where projekt_id = pid and status = 'pending' and goal like '[TEXTLÄGE] [PROJEKT]%') <> 1 then
        m[3] := 'med en exekverare skapade dispatchen inget uppdrag (fixturen prövar inte vakten)';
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
      elsif (select leverantor from zeus_utredning where id = uid) <> v_val ->> 'leverantor'
            or not ('sjalvtest364a' = any ((select uteslutna from zeus_utredning where id = uid)))
            or (select count(*) from zeus_familjebyte_364 where task_id = tid and fran_familj = 'sjalvtest364a') <> 1 then
        m[5] := 'låset bytte inte till en annan familj';
      end if;
    else
      if (select status || '/' || coalesce(i_felko, false)::text from agent_tasks where id = tid) <> 'failed/true'
         or not exists (select 1 from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:familj:' || tid
                          and a.ansvarig = 'claude' and a.beskrivning like '%ingen annan modellfamilj%') then
        m[5] := 'utan annan familj blev uppdraget inte ett ärende hos claude i felkön';
      end if;
    end if;
    -- Uppdrag 2: redan ett byte; nästa misslyckande (vilket fel som helst) blir ett ärende.
    if m[5] is null then
      insert into agent_tasks (goal, workspace_id, created_at) values ('[TEXTLÄGE] Självtest 364 utredning 2', ws_zeus, gammal) returning id into t2;
      aid := zeus_arende_oppna(jsonb_build_object('klass', 'arbete', 'kalla', 'selftest_fordelare', 'signatur', 'prov364:familj2',
                                                  'ansvarig', 'claude', 'rubrik', 'Självtest 364', 'beskrivning', 'Fixtur för självtest 364.'));
      insert into zeus_utredning (arende_id, forsok, task_id, leverantor, modell, tak_sek, status, avslutad_at)
      values (aid, 1, t2, 'sjalvtest364b', 'modell-b', 20, 'pagar', null);
      insert into zeus_familjebyte_364 (task_id, forsok, fran_familj, fran_modell, till_familj, till_modell)
      values (t2, 0, 'sjalvtest364a', 'modell-a', 'sjalvtest364b', 'modell-b');
      update agent_tasks set status = 'running', claimed_by = wid, claimed_at = now(), started_at = now() where id = t2;
      update agent_tasks set status = 'failed', error = 'timeout' where id = t2;
      if (select status || '/' || coalesce(i_felko, false)::text from agent_tasks where id = t2) <> 'failed/true'
         or not exists (select 1 from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:familj:' || t2
                          and a.ansvarig = 'claude' and a.beskrivning like '%Andra misslyckandet%') then
        m[5] := 'det andra misslyckandet blev inte ett ärende hos claude i felkön';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> rulla then m[5] := coalesce(m[5], 'fixturen föll: ' || sqlerrm); end if;
  end;
  -- Uppdrag 3: ett fel som inte är modellens lämnas åt 042 (ingen åtgärd, inget ärende).
  begin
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
  begin
    insert into agent_tasks (goal, workspace_id, created_at) values ('[TEXTLÄGE] Självtest 364 kö', ws_zeus, gammal) returning id into tid;
    r := zeus_fordelare_ko_364();
    v := (select a.ansvarig || '|' || a.status || '|' || a.antal || '|' || a.beskrivning from zeus_arende a
           where a.kalla = 'fordelare' and a.signatur = 'fordelare364:ko:' || tid);
    if v is null then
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
    if m[6] is null then
      perform set_config('zeus.uppdrag_fn', '1', true);
      update agent_tasks set status = 'cancelled' where id = tid;
      perform set_config('zeus.uppdrag_fn', '', true);
      r := zeus_fordelare_ko_364();
      if (select status from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:ko:' || tid) <> 'lost' then
        m[6] := 'ärendet blev inte löst när uppdraget lämnade kön';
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
      elsif (select count(*) from zeus_fordelare_logg) <> fore_logg + 2 then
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
  elsif (select count(*) from zeus_arende) <> fore_arende or (select count(*) from zeus_fordelare_logg) <> fore_logg then
    m[8] := 'ett ärende eller en loggrad blev kvar';
  elsif (select md5(string_agg(x.nyckel || '=' || x.varde::text, '|' order by x.nyckel)) from zeus_installningar x) is distinct from fore_inst then
    m[8] := 'inställningarna ändrades';
  end if;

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
      ('public.zeus_projekt_exekverare_finns_364()', 'b1a39077c81c8f0259eb3a83cf3be854', true, 's'),
      ('public.zeus_fordelare_modellfel_364(text)', '7ac663a40c4757314a827d54017a2e58', false, 's'),
      ('public.zeus_fordelare_lediga_364()', '415cad9921dfc764216cfeab6357f3f2', true, 's'),
      ('public.zeus_fordelare_projekt_364()', '40410fcffdcd1562d9bcf7b258cc9270', true, 'v'),
      ('public.zeus_fordelare_planera_364()', '2ff878f94cb1bd5dca3f9165c5cfd6b3', true, 'v'),
      ('public.zeus_fordelare_ko_364()', 'b3268fb31b9e4bc0d0b5d47bb2ef2fb9', true, 'v'),
      ('public.zeus_fordelare_svep_364()', 'd7559bee9eeb457dd2adcde90e0c3845', true, 'v'),
      ('public.zeus_uppdrag_familj_364()', '3b51acbcd0d8a7dcb14b4e1b132372a1', true, 'v'),
      ('public.zeus_selftest_arbetsfordelare_364()', '27c37b9d2c4e063ecfb8f6f21fa4e545', false, 'v')) x(fn, efter, secdef, vol) loop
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
