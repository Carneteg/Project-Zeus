-- 081: Steg 2 och uppföljning (Tobias beslut 2026-10-17): Zeus bygger och
-- publicerar ett godkänt projekt själv, inom mandatet och byggbudgeten.
--
--   Var        ett gemensamt repo (zeus-produkter) med en mapp per projekt och
--              ett Vercel-projekt per mapp, på en underdomän
--              (<slug>.<projekt.doman>). Tobias köper domänen en gång.
--   Pengar     projektens kostnader ligger i en egen arbetsyta, projekt, och
--              räknas inte mot Zeus tak på 500 kr (uppdrag v2.0). Varje
--              projekt har sitt eget tak: byggbudgeten i mandatet. Varje
--              uppdrag har dessutom en egen budget (projekt.uppdrag_budget_sek).
--   Takt       ett schema varje dag skapar högst ett bygguppdrag per projekt
--              (projekt.uppdrag_per_dygn) tills Zeus markerar bygget klart
--              eller budgeten är slut; därefter ett marknadsuppdrag i veckan
--              om mandatet har organiskt (steg 4, sidor och inlägg på sajten).
--   Uppföljning vyn zeus_projekt_drift och en veckorapport per projekt med
--              budget, intäkter och stoppvillkor. Zeus föreslår stopp, Tobias
--              pausar med zeus_projekt_pausa.
--
-- Inga data tas bort eller skrivs över: nya tabeller, kolumner, funktioner,
-- en ny arbetsyta och en ny version av board_budget_status som räknar Zeus
-- egen drift utan projektens kostnader.

-- ================================================================ arbetsytan och kolumnerna

alter table zeus_secrets drop constraint if exists zeus_secrets_kind_check;
alter table zeus_secrets add constraint zeus_secrets_kind_check
  check (kind in ('anthropic', 'openai', 'gemini_aistudio', 'gemini_vertex_eu', 'moonshot', 'deepinfra', 'nebius', 'mistral', 'jev',
                  'composio', 'stripe', 'github', 'supabase', 'instantly', 'vercel', 'annan'));


insert into zeus_workspaces (slug, name, purpose, mandate, rules, monthly_budget_sek, tillatna_leverantorer, vaxel_pa)
select 'projekt', 'Zeus projekt', 'Godkända projekt som Zeus bygger, publicerar och marknadsför (081).', 'autonom',
       'Bara inom projektets mandat och budget. Taket per projekt är byggbudgeten; arbetsytans månadsbudget är summan av godkända byggbudgetar.',
       0, z.tillatna_leverantorer, z.vaxel_pa
from zeus_workspaces z where z.slug = 'zeus'
on conflict (slug) do nothing;

alter table board_projects add column slug text unique
  check (slug is null or slug ~ '^[a-z0-9]([a-z0-9-]{1,28}[a-z0-9])$');

alter table agent_tasks add column projekt_id uuid references board_projects (id);
alter table agent_tasks add column projekt_typ text check (projekt_typ is null or projekt_typ in ('bygg', 'marknad'));
alter table agent_tasks add constraint agent_tasks_projekt_typ_kraver_projekt
  check ((projekt_id is null) = (projekt_typ is null));
create index agent_tasks_projekt on agent_tasks (projekt_id) where projekt_id is not null;

create table zeus_projektbyggen (
  project_id uuid primary key references board_projects (id),
  slug text not null unique,
  status text not null default 'vantar' check (status in ('vantar', 'bygger', 'klar')),
  vercel_projekt text check (vercel_projekt is null or length(vercel_projekt) between 1 and 100),
  url text check (url is null or url ~ '^https://'),
  senaste_commit text check (senaste_commit is null or senaste_commit ~ '^[0-9a-f]{7,40}$'),
  sammanfattning text check (sammanfattning is null or length(sammanfattning) <= 2000),
  publicerad_at timestamptz,
  klar_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
comment on table zeus_projektbyggen is
  'Bygget av ett godkänt projekt (081): mapp <slug>/ i zeus-produkter och Vercel-projektet på <slug>.<projekt.doman>. Ändras bara av databasens funktioner.';

-- ================================================================ inställningarna

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('projekt.uppdrag_budget_sek', '25', '25', 'heltal', 1, 200, null, 'kr',
   'Budget för ett enskilt bygg- eller marknadsuppdrag i ett projekt (081). Projektets tak är byggbudgeten i mandatet.'),
  ('projekt.uppdrag_per_dygn', '1', '1', 'heltal', 0, 5, null, 'uppdrag',
   'Högst så många bygguppdrag per projekt och dygn (081). 0 stoppar alla nya projektuppdrag.'),
  ('projekt.marknad_per_vecka', '1', '1', 'heltal', 0, 7, null, 'uppdrag',
   'Högst så många marknadsuppdrag (sidor och inlägg på sajten) per projekt och vecka när mandatet har organiskt (081).'),
  ('projekt.repo', '"Carneteg/zeus-produkter"', '"Carneteg/zeus-produkter"', 'text', null, null, '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$', null,
   'GitHub-repot där projekten byggs, en mapp per projekt (081). Vercel kopplas till samma repo.'),
  ('projekt.vercel_team', '""', '""', 'text', null, null, '^$|^team_[A-Za-z0-9]+$', null,
   'Vercel-teamets id (team_...) som projekten skapas i (081). Tomt betyder Tobias personliga konto.'),
  ('projekt.doman', '""', '""', 'text', null, null, '^$|^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$', null,
   'Domänen som projekten får underdomäner på (081), till exempel zeusprodukter.se. Tom tills Tobias har köpt den.');

-- ================================================================ spärrarna

create or replace function zeus_projektbygge_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'zeus_spärr: ett projektbygge tas aldrig bort';
  end if;
  if zeus_request_role() <> '' and coalesce(current_setting('zeus.projekt_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: projektbygget ändras bara av databasens funktioner';
  end if;
  if tg_op = 'UPDATE' then
    if new.slug is distinct from old.slug or new.project_id is distinct from old.project_id then
      raise exception 'zeus_spärr: ett projekts mapp och adress ändras aldrig';
    end if;
    new.updated_at := now();
  end if;
  return new;
end $$;

create trigger zeus_projektbygge_guard before insert or update or delete on zeus_projektbyggen
  for each row execute function zeus_projektbygge_guard();

-- Projektuppdrag skapas bara av databasen och byter aldrig projekt.
create or replace function zeus_uppdrag_projekt_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'UPDATE' then
    if new.projekt_id is distinct from old.projekt_id or new.projekt_typ is distinct from old.projekt_typ then
      raise exception 'zeus_spärr: ett uppdrags projekt ändras aldrig';
    end if;
    return new;
  end if;
  if new.projekt_id is not null and coalesce(current_setting('zeus.projekt_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: projektuppdrag skapas bara av databasen inom mandatet';
  end if;
  if new.projekt_id is null and new.goal ~ '\[PROJEKT\]' then
    raise exception 'zeus_spärr: märkningen [PROJEKT] används bara av projektuppdrag';
  end if;
  return new;
end $$;

create trigger zeus_uppdrag_projekt_guard before insert or update on agent_tasks
  for each row execute function zeus_uppdrag_projekt_guard();

-- 066:s budgetspärr med projektuppdragen: databasen sätter deras budget.
create or replace function zeus_uppdrag_budget_guard()
returns trigger language plpgsql set search_path = public as $$
declare
  standard numeric := (zeus_installning('uppdrag.standardbudget_sek') #>> '{}')::numeric;
begin
  if tg_op = 'UPDATE' then
    if new.budget_sek is distinct from old.budget_sek and not public.is_admin() then
      raise exception 'zeus_spärr: bara ägaren ändrar ett uppdrags budget';
    end if;
    return new;
  end if;
  if new.budget_sek is null then
    new.budget_sek := standard;
  elsif new.budget_sek <> standard and not public.is_admin()
        and not (new.bygg_godkannande_id is not null
                 and coalesce(current_setting('zeus.bygg_fn', true), '') = '1')
        and not (new.projekt_id is not null
                 and coalesce(current_setting('zeus.projekt_fn', true), '') = '1') then
    raise exception 'zeus_spärr: bara ägaren sätter en egen budget för ett uppdrag';
  end if;
  return new;
end $$;

-- ================================================================ hjälpfunktioner

-- Mappnamn och underdomän ur projektets namn: gemener, å/ä/ö utan prickar,
-- bindestreck, högst 30 tecken och unikt.
create or replace function zeus_projekt_slug(p_namn text)
returns text language plpgsql stable set search_path = public as $$
declare
  bas text := btrim(regexp_replace(translate(lower(coalesce(p_namn, '')), 'åäöéèüæø', 'aaoeeuao'), '[^a-z0-9]+', '-', 'g'), '-');
  kand text;
  i int := 1;
begin
  bas := btrim(left(bas, 26), '-');
  if length(bas) < 3 or bas in ('www', 'api', 'app', 'admin', 'zeus', 'mail', 'kontakt') then
    bas := 'projekt-' || coalesce(nullif(bas, ''), 'x');
  end if;
  kand := bas;
  while exists (select 1 from board_projects where slug = kand) or exists (select 1 from zeus_projektbyggen where slug = kand) loop
    i := i + 1;
    kand := btrim(left(bas, 26), '-') || '-' || i;
  end loop;
  return kand;
end $$;

-- Vad projektets uppdrag har kostat: växeln plus äldre uppdrag utan växel.
create or replace function zeus_projekt_forbrukat(p_projekt uuid)
returns numeric language sql stable security definer set search_path = public as $$
  select coalesce((select sum(v.kostnad_sek) from zeus_vaxel_log v join agent_tasks t on t.id = v.task_id
                   where t.projekt_id = p_projekt and v.status in ('reserverad', 'klar', 'fel')), 0)
       + coalesce((select sum(t.cost_sek) from agent_tasks t
                   where t.projekt_id = p_projekt and t.cost_sek is not null
                     and not exists (select 1 from zeus_vaxel_log v where v.task_id = t.id)), 0)
$$;

-- Budgeten som redan är reserverad i öppna uppdrag (inte förbrukad än).
create or replace function zeus_projekt_reserverat(p_projekt uuid)
returns numeric language sql stable security definer set search_path = public as $$
  select coalesce(sum(t.budget_sek), 0) from agent_tasks t
  where t.projekt_id = p_projekt and t.status in ('pending', 'claimed', 'running', 'waiting_approval')
$$;

-- ================================================================ mandatet startar bygget

-- Ett godkänt mandat med publicera och en byggbudget ger projektets mapp och
-- adress, höjer arbetsytan projekts månadsbudget med byggbudgeten och lägger
-- det första bygguppdraget direkt.
create or replace function zeus_projekt_folj_mandat()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_slug text;
  v_namn text;
begin
  if not ('publicera' = any(new.mandat)) or new.budget_bygge_sek <= 0 then
    return new;
  end if;
  select name into v_namn from board_projects where id = new.project_id;
  v_slug := zeus_projekt_slug(v_namn);
  perform set_config('zeus.projekt_fn', '1', true);
  update board_projects set slug = v_slug where id = new.project_id and slug is null;
  insert into zeus_projektbyggen (project_id, slug) values (new.project_id, v_slug)
  on conflict (project_id) do nothing;
  update zeus_workspaces set monthly_budget_sek = monthly_budget_sek + new.budget_bygge_sek where slug = 'projekt';
  perform set_config('zeus.projekt_fn', '', true);
  perform zeus_projekt_uppdrag(new.project_id, 'bygg');
  return new;
end $$;

create trigger zeus_projekt_folj_mandat after insert on zeus_projektmandat
  for each row execute function zeus_projekt_folj_mandat();

-- Lägg ett bygg- eller marknadsuppdrag om mandatet, budgeten och takten
-- tillåter. Returnerar uppdragets id, eller null med orsaken i ett notice.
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
  idag date := (now() at time zone 'Europe/Stockholm')::date;
  v_mal text;
  v_id uuid;
begin
  if p_typ not in ('bygg', 'marknad') then
    raise exception 'zeus_spärr: okänd typ av projektuppdrag %', p_typ;
  end if;
  select * into b from zeus_projektbyggen where project_id = p_projekt;
  select * into m from zeus_projektmandat where project_id = p_projekt;
  if b.project_id is null or m.project_id is null then
    return null;
  end if;
  if not zeus_projekt_mandat_tillater(p_projekt, case when p_typ = 'bygg' then 'publicera' else 'organiskt' end) then
    return null;
  end if;
  if (p_typ = 'bygg' and b.status = 'klar') or (p_typ = 'marknad' and b.status <> 'klar') then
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
  kvar := m.budget_bygge_sek - zeus_projekt_forbrukat(p_projekt) - zeus_projekt_reserverat(p_projekt);
  v_budget := least((zeus_installning('projekt.uppdrag_budget_sek') #>> '{}')::numeric, kvar, 500);
  if v_budget < 1 then
    return null;
  end if;
  v_mal := case p_typ
    when 'bygg' then '[TEXTLÄGE] [PROJEKT] Bygg vidare på projektet ' || b.slug || ' i mappen ' || b.slug
      || '/ med projekt_lage som underlag. Avsluta med projekt_klar när produkten är färdig att sälja.'
    else '[TEXTLÄGE] [PROJEKT] Organisk marknadsföring för ' || b.slug || ': skriv eller förbättra sidor för sökmotorer '
      || 'och ett inlägg i mappen ' || b.slug || '/ med projekt_lage som underlag. Inga köpta listor, inga påhittade omdömen.'
  end;
  perform set_config('zeus.projekt_fn', '1', true);
  insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ)
  values (v_mal, v_ws, 'projekt', round(v_budget, 2), p_projekt, p_typ)
  returning id into v_id;
  perform set_config('zeus.projekt_fn', '', true);
  return v_id;
end $$;

-- Schemat varje morgon: ett uppdrag per projekt som har något att göra.
create or replace function zeus_projekt_dispatch()
returns int language plpgsql security definer set search_path = public as $$
declare
  p record;
  n int := 0;
begin
  if (zeus_installning('nodstopp') #>> '{}')::boolean is true then
    return 0;
  end if;
  for p in select b.project_id, b.status from zeus_projektbyggen b
           join board_projects bp on bp.id = b.project_id where bp.status = 'aktiv' loop
    if zeus_projekt_uppdrag(p.project_id, case when p.status = 'klar' then 'marknad' else 'bygg' end) is not null then
      n := n + 1;
    end if;
  end loop;
  return n;
end $$;

do $cron$ begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('zeus-projekt-dispatch', '15 7 * * *', 'select zeus_projekt_dispatch()');
  end if;
end $cron$;

-- ================================================================ workerns och Edge Functions steg

-- Exekverarens krav: service_role (eller SQL) och ett pågående projektuppdrag.
create or replace function zeus_projekt_krav_uppdrag(p_task uuid)
returns agent_tasks language plpgsql stable security definer set search_path = public as $$
declare
  t agent_tasks;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren arbetar med projekt';
  end if;
  select * into t from agent_tasks where id = p_task;
  if not found or t.projekt_id is null or t.status not in ('claimed', 'running') then
    raise exception 'zeus_spärr: projektsteg kommer bara från ett pågående projektuppdrag';
  end if;
  return t;
end $$;

-- Projektets läge för agenten: idékortet, The boards utlåtande, mandatet,
-- budgeten, mappen, adressen och tidigare uppdrag.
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

-- Workern har pushat projektets mapp till zeus-produkter.
create or replace function zeus_projekt_kvitto(p_task uuid, p_commit text, p_filer text[])
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks := zeus_projekt_krav_uppdrag(p_task);
  b zeus_projektbyggen;
  f text;
begin
  select * into b from zeus_projektbyggen where project_id = t.projekt_id;
  if coalesce(p_commit, '') !~ '^[0-9a-f]{7,40}$' then
    raise exception 'zeus_spärr: kvittot kräver en commit';
  end if;
  foreach f in array coalesce(p_filer, '{}') loop
    if f !~ ('^' || b.slug || '/') or f ~ '(^|/)\.\.(/|$)' then
      raise exception 'zeus_spärr: % ligger utanför projektets mapp %/', f, b.slug;
    end if;
  end loop;
  perform set_config('zeus.projekt_fn', '1', true);
  update zeus_projektbyggen set senaste_commit = p_commit, status = case when status = 'vantar' then 'bygger' else status end
   where project_id = t.projekt_id;
  perform set_config('zeus.projekt_fn', '', true);
  return jsonb_build_object('projekt_id', t.projekt_id, 'slug', b.slug, 'commit', p_commit);
end $$;

-- Agenten markerar bygget som klart: inga fler bygguppdrag, marknadsföring tar vid.
create or replace function zeus_projekt_klar(p_task uuid, p_sammanfattning text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks := zeus_projekt_krav_uppdrag(p_task);
begin
  if t.projekt_typ <> 'bygg' then
    raise exception 'zeus_spärr: bara ett bygguppdrag markerar bygget som klart';
  end if;
  if length(btrim(coalesce(p_sammanfattning, ''))) < 20 then
    raise exception 'zeus_spärr: beskriv vad som är byggt (minst 20 tecken)';
  end if;
  if (select senaste_commit from zeus_projektbyggen where project_id = t.projekt_id) is null then
    raise exception 'zeus_spärr: inget är pushat för projektet än';
  end if;
  perform set_config('zeus.projekt_fn', '1', true);
  update zeus_projektbyggen set status = 'klar', klar_at = now(), sammanfattning = left(btrim(p_sammanfattning), 2000)
   where project_id = t.projekt_id;
  perform set_config('zeus.projekt_fn', '', true);
  return jsonb_build_object('projekt_id', t.projekt_id, 'status', 'klar');
end $$;

-- Edge Function publicera har skapat Vercel-projektet och underdomänen.
create or replace function zeus_projekt_publicerad(p_projekt uuid, p_vercel text, p_url text)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Edge Function publicera registrerar publiceringen';
  end if;
  if not zeus_projekt_mandat_tillater(p_projekt, 'publicera') then
    raise exception 'zeus_spärr: projektet saknar publicera i mandatet eller är inte aktivt';
  end if;
  if coalesce(p_url, '') !~ '^https://' then
    raise exception 'zeus_spärr: adressen ska börja med https://';
  end if;
  perform set_config('zeus.projekt_fn', '1', true);
  update zeus_projektbyggen set vercel_projekt = coalesce(vercel_projekt, p_vercel), url = p_url,
         publicerad_at = coalesce(publicerad_at, now())
   where project_id = p_projekt;
  perform set_config('zeus.projekt_fn', '', true);
  return jsonb_build_object('projekt_id', p_projekt, 'url', p_url);
end $$;

-- Vad Edge Function publicera behöver: mapp, Vercel-id och domän.
create or replace function zeus_projekt_publicera_lage(p_task uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  t agent_tasks := zeus_projekt_krav_uppdrag(p_task);
begin
  if not zeus_projekt_mandat_tillater(t.projekt_id, 'publicera') then
    raise exception 'zeus_spärr: projektet saknar publicera i mandatet eller är inte aktivt';
  end if;
  return (select jsonb_build_object('projekt_id', b.project_id, 'slug', b.slug, 'vercel_projekt', b.vercel_projekt,
                                    'url', b.url, 'doman', nullif(zeus_installning('projekt.doman') #>> '{}', ''))
          from zeus_projektbyggen b where b.project_id = t.projekt_id);
end $$;

-- ================================================================ uppföljning

create view zeus_projekt_drift with (security_invoker = true) as
select p.id as project_id, p.name as projekt, p.slug, p.status as projekt_status, p.phase,
       b.status as bygg_status, b.url, b.publicerad_at, b.klar_at, b.sammanfattning,
       m.mandat, m.budget_bygge_sek, m.budget_verktyg_sek, m.budget_annonser_sek, m.budget_utskick_sek,
       round(zeus_projekt_forbrukat(p.id), 2) as forbrukat_bygge_sek,
       coalesce((select sum(e.kostnad_sek) from zeus_utskick_mejl e join zeus_utskick_mottagare x on x.id = e.mottagare_id
                 join zeus_utskick_kampanjer k on k.id = x.kampanj_id where k.project_id = p.id), 0) as forbrukat_utskick_sek,
       coalesce((select sum(r.amount_sek) from board_revenue r where r.project_id = p.id and r.kind = 'verifierad'), 0) as intakt_verifierad_sek,
       i.kort ->> 'stoppvillkor' as stoppvillkor,
       (select max(t.created_at) from agent_tasks t where t.projekt_id = p.id) as senaste_uppdrag,
       m.godkand_at
from board_projects p
join zeus_projektmandat m on m.project_id = p.id
join zeus_ideer i on i.id = m.ide_id
left join zeus_projektbyggen b on b.project_id = p.id;

-- Ägarens nödstopp och återstart för ett projekt (alla uppdrag, utskick och
-- marknadsföring kräver ett aktivt projekt).
create or replace function zeus_projekt_pausa(p_projekt uuid, p_pausa boolean)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  st text;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren pausar eller återstartar ett projekt';
  end if;
  select status into st from board_projects where id = p_projekt for update;
  if not found or not exists (select 1 from zeus_projektmandat where project_id = p_projekt) then
    raise exception 'zeus_spärr: projektet finns inte eller har inget mandat';
  end if;
  if (p_pausa and st <> 'aktiv') or (not p_pausa and st <> 'pausad') then
    raise exception 'zeus_spärr: projektet kan inte % nu', case when p_pausa then 'pausas' else 'återstartas' end;
  end if;
  update board_projects set status = case when p_pausa then 'pausad' else 'aktiv' end where id = p_projekt;
  if p_pausa then
    update agent_tasks set status = 'cancelled' where projekt_id = p_projekt and status = 'pending';
  end if;
  return jsonb_build_object('project_id', p_projekt, 'status', case when p_pausa then 'pausad' else 'aktiv' end);
end $$;

-- Veckorapporten per projekt (Markdown i agent_reports). Zeus föreslår stopp
-- när byggbudgeten nästan är slut utan verifierade intäkter.
create or replace function zeus_projektrapport_skriv(p_till date)
returns text language plpgsql security definer set search_path = public as $$
declare
  vecka text := to_char(p_till, 'IYYY-"V"IW');
  v_path text := 'docs/rapporter/projekt-' || to_char(p_till, 'IYYY-"V"IW') || '.md';
  md text := '# Projektrapport ' || to_char(p_till, 'IYYY-"V"IW') || E'\n\nSkriven av databasen. Inga modellanrop, 0 kr.\n';
  r record;
  n int := 0;
begin
  for r in select * from zeus_projekt_drift order by godkand_at loop
    n := n + 1;
    md := md || E'\n## ' || r.projekt || ' (' || coalesce(r.slug, '–') || E')\n'
       || '- Läge: projektet ' || r.projekt_status || ', bygget ' || coalesce(r.bygg_status, 'ej startat')
       || coalesce(', ' || r.url, '') || E'\n'
       || '- Bygge: ' || r.forbrukat_bygge_sek || ' av ' || r.budget_bygge_sek || E' kr\n'
       || '- Utskick: ' || r.forbrukat_utskick_sek || ' av ' || r.budget_utskick_sek || E' kr\n'
       || '- Verifierade intäkter: ' || r.intakt_verifierad_sek || E' kr\n'
       || '- Stoppvillkor: ' || coalesce(r.stoppvillkor, '–') || E'\n';
    if r.projekt_status = 'aktiv' and r.budget_bygge_sek > 0 and r.forbrukat_bygge_sek >= 0.9 * r.budget_bygge_sek
       and r.intakt_verifierad_sek = 0 then
      md := md || E'- **Förslag: stoppa.** Byggbudgeten är nästan slut och inga intäkter är verifierade. Pausa i Kommandobryggan, eller godkänn mer budget med en ny idérond.\n';
    end if;
  end loop;
  if n = 0 then
    md := md || E'\nInga godkända projekt än.\n';
  end if;
  insert into agent_reports (path, title, content)
  values (v_path, 'Projektrapport ' || vecka, md)
  on conflict (path) do update set title = excluded.title, content = excluded.content, updated_at = now();
  return v_path;
end $$;

create or replace function zeus_projektrapport_veckan()
returns text language sql security definer set search_path = public as $$
  select zeus_projektrapport_skriv((now() at time zone 'Europe/Stockholm')::date)
$$;

do $cron$ begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('zeus-projektrapport', '30 17 * * 0', 'select zeus_projektrapport_veckan()');
  end if;
end $cron$;

-- ================================================================ Zeus tak räknar inte projekten

-- Uppdrag v2.0: Zeus egen drift har taket 500 kr; projektens budgetar sätts
-- utöver det. Samma kolumner som 051, utan arbetsytan projekt.
create or replace function public.board_budget_status()
returns table (api_sek numeric, purchases_sek numeric, total_sek numeric,
               cap_sek numeric, remaining_sek numeric, blocked boolean)
language sql stable security definer set search_path = public as $$
  with tak as (select zeus_boardos_tal('boardos.manadstak_sek') as sek),
  alla as (select zeus_manad_kostnad(null)
                  - coalesce(zeus_manad_kostnad((select id from zeus_workspaces where slug = 'projekt')), 0) as sek),
  buys as (
    select coalesce(sum(l.amount_sek), 0) as sek
    from board_ledger l
    where l.kind = 'köp' and l.status in ('godkänd','bokförd')
      and l.created_at >= (date_trunc('month', now() at time zone 'Europe/Stockholm') at time zone 'Europe/Stockholm')
  )
  select alla.sek - buys.sek, buys.sek, alla.sek, tak.sek,
         greatest(tak.sek - alla.sek, 0),
         alla.sek >= tak.sek
  from alla, buys, tak;
$$;

-- ================================================================ RLS och rättigheter

alter table zeus_projektbyggen enable row level security;
create policy zeus_projektbyggen_agare on zeus_projektbyggen for select to authenticated using (public.is_admin());
revoke all on zeus_projektbyggen from anon, authenticated, service_role;
grant select on zeus_projektbyggen to authenticated, service_role;
revoke all on zeus_projekt_drift from anon, service_role;
revoke insert, update, delete, truncate, references, trigger on zeus_projekt_drift from authenticated;

revoke execute on function zeus_projektbygge_guard() from public, anon, authenticated, service_role;
revoke execute on function zeus_uppdrag_projekt_guard() from public, anon, authenticated, service_role;
revoke execute on function zeus_uppdrag_budget_guard() from public, anon, authenticated;
revoke execute on function zeus_projekt_slug(text) from public, anon, authenticated, service_role;
revoke execute on function zeus_projekt_forbrukat(uuid) from public, anon, authenticated;
revoke execute on function zeus_projekt_reserverat(uuid) from public, anon, authenticated, service_role;
revoke execute on function zeus_projekt_folj_mandat() from public, anon, authenticated, service_role;
revoke execute on function zeus_projekt_uppdrag(uuid, text) from public, anon, authenticated, service_role;
revoke execute on function zeus_projekt_dispatch() from public, anon, authenticated, service_role;
revoke execute on function zeus_projekt_krav_uppdrag(uuid) from public, anon, authenticated, service_role;
revoke execute on function zeus_projekt_lage(uuid) from public, anon, authenticated;
grant execute on function zeus_projekt_lage(uuid) to service_role;
revoke execute on function zeus_projekt_kvitto(uuid, text, text[]) from public, anon, authenticated;
grant execute on function zeus_projekt_kvitto(uuid, text, text[]) to service_role;
revoke execute on function zeus_projekt_klar(uuid, text) from public, anon, authenticated;
grant execute on function zeus_projekt_klar(uuid, text) to service_role;
revoke execute on function zeus_projekt_publicerad(uuid, text, text) from public, anon, authenticated;
grant execute on function zeus_projekt_publicerad(uuid, text, text) to service_role;
revoke execute on function zeus_projekt_publicera_lage(uuid) from public, anon, authenticated;
grant execute on function zeus_projekt_publicera_lage(uuid) to service_role;
revoke execute on function zeus_projekt_pausa(uuid, boolean) from public, anon, service_role;
grant execute on function zeus_projekt_pausa(uuid, boolean) to authenticated;
revoke execute on function zeus_projektrapport_skriv(date) from public, anon, authenticated, service_role;
revoke execute on function zeus_projektrapport_veckan() from public, anon, authenticated, service_role;
revoke execute on function public.board_budget_status() from public, anon;
