-- 130: automatiska leveranssteg kopplas och verifieras utan ägarens klick (BO-ZEUS-01).
--
-- I 124 kopplar ägaren ett projektuppdrag till ett automatiskt steg i Kommandobryggan och
-- verifierar det när uppdraget är slutfört. Nu gör Zeus det själv:
--
--   zeus_leveranssteg_for_uppdrag(task)   Projektuppdragets steg (bara metadata), så att agenten
--                                         ser vilket automatiskt steg uppdraget utför. Bara workern.
--   agenten kopplar med zeus_leveranssteg_koppla_uppdrag (124, oförändrad): samma projekt, bara
--                                         automatiska steg, ett uppdrag per period.
--   zeus_leveranssteg_uppdrag_klart(task) Workern anropar den när ett projektuppdrag är slutfört.
--                                         Uppdragets automatiska steg i aktuell period blir klara,
--                                         och steg som väntar på dem blir redo. Ett uppdrag som inte
--                                         är slutfört verifierar aldrig. Ett fel per steg loggas och
--                                         stoppar inte de andra. (En trigger valdes bort: självtesterna
--                                         i 124 och 125 verifierar själva efter att uppdraget slutförts.)
--
-- Manuella och blockerade steg berörs inte: de kvitteras och beslutas av ägaren som förut.
-- Inga data tas bort eller skrivs över.

create or replace function zeus_leveranssteg_for_uppdrag(p_task uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  t agent_tasks;
begin
  select * into t from agent_tasks where id = p_task;
  if not found or t.projekt_id is null or t.status not in ('claimed', 'running') then
    raise exception 'zeus_spärr: bara ett pågående projektuppdrag läser sina leveranssteg';
  end if;
  return coalesce((select jsonb_agg(jsonb_build_object(
            'steg_id', s.id, 'titel', s.titel, 'lage', s.lage, 'status', s.status, 'period', s.period,
            'redo', zeus_leveranssteg_redo(s.id), 'uppdrag_id', zeus_leveranssteg_periodens_uppdrag(s.id),
            'kopplat_till_detta_uppdrag', zeus_leveranssteg_periodens_uppdrag(s.id) is not distinct from p_task)
          order by s.created_at, s.id)
          from zeus_leveranssteg s where s.project_id = t.projekt_id), '[]'::jsonb);
end $$;

-- Verifierar de automatiska steg som ett slutfört uppdrag är kopplat till i stegets aktuella period.
create or replace function zeus_leveranssteg_uppdrag_klart(p_task uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks;
  s zeus_leveranssteg;
  klara jsonb := '[]'::jsonb;
  fel jsonb := '[]'::jsonb;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara workern rapporterar att ett projektuppdrag är slutfört';
  end if;
  select * into t from agent_tasks where id = p_task;
  if not found or t.projekt_id is null or t.status <> 'completed' then
    raise exception 'zeus_spärr: bara ett slutfört projektuppdrag verifierar sina steg';
  end if;
  for s in select x.* from zeus_leveranssteg x
            join zeus_leveranssteg_uppdrag u on u.steg_id = x.id and u.period = x.period and u.task_id = p_task
           where x.lage = 'automatiskt' and x.status <> 'klar'
           order by x.created_at, x.id
  loop
    begin
      if zeus_leveranssteg_periodens_uppdrag(s.id) is distinct from p_task then
        continue;  -- ett senare uppdrag har ersatt det här i perioden
      end if;
      perform set_config('zeus.leveranssteg_fn', '1', true);
      update zeus_leveranssteg set status = 'klar', forsta_klar_at = coalesce(forsta_klar_at, now()) where id = s.id;
      perform set_config('zeus.leveranssteg_fn', '', true);
      insert into agent_events (event_type, task_id, data)
      values ('leveranssteg_verifierat_automatiskt', p_task, jsonb_build_object('steg_id', s.id, 'period', s.period));
      klara := klara || to_jsonb(s.id);
    exception when others then
      perform set_config('zeus.leveranssteg_fn', '', true);
      insert into agent_events (event_type, task_id, data)
      values ('leveranssteg_verifierades_inte', p_task, jsonb_build_object('steg_id', s.id, 'fel', left(sqlerrm, 300)));
      fel := fel || jsonb_build_object('steg_id', s.id, 'fel', left(sqlerrm, 300));
    end;
  end loop;
  return jsonb_build_object('task_id', p_task, 'klara', klara, 'fel', fel);
end $$;

revoke all on function zeus_leveranssteg_for_uppdrag(uuid) from public, anon, authenticated;
grant execute on function zeus_leveranssteg_for_uppdrag(uuid) to service_role;
revoke all on function zeus_leveranssteg_uppdrag_klart(uuid) from public, anon, authenticated;
grant execute on function zeus_leveranssteg_uppdrag_klart(uuid) to service_role;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_leveranssteg_auto();  Allt rullas tillbaka.
create or replace function zeus_selftest_leveranssteg_auto()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  manuell jsonb := jsonb_build_object('ansvarig', 'Tobias', 'instruktion', jsonb_build_array('Lägg upp produkten'),
                                      'uppskattad_min', 10, 'verifiering', 'Produkten syns');
  v_ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  v_projekt uuid; s_a uuid; s_b uuid; s_m uuid; t_ok uuid; t_fel uuid; lista jsonb;
  m1 text; m2 text; m3 text; m4 text;
begin
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into board_projects (name, thesis, status) values ('selftest-130', 'selftest', 'aktiv') returning id into v_projekt;
    perform set_config('request.jwt.claims', agent_claims, true);
    s_a := (zeus_leveranssteg_foresla(v_projekt, 'Sidan byggs', 'automatiskt', 'Publiceringen finns redan i Zeus') ->> 'steg_id')::uuid;
    s_b := (zeus_leveranssteg_foresla(v_projekt, 'Sidan publiceras', 'automatiskt', 'Görs efter bygget',
                                      '{}', null, array[s_a]) ->> 'steg_id')::uuid;
    s_m := (zeus_leveranssteg_foresla(v_projekt, 'Stripe-kontot', 'manuellt_godkant', 'Kräver ägaren', manuell) ->> 'steg_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_leveranssteg_besluta(s_a, 'automatiskt', 'Prövad i drift', (select version from zeus_leveranssteg where id = s_a));
    perform zeus_leveranssteg_besluta(s_b, 'automatiskt', 'Prövad i drift', (select version from zeus_leveranssteg where id = s_b));
    perform zeus_leveranssteg_besluta(s_m, 'manuellt_godkant', 'Jag gör det', (select version from zeus_leveranssteg where id = s_m));
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, status)
    values ('[PROJEKT] selftest 130 ok', v_ws, v_projekt, 'bygg', 'running') returning id into t_ok;
    insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, status)
    values ('[PROJEKT] selftest 130 fel', v_ws, v_projekt, 'bygg', 'running') returning id into t_fel;
    perform set_config('zeus.projekt_fn', '', true);

    -- 1. Agenten ser projektets steg (bara metadata) och kopplar uppdraget till det automatiska steget.
    perform set_config('request.jwt.claims', agent_claims, true);
    lista := zeus_leveranssteg_for_uppdrag(t_ok);
    if jsonb_array_length(lista) <> 3 or exists (select 1 from jsonb_array_elements(lista) e
                                                  where (e ->> 'steg_id')::uuid = s_a and (e ->> 'redo')::boolean is not true) then
      m1 := 'listan är fel: ' || left(lista::text, 200);
    else
      perform zeus_leveranssteg_koppla_uppdrag(s_a, t_ok);
      if not (select (e ->> 'kopplat_till_detta_uppdrag')::boolean from jsonb_array_elements(zeus_leveranssteg_for_uppdrag(t_ok)) e
              where (e ->> 'steg_id')::uuid = s_a) then
        m1 := 'kopplingen syns inte i listan';
      end if;
      begin
        perform zeus_leveranssteg_koppla_uppdrag(s_m, t_ok);
        m1 := coalesce(m1, 'ett manuellt steg kopplades till ett uppdrag');
      exception when others then null;
      end;
    end if;

    -- 2. Ett uppdrag som inte är slutfört verifierar aldrig; att det slutförs gör ingenting av sig självt.
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'failed', completed_at = now() where id = t_fel;
    perform set_config('request.jwt.claims', agent_claims, true);
    begin
      perform zeus_leveranssteg_uppdrag_klart(t_fel);
      m2 := 'ett misslyckat uppdrag verifierade';
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', completed_at = now() where id = t_ok;
    if m2 is null and (select status from zeus_leveranssteg where id = s_a) <> 'oppen' then
      m2 := 'steget blev klart utan workerns rapport';
    end if;

    -- 3. Workern rapporterar att det kopplade uppdraget är slutfört: steget blir klart och nästa steg redo.
    perform set_config('request.jwt.claims', agent_claims, true);
    if (zeus_leveranssteg_uppdrag_klart(t_ok) -> 'klara') <> jsonb_build_array(s_a) then
      m3 := 'rapporten verifierade fel steg';
    elsif (zeus_leveranssteg_uppdrag_klart(t_ok) -> 'klara') <> '[]'::jsonb then
      m3 := 'en upprepad rapport verifierade igen';
    end if;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_leveranssteg_uppdrag_klart(t_ok);
      m3 := coalesce(m3, 'någon annan än workern rapporterade');
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', '', true);
    if m3 is not null then
      null;
    elsif (select status from zeus_leveranssteg where id = s_a) <> 'klar' then
      m3 := 'steget blev inte klart när uppdraget slutfördes';
    elsif not zeus_leveranssteg_redo(s_b) then
      m3 := 'nästa steg blev inte redo';
    elsif (select status from zeus_leveranssteg where id = s_b) <> 'oppen' then
      m3 := 'ett steg utan kopplat uppdrag verifierades';
    elsif not exists (select 1 from agent_events where task_id = t_ok and event_type = 'leveranssteg_verifierat_automatiskt') then
      m3 := 'verifieringen loggades inte';
    end if;

    -- 4. Bara workern läser listan, och bara för ett pågående projektuppdrag.
    perform set_config('request.jwt.claims', agent_claims, true);
    begin
      perform zeus_leveranssteg_for_uppdrag(t_ok);
      m4 := 'ett avslutat uppdrag läste stegen';
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', '', true);
    if has_function_privilege('authenticated', 'zeus_leveranssteg_uppdrag_klart(uuid)', 'execute')
       or has_function_privilege('authenticated', 'zeus_leveranssteg_for_uppdrag(uuid)', 'execute')
       or has_function_privilege('anon', 'zeus_leveranssteg_for_uppdrag(uuid)', 'execute')
       or not has_function_privilege('service_role', 'zeus_leveranssteg_for_uppdrag(uuid)', 'execute') then
      m4 := coalesce(m4, 'rättigheterna för listan är fel');
    end if;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      m1 := coalesce(m1, sqlerrm); m2 := coalesce(m2, sqlerrm); m3 := coalesce(m3, sqlerrm); m4 := coalesce(m4, sqlerrm);
    end if;
  end;
  perform set_config('request.jwt.claims', '', true);

  test := 'agenten ser projektets steg och kopplar uppdraget bara till ett automatiskt steg';
  ok := m1 is null; detalj := coalesce(m1, 'ok'); return next;
  test := 'ett misslyckat uppdrag verifierar aldrig, och inget blir klart utan workerns rapport';
  ok := m2 is null; detalj := coalesce(m2, 'ok'); return next;
  test := 'workerns rapport om ett slutfört uppdrag gör steget klart en gång, nästa steg redo, och loggas';
  ok := m3 is null; detalj := coalesce(m3, 'ok'); return next;
  test := 'bara workern läser listan, och bara för ett pågående projektuppdrag';
  ok := m4 is null; detalj := coalesce(m4, 'ok'); return next;
end $$;

revoke all on function zeus_selftest_leveranssteg_auto() from public, anon, authenticated, service_role;
