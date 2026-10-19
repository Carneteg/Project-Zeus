-- 097: Komponentbevakning för aktiva projekt (Tobias uppdrag 2026-10-17).
--
-- En utökning av GitHub-bevakningen (075), skild från flödet för nya
-- affärsidéer. En gång i veckan får varje aktivt projekt med mandatet
-- publicera ett komponentuppdrag i den vanliga kön: agenten letar på GitHub
-- efter en liten komponent som konkret förbättrar projektets sajt (statisk
-- HTML, CSS och JS utan byggsteg), bedömer den och föreslår den. Workern
-- hämtar filerna vid en låst commit, kontrollerar licensen mot GitHub och
-- hämtar OpenSSF Scorecard som underlag. Sedan gäller projektets vanliga
-- grindar: kontroll, röktest med axe-core och oberoende granskning.
--
--   zeus_projekt_komponentmandat  ägarens uttryckliga beslut per projekt.
--                       Utan det föreslås komponenter men integreras aldrig.
--   zeus_komponentkandidater      varje kandidat med källa, commit, licens,
--                       bedömning, testresultat, beslut och blockerare.
--                       Integrationens commit sparas för rollback (git revert).
--   komponent.*         tak per vecka, budget per uppdrag, tillåtna
--                       licenser och största storlek.
--
-- Uppdragen räknas mot projektets byggbudget som förut. Zeus egen kod omfattas
-- inte. Inga data tas bort eller skrivs över. Självtestet ligger i 098.

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('komponent.per_vecka', '1', '1', 'heltal', 0, 3, null, 'uppdrag',
   'Högst så många komponentuppdrag per aktivt projekt och vecka (097). 0 stänger av komponentbevakningen.'),
  ('komponent.uppdrag_budget_sek', '10', '10', 'heltal', 1, 50, null, 'kr',
   'Budget för ett komponentuppdrag (097). Räknas mot projektets byggbudget.'),
  ('komponent.licenser', '"MIT,Apache-2.0,BSD-2-Clause,BSD-3-Clause,ISC,0BSD,Unlicense,CC0-1.0,OFL-1.1,MPL-2.0"',
   '"MIT,Apache-2.0,BSD-2-Clause,BSD-3-Clause,ISC,0BSD,Unlicense,CC0-1.0,OFL-1.1,MPL-2.0"', 'text', null, null,
   '^[A-Za-z0-9.+-]+(,[A-Za-z0-9.+-]+)*$',
   null, 'Licenser (SPDX) som en komponent får ha för att integreras (097). Allt annat blockeras som osäker licens.'),
  ('komponent.max_kb', '1000', '1000', 'heltal', 50, 5000, null, 'kB',
   'Största sammanlagda storlek för en komponents filer (097). Hellre en liten komponent än en hel plattform.');

alter table agent_tasks drop constraint if exists agent_tasks_projekt_typ_check;
alter table agent_tasks add constraint agent_tasks_projekt_typ_check
  check (projekt_typ is null or projekt_typ in ('bygg', 'marknad', 'komponent'));

-- ================================================================ tabellerna

create table zeus_projekt_komponentmandat (
  id bigint generated always as identity primary key,
  project_id uuid not null references board_projects (id),
  tillat boolean not null,
  kommentar text check (kommentar is null or length(kommentar) <= 500),
  created_at timestamptz not null default now()
);
create index zeus_projekt_komponentmandat_senaste on zeus_projekt_komponentmandat (project_id, id desc);
comment on table zeus_projekt_komponentmandat is
  'Ägarens beslut om att ett projekt får integrera komponenter automatiskt (097). Den senaste raden gäller; ändras eller tas aldrig bort.';

create table zeus_komponentkandidater (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references board_projects (id),
  task_id uuid references agent_tasks (id),
  repo text not null check (repo ~ '^https://github\.com/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$'),
  commit_sha text not null check (commit_sha ~ '^[0-9a-f]{40}$'),
  licens text not null check (length(licens) between 2 and 60),
  licens_github text,
  bedomning jsonb not null check (jsonb_typeof(bedomning) = 'object'),
  scorecard numeric(4,1) check (scorecard is null or scorecard between 0 and 10),
  filer text[] check (filer is null or cardinality(filer) <= 40),
  status text not null default 'foreslagen'
    check (status in ('foreslagen', 'provas', 'integrerad', 'blockerad', 'avvisad')),
  blockerare text check (blockerare is null or length(blockerare) <= 1000),
  testresultat jsonb,
  integrerad_commit text check (integrerad_commit is null or integrerad_commit ~ '^[0-9a-f]{7,40}$'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (status <> 'blockerad' or blockerare is not null),
  check (status <> 'integrerad' or integrerad_commit is not null)
);
create index zeus_komponentkandidater_projekt on zeus_komponentkandidater (project_id, lower(repo), created_at desc);
comment on table zeus_komponentkandidater is
  'Komponentkandidater för aktiva projekt (097): källa, låst commit, licens, bedömning, testresultat, beslut och blockerare. Rollback: git revert av integrerad_commit i zeus-produkter.';

create or replace function zeus_komponent_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'zeus_spärr: % tas aldrig bort', tg_table_name;
  end if;
  if coalesce(current_setting('zeus.komponent_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: % skrivs bara av databasens funktioner för komponenter', tg_table_name;
  end if;
  if tg_op = 'UPDATE' then
    if tg_table_name = 'zeus_projekt_komponentmandat' then
      raise exception 'zeus_spärr: ett komponentmandat ändras aldrig; ägaren lägger ett nytt beslut';
    end if;
    if (new.id, new.project_id, new.repo, new.commit_sha, new.licens, new.bedomning, new.created_at)
       is distinct from (old.id, old.project_id, old.repo, old.commit_sha, old.licens, old.bedomning, old.created_at)
       or old.status in ('integrerad', 'blockerad', 'avvisad') and new.status <> 'avvisad' then
      raise exception 'zeus_spärr: en kandidats källa ändras aldrig, och ett avslutat beslut står fast';
    end if;
    new.updated_at := now();
  end if;
  return new;
end $$;

create trigger zeus_komponent_guard before insert or update or delete on zeus_projekt_komponentmandat
  for each row execute function zeus_komponent_guard();
create trigger zeus_komponent_guard before insert or update or delete on zeus_komponentkandidater
  for each row execute function zeus_komponent_guard();

-- ================================================================ ägarens knappar

create or replace function zeus_projekt_komponenter(p_projekt uuid, p_tillat boolean, p_kommentar text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren beslutar om komponenter';
  end if;
  if not exists (select 1 from zeus_projektmandat where project_id = p_projekt) then
    raise exception 'zeus_spärr: projektet har inget mandat';
  end if;
  if p_tillat is null then
    raise exception 'zeus_spärr: beslutet är ja eller nej';
  end if;
  perform set_config('zeus.komponent_fn', '1', true);
  insert into zeus_projekt_komponentmandat (project_id, tillat, kommentar)
  values (p_projekt, p_tillat, nullif(btrim(coalesce(p_kommentar, '')), ''));
  perform set_config('zeus.komponent_fn', '', true);
  return jsonb_build_object('project_id', p_projekt, 'tillat', p_tillat);
end $$;

-- Ägaren avvisar en kandidat; den föreslås aldrig igen för projektet.
create or replace function zeus_komponent_avvisa(p_kandidat uuid, p_kommentar text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren avvisar en kandidat';
  end if;
  perform set_config('zeus.komponent_fn', '1', true);
  update zeus_komponentkandidater
     set status = 'avvisad', blockerare = left(coalesce(nullif(btrim(coalesce(p_kommentar, '')), ''), 'avvisad av ägaren'), 1000)
   where id = p_kandidat and status <> 'avvisad';
  if not found then
    raise exception 'zeus_spärr: kandidaten finns inte eller är redan avvisad';
  end if;
  perform set_config('zeus.komponent_fn', '', true);
  return jsonb_build_object('kandidat_id', p_kandidat, 'status', 'avvisad');
end $$;

create or replace function zeus_projekt_komponenter_tillats(p_projekt uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select tillat from zeus_projekt_komponentmandat where project_id = p_projekt order by id desc limit 1), false)
     and zeus_projekt_mandat_tillater(p_projekt, 'publicera')
$$;

-- ================================================================ workerns steg

create or replace function zeus_komponent_krav(p_task uuid)
returns agent_tasks language plpgsql stable security definer set search_path = public as $$
declare
  t agent_tasks := zeus_projekt_krav_uppdrag(p_task);
begin
  if t.projekt_typ is distinct from 'komponent' then
    raise exception 'zeus_spärr: komponentsteg kommer bara från ett komponentuppdrag';
  end if;
  return t;
end $$;

-- Agenten föreslår en kandidat med sin bedömning. Dubbletter inom 90 dagar,
-- och kandidater som ägaren avvisat, föreslås inte igen.
create or replace function zeus_komponent_foreslag(p_task uuid, p_kort jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks := zeus_komponent_krav(p_task);
  k jsonb := coalesce(p_kort, '{}');
  v_repo text := regexp_replace(btrim(coalesce(k ->> 'repo', '')), '/+$', '');
  v_licens text := btrim(coalesce(k ->> 'licens', ''));
  tillatna text[] := string_to_array(zeus_installning('komponent.licenser') #>> '{}', ',');
  v_max int := (zeus_installning('komponent.max_kb') #>> '{}')::int;
  befintlig zeus_komponentkandidater;
  v_status text := 'foreslagen';
  v_block text;
  v_id uuid;
  f text;
begin
  if v_repo !~ '^https://github\.com/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$' then
    raise exception 'zeus_spärr: repo ska vara https://github.com/ägare/repo';
  end if;
  if coalesce(k ->> 'commit', '') !~ '^[0-9a-f]{40}$' then
    raise exception 'zeus_spärr: commit ska vara en full SHA (40 tecken) som du har sett';
  end if;
  foreach f in array array['funktion', 'behov', 'kompatibilitet', 'overlapp', 'underhall', 'sakerhet', 'kostnad'] loop
    if length(btrim(coalesce(k ->> f, ''))) < 3 then
      raise exception 'zeus_spärr: bedömningen saknar % (funktion, behov, kompatibilitet, overlapp, underhall, sakerhet, kostnad)', f;
    end if;
  end loop;
  if length(v_licens) < 2 then
    raise exception 'zeus_spärr: licensen saknas (skriv "ingen licens" om repot saknar en)';
  end if;
  select * into befintlig from zeus_komponentkandidater
   where project_id = t.projekt_id and lower(repo) = lower(v_repo)
     and (status = 'avvisad' or created_at > now() - interval '90 days')
   order by created_at desc limit 1;
  if found then
    return jsonb_build_object('kandidat_id', befintlig.id, 'ny', false, 'status', befintlig.status,
                              'blockerare', befintlig.blockerare);
  end if;
  if (select count(*) from zeus_komponentkandidater where task_id = p_task) >= 3 then
    raise exception 'zeus_spärr: högst tre kandidater per uppdrag';
  end if;
  if not (v_licens = any(tillatna)) then
    v_status := 'blockerad';
    v_block := 'osäker licens: ' || v_licens || ' finns inte bland de tillåtna (komponent.licenser)';
  elsif coalesce((k ->> 'storlek_kb')::numeric, 0) > v_max then
    v_status := 'blockerad';
    v_block := 'för stor: ' || (k ->> 'storlek_kb') || ' kB, taket är ' || v_max || ' kB';
  end if;
  perform set_config('zeus.komponent_fn', '1', true);
  insert into zeus_komponentkandidater (project_id, task_id, repo, commit_sha, licens, bedomning, status, blockerare)
  values (t.projekt_id, p_task, v_repo, k ->> 'commit', v_licens,
          jsonb_strip_nulls(jsonb_build_object(
            'funktion', left(k ->> 'funktion', 1000), 'behov', left(k ->> 'behov', 1000),
            'kompatibilitet', left(k ->> 'kompatibilitet', 1000), 'overlapp', left(k ->> 'overlapp', 1000),
            'underhall', left(k ->> 'underhall', 1000), 'sakerhet', left(k ->> 'sakerhet', 1000),
            'kostnad', left(k ->> 'kostnad', 300), 'storlek_kb', k -> 'storlek_kb')),
          v_status, v_block)
  returning id into v_id;
  perform set_config('zeus.komponent_fn', '', true);
  return jsonb_build_object('kandidat_id', v_id, 'ny', true, 'status', v_status, 'blockerare', v_block,
                            'integration_tillats', zeus_projekt_komponenter_tillats(t.projekt_id));
end $$;

-- Får workern hämta kandidaten? Utan ägarens komponentmandat sparas en blockerare.
-- Högst en kandidat provas per uppdrag.
create or replace function zeus_komponent_hamta_ok(p_task uuid, p_kandidat uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks := zeus_komponent_krav(p_task);
  c zeus_komponentkandidater;
  v_block text;
begin
  select * into c from zeus_komponentkandidater where id = p_kandidat and project_id = t.projekt_id for update;
  if not found then
    raise exception 'zeus_spärr: kandidaten hör inte till projektet';
  end if;
  if c.status <> 'foreslagen' then
    return jsonb_build_object('ok', false, 'blockerare', coalesce(c.blockerare, 'kandidaten är ' || c.status));
  end if;
  if not zeus_projekt_komponenter_tillats(t.projekt_id) then
    v_block := 'saknat mandat: ägaren har inte tillåtit komponenter för projektet (eller publicera saknas)';
  elsif exists (select 1 from zeus_komponentkandidater where task_id = p_task and status = 'provas') then
    return jsonb_build_object('ok', false, 'blockerare', 'en kandidat provas redan i det här uppdraget');
  end if;
  perform set_config('zeus.komponent_fn', '1', true);
  if v_block is not null then
    update zeus_komponentkandidater set status = 'blockerad', blockerare = v_block, task_id = p_task where id = c.id;
  else
    update zeus_komponentkandidater set status = 'provas', task_id = p_task where id = c.id;
  end if;
  perform set_config('zeus.komponent_fn', '', true);
  if v_block is not null then
    return jsonb_build_object('ok', false, 'blockerare', v_block);
  end if;
  return jsonb_build_object('ok', true, 'repo', c.repo, 'commit', c.commit_sha, 'licens', c.licens,
                            'max_kb', (zeus_installning('komponent.max_kb') #>> '{}')::int,
                            'mapp', 'vendor/' || lower(regexp_replace(split_part(c.repo, '/', 5), '[^A-Za-z0-9_-]', '-', 'g'))
                                    || '-' || left(c.commit_sha, 7));
end $$;

-- Workern har hämtat filerna: GitHubs licens måste stämma med kandidatens.
create or replace function zeus_komponent_hamtad(p_task uuid, p_kandidat uuid, p_filer text[],
                                                 p_licens_github text, p_scorecard numeric)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks := zeus_komponent_krav(p_task);
  c zeus_komponentkandidater;
  v_block text;
begin
  select * into c from zeus_komponentkandidater where id = p_kandidat and task_id = p_task and status = 'provas' for update;
  if not found then
    raise exception 'zeus_spärr: kandidaten provas inte i det här uppdraget';
  end if;
  if upper(coalesce(p_licens_github, '')) is distinct from upper(c.licens) then
    v_block := 'osäker licens: GitHub anger ' || coalesce(nullif(p_licens_github, ''), 'ingen licens') || ', kandidaten säger ' || c.licens;
  elsif coalesce(cardinality(p_filer), 0) = 0 then
    v_block := 'inga filer hämtades';
  end if;
  perform set_config('zeus.komponent_fn', '1', true);
  update zeus_komponentkandidater
     set filer = p_filer[1:40], licens_github = left(p_licens_github, 60),
         scorecard = case when p_scorecard between 0 and 10 then round(p_scorecard, 1) end,
         status = case when v_block is null then status else 'blockerad' end, blockerare = v_block
   where id = c.id;
  perform set_config('zeus.komponent_fn', '', true);
  return jsonb_build_object('ok', v_block is null, 'blockerare', v_block);
end $$;

create or replace function zeus_komponent_blockera(p_task uuid, p_kandidat uuid, p_blockerare text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks := zeus_komponent_krav(p_task);
begin
  if length(btrim(coalesce(p_blockerare, ''))) < 5 then
    raise exception 'zeus_spärr: skriv den konkreta blockeraren';
  end if;
  perform set_config('zeus.komponent_fn', '1', true);
  update zeus_komponentkandidater set status = 'blockerad', blockerare = left(btrim(p_blockerare), 1000), task_id = p_task
   where id = p_kandidat and project_id = t.projekt_id and status in ('foreslagen', 'provas');
  if not found then
    raise exception 'zeus_spärr: kandidaten finns inte eller är redan avgjord';
  end if;
  perform set_config('zeus.komponent_fn', '', true);
  return jsonb_build_object('kandidat_id', p_kandidat, 'status', 'blockerad');
end $$;

-- Efter leveransen: integrerad med commit, eller blockerad med orsak.
create or replace function zeus_komponent_resultat(p_task uuid, p_ok boolean, p_tester jsonb, p_commit text, p_blockerare text)
returns int language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks := zeus_projekt_krav_uppdrag(p_task);
  n int;
begin
  perform set_config('zeus.komponent_fn', '1', true);
  update zeus_komponentkandidater
     set status = case when p_ok and coalesce(p_commit, '') ~ '^[0-9a-f]{7,40}$' then 'integrerad' else 'blockerad' end,
         integrerad_commit = case when p_ok and coalesce(p_commit, '') ~ '^[0-9a-f]{7,40}$' then p_commit end,
         blockerare = case when p_ok and coalesce(p_commit, '') ~ '^[0-9a-f]{7,40}$' then null
                           else left(coalesce(nullif(btrim(coalesce(p_blockerare, '')), ''), 'leveransen gick inte igenom'), 1000) end,
         testresultat = p_tester
   where task_id = p_task and status = 'provas';
  get diagnostics n = row_count;
  perform set_config('zeus.komponent_fn', '', true);
  return n;
end $$;

-- ================================================================ uppdragen (081, nya versioner)

create or replace function zeus_projekt_uppdrag(p_projekt uuid, p_typ text)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  b zeus_projektbyggen;
  m zeus_projektmandat;
  v_ws uuid := (select id from zeus_workspaces where slug = 'projekt');
  v_budget numeric;
  kvar numeric;
  per_dygn int := (zeus_installning('projekt.uppdrag_per_dygn') #>> '{}')::int;
  per_vecka int := (zeus_installning('projekt.marknad_per_vecka') #>> '{}')::int;
  komp_vecka int := (zeus_installning('komponent.per_vecka') #>> '{}')::int;
  idag date := (now() at time zone 'Europe/Stockholm')::date;
  v_mal text;
  v_id uuid;
begin
  if p_typ not in ('bygg', 'marknad', 'komponent') then
    raise exception 'zeus_spärr: okänd typ av projektuppdrag %', p_typ;
  end if;
  select * into b from zeus_projektbyggen where project_id = p_projekt;
  select * into m from zeus_projektmandat where project_id = p_projekt;
  if b.project_id is null or m.project_id is null then
    return null;
  end if;
  if not zeus_projekt_mandat_tillater(p_projekt, case when p_typ = 'marknad' then 'organiskt' else 'publicera' end) then
    return null;
  end if;
  if (p_typ = 'bygg' and b.status = 'klar') or (p_typ = 'marknad' and b.status <> 'klar')
     or (p_typ = 'komponent' and b.status = 'vantar') then
    return null;
  end if;
  if exists (select 1 from agent_tasks where projekt_id = p_projekt
               and status in ('pending', 'claimed', 'running', 'waiting_approval')) then
    return null;
  end if;
  if p_typ = 'bygg' and (select count(*) from agent_tasks where projekt_id = p_projekt and projekt_typ = 'bygg'
                           and (created_at at time zone 'Europe/Stockholm')::date = idag) >= per_dygn then
    return null;
  end if;
  if p_typ = 'marknad' and (select count(*) from agent_tasks where projekt_id = p_projekt and projekt_typ = 'marknad'
                              and created_at > now() - interval '7 days') >= per_vecka then
    return null;
  end if;
  if p_typ = 'komponent' and (select count(*) from agent_tasks where projekt_id = p_projekt and projekt_typ = 'komponent'
                                and created_at > now() - interval '7 days') >= komp_vecka then
    return null;
  end if;
  kvar := m.budget_bygge_sek - zeus_projekt_forbrukat(p_projekt) - zeus_projekt_reserverat(p_projekt);
  v_budget := least((zeus_installning(case when p_typ = 'komponent' then 'komponent.uppdrag_budget_sek'
                                           else 'projekt.uppdrag_budget_sek' end) #>> '{}')::numeric, kvar, 500);
  if v_budget < 1 then
    return null;
  end if;
  v_mal := case p_typ
    when 'bygg' then '[TEXTLÄGE] [PROJEKT] Bygg vidare på projektet ' || b.slug || ' i mappen ' || b.slug
      || '/ med projekt_lage som underlag. Avsluta med projekt_klar när produkten är färdig att sälja.'
    when 'marknad' then '[TEXTLÄGE] [PROJEKT] Organisk marknadsföring för ' || b.slug || ': skriv eller förbättra sidor för sökmotorer '
      || 'och ett inlägg i mappen ' || b.slug || '/ med projekt_lage som underlag. Inga köpta listor, inga påhittade omdömen.'
    else '[TEXTLÄGE] [PROJEKT] [KOMPONENT] Komponentbevakning för ' || b.slug || ': hitta på GitHub högst tre små komponenter '
      || 'som konkret förbättrar sajten i mappen ' || b.slug || '/ (statisk HTML, CSS och JS utan byggsteg), bedöm dem och '
      || 'föreslå dem med projekt_komponent_foreslag. Prova högst en med projekt_komponent_hamta och integrera den i sajten.'
  end;
  perform set_config('zeus.projekt_fn', '1', true);
  insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ)
  values (v_mal, v_ws, 'projekt', round(v_budget, 2), p_projekt, p_typ)
  returning id into v_id;
  perform set_config('zeus.projekt_fn', '', true);
  return v_id;
end $$;

-- Veckans komponentuppdrag (pg_cron onsdag 12:15 UTC), för aktiva projekt med en sajt.
create or replace function zeus_projekt_komponent_dispatch()
returns int language plpgsql security definer set search_path = public as $$
declare
  p record;
  n int := 0;
begin
  if (zeus_installning('nodstopp') #>> '{}')::boolean is true then
    return 0;
  end if;
  for p in select b.project_id from zeus_projektbyggen b
           join board_projects bp on bp.id = b.project_id where bp.status = 'aktiv' and b.status <> 'vantar' loop
    if zeus_projekt_uppdrag(p.project_id, 'komponent') is not null then
      n := n + 1;
    end if;
  end loop;
  return n;
end $$;

do $cron$ begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('zeus-projekt-komponenter', '15 12 * * 3', 'select zeus_projekt_komponent_dispatch()');
  end if;
end $cron$;

-- 085:s läge för agenten, med komponentmandatet och projektets kandidater.
create or replace function zeus_projekt_lage(p_task uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  t agent_tasks := zeus_projekt_krav_uppdrag(p_task);
begin
  return (
    select jsonb_build_object(
      'projekt_id', p.id, 'namn', p.name, 'slug', b.slug, 'typ', t.projekt_typ, 'status', b.status,
      'url', b.url, 'domän', nullif(zeus_installning('projekt.doman') #>> '{}', ''),
      'mandat', to_jsonb(m.mandat), 'budget_bygge_sek', m.budget_bygge_sek,
      'forbrukat_sek', round(zeus_projekt_forbrukat(p.id), 2), 'uppdragets_budget_sek', t.budget_sek,
      'ide', i.kort, 'board_utlatande', left(bd.utlatande, 4000), 'sammanfattning', b.sammanfattning,
      'senaste_granskning', (select jsonb_build_object('utlatande', g.utlatande, 'godkand', g.godkand,
                                                       'blockerande', g.blockerande, 'sammanfattning', g.sammanfattning,
                                                       'datum', g.created_at)
                             from zeus_granskningar g join agent_tasks x on x.id = g.task_id
                             where x.projekt_id = p.id order by g.created_at desc limit 1),
      'komponenter_tillats', zeus_projekt_komponenter_tillats(p.id),
      'komponentkandidater', coalesce((select jsonb_agg(jsonb_build_object('kandidat_id', c.id, 'repo', c.repo, 'status', c.status,
                                                                           'blockerare', c.blockerare, 'datum', c.created_at)
                                                        order by c.created_at desc)
                                       from (select * from zeus_komponentkandidater where project_id = p.id
                                             order by created_at desc limit 20) c), '[]'::jsonb),
      'tidigare', coalesce((select jsonb_agg(jsonb_build_object('typ', x.projekt_typ, 'status', x.status,
                                                                'resultat', left(x.result, 500), 'datum', x.created_at)
                                             order by x.created_at desc)
                            from (select * from agent_tasks where projekt_id = p.id and id <> t.id
                                  order by created_at desc limit 10) x), '[]'::jsonb))
    from board_projects p
    join zeus_projektbyggen b on b.project_id = p.id
    join zeus_projektmandat m on m.project_id = p.id
    join zeus_ideer i on i.id = m.ide_id
    join zeus_ide_bedomningar bd on bd.id = m.ide_bedomning_id
    where p.id = t.projekt_id);
end $$;

create view zeus_komponent_status with (security_invoker = true) as
select c.id as kandidat_id, p.name as projekt, b.slug, c.repo, c.commit_sha, c.licens, c.licens_github, c.scorecard,
       c.status, c.blockerare, c.integrerad_commit, c.bedomning ->> 'funktion' as funktion,
       c.testresultat, c.task_id, c.created_at, c.updated_at,
       zeus_projekt_komponenter_tillats(c.project_id) as komponenter_tillats
from zeus_komponentkandidater c
join board_projects p on p.id = c.project_id
left join zeus_projektbyggen b on b.project_id = c.project_id;

-- ================================================================ rättigheter

alter table zeus_projekt_komponentmandat enable row level security;
alter table zeus_komponentkandidater enable row level security;
create policy zeus_projekt_komponentmandat_agare on zeus_projekt_komponentmandat for select to authenticated using (public.is_admin());
create policy zeus_komponentkandidater_agare on zeus_komponentkandidater for select to authenticated using (public.is_admin());
revoke all on zeus_projekt_komponentmandat, zeus_komponentkandidater from anon, authenticated, service_role;
grant select on zeus_projekt_komponentmandat, zeus_komponentkandidater to authenticated;
revoke all on zeus_komponent_status from anon, service_role;
revoke insert, update, delete, truncate, references, trigger on zeus_komponent_status from authenticated;
grant select on zeus_komponent_status to authenticated;

revoke execute on function zeus_komponent_guard() from public, anon, authenticated, service_role;
revoke execute on function zeus_projekt_komponenter(uuid, boolean, text) from public, anon, service_role;
grant execute on function zeus_projekt_komponenter(uuid, boolean, text) to authenticated;
revoke execute on function zeus_komponent_avvisa(uuid, text) from public, anon, service_role;
grant execute on function zeus_komponent_avvisa(uuid, text) to authenticated;
revoke execute on function zeus_projekt_komponenter_tillats(uuid) from public, anon, authenticated, service_role;
revoke execute on function zeus_komponent_krav(uuid) from public, anon, authenticated, service_role;
revoke execute on function zeus_komponent_foreslag(uuid, jsonb) from public, anon, authenticated;
grant execute on function zeus_komponent_foreslag(uuid, jsonb) to service_role;
revoke execute on function zeus_komponent_hamta_ok(uuid, uuid) from public, anon, authenticated;
grant execute on function zeus_komponent_hamta_ok(uuid, uuid) to service_role;
revoke execute on function zeus_komponent_hamtad(uuid, uuid, text[], text, numeric) from public, anon, authenticated;
grant execute on function zeus_komponent_hamtad(uuid, uuid, text[], text, numeric) to service_role;
revoke execute on function zeus_komponent_blockera(uuid, uuid, text) from public, anon, authenticated;
grant execute on function zeus_komponent_blockera(uuid, uuid, text) to service_role;
revoke execute on function zeus_komponent_resultat(uuid, boolean, jsonb, text, text) from public, anon, authenticated;
grant execute on function zeus_komponent_resultat(uuid, boolean, jsonb, text, text) to service_role;
revoke execute on function zeus_projekt_uppdrag(uuid, text) from public, anon, authenticated, service_role;
revoke execute on function zeus_projekt_komponent_dispatch() from public, anon, authenticated, service_role;
revoke execute on function zeus_projekt_lage(uuid) from public, anon, authenticated;
grant execute on function zeus_projekt_lage(uuid) to service_role;
