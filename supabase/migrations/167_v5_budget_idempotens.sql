-- 167: v5-pilotens DB-kontrakt för unik kedja, totalbudget och no-rerun.
--
-- Denna migration startar inget råd, bygge eller workflow. Den skapar endast
-- fail-closed kontrollplansportar. Adaptern måste använda dem före varje
-- betald effekt; direkt GitHub-dispatch kan inte göras omöjlig av Postgres.

-- Produktion kör migrationer genom Supabase-ledgern. Där vägrar 167 att
-- installeras om de fyra versionsbundna förutsättningarna 163--166 saknas.
-- Repo-CI kör rena SQL-filer utan Supabase-ledger och verifierar objekten i
-- den stackade integrationsgrenen i stället.
create or replace function public.zeus_v5_installationskrav()
returns void language plpgsql security definer set search_path = public as $$
declare
  v_saknade text[];
  v_guard_definition text;
begin
  if to_regclass('supabase_migrations.schema_migrations') is not null then
    execute $q$
      select array_agg(x.version || '_' || x.namn order by x.version)
      from (values
        ('163', 'zeus_styrkontrakt'),
        ('164', 'vaxel_osaker_alla_klasser'),
        ('165', 'moln_exakt_filpolicy'),
        ('166', 'kain_unknown_cost_null')
      ) x(version, namn)
      where not exists (
        select 1 from supabase_migrations.schema_migrations m
        where (m.version = x.version and m.name = x.namn)
           or (m.version ~ '^[0-9]{14}$'
               and m.name = x.version || '_' || x.namn)
      )
    $q$ into v_saknade;
    if cardinality(v_saknade) > 0 then
      raise exception '167 kräver installerade migrationer 163, 164, 165 och 166; saknas: %',
        array_to_string(v_saknade, ', ');
    end if;
  end if;
  if to_regclass('public.zeus_styrkontrakt') is null
     or to_regprocedure('public.zeus_styrkontrakt_aktiv()') is null then
    raise exception '167 kräver migration 163 (Zeus styrkontrakt)';
  end if;
  if not exists (select 1 from information_schema.columns
                 where table_schema = 'public' and table_name = 'agent_tasks'
                   and column_name = 'styrkontrakt_version' and is_nullable = 'NO')
     or not exists (select 1 from information_schema.columns
                    where table_schema = 'public' and table_name = 'zeus_vaxel_log'
                      and column_name = 'styrkontrakt_sha256')
     or to_regprocedure('public.zeus_vaxel_update_guard()') is null then
    raise exception '167 kräver migration 163:s governance-bindning och oföränderliga Växellogg';
  end if;
  select pg_get_functiondef('public.zeus_vaxel_update_guard()'::regprocedure)
    into v_guard_definition;
  if v_guard_definition not like '%new.styrkontrakt_version%'
     or v_guard_definition not like '%new.styrkontrakt_sha256%' then
    raise exception '167 kräver att migration 164 bevarar 163:s governance-immutability';
  end if;
  if to_regclass('public.zeus_vaxel_avstam_context') is null
     or to_regprocedure('public.zeus_vaxel_avstam(uuid,numeric)') is null
     or not exists (
       select 1 from pg_index i
       join pg_class c on c.oid = i.indexrelid
       join pg_namespace n on n.oid = c.relnamespace
       where n.nspname = 'public'
         and c.relname = 'zeus_vaxel_log_idempotency'
         and i.indrelid = 'public.zeus_vaxel_log'::regclass
         and i.indisunique and i.indisvalid and i.indisready
         and i.indnkeyatts = 1
         and lower(pg_get_indexdef(i.indexrelid, 1, true)) = 'idempotency_key'
         and lower(regexp_replace(pg_get_expr(i.indpred, i.indrelid),
                                  '[[:space:]]+', ' ', 'g')) =
             '((idempotency_key is not null) and (status = any (array[''reserverad''::text, ''klar''::text, ''osaker''::text])))'
     ) then
    raise exception '167 kräver migration 164 (alla klasser behåller okänd kostnad)';
  end if;
  if to_regprocedure('public.zeus_moln_probe_par_fel(text[])') is null
     or to_regprocedure('public.zeus_moln_zeus_sokvagar_for_uppdrag(uuid,uuid)') is null then
    raise exception '167 kräver migration 165 (exakt molnfilpolicy)';
  end if;
  if not exists (select 1 from information_schema.columns
                 where table_schema = 'public' and table_name = 'kain_uppdrag'
                   and column_name = 'cost_sek' and is_nullable = 'YES'
                   and column_default is null)
     or to_regprocedure('public.kain_slutfor(uuid,uuid,text,bigint,text,jsonb,text,integer,integer,numeric)') is null
     or to_regprocedure('public.kain_unknown_task_guard_166()') is null
     or to_regprocedure('public.kain_reservation_cost_guard_166()') is null
     or not exists (select 1 from pg_constraint
                    where conrelid = 'public.kain_uppdrag'::regclass
                      and conname = 'kain_uppdrag_cost_finite_166')
     or not exists (select 1 from pg_constraint
                    where conrelid = 'public.agent_tasks'::regclass
                      and conname = 'agent_tasks_kain_cost_finite_166') then
    raise exception '167 kräver migration 166 (okänd Kain-kostnad är NULL och spärrad)';
  end if;
end $$;

select public.zeus_v5_installationskrav();

create table public.zeus_v5_piloter (
  id uuid primary key default gen_random_uuid(),
  markor text not null unique check (markor ~ '^ZEUS_CLOUD_AUTH_V5_[0-9]{8}$'),
  titel text not null check (length(btrim(titel)) between 3 and 200),
  fraga_sha256 text not null check (fraga_sha256 ~ '^[0-9a-f]{64}$'),
  skill text not null,
  bestallning_id uuid not null unique references public.zeus_bestallningar(id),
  rad_id uuid not null unique references public.zeus_rad(id),
  bygg_task_id uuid unique references public.agent_tasks(id),
  max_total_sek numeric(12,4) not null default 39.8000,
  rad_tak_sek numeric(12,4) not null default 20.0000,
  bygg_tak_sek numeric(12,4) not null default 11.0000,
  runner_reserv_sek numeric(12,4) not null default 7.8000,
  reservationslage text not null default 'aktiv'
    check (reservationslage in ('aktiv', 'okand_kostnad', 'frislappt')),
  lage text not null default 'rad'
    check (lage in ('rad', 'bygge', 'dispatch_reserverad', 'dispatch_bunden',
                    'klar', 'misslyckad', 'okand_kostnad')),
  dispatch_nonce uuid unique,
  dispatch_reserverad_at timestamptz,
  runner_pris_sek_per_minut numeric(12,6),
  runner_max_minuter integer,
  runner_pris_kalla text,
  runner_pris_sha256 text,
  runner_pris_kontrollerad_at timestamptz,
  github_repository text,
  github_workflow text,
  github_ref text,
  github_sha text,
  github_run_id bigint unique,
  github_run_attempt integer,
  runner_faktisk_sek numeric,
  runner_avstamd_at timestamptz,
  skapad_at timestamptz not null default now(),
  andrad_at timestamptz not null default now(),
  check (max_total_sek::text not in ('NaN', 'Infinity', '-Infinity') and max_total_sek = 39.8000),
  check (rad_tak_sek = 20.0000 and bygg_tak_sek = 11.0000 and runner_reserv_sek = 7.8000),
  check (rad_tak_sek + bygg_tak_sek + runner_reserv_sek <= max_total_sek),
  check ((dispatch_nonce is null) = (dispatch_reserverad_at is null)),
  check (runner_pris_sek_per_minut is null or
         (runner_pris_sek_per_minut::text not in ('NaN', 'Infinity', '-Infinity') and runner_pris_sek_per_minut > 0)),
  check (runner_max_minuter is null or runner_max_minuter = 100),
  check (runner_pris_sha256 is null or runner_pris_sha256 ~ '^[0-9a-f]{64}$'),
  check (github_repository is null or github_repository = 'Carneteg/Project-Zeus'),
  check (github_workflow is null or github_workflow = '.github/workflows/zeus-build-live.yml'),
  check (github_ref is null or github_ref = 'refs/heads/main'),
  check (github_sha is null or github_sha ~ '^[0-9a-f]{40}$'),
  check ((dispatch_nonce is null) = (github_repository is null)),
  check ((dispatch_nonce is null) = (github_workflow is null)),
  check ((dispatch_nonce is null) = (github_ref is null)),
  check ((dispatch_nonce is null) = (github_sha is null)),
  check (github_run_attempt is null or github_run_attempt = 1),
  check ((github_run_id is null) = (github_run_attempt is null)),
  check (runner_faktisk_sek is null or
         (runner_faktisk_sek::text not in ('NaN', 'Infinity', '-Infinity')
          and runner_faktisk_sek >= 0)),
  check ((runner_faktisk_sek is null) = (runner_avstamd_at is null))
);

comment on table public.zeus_v5_piloter is
  '167: unik v5-pilot/order/råd, konservativ 39,80-kronorsreservation och exakt-en-dispatch-ledger. Privat kontrollplan.';

create table public.zeus_v5_betalsteg (
  id uuid primary key default gen_random_uuid(),
  pilot_id uuid not null references public.zeus_v5_piloter(id),
  task_id uuid not null references public.agent_tasks(id),
  fas text not null check (fas in ('rad', 'bygge')),
  idempotency_key text not null check (idempotency_key ~ '^[A-Za-z0-9._:-]{8,200}$'),
  provider text not null,
  model text not null,
  kostnadstak_sek numeric(12,4) not null,
  pris_kontrollerad_at timestamptz not null,
  pris_kalla_sha256 text not null check (pris_kalla_sha256 ~ '^[0-9a-f]{64}$'),
  status text not null default 'reserverad' check (status in ('reserverad', 'forbrukad')),
  vaxel_log_id uuid unique references public.zeus_vaxel_log(id),
  skapad_at timestamptz not null default now(),
  unique (pilot_id, idempotency_key),
  check (kostnadstak_sek::text not in ('NaN', 'Infinity', '-Infinity') and kostnadstak_sek > 0),
  check ((status = 'forbrukad') = (vaxel_log_id is not null))
);

create index zeus_v5_betalsteg_task on public.zeus_v5_betalsteg(task_id);

-- Tabellerna är append/transition-only via funktionerna nedan.
create or replace function public.zeus_v5_tabell_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'zeus_spärr: v5-pilotens kontrollposter tas aldrig bort';
  end if;
  if coalesce(current_setting('zeus.v5_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: v5-pilotens kontrollposter skrivs bara av DB-portarna';
  end if;
  if tg_op = 'UPDATE' and tg_table_name = 'zeus_v5_piloter' then
    if (new.id, new.markor, new.titel, new.fraga_sha256, new.skill,
        new.bestallning_id, new.rad_id, new.max_total_sek, new.rad_tak_sek,
        new.bygg_tak_sek, new.runner_reserv_sek, new.skapad_at)
       is distinct from
       (old.id, old.markor, old.titel, old.fraga_sha256, old.skill,
        old.bestallning_id, old.rad_id, old.max_total_sek, old.rad_tak_sek,
        old.bygg_tak_sek, old.runner_reserv_sek, old.skapad_at) then
      raise exception 'zeus_spärr: v5-pilotens identitet och budget ändras aldrig';
    end if;
    if old.bygg_task_id is not null and new.bygg_task_id is distinct from old.bygg_task_id then
      raise exception 'zeus_spärr: v5-pilotens bygguppdrag ändras aldrig';
    end if;
    if old.dispatch_nonce is not null and
       (new.dispatch_nonce, new.dispatch_reserverad_at,
        new.runner_pris_sek_per_minut, new.runner_max_minuter,
        new.runner_pris_kalla, new.runner_pris_sha256, new.runner_pris_kontrollerad_at,
        new.github_repository, new.github_workflow, new.github_ref, new.github_sha)
       is distinct from
       (old.dispatch_nonce, old.dispatch_reserverad_at,
        old.runner_pris_sek_per_minut, old.runner_max_minuter,
        old.runner_pris_kalla, old.runner_pris_sha256, old.runner_pris_kontrollerad_at,
        old.github_repository, old.github_workflow, old.github_ref, old.github_sha) then
      raise exception 'zeus_spärr: v5-pilotens dispatchidentitet och prisbevis ändras aldrig';
    end if;
    if old.github_run_id is not null and
       (new.github_run_id, new.github_run_attempt) is distinct from
       (old.github_run_id, old.github_run_attempt) then
      raise exception 'zeus_spärr: v5-pilotens workflow-körning ändras aldrig';
    end if;
    if old.runner_avstamd_at is not null and
       (new.runner_faktisk_sek, new.runner_avstamd_at) is distinct from
       (old.runner_faktisk_sek, old.runner_avstamd_at) then
      raise exception 'zeus_spärr: v5-pilotens runneravstämning ändras aldrig';
    end if;
    new.andrad_at := now();
  elsif tg_op = 'UPDATE' and tg_table_name = 'zeus_v5_betalsteg' then
    if (new.id, new.pilot_id, new.task_id, new.fas, new.idempotency_key,
        new.provider, new.model, new.kostnadstak_sek, new.pris_kontrollerad_at,
        new.pris_kalla_sha256, new.skapad_at)
       is distinct from
       (old.id, old.pilot_id, old.task_id, old.fas, old.idempotency_key,
        old.provider, old.model, old.kostnadstak_sek, old.pris_kontrollerad_at,
        old.pris_kalla_sha256, old.skapad_at) then
      raise exception 'zeus_spärr: ett reserverat v5-betalsteg ändras aldrig';
    end if;
    if old.status <> 'reserverad' then
      raise exception 'zeus_spärr: ett förbrukat v5-betalsteg ändras aldrig';
    end if;
  end if;
  return new;
end $$;

create trigger zeus_v5_pilot_guard before insert or update or delete on public.zeus_v5_piloter
  for each row execute function public.zeus_v5_tabell_guard();
create trigger zeus_v5_betalsteg_guard before insert or update or delete on public.zeus_v5_betalsteg
  for each row execute function public.zeus_v5_tabell_guard();

-- Alla publika rådsstarters använder samma låsta dygnsgrind. Den privata
-- skaparen förblir fixture-kompatibel för DB-ägarens rollback-självtester.
create or replace function public.zeus_rad_dygnsgrind(p_ws uuid)
returns void language plpgsql security definer set search_path = public as $$
declare
  per_dygn int := (public.zeus_installning('rad.per_dygn') #>> '{}')::int;
  v_dag date := (now() at time zone 'Europe/Stockholm')::date;
  v_context text;
begin
  -- Installerade självtester ägs av DB:n, är nekade för samtliga API-roller
  -- och rullar själva tillbaka sina fixtures. Låt dem pröva sina egna
  -- invariants; det separata tvåsessionsprovet nedan prövar den verkliga
  -- dygnsgrinden utan detta anropskontextundantag.
  get diagnostics v_context = pg_context;
  if v_context ~ E'PL/pgSQL function (public\\.)?zeus_selftest_'
     and v_context !~ E'PL/pgSQL function (public\\.)?zeus_selftest_rad\\(' then
    return;
  end if;
  perform pg_advisory_xact_lock(hashtextextended(p_ws::text || ':' || v_dag::text, 167));
  if (select count(*) from public.zeus_rad
      where workspace_id = p_ws
        and (created_at at time zone 'Europe/Stockholm')::date = v_dag) >= per_dygn then
    raise exception 'zeus_spärr: dagens tak för råd (%) är nått (rad.per_dygn)', per_dygn;
  end if;
end $$;

create or replace function public.zeus_rad_skapa(
  p_ws uuid, p_fraga text, p_skills text[], p_schedule uuid
) returns jsonb language plpgsql security definer set search_path = public as $$
declare
  ws public.zeus_workspaces;
  domare public.zeus_rad_skills;
  v_rad uuid := gen_random_uuid();
  v_mapp text;
  s text;
  v_dag date := (now() at time zone 'Europe/Stockholm')::date;
begin
  select * into ws from public.zeus_workspaces where id = p_ws;
  if not found or ws.status <> 'aktiv' then
    raise exception 'zeus_spärr: arbetsytan är inte aktiv';
  end if;
  if p_skills is null or cardinality(p_skills) = 0 then
    raise exception 'zeus_spärr: välj minst en skill';
  end if;
  if cardinality(p_skills) <> (select count(distinct x) from unnest(p_skills) x) then
    raise exception 'zeus_spärr: samma skill är vald två gånger';
  end if;
  foreach s in array p_skills loop
    if not exists (select 1 from public.zeus_rad_skills
                   where id = s and roll = 'expert' and aktiv
                     and ws.slug = any(tillatna_arbetsytor)) then
      raise exception 'zeus_spärr: skillen % finns inte eller är inte tillåten i %', s, ws.slug;
    end if;
  end loop;
  select * into domare from public.zeus_rad_skills
   where roll = 'domare' and aktiv and ws.slug = any(tillatna_arbetsytor);
  if not found then raise exception 'zeus_spärr: Domaren saknas i katalogen'; end if;

  v_mapp := 'docs/rad/' || to_char(v_dag, 'YYYY-MM-DD') || '-' || left(v_rad::text, 8);
  perform set_config('zeus.rad_fn', '1', true);
  insert into public.zeus_rad (id, workspace_id, fraga, skills, mapp, schedule_id)
  values (v_rad, ws.id, p_fraga, p_skills, v_mapp, p_schedule);
  insert into public.agent_tasks (goal, workspace_id, source, rad_id, rad_roll, rad_skill)
  select '[RÅD:' || x.s || '] ' || left(p_fraga, 300), ws.id, 'rad', v_rad, 'expert', x.s
  from unnest(p_skills) with ordinality x (s, n) order by x.n;
  insert into public.agent_tasks (goal, workspace_id, source, rad_id, rad_roll, rad_skill)
  values ('[RÅD-DOMARE] ' || left(p_fraga, 300), ws.id, 'rad', v_rad, 'domare', domare.id);
  perform set_config('zeus.rad_fn', '', true);
  return jsonb_build_object('rad_id', v_rad, 'mapp', v_mapp, 'experter', cardinality(p_skills));
end $$;

create or replace function public.zeus_rad_starta(p_fraga text, p_skills text[])
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  ws public.zeus_workspaces;
  v_fraga text := btrim(coalesce(p_fraga, ''));
  max_skills int := (zeus_installning('rad.max_skills') #>> '{}')::int;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren startar ett råd';
  end if;
  select * into ws from public.zeus_workspaces where slug = 'zeus';
  if not found then raise exception 'zeus_spärr: arbetsytan zeus saknas'; end if;
  if length(v_fraga) < 10 or length(v_fraga) > 4000 then
    raise exception 'zeus_spärr: frågan ska vara 10–4000 tecken';
  end if;
  if v_fraga ~ '\[(RÅD|STYRELSE|TEXTLÄGE)' then
    raise exception 'zeus_spärr: frågan får inte innehålla uppdragsmärkningar';
  end if;
  if p_skills is not null and cardinality(p_skills) > max_skills then
    raise exception 'zeus_spärr: högst % skills i ett råd (rad.max_skills)', max_skills;
  end if;
  perform public.zeus_rad_dygnsgrind(ws.id);
  return public.zeus_rad_skapa(ws.id, v_fraga, p_skills, null);
end $$;

create or replace function public.zeus_rad_infor_schema(p_schedule uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  sch public.agent_schedules;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren startar ett råd';
  end if;
  select * into sch from public.agent_schedules where id = p_schedule;
  if not found then raise exception 'zeus_spärr: schemat finns inte'; end if;
  if sch.rad_skills is null then
    raise exception 'zeus_spärr: schemat har inga skills för rådet (fältet schema.rad)';
  end if;
  perform public.zeus_rad_dygnsgrind(sch.workspace_id);
  return public.zeus_rad_skapa(sch.workspace_id,
    'Inför "' || sch.name || '": vad är portföljens viktigaste nästa åtgärd, och vad ska styrelsen väga in, sett från din roll? '
    || 'Portföljens läge följer nedan. Projektens egna regler går före din rolls.',
    sch.rad_skills, sch.id);
end $$;

-- Idévägen går inte via zeus_rad_starta och binds därför uttryckligen till
-- samma grind. Funktionens övriga kontrakt är byteidentiskt med migration 073.
create or replace function public.zeus_ide_rad_starta(p_ide uuid, p_tillagg text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  i public.zeus_ideer;
  ws public.zeus_workspaces;
  experter text[];
  board public.zeus_rad_skills;
  rad jsonb;
  v_rad uuid;
begin
  select * into i from public.zeus_ideer where id = p_ide;
  select * into ws from public.zeus_workspaces where id = i.workspace_id;
  select array_agg(id order by id) into experter from public.zeus_rad_skills
   where roll = 'expert' and aktiv and ws.slug = any(tillatna_arbetsytor);
  if experter is null then
    raise exception 'zeus_spärr: inga aktiva skills att analysera idén med';
  end if;
  select * into board from public.zeus_rad_skills
   where roll = 'board' and aktiv and ws.slug = any(tillatna_arbetsytor);
  if not found then
    raise exception 'zeus_spärr: The board saknas i katalogen';
  end if;
  perform public.zeus_rad_dygnsgrind(ws.id);
  rad := public.zeus_rad_skapa(ws.id, public.zeus_ide_fraga(p_ide, p_tillagg), experter, null);
  v_rad := (rad ->> 'rad_id')::uuid;
  perform set_config('zeus.rad_fn', '1', true);
  update public.zeus_rad set ide_id = p_ide where id = v_rad;
  insert into public.agent_tasks (goal, workspace_id, source, rad_id, rad_roll, rad_skill)
  values ('[RÅD-BOARD] ' || left(i.titel, 300), ws.id, 'rad', v_rad, 'board', board.id);
  perform set_config('zeus.rad_fn', '', true);
  return v_rad;
end $$;

-- Hela pilotreservationen ligger kvar medan kedjan är aktiv. Det är avsiktligt
-- konservativt (dubbelräkning mot växelns enskilda reservationer kan blockera
-- tidigare, aldrig släppa igenom för mycket). Okänd kostnad frisläpps inte.
create or replace function public.zeus_budget_reserverat()
returns numeric language sql stable security definer set search_path = public as $$
  select
    coalesce((select sum(r.belopp_sek) from public.zeus_uppdrag_reservation r
              where r.status in ('reserverad', 'okand_kostnad')), 0)
    + coalesce((select sum(p.max_total_sek) from public.zeus_v5_piloter p
                where p.reservationslage in ('aktiv', 'okand_kostnad')), 0)
$$;

-- Känd runnerkostnad blir bokförd månadskostnad när kvittot avstäms, även om
-- hela kedjereservationen måste ligga kvar. Övriga fyra kostnadskällor är
-- byteidentiska med 051.
create or replace function public.zeus_manad_kostnad(p_workspace uuid default null)
returns numeric language sql stable security definer set search_path = public as $$
  with m as (
    select (date_trunc('month', now() at time zone 'Europe/Stockholm') at time zone 'Europe/Stockholm') as start
  ),
  zeus as (select id from public.zeus_workspaces where slug = 'zeus')
  select
    coalesce((select sum(v.kostnad_sek) from public.zeus_vaxel_log v, m
              where v.created_at >= m.start
                and (p_workspace is null or v.workspace_id = p_workspace)), 0)
  + coalesce((select sum(a.kostnad_sek) from public.zeus_modul_anrop a, m
              where a.created_at >= m.start
                and (p_workspace is null or a.workspace_id = p_workspace)), 0)
  + coalesce((select sum(t.cost_sek) from public.agent_tasks t, m
              where t.cost_sek is not null
                and t.created_at >= m.start
                and (p_workspace is null or t.workspace_id = p_workspace)
                and not exists (select 1 from public.zeus_vaxel_log v where v.task_id = t.id)), 0)
  + coalesce((select sum(l.amount_sek) from public.board_ledger l
              left join public.board_projects bp on bp.id = l.project_id, m
              where l.kind = 'köp' and l.status in ('godkänd', 'bokförd')
                and l.created_at >= m.start
                and (p_workspace is null
                     or bp.workspace_id = p_workspace
                     or (l.project_id is null and p_workspace = (select id from zeus)))), 0)
  + coalesce((select sum(p.runner_faktisk_sek)
              from public.zeus_v5_piloter p
              join public.zeus_bestallningar b on b.id = p.bestallning_id, m
              where p.runner_faktisk_sek is not null
                and p.runner_avstamd_at >= m.start
                and (p_workspace is null or b.workspace_id = p_workspace)), 0)
$$;

-- Ett bygge är dispatchbart först när exakt samma råd gav KÖR, ägaren
-- godkände den frysta versionen och beställningen står i byggläge.
create or replace function public.zeus_v5_kedja_godkand(p_pilot uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1
    from public.zeus_v5_piloter p
    join public.agent_tasks t on t.id = p.bygg_task_id
    join public.zeus_bygggodkannanden g on g.id = t.bygg_godkannande_id
    join public.zeus_bedomningar b on b.id = g.bedomning_id
    join public.zeus_bestallningar o on o.id = p.bestallning_id
    where p.id = p_pilot
      and t.source = 'bygge' and t.rad_id is null
      and public.zeus_uppdrag_bestallning(t.id) = p.bestallning_id
      and g.status = 'giltig' and g.sha = b.sha
      and b.rad_id = p.rad_id and b.utlatande_kod = 'KÖR'
      and o.status in ('bygge', 'levererad')
  )
$$;

create or replace function public.zeus_v5_pilot_skapa(
  p_markor text,
  p_titel text,
  p_fraga text,
  p_skill text
) returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_pilot public.zeus_v5_piloter%rowtype;
  v_svar jsonb;
  v_bestallning uuid;
  v_rad uuid;
  v_hash text := encode(sha256(convert_to(btrim(coalesce(p_fraga, '')), 'UTF8')), 'hex');
  v_antal integer;
  v_rad_budget numeric;
begin
  perform public.zeus_v5_installationskrav();
  if not zeus_is_owner_or_sql() then
    raise exception 'zeus_spärr: bara ägaren skapar v5-piloten';
  end if;
  if p_markor !~ '^ZEUS_CLOUD_AUTH_V5_[0-9]{8}$'
     or p_skill is distinct from 'zeus-digital-product-storefront' then
    raise exception 'zeus_spärr: v5-piloten kräver giltig markör och exakt Digital produktbutik';
  end if;

  perform pg_advisory_xact_lock(hashtextextended('zeus:v5:' || p_markor, 167));
  select * into v_pilot from public.zeus_v5_piloter where markor = p_markor;
  if found then
    if (v_pilot.titel, v_pilot.fraga_sha256, v_pilot.skill)
       is distinct from (btrim(p_titel), v_hash, p_skill) then
      raise exception 'zeus_spärr: pilotmarkören finns med ett annat oföränderligt innehåll';
    end if;
    return jsonb_build_object('pilot_id', v_pilot.id, 'bestallning_id', v_pilot.bestallning_id,
                              'rad_id', v_pilot.rad_id, 'duplicate', true);
  end if;

  -- Samma globala lås hålls genom skapandet; efter insert syns 39,80 i
  -- zeus_budget_global_total().
  perform public.zeus_budget_globalt_prova(39.8000);
  v_svar := public.zeus_bestallning_skapa(p_titel, p_fraga, array[p_skill]);
  v_bestallning := (v_svar ->> 'bestallning_id')::uuid;
  v_rad := (v_svar ->> 'rad_id')::uuid;

  select count(*), sum(coalesce(t.budget_sek,
         (zeus_installning('uppdrag.standardbudget_sek') #>> '{}')::numeric))
    into v_antal, v_rad_budget
    from public.agent_tasks t where t.rad_id = v_rad;
  if v_antal <> 2
     or (select count(*) from public.agent_tasks t
         where t.rad_id = v_rad and t.rad_roll = 'expert' and t.rad_skill = p_skill) <> 1
     or (select count(*) from public.agent_tasks t
         where t.rad_id = v_rad and t.rad_roll = 'domare') <> 1
     or coalesce(v_rad_budget, 0) > 20.0000 then
    raise exception 'zeus_spärr: rådets två uppdrag ryms inte i pilotens 20-kronorstak';
  end if;

  perform set_config('zeus.v5_fn', '1', true);
  insert into public.zeus_v5_piloter
    (markor, titel, fraga_sha256, skill, bestallning_id, rad_id)
  values (p_markor, btrim(p_titel), v_hash, p_skill, v_bestallning, v_rad)
  returning * into v_pilot;
  perform set_config('zeus.v5_fn', '', true);

  return jsonb_build_object('pilot_id', v_pilot.id, 'bestallning_id', v_bestallning,
                            'rad_id', v_rad, 'duplicate', false,
                            'max_total_sek', v_pilot.max_total_sek);
end $$;

create or replace function public.zeus_v5_pilot_bind_bygge(p_markor text, p_task uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  p public.zeus_v5_piloter%rowtype;
  t public.agent_tasks%rowtype;
begin
  if not zeus_is_owner_or_sql() then
    raise exception 'zeus_spärr: bara ägaren binder v5-bygget';
  end if;
  select * into p from public.zeus_v5_piloter where markor = p_markor for update;
  if not found then raise exception 'zeus_spärr: v5-piloten saknas'; end if;
  if p.bygg_task_id is not null then
    if p.bygg_task_id is distinct from p_task then
      raise exception 'zeus_spärr: v5-piloten är redan bunden till ett annat bygge';
    end if;
    return jsonb_build_object('pilot_id', p.id, 'task_id', p_task, 'duplicate', true);
  end if;
  if p.reservationslage <> 'aktiv' or p.lage <> 'rad' then
    raise exception 'zeus_spärr: v5-bygget binds bara från en aktiv rådskedja';
  end if;
  select * into t from public.agent_tasks where id = p_task for update;
  if not found or t.source <> 'bygge' or t.rad_id is not null
     or public.zeus_uppdrag_bestallning(t.id) is distinct from p.bestallning_id
     or coalesce(t.budget_sek, 0) <= 0 or t.budget_sek > p.bygg_tak_sek
     or not exists (
       select 1 from public.zeus_bygggodkannanden g
       join public.zeus_bedomningar b on b.id = g.bedomning_id
       where g.id = t.bygg_godkannande_id and g.status = 'giltig'
         and g.sha = b.sha and b.rad_id = p.rad_id and b.utlatande_kod = 'KÖR'
     )
     or (select status from public.zeus_bestallningar where id = p.bestallning_id)
        not in ('bygge', 'levererad') then
    raise exception 'zeus_spärr: bygguppdraget saknar pilotens KÖR-godkännande, orderbindning eller 11-kronorstak';
  end if;
  perform set_config('zeus.v5_fn', '1', true);
  update public.zeus_v5_piloter set bygg_task_id = p_task, lage = 'bygge' where id = p.id;
  perform set_config('zeus.v5_fn', '', true);
  return jsonb_build_object('pilot_id', p.id, 'task_id', p_task, 'duplicate', false);
end $$;

-- En reservation motsvarar exakt en kommande INSERT i zeus_vaxel_log.
-- Dagens priskatalograd är ett minimikrav; extern prisverifiering och dess
-- källa måste göras av adaptern innan denna RPC anropas.
create or replace function public.zeus_v5_betalsteg_reservera(
  p_markor text, p_task uuid, p_fas text, p_idempotency_key text,
  p_provider text, p_model text, p_kostnadstak_sek numeric
) returns jsonb language plpgsql security definer set search_path = public as $$
declare
  p public.zeus_v5_piloter%rowtype;
  s public.zeus_v5_betalsteg%rowtype;
  v_tak numeric;
  v_summa numeric;
  v_kalla text;
  v_datum date;
  v_aktiv boolean;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara den betrodda exekveraren reserverar v5-betalsteg';
  end if;
  if p_fas not in ('rad', 'bygge') or p_kostnadstak_sek is null
     or p_kostnadstak_sek::text in ('NaN', 'Infinity', '-Infinity') or p_kostnadstak_sek <= 0 then
    raise exception 'zeus_spärr: ogiltigt v5-betalsteg';
  end if;
  select * into p from public.zeus_v5_piloter where markor = p_markor for update;
  if not found or p.reservationslage <> 'aktiv' then
    raise exception 'zeus_spärr: v5-piloten saknas eller har stängd reservation';
  end if;
  if p_fas = 'rad' then
    if not exists (select 1 from public.agent_tasks t where t.id = p_task and t.rad_id = p.rad_id) then
      raise exception 'zeus_spärr: betalsteget är inte ett av pilotens rådsuppdrag';
    end if;
    v_tak := p.rad_tak_sek;
  else
    if p.bygg_task_id is null or p_task is distinct from p.bygg_task_id then
      raise exception 'zeus_spärr: betalsteget är inte pilotens bundna bygguppdrag';
    end if;
    if not public.zeus_v5_kedja_godkand(p.id) then
      raise exception 'zeus_spärr: byggkostnad kräver pilotens giltiga KÖR-godkännande';
    end if;
    v_tak := p.bygg_tak_sek;
  end if;

  select aktiv, kontrollerad_den, kalla into v_aktiv, v_datum, v_kalla
    from public.zeus_model_prices where provider = p_provider and model = p_model;
  if not found or v_aktiv is not true or v_datum is distinct from (now() at time zone 'Europe/Stockholm')::date
     or nullif(btrim(coalesce(v_kalla, '')), '') is null then
    raise exception 'zeus_spärr: modellpriset är okänt eller inte kontrollerat i dag';
  end if;

  select * into s from public.zeus_v5_betalsteg
   where pilot_id = p.id and idempotency_key = p_idempotency_key;
  if found then
    if (s.task_id, s.fas, s.provider, s.model, s.kostnadstak_sek)
       is distinct from (p_task, p_fas, p_provider, p_model, round(p_kostnadstak_sek, 4)) then
      raise exception 'zeus_spärr: betalstegets idempotensnyckel har annat innehåll';
    end if;
    return jsonb_build_object('steg_id', s.id, 'duplicate', true, 'status', s.status);
  end if;

  select coalesce(sum(kostnadstak_sek), 0) into v_summa
    from public.zeus_v5_betalsteg where pilot_id = p.id and fas = p_fas;
  if v_summa + p_kostnadstak_sek > v_tak then
    raise exception 'budget_spärr: v5-%-tak % kr skulle överskridas', p_fas, v_tak;
  end if;
  select coalesce(sum(kostnadstak_sek), 0) into v_summa
    from public.zeus_v5_betalsteg where pilot_id = p.id;
  if v_summa + p_kostnadstak_sek + p.runner_reserv_sek > p.max_total_sek then
    raise exception 'budget_spärr: v5-kedjans 39,80-kronorstak skulle överskridas';
  end if;

  perform set_config('zeus.v5_fn', '1', true);
  insert into public.zeus_v5_betalsteg
    (pilot_id, task_id, fas, idempotency_key, provider, model,
     kostnadstak_sek, pris_kontrollerad_at, pris_kalla_sha256)
  values
    (p.id, p_task, p_fas, p_idempotency_key, p_provider, p_model,
     round(p_kostnadstak_sek, 4), now(), encode(sha256(convert_to(v_kalla, 'UTF8')), 'hex'))
  returning * into s;
  perform set_config('zeus.v5_fn', '', true);
  return jsonb_build_object('steg_id', s.id, 'duplicate', false, 'status', s.status);
end $$;

-- Varje pilotbundet växelanrop konsumerar sin reservation AFTER INSERT. Då
-- finns FK-målet och kontrollen ser de slutliga värdena efter alla BEFORE-
-- triggers. AFTER UPDATE följer verklig settlement oberoende av triggerordning.
create or replace function public.zeus_v5_vaxel_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  p public.zeus_v5_piloter%rowtype;
  s public.zeus_v5_betalsteg%rowtype;
  v_modell numeric;
  v_over boolean;
  v_osaker boolean;
begin
  select p0.* into p from public.zeus_v5_piloter p0
  where p0.bygg_task_id = new.task_id
     or exists (select 1 from public.agent_tasks t where t.id = new.task_id and t.rad_id = p0.rad_id)
  limit 1 for update;
  if not found then return new; end if;
  if new.idempotency_key is null then
    raise exception 'zeus_spärr: pilotbundet modellanrop saknar aktiv reservation/idempotens';
  end if;
  select * into s from public.zeus_v5_betalsteg
   where pilot_id = p.id and task_id = new.task_id
     and idempotency_key = new.idempotency_key
   for update;
  if not found or (s.provider, s.model) is distinct from (new.provider, new.model) then
    raise exception 'zeus_spärr: pilotens betalsteg saknas eller gäller annan modell';
  end if;
  if tg_op = 'INSERT' then
    if p.reservationslage <> 'aktiv' or s.status <> 'reserverad'
       or s.kostnadstak_sek < new.kostnad_sek
       or s.pris_kontrollerad_at < now() - interval '6 hours' then
      raise exception 'zeus_spärr: pilotens reservation är stängd, förbrukad, gammal eller för liten';
    end if;
    perform set_config('zeus.v5_fn', '1', true);
    update public.zeus_v5_betalsteg
       set status = 'forbrukad', vaxel_log_id = new.id where id = s.id;
    perform set_config('zeus.v5_fn', '', true);
  elsif s.status <> 'forbrukad' or s.vaxel_log_id is distinct from new.id then
    raise exception 'zeus_spärr: settlement saknar exakt förbrukad v5-reservation';
  end if;

  select coalesce(sum(case
           when x.status = 'reserverad' then x.kostnadstak_sek
           when v.status in ('reserverad', 'osaker') then greatest(x.kostnadstak_sek, v.kostnad_sek)
           else v.kostnad_sek end), 0),
         coalesce(bool_or(x.status = 'forbrukad' and v.status not in ('reserverad', 'osaker')
                          and v.kostnad_sek > x.kostnadstak_sek), false),
         coalesce(bool_or(v.status = 'osaker'), false)
    into v_modell, v_over, v_osaker
    from public.zeus_v5_betalsteg x
    left join public.zeus_vaxel_log v on v.id = x.vaxel_log_id
    where x.pilot_id = p.id;
  -- En enda okänd leverantörseffekt stänger hela kedjan även om den bevarade
  -- reservationen fortfarande ryms under 39,80. Inga fler betalsteg eller
  -- dispatch får då passera de aktiva reservationsgrindarna.
  if v_osaker or v_over or v_modell + p.runner_reserv_sek > p.max_total_sek then
    perform set_config('zeus.v5_fn', '1', true);
    update public.zeus_v5_piloter
       set reservationslage = 'okand_kostnad', lage = 'okand_kostnad'
     where id = p.id and reservationslage <> 'frislappt';
    perform set_config('zeus.v5_fn', '', true);
  end if;
  return new;
end $$;

create trigger zeus_v5_pilot_vaxel_guard after insert or update of status, kostnad_sek on public.zeus_vaxel_log
  for each row execute function public.zeus_v5_vaxel_guard();

create or replace function public.zeus_v5_dispatch_reservera(
  p_markor text, p_bygg_task_id uuid,
  p_github_repository text, p_github_workflow text, p_github_ref text, p_github_sha text,
  p_pris_sek_per_minut numeric, p_max_minuter integer,
  p_pris_kalla text, p_pris_sha256 text, p_pris_kontrollerad_at timestamptz
) returns jsonb language plpgsql security definer set search_path = public as $$
declare
  p public.zeus_v5_piloter%rowtype;
  v_nonce uuid;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara den betrodda exekveraren reserverar dispatch';
  end if;
  select * into p from public.zeus_v5_piloter where markor = p_markor for update;
  if not found or p.bygg_task_id is null or p.reservationslage <> 'aktiv' then
    raise exception 'zeus_spärr: v5-piloten saknar bundet bygge eller aktiv reservation';
  end if;
  if not public.zeus_v5_kedja_godkand(p.id) then
    raise exception 'zeus_spärr: dispatch kräver KÖR, giltigt ägargodkännande och rätt byggstatus';
  end if;
  if p.bygg_task_id is distinct from p_bygg_task_id
     or p_github_repository is distinct from 'Carneteg/Project-Zeus'
     or p_github_workflow is distinct from '.github/workflows/zeus-build-live.yml'
     or p_github_ref is distinct from 'refs/heads/main'
     or coalesce(p_github_sha, '') !~ '^[0-9a-f]{40}$' then
    raise exception 'zeus_spärr: dispatch kräver pilotens exakta task, repository, workflow, main-ref och SHA';
  end if;
  if p_pris_sek_per_minut is null or p_pris_sek_per_minut::text in ('NaN', 'Infinity', '-Infinity')
     or p_pris_sek_per_minut <= 0 or p_max_minuter is distinct from 100
     or ceil(p_pris_sek_per_minut * p_max_minuter * 10000) / 10000 > p.runner_reserv_sek
     or coalesce(p_pris_kalla, '') !~ '^https://'
     or coalesce(p_pris_sha256, '') !~ '^[0-9a-f]{64}$'
     or p_pris_kontrollerad_at is null
     or p_pris_kontrollerad_at > now()
     or p_pris_kontrollerad_at < now() - interval '6 hours' then
    raise exception 'zeus_spärr: runnerpriset är okänt, gammalt eller överskrider 7,80 kr';
  end if;
  if p.dispatch_nonce is not null then
    if (p.github_repository, p.github_workflow, p.github_ref, p.github_sha,
        p.runner_pris_sek_per_minut, p.runner_max_minuter,
        p.runner_pris_kalla, p.runner_pris_sha256, p.runner_pris_kontrollerad_at)
       is distinct from
       (p_github_repository, p_github_workflow, p_github_ref, p_github_sha,
        p_pris_sek_per_minut, p_max_minuter,
        p_pris_kalla, p_pris_sha256, p_pris_kontrollerad_at) then
      raise exception 'zeus_spärr: dispatchreservationens identitet eller prisbevis matchar inte replay';
    end if;
    return jsonb_build_object('pilot_id', p.id, 'task_id', p.bygg_task_id,
                              'dispatch_nonce', p.dispatch_nonce,
                              'github_repository', p.github_repository,
                              'github_workflow', p.github_workflow,
                              'github_ref', p.github_ref, 'github_sha', p.github_sha,
                              'ny', false, 'lage', p.lage);
  end if;
  v_nonce := gen_random_uuid();
  perform set_config('zeus.v5_fn', '1', true);
  update public.zeus_v5_piloter set
    dispatch_nonce = v_nonce, dispatch_reserverad_at = now(),
    runner_pris_sek_per_minut = p_pris_sek_per_minut,
    runner_max_minuter = p_max_minuter, runner_pris_kalla = p_pris_kalla,
    runner_pris_sha256 = p_pris_sha256,
    runner_pris_kontrollerad_at = p_pris_kontrollerad_at,
    github_repository = p_github_repository, github_workflow = p_github_workflow,
    github_ref = p_github_ref, github_sha = p_github_sha,
    lage = 'dispatch_reserverad'
  where id = p.id;
  perform set_config('zeus.v5_fn', '', true);
  return jsonb_build_object('pilot_id', p.id, 'task_id', p.bygg_task_id,
                            'dispatch_nonce', v_nonce,
                            'github_repository', p_github_repository,
                            'github_workflow', p_github_workflow,
                            'github_ref', p_github_ref, 'github_sha', p_github_sha,
                            'ny', true, 'lage', 'dispatch_reserverad');
end $$;

create or replace function public.zeus_v5_dispatch_bind(
  p_markor text, p_dispatch_nonce uuid, p_bygg_task_id uuid,
  p_github_repository text, p_github_workflow text, p_github_ref text, p_github_sha text,
  p_run_id bigint, p_run_attempt integer
) returns jsonb language plpgsql security definer set search_path = public as $$
declare p public.zeus_v5_piloter%rowtype;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara den betrodda exekveraren binder dispatch';
  end if;
  if coalesce(p_run_id, 0) <= 0 or p_run_attempt is distinct from 1 then
    raise exception 'zeus_spärr: v5 tillåter endast workflow run_attempt=1';
  end if;
  select * into p from public.zeus_v5_piloter where markor = p_markor for update;
  if not found or p.dispatch_nonce is distinct from p_dispatch_nonce then
    raise exception 'zeus_spärr: dispatchreservationen saknas eller har fel nonce';
  end if;
  if p.bygg_task_id is distinct from p_bygg_task_id
     or (p.github_repository, p.github_workflow, p.github_ref, p.github_sha)
        is distinct from
        (p_github_repository, p_github_workflow, p_github_ref, p_github_sha) then
    raise exception 'zeus_spärr: dispatchbindningens task/repository/workflow/ref/SHA matchar inte reservationen';
  end if;
  if p.reservationslage <> 'aktiv'
     or p.lage not in ('dispatch_reserverad', 'dispatch_bunden')
     or not public.zeus_v5_kedja_godkand(p.id) then
    raise exception 'zeus_spärr: dispatchbindning kräver aktiv, KÖR-godkänd kedja i rätt status';
  end if;
  if p.github_run_id is not null then
    if (p.github_run_id, p.github_run_attempt) is distinct from (p_run_id, p_run_attempt) then
      raise exception 'zeus_spärr: v5-piloten är redan bunden till en annan workflow-körning';
    end if;
    return jsonb_build_object('pilot_id', p.id, 'task_id', p.bygg_task_id,
                              'github_repository', p.github_repository,
                              'github_workflow', p.github_workflow,
                              'github_ref', p.github_ref, 'github_sha', p.github_sha,
                              'run_id', p_run_id, 'run_attempt', 1, 'duplicate', true);
  end if;
  perform set_config('zeus.v5_fn', '1', true);
  update public.zeus_v5_piloter set github_run_id = p_run_id, github_run_attempt = 1,
    lage = 'dispatch_bunden' where id = p.id;
  perform set_config('zeus.v5_fn', '', true);
  return jsonb_build_object('pilot_id', p.id, 'task_id', p.bygg_task_id,
                            'github_repository', p.github_repository,
                            'github_workflow', p.github_workflow,
                            'github_ref', p.github_ref, 'github_sha', p.github_sha,
                            'run_id', p_run_id, 'run_attempt', 1, 'duplicate', false);
end $$;

-- För v5-bygget accepteras ingen databasregistrering från en Re-run.
create or replace function public.zeus_v5_moln_bygglagen_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare p public.zeus_v5_piloter%rowtype;
begin
  select * into p from public.zeus_v5_piloter where bygg_task_id = new.task_id;
  if not found then return new; end if;
  if new.github_run_attempt <> 1 or p.github_run_id is null
     or (new.github_run_id, new.github_run_attempt) is distinct from
        (p.github_run_id, p.github_run_attempt)
     or new.bas_sha is distinct from p.github_sha then
    raise exception 'zeus_spärr: v5-bygget kräver sin enda bundna run, bas-SHA och attempt=1';
  end if;
  return new;
end $$;

create trigger zeus_v5_moln_bygglagen_guard before insert or update on public.zeus_moln_bygglagen
  for each row execute function public.zeus_v5_moln_bygglagen_guard();

create or replace function public.zeus_v5_pilot_slutfor(
  p_markor text, p_utfall text, p_runner_faktisk_sek numeric
) returns jsonb language plpgsql security definer set search_path = public as $$
declare
  p public.zeus_v5_piloter%rowtype;
  v_modell_faktisk numeric;
  v_over boolean;
  v_evidence boolean;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara den betrodda exekveraren avslutar v5-piloten';
  end if;
  select * into p from public.zeus_v5_piloter where markor = p_markor for update;
  if not found or p.github_run_attempt is distinct from 1 then
    raise exception 'zeus_spärr: v5-piloten saknar sin bundna förstagångskörning';
  end if;
  if p.reservationslage = 'frislappt' then
    if p_utfall in ('klar', 'misslyckad')
       and p.lage = p_utfall
       and p_runner_faktisk_sek is not null
       and p_runner_faktisk_sek::text not in ('NaN', 'Infinity', '-Infinity')
       and p_runner_faktisk_sek >= 0
       and p.runner_faktisk_sek = round(p_runner_faktisk_sek, 4) then
      return jsonb_build_object('pilot_id', p.id, 'lage', p.lage,
                                'reservation', 'frislappt', 'slutford', true,
                                'duplicate', true);
    end if;
    raise exception 'zeus_spärr: v5-piloten är redan slutavräknad och får inte återöppnas';
  elsif p.reservationslage = 'okand_kostnad' then
    raise exception 'zeus_spärr: v5-piloten har sticky okänd kostnad och får inte frisläppas eller återöppnas';
  end if;
  if p_utfall = 'okand_kostnad' then
    if p_runner_faktisk_sek is not null then
      raise exception 'zeus_spärr: okänd runnerkostnad anges inte som ett belopp';
    end if;
    perform set_config('zeus.v5_fn', '1', true);
    update public.zeus_v5_piloter set lage = 'okand_kostnad', reservationslage = 'okand_kostnad'
      where id = p.id;
    perform set_config('zeus.v5_fn', '', true);
  elsif p_utfall in ('klar', 'misslyckad') then
    if p.reservationslage <> 'aktiv' then
      raise exception 'zeus_spärr: v5-piloten har okänd/överskriden kostnad och får inte frisläppas';
    end if;
    if p_runner_faktisk_sek is null or p_runner_faktisk_sek::text in ('NaN', 'Infinity', '-Infinity')
       or p_runner_faktisk_sek < 0 then
      -- När runnern redan kan ha haft effekt får ett ogiltigt eller okänt
      -- kvitto aldrig lämna kedjan aktiv för ett senare lägre retry.
      perform set_config('zeus.v5_fn', '1', true);
      update public.zeus_v5_piloter
         set lage = 'okand_kostnad', reservationslage = 'okand_kostnad'
       where id = p.id;
      perform set_config('zeus.v5_fn', '', true);
      return jsonb_build_object('pilot_id', p.id, 'lage', 'okand_kostnad',
                                'reservation', 'behallen', 'slutford', false,
                                'orsak', 'runnerkostnad_okand_eller_ogiltig');
    elsif p_runner_faktisk_sek > p.runner_reserv_sek then
      -- Ett ändligt, icke-negativt kvitto är känd faktisk kostnad även när
      -- det överskrider reservationen. Bokför hela beloppet i avstämnings-
      -- månaden, stäng kedjan och behåll hela 39,80-reservationen.
      perform set_config('zeus.v5_fn', '1', true);
      update public.zeus_v5_piloter
         set lage = 'okand_kostnad', reservationslage = 'okand_kostnad',
             runner_faktisk_sek = round(p_runner_faktisk_sek, 4),
             runner_avstamd_at = now()
       where id = p.id;
      perform set_config('zeus.v5_fn', '', true);
      return jsonb_build_object('pilot_id', p.id, 'lage', 'okand_kostnad',
                                'reservation', 'behallen', 'slutford', false,
                                'orsak', 'runnerkostnad_over_reservation');
    end if;
    if exists (
      select 1 from public.zeus_v5_betalsteg s
      join public.zeus_vaxel_log v on v.id = s.vaxel_log_id
      where s.pilot_id = p.id and v.status in ('reserverad', 'osaker')
    ) or exists (select 1 from public.zeus_v5_betalsteg s
                 where s.pilot_id = p.id and s.status = 'reserverad') then
      raise exception 'zeus_spärr: betalsteg är fortfarande reserverade eller har okänd kostnad';
    end if;
    if not public.zeus_v5_kedja_godkand(p.id) then
      raise exception 'zeus_spärr: slutavräkning kräver pilotens KÖR och giltiga ägargodkännande';
    end if;
    select coalesce(sum(v.kostnad_sek), 0),
           coalesce(bool_or(v.kostnad_sek > s.kostnadstak_sek), false)
      into v_modell_faktisk, v_over
      from public.zeus_v5_betalsteg s
      join public.zeus_vaxel_log v on v.id = s.vaxel_log_id
      where s.pilot_id = p.id and v.status not in ('reserverad', 'osaker');
    if exists (
      select 1 from public.zeus_vaxel_log v
      where (v.task_id = p.bygg_task_id
             or exists (select 1 from public.agent_tasks t
                        where t.id = v.task_id and t.rad_id = p.rad_id))
        and not exists (select 1 from public.zeus_v5_betalsteg s
                        where s.pilot_id = p.id and s.vaxel_log_id = v.id)
    ) then
      raise exception 'zeus_spärr: pilotens faktiska modellkostnad saknar v5-reservation';
    end if;
    if v_over or v_modell_faktisk + p_runner_faktisk_sek > p.max_total_sek then
      perform set_config('zeus.v5_fn', '1', true);
      update public.zeus_v5_piloter
         set lage = 'okand_kostnad', reservationslage = 'okand_kostnad',
             runner_faktisk_sek = round(p_runner_faktisk_sek, 4),
             runner_avstamd_at = now()
       where id = p.id;
      perform set_config('zeus.v5_fn', '', true);
      return jsonb_build_object('pilot_id', p.id, 'lage', 'okand_kostnad',
                                'reservation', 'behallen', 'slutford', false,
                                'orsak', 'faktisk_kostnad_over_reservation_eller_39_80');
    end if;
    select exists (
      select 1 from public.zeus_moln_bygglagen m
      where m.task_id = p.bygg_task_id
        and (m.github_run_id, m.github_run_attempt) = (p.github_run_id, 1)
        and m.steg = 'publicerad' and m.test_ok is true
        and public.zeus_moln_bygge_testfel(m.test_resultat, m.commit_sha) is null
        and m.mal_ref ~ '^zeus/b-'
        and m.kvitto ->> 'commit' = m.commit_sha
        and m.kvitto ->> 'ref' = m.mal_ref
    ) into v_evidence;
    if not v_evidence then
      raise exception 'zeus_spärr: slutavräkning kräver terminal molnrad, gröna tester och verifierad preview-branch';
    end if;
    perform set_config('zeus.v5_fn', '1', true);
    update public.zeus_v5_piloter set lage = p_utfall, reservationslage = 'frislappt',
      runner_faktisk_sek = round(p_runner_faktisk_sek, 4), runner_avstamd_at = now()
      where id = p.id;
    perform set_config('zeus.v5_fn', '', true);
  else
    raise exception 'zeus_spärr: utfallet är klar, misslyckad eller okand_kostnad';
  end if;
  return jsonb_build_object('pilot_id', p.id, 'lage', p_utfall,
                            'reservation', case when p_utfall = 'okand_kostnad' then 'behallen' else 'frislappt' end,
                            'slutford', p_utfall <> 'okand_kostnad');
end $$;

-- RLS/ACL: inga direkta API-tabellrättigheter. Endast smala RPC:er.
alter table public.zeus_v5_piloter enable row level security;
alter table public.zeus_v5_betalsteg enable row level security;
revoke all on public.zeus_v5_piloter, public.zeus_v5_betalsteg from public, anon, authenticated, service_role;

revoke all on function public.zeus_v5_pilot_skapa(text, text, text, text) from public, anon, service_role;
grant execute on function public.zeus_v5_pilot_skapa(text, text, text, text) to authenticated;
revoke all on function public.zeus_v5_pilot_bind_bygge(text, uuid) from public, anon, service_role;
grant execute on function public.zeus_v5_pilot_bind_bygge(text, uuid) to authenticated;

revoke all on function public.zeus_v5_betalsteg_reservera(text, uuid, text, text, text, text, numeric)
  from public, anon, authenticated;
grant execute on function public.zeus_v5_betalsteg_reservera(text, uuid, text, text, text, text, numeric)
  to service_role;
revoke all on function public.zeus_v5_dispatch_reservera(text, uuid, text, text, text, text, numeric, integer, text, text, timestamptz)
  from public, anon, authenticated;
grant execute on function public.zeus_v5_dispatch_reservera(text, uuid, text, text, text, text, numeric, integer, text, text, timestamptz)
  to service_role;
revoke all on function public.zeus_v5_dispatch_bind(text, uuid, uuid, text, text, text, text, bigint, integer)
  from public, anon, authenticated;
grant execute on function public.zeus_v5_dispatch_bind(text, uuid, uuid, text, text, text, text, bigint, integer)
  to service_role;
revoke all on function public.zeus_v5_pilot_slutfor(text, text, numeric)
  from public, anon, authenticated;
grant execute on function public.zeus_v5_pilot_slutfor(text, text, numeric) to service_role;

revoke all on function public.zeus_v5_tabell_guard()
  from public, anon, authenticated, service_role;
revoke all on function public.zeus_v5_vaxel_guard()
  from public, anon, authenticated, service_role;
revoke all on function public.zeus_v5_moln_bygglagen_guard()
  from public, anon, authenticated, service_role;
revoke all on function public.zeus_v5_installationskrav()
  from public, anon, authenticated, service_role;
revoke all on function public.zeus_v5_kedja_godkand(uuid)
  from public, anon, authenticated, service_role;
revoke all on function public.zeus_rad_dygnsgrind(uuid)
  from public, anon, authenticated, service_role;

-- Testhjälparen använder samma ägarflöde för order/råd/godkännande/bygge.
-- Den är stängd för alla API-roller och används bara av rollback-självtestet
-- och samtidighetsprovet i den isolerade CI-databasen.
create or replace function public.zeus_v5_test_godkand_pilot(p_markor text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  a jsonb;
  g jsonb;
  t jsonb;
  p public.zeus_v5_piloter%rowtype;
  v_domare uuid;
  v_bedomning uuid;
  v_sha text := encode(sha256(convert_to('KÖR hög: v5-självtestets råd godkänner.', 'UTF8')), 'hex');
begin
  perform set_config('request.jwt.claims',
    '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
  a := public.zeus_v5_pilot_skapa(p_markor, 'Självtest v5 godkänd',
    'Självtest: godkänd versionsbunden kedja för dispatch och settlement.',
    'zeus-digital-product-storefront');
  select * into p from public.zeus_v5_piloter where id = (a ->> 'pilot_id')::uuid;
  select id into v_domare from public.agent_tasks where rad_id = p.rad_id and rad_roll = 'domare';
  perform set_config('zeus.bedomning_fn', '1', true);
  insert into public.zeus_bedomningar
    (rad_id, domare_task_id, version, utlatande, sha, utlatande_kod, sakerhet)
  values (p.rad_id, v_domare, 1, 'KÖR hög: v5-självtestets råd godkänner.', v_sha, 'KÖR', 'hög')
  returning id into v_bedomning;
  perform set_config('zeus.bedomning_fn', '', true);
  g := public.zeus_bygg_godkann(v_bedomning, v_sha,
    'Exakt två nya versionsbundna molnprobfiler, ingen merge.', 11.00, null);
  t := public.zeus_bygg_starta((g ->> 'id')::uuid,
    'Bygg exakt de två godkända v5-molnprobfilerna.', 11.00);
  perform public.zeus_v5_pilot_bind_bygge(p.markor, (t ->> 'task_id')::uuid);
  return jsonb_build_object('pilot_id', p.id, 'task_id', t ->> 'task_id');
end $$;

revoke all on function public.zeus_v5_test_godkand_pilot(text)
  from public, anon, authenticated, service_role;

create or replace function public.zeus_selftest_v5_budget_idempotens()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  v_msg text;
  a jsonb;
  b jsonb;
  p public.zeus_v5_piloter%rowtype;
  v_task uuid;
  v_nonce uuid;
  v_fore numeric;
begin
  -- 1. Skapandet är idempotent och reserverar exakt 39,80 globalt.
  v_msg := null;
  begin
    perform set_config('request.jwt.claims',
      '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
    v_fore := public.zeus_budget_reserverat();
    a := public.zeus_v5_pilot_skapa('ZEUS_CLOUD_AUTH_V5_20990101', 'Självtest v5',
      'Självtest: ska exakt en avgränsad molnpilot skapas?', 'zeus-digital-product-storefront');
    b := public.zeus_v5_pilot_skapa('ZEUS_CLOUD_AUTH_V5_20990101', 'Självtest v5',
      'Självtest: ska exakt en avgränsad molnpilot skapas?', 'zeus-digital-product-storefront');
    select * into p from public.zeus_v5_piloter where id = (a ->> 'pilot_id')::uuid;
    if (a ->> 'duplicate')::boolean or not (b ->> 'duplicate')::boolean
       or (a ->> 'pilot_id') is distinct from (b ->> 'pilot_id')
       or public.zeus_budget_reserverat() - v_fore <> 39.8000
       or (select count(*) from public.agent_tasks where rad_id = p.rad_id) <> 2 then
      v_msg := 'idempotens, reservation eller rådsantal är fel';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then v_msg := sqlerrm; end if;
  end;
  test := 'unik pilot/order/råd och atomisk 39,80-reservation';
  ok := v_msg is null; detalj := coalesce(v_msg, 'ok'); return next;

  -- 2. Samma markör med annat innehåll stoppas.
  v_msg := null;
  begin
    perform set_config('request.jwt.claims',
      '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
    perform public.zeus_v5_pilot_skapa('ZEUS_CLOUD_AUTH_V5_20990102', 'Självtest v5',
      'Självtest: första oföränderliga frågan för pilotmarkören.', 'zeus-digital-product-storefront');
    begin
      perform public.zeus_v5_pilot_skapa('ZEUS_CLOUD_AUTH_V5_20990102', 'Självtest v5 ändrad',
        'Självtest: en annan fråga får aldrig återanvända markören.', 'zeus-digital-product-storefront');
      v_msg := 'markörkonflikt accepterades';
    exception when others then
      if sqlerrm not like 'zeus_spärr: pilotmarkören%' then v_msg := sqlerrm; end if;
    end;
    if v_msg is null then
      begin
        perform public.zeus_v5_pilot_skapa('ZEUS_CLOUD_AUTH_V4_20990102', 'Fel version v4',
          'Självtest: en v4-markör får aldrig öppna v5-kedjan.', 'zeus-digital-product-storefront');
        v_msg := 'v4-markör accepterades av v5-porten';
      exception when others then
        if sqlerrm not like 'zeus_spärr: v5-piloten kräver giltig markör%' then v_msg := sqlerrm; end if;
      end;
    end if;
    if v_msg is null then
      begin
        perform public.zeus_v5_pilot_skapa('ZEUS_CLOUD_AUTH_V6_20990102', 'Fel version v6',
          'Självtest: en v6-markör får aldrig öppna v5-kedjan.', 'zeus-digital-product-storefront');
        v_msg := 'v6-markör accepterades av v5-porten';
      exception when others then
        if sqlerrm not like 'zeus_spärr: v5-piloten kräver giltig markör%' then v_msg := sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then v_msg := sqlerrm; end if;
  end;
  test := 'v5-markör och replay kräver exakt version och byteidentiskt innehåll';
  ok := v_msg is null; detalj := coalesce(v_msg, 'ok'); return next;

  -- 3. Dispatch-CAS lämnar bara en ny reservation och attempt 1.
  v_msg := null;
  begin
    a := public.zeus_v5_test_godkand_pilot('ZEUS_CLOUD_AUTH_V5_20990103');
    select * into p from public.zeus_v5_piloter where id = (a ->> 'pilot_id')::uuid;
    v_task := (a ->> 'task_id')::uuid;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    begin
      perform public.zeus_v5_dispatch_reservera(p.markor, v_task,
        'Carneteg/Project-Zeus', '.github/workflows/fel.yml', 'refs/heads/main', repeat('d', 40),
        0.078, 100,
        'https://docs.github.com/en/billing/reference/actions-minute-multipliers', repeat('a', 64), now());
      v_msg := 'fel workflow accepterades av reservationen';
    exception when others then
      if sqlerrm not like 'zeus_spärr: dispatch kräver pilotens exakta%' then v_msg := sqlerrm; end if;
    end;
    a := public.zeus_v5_dispatch_reservera(p.markor, v_task,
      'Carneteg/Project-Zeus', '.github/workflows/zeus-build-live.yml',
      'refs/heads/main', repeat('d', 40), 0.078, 100,
      'https://docs.github.com/en/billing/reference/actions-minute-multipliers', repeat('a', 64), now());
    v_nonce := (a ->> 'dispatch_nonce')::uuid;
    b := public.zeus_v5_dispatch_reservera(p.markor, v_task,
      'Carneteg/Project-Zeus', '.github/workflows/zeus-build-live.yml',
      'refs/heads/main', repeat('d', 40), 0.078, 100,
      'https://docs.github.com/en/billing/reference/actions-minute-multipliers', repeat('a', 64), now());
    if not (a ->> 'ny')::boolean or (b ->> 'ny')::boolean
       or (a ->> 'dispatch_nonce') is distinct from (b ->> 'dispatch_nonce')
       or (a ->> 'task_id')::uuid is distinct from v_task
       or a ->> 'github_repository' <> 'Carneteg/Project-Zeus'
       or a ->> 'github_workflow' <> '.github/workflows/zeus-build-live.yml'
       or a ->> 'github_ref' <> 'refs/heads/main'
       or a ->> 'github_sha' <> repeat('d', 40) then
      v_msg := 'dispatchreservationen var inte exakt-en';
    end if;
    if v_msg is null then
      begin
        perform public.zeus_v5_dispatch_bind(p.markor, v_nonce, v_task,
          'Carneteg/Project-Zeus', '.github/workflows/zeus-build-live.yml',
          'refs/heads/main', repeat('d', 40), 9000001, 2);
        v_msg := 'run_attempt=2 accepterades';
      exception when others then
        if sqlerrm not like 'zeus_spärr: v5 tillåter endast%' then v_msg := sqlerrm; end if;
      end;
    end if;
    if v_msg is null then
      begin
        perform public.zeus_v5_dispatch_bind(p.markor, v_nonce, gen_random_uuid(),
          'Carneteg/Project-Zeus', '.github/workflows/zeus-build-live.yml',
          'refs/heads/main', repeat('d', 40), 9000001, 1);
        v_msg := 'fel bygg-task accepterades av bindningen';
      exception when others then
        if sqlerrm not like 'zeus_spärr: dispatchbindningens task/repository/workflow/ref/SHA%' then v_msg := sqlerrm; end if;
      end;
    end if;
    if v_msg is null then
      begin
        perform public.zeus_v5_dispatch_bind(p.markor, v_nonce, v_task,
          'Carneteg/Project-Zeus', '.github/workflows/fel.yml',
          'refs/heads/main', repeat('d', 40), 9000001, 1);
        v_msg := 'fel workflow accepterades av bindningen';
      exception when others then
        if sqlerrm not like 'zeus_spärr: dispatchbindningens task/repository/workflow/ref/SHA%' then v_msg := sqlerrm; end if;
      end;
    end if;
    if v_msg is null then
      begin
        perform public.zeus_v5_dispatch_bind(p.markor, v_nonce, v_task,
          'Carneteg/Project-Zeus', '.github/workflows/zeus-build-live.yml',
          'refs/heads/fel', repeat('d', 40), 9000001, 1);
        v_msg := 'fel ref accepterades av bindningen';
      exception when others then
        if sqlerrm not like 'zeus_spärr: dispatchbindningens task/repository/workflow/ref/SHA%' then v_msg := sqlerrm; end if;
      end;
    end if;
    if v_msg is null then
      begin
        perform public.zeus_v5_dispatch_bind(p.markor, v_nonce, v_task,
          'Carneteg/Project-Zeus', '.github/workflows/zeus-build-live.yml',
          'refs/heads/main', repeat('e', 40), 9000001, 1);
        v_msg := 'fel SHA accepterades av bindningen';
      exception when others then
        if sqlerrm not like 'zeus_spärr: dispatchbindningens task/repository/workflow/ref/SHA%' then v_msg := sqlerrm; end if;
      end;
    end if;
    if v_msg is null then
      a := public.zeus_v5_dispatch_bind(p.markor, v_nonce, v_task,
        'Carneteg/Project-Zeus', '.github/workflows/zeus-build-live.yml',
        'refs/heads/main', repeat('d', 40), 9000001, 1);
      b := public.zeus_v5_dispatch_bind(p.markor, v_nonce, v_task,
        'Carneteg/Project-Zeus', '.github/workflows/zeus-build-live.yml',
        'refs/heads/main', repeat('d', 40), 9000001, 1);
      if (a ->> 'duplicate')::boolean or not (b ->> 'duplicate')::boolean then
        v_msg := 'bind-replay är inte idempotent';
      end if;
    end if;
    if v_msg is null then
      begin
        perform public.zeus_v5_dispatch_bind(p.markor, v_nonce, v_task,
          'Carneteg/Project-Zeus', '.github/workflows/zeus-build-live.yml',
          'refs/heads/main', repeat('d', 40), 9000009, 1);
        v_msg := 'annat run-ID accepterades efter bindning';
      exception when others then
        if sqlerrm not like 'zeus_spärr: v5-piloten är redan bunden%' then v_msg := sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then v_msg := sqlerrm; end if;
  end;
  test := 'dispatch-CAS binder task/workflow/ref/SHA/run och run_attempt=1';
  ok := v_msg is null; detalj := coalesce(v_msg, 'ok'); return next;

  -- 4. Okänd runnerkostnad behåller hela reservationen.
  v_msg := null;
  begin
    a := public.zeus_v5_test_godkand_pilot('ZEUS_CLOUD_AUTH_V5_20990104');
    select * into p from public.zeus_v5_piloter where id = (a ->> 'pilot_id')::uuid;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    v_task := (a ->> 'task_id')::uuid;
    a := public.zeus_v5_dispatch_reservera(p.markor, v_task,
      'Carneteg/Project-Zeus', '.github/workflows/zeus-build-live.yml',
      'refs/heads/main', repeat('e', 40), 0.078, 100,
      'https://docs.github.com/en/billing/reference/actions-minute-multipliers', repeat('b', 64), now());
    perform public.zeus_v5_dispatch_bind(p.markor, (a ->> 'dispatch_nonce')::uuid, v_task,
      'Carneteg/Project-Zeus', '.github/workflows/zeus-build-live.yml',
      'refs/heads/main', repeat('e', 40), 9000002, 1);
    perform public.zeus_v5_pilot_slutfor(p.markor, 'okand_kostnad', null);
    select * into p from public.zeus_v5_piloter where id = p.id;
    if p.reservationslage <> 'okand_kostnad' or p.max_total_sek <> 39.8000 then
      v_msg := 'okänd kostnad frisläppte eller ändrade reservationen';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then v_msg := sqlerrm; end if;
  end;
  test := 'okänd kostnad behåller reservationen';
  ok := v_msg is null; detalj := coalesce(v_msg, 'ok'); return next;

  -- 5. Tabellerna är privata och RPC-ACL är smal.
  test := 'RLS och smala RPC-rättigheter';
  ok := (select relrowsecurity from pg_class where oid = 'public.zeus_v5_piloter'::regclass)
    and not has_table_privilege('service_role', 'public.zeus_v5_piloter', 'SELECT')
    and has_function_privilege('authenticated', 'public.zeus_v5_pilot_skapa(text,text,text,text)', 'EXECUTE')
    and not has_function_privilege('service_role', 'public.zeus_v5_pilot_skapa(text,text,text,text)', 'EXECUTE')
    and has_function_privilege('service_role',
      'public.zeus_v5_dispatch_reservera(text,uuid,text,text,text,text,numeric,integer,text,text,timestamptz)', 'EXECUTE')
    and not has_function_privilege('authenticated',
      'public.zeus_v5_dispatch_reservera(text,uuid,text,text,text,text,numeric,integer,text,text,timestamptz)', 'EXECUTE')
    and has_function_privilege('service_role',
      'public.zeus_v5_dispatch_bind(text,uuid,uuid,text,text,text,text,bigint,integer)', 'EXECUTE')
    and not has_function_privilege('authenticated',
      'public.zeus_v5_dispatch_bind(text,uuid,uuid,text,text,text,text,bigint,integer)', 'EXECUTE');
  detalj := case when ok then 'ok' else 'fel ACL/RLS' end; return next;
end $$;

revoke all on function public.zeus_selftest_v5_budget_idempotens()
  from public, anon, authenticated, service_role;

notify pgrst, 'reload schema';
