-- 343: nattligt rökprov av Zeus kedja, steg R1 (plan -> byggorder -> moln -> PR), i en egen sandlåda.
--
-- Underlag: utredningen K4 2026-11-20 (bara läsning i drift) och Tobias beslut samma dag, ordagrant:
--   merge-modell "Auto i sandlåda (Rekommenderas)", och sedan, när utredningen visade att koden redan auto-mergar i
--   varje repo i zeus-projekt, "Som i dag: alla Zeus-projekt"; tak "20 kr per natt"; Mingles adress
--   "https://minglemingle.se/"; "Zeus får ta över sidan", källa "I ett GitHub-repo" (Carneteg/Mingle, mappen public/).
-- Ingen ny mergespärr per projekt. Zeus egen kod rörs aldrig. Övertagandet av Mingles sida ingår inte här; bara raden
-- i zeus_projektbyggen.
--
-- 1. Sandlådan som fasta rader: projektet "Rökprovets sandlåda" (slug rokprov-sandlada, fas Validering), en idé
--    (kalla tobias, godkänd) och ett mandat (kalla import, eftersom inget rådsutlåtande finns; mandat {} utan publicera,
--    byggbudget 600 kr). Utan publicera startar 081:s zeus_projekt_folj_mandat inget, så projektet hamnar aldrig i
--    Carneteg/zeus-produkter, och zeus_projekt_dispatch lägger inga projektuppdrag. Mandatets systemkarteuppdrag (122)
--    avbryts i samma transaktion: sandlådan behöver ingen karta och den skulle kosta utanför nattens tak. Repo och
--    Vercel-projekt skapas av den vanliga provisioneringen (186) när första nattens plan godkänns: zeus-projekt/
--    rokprov-sandlada. Stoppförslagen (efterfrågebevis, intäkt) är förmarkerade i zeus_stoppforslag_logg.
-- 2. Drivaren zeus_rokprov_starta (pg_cron zeus-rokprov-start, 00:20 UTC): en plan med en del ("skriv nattens markör
--    i index.html och ett test som kräver den", 15 kr) genom zeus_byggplan_foresla och zeus_byggplan_godkann_intern,
--    som lägger ordern. Hårt bunden till sandlådan: zeus_rokprov_hinder vägrar om projektet inte är aktivt, saknar
--    byggbudget, eller om dess infra är Zeus egen cell, ett importerat repo, Carneteg/zeus-produkter eller något annat
--    än <projekt.github_org>/<slug>. En vägran blir en rad i zeus_rokprov och ett rött hälsofynd, aldrig en fråga.
-- 3. Taket rokprov.tak_sek_per_natt (20). Natten är UTC-dygnet. zeus_rokprov_natt_kostnad summerar Växelns rader
--    (reserverad, klar, fel, osaker) för sandlådans uppdrag och molnkörningarna för dess ordrar (en pågående körning
--    räknas med hela sin tidsgräns zeus_moln_korning_timeout_min från 207, som är det som bokförs när 262:s hängvakt
--    stänger den: 30 min och 2,40 kr utan godkänd tid, 51 min och 4,08 kr med 224:s automatiska 30 min). Triggern zeus_vaxel_zzz_rokprov_tak på zeus_vaxel_log nekar en
--    reservation som skulle gå över taket (budget_spärr, Växeln svarar 402). Triggern zeus_moln_zz_rokprov_tak på
--    zeus_moln_korningar nekar på samma sätt en körning för sandlådans order när nattens kostnad plus körningens värsta
--    fall (orderns tidsgräns zeus_moln_order_timeout_min x moln.ore_per_minut) går över taket, och urvalet zeus_moln_nasta_bygge väljer då inte ordern
--    (zeus_rokprov_moln_hinder), så att triggern aldrig stoppar svepet för andra projekt. Svepet zeus_rokprov_svep (var femte
--    minut) stoppar kvarvarande ordrar och ersätter planen när mindre än 1 kr återstår, när nattens sluttid 04:30 UTC
--    har passerat, eller när natten är avgjord; inga rättningsordrar går på dagen.
-- 4. Inga ägarfrågor om sandlådan: triggern zeus_agarbeslut_q_rokprov_343 gör varje väntande fråga om sandlådan till
--    ett ärende hos Claude (klass arbete, kalla rokprov) och släpper inte in raden, på samma sätt som 253:s routning
--    gör med tekniska frågor. Den går före routningen, så att ärendet aldrig hamnar hos zeus och en modellutredning.
--    zeus_nasta_plan_hinder svarar "vantar" för sandlådan, så att zeus_byggplan_planera och stoppvakten aldrig köper
--    en plan åt den, och stoppvaktens två slingor som frågar om ett projekt (en planerad del som står still, och
--    "inget nästa steg") hoppar över sandlådan. Felkön prövas som förut; en fråga därifrån dämpas av triggern.
-- 5. Hälsoregeln rokprov i 341:s zeus_halsa: rött när sandlådan inte går att använda, när den senaste natten som ska
--    vara klar saknar rad eller inte nådde rokprov.mal_steg (pr), när taket nåddes, eller när en fråga dämpades.
--    341 har inget register för regler: zeus_halsa_regelnamn, zeus_halsa_rubrik och zeus_halsa_fynd får var sin
--    tillagd rad, och 341:s självtest räknar åtta regler i stället för sju. Varje ersättning (också de i punkt 4 och 6)
--    görs som en exakt textersättning i den installerade källan, med md5 av källan kontrollerad före och efter.
-- 6. Mingle: raden i zeus_projektbyggen (slug mingle, url https://minglemingle.se/), så att zeus_besok_registrera
--    godtar adresser på värden minglemingle.se. Inget mandat ändras: adressen är Tobias egen publicering. Raden gör
--    Mingle synlig för zeus_projekt_dispatch och zeus_projekt_komponent_dispatch, som lägger projektuppdrag i
--    Carneteg/zeus-produkter åt projekt med publicera; de två hoppar därför över importerade repon. (Mingle fick
--    publicera, organiskt och salja som mandattillägg 2026-11-20 14:29 UTC, läst med SELECT.)
--
-- Ersätter (md5 av pg_get_functiondef; de fyra första lästa med SELECT i drift 2026-11-20, 341:s ur repot och
-- zeus_moln_nasta_bygge som 339:s efter-md5; 339 och 341 är i drift, och kontrollen överst stoppar vid en annan källa):
--   zeus_nasta_plan_hinder(uuid)      fa0ea3a99b3deb257c81ed9cf878411c -> ea1bf7abaa1b8ea57a1211035ed16bcb
--   zeus_stoppvakt()                  b5c6150bc7c662fe73ad89473dfcf60c -> cf4a3a682a3c029d9b0eed4be5b6df3d
--   zeus_projekt_dispatch()           f8515dd58b4d7cdd59ecc24f5e9cceff -> 20ae529d987c69022ca80652abd2b48f
--   zeus_projekt_komponent_dispatch() aaf57803828c2d4cd4772d1f7ad17ea0 -> 4b7e9cd2e22d771e61b1a61d0e7af168
--   zeus_halsa_regelnamn()            0abe3159fb889aa24e8f4838c2d25b1d -> 71d0b5f5dccce6c6332bc52212c7420b
--   zeus_halsa_rubrik(text)           a1df7be40087a3026ae89a3dba4da2a3 -> 312bf6fab58de3bcd4263a97e96d7711
--   zeus_halsa_fynd(timestamptz)      402e4e8d5ab2f34a4f0bf27596f3b979 -> beca5dc06516fd77e982a03d0e2681d4
--   zeus_selftest_halsa_341()         ce6450f4cf502ed140e66234dfd45e20 -> 8b7873bd9cfc6829c474da292aa47ab7
--   zeus_moln_nasta_bygge()           8c84f95fa90d6a5b9e962466565100f7 -> 6a8c7d05d062e8435ca45123d1c559d7
-- Rättigheter: ingen API-roll kör något av det nya; service_role läser vyn zeus_rokprov_lage. Självtest
-- zeus_selftest_rokprov_343 (rullas tillbaka, eget fixturprojekt). Prov tests/db/rokprov_343.sh.
-- Kräver 185, 186, 229, 253, 332, 339 och 341 (alla i drift; 342 är också i drift och rör inte 343:s källor). Återställning: supabase/rollback/343_rokprov_natt.sql (före 341:s
-- och 339:s).

-- ================================================================ kontroll överst, innan något skapas
do $ordning343$
declare
  r record;
  v text;
begin
  if to_regprocedure('zeus_halsa_fynd(timestamptz)') is null or to_regprocedure('zeus_halsa_regelnamn()') is null
     or to_regprocedure('zeus_halsa_rubrik(text)') is null or to_regprocedure('zeus_selftest_halsa_341()') is null
     or to_regprocedure('zeus_halsa_kor(timestamptz)') is null then
    raise exception '343 kräver 341 (zeus_halsa). Ingenting ändrat.';
  end if;
  if to_regprocedure('zeus_byggplan_foresla(uuid,jsonb,text,uuid)') is null
     or to_regprocedure('zeus_byggplan_godkann_intern(uuid,text)') is null
     or to_regprocedure('zeus_nasta_plan_hinder(uuid)') is null or to_regprocedure('zeus_stoppvakt()') is null
     or to_regprocedure('zeus_projekt_repo_giltigt(text,text)') is null then
    raise exception '343 kräver byggplanerna, byggordrarna och stoppvakten (185, 186, 229, 332, 339). Ingenting ändrat.';
  end if;
  if to_regprocedure('zeus_arende_oppna(jsonb)') is null or to_regprocedure('zeus_beteende_tal(text,integer)') is null
     or to_regclass('zeus_stoppvakt') is null or to_regclass('zeus_stoppforslag_logg') is null
     or to_regclass('zeus_vaxel_log') is null or to_regclass('zeus_moln_korningar') is null
     or to_regclass('zeus_projektbyggen') is null or to_regclass('zeus_projekt_infra') is null then
    raise exception '343 kräver ärendena (253), stoppvakten, Växelns logg, molnkörningarna och projektbyggena. Ingenting ändrat.';
  end if;
  -- Källorna som ersätts ska vara de kända: före 343 eller redan 343:s.
  for r in select * from (values
      ('zeus_nasta_plan_hinder(uuid)', 'fa0ea3a99b3deb257c81ed9cf878411c', 'ea1bf7abaa1b8ea57a1211035ed16bcb'),
      ('zeus_stoppvakt()', 'b5c6150bc7c662fe73ad89473dfcf60c', 'cf4a3a682a3c029d9b0eed4be5b6df3d'),
      ('zeus_projekt_dispatch()', 'f8515dd58b4d7cdd59ecc24f5e9cceff', '20ae529d987c69022ca80652abd2b48f'),
      ('zeus_projekt_komponent_dispatch()', 'aaf57803828c2d4cd4772d1f7ad17ea0', '4b7e9cd2e22d771e61b1a61d0e7af168'),
      ('zeus_halsa_regelnamn()', '0abe3159fb889aa24e8f4838c2d25b1d', '71d0b5f5dccce6c6332bc52212c7420b'),
      ('zeus_halsa_rubrik(text)', 'a1df7be40087a3026ae89a3dba4da2a3', '312bf6fab58de3bcd4263a97e96d7711'),
      ('zeus_halsa_fynd(timestamp with time zone)', '402e4e8d5ab2f34a4f0bf27596f3b979', 'beca5dc06516fd77e982a03d0e2681d4'),
      ('zeus_selftest_halsa_341()', 'ce6450f4cf502ed140e66234dfd45e20', '8b7873bd9cfc6829c474da292aa47ab7'),
      ('zeus_moln_nasta_bygge()', '8c84f95fa90d6a5b9e962466565100f7', '6a8c7d05d062e8435ca45123d1c559d7')) x(fn, fore, efter) loop
    v := md5(pg_get_functiondef(to_regprocedure('public.' || r.fn)));
    if v is distinct from r.fore and v is distinct from r.efter then
      raise exception 'zeus_spärr: 343: % har en okänd källtext (md5 %). Ingenting ändrat.', r.fn, v;
    end if;
  end loop;
end $ordning343$;

-- ================================================================ inställningarna
insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('rokprov.pa', 'true', 'true', 'bool', null, null, null, null,
   'Rökprovet (343): det nattliga rökprovet i sandlådan körs. Av: ingen ny natt startar och hälsoregeln rokprov är tyst.'),
  ('rokprov.tak_sek_per_natt', '20', '20', 'heltal', 1, 500, null, 'kr',
   'Rökprovet (343): högsta kostnad per natt (UTC-dygn) för sandlådan, modellanrop och molnkörningar. Tobias 2026-11-20: "20 kr per natt".'),
  ('rokprov.mal_steg', '"pr"', '"pr"', 'text', null, null, '^(order|moln|bygge|pr|mergad)$', null,
   'Rökprovet (343): steget varje natt ska nå (order, moln, bygge, pr eller mergad). Under målet är rött i hälsan.')
on conflict (nyckel) do nothing;

-- ================================================================ tabellen: en rad per natt och projekt
create table if not exists zeus_rokprov (
  natt date not null,
  project_id uuid not null references board_projects(id),
  plan_id uuid references zeus_byggplaner(id),
  order_id uuid references zeus_byggorder(id),
  markor text check (markor is null or markor ~ '^rokprov-[0-9]{8}-[0-9a-f]{8}$'),
  steg text not null default 'start' check (steg in ('start', 'plan', 'order', 'moln', 'bygge', 'pr', 'mergad')),
  startad_at timestamptz not null default now(),
  avslutad_at timestamptz,
  avslut text check (avslut is null or avslut in ('klar', 'sluttid', 'tak', 'avgjord', 'hinder', 'fel')),
  hinder text check (hinder is null or length(hinder) <= 2000),
  kostnad_sek numeric(10,2) not null default 0 check (kostnad_sek >= 0),
  tak_natt boolean not null default false,
  fragor int not null default 0 check (fragor >= 0),
  primary key (natt, project_id)
);
alter table zeus_rokprov enable row level security;
revoke all on zeus_rokprov from public, anon, authenticated, service_role;

-- ================================================================ hjälpfunktioner
-- Sandlådans projekt. Självtestet ger ett eget fixturprojekt i zeus.rokprov_prov_projekt; värdet gäller bara när
-- anropet inte kommer via API:t (zeus_request_role() = ''), som 341:s zeus.halsa_prov_cron, så att en API-anropare
-- aldrig kan peka om taket eller dämpningen.
create or replace function zeus_rokprov_projekt()
returns uuid language plpgsql stable set search_path = public as $$
declare
  v text := coalesce(current_setting('zeus.rokprov_prov_projekt', true), '');
begin
  if v ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' and zeus_request_role() = '' then
    return v::uuid;
  end if;
  return 'c0a80343-7f3b-4d2e-9b1a-343000000001'::uuid;
end $$;
revoke all on function zeus_rokprov_projekt() from public, anon, authenticated, service_role;

create or replace function zeus_rokprov_steg_nr(p_steg text)
returns int language sql immutable set search_path = public as $$
  select coalesce(array_position(array['start', 'plan', 'order', 'moln', 'bygge', 'pr', 'mergad'], p_steg), 0)
$$;
revoke all on function zeus_rokprov_steg_nr(text) from public, anon, authenticated, service_role;

-- Nattens sluttid: 04:30 UTC samma dygn (drivaren startar 00:20 UTC).
create or replace function zeus_rokprov_sluttid(p_natt date)
returns timestamptz language sql immutable set search_path = public as $$
  select (p_natt::timestamp + interval '4 hours 30 minutes') at time zone 'UTC'
$$;
revoke all on function zeus_rokprov_sluttid(date) from public, anon, authenticated, service_role;

-- Hör uppdraget till projektet? Orderns uppdrag, en molnkörnings uppdrag, ett projektuppdrag eller ett
-- planeringsuppdrag för projektet.
create or replace function zeus_rokprov_ar_uppdrag(p_task uuid, p_projekt uuid)
returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select p_task is not null and p_projekt is not null and (
    exists (select 1 from zeus_byggorder o where o.task_id = p_task and o.project_id = p_projekt)
    or exists (select 1 from zeus_moln_korningar k join zeus_byggorder o on o.id = k.byggorder_id
                where k.task_id = p_task and o.project_id = p_projekt)
    or exists (select 1 from agent_tasks t
                where t.id = p_task
                  and (t.projekt_id = p_projekt or t.board_project_id = p_projekt
                       or t.goal like '[TEXTLÄGE] [BYGGPLAN ' || p_projekt::text || ']%'
                       or exists (select 1 from zeus_byggorder o
                                   where o.project_id = p_projekt
                                     and o.id::text = substring(t.goal from '^\[BYGGORDER ([0-9a-f-]{36})\]')))))
$$;
revoke all on function zeus_rokprov_ar_uppdrag(uuid, uuid) from public, anon, authenticated, service_role;

-- Nattens kostnad för projektet: Växelns rader för dess uppdrag plus molnkörningarna för dess ordrar. En körning som
-- inte är avslutad med en bokförd kostnad räknas med hela sin tidsgräns (zeus_moln_korning_timeout_min x
-- moln.ore_per_minut), det som 262:s hängvakt bokför när den stänger körningen.
create or replace function zeus_rokprov_natt_kostnad(p_natt date, p_projekt uuid)
returns numeric language sql stable security definer set search_path = public, pg_temp as $$
  select round(
    coalesce((select sum(v.kostnad_sek) from zeus_vaxel_log v
               where v.status in ('reserverad', 'klar', 'fel', 'osaker') and v.task_id is not null
                 and v.created_at >= (p_natt::timestamp at time zone 'UTC')
                 and v.created_at < ((p_natt + 1)::timestamp at time zone 'UTC')
                 and zeus_rokprov_ar_uppdrag(v.task_id, p_projekt)), 0)
    + coalesce((select sum(case when k.status in ('klar', 'misslyckad', 'avbruten') and k.kostnad_sek is not null then k.kostnad_sek
                                else zeus_moln_korning_timeout_min(k.id)
                                     * greatest(zeus_beteende_tal('moln.ore_per_minut', 8), 0) / 100.0 end)
                  from zeus_moln_korningar k join zeus_byggorder o on o.id = k.byggorder_id
                 where o.project_id = p_projekt
                   and k.begard_at >= (p_natt::timestamp at time zone 'UTC')
                   and k.begard_at < ((p_natt + 1)::timestamp at time zone 'UTC')), 0), 2)
$$;
revoke all on function zeus_rokprov_natt_kostnad(date, uuid) from public, anon, authenticated, service_role;

-- Varför sandlådan inte får användas (null = den får). Bindningen till sandlådan: aldrig Zeus egen cell, aldrig ett
-- importerat repo, aldrig Carneteg, bara <projekt.github_org>/<slug>.
create or replace function zeus_rokprov_hinder(p_projekt uuid)
returns text language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  bp board_projects;
  i zeus_projekt_infra;
  v_org text := coalesce(zeus_installning('projekt.github_org') #>> '{}', '');
begin
  select * into bp from board_projects where id = p_projekt;
  if bp.id is null then
    return 'sandlådans projekt finns inte';
  end if;
  if bp.status <> 'aktiv' or bp.phase in ('Pausat', 'Avvecklat') or zeus_projekt_pausar(bp.id) then
    return 'sandlådans projekt är inte aktivt (status ' || bp.status || ', fas ' || bp.phase || ')';
  end if;
  if bp.slug is null or bp.slug = 'project-zeus' then
    return 'sandlådans projekt saknar egen slug';
  end if;
  if not exists (select 1 from zeus_projektmandat m where m.project_id = bp.id and m.budget_bygge_sek > 0) then
    return 'sandlådan har inget mandat med byggbudget';
  end if;
  if v_org !~ '^[A-Za-z0-9][A-Za-z0-9-]{0,38}$' or lower(v_org) = 'carneteg' then
    return 'projekt.github_org är inte satt till en egen organisation för projektrepon';
  end if;
  select * into i from zeus_projekt_infra where project_id = bp.id;
  if i.project_id is not null then
    if i.sjalv then
      return 'sandlådans infra är Zeus egen cell';
    end if;
    if i.importerad then
      return 'sandlådans infra är ett importerat repo (' || i.repo || ')';
    end if;
    if i.repo is distinct from v_org || '/' || bp.slug or i.slug is distinct from bp.slug
       or not zeus_projekt_repo_giltigt(i.repo, i.slug) or lower(split_part(i.repo, '/', 1)) = 'carneteg' then
      return 'sandlådans repo är ' || coalesce(nullif(i.repo, ''), 'tomt') || ', inte ' || v_org || '/' || bp.slug;
    end if;
    if i.status = 'blockerad' then
      return 'sandlådans provisionering är blockerad (' || coalesce(i.service, '?') || ' ' || coalesce(i.code, '?') || ')';
    end if;
  end if;
  return null;
end $$;
revoke all on function zeus_rokprov_hinder(uuid) from public, anon, authenticated, service_role;

-- Längst nådda steg för en plan, läst ur befintliga tabeller.
create or replace function zeus_rokprov_nadd(p_plan uuid)
returns text language sql stable security definer set search_path = public, pg_temp as $$
  select case
    when p_plan is null then 'start'
    when exists (select 1 from zeus_byggorder o where o.plan_id = p_plan and o.status = 'godkand') then 'mergad'
    when exists (select 1 from zeus_byggorder o where o.plan_id = p_plan and (o.pr_nummer is not null or o.status = 'granskas')) then 'pr'
    when exists (select 1 from zeus_byggorder o where o.plan_id = p_plan and o.status = 'byggs')
      or exists (select 1 from zeus_moln_korningar k join zeus_byggorder o on o.id = k.byggorder_id
                  where o.plan_id = p_plan and k.startad_at is not null) then 'bygge'
    when exists (select 1 from zeus_moln_korningar k join zeus_byggorder o on o.id = k.byggorder_id where o.plan_id = p_plan) then 'moln'
    when exists (select 1 from zeus_byggorder o where o.plan_id = p_plan) then 'order'
    else 'plan' end
$$;
revoke all on function zeus_rokprov_nadd(uuid) from public, anon, authenticated, service_role;

-- Stoppar projektets öppna ordrar och ersätter en plan som väntar eller byggs, så att ingenting går vidare utanför
-- natten och varken 339:s svep eller stoppvakten har en godkänd plan med en stoppad del att arbeta med. En order som
-- är godkänd och en plan som är klar rörs inte. Väntande uppdrag för de stoppade ordrarna avbryts.
create or replace function zeus_rokprov_stang(p_projekt uuid, p_orsak text)
returns int language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_flagga text := coalesce(current_setting('zeus.byggorder_fn', true), '');
  v_uppdrag text := coalesce(current_setting('zeus.uppdrag_fn', true), '');
  v_tasks uuid[];
  n int := 0;
  m int;
begin
  perform set_config('zeus.byggorder_fn', '1', true);
  with s as (
    update zeus_byggorder set status = 'stoppad', uppdaterad_at = now(),
           utfall = left('Rökprovet: ' || p_orsak || ' (343).', 2000)
     where project_id = p_projekt and status in ('planerad', 'byggs', 'granskas')
    returning task_id)
  select count(*), array_agg(task_id) filter (where task_id is not null) into n, v_tasks from s;
  update zeus_byggplaner set status = 'ersatt', beslutad_at = now()
   where project_id = p_projekt and status in ('forslag', 'godkand');
  get diagnostics m = row_count;
  perform set_config('zeus.byggorder_fn', v_flagga, true);
  if v_tasks is not null then
    begin
      perform set_config('zeus.uppdrag_fn', '1', true);
      update agent_tasks
         set status = 'cancelled',
             felko_orsak = left(coalesce(felko_orsak, '') || ' Rökprovet: ' || p_orsak || ' (343).', 2000)
       where id = any (v_tasks) and status = 'pending';
      perform set_config('zeus.uppdrag_fn', v_uppdrag, true);
    exception when others then
      perform set_config('zeus.uppdrag_fn', v_uppdrag, true);
      insert into agent_events (event_type, data)
      values ('rokprov_handelse', jsonb_build_object('del', 'avbryt_uppdrag', 'sqlstate', sqlstate, 'orsak', left(sqlerrm, 300)));
    end;
  end if;
  return n + m;
end $$;
revoke all on function zeus_rokprov_stang(uuid, text) from public, anon, authenticated, service_role;

-- ================================================================ taket: triggern på Växelns reservationer
-- Efter 128:s zeus_vaxel_ide_tak_guard. Namnet sorterar sist, efter zeus_vaxel_z_modelbudget_guard, som tar det
-- gemensamma budgetlåset; summan läses alltså under låset. Kan uppdraget inte bedömas släpps anropet igenom (felet
-- får aldrig stoppa andra projekts anrop); går summan inte att räkna för sandlådans uppdrag nekas anropet.
create or replace function zeus_rokprov_tak_guard_343()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_projekt uuid;
  v_ar boolean;
  v_tak numeric;
  v_natt date := (now() at time zone 'UTC')::date;
  v_kostnad numeric;
begin
  if new.status is distinct from 'reserverad' or new.task_id is null then
    return new;
  end if;
  begin
    v_projekt := zeus_rokprov_projekt();
    v_ar := zeus_rokprov_ar_uppdrag(new.task_id, v_projekt);
  exception when others then
    return new;
  end;
  if not coalesce(v_ar, false) then
    return new;
  end if;
  v_tak := greatest(zeus_beteende_tal('rokprov.tak_sek_per_natt', 20), 0);
  v_kostnad := zeus_rokprov_natt_kostnad(v_natt, v_projekt);
  if v_kostnad + coalesce(new.kostnad_sek, 0) > v_tak then
    raise exception 'budget_spärr: rökprovets tak är % kr per natt (rokprov.tak_sek_per_natt); natten % har kostat % kr och anropet skulle kosta upp till % kr (343)',
      v_tak, v_natt, round(v_kostnad, 2), round(coalesce(new.kostnad_sek, 0), 4);
  end if;
  return new;
end $$;
revoke all on function zeus_rokprov_tak_guard_343() from public, anon, authenticated, service_role;
drop trigger if exists zeus_vaxel_zzz_rokprov_tak on zeus_vaxel_log;
create trigger zeus_vaxel_zzz_rokprov_tak before insert on zeus_vaxel_log
  for each row execute function zeus_rokprov_tak_guard_343();

-- ================================================================ taket: molnkörningarna
-- Ryms en molnkörning för projektets order i nattens tak (null = ja, eller projektet är inte sandlådan)? Körningen
-- räknas med sitt värsta fall, orderns hela tidsgräns (zeus_moln_order_timeout_min från 207 x moln.ore_per_minut),
-- som i zeus_rokprov_natt_kostnad och som 262:s hängvakt bokför: med 224:s automatiska 30 min är gränsen 51 min. Kan projektet inte bedömas räknas det inte som sandlådan (felet får aldrig stoppa andra
-- projekts körningar); går summan inte att räkna för sandlådan ryms körningen inte.
create or replace function zeus_rokprov_moln_hinder(p_projekt uuid, p_order uuid)
returns text language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  v_ar boolean;
  v_tak numeric;
  v_natt date := (now() at time zone 'UTC')::date;
  v_kostnad numeric;
  v_korning numeric;
begin
  begin
    v_ar := p_projekt is not null and p_projekt = zeus_rokprov_projekt();
  exception when others then
    return null;
  end;
  if not coalesce(v_ar, false) then
    return null;
  end if;
  begin
    v_tak := greatest(zeus_beteende_tal('rokprov.tak_sek_per_natt', 20), 0);
    v_korning := zeus_moln_order_timeout_min(p_order)
                 * greatest(zeus_beteende_tal('moln.ore_per_minut', 8), 0) / 100.0;
    v_kostnad := zeus_rokprov_natt_kostnad(v_natt, p_projekt);
  exception when others then
    return 'rökprovets tak gick inte att pröva: ' || left(sqlerrm, 300);
  end;
  if v_kostnad + v_korning > v_tak then
    return 'rökprovets tak är ' || v_tak || ' kr per natt (rokprov.tak_sek_per_natt); natten ' || v_natt || ' har kostat '
           || round(v_kostnad, 2) || ' kr och molnkörningen kan kosta upp till ' || round(v_korning, 2) || ' kr';
  end if;
  return null;
end $$;
revoke all on function zeus_rokprov_moln_hinder(uuid, uuid) from public, anon, authenticated, service_role;

-- Efter 212:s zeus_moln_z_parallel_guard, som tar det gemensamma budgetlåset; summan läses alltså under låset.
-- Urvalet zeus_moln_nasta_bygge prövar samma hinder (ersättningen nedan), så att triggern bara nekar vid ett lopp.
create or replace function zeus_rokprov_moln_tak_guard_343()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_projekt uuid;
  v_hinder text;
begin
  if new.byggorder_id is null then
    return new;
  end if;
  begin
    select o.project_id into v_projekt from zeus_byggorder o where o.id = new.byggorder_id;
  exception when others then
    return new;
  end;
  v_hinder := zeus_rokprov_moln_hinder(v_projekt, new.byggorder_id);
  if v_hinder is not null then
    raise exception 'budget_spärr: % (343)', v_hinder;
  end if;
  return new;
end $$;
revoke all on function zeus_rokprov_moln_tak_guard_343() from public, anon, authenticated, service_role;
drop trigger if exists zeus_moln_zz_rokprov_tak on zeus_moln_korningar;
create trigger zeus_moln_zz_rokprov_tak before insert on zeus_moln_korningar
  for each row execute function zeus_rokprov_moln_tak_guard_343();

-- ================================================================ inga ägarfrågor om sandlådan
-- En väntande fråga om sandlådan blir ett ärende hos Claude och raden släpps inte in (som 253:s routning gör med
-- tekniska frågor; producenterna tål redan att raden uteblir). Träff: frågans projekt (253:s
-- zeus_agarbeslut_projekt_fran_plan har då satt det ur planen), en av sandlådans ordrar nämnd i texten, eller
-- nattens deltitel i rubriken. Namnet sorterar efter projekt_fran_plan och före routning. Går ärendet inte att
-- öppna släpps frågan in som före 343.
create or replace function zeus_rokprov_fraga_dampa_343()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_projekt uuid;
  v_traff boolean := false;
  v_id uuid;
begin
  if new.status is distinct from 'vantar' then
    return new;
  end if;
  begin
    v_projekt := zeus_rokprov_projekt();
    v_traff := coalesce(new.project_id = v_projekt, false)
      or (new.project_id is null
          and (coalesce(new.rubrik, '') ~ 'Rökprovets nattmarkör [0-9]{4}-[0-9]{2}-[0-9]{2}'
               or exists (select 1 from zeus_byggorder o
                           where o.project_id = v_projekt and o.created_at > now() - interval '7 days'
                             and position(o.id::text in coalesce(new.rubrik, '') || ' ' || coalesce(new.forklaring, '')) > 0))
          -- En fråga i en bunt dämpas bara när varje order som den nämner tillhör sandlådan.
          and (new.bunt is null
               or not exists (select 1 from regexp_matches(coalesce(new.rubrik, '') || ' ' || coalesce(new.forklaring, ''),
                                                           '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}', 'g') m
                                join zeus_byggorder o on o.id = m[1]::uuid
                               where o.project_id is distinct from v_projekt)));
  exception when others then
    return new;
  end;
  if not v_traff then
    return new;
  end if;
  begin
    v_id := zeus_arende_oppna(jsonb_build_object(
      'klass', 'arbete', 'kalla', 'rokprov', 'ansvarig', 'claude', 'project_id', v_projekt,
      'signatur', left('rokprov:fraga:' || new.fragat_av || ':' || md5(new.rubrik), 200),
      'rubrik', left('Rökprovet: ' || new.rubrik, 200),
      'beskrivning', left('En ägarfråga om rökprovets sandlåda dämpades (343); sandlådan ger inga ägarfrågor. Frågat av '
                          || new.fragat_av || '.' || chr(10) || new.forklaring, 4000),
      'nasta_atgard', 'Läs varför producenten frågade och rätta orsaken i rökprovet eller i producenten. Ingen fråga till Tobias.',
      'underlag', jsonb_build_object('migration', '343', 'fragat_av', new.fragat_av, 'rubrik', new.rubrik, 'bunt', new.bunt,
                                     'kostnad_sek', new.kostnad_sek, 'rekommendation', new.rekommendation)));
  exception when others then
    -- Går ärendet inte att öppna släpps frågan in som före 343: en fråga för mycket är bättre än en tyst förlust,
    -- och producenten (stoppvakten med flera) behöver antingen frågan eller ärendet.
    begin
      insert into agent_events (event_type, data)
      values ('rokprov_handelse', jsonb_build_object('del', 'dampning', 'fragat_av', new.fragat_av, 'sqlstate', sqlstate,
                                                    'orsak', left(sqlerrm, 300)));
    exception when others then
      null;
    end;
    return new;
  end;
  -- 253:s protokoll: den som lade frågan läser ärendet här när raden uteblir (zeus_beslut_senaste_arende).
  perform set_config('zeus.beslut_arende', v_id::text, true);
  begin
    insert into agent_events (event_type, data)
    values ('rokprov_fraga_dampad', jsonb_build_object('project_id', v_projekt, 'fragat_av', new.fragat_av,
                                                      'rubrik', left(new.rubrik, 200), 'arende', v_id));
  exception when others then
    null;
  end;
  return null;
end $$;
revoke all on function zeus_rokprov_fraga_dampa_343() from public, anon, authenticated, service_role;
drop trigger if exists zeus_agarbeslut_q_rokprov_343 on zeus_agarbeslut;
create trigger zeus_agarbeslut_q_rokprov_343 before insert on zeus_agarbeslut
  for each row execute function zeus_rokprov_fraga_dampa_343();

-- ================================================================ drivaren
create or replace function zeus_rokprov_starta(p_nu timestamptz default now())
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_projekt uuid := zeus_rokprov_projekt();
  v_natt date := (p_nu at time zone 'UTC')::date;
  v_tak numeric := greatest(zeus_beteende_tal('rokprov.tak_sek_per_natt', 20), 0);
  v_order_sek numeric := greatest(zeus_beteende_tal('bygge.order_budget_min_liten_sek', 15), 1);
  v_hinder text;
  v_markor text;
  v_delar jsonb;
  r jsonb;
  r2 jsonb;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus startar rökprovet';
  end if;
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return jsonb_build_object('nodstopp', true);
  end if;
  if not coalesce((zeus_installning('rokprov.pa') #>> '{}')::boolean, false) then
    return jsonb_build_object('av', true);
  end if;
  perform pg_advisory_xact_lock(hashtext('zeus_rokprov'), hashtext(v_projekt::text));
  if exists (select 1 from zeus_rokprov where natt = v_natt and project_id = v_projekt) then
    return jsonb_build_object('redan', true, 'natt', v_natt);
  end if;
  v_hinder := zeus_rokprov_hinder(v_projekt);
  if v_hinder is null and v_order_sek > v_tak then
    v_hinder := 'nattens tak (' || v_tak || ' kr) är lägre än en orders minsta budget (' || v_order_sek || ' kr)';
  end if;
  if v_hinder is null and zeus_rokprov_natt_kostnad(v_natt, v_projekt) + v_order_sek > v_tak then
    v_hinder := 'nattens tak (' || v_tak || ' kr) rymmer ingen order: natten har redan kostat '
                || zeus_rokprov_natt_kostnad(v_natt, v_projekt) || ' kr';
  end if;
  if v_hinder is not null then
    -- Finns projektet inte kan raden inte läggas (främmande nyckel); hälsoregeln läser hindret direkt.
    if exists (select 1 from board_projects where id = v_projekt) then
      insert into zeus_rokprov (natt, project_id, steg, startad_at, avslutad_at, avslut, hinder)
      values (v_natt, v_projekt, 'start', p_nu, p_nu, 'hinder', left(v_hinder, 2000));
    end if;
    insert into agent_events (event_type, data)
    values ('rokprov_handelse', jsonb_build_object('del', 'start', 'natt', v_natt, 'hinder', left(v_hinder, 300)));
    return jsonb_build_object('natt', v_natt, 'hinder', v_hinder);
  end if;
  begin
    -- Rester från en tidigare natt eller från dagen stängs först. En äldre natt som står öppen (svepet har inte
    -- gått) avslutas här, så att svepet aldrig stänger den nya nattens order för den gamla nattens skull.
    update zeus_rokprov set avslutad_at = p_nu, avslut = 'sluttid'
     where project_id = v_projekt and avslutad_at is null and natt < v_natt;
    perform zeus_rokprov_stang(v_projekt, 'en ny natt började');
    v_markor := 'rokprov-' || to_char(v_natt, 'YYYYMMDD') || '-'
                || substr(md5(v_projekt::text || v_natt::text || clock_timestamp()::text || random()::text), 1, 8);
    v_delar := jsonb_build_array(jsonb_build_object(
      'nr', 1,
      'titel', 'Rökprovets nattmarkör ' || v_natt,
      'mal', 'Rökprov för natten ' || v_natt || ' (Zeus, migration 343). Skriv markören ' || v_markor
             || ' i index.html som ett eget element, <p id="rokprov" data-rokprov="' || v_markor || '">Rökprov '
             || v_markor || '</p>, och ersätt ett äldre element med id rokprov om det finns. Lägg eller uppdatera testet '
             || 'tests/rokprov.test.js (node:test), som läser index.html och kräver att markören ' || v_markor
             || ' finns exakt en gång som värde i data-rokprov. Ändra inga andra filer.',
      'klart_nar', jsonb_build_array(
        'index.html har exakt ett element med data-rokprov="' || v_markor || '"',
        'npm test är grönt, och tests/rokprov.test.js faller om markören ' || v_markor || ' saknas i index.html'),
      'sokvagar', jsonb_build_array('index.html', 'tests/rokprov.test.js'),
      'uppskattad_sek', v_order_sek,
      'klass', 'koda-liten',
      'beror_pa', '[]'::jsonb));
    r := zeus_byggplan_foresla(v_projekt, v_delar,
      'Rökprovet (343), natten ' || v_natt || ': en del som skriver nattens markör ' || v_markor
      || ', så att kedjan plan, byggorder, moln och PR prövas på riktigt. Godkänd av drivaren under Tobias beslut 2026-11-20.',
      null);
    r2 := zeus_byggplan_godkann_intern((r ->> 'plan_id')::uuid, r ->> 'sha256');
    insert into zeus_rokprov (natt, project_id, plan_id, order_id, markor, steg, startad_at)
    values (v_natt, v_projekt, (r ->> 'plan_id')::uuid, (r2 ->> 'forsta_order')::uuid, v_markor,
            case when r2 ->> 'forsta_order' is null then 'plan' else 'order' end, p_nu);
    return jsonb_build_object('natt', v_natt, 'plan', r ->> 'plan_id', 'order', r2 ->> 'forsta_order', 'markor', v_markor);
  exception when others then
    v_hinder := left('drivaren avbröts: ' || sqlerrm, 2000);
    insert into zeus_rokprov (natt, project_id, steg, startad_at, avslutad_at, avslut, hinder)
    values (v_natt, v_projekt, 'start', p_nu, p_nu, 'fel', v_hinder);
    insert into agent_events (event_type, data)
    values ('rokprov_handelse', jsonb_build_object('del', 'start', 'natt', v_natt, 'hinder', left(v_hinder, 300)));
    return jsonb_build_object('natt', v_natt, 'hinder', v_hinder);
  end;
end $$;
revoke all on function zeus_rokprov_starta(timestamptz) from public, anon, authenticated, service_role;

-- ================================================================ svepet
create or replace function zeus_rokprov_svep(p_nu timestamptz default now())
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_projekt uuid := zeus_rokprov_projekt();
  v_tak numeric := greatest(zeus_beteende_tal('rokprov.tak_sek_per_natt', 20), 0);
  r zeus_rokprov;
  v_steg text;
  v_kostnad numeric;
  v_fragor int;
  v_avslut text;
  v_stangda int := 0;
  n int := 0;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus sveper rökprovet';
  end if;
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return jsonb_build_object('nodstopp', true);
  end if;
  if not pg_try_advisory_xact_lock(hashtext('zeus_rokprov'), hashtext(v_projekt::text)) then
    return jsonb_build_object('upptaget', true);
  end if;
  if not exists (select 1 from board_projects where id = v_projekt and status = 'aktiv') then
    return jsonb_build_object('sandlada', false);
  end if;
  for r in select * from zeus_rokprov x where x.project_id = v_projekt
            and (x.avslutad_at is null or x.natt >= (p_nu at time zone 'UTC')::date - 1)
            order by x.natt for update loop
    v_steg := zeus_rokprov_nadd(r.plan_id);
    if zeus_rokprov_steg_nr(v_steg) < zeus_rokprov_steg_nr(r.steg) then
      v_steg := r.steg;
    end if;
    v_kostnad := zeus_rokprov_natt_kostnad(r.natt, v_projekt);
    v_fragor := (select count(*) from agent_events e
                  where e.event_type = 'rokprov_fraga_dampad' and e.data ->> 'project_id' = v_projekt::text
                    and e.created_at >= (r.natt::timestamp at time zone 'UTC')
                    and e.created_at < ((r.natt + 1)::timestamp at time zone 'UTC'));
    v_avslut := null;
    if r.avslutad_at is null then
      if v_kostnad > v_tak - 1 then
        v_avslut := 'tak';
      elsif p_nu >= zeus_rokprov_sluttid(r.natt) then
        v_avslut := 'sluttid';
      elsif v_steg = 'mergad' then
        v_avslut := 'klar';
      elsif not exists (select 1 from zeus_byggorder o where o.plan_id = r.plan_id and o.status in ('planerad', 'byggs', 'granskas')) then
        v_avslut := 'avgjord';
      end if;
      if v_avslut is not null then
        v_stangda := v_stangda + zeus_rokprov_stang(v_projekt, case v_avslut
          when 'tak' then 'nattens tak är nått (' || v_kostnad || ' av ' || v_tak || ' kr)'
          when 'sluttid' then 'nattens sluttid 04:30 UTC har passerat'
          when 'klar' then 'natten är klar'
          else 'natten är avgjord, ingen order är öppen' end);
      end if;
    end if;
    update zeus_rokprov
       set steg = v_steg, kostnad_sek = v_kostnad, fragor = v_fragor,
           tak_natt = tak_natt or coalesce(v_avslut = 'tak', false) or v_kostnad > v_tak - 1,
           avslutad_at = coalesce(avslutad_at, case when v_avslut is not null then p_nu end),
           avslut = coalesce(avslut, v_avslut)
     where natt = r.natt and project_id = r.project_id;
    n := n + 1;
  end loop;
  -- Utanför en pågående natt får ingenting stå öppet i sandlådan (en order från 339:s försök, en plan från dagen).
  if not exists (select 1 from zeus_rokprov x where x.project_id = v_projekt and x.avslutad_at is null) then
    v_stangda := v_stangda + zeus_rokprov_stang(v_projekt, 'ingen natt pågår');
  end if;
  return jsonb_build_object('natter', n, 'stangda', v_stangda);
end $$;
revoke all on function zeus_rokprov_svep(timestamptz) from public, anon, authenticated, service_role;

-- ================================================================ vyn: läget per natt i den riktiga sandlådan
create or replace view zeus_rokprov_lage as
select r.natt, r.steg, zeus_rokprov_steg_nr(r.steg) as steg_nr,
       (zeus_installning('rokprov.mal_steg') #>> '{}') as mal_steg,
       zeus_rokprov_steg_nr(r.steg) >= zeus_rokprov_steg_nr(zeus_installning('rokprov.mal_steg') #>> '{}') as nadde_malet,
       r.markor, r.startad_at, r.avslutad_at, r.avslut, r.hinder, r.kostnad_sek,
       zeus_beteende_tal('rokprov.tak_sek_per_natt', 20) as tak_sek, r.tak_natt, r.fragor,
       r.plan_id, r.order_id,
       (select count(*) from zeus_byggorder o where o.plan_id = r.plan_id) as ordrar,
       o.status as order_status, o.pr_nummer, o.head_sha, o.bygg_leverantor, o.bygg_modell,
       o.granskare_leverantor, o.granskare_modell, left(o.utfall, 500) as order_utfall,
       i.repo, i.status as infra_status
  from zeus_rokprov r
  left join lateral (select x.* from zeus_byggorder x where x.plan_id = r.plan_id
                      order by (x.pr_nummer is not null) desc, x.created_at desc limit 1) o on true
  left join zeus_projekt_infra i on i.project_id = r.project_id
 where r.project_id = 'c0a80343-7f3b-4d2e-9b1a-343000000001'::uuid;
revoke all on zeus_rokprov_lage from public, anon, authenticated, service_role;
grant select on zeus_rokprov_lage to service_role;

-- ================================================================ hälsoregeln rokprov
create or replace function zeus_halsa_regel_rokprov(p_nu timestamptz)
returns table (signatur text, antal bigint, sedan timestamptz, detalj text, forslag text, bevis jsonb)
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  v_projekt uuid := zeus_rokprov_projekt();
  v_mal text := coalesce(zeus_installning('rokprov.mal_steg') #>> '{}', 'pr');
  v_idag date := (p_nu at time zone 'UTC')::date;
  v_natt date;
  v_forsta date;
  v_hinder text;
  v_skapad timestamptz;
  r zeus_rokprov;
  o zeus_byggorder;
  v_infra text;
  v_korning text;
begin
  if not coalesce((zeus_installning('rokprov.pa') #>> '{}')::boolean, false) then
    return;
  end if;
  v_hinder := zeus_rokprov_hinder(v_projekt);
  if v_hinder is not null then
    signatur := 'halsa:rokprov:sandlada'; antal := 1; sedan := p_nu;
    detalj := left('Rökprovets sandlåda kan inte användas: ' || v_hinder || '. Ingen natt startar förrän det är rättat.', 2000);
    forslag := 'Rätta sandlådan (projektet c0a80343, dess mandat, projekt.github_org eller raden i zeus_projekt_infra) i en '
               || 'migration. Rökprovet bygger aldrig i ett annat repo än <projekt.github_org>/<slug>. Stäng av med rokprov.pa.';
    bevis := jsonb_build_object('projekt', v_projekt, 'hinder', v_hinder);
    return next;
  end if;
  -- Den senaste natten som ska vara klar: dagens efter sluttiden, annars gårdagens.
  v_natt := case when p_nu >= zeus_rokprov_sluttid(v_idag) then v_idag else v_idag - 1 end;
  select created_at into v_skapad from board_projects where id = v_projekt;
  -- Den första natten som ska finnas: den första starten 00:20 UTC efter att sandlådan skapades.
  v_forsta := case when v_skapad is null then null
                   when v_skapad <= ((v_skapad at time zone 'UTC')::date::timestamp + interval '20 minutes') at time zone 'UTC'
                   then (v_skapad at time zone 'UTC')::date else (v_skapad at time zone 'UTC')::date + 1 end;
  select * into r from zeus_rokprov x where x.natt = v_natt and x.project_id = v_projekt;
  if r.natt is null then
    if v_forsta is not null and v_natt >= v_forsta and v_hinder is null then
      signatur := 'halsa:rokprov:natt'; antal := 1; sedan := zeus_rokprov_sluttid(v_natt);
      detalj := 'Rökprovet för natten ' || v_natt || ' startade inte: ingen rad i zeus_rokprov. Drivaren zeus-rokprov-start '
                || 'ska gå 00:20 UTC.';
      forslag := 'Läs cron.job_run_details för zeus-rokprov-start och kör select zeus_rokprov_starta() i en kastbar kopia. '
                 || 'Nödstoppet och rokprov.pa stoppar drivaren utan rad.';
      bevis := jsonb_build_object('natt', v_natt, 'projekt', v_projekt, 'rad', false);
      return next;
    end if;
    return;
  end if;
  if zeus_rokprov_steg_nr(r.steg) < zeus_rokprov_steg_nr(v_mal) then
    select * into o from zeus_byggorder x where x.plan_id = r.plan_id order by x.created_at desc limit 1;
    select i.status || coalesce(' (' || i.service || ' ' || i.code || ')', '') into v_infra
      from zeus_projekt_infra i where i.project_id = v_projekt;
    select k.status || coalesce(', orsak ' || k.orsak, '') into v_korning
      from zeus_moln_korningar k join zeus_byggorder x on x.id = k.byggorder_id
     where x.plan_id = r.plan_id order by k.begard_at desc limit 1;
    signatur := 'halsa:rokprov:natt'; antal := 1; sedan := r.startad_at;
    detalj := left('Rökprovet natten ' || r.natt || ' nådde steget ' || r.steg || '; målet är ' || v_mal || '. Det brast före steget '
      || (array['start', 'plan', 'order', 'moln', 'bygge', 'pr', 'mergad'])[zeus_rokprov_steg_nr(r.steg) + 1] || '.'
      || coalesce(' Hinder: ' || r.hinder || '.', '')
      || coalesce(' Senaste ordern: ' || o.status || coalesce(', byggare ' || o.bygg_leverantor || '/' || o.bygg_modell, ', ingen byggare vald')
                  || coalesce(', utfall: ' || left(o.utfall, 300), '') || '.', '')
      || coalesce(' Provisioneringen: ' || v_infra || '.', ' Ingen rad i zeus_projekt_infra.')
      || coalesce(' Senaste molnkörningen: ' || v_korning || '.', ' Ingen molnkörning.')
      || ' Avslut: ' || coalesce(r.avslut, 'öppen') || '.', 2000);
    forslag := 'Läs zeus_rokprov_lage för natten och rätta steget som brast: order (zeus_byggorder_nasta), moln '
               || '(provisioneringen zeus-project-infrastructure, modellvalet, zeus_moln_nasta_bygge), bygge eller pr '
               || '(körningens logg i zeus-project-build). Det som kräver Tobias skrivs som förslag här, ingen fråga.';
    bevis := jsonb_build_object('natt', r.natt, 'steg', r.steg, 'mal', v_mal, 'plan', r.plan_id, 'order', o.id,
                                'order_status', o.status, 'avslut', r.avslut, 'hinder', r.hinder, 'infra', v_infra,
                                'korning', v_korning);
    return next;
  end if;
  if r.tak_natt then
    signatur := 'halsa:rokprov:tak'; antal := 1; sedan := coalesce(r.avslutad_at, r.startad_at);
    detalj := 'Rökprovet natten ' || r.natt || ' stoppades av taket: ' || r.kostnad_sek || ' kr av '
              || zeus_beteende_tal('rokprov.tak_sek_per_natt', 20) || ' kr (rokprov.tak_sek_per_natt). Nått steg: ' || r.steg || '.';
    forslag := 'Läs vad natten kostade (zeus_vaxel_log och zeus_moln_korningar för sandlådans ordrar) och varför: '
               || 'rättningsordrar, omförsök eller en dyr modell. En höjning av taket är Tobias beslut och skrivs här, ingen fråga.';
    bevis := jsonb_build_object('natt', r.natt, 'kostnad_sek', r.kostnad_sek, 'steg', r.steg);
    return next;
  end if;
  if r.fragor > 0 then
    signatur := 'halsa:rokprov:fragor'; antal := r.fragor; sedan := r.startad_at;
    detalj := 'Rökprovet natten ' || r.natt || ': ' || r.fragor || ' ägarfrågor om sandlådan dämpades och blev ärenden '
              || '(kalla rokprov). Sandlådan ska inte ge några frågor.';
    forslag := 'Läs ärendena med kalla rokprov och rätta orsaken, i rökprovet eller i producenten som frågade.';
    bevis := jsonb_build_object('natt', r.natt, 'fragor', r.fragor);
    return next;
  end if;
end $$;
revoke all on function zeus_halsa_regel_rokprov(timestamptz) from public, anon, authenticated, service_role;

-- ================================================================ ersättningarna (exakt text, md5 före och efter)
-- Varje funktion läses ur katalogen, en känd textbit byts mot en ny, och resultatet körs som create or replace.
-- Signatur, ägare, ACL, security, volatilitet och search_path följer med oförändrade. Är källan redan 343:s görs
-- ingenting. Återställningen gör samma byte åt andra hållet.
do $ersatt343$
declare
  r record;
  d text;
  n text;
  i int;
begin
  for r in select * from (values
      -- zeus_nasta_plan_hinder: sandlådan planeras av rökprovet. Varken zeus_byggplan_planera eller stoppvakten
      -- köper en plan åt den.
      ('zeus_nasta_plan_hinder(uuid)', 'fa0ea3a99b3deb257c81ed9cf878411c', 'ea1bf7abaa1b8ea57a1211035ed16bcb',
       array[E'begin\n  if coalesce((zeus_installning(''nodstopp'') #>> ''{}'')::boolean, false) then\n    return ''vantar: nödstoppet är på'';'],
       array[E'begin\n  if p_projekt = zeus_rokprov_projekt() then\n    return ''vantar: rökprovets sandlåda planeras av rökprovet (343)'';\n  end if;\n  if coalesce((zeus_installning(''nodstopp'') #>> ''{}'')::boolean, false) then\n    return ''vantar: nödstoppet är på'';']),
      -- zeus_stoppvakt: de två slingorna som frågar ägaren om ett projekt (en planerad del som står still, och
      -- "inget nästa steg") hoppar över sandlådan. Rökprovets hälsoregel prövar den i stället. Felkön prövas som förut.
      ('zeus_stoppvakt()', 'b5c6150bc7c662fe73ad89473dfcf60c', 'cf4a3a682a3c029d9b0eed4be5b6df3d',
       array[E'       and not zeus_projekt_pausar(bp.id)  -- 210: pausas vid säkert checkpoint\n       and not exists (select 1 from agent_tasks x where x.id = o.task_id and x.i_felko)\n',
             E'       and not zeus_projekt_pausar(bp.id)  -- 210\n'],
       array[E'       and not zeus_projekt_pausar(bp.id)  -- 210: pausas vid säkert checkpoint\n       and bp.id is distinct from zeus_rokprov_projekt()  -- 343: rökprovets hälsoregel prövar sandlådan\n       and not exists (select 1 from agent_tasks x where x.id = o.task_id and x.i_felko)\n',
             E'       and not zeus_projekt_pausar(bp.id)  -- 210\n       and bp.id is distinct from zeus_rokprov_projekt()  -- 343: rökprovets hälsoregel prövar sandlådan\n']),
      -- Utdelningen av projektuppdrag ([PROJEKT], mappen <slug>/ i Carneteg/zeus-produkter) hoppar över importerade
      -- repon. Mingle får en rad i zeus_projektbyggen av 343; utan det här skulle ett senare publicera-mandat ge Mingle
      -- dagliga byggen i fel repo.
      ('zeus_projekt_dispatch()', 'f8515dd58b4d7cdd59ecc24f5e9cceff', '20ae529d987c69022ca80652abd2b48f',
       array[E'where bp.status = ''aktiv''\n            and not zeus_projekt_pausar(b.project_id) loop'],
       array[E'where bp.status = ''aktiv''\n            and not exists (select 1 from zeus_projekt_infra i where i.project_id = b.project_id and i.importerad)  -- 343: ett importerat repo byggs med byggordrar (240), aldrig som projektuppdrag\n            and not zeus_projekt_pausar(b.project_id) loop']),
      ('zeus_projekt_komponent_dispatch()', 'aaf57803828c2d4cd4772d1f7ad17ea0', '4b7e9cd2e22d771e61b1a61d0e7af168',
       array[E'where bp.status = ''aktiv'' and b.status <> ''vantar'' loop'],
       array[E'where bp.status = ''aktiv'' and b.status <> ''vantar''\n            and not exists (select 1 from zeus_projekt_infra i where i.project_id = b.project_id and i.importerad)  -- 343: ett importerat repo byggs med byggordrar (240), aldrig som projektuppdrag\n           loop']),
      ('zeus_halsa_regelnamn()', '0abe3159fb889aa24e8f4838c2d25b1d', '71d0b5f5dccce6c6332bc52212c7420b',
       array[E'''ja'', ''arende'']'],
       array[E'''ja'', ''arende'', ''rokprov'']']),
      ('zeus_halsa_rubrik(text)', 'a1df7be40087a3026ae89a3dba4da2a3', '312bf6fab58de3bcd4263a97e96d7711',
       array[E'    when ''arende'' then ''Ärenden som ingen läser''\n'],
       array[E'    when ''arende'' then ''Ärenden som ingen läser''\n    when ''rokprov'' then ''Nattens rökprov''\n']),
      ('zeus_halsa_fynd(timestamp with time zone)', '402e4e8d5ab2f34a4f0bf27596f3b979', 'beca5dc06516fd77e982a03d0e2681d4',
       array[E'        when ''arende'' then (select coalesce(jsonb_agg(to_jsonb(r)), ''[]''::jsonb) from zeus_halsa_regel_arende(p_nu) r)\n'],
       array[E'        when ''arende'' then (select coalesce(jsonb_agg(to_jsonb(r)), ''[]''::jsonb) from zeus_halsa_regel_arende(p_nu) r)\n        when ''rokprov'' then (select coalesce(jsonb_agg(to_jsonb(r)), ''[]''::jsonb) from zeus_halsa_regel_rokprov(p_nu) r)\n']),
      -- 341:s självtest räknar reglerna; med rokprov är de åtta.
      ('zeus_selftest_halsa_341()', 'ce6450f4cf502ed140e66234dfd45e20', '8b7873bd9cfc6829c474da292aa47ab7',
       array[E'cardinality(zeus_halsa_regelnamn()) <> 7 then\n      fel[1] := ''reglerna är inte sju'';'],
       array[E'cardinality(zeus_halsa_regelnamn()) <> 8 then\n      fel[1] := ''reglerna är inte åtta (sju i 341 och rokprov i 343)'';']),
      -- zeus_moln_nasta_bygge: en order i sandlådan väljs bara när dess körning ryms i nattens tak, samma prov som
      -- triggern zeus_moln_zz_rokprov_tak (som 224 gör med 212:s gränser för samtidiga körningar).
      ('zeus_moln_nasta_bygge()', '8c84f95fa90d6a5b9e962466565100f7', '6a8c7d05d062e8435ca45123d1c559d7',
       array[E'         or zeus_byggplan_beroenden_angivna_339(pl.delar))\n'],
       array[E'         or zeus_byggplan_beroenden_angivna_339(pl.delar))\n    -- 343: en order i rökprovets sandlåda väljs bara när körningen ryms i nattens tak; utan villkoret skulle\n    -- insert-triggern zeus_moln_zz_rokprov_tak kasta och stoppa hela svepet (zeus_parallelbygge_fyll).\n    and zeus_rokprov_moln_hinder(o.project_id, o.id) is null\n'])
    ) x(fn, fore, efter, fran, till) loop
    d := pg_get_functiondef(to_regprocedure('public.' || r.fn));
    continue when md5(d) = r.efter;
    if md5(d) <> r.fore then
      raise exception 'zeus_spärr: 343: % har en okänd källtext (md5 %)', r.fn, md5(d);
    end if;
    n := d;
    for i in 1 .. cardinality(r.fran) loop
      if length(n) - length(replace(n, r.fran[i], '')) <> length(r.fran[i]) then
        raise exception 'zeus_spärr: 343: textbit % som ska bytas finns inte exakt en gång i %', i, r.fn;
      end if;
      n := replace(n, r.fran[i], r.till[i]);
    end loop;
    if md5(n) <> r.efter then
      raise exception 'zeus_spärr: 343: % får inte den väntade källtexten (md5 %)', r.fn, md5(n);
    end if;
    execute n;
    if md5(pg_get_functiondef(to_regprocedure('public.' || r.fn))) <> r.efter then
      raise exception 'zeus_spärr: 343: % blev inte den väntade källtexten', r.fn;
    end if;
  end loop;
end $ersatt343$;

-- ================================================================ de fasta raderna: sandlådan och Mingle
do $rader343$
declare
  v_projekt constant uuid := 'c0a80343-7f3b-4d2e-9b1a-343000000001';
  v_ide constant uuid := 'c0a80343-7f3b-4d2e-9b1a-343000000002';
  v_ws uuid := (select id from zeus_workspaces where slug = 'projekt');
  v_mingle uuid;
  k text;
begin
  if current_setting('zeus.rokprov_prov_projekt', true) is distinct from '' then
    perform set_config('zeus.rokprov_prov_projekt', '', true);
  end if;
  if v_ws is null then
    raise exception '343: arbetsytan projekt finns inte. Ingenting ändrat.';
  end if;
  if not exists (select 1 from board_projects where id = v_projekt) then
    insert into board_projects (id, name, thesis, status, phase, next_action, slug)
    values (v_projekt, 'Rökprovets sandlåda',
            'Zeus egen sandlåda för det nattliga rökprovet (343). Varje natt bygger Zeus en liten ändring här, så att kedjan '
            || 'plan, byggorder, moln och PR prövas på riktigt. Inget säljs och inget når andra människor.',
            'aktiv', 'Validering', 'Rökprovet lägger nattens plan 00:20 UTC (zeus-rokprov-start).', 'rokprov-sandlada');
  end if;
  if not exists (select 1 from zeus_ideer where id = v_ide) then
    insert into zeus_ideer (id, workspace_id, titel, kort, kalla, status, project_id)
    values (v_ide, v_ws, 'Rökprovets sandlåda',
            jsonb_build_object(
              'sammanfattning', 'En sandlåda där Zeus varje natt bygger en liten ändring, så att kedjan från plan till PR prövas.',
              'beslut', 'Tobias 2026-11-20: "Auto i sandlåda (Rekommenderas)", "20 kr per natt", "Som i dag: alla Zeus-projekt".',
              'migration', '343'),
            'tobias', 'godkand', v_projekt);
  end if;
  if not exists (select 1 from zeus_projektmandat where project_id = v_projekt) then
    insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla)
    values (v_projekt, v_ide, 600, 0, 0, '{}',
            'Rökprovets sandlåda (343). Fasta rader i migrationen; Tobias drift-ja är godkännandet. Tobias 2026-11-20: '
            || '"Auto i sandlåda (Rekommenderas)", tak "20 kr per natt". Inget publicera: projektet läggs aldrig i '
            || 'Carneteg/zeus-produkter. Källan är import eftersom inget rådsutlåtande finns.',
            'import');
    -- Mandatets systemkarteuppdrag (122) avbryts i samma transaktion: sandlådan behöver ingen karta.
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks
       set status = 'cancelled', felko_orsak = 'Rökprovets sandlåda behöver ingen systemkarta (343).'
     where source = 'systemkarta' and goal like '%[SYSTEMKARTA] ' || v_projekt::text || '%' and status = 'pending';
    perform set_config('zeus.uppdrag_fn', '', true);
  end if;
  -- Stoppförslagen (efterfrågebevis och intäkt) gäller inte en sandlåda: förmarkerade, så att zeus_stoppforslag
  -- aldrig lägger ett förslag till ägaren.
  foreach k in array array['bevis_saknas', 'ingen_efterfragan', 'ingen_intakt', 'lag_intakt'] loop
    if not exists (select 1 from zeus_stoppforslag_logg l where l.project_id = v_projekt and l.kriterium = k) then
      insert into zeus_stoppforslag_logg (project_id, kriterium, request_id) values (v_projekt, k, null);
    end if;
  end loop;
  -- Mingle (Tobias 2026-11-20: adressen "https://minglemingle.se/"). Bara när projektet finns som importerad cell
  -- med repot Carneteg/Mingle; i en databas utan Mingle görs ingenting.
  select p.id into v_mingle from board_projects p join zeus_projekt_infra i on i.project_id = p.id
   where p.slug = 'mingle' and i.importerad and not i.sjalv and i.repo = 'Carneteg/Mingle';
  if v_mingle is not null then
    if not exists (select 1 from zeus_projektbyggen b where b.project_id = v_mingle) then
      insert into zeus_projektbyggen (project_id, slug, url, publicerad_at, sammanfattning)
      values (v_mingle, 'mingle', 'https://minglemingle.se/', now(),
              'Adressen är Tobias egen publicering (2026-11-20: "https://minglemingle.se/"), lagd av migration 343 så att besök kan registreras. Zeus har inte publicerat sidan.');
    elsif exists (select 1 from zeus_projektbyggen b where b.project_id = v_mingle and b.url is null) then
      update zeus_projektbyggen set url = 'https://minglemingle.se/', publicerad_at = coalesce(publicerad_at, now())
       where project_id = v_mingle and url is null;
    end if;
  end if;
end $rader343$;

-- ================================================================ cron
do $cron343$
begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('zeus-rokprov-start', '20 0 * * *',
      $c$select set_config('request.jwt.claims', '', false); select zeus_rokprov_starta()$c$);
    perform cron.schedule('zeus-rokprov-svep', '*/5 * * * *',
      $c$select set_config('request.jwt.claims', '', false); select zeus_rokprov_svep()$c$);
  end if;
end $cron343$;

-- ================================================================ självtestet
-- Varje del körs i en deltransaktion som alltid rullas tillbaka. Fixturen är ett eget projekt (Självtest 343) som
-- pekas ut med zeus.rokprov_prov_projekt, så att provet aldrig rör den riktiga sandlådans rader, också när det körs
-- i drift medan en natt pågår. Inga objekt skapas i provet, och inga oid sparas i planen: funktionen kan köras flera
-- gånger i samma transaktion (driftflödets torrkörning gör det).
create or replace function zeus_selftest_rokprov_343()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  namn text[] := array[
    '1. rättigheter och registrering: ingen API-roll kör rökprovets funktioner, vyn bara service_role, triggrarna i rätt ordning, inställningarna, åtta hälsoregler, cron-scheman som hälsan tolkar, de nio ersatta källorna',
    '2. sandlådan: projektet, idén och mandatet (utan publicera, med byggbudget), inget systemkarteuppdrag, stoppförslagen förmarkerade, bindningen gäller bara utanför API:t',
    '3. Mingle: projektet mingle med importerat repo Carneteg/Mingle har en rad i zeus_projektbyggen med en adress',
    '4. drivaren: en natt ger en godkänd plan med en del (15 kr) och en planerad order med nattens markör; en andra start gör ingenting; avstängt och nödstopp startar inget; ingen plan köps och ingen fråga ställs',
    '5. bindningen: Carneteg/zeus-produkter, ett importerat repo, Zeus egen cell, ett annat repo, ett pausat projekt, en tom organisation och organisationen Carneteg nekas; en nekad natt får en rad med hindret och ingen plan',
    '6. stegen: order, moln, bygge, pr och mergad läses ur ordern och molnkörningen och sparas av svepet; en begärd körning räknas med hela tidsgränsen; ett nått steg backar inte',
    '7. taket: reservationer upp till taket går igenom, nästa nekas (budget_spärr), en molnkörning som inte ryms nekas och väljs inte (räknad med orderns tidsgräns, 51 min med 30 godkända), en överhoppad modell och ett annat projekts uppdrag räknas inte; svepet stoppar ordern, ersätter planen och avbryter uppdraget',
    '8. svepet: natten står öppen före sluttiden, stängs efter den (ordern stoppad, planen ersatt), en andra gång ändras inget, en avgjord natt stängs direkt, en plan utanför natten stängs, och en äldre öppen natt stänger inte den nya nattens order',
    '9. hälsoregeln: grön när målet nåddes och före första natten, röd när natten saknas, när den inte nådde målet (med steget som brast), när taket nåddes och när sandlådan inte går att använda; tyst när rökprovet är av; svepet ger ett ärende hos Claude och ingen fråga',
    '10. inga ägarfrågor: en fråga om sandlådan (också med kostnad, via en order i texten eller nattens deltitel) blir ett ärende hos Claude och ingen rad; en annan fråga, och en fråga i en bunt som också nämner ett annat projekts order, släpps in; stoppvakten och planeringen hoppar över sandlådan'];
  fel text[] := array_fill(null::text, array[10]);
  notis text[] := array_fill(null::text, array[10]);
  v_sand constant uuid := 'c0a80343-7f3b-4d2e-9b1a-343000000001';
  v_natt date := (now() at time zone 'UTC')::date;
  t_in timestamptz := zeus_rokprov_sluttid((now() at time zone 'UTC')::date) - interval '2 hours';
  t_ut timestamptz := zeus_rokprov_sluttid((now() at time zone 'UTC')::date) + interval '1 minute';
  pid uuid;
  ide uuid;
  ws uuid := (select id from zeus_workspaces where slug = 'projekt');
  plan uuid;
  o1 uuid;
  tk uuid;
  t2 uuid;
  pid2 uuid;
  o2 uuid;
  q uuid;
  a uuid;
  r jsonb;
  n int;
  n2 int;
  v text;
  i int;
  rad record;
  pr zeus_model_prices;
  rulla text := 'självtest 343: rullas tillbaka';
begin
  perform set_config('zeus.rokprov_prov_projekt', '', true);

  -- 1
  begin
    if exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace
                 and (p.proname like 'zeus\_rokprov\_%' or p.proname in ('zeus_halsa_regel_rokprov', 'zeus_selftest_rokprov_343'))
                 and (has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute')
                      or has_function_privilege('service_role', p.oid, 'execute'))) then
      fel[1] := 'en av rökprovets funktioner kan köras av en API-roll';
    elsif has_table_privilege('service_role', 'zeus_rokprov', 'select') or has_table_privilege('authenticated', 'zeus_rokprov', 'select')
       or has_table_privilege('authenticated', 'zeus_rokprov_lage', 'select') or has_table_privilege('anon', 'zeus_rokprov_lage', 'select')
       or not has_table_privilege('service_role', 'zeus_rokprov_lage', 'select')
       or has_table_privilege('service_role', 'zeus_rokprov_lage', 'insert') then
      fel[1] := 'tabellen eller vyn har fel rättigheter';
    elsif (select count(*) from pg_trigger t where t.tgrelid = 'zeus_vaxel_log'::regclass and not t.tgisinternal
              and t.tgname = 'zeus_vaxel_zzz_rokprov_tak' and t.tgenabled = 'O' and t.tgtype = 7) <> 1
       or exists (select 1 from pg_trigger t where t.tgrelid = 'zeus_vaxel_log'::regclass and not t.tgisinternal
                    and (t.tgtype & 2) = 2 and (t.tgtype & 4) = 4 and t.tgname > 'zeus_vaxel_zzz_rokprov_tak') then
      fel[1] := 'takets trigger saknas, är avstängd eller går inte sist';
    elsif (select count(*) from pg_trigger t where t.tgrelid = 'zeus_moln_korningar'::regclass and not t.tgisinternal
              and t.tgname = 'zeus_moln_zz_rokprov_tak' and t.tgenabled = 'O' and t.tgtype = 7) <> 1
       or not exists (select 1 from pg_trigger t where t.tgrelid = 'zeus_moln_korningar'::regclass and t.tgname = 'zeus_moln_z_parallel_guard')
       or exists (select 1 from pg_trigger t where t.tgrelid = 'zeus_moln_korningar'::regclass and not t.tgisinternal
                    and (t.tgtype & 2) = 2 and (t.tgtype & 4) = 4 and t.tgname > 'zeus_moln_zz_rokprov_tak') then
      fel[1] := 'molnkörningarnas tak-trigger saknas, är avstängd eller går inte sist';
    elsif (select count(*) from pg_trigger t where t.tgrelid = 'zeus_agarbeslut'::regclass and not t.tgisinternal
              and t.tgname = 'zeus_agarbeslut_q_rokprov_343' and t.tgenabled = 'O' and t.tgtype = 7) <> 1
       or not ('zeus_agarbeslut_projekt_fran_plan' < 'zeus_agarbeslut_q_rokprov_343' and 'zeus_agarbeslut_q_rokprov_343' < 'zeus_agarbeslut_routning')
       or not exists (select 1 from pg_trigger t where t.tgrelid = 'zeus_agarbeslut'::regclass and t.tgname = 'zeus_agarbeslut_routning')
       or not exists (select 1 from pg_trigger t where t.tgrelid = 'zeus_agarbeslut'::regclass and t.tgname = 'zeus_agarbeslut_projekt_fran_plan') then
      fel[1] := 'frågornas trigger saknas, är avstängd eller ligger i fel ordning';
    elsif (select string_agg(i2.nyckel || ':' || i2.typ, ',' order by i2.nyckel) from zeus_installningar i2 where i2.nyckel like 'rokprov.%')
          is distinct from 'rokprov.mal_steg:text,rokprov.pa:bool,rokprov.tak_sek_per_natt:heltal' then
      fel[1] := 'inställningarna: ' || coalesce((select string_agg(i2.nyckel, ',') from zeus_installningar i2 where i2.nyckel like 'rokprov.%'), 'inga');
    elsif cardinality(zeus_halsa_regelnamn()) <> 8 or (zeus_halsa_regelnamn())[8] <> 'rokprov'
       or zeus_halsa_rubrik('rokprov') <> 'Nattens rökprov' then
      fel[1] := 'hälsoregeln rokprov är inte registrerad som den åttonde regeln';
    elsif zeus_halsa_cron_minuter('20 0 * * *') is distinct from 1440 or zeus_halsa_cron_minuter('*/5 * * * *') is distinct from 5 then
      fel[1] := 'hälsan tolkar inte rökprovets cron-scheman';
    else
      for rad in select * from (values
          ('zeus_nasta_plan_hinder(uuid)', 'ea1bf7abaa1b8ea57a1211035ed16bcb'),
          ('zeus_stoppvakt()', 'cf4a3a682a3c029d9b0eed4be5b6df3d'),
          ('zeus_projekt_dispatch()', '20ae529d987c69022ca80652abd2b48f'),
          ('zeus_projekt_komponent_dispatch()', '4b7e9cd2e22d771e61b1a61d0e7af168'),
          ('zeus_halsa_regelnamn()', '71d0b5f5dccce6c6332bc52212c7420b'),
          ('zeus_halsa_rubrik(text)', '312bf6fab58de3bcd4263a97e96d7711'),
          ('zeus_halsa_fynd(timestamp with time zone)', 'beca5dc06516fd77e982a03d0e2681d4'),
          ('zeus_selftest_halsa_341()', '8b7873bd9cfc6829c474da292aa47ab7'),
          ('zeus_moln_nasta_bygge()', '6a8c7d05d062e8435ca45123d1c559d7')) x(fn, m) loop
        if md5(pg_get_functiondef(to_regprocedure('public.' || rad.fn))) is distinct from rad.m then
          fel[1] := coalesce(fel[1] || '; ', '') || rad.fn || ' har inte 343:s källa';
        end if;
      end loop;
    end if;
    if fel[1] is null and to_regclass('cron.job') is not null then
      execute $q$select string_agg(j.jobname || '=' || j.schedule || '=' || j.active, ',' order by j.jobname)
                   from cron.job j where j.jobname in ('zeus-rokprov-start', 'zeus-rokprov-svep')$q$ into v;
      if v is distinct from 'zeus-rokprov-start=20 0 * * *=true,zeus-rokprov-svep=*/5 * * * *=true' then
        fel[1] := 'cron: ' || coalesce(v, 'inga jobb');
      end if;
    end if;
  exception when others then fel[1] := sqlerrm;
  end;

  -- 2
  begin
    if not exists (select 1 from board_projects p where p.id = v_sand and p.slug = 'rokprov-sandlada') then
      fel[2] := 'sandlådans projekt finns inte med slugen rokprov-sandlada';
    elsif not exists (select 1 from zeus_projektmandat m join zeus_ideer i2 on i2.id = m.ide_id
                       where m.project_id = v_sand and m.budget_bygge_sek > 0 and not ('publicera' = any (m.mandat))
                         and m.kalla = 'import' and i2.project_id = v_sand and i2.status = 'godkand') then
      fel[2] := 'sandlådans idé eller mandat saknas, saknar byggbudget eller har publicera';
    elsif exists (select 1 from agent_tasks t where t.source = 'systemkarta' and t.goal like '%[SYSTEMKARTA] ' || v_sand::text || '%'
                    and t.status in ('pending', 'claimed', 'running', 'waiting_approval')) then
      fel[2] := 'ett systemkarteuppdrag för sandlådan väntar eller körs';
    elsif (select count(distinct l.kriterium) from zeus_stoppforslag_logg l where l.project_id = v_sand
              and l.kriterium in ('bevis_saknas', 'ingen_efterfragan', 'ingen_intakt', 'lag_intakt')) <> 4 then
      fel[2] := 'stoppförslagen är inte förmarkerade';
    elsif exists (select 1 from zeus_projekt_infra x where x.project_id = v_sand
                    and (x.sjalv or x.importerad or lower(split_part(x.repo, '/', 1)) = 'carneteg')) then
      fel[2] := 'sandlådans infra pekar på Zeus egen cell, ett importerat repo eller Carneteg';
    elsif zeus_rokprov_projekt() <> v_sand then
      fel[2] := 'zeus_rokprov_projekt ger inte sandlådan';
    else
      -- Via API:t (en roll i JWT) gäller aldrig provvärdet.
      perform set_config('zeus.rokprov_prov_projekt', gen_random_uuid()::text, true);
      perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
      if zeus_rokprov_projekt() <> v_sand then
        fel[2] := 'provvärdet för projektet gällde via API:t';
      end if;
      perform set_config('request.jwt.claims', '', true);
      if fel[2] is null and zeus_rokprov_projekt() = v_sand then
        fel[2] := 'provvärdet för projektet gällde inte utanför API:t';
      end if;
      perform set_config('zeus.rokprov_prov_projekt', '', true);
      -- Med en giltig organisation och ett aktivt projekt har sandlådan inget hinder.
      update zeus_installningar set varde = '"zeus-projekt"' where nyckel = 'projekt.github_org';
      if fel[2] is null and exists (select 1 from board_projects p where p.id = v_sand and p.status = 'aktiv'
                                      and p.phase not in ('Pausat', 'Avvecklat') and not zeus_projekt_pausar(p.id))
         and not exists (select 1 from zeus_projekt_infra x where x.project_id = v_sand and x.status = 'blockerad')
         and zeus_rokprov_hinder(v_sand) is not null then
        fel[2] := 'sandlådan har ett hinder: ' || zeus_rokprov_hinder(v_sand);
      end if;
    end if;
    raise exception '%', rulla;
  exception when others then
    if sqlerrm <> rulla then fel[2] := coalesce(fel[2], sqlerrm); end if;
  end;
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.rokprov_prov_projekt', '', true);

  -- 3
  begin
    select string_agg(p.id::text, ',') into v
      from board_projects p join zeus_projekt_infra x on x.project_id = p.id
     where p.slug = 'mingle' and x.importerad and not x.sjalv and x.repo = 'Carneteg/Mingle'
       and not exists (select 1 from zeus_projektbyggen b where b.project_id = p.id and b.slug = 'mingle' and b.url ~ '^https://');
    if v is not null then
      fel[3] := 'Mingle saknar raden i zeus_projektbyggen med en adress';
    end if;
  exception when others then fel[3] := sqlerrm;
  end;

  -- 4-10: fixturen, ett eget projekt som pekas ut som sandlåda
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '100000' where nyckel = 'budget.manadstak_totalt_sek';
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = 'true' where nyckel = 'rokprov.pa';
    update zeus_installningar set varde = '20' where nyckel = 'rokprov.tak_sek_per_natt';
    update zeus_installningar set varde = '"pr"' where nyckel = 'rokprov.mal_steg';
    update zeus_installningar set varde = '"zeus-projekt"' where nyckel = 'projekt.github_org';
    update zeus_installningar set varde = '15' where nyckel = 'bygge.order_budget_min_liten_sek';
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status, phase, next_action, slug)
    values ('Självtest 343', 'Fixtur för självtest 343. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 343.', 'selftest-rokprov-343')
    returning id into pid;
    perform set_config('request.jwt.claims', '', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values (ws, 'Självtest 343', '{"sammanfattning":"Fixtur för självtest 343."}'::jsonb, 'tobias', 'godkand', pid)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla)
    values (pid, ide, 600, 0, 0, '{}', 'Fixtur för självtest 343.', 'import');
    perform set_config('zeus.rokprov_prov_projekt', pid::text, true);
    if zeus_rokprov_projekt() <> pid then
      raise exception 'fixturprojektet pekas inte ut som sandlåda';
    end if;

    -- 4
    begin
      update zeus_installningar set varde = 'false' where nyckel = 'rokprov.pa';
      r := zeus_rokprov_starta(t_in);
      if r is distinct from '{"av": true}'::jsonb or exists (select 1 from zeus_rokprov x where x.project_id = pid) then
        fel[4] := 'avstängt rökprov startade: ' || r::text;
      end if;
      update zeus_installningar set varde = 'true' where nyckel = 'rokprov.pa';
      update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
      r := zeus_rokprov_starta(t_in);
      if fel[4] is null and (r is distinct from '{"nodstopp": true}'::jsonb or exists (select 1 from zeus_rokprov x where x.project_id = pid)) then
        fel[4] := 'nödstoppet stoppade inte starten: ' || r::text;
      end if;
      update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
      r := zeus_rokprov_starta(t_in);
      plan := (r ->> 'plan')::uuid; o1 := (r ->> 'order')::uuid;
      select * into rad from zeus_rokprov x where x.natt = v_natt and x.project_id = pid;
      if fel[4] is not null then
        null;
      elsif plan is null or o1 is null or rad.plan_id is distinct from plan or rad.order_id is distinct from o1
         or rad.steg <> 'order' or rad.avslutad_at is not null or rad.markor !~ ('^rokprov-' || to_char(v_natt, 'YYYYMMDD') || '-[0-9a-f]{8}$') then
        fel[4] := 'starten gav ' || r::text || ' och raden ' || coalesce(to_jsonb(rad)::text, 'saknas');
      elsif not exists (select 1 from zeus_byggplaner b where b.id = plan and b.project_id = pid and b.status = 'godkand'
                          and jsonb_array_length(b.delar) = 1 and b.total_sek = 15 and b.foreslagen_av_task is null) then
        fel[4] := 'planen är inte godkänd med en del på 15 kr';
      elsif not exists (select 1 from zeus_byggorder o where o.id = o1 and o.plan_id = plan and o.project_id = pid and o.status = 'planerad'
                          and o.budget_sek = 15 and o.sokvagar = array['index.html', 'tests/rokprov.test.js']
                          and o.titel = 'Rökprovets nattmarkör ' || v_natt and position(rad.markor in o.mal) > 0
                          and cardinality(o.klart_nar) = 2) then
        fel[4] := 'ordern har fel form: ' || coalesce((select to_jsonb(o)::text from zeus_byggorder o where o.id = o1), 'saknas');
      elsif zeus_rokprov_nadd(plan) <> 'order' then
        fel[4] := 'nått steg efter starten: ' || zeus_rokprov_nadd(plan);
      elsif not exists (select 1 from zeus_projekt_infra x where x.project_id = pid and x.repo = 'zeus-projekt/selftest-rokprov-343'
                          and not x.sjalv and not x.importerad) or zeus_rokprov_hinder(pid) is not null then
        fel[4] := 'provisioneringen köades inte i projektets eget repo: ' || coalesce(zeus_rokprov_hinder(pid), 'ingen rad');
      else
        r := zeus_rokprov_starta(t_in);
        if r ->> 'redan' is distinct from 'true' or (select count(*) from zeus_byggplaner b where b.project_id = pid) <> 1
           or (select count(*) from zeus_rokprov x where x.project_id = pid) <> 1 then
          fel[4] := 'en andra start samma natt gjorde något: ' || r::text;
        elsif exists (select 1 from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || pid::text || ']%') then
          fel[4] := 'ett planeringsuppdrag lades för sandlådan';
        elsif exists (select 1 from zeus_agarbeslut b where b.project_id = pid) then
          fel[4] := 'en ägarfråga ställdes om sandlådan';
        elsif exists (select 1 from agent_tasks t where t.projekt_id = pid and t.source = 'projekt' and t.goal like '[TEXTLÄGE] [PROJEKT]%') then
          fel[4] := 'ett projektuppdrag (zeus-produkter) lades för sandlådan';
        end if;
      end if;
      raise exception '%', rulla;
    exception when others then if sqlerrm <> rulla then fel[4] := coalesce(fel[4], sqlerrm); end if;
    end;

    -- 5
    begin
      insert into zeus_projekt_infra (project_id, slug, repo, team_id, status)
      values (pid, 'selftest-rokprov-343', 'Carneteg/zeus-produkter', 'team_selftest', 'klar');
      if coalesce(zeus_rokprov_hinder(pid), '') not like 'sandlådans repo är Carneteg/zeus-produkter%' then
        fel[5] := 'Carneteg/zeus-produkter: ' || coalesce(zeus_rokprov_hinder(pid), 'inget hinder');
      end if;
      r := zeus_rokprov_starta(t_in);
      if fel[5] is null and (r ->> 'hinder' is null or exists (select 1 from zeus_byggplaner b where b.project_id = pid)
           or not exists (select 1 from zeus_rokprov x where x.natt = v_natt and x.project_id = pid and x.avslut = 'hinder'
                            and x.steg = 'start' and x.plan_id is null and x.hinder like 'sandlådans repo är%')) then
        fel[5] := 'en nekad natt: ' || r::text;
      end if;
      update zeus_projekt_infra set repo = 'zeus-projekt/nagot-annat' where project_id = pid;
      if fel[5] is null and coalesce(zeus_rokprov_hinder(pid), '') not like 'sandlådans repo är zeus-projekt/nagot-annat%' then
        fel[5] := 'ett annat repo: ' || coalesce(zeus_rokprov_hinder(pid), 'inget hinder');
      end if;
      update zeus_projekt_infra set repo = 'Carneteg/Mingle', importerad = true where project_id = pid;
      if fel[5] is null and coalesce(zeus_rokprov_hinder(pid), '') not like 'sandlådans infra är ett importerat repo%' then
        fel[5] := 'ett importerat repo: ' || coalesce(zeus_rokprov_hinder(pid), 'inget hinder');
      end if;
      update zeus_projekt_infra set repo = 'zeus-projekt/selftest-rokprov-343', importerad = false where project_id = pid;
      if fel[5] is null and zeus_rokprov_hinder(pid) is not null then
        fel[5] := 'projektets eget repo nekades: ' || zeus_rokprov_hinder(pid);
      end if;
      update zeus_installningar set varde = '""' where nyckel = 'projekt.github_org';
      if fel[5] is null and coalesce(zeus_rokprov_hinder(pid), '') not like 'projekt.github_org%' then
        fel[5] := 'en tom organisation: ' || coalesce(zeus_rokprov_hinder(pid), 'inget hinder');
      end if;
      update zeus_installningar set varde = '"Carneteg"' where nyckel = 'projekt.github_org';
      if fel[5] is null and coalesce(zeus_rokprov_hinder(pid), '') not like 'projekt.github_org%' then
        fel[5] := 'organisationen Carneteg: ' || coalesce(zeus_rokprov_hinder(pid), 'inget hinder');
      end if;
      update zeus_installningar set varde = '"zeus-projekt"' where nyckel = 'projekt.github_org';
      -- Zeus egen cell (raden med sjalv, Carneteg/Project-Zeus). 228:s vakt binder sjalv till projektet project-zeus,
      -- som slugkontrollen redan nekar; provet sätter därför markeringen på fixturens rad med triggrarna avstängda för
      -- två satser (session_replication_role, bara i den här deltransaktionen). Får rollen inte sätta värdet (42501,
      -- fångat i en egen deltransaktion kring just det anropet) hoppas fallet över och utfallet säger det;
      -- databasprovet (tests/db/rokprov_343.sh) kör det alltid.
      begin
        begin
          perform set_config('session_replication_role', 'replica', true);
        exception when insufficient_privilege then
          notis[5] := 'ok; Zeus egen cell: hoppat (42501)';
        end;
        if notis[5] is null then
          update zeus_projekt_infra set sjalv = false where sjalv and project_id <> pid;
          update zeus_projekt_infra set repo = 'Carneteg/Project-Zeus', slug = 'project-zeus', sjalv = true where project_id = pid;
          perform set_config('session_replication_role', 'origin', true);
          if fel[5] is null and zeus_rokprov_hinder(pid) is distinct from 'sandlådans infra är Zeus egen cell' then
            fel[5] := 'Zeus egen cell: ' || coalesce(zeus_rokprov_hinder(pid), 'inget hinder');
          end if;
        end if;
        raise exception '%', rulla;
      exception when others then
        if sqlerrm <> rulla then fel[5] := coalesce(fel[5], 'Zeus egen cell: ' || sqlerrm); end if;
      end;
      update board_projects set status = 'pausad' where id = pid;
      if fel[5] is null and coalesce(zeus_rokprov_hinder(pid), '') not like 'sandlådans projekt är inte aktivt%' then
        fel[5] := 'ett pausat projekt: ' || coalesce(zeus_rokprov_hinder(pid), 'inget hinder');
      end if;
      if fel[5] is null and coalesce(zeus_rokprov_hinder(gen_random_uuid()), '') <> 'sandlådans projekt finns inte' then
        fel[5] := 'ett projekt som inte finns nekades inte';
      end if;
      raise exception '%', rulla;
    exception when others then if sqlerrm <> rulla then fel[5] := coalesce(fel[5], sqlerrm); end if;
    end;

    -- 6
    begin
      r := zeus_rokprov_starta(t_in);
      plan := (r ->> 'plan')::uuid; o1 := (r ->> 'order')::uuid;
      -- En begärd molnkörning: steget moln, uppdraget hör till sandlådan, och körningen räknas med hela tidsgränsen.
      update zeus_installningar set varde = '30' where nyckel = 'bygge.tid_auto_max_min';
      update zeus_installningar set varde = '8' where nyckel = 'moln.ore_per_minut';
      insert into agent_tasks (goal, workspace_id, status)
      values ('Självtest 343: molnkörningens uppdrag', ws, 'pending')
      returning id into tk;
      perform set_config('zeus.moln_korning_fn', '1', true);
      insert into zeus_moln_korningar (task_id, forsok, byggorder_id) values (tk, 0, o1);
      perform set_config('zeus.moln_korning_fn', '', true);
      r := zeus_rokprov_svep(t_in);
      select * into rad from zeus_rokprov x where x.natt = v_natt and x.project_id = pid;
      if rad.steg <> 'moln' or rad.kostnad_sek <> 2.40 or not zeus_rokprov_ar_uppdrag(tk, pid) then
        fel[6] := 'en begärd molnkörning gav steget ' || rad.steg || ' och kostnaden ' || rad.kostnad_sek;
      end if;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'byggs' where id = o1;
      perform set_config('zeus.byggorder_fn', '', true);
      r := zeus_rokprov_svep(t_in);
      if fel[6] is null and (select x.steg from zeus_rokprov x where x.natt = v_natt and x.project_id = pid) <> 'bygge' then
        fel[6] := 'en order som byggs gav steget ' || (select x.steg from zeus_rokprov x where x.natt = v_natt and x.project_id = pid);
      end if;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'granskas' where id = o1;
      perform set_config('zeus.byggorder_fn', '', true);
      r := zeus_rokprov_svep(t_in);
      if fel[6] is null and (select x.steg || coalesce(x.avslut, '') from zeus_rokprov x where x.natt = v_natt and x.project_id = pid) <> 'pr' then
        fel[6] := 'en inlämnad order gav ' || (select x.steg || coalesce(x.avslut, '') from zeus_rokprov x where x.natt = v_natt and x.project_id = pid);
      end if;
      -- Underkänd med PR: steget pr står kvar (läst ur pr_nummer), och ett nått steg backar inte när ordern stoppas.
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'planerad', pr_nummer = 343 where id = o1;
      perform set_config('zeus.byggorder_fn', '', true);
      if fel[6] is null and zeus_rokprov_nadd(plan) <> 'pr' then
        fel[6] := 'en order med PR-nummer gav steget ' || zeus_rokprov_nadd(plan);
      end if;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set pr_nummer = null where id = o1;
      perform set_config('zeus.byggorder_fn', '', true);
      r := zeus_rokprov_svep(t_in);
      if fel[6] is null and (zeus_rokprov_nadd(plan) <> 'moln'
                             or (select x.steg from zeus_rokprov x where x.natt = v_natt and x.project_id = pid) <> 'pr') then
        fel[6] := 'ett nått steg backade: ' || (select x.steg from zeus_rokprov x where x.natt = v_natt and x.project_id = pid);
      end if;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'godkand' where id = o1;
      perform set_config('zeus.byggorder_fn', '', true);
      r := zeus_rokprov_svep(t_in);
      if fel[6] is null and ((select x.steg || ':' || coalesce(x.avslut, '') from zeus_rokprov x where x.natt = v_natt and x.project_id = pid) <> 'mergad:klar'
                             or (select b.status from zeus_byggplaner b where b.id = plan) = 'ersatt'
                             or (select o.status from zeus_byggorder o where o.id = o1) <> 'godkand') then
        fel[6] := 'en godkänd order gav ' || (select x.steg || ':' || coalesce(x.avslut, '') from zeus_rokprov x where x.natt = v_natt and x.project_id = pid)
                  || ', plan ' || (select b.status from zeus_byggplaner b where b.id = plan);
      end if;
      raise exception '%', rulla;
    exception when others then if sqlerrm <> rulla then fel[6] := coalesce(fel[6], sqlerrm); end if;
    end;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.moln_korning_fn', '', true);

    -- 7
    begin
      select * into pr from zeus_model_prices x
       where x.aktiv and x.provider = 'anthropic' and x.tier <> 'abonnemang'
         and exists (select 1 from zeus_workspaces w where w.id = ws and x.provider = any (w.tillatna_leverantorer))
         and coalesce((zeus_modellanslutning_gate_intern_279(ws, x.provider, x.model) ->> 'allowed')::boolean, false)
       order by x.model limit 1;
      if pr.provider is null then
        perform zeus_testhjalp_projekt_nycklar();
        select * into pr from zeus_model_prices x
         where x.aktiv and x.provider = 'anthropic' and x.tier <> 'abonnemang'
           and exists (select 1 from zeus_workspaces w where w.id = ws and x.provider = any (w.tillatna_leverantorer))
           and coalesce((zeus_modellanslutning_gate_intern_279(ws, x.provider, x.model) ->> 'allowed')::boolean, false)
         order by x.model limit 1;
      end if;
      update zeus_workspaces set status = 'aktiv', vaxel_pa = true, monthly_budget_sek = zeus_workspace_month_spend(id) + 1000 where id = ws;
      r := zeus_rokprov_starta(t_in);
      plan := (r ->> 'plan')::uuid; o1 := (r ->> 'order')::uuid;
      perform set_config('zeus.projekt_fn', '1', true);
      insert into agent_tasks (goal, workspace_id, status)
      values ('Självtest 343: orderns uppdrag i sandlådan', ws, 'pending')
      returning id into tk;
      insert into agent_tasks (goal, workspace_id, status)
      values ('Självtest 343: ett annat projekts uppdrag', ws, 'pending')
      returning id into t2;
      perform set_config('zeus.projekt_fn', '', true);
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set task_id = tk where id = o1;
      perform set_config('zeus.byggorder_fn', '', true);
      if pr.provider is null then
        fel[7] := 'ingen modell att reservera med i arbetsytan projekt';
      elsif not zeus_rokprov_ar_uppdrag(tk, pid) or zeus_rokprov_ar_uppdrag(t2, pid) or zeus_rokprov_ar_uppdrag(tk, v_sand) then
        fel[7] := 'uppdragen hänförs fel till sandlådan';
      else
        -- Godkänd tid 30 min (224:s automatiska tak): körningens tidsgräns är 207:s 51 min, alltså 4,08 kr, inte 2,40.
        -- Vid 15 kr ryms den (19,08 av 20 kr) och räknas sedan med 4,08 kr medan den pågår; vid 16 kr nekas den
        -- (20,08 kr), också av urvalet. Rullas tillbaka.
        begin
          perform set_config('zeus.byggorder_fn', '1', true);
          update zeus_byggorder set godkand_min = 30 where id = o1;
          perform set_config('zeus.byggorder_fn', '', true);
          if zeus_moln_order_timeout_min(o1) <> 51 then
            fel[7] := 'tidsgränsen för en order med 30 godkända minuter är ' || zeus_moln_order_timeout_min(o1) || ' min, inte 51';
          end if;
          insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
          values (ws, tk, 'koda-liten', pr.provider, pr.model, 'reserverad', 15, 'selftest-343:g1');
          if fel[7] is null and zeus_rokprov_moln_hinder(pid, o1) is not null then
            fel[7] := 'en molnkörning med 30 godkända minuter som ryms (15 + 4,08 av 20 kr) nekades: ' || zeus_rokprov_moln_hinder(pid, o1);
          end if;
          if fel[7] is null then
            begin
              perform set_config('zeus.moln_korning_fn', '1', true);
              insert into zeus_moln_korningar (task_id, forsok, byggorder_id) values (tk, 0, o1);
              perform set_config('zeus.moln_korning_fn', '', true);
              if zeus_rokprov_natt_kostnad(v_natt, pid) <> 19.08 then
                fel[7] := 'en pågående körning med 30 godkända minuter räknas med '
                          || (zeus_rokprov_natt_kostnad(v_natt, pid) - 15) || ' kr, inte 4,08';
              end if;
              raise exception '%', rulla;
            exception when others then
              perform set_config('zeus.moln_korning_fn', '', true);
              if sqlerrm <> rulla then fel[7] := coalesce(fel[7], 'en molnkörning som ryms (15 + 4,08 av 20 kr) nekades: ' || sqlerrm); end if;
            end;
          end if;
          insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
          values (ws, tk, 'koda-liten', pr.provider, pr.model, 'reserverad', 1, 'selftest-343:g2');
          if fel[7] is null and coalesce(zeus_rokprov_moln_hinder(pid, o1), '') not like '%molnkörningen kan kosta upp till 4.08 kr' then
            fel[7] := 'molnkörningens hinder vid 16 kr och 30 godkända minuter: ' || coalesce(zeus_rokprov_moln_hinder(pid, o1), 'inget');
          end if;
          if fel[7] is null then
            begin
              perform set_config('zeus.moln_korning_fn', '1', true);
              insert into zeus_moln_korningar (task_id, forsok, byggorder_id) values (tk, 0, o1);
              fel[7] := 'en molnkörning med 30 godkända minuter över taket (16 + 4,08 av 20 kr) gick igenom';
            exception when others then
              if sqlerrm not like 'budget_spärr: rökprovets tak är 20 kr per natt%molnkörningen kan kosta upp till 4.08 kr (343)' then
                fel[7] := 'fel nej för en molnkörning med 30 godkända minuter: ' || sqlerrm;
              end if;
            end;
            perform set_config('zeus.moln_korning_fn', '', true);
          end if;
          raise exception '%', rulla;
        exception when others then
          if sqlerrm <> rulla then fel[7] := coalesce(fel[7], 'godkänd tid 30 min: ' || sqlerrm); end if;
        end;
        perform set_config('zeus.byggorder_fn', '', true);
        perform set_config('zeus.moln_korning_fn', '', true);
        begin
          insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
          values (ws, tk, 'koda-liten', pr.provider, pr.model, 'reserverad', 12, 'selftest-343:1');
          insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
          values (ws, tk, 'koda-liten', pr.provider, pr.model, 'reserverad', 7, 'selftest-343:2');
        exception when others then fel[7] := 'en reservation under taket nekades: ' || sqlerrm;
        end;
        if fel[7] is null and zeus_rokprov_natt_kostnad(v_natt, pid) <> 19 then
          fel[7] := 'nattens kostnad efter 12 + 7 kr: ' || zeus_rokprov_natt_kostnad(v_natt, pid);
        end if;
        -- Molnkörningarna: vid 19 kr ryms ingen körning (värsta fall 30 min x 8 öre = 2,40 kr). Triggern nekar,
        -- urvalet zeus_moln_nasta_bygge prövar samma hinder, ett annat projekt nekas inte, och med taket 22 kr ryms den.
        if fel[7] is null then
          if zeus_rokprov_moln_hinder(pid, o1) is null or zeus_rokprov_moln_hinder(gen_random_uuid(), o1) is not null
             or zeus_rokprov_moln_hinder(null, o1) is not null then
            fel[7] := 'molnkörningens hinder vid 19 kr: ' || coalesce(zeus_rokprov_moln_hinder(pid, o1), 'inget');
          elsif position('and zeus_rokprov_moln_hinder(o.project_id, o.id) is null'
                         in pg_get_functiondef(to_regprocedure('public.zeus_moln_nasta_bygge()'))) = 0 then
            fel[7] := 'urvalet zeus_moln_nasta_bygge prövar inte rökprovets tak';
          else
            begin
              perform set_config('zeus.moln_korning_fn', '1', true);
              insert into zeus_moln_korningar (task_id, forsok, byggorder_id) values (tk, 0, o1);
              fel[7] := 'en molnkörning över taket (19 + 2,40 av 20 kr) gick igenom';
            exception when others then
              if sqlerrm not like 'budget_spärr: rökprovets tak är 20 kr per natt%molnkörningen kan kosta upp till 2.40 kr (343)' then
                fel[7] := 'fel nej för en molnkörning över taket: ' || sqlerrm;
              end if;
            end;
            perform set_config('zeus.moln_korning_fn', '', true);
            update zeus_installningar set varde = '22' where nyckel = 'rokprov.tak_sek_per_natt';
            if fel[7] is null and zeus_rokprov_moln_hinder(pid, o1) is not null then
              fel[7] := 'en molnkörning som ryms (19 + 2,40 av 22 kr) nekades: ' || zeus_rokprov_moln_hinder(pid, o1);
            end if;
            update zeus_installningar set varde = '20' where nyckel = 'rokprov.tak_sek_per_natt';
          end if;
        end if;
        if fel[7] is null then
          begin
            insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
            values (ws, tk, 'koda-liten', pr.provider, pr.model, 'reserverad', 1.01, 'selftest-343:3');
            fel[7] := 'en reservation över taket (19 + 1,01 av 20 kr) gick igenom';
          exception when others then
            if sqlerrm not like 'budget_spärr: rökprovets tak är 20 kr per natt%' then fel[7] := 'fel nej över taket: ' || sqlerrm; end if;
          end;
        end if;
        if fel[7] is null then
          begin
            insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, fel, trace_id)
            values (ws, tk, 'koda-liten', pr.provider, pr.model, 'hoppad', 0, 'självtest 343: överhoppad', 'selftest-343:4');
            insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
            values (ws, t2, 'koda-liten', pr.provider, pr.model, 'reserverad', 50, 'selftest-343:5');
            insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
            values (ws, tk, 'koda-liten', pr.provider, pr.model, 'reserverad', 1, 'selftest-343:6');
          exception when others then fel[7] := 'en överhoppad modell, ett annat uppdrag eller exakt taket nekades: ' || sqlerrm;
          end;
        end if;
        if fel[7] is null and zeus_rokprov_natt_kostnad(v_natt, pid) <> 20 then
          fel[7] := 'nattens kostnad vid taket: ' || zeus_rokprov_natt_kostnad(v_natt, pid);
        end if;
        if fel[7] is null then
          r := zeus_rokprov_svep(t_in);
          select * into rad from zeus_rokprov x where x.natt = v_natt and x.project_id = pid;
          if rad.avslut is distinct from 'tak' or not rad.tak_natt or rad.kostnad_sek <> 20 or rad.avslutad_at is null then
            fel[7] := 'svepet vid taket: ' || to_jsonb(rad)::text;
          elsif (select o.status || ' ' || o.utfall from zeus_byggorder o where o.id = o1) not like 'stoppad Rökprovet: nattens tak är nått (20%' then
            fel[7] := 'ordern stoppades inte av taket: ' || (select o.status || ' ' || coalesce(o.utfall, '') from zeus_byggorder o where o.id = o1);
          elsif (select b.status from zeus_byggplaner b where b.id = plan) <> 'ersatt' then
            fel[7] := 'planen ersattes inte';
          elsif (select t.status from agent_tasks t where t.id = tk) <> 'cancelled' then
            fel[7] := 'orderns väntande uppdrag avbröts inte: ' || (select t.status from agent_tasks t where t.id = tk);
          elsif (select t.status from agent_tasks t where t.id = t2) <> 'pending' then
            fel[7] := 'ett annat projekts uppdrag ändrades';
          end if;
        end if;
      end if;
      raise exception '%', rulla;
    exception when others then if sqlerrm <> rulla then fel[7] := coalesce(fel[7], sqlerrm); end if;
    end;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.projekt_fn', '', true);

    -- 8
    begin
      r := zeus_rokprov_starta(t_in);
      plan := (r ->> 'plan')::uuid; o1 := (r ->> 'order')::uuid;
      r := zeus_rokprov_svep(t_in);
      if (select x.avslutad_at from zeus_rokprov x where x.natt = v_natt and x.project_id = pid) is not null
         or (select o.status from zeus_byggorder o where o.id = o1) <> 'planerad' then
        fel[8] := 'natten stängdes före sluttiden: ' || r::text;
      end if;
      r := zeus_rokprov_svep(t_ut);
      select * into rad from zeus_rokprov x where x.natt = v_natt and x.project_id = pid;
      if fel[8] is null and (rad.avslut is distinct from 'sluttid' or rad.avslutad_at is distinct from t_ut or rad.steg <> 'order'
           or (select o.status || ' ' || o.utfall from zeus_byggorder o where o.id = o1) <> 'stoppad Rökprovet: nattens sluttid 04:30 UTC har passerat (343).'
           or (select b.status from zeus_byggplaner b where b.id = plan) <> 'ersatt') then
        fel[8] := 'efter sluttiden: ' || to_jsonb(rad)::text || ' order ' || (select o.status from zeus_byggorder o where o.id = o1);
      end if;
      r := zeus_rokprov_svep(t_ut + interval '5 minutes');
      if fel[8] is null and ((r ->> 'stangda')::int <> 0
           or (select x.avslutad_at from zeus_rokprov x where x.natt = v_natt and x.project_id = pid) is distinct from t_ut) then
        fel[8] := 'ett andra svep ändrade något: ' || r::text;
      end if;
      -- En plan som läggs utanför natten (till exempel ett nytt försök från 339) stängs av nästa svep.
      r := zeus_byggplan_foresla(pid, (select b.delar from zeus_byggplaner b where b.id = plan), 'Självtest 343: en plan utanför natten.', null);
      r := zeus_byggplan_godkann_intern((r ->> 'plan_id')::uuid, r ->> 'sha256');
      o1 := (r ->> 'forsta_order')::uuid;
      r := zeus_rokprov_svep(t_ut + interval '10 minutes');
      if fel[8] is null and ((r ->> 'stangda')::int < 2 or (select o.status || ' ' || o.utfall from zeus_byggorder o where o.id = o1)
                               <> 'stoppad Rökprovet: ingen natt pågår (343).'
           or exists (select 1 from zeus_byggplaner b where b.project_id = pid and b.status in ('forslag', 'godkand'))) then
        fel[8] := 'en plan utanför natten stängdes inte: ' || r::text;
      end if;
      raise exception '%', rulla;
    exception when others then if sqlerrm <> rulla then fel[8] := coalesce(fel[8], sqlerrm); end if;
    end;
    begin
      -- En äldre natt som står öppen (svepet har inte gått): nästa start avslutar den, och svepet efteråt låter den
      -- nya nattens order vara.
      r := zeus_rokprov_starta(t_in - interval '1 day');
      r := zeus_rokprov_starta(t_in);
      o1 := (r ->> 'order')::uuid;
      r := zeus_rokprov_svep(t_in);
      if (select x.avslut from zeus_rokprov x where x.natt = v_natt - 1 and x.project_id = pid) is distinct from 'sluttid'
         or (select x.avslutad_at from zeus_rokprov x where x.natt = v_natt and x.project_id = pid) is not null
         or (select o.status from zeus_byggorder o where o.id = o1) is distinct from 'planerad'
         or (select count(*) from zeus_byggorder o where o.project_id = pid and o.status = 'stoppad') <> 1 then
        fel[8] := coalesce(fel[8], 'en äldre öppen natt stängde den nya nattens order: ' || r::text);
      end if;
      raise exception '%', rulla;
    exception when others then if sqlerrm <> rulla then fel[8] := coalesce(fel[8], sqlerrm); end if;
    end;
    begin
      r := zeus_rokprov_starta(t_in);
      plan := (r ->> 'plan')::uuid; o1 := (r ->> 'order')::uuid;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'underkand', utfall = 'Självtest 343: underkänd.' where id = o1;
      perform set_config('zeus.byggorder_fn', '', true);
      r := zeus_rokprov_svep(t_in);
      if fel[8] is null and ((select x.avslut from zeus_rokprov x where x.natt = v_natt and x.project_id = pid) is distinct from 'avgjord'
           or (select b.status from zeus_byggplaner b where b.id = plan) <> 'ersatt') then
        fel[8] := 'en avgjord natt stängdes inte: ' || coalesce((select x.avslut from zeus_rokprov x where x.natt = v_natt and x.project_id = pid), 'öppen');
      end if;
      raise exception '%', rulla;
    exception when others then if sqlerrm <> rulla then fel[8] := coalesce(fel[8], sqlerrm); end if;
    end;
    perform set_config('zeus.byggorder_fn', '', true);

    -- 9
    begin
      perform set_config('zeus.halsa_prov_cron', '[]', true);
      update zeus_installningar set varde = '50' where nyckel = 'halsa.max_nya_per_svep';
      -- Före första natten (projektet skapades nyss): grönt. Två dygn senare utan rad: rött.
      if exists (select 1 from zeus_halsa_fynd(t_ut) f where f.regel = 'rokprov' and f.lage = 'rott')
         or not exists (select 1 from zeus_halsa_fynd(t_ut) f where f.regel = 'rokprov' and f.lage = 'ok' and f.signatur = 'halsa:rokprov') then
        fel[9] := 'före första natten var regeln röd: ' || coalesce((select string_agg(f.detalj, ' | ') from zeus_halsa_fynd(t_ut) f where f.regel = 'rokprov'), 'ingen rad');
      elsif (select string_agg(f.signatur, ',') from zeus_halsa_fynd(t_ut + interval '2 days') f where f.regel = 'rokprov' and f.lage = 'rott'
                and f.detalj like 'Rökprovet för natten ' || (v_natt + 2) || ' startade inte%') is distinct from 'halsa:rokprov:natt' then
        fel[9] := 'en natt utan rad var inte röd: ' || coalesce((select string_agg(f.signatur || ' ' || f.detalj, ' | ') from zeus_halsa_fynd(t_ut + interval '2 days') f where f.regel = 'rokprov'), 'ingen rad');
      end if;
      r := zeus_rokprov_starta(t_in);
      plan := (r ->> 'plan')::uuid; o1 := (r ->> 'order')::uuid;
      r := zeus_rokprov_svep(t_ut);
      select f.detalj into v from zeus_halsa_fynd(t_ut) f where f.signatur = 'halsa:rokprov:natt' and f.lage = 'rott';
      if fel[9] is not null then
        null;
      elsif v is null or v not like 'Rökprovet natten ' || v_natt || ' nådde steget order; målet är pr. Det brast före steget moln.%'
         or v not like '%Senaste ordern: stoppad%' or v not like '%Avslut: sluttid.' then
        fel[9] := 'en natt under målet: ' || coalesce(v, 'inget fynd');
      elsif exists (select 1 from zeus_halsa_fynd(t_in) f where f.signatur = 'halsa:rokprov:natt') then
        fel[9] := 'natten var röd före sin sluttid';
      else
        n := (select count(*) from zeus_agarbeslut);
        r := zeus_halsa_kor(t_ut);
        if not exists (select 1 from zeus_arende x where x.kalla = 'halsa' and x.signatur = 'halsa:rokprov:natt' and x.status = 'oppen'
                         and x.klass = 'arbete' and x.ansvarig = 'claude' and x.rubrik like 'Hälsan: Nattens rökprov:%'
                         and x.beskrivning like 'Vad: Rökprovet natten%' and x.underlag ->> 'regel' = 'rokprov') then
          fel[9] := 'hälsans svep gav inget ärende hos Claude för rökprovet: ' || left(r::text, 300);
        elsif (select count(*) from zeus_agarbeslut) <> n then
          fel[9] := 'hälsans svep lade en ägarfråga';
        end if;
        -- Målet order är nått: grönt. Avstängt: tyst.
        update zeus_installningar set varde = '"order"' where nyckel = 'rokprov.mal_steg';
        if fel[9] is null and exists (select 1 from zeus_halsa_fynd(t_ut) f where f.regel = 'rokprov' and f.lage = 'rott') then
          fel[9] := 'en natt som nådde målet var röd';
        end if;
        update zeus_installningar set varde = '"pr"' where nyckel = 'rokprov.mal_steg';
        update zeus_rokprov set tak_natt = true, kostnad_sek = 20, steg = 'pr', fragor = 2 where natt = v_natt and project_id = pid;
        if fel[9] is null and (select string_agg(f.signatur, ',' order by f.signatur) from zeus_halsa_fynd(t_ut) f where f.regel = 'rokprov' and f.lage = 'rott')
             is distinct from 'halsa:rokprov:fragor,halsa:rokprov:tak' then
          fel[9] := 'taket och frågorna: ' || coalesce((select string_agg(f.signatur, ',' order by f.signatur) from zeus_halsa_fynd(t_ut) f where f.regel = 'rokprov' and f.lage = 'rott'), 'inga fynd');
        end if;
        update board_projects set status = 'pausad' where id = pid;
        if fel[9] is null and not exists (select 1 from zeus_halsa_fynd(t_ut) f where f.signatur = 'halsa:rokprov:sandlada'
                                            and f.detalj like 'Rökprovets sandlåda kan inte användas: sandlådans projekt är inte aktivt%') then
          fel[9] := 'en sandlåda som inte går att använda var inte röd';
        end if;
        update zeus_installningar set varde = 'false' where nyckel = 'rokprov.pa';
        if fel[9] is null and exists (select 1 from zeus_halsa_fynd(t_ut) f where f.regel = 'rokprov' and f.lage = 'rott') then
          fel[9] := 'ett avstängt rökprov var rött';
        end if;
      end if;
      raise exception '%', rulla;
    exception when others then if sqlerrm <> rulla then fel[9] := coalesce(fel[9], sqlerrm); end if;
    end;
    perform set_config('zeus.halsa_prov_cron', '', true);

    -- 10
    begin
      r := zeus_rokprov_starta(t_in);
      o1 := (r ->> 'order')::uuid;
      n := (select count(*) from zeus_agarbeslut);
      insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, rekommendation)
      values ('ovrigt', 'Projektet har inget nästa steg: Självtest 343', 'Prov för 343: stoppvaktens fråga om sandlådan.',
              'Zeus föreslår nästa del.', 'Inget görs nu.', 'stoppvakt', pid, 'hog', 'Ja – låt Zeus föreslå nästa del')
      returning id into q;
      a := nullif(current_setting('zeus.beslut_arende', true), '')::uuid;
      if q is not null or (select count(*) from zeus_agarbeslut) <> n then
        fel[10] := 'en fråga om sandlådan släpptes in i beslutskön';
      elsif not exists (select 1 from zeus_arende x where x.id = a and x.kalla = 'rokprov' and x.klass = 'arbete' and x.ansvarig = 'claude'
                          and x.status = 'oppen' and x.project_id = pid and x.signatur like 'rokprov:fraga:stoppvakt:%'
                          and x.rubrik = 'Rökprovet: Projektet har inget nästa steg: Självtest 343') then
        fel[10] := 'frågan blev inget ärende hos Claude';
      elsif (select count(*) from agent_events e where e.event_type = 'rokprov_fraga_dampad' and e.data ->> 'project_id' = pid::text) <> 1 then
        fel[10] := 'dämpningen loggades inte';
      else
        -- Med kostnad (253 routar aldrig en kostnadsfråga som teknisk), via en order i texten och via nattens deltitel.
        insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, kostnad_sek)
        values ('ovrigt', 'Budgeten räcker inte för Del 1: Rökprovets nattmarkör', 'Order ' || o1 || '. Prov för 343: en fråga med kostnad.',
                'Claude höjer orderns budget.', 'Ordern väntar.', 'modellbudget', pid, 'hog', 12);
        insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av)
        values ('ovrigt', 'Självtest 343: en fråga utan projekt', 'Order ' || o1 || ' står still. Prov för 343.', 'Något händer.', 'Inget händer.', 'zeus');
        insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av)
        values ('ovrigt', left('Zeus har stannat: Del 1: Rökprovets nattmarkör ' || v_natt, 200), 'Prov för 343: felköns fråga utan projekt.',
                'Zeus kör uppdraget igen.', 'Uppdraget avfärdas.', 'stoppvakt');
        if (select count(*) from zeus_agarbeslut) <> n
           or (select count(*) from agent_events e where e.event_type = 'rokprov_fraga_dampad' and e.data ->> 'project_id' = pid::text) <> 4 then
          fel[10] := 'en fråga med kostnad, med en order i texten eller med nattens deltitel släpptes in';
        end if;
        r := zeus_rokprov_svep(t_in);
        if fel[10] is null and (select x.fragor from zeus_rokprov x where x.natt = v_natt and x.project_id = pid) <> 4 then
          fel[10] := 'svepet räknade inte de dämpade frågorna: ' || (select x.fragor from zeus_rokprov x where x.natt = v_natt and x.project_id = pid);
        end if;
        -- En annan fråga släpps in som förut (en ägaråtgärd som 253:s routning låter stå i beslutskön, som i 341:s
        -- självtest), och en rad om sandlådan som inte väntar rörs inte.
        insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, status, bunt, pr_nummer, kategori)
        values ('ovrigt', 'Skyddad merge: #999943 självtest 343', 'Exakt kodversion: ' || repeat('a', 40), 'Ditt ja sparas.', 'Ingen merge.',
                'cockpit_atgard', 'vantar', 'cockpit272:999943:' || repeat('a', 40), 999943, 'mandat')
        returning id into q;
        insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, status, verkstalld_at, resultat)
        values ('ovrigt', 'Självtest 343: en avslutad rad', 'Prov för 343: en rad om sandlådan som inte väntar.', 'Något händer.', 'Inget händer.',
                'zeus', pid, 'inaktuell', now(), 'Prov.');
        if fel[10] is null and (q is null or (select b.status from zeus_agarbeslut b where b.id = q) <> 'vantar'
                                or (select count(*) from zeus_agarbeslut) <> n + 2) then
          fel[10] := 'en fråga som inte rör sandlådan, eller en rad som inte väntar, släpptes inte in';
        end if;
      end if;
      -- En fråga i en bunt dämpas bara när varje order som den nämner tillhör sandlådan: med ett annat projekts order
      -- går den förbi dämpningen, med bara sandlådans order dämpas den.
      if fel[10] is null then
        perform set_config('request.jwt.claims', agare, true);
        insert into board_projects (name, thesis, status, phase, next_action, slug)
        values ('Självtest 343 b', 'Fixtur för självtest 343. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 343.', 'selftest-rokprov-343-b')
        returning id into pid2;
        perform set_config('request.jwt.claims', '', true);
        insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
        values (ws, 'Självtest 343 b', '{"sammanfattning":"Fixtur för självtest 343."}'::jsonb, 'tobias', 'godkand', pid2)
        returning id into ide;
        insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla)
        values (pid2, ide, 600, 0, 0, '{}', 'Fixtur för självtest 343.', 'import');
        r := zeus_byggplan_foresla(pid2, (select b.delar from zeus_byggplaner b where b.project_id = pid order by b.created_at desc limit 1),
                                   'Självtest 343: ett annat projekts plan.', null);
        r := zeus_byggplan_godkann_intern((r ->> 'plan_id')::uuid, r ->> 'sha256');
        o2 := (r ->> 'forsta_order')::uuid;
        n2 := (select count(*) from agent_events e where e.event_type = 'rokprov_fraga_dampad' and e.data ->> 'project_id' = pid::text);
        insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, bunt)
        values ('ovrigt', 'Självtest 343: en bunt med två projekt', 'Order ' || o1 || ' och order ' || o2 || ' står still. Prov för 343.',
                'Något händer.', 'Inget händer.', 'zeus', 'selftest343:bunt:' || o2);
        if o2 is null or (select count(*) from agent_events e where e.event_type = 'rokprov_fraga_dampad' and e.data ->> 'project_id' = pid::text) <> n2 then
          fel[10] := 'en fråga i en bunt som också nämner ett annat projekts order dämpades (order ' || coalesce(o2::text, 'saknas') || ')';
        else
          insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, bunt)
          values ('ovrigt', 'Självtest 343: en bunt med sandlådans order', 'Order ' || o1 || ' står still. Prov för 343.',
                  'Något händer.', 'Inget händer.', 'zeus', 'selftest343:bunt:' || o1);
          if (select count(*) from agent_events e where e.event_type = 'rokprov_fraga_dampad' and e.data ->> 'project_id' = pid::text) <> n2 + 1 then
            fel[10] := 'en fråga i en bunt med bara sandlådans order dämpades inte';
          end if;
        end if;
      end if;
      -- Planeringen och stoppvakten: hindret gäller sandlådan och bara den.
      if fel[10] is null and zeus_nasta_plan_hinder(pid) is distinct from 'vantar: rökprovets sandlåda planeras av rökprovet (343)' then
        fel[10] := 'planeringens hinder för sandlådan: ' || coalesce(zeus_nasta_plan_hinder(pid), 'inget');
      elsif fel[10] is null and coalesce(zeus_nasta_plan_hinder(gen_random_uuid()), '') like '%rökprovets sandlåda%' then
        fel[10] := 'planeringens hinder gällde ett annat projekt';
      elsif fel[10] is null and (select count(*) from regexp_matches(
               (select p.prosrc from pg_proc p where p.oid = to_regprocedure('public.zeus_stoppvakt()')),
               'and bp\.id is distinct from zeus_rokprov_projekt\(\)', 'g')) <> 2 then
        fel[10] := 'stoppvaktens två slingor hoppar inte över sandlådan';
      end if;
      raise exception '%', rulla;
    exception when others then if sqlerrm <> rulla then fel[10] := coalesce(fel[10], sqlerrm); end if;
    end;

    raise exception '%', rulla;
  exception when others then
    if sqlerrm <> rulla then
      for i in 4 .. 10 loop
        fel[i] := coalesce(fel[i], 'fixturen: ' || sqlerrm);
      end loop;
    end if;
  end;
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.rokprov_prov_projekt', '', true);
  perform set_config('zeus.byggorder_fn', '', true);
  perform set_config('zeus.projekt_fn', '', true);
  perform set_config('zeus.halsa_prov_cron', '', true);

  for i in 1 .. 10 loop
    test := namn[i]; ok := fel[i] is null; detalj := coalesce(fel[i], notis[i], 'ok');
    return next;
  end loop;
end $$;
revoke all on function zeus_selftest_rokprov_343() from public, anon, authenticated, service_role;

-- ================================================================ efterkontroll: självtestet ska vara grönt
do $efter343$
declare
  st record;
begin
  select count(*) as alla, count(*) filter (where ok) as gron,
         string_agg(case when not ok then test || ': ' || detalj end, ' | ') as roda
    into st from zeus_selftest_rokprov_343();
  if st.alla <> 10 or st.gron <> 10 then
    raise exception '343: självtestet är % av %: %', st.gron, st.alla, st.roda;
  end if;
end $efter343$;
