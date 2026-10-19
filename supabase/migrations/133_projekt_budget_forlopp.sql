-- 133: ägaren höjer ett projekts byggbudget, och Kommandobryggan visar förlopp, estimat
-- och vad som återstår (Tobias 2026-10-19: "jag vill kunna ändra så att budgeten ökas och
-- att zeus visar en trolig budgetestimering ... följa vad som händer och vad som byggts och
-- vad som är kvar").
--
-- Mandatet (073) ändras aldrig: "mer pengar kräver ett nytt godkännande". En höjning är
-- därför ett eget, nytt ägarbeslut som läggs till:
--   zeus_projekt_budgethojningar   Ägarens höjningar av byggbudgeten. Bara ny rad; ändras
--                                  eller tas aldrig bort.
--   zeus_projekt_hoj_budget        Bara ägaren. Beloppet läggs till och arbetsytan projekt får
--                                  samma tillskott i månadstaket, som vid godkännandet (081).
--   zeus_projekt_bygg_budget(p)    Mandatets byggbudget plus höjningarna. zeus_projekt_uppdrag,
--                                  zeus_projekt_lage och vyn zeus_projekt_drift använder den;
--                                  utan höjningar är allt som förut.
--   zeus_projekt_scope             Ägarens scope: komponenter i systemkartan som ligger utanför
--                                  bygget och en instruktion. Bara ny rad; den senaste gäller.
--                                  zeus_projekt_lage ger den till agenten (agarens_scope), och
--                                  estimatet räknar inte med komponenterna utanför scope.
--   zeus_projekt_satt_scope        Bara ägaren.
--   zeus_projekt_forlopp           Vy per projekt: byggda och misslyckade uppdrag, kostnad per
--                                  uppdrag, systemkartans komponenter (finns, delvis, saknas),
--                                  uppskattat antal uppdrag kvar och en trolig totalkostnad.
--
-- Estimatet är medvetet enkelt och står som en uppskattning i Kommandobryggan:
--   uppdrag kvar = 0 när bygget är klart, annars delvis + saknas i senaste systemkartan (minst 1);
--   kostnad per uppdrag = snittet för projektets slutförda byggen, annars uppdragstaket
--   (projekt.uppdrag_budget_sek); trolig total = förbrukat + uppdrag kvar × kostnad per uppdrag.
-- Vyn säger också när ägaren måste agera: budgeten räcker inte till nästa bygge, den troliga
-- totalen överstiger budgeten, eller senaste bygget stoppades av kostnadstaket. Översiktens
-- "Kräver åtgärd" visar det med valen höj budgeten eller minska scope.
-- Inga data tas bort eller skrivs över.

create table if not exists zeus_projekt_budgethojningar (
  id bigint generated always as identity primary key,
  project_id uuid not null references board_projects (id),
  belopp_sek numeric(10,2) not null check (belopp_sek > 0 and belopp_sek <= 5000),
  motivering text not null check (length(btrim(motivering)) between 3 and 500),
  created_at timestamptz not null default now()
);
create index if not exists zeus_projekt_budgethojningar_projekt on zeus_projekt_budgethojningar (project_id);
comment on table zeus_projekt_budgethojningar is
  'Ägarens höjningar av ett projekts byggbudget (133). Bara ny rad; ändras eller tas aldrig bort. Mandatet (073) är oförändrat.';

create or replace function zeus_projekt_budgethojning_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op <> 'INSERT' then
    raise exception 'zeus_spärr: en budgethöjning ändras eller tas aldrig bort';
  end if;
  if zeus_request_role() <> '' and coalesce(current_setting('zeus.projekt_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: budgeten höjs bara med zeus_projekt_hoj_budget';
  end if;
  return new;
end $$;
drop trigger if exists zeus_projekt_budgethojning_guard on zeus_projekt_budgethojningar;
create trigger zeus_projekt_budgethojning_guard before insert or update or delete on zeus_projekt_budgethojningar
  for each row execute function zeus_projekt_budgethojning_guard();
revoke execute on function zeus_projekt_budgethojning_guard() from public, anon, authenticated;

alter table zeus_projekt_budgethojningar enable row level security;
drop policy if exists zeus_projekt_budgethojningar_agare on zeus_projekt_budgethojningar;
create policy zeus_projekt_budgethojningar_agare on zeus_projekt_budgethojningar
  for select to authenticated using (public.is_admin());
revoke all on zeus_projekt_budgethojningar from public, anon, authenticated, service_role;
grant select on zeus_projekt_budgethojningar to authenticated, service_role;

create or replace function zeus_projekt_bygg_budget(p_projekt uuid)
returns numeric language sql stable security definer set search_path = public as $$
  select m.budget_bygge_sek + coalesce((select sum(h.belopp_sek) from zeus_projekt_budgethojningar h
                                        where h.project_id = m.project_id), 0)
  from zeus_projektmandat m where m.project_id = p_projekt
$$;
revoke execute on function zeus_projekt_bygg_budget(uuid) from public, anon, authenticated;
grant execute on function zeus_projekt_bygg_budget(uuid) to service_role;

create or replace function zeus_projekt_hoj_budget(p_projekt uuid, p_belopp_sek numeric, p_motivering text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_mandat boolean;
  v_status text;
  v_ny numeric;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren höjer ett projekts budget';
  end if;
  select true, p.status into v_mandat, v_status
    from zeus_projektmandat m join board_projects p on p.id = m.project_id where m.project_id = p_projekt;
  if v_mandat is null then
    raise exception 'zeus_spärr: projektet har inget godkänt mandat';
  end if;
  if v_status = 'dödad' then
    raise exception 'zeus_spärr: projektet är avslutat';
  end if;
  if p_belopp_sek is null or p_belopp_sek <= 0 or p_belopp_sek > 5000 then
    raise exception 'zeus_spärr: höj med 1–5000 kr åt gången';
  end if;
  if length(btrim(coalesce(p_motivering, ''))) < 3 then
    raise exception 'zeus_spärr: skriv varför budgeten höjs';
  end if;
  perform set_config('zeus.projekt_fn', '1', true);
  insert into zeus_projekt_budgethojningar (project_id, belopp_sek, motivering)
  values (p_projekt, round(p_belopp_sek, 2), left(btrim(p_motivering), 500));
  perform set_config('zeus.projekt_fn', '', true);
  -- Som vid godkännandet (081): arbetsytan projekt får samma tillskott i månadstaket.
  update zeus_workspaces set monthly_budget_sek = monthly_budget_sek + round(p_belopp_sek, 2) where slug = 'projekt';
  v_ny := zeus_projekt_bygg_budget(p_projekt);
  insert into agent_events (event_type, data)
  values ('projekt_budget_hojd', jsonb_build_object('project_id', p_projekt, 'belopp_sek', round(p_belopp_sek, 2), 'ny_budget_sek', v_ny));
  return jsonb_build_object('project_id', p_projekt, 'belopp_sek', round(p_belopp_sek, 2), 'budget_bygge_sek', v_ny);
end $$;
revoke execute on function zeus_projekt_hoj_budget(uuid, numeric, text) from public, anon, service_role;
grant execute on function zeus_projekt_hoj_budget(uuid, numeric, text) to authenticated;

-- ================================================================ ägarens scope

create table if not exists zeus_projekt_scope (
  id bigint generated always as identity primary key,
  project_id uuid not null references board_projects (id),
  utanfor_scope text[] not null default '{}' check (cardinality(utanfor_scope) <= 40),
  instruktion text check (instruktion is null or length(instruktion) <= 1000),
  created_at timestamptz not null default now()
);
create index if not exists zeus_projekt_scope_projekt on zeus_projekt_scope (project_id, id desc);
comment on table zeus_projekt_scope is
  'Ägarens scope per projekt (133): komponenter utanför bygget och en instruktion. Bara ny rad; den senaste gäller.';

create or replace function zeus_projekt_scope_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op <> 'INSERT' then
    raise exception 'zeus_spärr: ett scopebeslut ändras eller tas aldrig bort; spara ett nytt';
  end if;
  if zeus_request_role() <> '' and coalesce(current_setting('zeus.projekt_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: scope sätts bara med zeus_projekt_satt_scope';
  end if;
  return new;
end $$;
drop trigger if exists zeus_projekt_scope_guard on zeus_projekt_scope;
create trigger zeus_projekt_scope_guard before insert or update or delete on zeus_projekt_scope
  for each row execute function zeus_projekt_scope_guard();
revoke execute on function zeus_projekt_scope_guard() from public, anon, authenticated;

alter table zeus_projekt_scope enable row level security;
drop policy if exists zeus_projekt_scope_agare on zeus_projekt_scope;
create policy zeus_projekt_scope_agare on zeus_projekt_scope for select to authenticated using (public.is_admin());
revoke all on zeus_projekt_scope from public, anon, authenticated, service_role;
grant select on zeus_projekt_scope to authenticated, service_role;

create or replace function zeus_projekt_satt_scope(p_projekt uuid, p_utanfor_scope text[], p_instruktion text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_utanfor text[];
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren sätter ett projekts scope';
  end if;
  if not exists (select 1 from zeus_projektmandat where project_id = p_projekt) then
    raise exception 'zeus_spärr: projektet har inget godkänt mandat';
  end if;
  select coalesce(array_agg(distinct left(btrim(x), 120)) filter (where length(btrim(x)) > 0), '{}')
    into v_utanfor from unnest(coalesce(p_utanfor_scope, '{}')) x;
  if cardinality(v_utanfor) > 40 then
    raise exception 'zeus_spärr: högst 40 komponenter utanför scope';
  end if;
  if length(coalesce(p_instruktion, '')) > 1000 then
    raise exception 'zeus_spärr: instruktionen får vara högst 1000 tecken';
  end if;
  perform set_config('zeus.projekt_fn', '1', true);
  insert into zeus_projekt_scope (project_id, utanfor_scope, instruktion)
  values (p_projekt, v_utanfor, nullif(btrim(coalesce(p_instruktion, '')), ''));
  perform set_config('zeus.projekt_fn', '', true);
  insert into agent_events (event_type, data)
  values ('projekt_scope_satt', jsonb_build_object('project_id', p_projekt, 'utanfor_scope', to_jsonb(v_utanfor)));
  return jsonb_build_object('project_id', p_projekt, 'utanfor_scope', to_jsonb(v_utanfor),
                            'instruktion', nullif(btrim(coalesce(p_instruktion, '')), ''));
end $$;
revoke execute on function zeus_projekt_satt_scope(uuid, text[], text) from public, anon, service_role;
grant execute on function zeus_projekt_satt_scope(uuid, text[], text) to authenticated;

-- ================================================================ byggbudgeten används överallt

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
  kvar := zeus_projekt_bygg_budget(p_projekt) - zeus_projekt_forbrukat(p_projekt) - zeus_projekt_reserverat(p_projekt);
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


create or replace function zeus_projekt_lage(p_task uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  t agent_tasks := zeus_projekt_krav_uppdrag(p_task);
begin
  return (
    select jsonb_build_object(
      'projekt_id', p.id, 'namn', p.name, 'slug', b.slug, 'typ', t.projekt_typ, 'status', b.status,
      'url', b.url, 'domän', nullif(zeus_installning('projekt.doman') #>> '{}', ''),
      'mandat', to_jsonb(m.mandat), 'budget_bygge_sek', zeus_projekt_bygg_budget(p.id),
      'agarens_scope', (select jsonb_build_object('utanfor_scope', to_jsonb(sc.utanfor_scope), 'instruktion', sc.instruktion,
                                                  'satt', sc.created_at)
                        from zeus_projekt_scope sc where sc.project_id = p.id order by sc.id desc limit 1),
      'forbrukat_sek', round(zeus_projekt_forbrukat(p.id), 2), 'uppdragets_budget_sek', t.budget_sek,
      'ide', i.kort, 'board_utlatande', left(bd.utlatande, 4000), 'sammanfattning', b.sammanfattning,
      -- 118: ägarens låsta kriterier och designreferens; bygget ska uppfylla dem och granskaren pröva dem.
      'acceptanskriterier', m.acceptanskriterier, 'designreferens', m.designreferens,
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


create or replace view zeus_projekt_drift with (security_invoker = true) as
select p.id as project_id, p.name as projekt, p.slug, p.status as projekt_status, p.phase,
       b.status as bygg_status, b.url, b.publicerad_at, b.klar_at, b.sammanfattning,
       m.mandat,
       -- 133: byggbudgeten är mandatets belopp plus ägarens höjningar.
       (m.budget_bygge_sek + coalesce((select sum(h.belopp_sek) from zeus_projekt_budgethojningar h where h.project_id = p.id), 0))::numeric(10,2)
         as budget_bygge_sek,
       m.budget_verktyg_sek, m.budget_annonser_sek, m.budget_utskick_sek,
       zeus_agare_projekt_forbrukat(p.id) as forbrukat_bygge_sek,
       coalesce((select sum(e.kostnad_sek) from zeus_utskick_mejl e join zeus_utskick_mottagare x on x.id = e.mottagare_id
                 join zeus_utskick_kampanjer k on k.id = x.kampanj_id where k.project_id = p.id), 0) as forbrukat_utskick_sek,
       coalesce((select sum(r.amount_sek) from board_revenue r where r.project_id = p.id and r.kind = 'verifierad'), 0) as intakt_verifierad_sek,
       i.kort ->> 'stoppvillkor' as stoppvillkor,
       (select max(t.created_at) from agent_tasks t where t.projekt_id = p.id) as senaste_uppdrag,
       m.godkand_at,
       coalesce((select sum(a.belopp_sek) from zeus_projekt_annonser a where a.project_id = p.id), 0) as bokat_annonser_sek,
       (select count(*) from zeus_projekt_erbjudanden e where e.project_id = p.id) as erbjudanden
from board_projects p
join zeus_projektmandat m on m.project_id = p.id
join zeus_ideer i on i.id = m.ide_id
left join zeus_projektbyggen b on b.project_id = p.id;


-- ================================================================ förlopp och estimat

create or replace view zeus_projekt_forlopp with (security_invoker = true) as
with u as (
  select t.projekt_id,
         count(*) filter (where t.projekt_typ = 'bygg') as bygg_uppdrag,
         count(*) filter (where t.projekt_typ = 'bygg' and t.status = 'completed') as bygg_klara,
         count(*) filter (where t.projekt_typ = 'bygg' and t.status = 'failed') as bygg_misslyckade,
         count(*) filter (where t.status in ('pending', 'claimed', 'running')) as pagaende,
         avg(t.cost_sek) filter (where t.projekt_typ = 'bygg' and t.status = 'completed' and t.cost_sek > 0) as snitt_per_bygg_sek,
         max(coalesce(t.completed_at, t.created_at)) as senast
  from agent_tasks t where t.projekt_id is not null group by t.projekt_id
), k as (
  select distinct on (s.project_id) s.project_id, s.karta, s.created_at
  from zeus_systemkartor s where s.project_id is not null order by s.project_id, s.version desc
), sc as (
  select distinct on (x.project_id) x.project_id, x.utanfor_scope, x.instruktion
  from zeus_projekt_scope x order by x.project_id, x.id desc
), kk as (
  select k.project_id, k.created_at as karta_ritad_at,
         count(*) filter (where c ->> 'status' = 'finns') as komponenter_finns,
         count(*) filter (where c ->> 'status' = 'delvis') as komponenter_delvis,
         count(*) filter (where c ->> 'status' = 'saknas') as komponenter_saknas,
         coalesce(jsonb_agg(jsonb_build_object('namn', c ->> 'namn', 'status', c ->> 'status', 'atgard', c ->> 'atgard')
                            order by case c ->> 'status' when 'saknas' then 0 when 'delvis' then 1 else 2 end)
                  filter (where c ->> 'status' in ('delvis', 'saknas')), '[]'::jsonb) as kvar
  from k
  left join sc on sc.project_id = k.project_id
  cross join lateral jsonb_array_elements(coalesce(k.karta -> 'komponenter', '[]'::jsonb)) c
  where not (coalesce(c ->> 'namn', '') = any(coalesce(sc.utanfor_scope, '{}')))
  group by k.project_id, k.created_at
), base as (
  select p.id as project_id, p.name as projekt, b.status as bygg_status, b.url,
         m.budget_bygge_sek + coalesce((select sum(h.belopp_sek) from zeus_projekt_budgethojningar h where h.project_id = p.id), 0)
           as budget_bygge_sek,
         coalesce((select sum(h.belopp_sek) from zeus_projekt_budgethojningar h where h.project_id = p.id), 0) as hojningar_sek,
         zeus_agare_projekt_forbrukat(p.id) as forbrukat_bygge_sek,
         coalesce(u.bygg_uppdrag, 0) as bygg_uppdrag, coalesce(u.bygg_klara, 0) as bygg_klara,
         coalesce(u.bygg_misslyckade, 0) as bygg_misslyckade, coalesce(u.pagaende, 0) as pagaende,
         round(u.snitt_per_bygg_sek, 2) as snitt_per_bygg_sek, u.senast,
         kk.karta_ritad_at, coalesce(kk.komponenter_finns, 0) as komponenter_finns,
         coalesce(kk.komponenter_delvis, 0) as komponenter_delvis, coalesce(kk.komponenter_saknas, 0) as komponenter_saknas,
         coalesce(kk.kvar, '[]'::jsonb) as kvar,
         coalesce((select (x.varde #>> '{}')::numeric from zeus_installningar x where x.nyckel = 'projekt.uppdrag_budget_sek'), 25)
           as uppdrag_tak_sek,
         coalesce(to_jsonb(sc.utanfor_scope), '[]'::jsonb) as utanfor_scope, sc.instruktion as scope_instruktion,
         (select left(t.error, 300) from agent_tasks t where t.projekt_id = p.id and t.projekt_typ = 'bygg' and t.status = 'failed'
           order by t.created_at desc limit 1) as senaste_fel,
         -- Ett bygge som stoppades av kostnaden, utan något lyckat bygge efter det.
         exists (select 1 from agent_tasks f where f.projekt_id = p.id and f.projekt_typ = 'bygg' and f.status = 'failed'
                   and (f.error ilike '%budget%' or f.error ilike '%402%' or f.error ilike '%taket%')
                   and not exists (select 1 from agent_tasks c where c.projekt_id = p.id and c.projekt_typ = 'bygg'
                                     and c.status = 'completed' and c.created_at > f.created_at)) as stoppad_av_kostnad
  from board_projects p
  join zeus_projektmandat m on m.project_id = p.id
  left join zeus_projektbyggen b on b.project_id = p.id
  left join u on u.projekt_id = p.id
  left join kk on kk.project_id = p.id
  left join sc on sc.project_id = p.id
  where public.is_admin()
), est as (
  select base.*,
         case when bygg_status = 'klar' then 0 else greatest(1, komponenter_delvis + komponenter_saknas) end as uppdrag_kvar_uppskattning,
         coalesce(snitt_per_bygg_sek, uppdrag_tak_sek) as kostnad_per_uppdrag_uppskattning,
         round(budget_bygge_sek - coalesce(forbrukat_bygge_sek, 0), 2) as budget_kvar_sek
  from base
)
select est.*,
       round(coalesce(forbrukat_bygge_sek, 0) + uppdrag_kvar_uppskattning * kostnad_per_uppdrag_uppskattning, 2) as trolig_total_sek,
       -- Ägaren måste agera: höj budgeten eller minska scope.
       case when bygg_status = 'klar' then null
            when stoppad_av_kostnad then 'Senaste bygget stoppades av kostnadstaket.'
            when budget_kvar_sek < 1 then 'Budgeten räcker inte till nästa bygge.'
            when coalesce(forbrukat_bygge_sek, 0) + uppdrag_kvar_uppskattning * kostnad_per_uppdrag_uppskattning > budget_bygge_sek
              then 'Den troliga totalen är högre än budgeten.'
       end as kraver_atgard
from est;
comment on view zeus_projekt_forlopp is
  'Förlopp och estimat per projekt (133): byggen, kostnad per bygge, systemkartans komponenter, uppdrag kvar och trolig totalkostnad. Bara ägaren.';
revoke all on zeus_projekt_forlopp from public, anon;
grant select on zeus_projekt_forlopp to authenticated;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_projekt_budget_forlopp();  Allt rullas tillbaka.
create or replace function zeus_selftest_projekt_budget_forlopp()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  other_claims text := '{"role":"authenticated","email":"nagon.annan@example.com","sub":"11111111-1111-1111-1111-111111111111"}';
  kort jsonb := jsonb_build_object(
    'problem', 'Frisörer tappar bokningar.', 'malgrupp', 'Svenska frisörsalonger',
    'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Frågor i forum', 'kalla', 'forum', 'url', 'https://example.com/a')),
    'konkurrenter', 'Två verktyg', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Få köpare',
    'stoppvillkor', 'Ingen försäljning efter 300 kr');
  svar jsonb; ide uuid; rad uuid; v_sha text; pid uuid; tid uuid; ws_budget numeric; f record;
  m1 text; m2 text; m3 text; m4 text; m5 text;
begin
  begin
    ws_budget := (select monthly_budget_sek from zeus_workspaces where slug = 'projekt');
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_skapa('Bokningsapp för frisörer 133', kort, null);
    ide := (svar ->> 'ide_id')::uuid; rad := (svar ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = rad;
    select x.sha into v_sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1;
    perform set_config('request.jwt.claims', owner_claims, true);
    -- En byggbudget under en krona: inget bygguppdrag kan skapas förrän budgeten höjs.
    svar := zeus_ide_godkann(ide, v_sha, 0.5, 0, 0, array['publicera'], null, 0);
    pid := (svar ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);

    -- 1. Ägarens höjning läggs till mandatet, arbetsytans tak och driftvyn, och loggas.
    perform set_config('request.jwt.claims', owner_claims, true);
    if exists (select 1 from agent_tasks where projekt_id = pid and projekt_typ = 'bygg') then
      m1 := 'ett bygguppdrag skapades trots att budgeten inte räckte';
    elsif (select kraver_atgard from zeus_projekt_forlopp where project_id = pid) is distinct from 'Budgeten räcker inte till nästa bygge.' then
      m1 := 'förloppet bad inte ägaren agera när budgeten inte räckte';
    else
      perform set_config('request.jwt.claims', owner_claims, true);
      svar := zeus_projekt_hoj_budget(pid, 49.5, 'Mer budget för att bygga klart');
      if (svar ->> 'budget_bygge_sek')::numeric <> 50 then
        m1 := 'höjningen gav fel budget: ' || svar::text;
      elsif (select budget_bygge_sek from zeus_projekt_drift where project_id = pid) <> 50 then
        m1 := 'driftvyn visar inte den höjda budgeten';
      elsif (select budget_bygge_sek from zeus_projektmandat where project_id = pid) <> 0.5 then
        m1 := 'mandatet ändrades';
      end if;
      perform set_config('request.jwt.claims', '', true);
      if m1 is null and (select monthly_budget_sek from zeus_workspaces where slug = 'projekt') <> ws_budget + 0.5 + 49.5 then
        m1 := 'arbetsytan projekt fick inte höjningen';
      elsif m1 is null and not exists (select 1 from agent_events where event_type = 'projekt_budget_hojd' and data ->> 'project_id' = pid::text) then
        m1 := 'höjningen loggades inte';
      end if;
    end if;

    -- 2. Den höjda budgeten gäller när bygguppdrag skapas.
    tid := zeus_projekt_uppdrag(pid, 'bygg');
    if tid is null then
      m2 := 'inget bygguppdrag skapades efter höjningen';
    elsif (select budget_sek from agent_tasks where id = tid) <> 25 then
      m2 := 'bygguppdraget fick fel budget';
    end if;

    -- 3. Förloppet visar byggen, kostnad per bygge och ett estimat.
    perform set_config('request.jwt.claims', owner_claims, true);
    select * into f from zeus_projekt_forlopp where project_id = pid;
    if f.project_id is null or f.bygg_uppdrag <> 1 or f.pagaende <> 1 or f.uppdrag_kvar_uppskattning <> 1
       or f.kostnad_per_uppdrag_uppskattning <> 25 or f.budget_bygge_sek <> 50 or f.hojningar_sek <> 49.5 then
      m3 := 'förloppet före första bygget är fel: ' || coalesce(row_to_json(f)::text, 'ingen rad');
    end if;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', completed_at = now(), cost_sek = 4 where id = tid;
    perform set_config('request.jwt.claims', owner_claims, true);
    select * into f from zeus_projekt_forlopp where project_id = pid;
    if m3 is null and (f.bygg_klara <> 1 or f.kostnad_per_uppdrag_uppskattning <> 4
                       or f.trolig_total_sek <> round(coalesce(f.forbrukat_bygge_sek, 0) + 4, 2)) then
      m3 := 'förloppet efter första bygget är fel: ' || row_to_json(f)::text;
    end if;

    -- 5. Ägarens scope når agentens underlag, och ett bygge som stoppas av kostnaden kräver åtgärd.
    svar := zeus_projekt_satt_scope(pid, array['Nyhetsbrev', ' ', 'Nyhetsbrev'], 'Bara landningssidan och betalningen');
    if (svar -> 'utanfor_scope') <> '["Nyhetsbrev"]'::jsonb then
      m5 := 'scopet sparades fel: ' || svar::text;
    elsif (select utanfor_scope from zeus_projekt_forlopp where project_id = pid) <> '["Nyhetsbrev"]'::jsonb then
      m5 := 'förloppet visar inte scopet';
    end if;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status, error)
    values ('[TEXTLÄGE] [PROJEKT] selftest 133', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 25, pid, 'bygg',
            'running', null) returning id into tid;
    perform set_config('zeus.projekt_fn', '', true);
    if m5 is null and (zeus_projekt_lage(tid) -> 'agarens_scope' ->> 'instruktion') is distinct from 'Bara landningssidan och betalningen' then
      m5 := 'agentens underlag saknar ägarens scope';
    end if;
    update agent_tasks set status = 'failed', completed_at = now(), error = 'växeln HTTP 402 budget_spärr: uppdragets tak är nått' where id = tid;
    perform set_config('request.jwt.claims', owner_claims, true);
    if m5 is null and (select kraver_atgard from zeus_projekt_forlopp where project_id = pid) is distinct from 'Senaste bygget stoppades av kostnadstaket.' then
      m5 := 'ett bygge som stoppades av kostnaden krävde ingen åtgärd';
    end if;
    perform set_config('request.jwt.claims', other_claims, true);
    begin
      perform zeus_projekt_satt_scope(pid, array['Allt'], 'Någon annan');
      m5 := coalesce(m5, 'någon annan satte scope');
    exception when others then null;
    end;

    -- 4. Bara ägaren höjer, med rimligt belopp och motivering; höjningar ändras aldrig.
    perform set_config('request.jwt.claims', other_claims, true);
    begin
      perform zeus_projekt_hoj_budget(pid, 10, 'Någon annan försöker');
      m4 := 'någon annan än ägaren höjde budgeten';
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_projekt_hoj_budget(pid, 0, 'Noll kronor');
      m4 := coalesce(m4, 'en höjning med 0 kr godtogs');
    exception when others then null;
    end;
    begin
      perform zeus_projekt_hoj_budget(pid, 6000, 'För mycket på en gång');
      m4 := coalesce(m4, 'en höjning över 5000 kr godtogs');
    exception when others then null;
    end;
    begin
      perform zeus_projekt_hoj_budget(pid, 10, '');
      m4 := coalesce(m4, 'en höjning utan motivering godtogs');
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', other_claims, true);
    if exists (select 1 from zeus_projekt_forlopp where project_id = pid) then
      m4 := coalesce(m4, 'någon annan såg förloppet');
    end if;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      update zeus_projekt_budgethojningar set belopp_sek = 1 where project_id = pid;
      if found then m4 := coalesce(m4, 'en höjning kunde ändras'); end if;
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', '', true);
    begin
      delete from zeus_projekt_budgethojningar where project_id = pid;
      m4 := coalesce(m4, 'en höjning kunde tas bort');
    exception when others then null;
    end;
    if has_function_privilege('anon', 'zeus_projekt_hoj_budget(uuid, numeric, text)', 'execute')
       or has_function_privilege('authenticated', 'zeus_projekt_bygg_budget(uuid)', 'execute')
       or has_table_privilege('anon', 'zeus_projekt_forlopp', 'select')
       or has_table_privilege('authenticated', 'zeus_projekt_budgethojningar', 'insert')
       or has_table_privilege('authenticated', 'zeus_projekt_scope', 'insert')
       or has_function_privilege('anon', 'zeus_projekt_satt_scope(uuid, text[], text)', 'execute') then
      m4 := coalesce(m4, 'rättigheterna är fel');
    end if;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      m1 := coalesce(m1, sqlerrm); m2 := coalesce(m2, sqlerrm); m3 := coalesce(m3, sqlerrm); m4 := coalesce(m4, sqlerrm);
      m5 := coalesce(m5, sqlerrm);
    end if;
  end;
  perform set_config('request.jwt.claims', '', true);

  test := 'ägarens höjning läggs till mandatet, arbetsytans tak och driftvyn, och loggas; mandatet är oförändrat';
  ok := m1 is null; detalj := coalesce(m1, 'ok'); return next;
  test := 'den höjda budgeten gäller när bygguppdrag skapas';
  ok := m2 is null; detalj := coalesce(m2, 'ok'); return next;
  test := 'förloppet visar byggen, kostnad per bygge och ett estimat';
  ok := m3 is null; detalj := coalesce(m3, 'ok'); return next;
  test := 'bara ägaren höjer, med rimligt belopp och motivering; höjningar ändras aldrig och bara ägaren ser förloppet';
  ok := m4 is null; detalj := coalesce(m4, 'ok'); return next;
  test := 'ägarens scope når agentens underlag; ett bygge som stoppas av kostnaden kräver åtgärd';
  ok := m5 is null; detalj := coalesce(m5, 'ok'); return next;
end $$;

revoke all on function zeus_selftest_projekt_budget_forlopp() from public, anon, authenticated, service_role;
