-- 066: Claude sköter driften (Tobias beslut 2026-10-14, smal variant).
--
-- Claude får avbryta uppdrag, avfärda uppdrag i felkön, köra om ett bygge
-- som Tobias redan har godkänt (inom godkännandets återstående budget), och
-- skicka en fast lista driftkommandon till workern. Godkännanden och nya
-- pengar är fortfarande Tobias klick i Kommandobryggan: här finns inget sätt
-- att godkänna, ändra budget eller svara på ett godkännande.
--
--   zeus_drift(atgard, args, motivering)
--     Körs bara från en direkt databassession som postgres (Supabase-
--     verktyget). anon, authenticated och service_role saknar rätt. Ingen
--     ägaridentitet lånas: funktionen kontrollerar själv godkännandet.
--     Varje anrop loggas i zeus_drift_logg, även de som misslyckas.
--
--   zeus_driftkommandon
--     starta_om, hamta_kod, stada_arbetskopior, status. Workern hämtar dem
--     mellan uppdragen och svarar. Aldrig fria skalkommandon.

create table zeus_drift_logg (
  id          bigserial primary key,
  aktor       text not null default 'claude',
  atgard      text not null,
  args        jsonb not null default '{}'::jsonb,
  motivering  text,
  ok          boolean not null,
  resultat    jsonb,
  fel         text,
  skapad_at   timestamptz not null default now()
);
create index zeus_drift_logg_tid on zeus_drift_logg (skapad_at desc);
alter table zeus_drift_logg enable row level security;
create policy zeus_drift_logg_agare on zeus_drift_logg for select to authenticated using (public.is_admin());
revoke all on zeus_drift_logg from anon, authenticated, service_role;
grant select on zeus_drift_logg to authenticated;

create table zeus_driftkommandon (
  id          uuid primary key default gen_random_uuid(),
  worker_id   uuid not null references agent_workers(id) on delete cascade,
  kommando    text not null check (kommando in ('starta_om', 'hamta_kod', 'stada_arbetskopior', 'status')),
  status      text not null default 'ny' check (status in ('ny', 'pagar', 'klar', 'fel')),
  resultat    jsonb,
  skapad_at   timestamptz not null default now(),
  hamtad_at   timestamptz,
  klar_at     timestamptz
);
create index zeus_driftkommandon_ny on zeus_driftkommandon (worker_id, skapad_at) where status = 'ny';
alter table zeus_driftkommandon enable row level security;
create policy zeus_driftkommandon_agare on zeus_driftkommandon for select to authenticated using (public.is_admin());
revoke all on zeus_driftkommandon from anon, authenticated, service_role;
grant select on zeus_driftkommandon to authenticated;

-- Workern: nästa nya kommando (markeras pagar, hämtas bara en gång) och svaret.
create or replace function zeus_driftkommando_hamta(p_worker_id uuid)
returns setof zeus_driftkommandon
language plpgsql security definer set search_path = public as $$
begin
  return query
  update zeus_driftkommandon k set status = 'pagar', hamtad_at = now()
   where k.id = (select id from zeus_driftkommandon
                  where worker_id = p_worker_id and status = 'ny'
                  order by skapad_at limit 1
                  for update skip locked)
  returning k.*;
end $$;

create or replace function zeus_driftkommando_klar(p_id uuid, p_ok boolean, p_resultat jsonb)
returns void
language plpgsql security definer set search_path = public as $$
begin
  update zeus_driftkommandon
     set status = case when p_ok then 'klar' else 'fel' end,
         resultat = coalesce(p_resultat, '{}'::jsonb),
         klar_at = now()
   where id = p_id and status = 'pagar';
end $$;

-- 061:s zeus_bygg_starta delas i ägarkontroll + intern start, så att ett
-- omförsök på ett befintligt godkännande går samma väg utan lånad identitet.
-- Samma kontroller som förut: giltigt godkännande, målet, budgeten inom
-- godkännandets belopp.
create or replace function zeus_bygg_starta_intern(p_godkannande_id uuid, p_mal text, p_budget_sek numeric)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  g zeus_bygggodkannanden;
  v_mal text := btrim(coalesce(p_mal, ''));
  v_task uuid;
  anvant numeric;
begin
  select * into g from zeus_bygggodkannanden where id = p_godkannande_id;
  if not found or g.status <> 'giltig' then
    raise exception 'zeus_spärr: bygget saknar ett giltigt godkännande';
  end if;
  if length(v_mal) < 10 or length(v_mal) > 4000 then
    raise exception 'zeus_spärr: målet ska vara 10–4000 tecken';
  end if;
  if v_mal ~ '\[(RÅD|STYRELSE|BYGGE|TEXTLÄGE)' then
    raise exception 'zeus_spärr: målet får inte innehålla uppdragsmärkningar';
  end if;
  if p_budget_sek is null or p_budget_sek <= 0 then
    raise exception 'zeus_spärr: uppdraget behöver en budget över 0 kr';
  end if;
  select coalesce(sum(t.budget_sek), 0) into anvant from agent_tasks t where t.bygg_godkannande_id = g.id;
  if anvant + p_budget_sek > g.budget_sek then
    raise exception 'zeus_spärr: godkännandets budget är % kr och % kr är redan tilldelat', g.budget_sek, anvant;
  end if;
  perform set_config('zeus.bygg_fn', '1', true);
  insert into agent_tasks (goal, workspace_id, source, budget_sek, bygg_godkannande_id)
  values ('[BYGGE] ' || v_mal || E'\n\n=== OMFATTNING SOM ÄGAREN GODKÄNT ===\n' || g.omfattning,
          (select id from zeus_workspaces where slug = 'zeus'), 'bygge', p_budget_sek, g.id)
  returning id into v_task;
  perform set_config('zeus.bygg_fn', '', true);
  return jsonb_build_object('task_id', v_task, 'budget_sek', p_budget_sek, 'kvar_sek', g.budget_sek - anvant - p_budget_sek);
end $$;

-- 055:s budgetspärr: ett bygge som startas genom den interna starten får
-- den budget som ryms i ägarens godkännande (kontrollerat ovan), även när
-- det är Claudes omförsök och inte ägarens klick.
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
                 and coalesce(current_setting('zeus.bygg_fn', true), '') = '1') then
    raise exception 'zeus_spärr: bara ägaren sätter en egen budget för ett uppdrag';
  end if;
  return new;
end $$;

create or replace function zeus_bygg_starta(p_godkannande_id uuid, p_mal text, p_budget_sek numeric)
returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren startar ett bygge';
  end if;
  return zeus_bygg_starta_intern(p_godkannande_id, p_mal, p_budget_sek);
end $$;

create or replace function zeus_drift(p_atgard text, p_args jsonb default '{}'::jsonb, p_motivering text default null)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  a jsonb := coalesce(p_args, '{}'::jsonb);
  res jsonb;
  v_id uuid;
  v_task uuid;
  v_kommando text;
  n int;
begin
  if session_user <> 'postgres' then
    raise exception 'zeus_spärr: zeus_drift körs bara från en direkt databassession';
  end if;

  begin
    case p_atgard
      when 'uppdrag_avbryt' then
        v_task := (a ->> 'task_id')::uuid;
        update agent_tasks
           set status = 'cancelled', completed_at = now(),
               error = left('Avbrutet av Claude (drift): '
                            || coalesce(nullif(btrim(a ->> 'orsak'), ''), p_motivering, 'ingen orsak angiven'), 500)
         where id = v_task and status in ('pending', 'claimed', 'running', 'waiting_approval');
        get diagnostics n = row_count;
        if n = 0 then
          raise exception 'zeus_spärr: uppdraget finns inte eller är redan avslutat';
        end if;
        update agent_approvals set status = 'expired', decided_at = now()
         where task_id = v_task and status = 'pending';
        get diagnostics n = row_count;
        res := jsonb_build_object('task_id', v_task, 'status', 'cancelled', 'godkannanden_utgangna', n);

      when 'felko_avfarda' then
        v_task := (a ->> 'task_id')::uuid;
        perform set_config('zeus.uppdrag_fn', '1', true);
        update agent_tasks
           set status = 'cancelled', i_felko = false,
               felko_orsak = felko_orsak || ' Avfärdad av Claude (drift).'
         where id = v_task and i_felko and status = 'failed';
        get diagnostics n = row_count;
        perform set_config('zeus.uppdrag_fn', '', true);
        if n = 0 then
          raise exception 'zeus_spärr: uppdraget ligger inte i felkön';
        end if;
        insert into agent_events (task_id, event_type, data)
        values (v_task, 'felko_avfarda', jsonb_build_object('aktor', 'claude (drift)'));
        res := jsonb_build_object('task_id', v_task, 'status', 'cancelled');

      when 'bygg_om' then
        -- Bara på ett godkännande Tobias redan har gett, och bara när inget
        -- annat uppdrag på det pågår. Budgeten kontrolleras av den interna
        -- starten mot godkännandets återstående belopp.
        v_id := (a ->> 'godkannande_id')::uuid;
        if exists (select 1 from agent_tasks
                    where bygg_godkannande_id = v_id
                      and status in ('pending', 'claimed', 'running', 'waiting_approval')) then
          raise exception 'zeus_spärr: ett bygge på det godkännandet pågår redan';
        end if;
        res := zeus_bygg_starta_intern(v_id, a ->> 'mal', (a ->> 'budget_sek')::numeric);

      when 'driftkommando' then
        v_kommando := a ->> 'kommando';
        select id into v_id from agent_workers
         where name = coalesce(nullif(btrim(a ->> 'worker'), ''), 'tobias-pc-1');
        if v_id is null then
          raise exception 'zeus_spärr: workern finns inte';
        end if;
        insert into zeus_driftkommandon (worker_id, kommando) values (v_id, v_kommando)
        returning jsonb_build_object('kommando_id', id, 'kommando', kommando) into res;

      else
        raise exception 'zeus_spärr: okänd åtgärd %', coalesce(p_atgard, '(tom)');
    end case;

    insert into zeus_drift_logg (atgard, args, motivering, ok, resultat)
    values (coalesce(p_atgard, ''), a, p_motivering, true, res);
    return jsonb_build_object('ok', true, 'resultat', res);
  exception when others then
    insert into zeus_drift_logg (atgard, args, motivering, ok, fel)
    values (coalesce(p_atgard, ''), a, p_motivering, false, left(sqlerrm, 1000));
    return jsonb_build_object('ok', false, 'fel', sqlerrm);
  end;
end $$;

revoke execute on function zeus_drift(text, jsonb, text) from public, anon, authenticated, service_role;
revoke execute on function zeus_bygg_starta_intern(uuid, text, numeric) from public, anon, authenticated, service_role;
revoke execute on function zeus_driftkommando_hamta(uuid) from public, anon, authenticated;
revoke execute on function zeus_driftkommando_klar(uuid, boolean, jsonb) from public, anon, authenticated;
grant execute on function zeus_driftkommando_hamta(uuid) to service_role;
grant execute on function zeus_driftkommando_klar(uuid, boolean, jsonb) to service_role;
