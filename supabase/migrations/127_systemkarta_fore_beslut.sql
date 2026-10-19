-- 127: systembehov före beslut (BO-ZEUS-02 punkt 6, Tobias 2026-10-19: "Systembehov före
-- beslut").
--
-- I 123 ritas systemkartan först när ett mandat sparas. Nu ritas den också när analysen
-- är klar och idén väntar på ägarens beslut. Kartan visas vid godkännandet och säger vad
-- som finns, finns delvis och saknas. Den är information och stoppar inte godkännandet.
-- Efter godkännandet ritas projektets karta som förut.
--
--   zeus_systemkartor.ide_id            Kartan hör till en idé (före beslut) eller ett
--                                       projekt (efter beslut), aldrig båda. Ingen
--                                       främmande nyckel: en raderad idé (122) lämnar
--                                       kartan kvar utan koppling, som rådet.
--   zeus_systemkarta_koa_ide(ide)       Köar ett textuppdrag [SYSTEMKARTA] IDE <id>.
--                                       Körs av en trigger när idén blir vantar_godkannande
--                                       och av ägarens knapp Rita om kartan.
--   zeus_systemkarta_underlag/spara     Hanterar båda sorternas uppdrag.
--   zeus_ide_systemkarta                Vyn: senaste kartan och uppdraget per idé.
--
-- Inga data tas bort eller skrivs över. project_id tillåter null för idéns kartor.

alter table zeus_systemkartor add column ide_id uuid;
alter table zeus_systemkartor alter column project_id drop not null;
alter table zeus_systemkartor add constraint zeus_systemkartor_agare_ett
  check ((project_id is null) <> (ide_id is null));
alter table zeus_systemkartor add constraint zeus_systemkartor_ide_version unique (ide_id, version);
create index zeus_systemkartor_ide on zeus_systemkartor (ide_id) where ide_id is not null;
comment on column zeus_systemkartor.ide_id is
  'Idén som kartan ritades för före ägarens beslut (127). Null för projektets kartor efter beslutet.';

-- Idén ur kartuppdragets mål, eller null.
create or replace function zeus_systemkarta_ide(p_task uuid)
returns uuid language sql stable security definer set search_path = public as $$
  select substring(t.goal from '\[SYSTEMKARTA\] IDE ([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})')::uuid
  from agent_tasks t where t.id = p_task and t.source = 'systemkarta'
$$;

-- Köa ett kartuppdrag för en idé som väntar på beslut (en åt gången per idé).
create or replace function zeus_systemkarta_koa_ide(p_ide uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  i zeus_ideer;
  v_task uuid;
begin
  select * into i from zeus_ideer where id = p_ide;
  if not found or i.status <> 'vantar_godkannande' then
    raise exception 'zeus_spärr: kartan före beslut ritas bara för en idé som väntar på ägarens beslut';
  end if;
  if exists (select 1 from agent_tasks t where t.source = 'systemkarta'
             and t.goal like '%[SYSTEMKARTA] IDE ' || p_ide || '%'
             and t.status in ('pending', 'claimed', 'running')) then
    raise exception 'zeus_spärr: en systemkarta ritas redan för idén';
  end if;
  perform set_config('zeus.systemkarta_fn', '1', true);
  insert into agent_tasks (goal, workspace_id, source)
  values ('[TEXTLÄGE] [SYSTEMKARTA] IDE ' || p_ide || ' Analysen är klar och idén väntar på ägarens beslut. '
          || 'Rita idéns systemkarta: vilka system och lösningar som krävs för att leverera den. Idékortet och '
          || 'inventeringen av det Zeus redan har står efter målet. Markera varje komponent som finns (peka på '
          || 'inventeringen), delvis eller saknas (med åtgärd). Spara kartan med systemkarta_spara. Hitta aldrig '
          || 'på att något finns; finns det inte i inventeringen saknas det. Inget byggs, köps eller beslutas.',
          i.workspace_id, 'systemkarta')
  returning id into v_task;
  perform set_config('zeus.systemkarta_fn', '', true);
  return v_task;
end $$;

-- Kartan ritas när idén blir vantar_godkannande. Ett fel här får aldrig stoppa analysen.
create or replace function zeus_systemkarta_efter_analys()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.status = 'vantar_godkannande' and old.status is distinct from new.status then
    begin
      perform zeus_systemkarta_koa_ide(new.id);
    exception when others then
      insert into agent_events (event_type, data)
      values ('systemkarta_koades_inte', jsonb_build_object('ide_id', new.id, 'fel', left(sqlerrm, 300)));
    end;
  end if;
  return new;
end $$;
create trigger zeus_systemkarta_efter_analys after update of status on zeus_ideer
  for each row execute function zeus_systemkarta_efter_analys();

-- Underlaget: projektet med mandat (123) eller idén före beslut (127).
create or replace function zeus_systemkarta_underlag(p_task uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_projekt uuid := zeus_systemkarta_projekt(p_task);
  v_ide uuid := zeus_systemkarta_ide(p_task);
begin
  if (v_projekt is null and v_ide is null) or not exists (select 1 from agent_tasks t where t.id = p_task
                                                          and t.status in ('claimed', 'running')) then
    raise exception 'zeus_spärr: uppdraget ritar ingen systemkarta just nu';
  end if;
  if v_ide is not null then
    return (select jsonb_build_object(
              'ide_id', i.id, 'project_id', null, 'ide', i.titel, 'kort', i.kort,
              'beslut', 'Idén väntar på ägarens beslut. Inget mandat eller budget är satt.',
              'inventering', zeus_systeminventering(null))
            from zeus_ideer i where i.id = v_ide);
  end if;
  return (select jsonb_build_object(
            'project_id', p.id, 'projekt', p.name,
            'kort', i.kort, 'mandat', to_jsonb(m.mandat), 'acceptanskriterier', m.acceptanskriterier,
            'designreferens', m.designreferens,
            'budget_sek', m.budget_bygge_sek + m.budget_verktyg_sek + m.budget_annonser_sek
                          + coalesce(m.budget_utskick_sek, 0),
            'inventering', zeus_systeminventering(p.id))
          from board_projects p
          join zeus_projektmandat m on m.project_id = p.id
          join zeus_ideer i on i.id = m.ide_id
          where p.id = v_projekt);
end $$;

create or replace function zeus_systemkarta_spara(p_task uuid, p_karta jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_projekt uuid := zeus_systemkarta_projekt(p_task);
  v_ide uuid := zeus_systemkarta_ide(p_task);
  v_fel text := zeus_systemkarta_fel(p_karta);
  v_version int;
  v_id uuid;
begin
  if (v_projekt is null and v_ide is null)
     or not exists (select 1 from agent_tasks t where t.id = p_task and t.status = 'running') then
    raise exception 'zeus_spärr: uppdraget ritar ingen systemkarta just nu';
  end if;
  if v_fel is not null then
    raise exception 'zeus_spärr: kartan nekades: %', v_fel;
  end if;
  if exists (select 1 from zeus_systemkartor s where s.task_id = p_task) then
    raise exception 'zeus_spärr: uppdraget har redan sparat sin karta';
  end if;
  if v_projekt is not null then
    v_version := coalesce((select max(s.version) from zeus_systemkartor s where s.project_id = v_projekt), 0) + 1;
  else
    v_version := coalesce((select max(s.version) from zeus_systemkartor s where s.ide_id = v_ide), 0) + 1;
  end if;
  perform set_config('zeus.systemkarta_fn', '1', true);
  insert into zeus_systemkartor (project_id, ide_id, task_id, version, karta)
  values (v_projekt, case when v_projekt is null then v_ide end, p_task, v_version, p_karta) returning id into v_id;
  perform set_config('zeus.systemkarta_fn', '', true);
  return jsonb_build_object('systemkarta_id', v_id, 'version', v_version,
    'saknas', (select count(*) from jsonb_array_elements(p_karta -> 'komponenter') c where c ->> 'status' = 'saknas'));
end $$;

-- Ägarens knapp: rita om idéns karta.
create or replace function zeus_systemkarta_rita_om_ide(p_ide uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren ritar om en systemkarta';
  end if;
  return jsonb_build_object('ide_id', p_ide, 'task_id', zeus_systemkarta_koa_ide(p_ide), 'status', 'pending');
end $$;

create or replace view zeus_ide_systemkarta with (security_invoker = true) as
select i.id as ide_id, i.titel as ide, i.status as ide_status,
       s.version, s.karta, s.created_at as ritad_at,
       t.status as uppdrag_status, t.created_at as uppdrag_skapat
from zeus_ideer i
left join lateral (select x.* from zeus_systemkartor x where x.ide_id = i.id order by x.version desc limit 1) s on true
left join lateral (select y.status, y.created_at from agent_tasks y where y.source = 'systemkarta'
                   and y.goal like '%[SYSTEMKARTA] IDE ' || i.id || '%'
                   order by y.created_at desc, (y.status in ('pending', 'claimed', 'running')) desc limit 1) t on true
where s.id is not null or t.status is not null;

revoke all on function zeus_systemkarta_ide(uuid) from public, anon, authenticated;
revoke all on function zeus_systemkarta_koa_ide(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_systemkarta_efter_analys() from public, anon, authenticated;
revoke all on function zeus_systemkarta_underlag(uuid) from public, anon, authenticated;
revoke all on function zeus_systemkarta_spara(uuid, jsonb) from public, anon, authenticated;
revoke all on function zeus_systemkarta_rita_om_ide(uuid) from public, anon, service_role;
grant execute on function zeus_systemkarta_underlag(uuid) to service_role;
grant execute on function zeus_systemkarta_spara(uuid, jsonb) to service_role;
grant execute on function zeus_systemkarta_rita_om_ide(uuid) to authenticated;
revoke all on zeus_ide_systemkarta from anon, service_role;
grant select on zeus_ide_systemkarta to authenticated;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_systemkarta_fore_beslut();  Allt rullas tillbaka.
create or replace function zeus_selftest_systemkarta_fore_beslut()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  kort jsonb := jsonb_build_object('problem', 'Ett problem', 'malgrupp', 'En målgrupp', 'konkurrenter', 'Några',
                                   'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Några', 'stoppvillkor', 'Inga köp',
                                   'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Tråd', 'kalla', 'Forum', 'url', 'https://example.com')));
  karta jsonb := jsonb_build_object(
    'sammanfattning', 'Sida finns; betalning saknas.',
    'komponenter', jsonb_build_array(
      jsonb_build_object('id', 'sida', 'namn', 'Landningssida', 'lager', 'gransnitt', 'status', 'finns', 'kalla', 'plattform.publicering', 'utforande', 'automatiskt'),
      jsonb_build_object('id', 'betalning', 'namn', 'Betalning', 'lager', 'betalning', 'status', 'saknas', 'atgard', 'Koppla Stripe', 'utforande', 'blockerat')),
    'kanter', jsonb_build_array());
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com"}';
  other_claims text := '{"role":"authenticated","email":"nagon.annan@example.com"}';
  v_ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  v_ide uuid; v_task uuid; v_task2 uuid; n int; svar jsonb; u jsonb;
  m1 text; m2 text; m3 text; m4 text;
begin
  begin
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla) values (v_ws, 'selftest-127', kort, 'tobias') returning id into v_ide;

    -- 1. En idé i analys får ingen karta; när analysen är klar köas exakt ett kartuppdrag.
    begin
      perform zeus_systemkarta_koa_ide(v_ide);
      m1 := 'en idé i analys fick en karta';
    exception when others then null;
    end;
    update zeus_ideer set status = 'vantar_godkannande' where id = v_ide;
    perform set_config('zeus.ide_fn', '', true);
    select count(*), max(id::text)::uuid into n, v_task from agent_tasks
     where source = 'systemkarta' and goal like '%[SYSTEMKARTA] IDE ' || v_ide || '%';
    if m1 is null and n <> 1 then
      m1 := 'analysen köade ' || n || ' kartuppdrag i stället för ett';
    end if;
    begin
      perform zeus_systemkarta_koa_ide(v_ide);
      m1 := coalesce(m1, 'två kartuppdrag köades samtidigt för samma idé');
    exception when others then null;
    end;

    -- 2. Underlaget bär idékortet och inventeringen men inget mandat; kartan sparas på idén.
    update agent_tasks set status = 'running', claimed_at = now(), started_at = now() where id = v_task;
    u := zeus_systemkarta_underlag(v_task);
    if (u ->> 'ide_id')::uuid is distinct from v_ide or u ->> 'project_id' is not null or u ? 'mandat'
       or not (u ? 'inventering') or u -> 'kort' ->> 'problem' <> 'Ett problem' then
      m2 := 'underlaget är fel: ' || left(u::text, 200);
    else
      svar := zeus_systemkarta_spara(v_task, karta);
      if (svar ->> 'version')::int <> 1 or (svar ->> 'saknas')::int <> 1
         or not exists (select 1 from zeus_systemkartor where task_id = v_task and ide_id = v_ide and project_id is null) then
        m2 := 'kartan sparades inte på idén: ' || svar::text;
      end if;
    end if;

    -- 3. Ägaren ser kartan och kan rita om; en annan användare ser inget och kan inte rita om.
    update agent_tasks set status = 'completed', completed_at = now() where id = v_task;
    perform set_config('request.jwt.claims', owner_claims, true);
    if (select version from zeus_ide_systemkarta where ide_id = v_ide) is distinct from 1 then
      m3 := 'ägaren ser inte kartan i vyn';
    else
      svar := zeus_systemkarta_rita_om_ide(v_ide);
      v_task2 := (svar ->> 'task_id')::uuid;
      if v_task2 is null or (select uppdrag_status from zeus_ide_systemkarta where ide_id = v_ide) <> 'pending' then
        m3 := 'Rita om köade inget nytt uppdrag';
      end if;
    end if;
    perform set_config('request.jwt.claims', other_claims, true);
    begin
      perform zeus_systemkarta_rita_om_ide(v_ide);
      m3 := coalesce(m3, 'någon annan än ägaren ritade om kartan');
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', '', true);

    -- 4. Kartan stoppar inte godkännandet, och efter beslutet ritas projektets karta som förut.
    perform set_config('zeus.ide_fn', '1', true);
    update zeus_ideer set status = 'godkand' where id = v_ide;
    perform set_config('zeus.ide_fn', '', true);
    if (select status from zeus_ideer where id = v_ide) <> 'godkand' then
      m4 := 'kartan stoppade godkännandet';
    elsif exists (select 1 from agent_tasks where source = 'systemkarta' and goal like '%[SYSTEMKARTA] IDE ' || v_ide || '%'
                  and id not in (v_task, v_task2)) then
      m4 := 'godkännandet köade en ny idékarta';
    end if;
    begin
      perform zeus_systemkarta_koa_ide(v_ide);
      m4 := coalesce(m4, 'en godkänd idé fick en ny karta före beslut');
    exception when others then null;
    end;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      m1 := coalesce(m1, sqlerrm); m2 := coalesce(m2, sqlerrm); m3 := coalesce(m3, sqlerrm); m4 := coalesce(m4, sqlerrm);
    end if;
  end;
  perform set_config('request.jwt.claims', '', true);

  test := 'när analysen är klar köas exakt ett kartuppdrag för idén; ingen karta under analysen';
  ok := m1 is null; detalj := coalesce(m1, 'ok'); return next;
  test := 'underlaget bär idékortet och inventeringen utan mandat, och kartan sparas på idén';
  ok := m2 is null; detalj := coalesce(m2, 'ok'); return next;
  test := 'ägaren ser kartan före beslutet och kan rita om; ingen annan';
  ok := m3 is null; detalj := coalesce(m3, 'ok'); return next;
  test := 'kartan stoppar inte godkännandet, och en godkänd idé får ingen ny karta före beslut';
  ok := m4 is null; detalj := coalesce(m4, 'ok'); return next;

  test := 'rättigheterna: bara agenten sparar, bara ägaren ritar om, anonym och service_role ser inte vyn';
  ok := not has_function_privilege('authenticated', 'zeus_systemkarta_koa_ide(uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_systemkarta_koa_ide(uuid)', 'execute')
    and not has_function_privilege('anon', 'zeus_systemkarta_rita_om_ide(uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_systemkarta_rita_om_ide(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_systemkarta_spara(uuid, jsonb)', 'execute')
    and not has_table_privilege('anon', 'zeus_ide_systemkarta', 'select')
    and position('public.is_admin()' in pg_get_functiondef('zeus_systemkarta_rita_om_ide(uuid)'::regprocedure)) > 0;
  detalj := case when ok then 'ok' else 'en funktion eller vyn är öppen för fel roll' end; return next;
end $$;

revoke all on function zeus_selftest_systemkarta_fore_beslut() from public, anon, authenticated, service_role;
