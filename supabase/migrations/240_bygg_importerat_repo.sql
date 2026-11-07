-- körs efter: 255
-- 240: byggvägen för ett importerat repo. Zeus analyserar den befintliga koden (237) och bygger vidare på den, i
-- projektets eget repo, utan att bygga om något. [C-listad tillsammans med cloud/projektpr.py och cloud/github_app.py:
-- byggvägen och mergepolicyn för ett importerat repo. Tobias mergar.]
--
-- Tobias 2026-11-07: "yes, start 240". Mingle (Carneteg/Mingle) och Aurefold (Carneteg/aurefold) importeras; Zeus ska
-- analysera den befintliga koden och bygga vidare på den, inte bygga om. 237 kan importera och analysera men stoppar
-- bygget med flit ("ett importerat repo byggs först med 240"): 10c tar aldrig en rad med importerad i molnets urval
-- (zeus_moln_nasta_bygge) eller i återställningen av kod (zeus_aterstall_kontroll).
--
-- Körordning: första raden säger "körs efter: 255". I drift kördes 237 sist (efter 253), och 240 ersätter
-- zeus_moln_nasta_bygge och zeus_aterstall_kontroll ur 237 och zeus_moln_bygge_start ur 226; därför körs 240 efter hela
-- kedjan, också i tests/db/selftest.sh. Spärren överst kräver 237 och 253.
--
-- Delarna:
--   1. Urvalet (zeus_moln_nasta_bygge, 237:s kopierad i sin helhet): 10c:s filter lyfts BARA för ett importerat repo
--      där zeus_import_bygg_hinder(order) är tomt, det vill säga när allt detta gäller:
--        - repot är importens (zeus_projekt_import.repo, utan hänsyn till skiftläge) och raden är importerad;
--        - importen är verifierad: infrastrukturen är klar med repo_id och huvudgrenens commit (237:s läsning med appen);
--        - ägaren har svarat Proceed: en gällande målprofil finns (zeus_malprofil) och bygger på en baslinje (analys_id);
--        - orderns plan hänvisar till exakt den baslinjen ([BASELINE <analys>]) och orderns del spårar till ett
--          steg i målprofilens gap (gap_steg) som inte är ägarens.
--      Allt annat i urvalet är som förut. Ett projekt som inte är importerat prövas exakt som i 237 (186:s
--      zeus_projekt_repo_giltigt, oförändrad), så projektorganisationens fall är oförändrat: ett importerat repo som
--      heter projekt.github_org/<slug> byggs bara genom importens villkor.
--   2. Starten (zeus_moln_bygge_start, 226:s kopierad i sin helhet): ordern får importerad och import (repot,
--      läs-först-filerna, de skyddade sökvägarna, målprofilen, delens gapsteg och baslinjens filcitat), och villkoren i
--      1 prövas igen vid starten. Molnet (cloud/projektpr.py) bygger då med appens installation på just det repot,
--      på grenen zeus/<order>-<run> mot repots standardgren, med projektets egen CI, och lägger byggarens avsnitt för
--      ett befintligt projekt först i ordern.
--   3. Skyddade sökvägar: planen och ordern nekas redan av 237:s grindar (zeus_byggplan_baslinje_guard och
--      zeus_byggorder_baslinje_guard, oförändrade). Vid granskningen prövar databasen själv PR:ens ändrade filer
--      (zeus_import_granskad): en träff mergas aldrig automatiskt och står i ägarens fråga.
--   4. Mergepolicyn (första versionen): ALDRIG automatisk merge i ett importerat repo. Granskarens ja blir
--      zeus_import_granskad: ordern står kvar som granskas och ägaren får en fråga i beslutskön. Den första frågan per
--      projekt är BK-B (affärsbeslut, kategori import_forsta_merge), de följande en ägaråtgärd (merge_agarens_ja).
--      Ägaren mergar PR:en själv i GitHub och svarar Ja: delen blir godkänd och nästa del planeras. Nej underkänner
--      delen och ger en rättning som 185:s granskning. Triggern zeus_byggorder_import_guard nekar status godkand för
--      en order i ett importerat repo utom från ägarens Ja, så även zeus_byggorder_granskad(..., true) nekas.
--      Policyn är inställningen importbygge.merge, i dag bara värdet "agaren" (mönstret ^agaren$). Den kan släppas
--      senare: en senare migration vidgar mönstret och bygger verkställaren; 240 läser bara "agaren" och nekar allt
--      annat (fail closed).
--   5. Återställning: ett importerat repo återställs aldrig automatiskt (zeus_aterstall_kontroll utesluter det som i
--      237). Kontrollen säger nu varför: återställningen blir en revert-PR, en byggorder som ägaren mergar. När en
--      ersatt plan återaktiveras prövas den verkliga byggbudgeten (zeus_projekt_bygg_budget: mandatet och ägarens
--      godkända höjningar), inte bara mandatets belopp (Qodo #626).
--   6. Projekt utan CI: molnet rapporterar "ingen CI", och det räknas aldrig som grönt (granskaren får veta det, och
--      ägarens fråga säger det). zeus_import_granskad godtar bara gron eller ingen.
--   7. zeus_selftest_importbygge_240(), med ägarens session i tests/db/importbygge_agare_240.sql och mutationsprov i
--      tests/db/importbygge_mutation_240.sql.
--
-- Kroken för frågekanalen ("förståelse"): byggaren svarar blockerad med en konkret FRÅGA i stället för att gissa
-- (cloud/projektbygge.py, IMPORT_FRAGA). Kanalen byggs inte här.
--
-- Inga befintliga data tas bort eller skrivs över. Nytt: en inställning, en tabell, två regler i beslutskön (48 och
-- 49, nya prioriteter), funktioner och triggrar. Ersatta funktioner har oförändrade rättigheter.
--
-- Nya security definer-funktioner och deras rättigheter:
--   zeus_import_bygg_hinder(uuid)          ingen API-roll (urvalet och starten)
--   zeus_import_byggkontext(uuid)          ingen API-roll (starten)
--   zeus_import_granskad(uuid, int, text, text, text[], text)   service_role
--   zeus_importbygge_svar()                triggerfunktion, ingen API-roll
--   zeus_byggorder_import_guard()          triggerfunktion, ingen API-roll
--
-- Kör: select * from zeus_selftest_importbygge_240();  Allt rullas tillbaka.

do $$
begin
  if to_regclass('public.zeus_projekt_import') is null or to_regprocedure('public.zeus_projekt_skyddad_traff(uuid,text[])') is null
     or to_regclass('public.zeus_beslut_regel') is null then
    raise exception '240 kräver 237 (projektimporten) och 253 (beslutsroutningen)';
  end if;
end $$;

-- ================================================================ 1. mergepolicyn (en inställning som kan släppas senare)

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('importbygge.merge', '"agaren"', '"agaren"', 'text', null, null, '^agaren$', null,
   'Vem som mergar en PR i ett importerat repo (240). I dag bara agaren: Zeus mergar aldrig själv, och varje PR blir en fråga i beslutskön (den första per projekt BK-B). Kan släppas senare med en migration som vidgar mönstret och bygger verkställaren.')
on conflict (nyckel) do nothing;

-- ================================================================ 2. PR:en väntar på ägaren

create table if not exists zeus_importbygge_pr (
  id bigint generated always as identity primary key,
  order_id uuid not null references zeus_byggorder(id),
  project_id uuid not null references board_projects(id),
  agarbeslut_id uuid not null unique references zeus_agarbeslut(id),
  repo text not null check (repo ~ '^[A-Za-z0-9][A-Za-z0-9-]{0,38}/[A-Za-z0-9._-]{1,100}$'),
  pr_nummer int not null check (pr_nummer > 0),
  head_sha text not null check (head_sha ~ '^[0-9a-f]{40}$'),
  ci text not null check (ci in ('gron', 'ingen')),
  filer text[] not null check (cardinality(filer) between 1 and 2000),
  skyddade text[] not null default '{}',
  forsta boolean not null,
  skapad_at timestamptz not null default now()
);
create index if not exists zeus_importbygge_pr_order on zeus_importbygge_pr (order_id);
alter table zeus_importbygge_pr enable row level security;
drop policy if exists zeus_importbygge_pr_agaren_laser on zeus_importbygge_pr;
create policy zeus_importbygge_pr_agaren_laser on zeus_importbygge_pr for select to authenticated
  using (public.is_admin());
-- Bara databasens funktioner skriver; ägaren läser.
revoke all on zeus_importbygge_pr from public, anon, authenticated, service_role;
grant select on zeus_importbygge_pr to authenticated;

create or replace function zeus_importbygge_pr_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op <> 'INSERT' or coalesce(current_setting('zeus.importbygge_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: zeus_importbygge_pr skrivs bara av zeus_import_granskad och ändras aldrig (240)';
  end if;
  return new;
end $$;
revoke all on function zeus_importbygge_pr_guard() from public, anon, authenticated, service_role;
drop trigger if exists zeus_importbygge_pr_guard on zeus_importbygge_pr;
create trigger zeus_importbygge_pr_guard before insert or update or delete on zeus_importbygge_pr
  for each row execute function zeus_importbygge_pr_guard();
drop trigger if exists zeus_importbygge_pr_guard_truncate on zeus_importbygge_pr;
create trigger zeus_importbygge_pr_guard_truncate before truncate on zeus_importbygge_pr
  for each statement execute function zeus_importbygge_pr_guard();

-- ================================================================ 3. villkoren för att bygga i ett importerat repo

-- Tomt (null) när ordern får byggas i sitt importerade repo, annars hindret i klartext. Prövas i urvalet och vid starten.
create or replace function zeus_import_bygg_hinder(p_order uuid)
returns text language plpgsql stable security definer set search_path = public as $$
declare
  o zeus_byggorder;
  i zeus_projekt_infra;
  imp zeus_projekt_import;
  m zeus_malprofil;
  pl zeus_byggplaner;
  d jsonb;
begin
  select * into o from zeus_byggorder where id = p_order;
  if o.id is null then
    return 'ordern finns inte';
  end if;
  select * into i from zeus_projekt_infra where project_id = o.project_id;
  select * into imp from zeus_projekt_import where project_id = o.project_id;
  if i.project_id is null or not i.importerad or i.sjalv or imp.project_id is null or lower(i.repo) <> lower(imp.repo) then
    return 'projektets repo är inte det importerade repot';
  end if;
  if i.status <> 'klar' or i.repo_id is null or i.repo_sha is null then
    return 'importen är inte verifierad: appen Zeus byggare har inte läst repot';
  end if;
  select * into m from zeus_malprofil where project_id = o.project_id and status = 'gallande';
  if m.id is null then
    return 'ägaren har inte svarat Proceed på projektets baslinje';
  end if;
  select * into pl from zeus_byggplaner where id = o.plan_id;
  -- En målprofil utan baslinje (ägaren satte den innan någon analys fanns) bygger aldrig i ett importerat repo:
  -- planen ska hänvisa till exakt den baslinje som målprofilen bygger på.
  if m.analys_id is null then
    return 'den gällande målprofilen bygger inte på någon baslinje (analys)';
  end if;
  if strpos(coalesce(pl.motivering, ''), '[BASELINE ' || m.analys_id || ']') = 0 then
    return 'planen hänvisar inte till den gällande baslinjen';
  end if;
  select x into d from jsonb_array_elements(coalesce(pl.delar, '[]'::jsonb)) x where (x ->> 'nr')::int = o.del_nr limit 1;
  if d is null or jsonb_typeof(d -> 'gap_steg') is distinct from 'number'
     or not exists (select 1 from jsonb_array_elements(m.gap) s
                     where (s ->> 'nr')::int = (d ->> 'gap_steg')::int and coalesce(s ->> 'typ', 'bygg') <> 'agare') then
    return 'delen spårar inte till ett steg i målprofilens gap (gap_steg)';
  end if;
  return null;
end $$;
revoke all on function zeus_import_bygg_hinder(uuid) from public, anon, authenticated, service_role;

-- Byggets sammanhang för ett importerat repo: repot, läs-först-filerna, de skyddade sökvägarna, målprofilen, delens
-- gapsteg och baslinjens filcitat (högst 40, de som Proceed godkände).
create or replace function zeus_import_byggkontext(p_order uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'repo', imp.repo, 'las_forst', to_jsonb(imp.las_forst), 'skyddade_sokvagar', to_jsonb(imp.skyddade_sokvagar),
    'publicering_vid_merge', imp.publicering_vid_merge,
    'merge', coalesce(zeus_installning('importbygge.merge') #>> '{}', 'agaren'),
    'analys_id', m.analys_id,
    'malprofil', jsonb_build_object('version', m.version, 'profil', m.profil, 'gap', m.gap),
    'gap_steg', (select s from jsonb_array_elements(m.gap) s, jsonb_array_elements(pl.delar) x
                  where (x ->> 'nr')::int = o.del_nr and (s ->> 'nr')::int = (x ->> 'gap_steg')::int limit 1),
    'citat', coalesce((select jsonb_agg(c) from (
                select distinct jsonb_build_object('sokvag', k ->> 'sokvag', 'citat', k ->> 'citat') as c
                  from zeus_projektanalys a, jsonb_path_query(a.rapport, 'lax $.**.kallor[*]') k
                 where a.id = m.analys_id and jsonb_typeof(k) = 'object' and k ? 'sokvag' and k ? 'citat'
                 limit 40) q), '[]'::jsonb))
  from zeus_byggorder o
  join zeus_projekt_import imp on imp.project_id = o.project_id
  left join zeus_malprofil m on m.project_id = o.project_id and m.status = 'gallande'
  left join zeus_byggplaner pl on pl.id = o.plan_id
  where o.id = p_order
$$;
revoke all on function zeus_import_byggkontext(uuid) from public, anon, authenticated, service_role;

-- ================================================================ 4. urvalet (237:s, kopierat i sin helhet)

-- Tillägget (märkt 240): ett importerat repo väljs när zeus_import_bygg_hinder är tomt. Raden för projekt som inte är
-- importerade och raden för Zeus egen cell är oförändrade.
create or replace function zeus_moln_nasta_bygge()
returns uuid language sql stable security definer set search_path = public as $$
  select o.id
  from zeus_byggorder o
  join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = 'godkand'
  join board_projects p on p.id = o.project_id and p.status = 'aktiv'
  join zeus_projekt_infra i on i.project_id = o.project_id and i.status = 'klar'
   and ((not i.sjalv and not i.importerad  -- 237: ett importerat repo byggs först med 240
         and i.repo <> 'Carneteg/zeus-produkter' and zeus_projekt_repo_giltigt(i.repo, i.slug))
        -- 240: ett importerat repo byggs när importen är verifierad, ägaren har svarat Proceed och delen spårar till gapet
        or (i.importerad and not i.sjalv and zeus_import_bygg_hinder(o.id) is null)
        or (i.sjalv and i.repo = 'Carneteg/Project-Zeus'
            and coalesce((zeus_installning('sjalvbygge.pa') #>> '{}')::boolean, false)))
  join zeus_workspaces w on w.slug = 'projekt' and w.status = 'aktiv'
  left join agent_tasks t on t.id = o.task_id
  -- 226: den effektiva byggaren (zeus_byggorder_byggare, en gång per order): ägarens val när det finns, annars
  -- orderns modellval, eller null när valet inte går att använda.
  left join lateral zeus_byggorder_byggare(o.id) as hb(b) on true
  cross join lateral (select hb.b ->> 'leverantor' as leverantor, hb.b ->> 'modell' as modell) eb
  where coalesce((zeus_installning('bygge.molnet') #>> '{}')::boolean, false)
    and o.status = 'planerad' and not zeus_projekt_pausar(o.project_id)
    -- 237: en order byggs när baslinjen är godkänd eller när den hör till planen som var godkänd vid inskrivningen.
    and (zeus_projekt_baslinje_godkand(o.project_id) or o.plan_id = zeus_projekt_fore_plan(o.project_id))
    -- Ett stopp kräver ägarbeslut: inte ens redan planerade syskon eller rättningsförsök får starta.
    and not exists (select 1 from zeus_byggorder s where s.plan_id = o.plan_id and s.status = 'stoppad')
    -- 226: en byggare och en granskare som går att använda, ägarens val eller orderns (samma krav som starten)
    and hb.b is not null
    -- 227: en order som väntar på en ledig leverantör startas inte (ingen körning, ingen förbedömning)
    and not zeus_byggorder_vantar(o.id)
    and not exists (
      select 1 from zeus_byggorder a
      left join zeus_moln_korningar k on k.byggorder_id = a.id and k.status in ('begard', 'startad')
      -- 226: syskonets ägarval, en gång per syskon
      left join lateral (select g ->> 'leverantor' as leverantor
                           from zeus_byggorder_agarval(a.id) g where g ->> 'modell' is not null) ga on true
       where a.project_id = o.project_id and a.id <> o.id
         -- 226: 211:s leverantörsspärr med orderns effektiva byggare. Ett syskon som bygger, granskas eller körs
         -- spärrar med den leverantör som faktiskt kör (bygg_leverantor) och med sitt ägarval för nästa försök;
         -- ägarvalet frigör aldrig ett syskon som kör.
         and (a.bygg_leverantor = eb.leverantor or ga.leverantor = eb.leverantor)
         and (a.status in ('byggs', 'granskas') or k.id is not null))
    -- 224: en order startar inte medan en annan order i projektet byggs, granskas eller har en aktiv körning och
    -- sökvägarna krockar, eller någon av de två är större än bygge.order_max_sek (212: en stor order kör ensam).
    -- Det fångar en vilande order som ägaren kör igen efter att ett syskon har startat.
    and not exists (
      select 1 from zeus_byggorder a
      left join zeus_moln_korningar k on k.byggorder_id = a.id and k.status in ('begard', 'startad')
       where a.project_id = o.project_id and a.id <> o.id
         and (a.status in ('byggs', 'granskas') or k.id is not null)
         and (zeus_byggsokvagar_krock(a.sokvagar, o.sokvagar)
              or greatest(a.budget_sek, o.budget_sek) > coalesce((zeus_installning('bygge.order_max_sek') #>> '{}')::numeric, 100)))
    -- 224: 212:s gränser för samtidiga byggkörningar per projekt och globalt prövas redan i urvalet. En vilande
    -- order räknas inte som öppen i zeus_byggorder_nasta, så projektet kan ha fler öppna ordrar än gränsen; utan
    -- villkoret skulle insert-triggern zeus_moln_z_parallel_guard kasta och stoppa hela svepet (zeus_parallelbygge_fyll).
    and (select count(*) from zeus_moln_korningar k join zeus_byggorder b on b.id = k.byggorder_id
          where k.status in ('begard', 'startad') and b.project_id = o.project_id)
        < coalesce((zeus_installning('bygge.max_parallel_per_project') #>> '{}')::int, 2)
    and (select count(*) from zeus_moln_korningar k where k.status in ('begard', 'startad') and k.byggorder_id is not null)
        < coalesce((zeus_installning('bygge.max_parallel_globalt') #>> '{}')::int, 4)
    and case when o.task_id is null then o.budget_sek >= 1 and o.budget_sek <= zeus_byggplan_kvar(o.project_id)
             else t.status = 'pending' and not coalesce(t.i_felko, false)
              and zeus_byggplan_kvar(o.project_id) >= 0  -- 224: ett omförsök startar inte när cellens budget är överbokad
              and (t.nasta_forsok_at is null or t.nasta_forsok_at <= now())
              and not exists (select 1 from zeus_moln_korningar k where k.task_id = t.id and k.forsok = t.forsok
                               and not zeus_moln_omforsokbar(k.orsak)
                               and k.orsak is distinct from 'vantar_leverantor'  -- 227: förbedömningen väntade
                               and k.begard_at > coalesce((select max(e.created_at) from agent_events e
                                 where e.task_id = t.id and e.event_type = 'felko_kor_igen'), '-infinity'::timestamptz)) end
  order by o.created_at limit 1
$$;
revoke all on function zeus_moln_nasta_bygge() from public, anon, authenticated;

-- ================================================================ 5. starten (226:s, kopierad i sin helhet)

-- Tilläggen (märkta 240): villkoren prövas igen vid starten, och ordern får importerad och import.
create or replace function zeus_moln_bygge_start(p_korning uuid, p_github_run_id bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  k zeus_moln_korningar;
  o zeus_byggorder;
  i zeus_projekt_infra;
  v_task uuid;
  v_moln uuid := (select id from agent_workers where name = 'zeus-cloud' limit 1);
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara molnflödet startar ett projektbygge';
  end if;
  select * into k from zeus_moln_korningar where id = p_korning;
  if k.id is null or k.byggorder_id is null then
    raise exception 'zeus_spärr: körningen är inget projektbygge';
  end if;
  select * into o from zeus_byggorder where id = k.byggorder_id for update;
  -- Ordern har stoppats eller ersatts sedan begäran: körningen avbryts innan något byggs.
  if k.status = 'begard' and (o.status <> 'planerad' or o.task_id is distinct from k.task_id) then
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar
       set status = 'avbruten', klar_at = now(), sekunder = 0, ore_per_minut = 0, kostnad_sek = 0,
           orsak = 'stoppad_fore_start:order_' || o.status
     where id = k.id;
    perform set_config('zeus.moln_korning_fn', '', true);
    insert into agent_events (task_id, event_type, data)
    values (k.task_id, 'moln_stoppad_fore_start', jsonb_build_object('korning_id', k.id, 'orsak', 'order_' || o.status));
    return null;
  end if;
  -- 226: urvalet godkände ordern med den effektiva byggaren (zeus_byggorder_byggare). Går den inte längre att
  -- använda avbryts körningen innan något byggs; molnet bygger aldrig med en modell som urvalet inte godkänt.
  if k.status = 'begard' and o.status = 'planerad' and zeus_byggorder_byggare(o.id) is null then
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar
       set status = 'avbruten', klar_at = now(), sekunder = 0, ore_per_minut = 0, kostnad_sek = 0,
           orsak = 'stoppad_fore_start:byggare'
     where id = k.id;
    perform set_config('zeus.moln_korning_fn', '', true);
    insert into agent_events (task_id, event_type, data)
    values (k.task_id, 'moln_stoppad_fore_start', jsonb_build_object('korning_id', k.id, 'orsak', 'byggare'));
    return null;
  end if;
  -- 226: 211:s leverantörsspärr prövas igen vid starten, eftersom ägaren kan ha bytt val sedan urvalet. Har ett
  -- syskon som bygger, granskas eller körs samma leverantör (bygg_leverantor eller ägarval) avbryts körningen.
  if k.status = 'begard' and o.status = 'planerad' and exists (
       select 1 from zeus_byggorder a
         left join zeus_moln_korningar ak on ak.byggorder_id = a.id and ak.status in ('begard', 'startad') and ak.id <> k.id
         left join lateral (select g ->> 'leverantor' as leverantor
                              from zeus_byggorder_agarval(a.id) g where g ->> 'modell' is not null) ga on true
        where a.project_id = o.project_id and a.id <> o.id
          and (a.status in ('byggs', 'granskas') or ak.id is not null)
          and zeus_byggorder_byggare(o.id) ->> 'leverantor' in (a.bygg_leverantor, ga.leverantor)) then
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar
       set status = 'avbruten', klar_at = now(), sekunder = 0, ore_per_minut = 0, kostnad_sek = 0,
           orsak = 'stoppad_fore_start:leverantor'
     where id = k.id;
    perform set_config('zeus.moln_korning_fn', '', true);
    insert into agent_events (task_id, event_type, data)
    values (k.task_id, 'moln_stoppad_fore_start', jsonb_build_object('korning_id', k.id, 'orsak', 'leverantor'));
    return null;
  end if;
  -- 240: ett importerat repo prövas igen vid starten (importen verifierad, Proceed, delen spårar till gapet). Har något
  -- ändrats sedan urvalet avbryts körningen innan något byggs.
  if k.status = 'begard' and o.status = 'planerad'
     and exists (select 1 from zeus_projekt_infra x where x.project_id = o.project_id and x.importerad)
     and zeus_import_bygg_hinder(o.id) is not null then
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar
       set status = 'avbruten', klar_at = now(), sekunder = 0, ore_per_minut = 0, kostnad_sek = 0,
           orsak = 'stoppad_fore_start:import'
     where id = k.id;
    perform set_config('zeus.moln_korning_fn', '', true);
    insert into agent_events (task_id, event_type, data)
    values (k.task_id, 'moln_stoppad_fore_start', jsonb_build_object('korning_id', k.id, 'orsak', 'import',
                                                                     'hinder', zeus_import_bygg_hinder(o.id)));
    return null;
  end if;
  v_task := zeus_moln_start(p_korning, p_github_run_id);
  if v_task is null then
    return null;
  end if;
  if o.status = 'planerad' then
    perform zeus_byggorder_starta(o.id, v_task);  -- 226: skriver in ägarens val som byggare och granskare
    update agent_tasks set status = 'running', claimed_by = v_moln, claimed_at = now(), started_at = now()
     where id = v_task and status = 'pending';
    if not found then
      raise exception 'zeus_spärr: orderns uppdrag väntar inte';
    end if;
    insert into agent_events (task_id, worker_id, event_type, data)
    values (v_task, v_moln, 'byggorder_startad', jsonb_build_object('order', o.id, 'korning_id', k.id));
    select * into o from zeus_byggorder where id = o.id;
  elsif o.status <> 'byggs' or o.task_id is distinct from v_task then
    raise exception 'zeus_spärr: ordern är %', o.status;
  end if;
  select * into i from zeus_projekt_infra where project_id = o.project_id;
  return jsonb_build_object(
    'korning_id', k.id, 'task_id', v_task, 'order_id', o.id, 'project_id', o.project_id,
    'slug', i.slug, 'repo', i.repo, 'del_nr', o.del_nr, 'forsok', o.forsok, 'titel', o.titel,
    'mal', zeus_byggorder_mal(o.id), 'klart_nar', to_jsonb(o.klart_nar), 'sokvagar', to_jsonb(o.sokvagar),
    'budget_sek', o.budget_sek, 'klass', o.klass,
    'bygg', jsonb_build_object('leverantor', o.bygg_leverantor, 'modell', o.bygg_modell),
    'granskare', jsonb_build_object('leverantor', o.granskare_leverantor, 'modell', o.granskare_modell))
    -- 240: ett importerat repo får sitt sammanhang (cloud/projektpr.py bygger då på importens väg)
    || case when coalesce(i.importerad, false)
            then jsonb_build_object('importerad', true, 'import', zeus_import_byggkontext(o.id))
            else '{}'::jsonb end;
end $$;
revoke all on function zeus_moln_bygge_start(uuid, bigint) from public, anon, authenticated;
grant execute on function zeus_moln_bygge_start(uuid, bigint) to service_role;

-- ================================================================ 6. ingen automatisk merge

-- En order i ett importerat repo blir godkänd bara genom ägarens Ja på mergefrågan (zeus_importbygge_svar).
create or replace function zeus_byggorder_import_guard()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.status = 'godkand' and old.status is distinct from 'godkand'
     and coalesce(current_setting('zeus.importbygge_ja_fn', true), '') <> '1'
     and exists (select 1 from zeus_projekt_infra i where i.project_id = new.project_id and i.importerad) then
    raise exception 'zeus_spärr: en order i ett importerat repo godkänns bara när ägaren har mergat PR:en (240)';
  end if;
  return new;
end $$;
revoke all on function zeus_byggorder_import_guard() from public, anon, authenticated, service_role;
drop trigger if exists zeus_byggorder_import_guard on zeus_byggorder;
create trigger zeus_byggorder_import_guard before update of status on zeus_byggorder
  for each row execute function zeus_byggorder_import_guard();

-- Granskarens ja i ett importerat repo: ordern står kvar som granskas och ägaren får frågan om merge. Databasen prövar
-- själv PR:ens ändrade filer mot projektets skyddade sökvägar; en träff står i frågan och mergas aldrig automatiskt.
create or replace function zeus_import_granskad(p_order uuid, p_pr int, p_head text, p_ci text, p_filer text[],
                                                p_motivering text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  imp zeus_projekt_import;
  v_motiv text := btrim(regexp_replace(coalesce(p_motivering, ''), '\s+', ' ', 'g'));
  v_policy text := coalesce(zeus_installning('importbygge.merge') #>> '{}', 'agaren');
  v_skyddade text[];
  v_forsta boolean;
  v_lank text;
  v_fraga uuid;
  v_namn text;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus granskning lämnar en PR i ett importerat repo till ägaren';
  end if;
  if p_pr is null or p_pr <= 0 or p_head is null or p_head !~ '^[0-9a-f]{40}$' then
    raise exception 'zeus_spärr: PR-nummer och head (40 tecken hex) ska anges';
  end if;
  if p_ci is null or p_ci not in ('gron', 'ingen') then
    raise exception 'zeus_spärr: CI ska vara gron eller ingen (röd CI underkänns i granskningen)';
  end if;
  if p_filer is null or cardinality(p_filer) not between 1 and 2000
     or exists (select 1 from unnest(p_filer) f where f is null or length(f) not between 1 and 400) then
    raise exception 'zeus_spärr: de ändrade filerna ska anges';
  end if;
  if length(v_motiv) not between 10 and 2000 then
    raise exception 'zeus_spärr: motivera granskningen (10–2000 tecken)';
  end if;
  -- 240: bara ägaren mergar i första versionen. Ett annat värde (en senare migration) godtas inte här.
  if v_policy <> 'agaren' then
    raise exception 'zeus_spärr: okänd mergepolicy för importerade repon: %', v_policy;
  end if;
  select * into o from zeus_byggorder where id = p_order for update;
  if o.id is null or o.status <> 'granskas' then
    raise exception 'zeus_spärr: ordern granskas inte';
  end if;
  select * into imp from zeus_projekt_import where project_id = o.project_id;
  if imp.project_id is null or not exists (select 1 from zeus_projekt_infra i where i.project_id = o.project_id
                                             and i.importerad and lower(i.repo) = lower(imp.repo)) then
    raise exception 'zeus_spärr: ordern hör inte till ett importerat repo';
  end if;
  if exists (select 1 from zeus_importbygge_pr s join zeus_agarbeslut a on a.id = s.agarbeslut_id
              where s.order_id = o.id and a.status in ('vantar', 'ja')) then
    raise exception 'zeus_spärr: ordern har redan en öppen fråga om merge';
  end if;
  select coalesce(array_agg(distinct f || ' (skyddat: ' || x || ')'), '{}') into v_skyddade
    from unnest(p_filer) f, unnest(imp.skyddade_sokvagar) x
   where zeus_sokvag_skyddad(f, x);
  -- BK-B första gången per projekt: ingen tidigare mergefråga i projektet har fått ägarens ja.
  v_forsta := not exists (select 1 from zeus_importbygge_pr s join zeus_agarbeslut a on a.id = s.agarbeslut_id
                           where s.project_id = o.project_id and a.svar = 'ja');
  v_lank := 'https://github.com/' || imp.repo || '/pull/' || p_pr;
  select name into v_namn from board_projects where id = o.project_id;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder
     set pr_nummer = p_pr, head_sha = p_head, uppdaterad_at = now(),
         utfall = left('Granskaren godkände PR #' || p_pr || ' i ' || imp.repo || ', väntar på ägarens merge. ' || v_motiv, 2000)
   where id = o.id;
  perform set_config('zeus.byggorder_fn', '', true);
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet,
                               rekommendation, risk, alternativ, bunt)
  values ('ovrigt',
    left(case when v_forsta then 'Första merge i ' else 'Merga i ' end || imp.repo || ': del ' || o.del_nr || ', ' || o.titel, 200),
    left('Zeus har byggt del ' || o.del_nr || ' (' || o.titel || ') i ' || coalesce(v_namn, 'projektet') || ' som PR #' || p_pr
         || ' i ' || imp.repo || ': ' || v_lank || ' (granskad head ' || left(p_head, 7) || '). '
         || case when p_ci = 'gron' then 'Projektets CI är grön. '
                 else 'Projektet har ingen CI som kördes på PR:en (ingen CI): det räknas inte som grönt; läs diffen själv. ' end
         || case when cardinality(v_skyddade) > 0
                 then 'PR:en RÖR SKYDDADE SÖKVÄGAR (bara upphovspersonen ändrar dem): ' || array_to_string(v_skyddade[1:20], '; ') || '. '
                 else '' end
         || case when v_forsta then 'Det är den första PR:en som Zeus lämnar i det här repot (BK-B första gången). ' else '' end
         || case when imp.publicering_vid_merge then 'En merge kan publicera projektet (repot publicerar vid merge). ' else '' end
         || 'Zeus mergar aldrig i ett importerat repo (240). Granskaren: ' || v_motiv, 4000),
    'Du mergar PR #' || p_pr || ' i ' || imp.repo || ' själv i GitHub (Zeus mergar aldrig i ett importerat repo) och svarar Ja: delen blir godkänd med den granskade headen och nästa del planeras.',
    'PR:en mergas inte. Delen underkänns och Zeus gör en rättning med din kommentar (högst '
      || coalesce(zeus_installning('bygge.max_rattningar') #>> '{}', '2') || ' gånger), annars stoppas delen.',
    'zeus', o.project_id, 'normal',
    case when cardinality(v_skyddade) > 0 then 'Nej om ändringen i de skyddade sökvägarna inte är din egen; annars läs diffen och merga.'
         when p_ci = 'ingen' then 'Läs diffen: projektet har ingen CI som har provat den.'
         else 'Läs diffen i PR:en. Ja om ändringen gör det ordern säger; CI och granskaren har godkänt den.' end,
    left('Ändringen går in i ' || imp.repo || ', ett befintligt projekt som Zeus bygger vidare på.'
         || case when cardinality(v_skyddade) > 0 then ' Den rör skyddade sökvägar.' else '' end
         || case when p_ci = 'ingen' then ' Ingen CI har provat den.' else '' end, 500),
    jsonb_build_array('Ja: jag har mergat PR:en', 'Nej: underkänn och låt Zeus rätta'),
    case when v_forsta then 'import_merge_forsta' else 'import_merge' end)
  returning id into v_fraga;
  if v_fraga is null then
    raise exception 'zeus_spärr: frågan om merge nådde inte beslutskön';
  end if;
  perform set_config('zeus.importbygge_fn', '1', true);
  insert into zeus_importbygge_pr (order_id, project_id, agarbeslut_id, repo, pr_nummer, head_sha, ci, filer, skyddade, forsta)
  values (o.id, o.project_id, v_fraga, imp.repo, p_pr, p_head, p_ci, p_filer, v_skyddade, v_forsta);
  perform set_config('zeus.importbygge_fn', '', true);
  insert into agent_events (event_type, data)
  values ('importbygge_granskad', jsonb_build_object('order', o.id, 'project_id', o.project_id, 'pr', p_pr, 'repo', imp.repo,
                                                     'ci', p_ci, 'skyddade', cardinality(v_skyddade), 'forsta', v_forsta));
  return jsonb_build_object('status', 'granskas', 'fraga', v_fraga, 'pr_nummer', p_pr, 'forsta', v_forsta,
                            'skyddade', to_jsonb(v_skyddade), 'ci', p_ci);
end $$;
revoke all on function zeus_import_granskad(uuid, int, text, text, text[], text) from public, anon, authenticated;
grant execute on function zeus_import_granskad(uuid, int, text, text, text[], text) to service_role;

-- Beslutskön (253): frågorna känns igen på bunten. Den första mergen per projekt är ett affärsbeslut (BK-B), de
-- följande en ägaråtgärd. Båda verkställs av zeus_importbygge_svar på ägarens svar.
insert into zeus_beslut_regel (prioritet, fragat_av, typ, kategori, bunt, falt, monster, klass, ny_kategori, arende_klass,
                               ansvarig, nasta_atgard, motivering) values
  (48, 'zeus', 'ovrigt', null, 'import_merge_forsta', 'alla', null, 'affar', 'import_forsta_merge', null, 'agaren', null,
   'Den första PR:en som Zeus lämnar i ett importerat repo (240) är BK-B första gången: ägaren mergar själv och svarar; zeus_importbygge_svar verkställer svaret.'),
  (49, 'zeus', 'ovrigt', null, 'import_merge', 'alla', null, 'agaratgard', 'merge_agarens_ja', null, 'agaren', null,
   'En PR i ett importerat repo (240) mergas aldrig av Zeus i första versionen: ägaren mergar själv och svarar; zeus_importbygge_svar verkställer svaret.')
on conflict (prioritet) do update
  set fragat_av = excluded.fragat_av, typ = excluded.typ, kategori = excluded.kategori, bunt = excluded.bunt,
      falt = excluded.falt, monster = excluded.monster, klass = excluded.klass, ny_kategori = excluded.ny_kategori,
      arende_klass = excluded.arende_klass, ansvarig = excluded.ansvarig, nasta_atgard = excluded.nasta_atgard,
      motivering = excluded.motivering, aktiv = true;

-- Ägarens svar: Ja (han har mergat) godkänner delen med den granskade headen och planerar nästa del; Nej underkänner
-- delen och ger en rättning som 185:s granskning (högst bygge.max_rattningar, sedan stoppad).
create or replace function zeus_importbygge_svar()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  s zeus_importbygge_pr;
  o zeus_byggorder;
  v_max int := coalesce((zeus_installning('bygge.max_rattningar') #>> '{}')::int, 2);
  v_motiv text;
  v_res text;
  v_nasta uuid;
begin
  -- Ägarens riktiga session (PostgREST), som 237:s zeus_baslinje_svar: falska claims i direkt SQL nekas.
  if not zeus_agarens_session() then
    raise exception 'zeus_spärr: bara ägaren svarar på en merge i ett importerat repo, i Kommandobryggan (240)';
  end if;
  select * into s from zeus_importbygge_pr where agarbeslut_id = new.id;
  if s.id is null then
    return null;
  end if;
  -- Budgetlåset för projektet före orderns rad, som 229 och 251 (planen före ordern): en rättning och nästa del
  -- prövas mot återstoden utan att en samtidig höjning kan överboka planen.
  perform zeus_byggorder_budget_las(s.order_id);
  select * into o from zeus_byggorder where id = s.order_id for update;
  if o.id is null or o.status <> 'granskas' then
    update zeus_agarbeslut set status = 'inaktuell', verkstalld_at = now(),
           resultat = 'Delen granskas inte längre, så svaret ändrade ingenting.' where id = new.id;
    return null;
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  if new.status = 'ja' then
    perform set_config('zeus.importbygge_ja_fn', '1', true);
    update zeus_byggorder
       set status = 'godkand', pr_nummer = s.pr_nummer, head_sha = s.head_sha, uppdaterad_at = now(),
           utfall = left('Ägaren mergade PR #' || s.pr_nummer || ' i ' || s.repo || ' (granskad head ' || left(s.head_sha, 7)
                         || ', ' || case when s.ci = 'gron' then 'CI grön' else 'ingen CI' end || '). ' || coalesce(o.utfall, ''), 2000)
     where id = o.id;
    perform set_config('zeus.importbygge_ja_fn', '', true);
    v_res := 'Delen är godkänd med den granskade headen ' || left(s.head_sha, 7) || '; nästa del planeras.';
  else
    v_motiv := left('Ägaren sa nej till merge av PR #' || s.pr_nummer || ' i ' || s.repo || coalesce(': ' || new.kommentar, '.'), 2000);
    update zeus_byggorder set status = 'underkand', utfall = v_motiv, uppdaterad_at = now() where id = o.id;
    if o.forsok < v_max and o.budget_sek <= zeus_byggplan_kvar(o.project_id) then
      insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, foregaende, titel, mal, klart_nar,
                                  sokvagar, budget_sek)
      values (o.plan_id, o.project_id, o.del_nr, o.forsok + 1, o.id, o.titel,
              left(o.mal || E'\n\nRättning ' || (o.forsok + 1) || ' av ' || v_max || '. ' || v_motiv, 4000),
              o.klart_nar, o.sokvagar, o.budget_sek);
      v_res := 'Delen är underkänd; Zeus gör en rättning med din kommentar.';
    else
      update zeus_byggorder set status = 'stoppad', uppdaterad_at = now() where id = o.id;
      v_res := 'Delen är underkänd och stoppad (inga rättningar kvar).';
    end if;
  end if;
  perform set_config('zeus.byggorder_fn', '', true);
  update zeus_agarbeslut set status = 'verkstalld', verkstalld_at = now(), resultat = v_res where id = new.id;
  if new.status = 'ja' then
    v_nasta := zeus_byggorder_nasta(o.project_id);
  end if;
  insert into agent_events (event_type, data)
  values ('importbygge_svar', jsonb_build_object('order', o.id, 'project_id', o.project_id, 'svar', new.status,
                                                 'pr', s.pr_nummer, 'nasta_order', v_nasta));
  return null;
end $$;
revoke all on function zeus_importbygge_svar() from public, anon, authenticated, service_role;
drop trigger if exists zeus_importbygge_svar on zeus_agarbeslut;
create trigger zeus_importbygge_svar after update of status on zeus_agarbeslut
  for each row when (new.bunt in ('import_merge', 'import_merge_forsta') and old.status = 'vantar'
                     and new.status in ('ja', 'nej'))
  execute function zeus_importbygge_svar();

-- ================================================================ 7. återställningen (237:s, kopierad i sin helhet)

-- Tillägget (märkt 240): ett importerat repo återställs fortfarande aldrig automatiskt; hindret säger hur det görs i
-- stället (en revert-PR som ägaren mergar). Övrigt oförändrat.
create or replace function zeus_aterstall_kontroll(p_projekt uuid, p_typ text, p_mal text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  pl zeus_byggplaner;
  nu zeus_byggplaner;
  s zeus_sjalvandring;
  a zeus_autonomi;
  v_repo text;
  v_hinder text;
  v_kand jsonb;
  v_typ text;
  v_summa numeric;
  v_kvar numeric;
begin
  if not exists (select 1 from board_projects where id = p_projekt) then
    raise exception 'zeus_spärr: projektet finns inte';
  end if;
  if p_typ = 'kod' then
    select coalesce(jsonb_agg(jsonb_build_object('verifierad_sha', x.verifierad_sha, 'order_id', x.id, 'del_nr', x.del_nr,
                                                 'titel', left(x.titel, 200), 'pr_nummer', x.pr_nummer, 'godkand_at', x.uppdaterad_at)
                              order by x.uppdaterad_at desc), '[]'::jsonb)
      into v_kand
      from (select * from zeus_byggorder where project_id = p_projekt and status = 'godkand' and verifierad_sha is not null
             order by uppdaterad_at desc limit 20) x;
    select * into o from zeus_byggorder
     where project_id = p_projekt and status = 'godkand' and verifierad_sha is not null and verifierad_sha = p_mal
     order by uppdaterad_at desc limit 1;
    select i.repo into v_repo from zeus_projekt_infra i
     where i.project_id = p_projekt and i.status = 'klar' and not i.importerad  -- 237: ett importerat repo återställs först med 240
       and i.repo <> 'Carneteg/zeus-produkter'
       and zeus_projekt_repo_giltigt(i.repo, i.slug);
    v_hinder := case
      when coalesce(p_mal, '') !~ '^[0-9a-f]{40}$' then 'målet är inte en sha med 40 tecken'
      when o.id is null then 'målet är inte en verifierad sha för en godkänd del i projektet'
      -- 240: ett importerat repo återställs aldrig automatiskt; det blir en revert-PR som ägaren mergar.
      when exists (select 1 from zeus_projekt_infra x where x.project_id = p_projekt and x.importerad)
        then 'ett importerat repo återställs aldrig automatiskt (240): återställningen blir en revert-PR, en byggorder som ägaren mergar'
      when v_repo is null then 'projektet har inget eget repo som är klart'
      when exists (select 1 from zeus_kod_aterstallningar k where k.project_id = p_projekt and k.status in ('begard', 'pagar'))
        then 'en återställning av koden pågår redan'
    end;
    return jsonb_build_object('typ', 'kod', 'giltig', v_hinder is null, 'hinder', v_hinder, 'mal', p_mal,
      'fran', jsonb_build_object('senast_verifierad', v_kand -> 0),
      'till', case when o.id is null then null else jsonb_build_object(
                'typ', 'kod', 'mal_sha', o.verifierad_sha, 'order_id', o.id, 'del_nr', o.del_nr, 'titel', left(o.titel, 200),
                'pr_nummer', o.pr_nummer, 'repo', v_repo,
                'sa_gors', 'Molnet skapar en gren från main, tar målets träd i en ny commit och öppnar en PR. Aldrig force-push, aldrig direkt mot main.') end,
      'kandidater', v_kand, '_order', o.id, '_repo', v_repo);
  elsif p_typ = 'plan' then
    select coalesce(jsonb_agg(jsonb_build_object('plan_id', x.id, 'version', x.version, 'delar', jsonb_array_length(x.delar),
                                                 'total_sek', x.total_sek, 'beslutad_at', x.beslutad_at) order by x.version desc), '[]'::jsonb)
      into v_kand
      from (select * from zeus_byggplaner where project_id = p_projekt and status = 'ersatt' order by version desc limit 20) x;
    if coalesce(p_mal, '') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
      select * into pl from zeus_byggplaner where id = p_mal::uuid and project_id = p_projekt;
    end if;
    select * into nu from zeus_byggplaner where project_id = p_projekt and status = 'godkand';
    v_kvar := zeus_byggplan_kvar(p_projekt);
    if pl.id is not null then
      begin
        v_summa := zeus_byggplan_kontroll(pl.delar);
      exception when others then
        v_hinder := 'den ersatta planen klarar inte dagens kontroll: ' || left(sqlerrm, 200);
      end;
    end if;
    v_hinder := coalesce(v_hinder, case
      when pl.id is null then 'målet är inte en plan i projektet'
      when pl.status <> 'ersatt' then 'bara en ersatt plan kan återaktiveras (planen är ' || pl.status || ')'
      when v_summa > v_kvar then 'planen kostar ' || v_summa || ' kr men bara ' || round(v_kvar, 2) || ' kr återstår av byggbudgeten'
      -- 240: den verkliga byggbudgeten (mandatet och ägarens godkända höjningar, zeus_projekt_bygg_budget), inte bara
      -- mandatets belopp.
      when coalesce(zeus_projekt_bygg_budget(p_projekt), 0) <= 0 then 'projektet saknar byggbudget'
    end);
    return jsonb_build_object('typ', 'plan', 'giltig', v_hinder is null, 'hinder', v_hinder, 'mal', p_mal,
      'fran', case when nu.id is null then null else jsonb_build_object('plan_id', nu.id, 'version', nu.version,
                                                                        'delar', jsonb_array_length(nu.delar), 'total_sek', nu.total_sek) end,
      'till', case when pl.id is null then null else jsonb_build_object(
                'typ', 'plan', 'fran_plan_id', pl.id, 'fran_version', pl.version,
                'ny_version', (select coalesce(max(version), 0) + 1 from zeus_byggplaner where project_id = p_projekt),
                'delar', jsonb_array_length(pl.delar), 'total_sek', coalesce(v_summa, pl.total_sek), 'kvar_sek', round(v_kvar, 2),
                'sa_gors', 'Planen blir ett nytt förslag med samma delar; de gamla raderna ändras inte. Ägarens ja krävs som för andra planer.') end,
      'kandidater', v_kand);
  elsif p_typ = 'autonomi' then
    v_typ := coalesce(nullif(p_mal, ''), 'bygg');
    if v_typ !~ '^[a-z_-]{2,40}$' then
      return jsonb_build_object('typ', 'autonomi', 'giltig', false, 'hinder', 'okänd uppgiftstyp', 'mal', p_mal,
                                'fran', null, 'till', null, 'kandidater', '[]'::jsonb);
    end if;
    select coalesce(jsonb_agg(jsonb_build_object('sjalvandring', x.id, 'fran', x.fran, 'till', x.till, 'skapad_at', x.skapad_at,
                                                 'motivering', left(x.motivering, 300)) order by x.id desc), '[]'::jsonb)
      into v_kand
      from (select * from zeus_sjalvandring where vad = 'autonomi' and project_id = p_projekt and nyckel = v_typ
               and angrad_at is null order by id desc limit 20) x;
    select * into s from zeus_sjalvandring where vad = 'autonomi' and project_id = p_projekt and nyckel = v_typ
       and angrad_at is null order by id desc limit 1;
    select * into a from zeus_autonomi where project_id = p_projekt and uppgiftstyp = v_typ;
    v_hinder := case
      when s.id is null then 'Zeus har inte ändrat nivån; den är ägarens eller standarden'
      when a.andrad_av = 'agaren' and a.andrad_at > s.skapad_at then 'ägaren har satt nivån efter Zeus senaste ändring'
      when s.fran is null or s.fran not in ('A', 'B', 'C') then 'självändringen saknar en tidigare nivå'
    end;
    return jsonb_build_object('typ', 'autonomi', 'giltig', v_hinder is null, 'hinder', v_hinder, 'mal', v_typ,
      'fran', jsonb_build_object('niva', zeus_autonomi_niva(p_projekt, v_typ), 'last', coalesce(a.last, false)),
      'till', case when s.id is null then null else jsonb_build_object('typ', 'autonomi', 'uppgiftstyp', v_typ, 'niva', s.fran,
                'sjalvandring', s.id, 'zeus_andrade', s.fran || ' → ' || s.till,
                'sa_gors', 'Zeus självändring ångras (zeus_sjalvandring_angra); nivån blir den som gällde före.') end,
      'kandidater', v_kand, '_sjalvandring', s.id);
  end if;
  raise exception 'zeus_spärr: typen är kod, plan eller autonomi';
end $$;
revoke all on function zeus_aterstall_kontroll(uuid, text, text) from public, anon, authenticated, service_role;

-- ================================================================ 8. självtest

-- Ägarens riktiga session (session_user authenticator, som PostgREST) kan bara provas utifrån:
-- tests/db/importbygge_agare_240.sql kör självtestet så, och tests/db/importbygge_mutation_240.sql gör mutationsproven.
-- I direkt SQL (natten, selftest.sh) provas att planen nekas före Proceed och att falska ägarclaims nekas; övriga prov
-- markeras som provade med ägarens session.
create or replace function zeus_selftest_importbygge_240()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  svc text := '{"role":"service_role"}';
  v_agare boolean := session_user::text = 'authenticator';
  namn text[] := array['före Proceed väljs ingen order', 'efter Proceed väljs ordern', 'importen måste vara verifierad',
    'planen spårar till baslinjen och gapet', 'skyddade sökvägar nekas, och en träff i PR:en blir ägarens fråga',
    'ingen automatisk merge: granskarens ja blir ägarens fråga', 'första merge per projekt är BK-B, sedan ägaråtgärd',
    'ägarens ja godkänner delen, nej ger en rättning', 'återställning av kod i ett importerat repo blir en revert-PR',
    'projektorganisationens fall är oförändrat', 'bygget får importens sammanhang',
    'bara molnet granskar och bara ägaren svarar', 'mergepolicyn är ägaren (kan släppas senare)',
    'en ersatt plan återaktiveras med budget från ägarens höjningar', 'en målprofil utan baslinje bygger inte'];
  m text[] := array_fill(null::text, array[15]);
  steg int := 1;
  r jsonb; s jsonb; j jsonb; pm uuid; an uuid; pl uuid; o uuid; o2 uuid; q uuid; q2 uuid; e text; h text;
  v_framtid jsonb; v_gap jsonb; delar jsonb; v_org jsonb; v_slug text; ph uuid; v_ide uuid; v_plan uuid;
begin
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = 'false'::jsonb where nyckel in ('nodstopp', 'exekverare.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true'::jsonb where nyckel = 'bygge.molnet';
    update zeus_installningar set varde = '100000'::jsonb where nyckel = 'budget.manadstak_totalt_sek';
    update zeus_installningar set varde = '20'::jsonb where nyckel = 'bygge.max_parallel_globalt';
    update zeus_installningar set varde = '8'::jsonb where nyckel = 'bygge.max_parallel_per_project';
    update zeus_projekt_infra set retry_at = now() + interval '1 day' where status <> 'klar';

    -- 13. mergepolicyn: bara "agaren", och inget annat värde godtas
    steg := 13;
    if (select monster from zeus_installningar where nyckel = 'importbygge.merge') is distinct from '^agaren$'
       or (zeus_installning('importbygge.merge') #>> '{}') is distinct from 'agaren' then
      m[13] := 'inställningen importbygge.merge är inte agaren med mönstret ^agaren$';
    end if;
    begin
      update zeus_installningar set varde = '"zeus"'::jsonb where nyckel = 'importbygge.merge';
      m[13] := coalesce(m[13], 'mergepolicyn kunde sättas till zeus');
    exception when others then
      if sqlerrm not like 'zeus_spärr:%' then m[13] := coalesce(m[13], sqlerrm); end if;
    end;

    -- Importen (ägarens session, eller i direkt SQL driftmarkören som en migration i drift) och verifieringen.
    steg := 1;
    if v_agare then
      perform zeus_testhjalp_projekt_nycklar();
      perform set_config('request.jwt.claims', agare, true);
    else
      perform set_config('zeus.drift_ja', 'selftest 240 (rullas tillbaka)', true);
    end if;
    r := zeus_projekt_importera(jsonb_build_object('namn', 'Mingle självtest 240', 'repo', 'Carneteg/Mingle-selftest240',
      'mandat', 'Bygg vidare på den befintliga appen. Allt som rör riktiga användare är BK-B.',
      'motivering', 'Prov för 240: bygg vidare i ett importerat repo.',
      'las_forst', jsonb_build_array('AGENTS.md', 'docs/STATUS.md'),
      'skyddade_sokvagar', jsonb_build_array('supabase/migrations/', 'eas.json')));
    pm := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.drift_ja', '', true);
    update zeus_projekt_infra set status = 'klar', repo_id = '424240', repo_sha = repeat('a', 40), retry_at = now() + interval '1 day'
     where project_id = pm;
    select slug into v_slug from zeus_projekt_infra where project_id = pm;
    delar := jsonb_build_array(
      jsonb_build_object('nr', 1, 'titel', 'Mätning', 'mal', 'Mät aktiva användare i den befintliga appen.',
        'klart_nar', jsonb_build_array('CI är grön'), 'sokvagar', jsonb_build_array('src/*', 'tests/*'), 'uppskattad_sek', 5,
        'klass', 'koda-liten', 'gap_steg', 1),
      jsonb_build_object('nr', 2, 'titel', 'Rapport', 'mal', 'Visa veckoaktiva på den befintliga adminsidan.',
        'klart_nar', jsonb_build_array('CI är grön'), 'sokvagar', jsonb_build_array('src/admin/*'), 'uppskattad_sek', 5,
        'klass', 'koda-liten', 'gap_steg', 1));
    -- 1 (del). före Proceed: ingen plan, alltså ingen order
    begin
      perform zeus_byggplan_foresla(pm, delar, '[BASELINE x] Prov.', null);
      m[1] := 'en byggplan godtogs före Proceed';
    exception when others then
      if sqlerrm not like 'zeus_spärr:%' then m[1] := sqlerrm; end if;
    end;
    if exists (select 1 from zeus_byggorder where project_id = pm) then
      m[1] := coalesce(m[1], 'en order skapades före Proceed');
    end if;

    -- 12 (del). bara molnet granskar: ingen API-roll utom service_role kör zeus_import_granskad
    steg := 12;
    if has_function_privilege('authenticated', 'zeus_import_granskad(uuid,int,text,text,text[],text)', 'execute')
       or has_function_privilege('anon', 'zeus_import_granskad(uuid,int,text,text,text[],text)', 'execute')
       or not has_function_privilege('service_role', 'zeus_import_granskad(uuid,int,text,text,text[],text)', 'execute')
       or has_function_privilege('service_role', 'zeus_import_bygg_hinder(uuid)', 'execute')
       or has_function_privilege('authenticated', 'zeus_import_byggkontext(uuid)', 'execute')
       or has_table_privilege('authenticated', 'zeus_importbygge_pr', 'insert')
       or has_table_privilege('service_role', 'zeus_importbygge_pr', 'insert') then
      m[12] := 'fel rättigheter för 240:s funktioner eller tabell';
    end if;
    perform set_config('request.jwt.claims', agare, true);
    begin
      perform zeus_import_granskad(gen_random_uuid(), 1, repeat('a', 40), 'gron', array['x'], 'Falska claims i prov.');
      m[12] := coalesce(m[12], 'en inloggad (inte molnet) kunde lämna en granskad PR');
    exception when others then
      if sqlerrm not like 'zeus_spärr: bara Zeus granskning%' then m[12] := coalesce(m[12], sqlerrm); end if;
    end;
    perform set_config('request.jwt.claims', '', true);

    -- 14. återaktivering av en ersatt plan: mandatet ger 0 kr och en godkänd höjning ger budgeten (Qodo #626)
    steg := 14;
    insert into board_projects (name, thesis, status, phase, next_action)
    values ('Höjning självtest 240', 'Prov för 240: budget bara från en höjning.', 'pausad', 'Bygge', 'Prov för 240.')
    returning id into ph;
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values ((select id from zeus_workspaces where slug = 'zeus'), 'Höjning självtest 240', '{"problem": "Prov för 240."}'::jsonb,
            'import', 'godkand', ph)
    returning id into v_ide;
    insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek, budget_verktyg_sek,
                                    budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
    values (ph, v_ide, null, null, 0, 0, 0, 0, '{}'::text[], 'Prov för 240: mandatet ger ingen byggbudget.', 'import');
    perform set_config('zeus.ide_fn', '', true);
    insert into zeus_projekt_budgethojningar (project_id, belopp_sek, motivering) values (ph, 100, 'Prov för 240.');
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at)
    values (ph, 1, delar - 1, 5, repeat('e', 64), 'ersatt', 'Prov för 240: en ersatt plan.', now())
    returning id into v_plan;
    perform set_config('zeus.byggorder_fn', '', true);
    j := zeus_aterstall_kontroll(ph, 'plan', v_plan::text);
    if zeus_projekt_bygg_budget(ph) is distinct from 100 or (j ->> 'giltig')::boolean is not true then
      m[14] := 'en ersatt plan med budget från en höjning återaktiveras inte: ' || coalesce(j ->> 'hinder', left(j::text, 200));
    end if;
    steg := 1;

    if not v_agare then
      -- Falska ägarclaims i direkt SQL sätter ingen målprofil.
      perform set_config('request.jwt.claims', agare, true);
      begin
        perform zeus_malprofil_satt(pm, '{}'::jsonb, '[]'::jsonb);
        m[12] := coalesce(m[12], 'falska ägarclaims i direkt SQL kunde sätta målprofilen');
      exception when others then
        if sqlerrm is distinct from 'zeus_spärr: bara ägaren sätter projektets målprofil' then m[12] := coalesce(m[12], sqlerrm); end if;
      end;
      perform set_config('request.jwt.claims', '', true);
    else
      -- Baslinjen (en lämnad rapport med ett filcitat) och ägarens Proceed: målprofilen.
      steg := 2;
      v_framtid := jsonb_build_object('intaktsmodell', jsonb_build_object('vem_betalar', 'Lokala arrangörer',
        'for_vad', 'Synlighet för evenemang', 'pris_ungefar', '200 kr per evenemang'), 'intakt_3m_sek', 0, 'intakt_12m_sek', 5000,
        'malkund', 'Unga vuxna i Stockholm', 'aldrig', jsonb_build_array('En betalvägg för användarna'),
        'karaktar', 'Gratis app; intäkten får aldrig bryta löftet.');
      v_gap := jsonb_build_array(
        jsonb_build_object('nr', 1, 'steg', 'Mät aktiva användare i piloten', 'flyttar', 'validering', 'utfall', 'Veckoaktiva', 'klass', 'A'),
        jsonb_build_object('nr', 2, 'steg', 'Intervjua fem arrangörer', 'flyttar', 'validering', 'utfall', 'Betalningsvilja', 'klass', 'B'),
        jsonb_build_object('nr', 3, 'steg', 'Första betalda synlighet', 'flyttar', 'intakt', 'utfall', 'Första kronan', 'klass', 'B'));
      perform set_config('zeus.forstaelse_fn', '1', true);
      insert into zeus_projektanalys (project_id, version, omgang, mall_version, kalla, status, rapport, framtid, gap, intakt_db, citat)
      values (pm, 1, 0, 1, 'agare_import', 'godkand',
              jsonb_build_object('primart_syfte', jsonb_build_object('text', 'Mingle är en gratis app i pilot.',
                'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'docs/STATUS.md', 'citat', 'Pilot is live with real users in Stockholm')))),
              v_framtid, v_gap, '{}'::jsonb, 0)
      returning id into an;
      perform set_config('zeus.forstaelse_fn', '', true);
      perform set_config('request.jwt.claims', agare, true);
      perform zeus_malprofil_satt(pm, v_framtid, v_gap);
      perform set_config('request.jwt.claims', '', true);
      r := zeus_byggplan_foresla(pm, delar, '[BASELINE ' || an || '] Första skivan av gapet.', null);
      pl := (r ->> 'plan_id')::uuid;
      perform set_config('request.jwt.claims', agare, true);
      s := zeus_byggplan_godkann(pl, r ->> 'sha256');
      perform set_config('request.jwt.claims', '', true);
      o := (s ->> 'forsta_order')::uuid;
      if o is null then
        raise exception 'planen gav ingen första order: %', s;
      end if;
      if not exists (select 1 from zeus_byggorder where id = o and bygg_leverantor is not null) then
        select x.provider || '|' || x.model into e from zeus_routing x join zeus_workspaces w on w.slug = 'projekt'
         where x.klass = 'koda-liten' and x.provider = any(w.tillatna_leverantorer) and zeus_modell_anropbar(x.provider, x.model)
         order by x.ordning limit 1;
        select x.provider || '|' || x.model into h from zeus_routing x join zeus_workspaces w on w.slug = 'projekt'
         where x.klass = 'granska' and x.provider = any(w.tillatna_leverantorer) and x.provider <> split_part(e, '|', 1)
           and zeus_modell_anropbar(x.provider, x.model) order by x.ordning limit 1;
        perform zeus_byggorder_valj_modell(o, 'koda-liten', split_part(e, '|', 1), split_part(e, '|', 2),
                                           split_part(h, '|', 1), split_part(h, '|', 2), 'Selftest 240: routningens första.');
      end if;
      -- Ordern först i kön (urvalet tar den äldsta), så att provet inte beror på andra projekts ordrar i drift.
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set created_at = '2000-01-01 00:00:00+00' where id = o;
      perform set_config('zeus.byggorder_fn', '', true);

      -- 2. efter Proceed väljs ordern
      if zeus_import_bygg_hinder(o) is not null or zeus_moln_nasta_bygge() is distinct from o then
        m[2] := 'urvalet valde inte ordern (valde ' || coalesce(zeus_moln_nasta_bygge()::text, 'ingen') || '; hinder: '
                || coalesce(zeus_import_bygg_hinder(o), 'inget') || ')';
      end if;

      -- 1. utan Proceed (ingen gällande målprofil) väljs den inte
      steg := 1;
      begin
        perform set_config('zeus.forstaelse_fn', '1', true);
        update zeus_malprofil set status = 'ersatt', ersatt_at = now() where project_id = pm and status = 'gallande';
        perform set_config('zeus.forstaelse_fn', '', true);
        if zeus_import_bygg_hinder(o) is distinct from 'ägaren har inte svarat Proceed på projektets baslinje' then
          m[1] := coalesce(m[1], 'hindret utan Proceed är fel: ' || coalesce(zeus_import_bygg_hinder(o), 'inget'));
        end if;
        if zeus_moln_nasta_bygge() is not distinct from o then
          m[1] := coalesce(m[1], 'urvalet valde ordern utan Proceed');
        end if;
        raise exception 'zeus_selftest_rulla_tillbaka';
      exception when others then
        if sqlerrm <> 'zeus_selftest_rulla_tillbaka' then m[1] := coalesce(m[1], sqlerrm); end if;
      end;

      -- 3. importen måste vara verifierad (huvudgrenens commit läst med appen)
      steg := 3;
      begin
        update zeus_projekt_infra set repo_sha = null where project_id = pm;
        if zeus_import_bygg_hinder(o) is distinct from 'importen är inte verifierad: appen Zeus byggare har inte läst repot'
           or zeus_moln_nasta_bygge() is not distinct from o then
          m[3] := 'en order i ett overifierat importerat repo valdes eller fick fel hinder: ' || coalesce(zeus_import_bygg_hinder(o), 'inget');
        end if;
        raise exception 'zeus_selftest_rulla_tillbaka';
      exception when others then
        if sqlerrm <> 'zeus_selftest_rulla_tillbaka' then m[3] := coalesce(m[3], sqlerrm); end if;
      end;

      -- 4. planen spårar till gapet (gapsteget får inte vara ägarens) och till den gällande baslinjen
      steg := 4;
      begin
        perform set_config('request.jwt.claims', agare, true);
        perform zeus_malprofil_satt(pm, v_framtid, jsonb_set(jsonb_set(v_gap, '{0,typ}', '"agare"'), '{0,klass}', '"B"'));
        perform set_config('request.jwt.claims', '', true);
        if zeus_import_bygg_hinder(o) is distinct from 'delen spårar inte till ett steg i målprofilens gap (gap_steg)'
           or zeus_moln_nasta_bygge() is not distinct from o then
          m[4] := 'en del vars gapsteg är ägarens valdes eller fick fel hinder: ' || coalesce(zeus_import_bygg_hinder(o), 'inget');
        end if;
        perform set_config('zeus.forstaelse_fn', '1', true);
        insert into zeus_projektanalys (project_id, version, omgang, mall_version, kalla, status, rapport, framtid, gap, intakt_db, citat)
        values (pm, 2, 0, 1, 'agare_import', 'godkand', '{}'::jsonb, v_framtid, v_gap, '{}'::jsonb, 0);
        perform set_config('zeus.forstaelse_fn', '', true);
        perform set_config('request.jwt.claims', agare, true);
        perform zeus_malprofil_satt(pm, v_framtid, v_gap);
        perform set_config('request.jwt.claims', '', true);
        if zeus_import_bygg_hinder(o) is distinct from 'planen hänvisar inte till den gällande baslinjen'
           or zeus_moln_nasta_bygge() is not distinct from o then
          m[4] := coalesce(m[4], 'en plan med en äldre baslinje valdes eller fick fel hinder: ' || coalesce(zeus_import_bygg_hinder(o), 'inget'));
        end if;
        raise exception 'zeus_selftest_rulla_tillbaka';
      exception when others then
        if sqlerrm <> 'zeus_selftest_rulla_tillbaka' then m[4] := coalesce(m[4], sqlerrm); end if;
      end;
      perform set_config('request.jwt.claims', '', true);

      -- 15. en målprofil utan baslinje (ägaren satte den innan någon analys fanns) bygger inte (Qodo #626)
      steg := 15;
      begin
        perform set_config('zeus.forstaelse_fn', '1', true);
        update zeus_malprofil set status = 'ersatt', ersatt_at = now() where project_id = pm and status = 'gallande';
        perform set_config('request.jwt.claims', agare, true);
        insert into zeus_malprofil (project_id, version, profil, gap, intakt_3m_sek, intakt_12m_sek, analys_id, kalla)
        values (pm, (select max(version) + 1 from zeus_malprofil where project_id = pm), v_framtid, v_gap, 0, 5000, null, 'agare');
        perform set_config('request.jwt.claims', '', true);
        perform set_config('zeus.forstaelse_fn', '', true);
        if zeus_import_bygg_hinder(o) is distinct from 'den gällande målprofilen bygger inte på någon baslinje (analys)'
           or zeus_moln_nasta_bygge() is not distinct from o then
          m[15] := 'en målprofil utan baslinje valdes eller fick fel hinder: ' || coalesce(zeus_import_bygg_hinder(o), 'inget');
        end if;
        raise exception 'zeus_selftest_rulla_tillbaka';
      exception when others then
        if sqlerrm <> 'zeus_selftest_rulla_tillbaka' then m[15] := coalesce(m[15], sqlerrm); end if;
      end;
      perform set_config('request.jwt.claims', '', true);

      -- 10. projektorganisationens fall: ett importerat repo som heter projekt.github_org/<slug> (186:s grind godtar
      -- namnet) byggs bara genom importens villkor, och 186:s regel är oförändrad.
      steg := 10;
      begin
        update zeus_installningar set varde = '"zeus-projekt-prov240"'::jsonb where nyckel = 'projekt.github_org';
        update zeus_projekt_infra set repo = 'zeus-projekt-prov240/' || v_slug where project_id = pm;
        if not zeus_projekt_repo_giltigt('zeus-projekt-prov240/' || v_slug, v_slug)
           or zeus_projekt_repo_giltigt('Carneteg/Mingle-selftest240', v_slug) then
          m[10] := '186:s zeus_projekt_repo_giltigt ändrades';
        end if;
        if zeus_import_bygg_hinder(o) is distinct from 'projektets repo är inte det importerade repot'
           or zeus_moln_nasta_bygge() is not distinct from o then
          m[10] := coalesce(m[10], 'ett importerat repo i projektorganisationen valdes förbi importens villkor: '
                                   || coalesce(zeus_import_bygg_hinder(o), 'inget'));
        end if;
        raise exception 'zeus_selftest_rulla_tillbaka';
      exception when others then
        if sqlerrm <> 'zeus_selftest_rulla_tillbaka' then m[10] := coalesce(m[10], sqlerrm); end if;
      end;

      -- 11. bygget får importens sammanhang (repot, skyddade sökvägar, målprofilen, gapsteget och baslinjens citat)
      steg := 11;
      j := zeus_import_byggkontext(o);
      if j ->> 'repo' is distinct from 'Carneteg/Mingle-selftest240'
         or not (j -> 'skyddade_sokvagar') @> '["eas.json"]'::jsonb
         or not (j -> 'las_forst') @> '["docs/STATUS.md"]'::jsonb
         or (j #>> '{gap_steg,nr}') is distinct from '1'
         or jsonb_array_length(j #> '{malprofil,gap}') is distinct from 3
         or not (j -> 'citat') @> '[{"sokvag": "docs/STATUS.md", "citat": "Pilot is live with real users in Stockholm"}]'::jsonb
         or j ->> 'merge' is distinct from 'agaren' or (j ->> 'analys_id') is distinct from an::text then
        m[11] := 'importens sammanhang är fel: ' || left(coalesce(j::text, 'null'), 300);
      end if;

      -- 5 (del). planen nekas när en del rör en skyddad sökväg (237:s grind, oförändrad)
      steg := 5;
      begin
        perform zeus_byggplan_foresla(pm, jsonb_set(delar, '{0,sokvagar}', '["EAS.json"]'), '[BASELINE ' || an || '] Prov.', null);
        m[5] := 'en del som rör en skyddad sökväg godtogs';
      exception when others then
        if sqlerrm not like 'zeus_spärr: del 1 rör en skyddad sökväg%' then m[5] := sqlerrm; end if;
      end;

      -- 6. ingen automatisk merge: granskarens ja blir en fråga, och ordern kan inte godkännas på annat sätt
      steg := 6;
      perform zeus_byggorder_starta(o);
      perform zeus_byggorder_inlamnad(o, 2);
      begin
        perform zeus_byggorder_granskad(o, true, 'Selftest 240: granskarens ja.');
        m[6] := 'granskarens ja godkände en order i ett importerat repo';
      exception when others then
        if sqlerrm not like 'zeus_spärr: en order i ett importerat repo godkänns bara%' then m[6] := sqlerrm; end if;
      end;
      perform set_config('request.jwt.claims', svc, true);
      begin
        perform zeus_import_granskad(o, 41, repeat('b', 40), 'rod', array['src/a.ts'], 'Selftest 240: röd CI.');
        m[6] := coalesce(m[6], 'röd CI godtogs');
      exception when others then
        if sqlerrm not like 'zeus_spärr: CI ska vara%' then m[6] := coalesce(m[6], sqlerrm); end if;
      end;
      s := zeus_import_granskad(o, 41, repeat('b', 40), 'gron', array['src/a.ts', 'EAS.json'], 'Selftest 240: ordern är uppfylld.');
      q := (s ->> 'fraga')::uuid;
      begin
        perform zeus_import_granskad(o, 41, repeat('b', 40), 'gron', array['src/a.ts'], 'Selftest 240: igen.');
        m[6] := coalesce(m[6], 'en andra fråga om samma order godtogs');
      exception when others then
        if sqlerrm not like 'zeus_spärr: ordern granskas inte%' and sqlerrm not like 'zeus_spärr: ordern har redan en öppen fråga%' then
          m[6] := coalesce(m[6], sqlerrm);
        end if;
      end;
      perform set_config('request.jwt.claims', '', true);
      if (select status from zeus_byggorder where id = o) is distinct from 'granskas'
         or (select head_sha from zeus_byggorder where id = o) is distinct from repeat('b', 40)
         or not exists (select 1 from zeus_agarbeslut where id = q and status = 'vantar' and fragat_av = 'zeus' and project_id = pm
                          and vid_ja like 'Du mergar PR #41 i Carneteg/Mingle-selftest240 själv%') then
        m[6] := coalesce(m[6], 'granskarens ja gav ingen fråga till ägaren, eller ordern ändrades');
      end if;

      -- 5. träffen i PR:ens filer står i frågan och i raden
      steg := 5;
      if (select skyddade from zeus_importbygge_pr where agarbeslut_id = q) is distinct from array['EAS.json (skyddat: eas.json)']
         or not exists (select 1 from zeus_agarbeslut where id = q and forklaring like '%RÖR SKYDDADE SÖKVÄGAR%EAS.json (skyddat: eas.json)%') then
        m[5] := coalesce(m[5], 'en skyddad sökväg i PR:en syntes inte i ägarens fråga');
      end if;

      -- 7. den första frågan per projekt är BK-B (affärsbeslut)
      steg := 7;
      if not exists (select 1 from zeus_agarbeslut where id = q and bunt = 'import_merge_forsta'
                       and beslutsklass = 'affar' and kategori = 'import_forsta_merge')
         or not (s ->> 'forsta')::boolean then
        m[7] := 'den första mergefrågan är inte BK-B: ' || coalesce((select bunt || '/' || beslutsklass || '/' || kategori
                                                                      from zeus_agarbeslut where id = q), 'ingen fråga');
      end if;

      -- 12. bara ägaren svarar (ett svar utan ägarens session nekas)
      steg := 12;
      begin
        update zeus_agarbeslut set status = 'ja' where id = q;
        m[12] := coalesce(m[12], 'ett svar utan ägarens session godtogs');
      exception when others then
        if sqlerrm not like 'zeus_spärr: bara ägaren svarar på en merge%' then m[12] := coalesce(m[12], sqlerrm); end if;
      end;

      -- 8. ägarens ja godkänner delen med den granskade headen och planerar nästa del
      steg := 8;
      perform set_config('request.jwt.claims', agare, true);
      perform zeus_agarbeslut_svara(q, 'ja', 'Mergad i GitHub.');
      perform set_config('request.jwt.claims', '', true);
      select id into o2 from zeus_byggorder where plan_id = pl and del_nr = 2 and status = 'planerad';
      if (select status from zeus_byggorder where id = o) is distinct from 'godkand'
         or (select status from zeus_agarbeslut where id = q) is distinct from 'verkstalld'
         or o2 is null then
        m[8] := 'ägarens ja godkände inte delen eller gav ingen nästa del: '
                || coalesce((select status from zeus_byggorder where id = o), '?') || '/' || coalesce((select status from zeus_agarbeslut where id = q), '?');
      end if;

      -- 9. återställningen av koden tar inte det importerade repot och säger att det blir en revert-PR
      steg := 9;
      j := zeus_aterstall_kontroll(pm, 'kod', repeat('b', 40));
      if (j ->> 'giltig')::boolean is not false or j ->> 'hinder' not like 'ett importerat repo återställs aldrig automatiskt (240)%'
         or j ->> '_repo' is not null then
        m[9] := 'återställningen av kod i ett importerat repo: ' || left(coalesce(j::text, 'null'), 300);
      end if;

      -- 7 och 8. nästa fråga i projektet är en ägaråtgärd; ingen CI står i frågan; nej ger en rättning
      steg := 7;
      if o2 is not null then
        if not exists (select 1 from zeus_byggorder where id = o2 and bygg_leverantor is not null) then
          perform zeus_byggorder_valj_modell(o2, 'koda-liten', split_part(e, '|', 1), split_part(e, '|', 2),
                                             split_part(h, '|', 1), split_part(h, '|', 2), 'Selftest 240: routningens första.');
        end if;
        perform zeus_byggorder_starta(o2);
        perform zeus_byggorder_inlamnad(o2, 2);
        perform set_config('request.jwt.claims', svc, true);
        s := zeus_import_granskad(o2, 42, repeat('c', 40), 'ingen', array['src/admin/x.ts'], 'Selftest 240: ordern är uppfylld.');
        perform set_config('request.jwt.claims', '', true);
        q2 := (s ->> 'fraga')::uuid;
        if not exists (select 1 from zeus_agarbeslut where id = q2 and bunt = 'import_merge' and beslutsklass = 'agaratgard'
                         and kategori = 'merge_agarens_ja' and forklaring like '%(ingen CI)%räknas inte som grönt%')
           or (s ->> 'forsta')::boolean then
          m[7] := coalesce(m[7], 'nästa mergefråga är inte en ägaråtgärd med ingen CI: '
                  || coalesce((select bunt || '/' || beslutsklass || '/' || kategori from zeus_agarbeslut where id = q2), 'ingen fråga'));
        end if;
        steg := 8;
        perform set_config('request.jwt.claims', agare, true);
        perform zeus_agarbeslut_svara(q2, 'nej', 'Fel knapp.');
        perform set_config('request.jwt.claims', '', true);
        if (select status from zeus_byggorder where id = o2) is distinct from 'underkand'
           or not exists (select 1 from zeus_byggorder where foregaende = o2 and forsok = 1 and status = 'planerad'
                            and mal like '%Ägaren sa nej till merge av PR #42%Fel knapp.%') then
          m[8] := coalesce(m[8], 'ägarens nej gav ingen rättning');
        end if;
      else
        m[7] := coalesce(m[7], 'ingen nästa del att pröva');
      end if;
    end if;
    raise exception 'zeus_selftest_rulla_tillbaka';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rulla_tillbaka' then
      m[steg] := coalesce(m[steg], 'oväntat fel: ' || sqlerrm);
    end if;
  end;
  for i in 1..15 loop
    test := namn[i];
    ok := m[i] is null;
    detalj := coalesce(m[i], case when not v_agare and (i between 2 and 11 or i = 15)
                                  then 'ok i direkt SQL; provas med ägarens session i tests/db/importbygge_agare_240.sql'
                                  else 'ok' end);
    return next;
  end loop;
end $$;
revoke all on function zeus_selftest_importbygge_240() from public, anon, authenticated, service_role;
