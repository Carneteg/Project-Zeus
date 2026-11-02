-- 196: Kommandobryggan v3 skiva 5, cellens Arbetsrum (Tobias 2026-11-02: "kör skiva 5"): trådar och samtal
-- per cell. Ägaren skriver i en tråd i ett av fyra lägen. Beställ och Planera skapar arbete, Fråga och Felsök
-- skapar en fråga som Zeus-dialogen besvarar i tråden. Ingen ny kö byggs: arbetet går genom vägar som redan
-- finns, och kostnaden läses ur källor som redan finns.
--
--   Beställ  -> zeus_projekt_lagg_till (143): ett tillägg i projektets krav, som dispatchen gör till
--               bygguppdrag (agent_tasks) med samma kontroller som förut (mandat, kvot, budget, nödstopp).
--   Planera  -> samma planeringsuppdrag som zeus_byggplan_planera (189) skapar varje timme, men för den här
--               cellen och nu: målet är zeus_byggplan_planeringsmal (189) med ägarens önskemål, och svaret
--               blir ett planförslag och en fråga i beslutskön genom 189:s trigger zeus_byggplan_ur_uppdrag.
--   Fråga, Felsök -> en fråga i tråden. Zeus-dialogen (Edge Function zeus-dialog) svarar med cellens
--               kontext och trådens historik och lägger in svaret med zeus_trad_svara.
--
-- Ett meddelande kan länkas till en milstolpe (zeus_milstolpar, 195) eller en byggorder (zeus_byggorder, 185).
-- Kostnad per körning: vyn zeus_trad_korningar läser uppdragen (agent_tasks), växelns anrop (zeus_vaxel_log,
-- per uppdrag eller per dialogens trace_id) och molnkörningarna (zeus_moln_korningar). Inget dubbleras.
-- Inga befintliga data, kolumner eller värden ändras; zeus_agarbeslut rörs inte.
--
--   zeus_tradar                       cellens trådar (bara ägaren läser)
--   zeus_meddelanden                  trådens meddelanden: ägarens och Zeus svar (bara ägaren läser)
--   zeus_trad_status, zeus_trad_meddelanden,
--   zeus_trad_korningar               vyerna (security_invoker) som Arbetsrum läser
--   zeus_trad_skapa, zeus_trad_skicka bara ägaren
--   zeus_trad_svara                   bara agenter (Zeus-dialogen): svaret på ägarens fråga
--   zeus_selftest_arbetsrum()         prov, allt rullas tillbaka

-- ================================================================ tabeller

create table if not exists zeus_tradar (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references board_projects(id) on delete cascade,
  titel text not null check (length(titel) between 3 and 200),
  status text not null default 'oppen' check (status in ('oppen', 'arkiverad')),
  skapad_at timestamptz not null default now(),
  unique (id, project_id)
);
create index if not exists zeus_tradar_projekt on zeus_tradar (project_id, skapad_at);

-- project_id följer tråden (sammansatt främmande nyckel): ett meddelande kan aldrig hamna i en annan cell än
-- sin tråd. lage är ägarens val; Zeus svar får frågans läge. svar_till: Zeus svar på en fråga, högst ett per fråga.
create table if not exists zeus_meddelanden (
  id uuid primary key default gen_random_uuid(),
  trad_id uuid not null,
  project_id uuid not null,
  request_id uuid unique,
  roll text not null check (roll in ('agaren', 'zeus')),
  lage text not null check (lage in ('bestall', 'planera', 'felsok', 'fraga')),
  text text not null check (length(text) between 1 and 20000),
  svar_till uuid references zeus_meddelanden(id) on delete cascade,
  milstolpe_id uuid references zeus_milstolpar(id) on delete set null,
  byggorder_id uuid references zeus_byggorder(id) on delete set null,
  tillagg_id bigint references zeus_projekt_tillagg(id) on delete set null,
  task_id uuid references agent_tasks(id) on delete set null,
  trace_id text check (trace_id is null or trace_id ~ '^[A-Za-z0-9._:-]{8,100}$'),
  skapad_at timestamptz not null default now(),
  foreign key (trad_id, project_id) references zeus_tradar(id, project_id) on delete cascade,
  check ((roll = 'agaren') = (svar_till is null)),
  check ((roll = 'agaren') = (request_id is not null)),
  check (roll = 'zeus' or length(text) between 3 and 4000),
  check (roll = 'agaren' or (tillagg_id is null and task_id is null)),
  check (tillagg_id is null or lage = 'bestall'),
  check (task_id is null or lage = 'planera')
);
create index if not exists zeus_meddelanden_trad on zeus_meddelanden (trad_id, skapad_at);
create unique index if not exists zeus_meddelanden_ett_svar on zeus_meddelanden (svar_till) where svar_till is not null;
create index if not exists zeus_meddelanden_task on zeus_meddelanden (task_id) where task_id is not null;
create index if not exists zeus_meddelanden_tillagg on zeus_meddelanden (tillagg_id) where tillagg_id is not null;
create index if not exists zeus_meddelanden_trace on zeus_meddelanden (trace_id) where trace_id is not null;

alter table zeus_tradar enable row level security;
alter table zeus_meddelanden enable row level security;
drop policy if exists zeus_tradar_agaren_laser on zeus_tradar;
create policy zeus_tradar_agaren_laser on zeus_tradar for select to authenticated using (public.is_admin());
drop policy if exists zeus_meddelanden_agaren_laser on zeus_meddelanden;
create policy zeus_meddelanden_agaren_laser on zeus_meddelanden for select to authenticated using (public.is_admin());
revoke all on zeus_tradar, zeus_meddelanden from public, anon, authenticated;
grant select on zeus_tradar, zeus_meddelanden to authenticated;

-- ================================================================ vyerna

-- En rad per meddelande med länkarna utskrivna. status: skickat (Beställ/Planera), vantar_svar eller besvarad
-- (Fråga/Felsök) och svar (Zeus svar). tillagg_status är tilläggets senaste händelse (143).
create or replace view zeus_trad_meddelanden with (security_invoker = true) as
select m.id as meddelande_id, m.trad_id, m.project_id, m.roll, m.lage, m.text, m.svar_till,
       case when m.roll = 'zeus' then 'svar'
            when m.lage in ('fraga', 'felsok') then
              case when exists (select 1 from zeus_meddelanden s where s.svar_till = m.id) then 'besvarad' else 'vantar_svar' end
            else 'skickat' end as status,
       m.milstolpe_id, ms.titel as milstolpe, m.byggorder_id, o.titel as byggorder, o.status as byggorder_status,
       m.tillagg_id, case when m.tillagg_id is not null then coalesce(h.status, 'mottagen') end as tillagg_status,
       m.task_id, m.trace_id, m.skapad_at
  from zeus_meddelanden m
  left join zeus_milstolpar ms on ms.id = m.milstolpe_id
  left join zeus_byggorder o on o.id = m.byggorder_id
  left join lateral (select x.status from zeus_projekt_tillagg_handelser x where x.tillagg_id = m.tillagg_id
                      order by x.id desc limit 1) h on true;

-- En rad per meddelande och körning. kalla: uppdrag (agent_tasks, kostnad ur växelns anrop för uppdraget,
-- annars uppdragets cost_sek, samma regel som zeus_kostnadsposter i 192), moln (GitHub-minuter, räknas inte
-- mot budgeten) och dialog (växelns anrop med svarets trace_id). via: planering (meddelandets eget uppdrag),
-- tillagg (uppdrag som tillägget gav) eller byggorder (den länkade orderns uppdrag).
create or replace view zeus_trad_korningar with (security_invoker = true) as
with lank as (
  select m.id as meddelande_id, m.trad_id, m.project_id, m.task_id, 'planering'::text as via
    from zeus_meddelanden m where m.task_id is not null
  union
  select m.id, m.trad_id, m.project_id, h.task_id, 'tillagg'
    from zeus_meddelanden m join zeus_projekt_tillagg_handelser h on h.tillagg_id = m.tillagg_id
   where h.task_id is not null
  union
  select m.id, m.trad_id, m.project_id, o.task_id, 'byggorder'
    from zeus_meddelanden m join zeus_byggorder o on o.id = m.byggorder_id
   where o.task_id is not null
)
select l.meddelande_id, l.trad_id, l.project_id, 'uppdrag'::text as kalla, l.via, t.id::text as korning_id,
       t.id as task_id, t.status, coalesce(v.kostnad, t.cost_sek) as kostnad_sek, true as i_budget,
       v.modell, coalesce(v.anrop, 0)::int as anrop,
       coalesce(t.started_at, t.claimed_at, t.created_at) as startad_at, t.completed_at as klar_at
  from lank l join agent_tasks t on t.id = l.task_id
  left join lateral (select sum(x.kostnad_sek) as kostnad, count(*) as anrop,
                            (array_agg(x.provider || '/' || x.model order by x.created_at desc))[1] as modell
                       from zeus_vaxel_log x where x.task_id = t.id having count(*) > 0) v on true
union all
select l.meddelande_id, l.trad_id, l.project_id, 'moln', l.via, k.id::text, k.task_id, k.status, k.kostnad_sek, false,
       null::text, 0, coalesce(k.startad_at, k.begard_at), k.klar_at
  from lank l join zeus_moln_korningar k on k.task_id = l.task_id
union all
select m.id, m.trad_id, m.project_id, 'dialog', 'svar', m.trace_id, null::uuid,
       (array_agg(x.status order by x.created_at desc))[1], sum(x.kostnad_sek), true,
       (array_agg(x.provider || '/' || x.model order by x.created_at desc))[1], count(*)::int,
       min(x.created_at), max(coalesce(x.updated_at, x.created_at))
  from zeus_meddelanden m join zeus_vaxel_log x on x.trace_id = m.trace_id
 where m.trace_id is not null
 group by m.id, m.trad_id, m.project_id, m.trace_id;

-- En rad per tråd: antal meddelanden, frågor som väntar på svar, uppdrag (varje uppdrag en gång), pågående
-- uppdrag och kostnaden i budgeten (uppdrag och dialog, inte GitHub-minuter).
create or replace view zeus_trad_status with (security_invoker = true) as
with k as (
  select distinct on (trad_id, kalla, korning_id) trad_id, kalla, korning_id, status, kostnad_sek, i_budget
    from zeus_trad_korningar order by trad_id, kalla, korning_id
),
m as (
  select trad_id, count(*) as meddelanden, count(*) filter (where status = 'vantar_svar') as vantar_svar,
         max(skapad_at) as senaste_at
    from zeus_trad_meddelanden group by trad_id
)
select t.id as trad_id, t.project_id, t.titel, t.status, t.skapad_at,
       coalesce(m.meddelanden, 0)::int as meddelanden, coalesce(m.vantar_svar, 0)::int as vantar_svar,
       (select count(*) from k where k.trad_id = t.id and k.kalla = 'uppdrag')::int as uppdrag,
       (select count(*) from k where k.trad_id = t.id and k.kalla = 'uppdrag'
          and k.status in ('pending', 'claimed', 'running', 'waiting_approval'))::int as pagaende,
       coalesce((select sum(k.kostnad_sek) from k where k.trad_id = t.id and k.i_budget), 0) as kostnad_sek,
       greatest(t.skapad_at, m.senaste_at) as senaste_at
  from zeus_tradar t left join m on m.trad_id = t.id;

revoke all on zeus_trad_meddelanden, zeus_trad_korningar, zeus_trad_status from public, anon, authenticated;
grant select on zeus_trad_meddelanden, zeus_trad_korningar, zeus_trad_status to authenticated;

-- ================================================================ ägarens RPC:er

create or replace function zeus_trad_skapa(p_project_id uuid, p_titel text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_id uuid;
  v_titel text := btrim(coalesce(p_titel, ''));
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren öppnar en tråd';
  end if;
  if not exists (select 1 from board_projects where id = p_project_id and status <> 'dödad') then
    raise exception 'zeus_spärr: projektet finns inte eller är avvecklat';
  end if;
  if length(v_titel) not between 3 and 200 then
    raise exception 'zeus_spärr: tråden behöver en rubrik (3–200 tecken)';
  end if;
  if (select count(*) from zeus_tradar where project_id = p_project_id and status = 'oppen') >= 50 then
    raise exception 'zeus_spärr: cellen har redan 50 öppna trådar';
  end if;
  insert into zeus_tradar (project_id, titel) values (p_project_id, v_titel) returning id into v_id;
  return jsonb_build_object('trad_id', v_id, 'project_id', p_project_id, 'titel', v_titel, 'status', 'oppen');
end $$;

-- Ägaren skriver i en tråd. request_id gör anropet idempotent: samma request_id med samma innehåll ger samma
-- svar utan nytt arbete; med annat innehåll nekas det. Beställ och Planera skapar arbete genom befintliga vägar
-- (se överst); Fråga och Felsök sparar bara frågan.
create or replace function zeus_trad_skicka(
  p_trad_id uuid, p_lage text, p_text text, p_request_id uuid,
  p_milstolpe_id uuid default null, p_byggorder_id uuid default null
)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t zeus_tradar;
  m zeus_meddelanden;
  v_text text := btrim(coalesce(p_text, ''));
  r jsonb;
  v_tillagg bigint;
  v_task uuid;
  v_mal text;
  v_pos int;
  v_id uuid;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren skriver i cellens trådar';
  end if;
  if p_request_id is null then
    raise exception 'zeus_spärr: request_id krävs';
  end if;
  if p_lage is null or p_lage not in ('bestall', 'planera', 'felsok', 'fraga') then
    raise exception 'zeus_spärr: läget är bestall, planera, felsok eller fraga';
  end if;
  if length(v_text) not between 3 and 4000 then
    raise exception 'zeus_spärr: meddelandet ska vara 3–4 000 tecken';
  end if;
  select * into t from zeus_tradar where id = p_trad_id for update;
  if not found then
    raise exception 'zeus_spärr: tråden finns inte';
  end if;
  select * into m from zeus_meddelanden where request_id = p_request_id;
  if found then
    if m.trad_id <> t.id or m.lage <> p_lage or m.text <> v_text
       or m.milstolpe_id is distinct from p_milstolpe_id or m.byggorder_id is distinct from p_byggorder_id then
      raise exception 'zeus_konflikt: request_id används redan för ett annat meddelande';
    end if;
    return jsonb_build_object('meddelande_id', m.id, 'trad_id', m.trad_id, 'project_id', m.project_id, 'lage', m.lage,
                              'status', case when m.lage in ('fraga', 'felsok') then 'vantar_svar' else 'skickat' end,
                              'tillagg_id', m.tillagg_id, 'task_id', m.task_id, 'ny', false);
  end if;
  if t.status <> 'oppen' then
    raise exception 'zeus_spärr: tråden är arkiverad';
  end if;
  if not exists (select 1 from board_projects where id = t.project_id and status <> 'dödad') then
    raise exception 'zeus_spärr: projektet är avvecklat';
  end if;
  if p_milstolpe_id is not null and not exists (select 1 from zeus_milstolpar where id = p_milstolpe_id and project_id = t.project_id) then
    raise exception 'zeus_spärr: milstolpen finns inte i den här cellen';
  end if;
  if p_byggorder_id is not null and not exists (select 1 from zeus_byggorder where id = p_byggorder_id and project_id = t.project_id) then
    raise exception 'zeus_spärr: byggordern finns inte i den här cellen';
  end if;

  if p_lage = 'bestall' then
    -- 143:s egna kontroller gäller: mandat, 10–1 000 tecken, dubbletter och taket på 30 krav. Basversionen är
    -- den senaste kravversionen när meddelandet skickas.
    r := zeus_projekt_lagg_till(t.project_id, v_text, p_request_id,
                                coalesce((zeus_projekt_krav_senaste(t.project_id)).version, 0));
    v_tillagg := (r ->> 'tillagg_id')::bigint;
  elsif p_lage = 'planera' then
    -- Samma villkor som 189:s timvisa planering, för den här cellen.
    if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
      raise exception 'zeus_spärr: nödstoppet är på';
    end if;
    if not exists (select 1 from board_projects p join zeus_projektmandat pm on pm.project_id = p.id
                    where p.id = t.project_id and p.status = 'aktiv' and pm.budget_bygge_sek > 0) then
      raise exception 'zeus_spärr: projektet är inte aktivt eller saknar byggbudget';
    end if;
    if zeus_byggplan_kvar(t.project_id) < 5 then
      raise exception 'zeus_spärr: byggbudgeten räcker inte för en plan (minst 5 kr kvar)';
    end if;
    if exists (select 1 from agent_tasks a where a.goal like '[TEXTLÄGE] [BYGGPLAN ' || t.project_id || ']%'
                 and a.status in ('pending', 'claimed', 'running', 'waiting_approval')) then
      raise exception 'zeus_spärr: en planering pågår redan för projektet';
    end if;
    v_mal := zeus_byggplan_planeringsmal(t.project_id);
    v_pos := strpos(v_mal, E'\n\nRegler: ');
    v_mal := case when v_pos > 0
                  then left(v_mal, v_pos - 1) || E'\n\nÄgarens önskemål från cellens arbetsrum:\n' || left(v_text, 1500) || substr(v_mal, v_pos)
                  else v_mal || E'\n\nÄgarens önskemål från cellens arbetsrum:\n' || left(v_text, 1500) end;
    insert into agent_tasks (goal, workspace_id)
    values (v_mal, (select id from zeus_workspaces where slug = 'zeus'))
    returning id into v_task;
    insert into agent_events (task_id, event_type, data)
    values (v_task, 'byggplan_planering', jsonb_build_object('project_id', t.project_id, 'kalla', 'arbetsrum', 'trad_id', t.id));
  end if;

  insert into zeus_meddelanden (trad_id, project_id, request_id, roll, lage, text, milstolpe_id, byggorder_id, tillagg_id, task_id)
  values (t.id, t.project_id, p_request_id, 'agaren', p_lage, v_text, p_milstolpe_id, p_byggorder_id, v_tillagg, v_task)
  returning id into v_id;
  return jsonb_build_object('meddelande_id', v_id, 'trad_id', t.id, 'project_id', t.project_id, 'lage', p_lage,
                            'status', case when p_lage in ('fraga', 'felsok') then 'vantar_svar' else 'skickat' end,
                            'tillagg_id', v_tillagg, 'task_id', v_task, 'ny', true);
end $$;

-- ================================================================ agenternas RPC

-- Zeus svar på ägarens fråga i en tråd: bara agenter (Zeus-dialogen med sin servernyckel) och SQL, aldrig
-- ägarens webbläsare, så att ett svar i tråden alltid kommer från Zeus. Utan p_svar_till besvaras trådens
-- senaste obesvarade fråga. trace_id är växelns trace_id, så att kostnaden kan läsas ur zeus_vaxel_log.
create or replace function zeus_trad_svara(p_trad_id uuid, p_text text, p_trace_id text default null, p_svar_till uuid default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t zeus_tradar;
  f zeus_meddelanden;
  v_text text := btrim(coalesce(p_text, ''));
  v_id uuid;
begin
  if zeus_request_role() not in ('service_role', '') or public.is_admin() then
    raise exception 'zeus_spärr: bara Zeus lägger in svar i en tråd';
  end if;
  if length(v_text) not between 1 and 20000 then
    raise exception 'zeus_spärr: svaret ska vara 1–20 000 tecken';
  end if;
  if p_trace_id is not null and p_trace_id !~ '^[A-Za-z0-9._:-]{8,100}$' then
    raise exception 'zeus_spärr: ogiltigt trace_id';
  end if;
  select * into t from zeus_tradar where id = p_trad_id for update;
  if not found then
    raise exception 'zeus_spärr: tråden finns inte';
  end if;
  select * into f from zeus_meddelanden q
   where q.trad_id = t.id and q.roll = 'agaren' and q.lage in ('fraga', 'felsok')
     and (p_svar_till is null or q.id = p_svar_till)
     and not exists (select 1 from zeus_meddelanden s where s.svar_till = q.id)
   order by q.skapad_at desc, q.id desc limit 1;
  if not found then
    raise exception 'zeus_spärr: tråden har ingen obesvarad fråga%', case when p_svar_till is null then '' else ' med det id:t' end;
  end if;
  insert into zeus_meddelanden (trad_id, project_id, roll, lage, text, svar_till, trace_id)
  values (t.id, t.project_id, 'zeus', f.lage, v_text, f.id, p_trace_id)
  returning id into v_id;
  return jsonb_build_object('meddelande_id', v_id, 'trad_id', t.id, 'project_id', t.project_id, 'svar_till', f.id);
end $$;

revoke all on function zeus_trad_skapa(uuid, text) from public, anon;
revoke all on function zeus_trad_skicka(uuid, text, text, uuid, uuid, uuid) from public, anon;
revoke all on function zeus_trad_svara(uuid, text, text, uuid) from public, anon, authenticated;
grant execute on function zeus_trad_skapa(uuid, text) to authenticated;
grant execute on function zeus_trad_skicka(uuid, text, text, uuid, uuid, uuid) to authenticated;
grant execute on function zeus_trad_svara(uuid, text, text, uuid) to service_role;
revoke execute on function zeus_trad_skapa(uuid, text) from service_role;
revoke execute on function zeus_trad_skicka(uuid, text, text, uuid, uuid, uuid) from service_role;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_arbetsrum();  Allt rullas tillbaka.
create or replace function zeus_selftest_arbetsrum()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  other_claims text := '{"role":"authenticated","email":"nagon.annan@example.com","sub":"11111111-1111-1111-1111-111111111111"}';
  agent_claims text := '{"role":"service_role"}';
  kort jsonb := jsonb_build_object(
    'problem', 'Småföretag saknar en enkel bokningssida.', 'malgrupp', 'Svenska småföretag',
    'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Frågor i forum', 'kalla', 'forum', 'url', 'https://example.com/196')),
    'konkurrenter', 'Två verktyg', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Få köpare',
    'stoppvillkor', 'Ingen försäljning efter 300 kr');
  msg text;
  p uuid;
  p2 uuid;
  tr uuid;
  tr2 uuid;
  ide uuid;
  r jsonb;
  r2 jsonb;
  fr uuid;
  sv uuid;
  tk uuid;
  ws uuid;
  ini uuid;
  ms uuid;
  n int;
  s numeric;
begin
  perform set_config('zeus.moln_dispatch_av', '1', true);

  -- 1. Ägaren öppnar en tråd och frågar; någon annan och agenter kan inte skriva som ägaren; bara en agent
  -- svarar, och bara på en obesvarad fråga. Kostnaden för svaret läses ur växelns logg med trace_id.
  msg := null;
  begin
    insert into board_projects (name, thesis, status, phase) values ('Självtest 196', 'Prov för arbetsrummet.', 'aktiv', 'Idé')
      returning id into p;
    perform set_config('request.jwt.claims', other_claims, true);
    begin perform zeus_trad_skapa(p, 'Främlingens tråd'); msg := 'någon annan kunde öppna en tråd';
    exception when others then null; end;
    perform set_config('request.jwt.claims', agent_claims, true);
    if msg is null then
      begin perform zeus_trad_skapa(p, 'Agentens tråd'); msg := 'en agent kunde öppna en tråd';
      exception when others then null; end;
    end if;
    perform set_config('request.jwt.claims', owner_claims, true);
    if msg is null then
      tr := (zeus_trad_skapa(p, 'Lansering') ->> 'trad_id')::uuid;
      r := zeus_trad_skicka(tr, 'fraga', 'Vad saknas innan vi kan lansera?', gen_random_uuid());
      fr := (r ->> 'meddelande_id')::uuid;
      if r ->> 'status' <> 'vantar_svar' or r ->> 'tillagg_id' is not null or r ->> 'task_id' is not null then
        msg := 'frågan gav fel svar: ' || r::text;
      elsif (select status from zeus_trad_meddelanden where meddelande_id = fr) <> 'vantar_svar'
            or (select vantar_svar from zeus_trad_status where trad_id = tr) <> 1 then
        msg := 'frågan syns inte som obesvarad';
      end if;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', other_claims, true);
      begin perform zeus_trad_skicka(tr, 'fraga', 'Främlingens fråga här', gen_random_uuid()); msg := 'någon annan kunde skriva i tråden';
      exception when others then null; end;
      perform set_config('request.jwt.claims', agent_claims, true);
      if msg is null then
        begin perform zeus_trad_skicka(tr, 'fraga', 'Agentens egen fråga', gen_random_uuid()); msg := 'en agent kunde skriva som ägaren';
        exception when others then null; end;
      end if;
      perform set_config('request.jwt.claims', owner_claims, true);
      if msg is null then
        begin perform zeus_trad_svara(tr, 'Ägarens påhittade svar'); msg := 'ägarens webbläsare kunde lägga in ett svar från Zeus';
        exception when others then null; end;
      end if;
    end if;
    if msg is null then
      -- Växelns anrop för svaret, reserverat som Växeln loggar det (trace_id från Zeus-dialogen).
      perform set_config('request.jwt.claims', '', true);
      ws := (select id from zeus_workspaces where slug = 'zeus');
      insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek, trace_id, exekverare)
      values (ws, 'sammanfatta', 'anthropic', 'claude-haiku-5-5', 0.4200, 'dialog-selftest-196', 'zeus-dialog');
      perform set_config('request.jwt.claims', agent_claims, true);
      r := zeus_trad_svara(tr, 'Det saknas en landningssida och ett pris.', 'dialog-selftest-196');
      sv := (r ->> 'meddelande_id')::uuid;
      if (r ->> 'svar_till')::uuid is distinct from fr then
        msg := 'svaret kopplades till fel fråga';
      end if;
      if msg is null then
        begin perform zeus_trad_svara(tr, 'Ett andra svar'); msg := 'en besvarad fråga kunde besvaras igen';
        exception when others then if sqlerrm not like '%ingen obesvarad fråga%' then msg := sqlerrm; end if; end;
      end if;
      perform set_config('request.jwt.claims', owner_claims, true);
      if msg is null and ((select status from zeus_trad_meddelanden where meddelande_id = fr) <> 'besvarad'
                          or (select status from zeus_trad_meddelanden where meddelande_id = sv) <> 'svar'
                          or (select lage from zeus_trad_meddelanden where meddelande_id = sv) <> 'fraga') then
        msg := 'svaret syns inte i tråden';
      end if;
      if msg is null and not exists (select 1 from zeus_trad_korningar where meddelande_id = sv and kalla = 'dialog'
                                       and kostnad_sek = 0.42 and anrop = 1 and modell = 'anthropic/claude-haiku-5-5') then
        msg := 'svarets kostnad syns inte per körning';
      end if;
      if msg is null and (select kostnad_sek from zeus_trad_status where trad_id = tr) <> 0.42 then
        msg := 'trådens kostnad är fel';
      end if;
    end if;
    -- Idempotens: samma request_id med samma innehåll ger samma meddelande; med annat innehåll nekas det.
    if msg is null then
      r := zeus_trad_skicka(tr, 'felsok', 'Varför stannade bygget?', '00000000-0000-4000-8000-000000000196');
      r2 := zeus_trad_skicka(tr, 'felsok', 'Varför stannade bygget?', '00000000-0000-4000-8000-000000000196');
      if r ->> 'meddelande_id' <> r2 ->> 'meddelande_id' or (r2 ->> 'ny')::boolean then
        msg := 'samma request_id gav ett nytt meddelande';
      end if;
      begin perform zeus_trad_skicka(tr, 'felsok', 'Ett annat meddelande', '00000000-0000-4000-8000-000000000196');
        msg := coalesce(msg, 'request_id kunde återanvändas för annat innehåll');
      exception when others then if sqlerrm not like '%zeus_konflikt%' then msg := coalesce(msg, sqlerrm); end if; end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ägaren öppnar tråd och frågar; bara Zeus svarar, en gång per fråga; svarets kostnad syns; någon annan och agenter skriver inte som ägaren';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Beställ skapar ett tillägg genom 143:s zeus_projekt_lagg_till; uppdraget som tillägget ger syns med
  -- status och kostnad per körning. Planera skapar 189:s planeringsuppdrag. En tråd syns bara i sin cell.
  msg := null;
  begin
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = 'false' where nyckel in ('bygge.planera_auto', 'nodstopp');
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Arbetsrum självtest 196', kort, null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          100, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    insert into board_projects (name, thesis, status, phase) values ('Självtest 196 annan', 'En annan cell.', 'aktiv', 'Idé')
      returning id into p2;
    tr := (zeus_trad_skapa(p, 'Bygget') ->> 'trad_id')::uuid;
    tr2 := (zeus_trad_skapa(p2, 'Annan cell') ->> 'trad_id')::uuid;
    ini := (zeus_initiativ_skapa(p2, 'Annat initiativ') ->> 'id')::uuid;
    ms := (zeus_milstolpe_skapa(ini, 'Annan milstolpe', 'Ett mål i den andra cellen', 'Ett kill-kriterium') ->> 'id')::uuid;

    -- Beställ: tillägget skapas med 143:s väg och syns i tråden.
    r := zeus_trad_skicka(tr, 'bestall', 'Kontaktformulär på startsidan med kvitto', gen_random_uuid());
    if r ->> 'status' <> 'skickat' or r ->> 'tillagg_id' is null then
      msg := 'beställningen gav inget tillägg: ' || r::text;
    elsif not exists (select 1 from zeus_projekt_tillagg x where x.id = (r ->> 'tillagg_id')::bigint and x.project_id = p
                        and x.text = 'Kontaktformulär på startsidan med kvitto') then
      msg := 'tillägget finns inte i projektets krav';
    elsif (select tillagg_status from zeus_trad_meddelanden where meddelande_id = (r ->> 'meddelande_id')::uuid) <> 'mottagen' then
      msg := 'tilläggets status syns inte';
    end if;
    -- Uppdraget som dispatchen ger tillägget (143), med växelns anrop: syns per körning med kostnad.
    if msg is null then
      perform set_config('request.jwt.claims', '', true);
      perform set_config('zeus.projekt_fn', '1', true);
      insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
      values ('[TEXTLÄGE] [PROJEKT] selftest 196', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 1, p, 'bygg', 'pending')
      returning id into tk;
      perform set_config('zeus.projekt_fn', '', true);
      perform zeus_projekt_tillagg_handelse((r ->> 'tillagg_id')::bigint, 'byggs', tk,
                                            (select x.kravversion from zeus_projekt_tillagg x where x.id = (r ->> 'tillagg_id')::bigint));
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
      values ((select id from zeus_workspaces where slug = 'projekt'), tk, 'klassa', 'anthropic', 'claude-haiku-5-5', 0.7500);
      perform set_config('request.jwt.claims', owner_claims, true);
      if not exists (select 1 from zeus_trad_korningar where meddelande_id = (r ->> 'meddelande_id')::uuid and kalla = 'uppdrag'
                       and via = 'tillagg' and task_id = tk and status = 'pending' and kostnad_sek = 0.75) then
        msg := 'uppdraget och dess kostnad syns inte vid beställningen: '
               || coalesce((select string_agg(row_to_json(k)::text, ' ') from zeus_trad_korningar k where k.trad_id = tr), 'inga körningar');
      elsif (select (uppdrag, pagaende, kostnad_sek) from zeus_trad_status where trad_id = tr) is distinct from (1, 1, 0.75::numeric) then
        msg := 'trådens uppdrag och kostnad är fel';
      end if;
    end if;
    -- En beställning utan mandat nekas med 143:s spärr och lämnar inget meddelande.
    if msg is null then
      begin perform zeus_trad_skicka(tr2, 'bestall', 'Ett tillägg i en cell utan mandat', gen_random_uuid()); msg := 'en beställning utan mandat godtogs';
      exception when others then if sqlerrm not like '%mandat%' then msg := sqlerrm; end if; end;
      if msg is null and exists (select 1 from zeus_meddelanden where trad_id = tr2) then msg := 'ett nekat meddelande sparades'; end if;
    end if;
    -- Planera: 189:s planeringsuppdrag för cellen med ägarens önskemål, bara ett åt gången.
    if msg is null then
      r := zeus_trad_skicka(tr, 'planera', 'Börja med bokningsflödet.', gen_random_uuid());
      tk := (r ->> 'task_id')::uuid;
      if tk is null or not exists (select 1 from agent_tasks where id = tk and status = 'pending'
                                     and goal like '[TEXTLÄGE] [BYGGPLAN ' || p || ']%'
                                     and goal like '%Ägarens önskemål från cellens arbetsrum:%Börja med bokningsflödet.%Regler: %```json%') then
        msg := 'planeringen skapade inte 189:s planeringsuppdrag';
      elsif not exists (select 1 from zeus_trad_korningar where meddelande_id = (r ->> 'meddelande_id')::uuid and via = 'planering' and task_id = tk) then
        msg := 'planeringsuppdraget syns inte i tråden';
      end if;
      if msg is null then
        begin perform zeus_trad_skicka(tr, 'planera', 'Planera en gång till.', gen_random_uuid()); msg := 'två planeringar samtidigt godtogs';
        exception when others then if sqlerrm not like '%planering pågår%' then msg := sqlerrm; end if; end;
      end if;
    end if;
    -- Länkar: en milstolpe eller byggorder från en annan cell nekas.
    if msg is null then
      begin perform zeus_trad_skicka(tr, 'fraga', 'Hur går det för milstolpen?', gen_random_uuid(), ms); msg := 'en milstolpe från en annan cell godtogs';
      exception when others then if sqlerrm not like '%milstolpen finns inte i den här cellen%' then msg := sqlerrm; end if; end;
    end if;
    if msg is null then
      r := zeus_trad_skicka(tr2, 'fraga', 'Hur går det för milstolpen?', gen_random_uuid(), ms);
      if (select milstolpe from zeus_trad_meddelanden where meddelande_id = (r ->> 'meddelande_id')::uuid) <> 'Annan milstolpe' then
        msg := 'länken till milstolpen syns inte';
      end if;
    end if;
    -- En tråd syns bara i sin cell, och ett meddelande kan inte flyttas till en annan cell.
    if msg is null then
      if exists (select 1 from zeus_trad_status where project_id = p2 and trad_id = tr)
         or exists (select 1 from zeus_trad_meddelanden where project_id = p2 and trad_id = tr)
         or exists (select 1 from zeus_trad_korningar where project_id = p2 and trad_id = tr)
         or (select count(*) from zeus_trad_meddelanden where project_id = p) <> (select count(*) from zeus_trad_meddelanden where trad_id = tr) then
        msg := 'en tråd syns i en annan cell';
      end if;
    end if;
    if msg is null then
      begin
        update zeus_meddelanden set project_id = p2 where trad_id = tr;
        msg := 'ett meddelande kunde flyttas till en annan cell';
      exception when foreign_key_violation then null; end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'Beställ ger ett tillägg (143) vars uppdrag och kostnad syns; Planera ger 189:s planeringsuppdrag; länkar och trådar stannar i sin cell';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Allt ovan rullades tillbaka: inga testrader finns kvar.
  select count(*) into n from board_projects where name like 'Självtest 196%' or name = 'Arbetsrum självtest 196';
  select coalesce(sum(kostnad_sek), 0) into s from zeus_vaxel_log where trace_id = 'dialog-selftest-196' or exekverare = 'selftest-196';
  test := 'provet rullas tillbaka: inga trådar, projekt eller växelrader finns kvar';
  ok := n = 0 and s = 0 and not exists (select 1 from zeus_meddelanden where request_id = '00000000-0000-4000-8000-000000000196')
        and not exists (select 1 from zeus_tradar t join board_projects bp on bp.id = t.project_id where bp.name like '%196%');
  detalj := case when ok then 'ok' else n || ' projekt och ' || s || ' kr kvar' end; return next;

  test := 'rättigheter: vyerna är security_invoker, ägaren läser, ingen skriver direkt, anon kör inget, svaret bara för agenter';
  ok := (select bool_and(coalesce(c.reloptions @> array['security_invoker=true'], false)) from pg_class c
          where c.relname in ('zeus_trad_status', 'zeus_trad_meddelanden', 'zeus_trad_korningar')
            and c.relnamespace = 'public'::regnamespace)
    and (select count(*) from pg_class c where c.relnamespace = 'public'::regnamespace and c.relrowsecurity
          and c.relname in ('zeus_tradar', 'zeus_meddelanden')) = 2
    and has_table_privilege('authenticated', 'zeus_trad_status', 'select')
    and has_table_privilege('authenticated', 'zeus_trad_meddelanden', 'select')
    and has_table_privilege('authenticated', 'zeus_trad_korningar', 'select')
    and has_table_privilege('authenticated', 'zeus_vaxel_log', 'select')
    and has_table_privilege('authenticated', 'agent_tasks', 'select')
    and has_table_privilege('authenticated', 'zeus_moln_korningar', 'select')
    and has_table_privilege('authenticated', 'zeus_projekt_tillagg_handelser', 'select')
    and not has_table_privilege('anon', 'zeus_trad_status', 'select')
    and not has_table_privilege('anon', 'zeus_meddelanden', 'select')
    and not has_table_privilege('authenticated', 'zeus_meddelanden', 'insert')
    and not has_table_privilege('authenticated', 'zeus_meddelanden', 'update')
    and not has_table_privilege('authenticated', 'zeus_tradar', 'insert')
    and not has_function_privilege('anon', 'zeus_trad_skicka(uuid,text,text,uuid,uuid,uuid)', 'execute')
    and not has_function_privilege('anon', 'zeus_trad_skapa(uuid,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_trad_svara(uuid,text,text,uuid)', 'execute')
    and not has_function_privilege('anon', 'zeus_trad_svara(uuid,text,text,uuid)', 'execute')
    and has_function_privilege('service_role', 'zeus_trad_svara(uuid,text,text,uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_trad_skicka(uuid,text,text,uuid,uuid,uuid)', 'execute');
  detalj := case when ok then 'ok' else 'en rättighet är fel' end; return next;
end $$;

revoke all on function zeus_selftest_arbetsrum() from public, anon, authenticated;
grant execute on function zeus_selftest_arbetsrum() to service_role;
