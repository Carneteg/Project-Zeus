-- 204: Försöksloggen räknar bara försökets egen kostnad (Polymorphic Del 4, 2026-11-02).
--
-- Felet: zeus_forsok_logga (203) summerade växelns klara anrop sedan uppdraget startade
-- (agent_tasks.started_at). Ett uppdrag som körs flera gånger får då alla tidigare körningars kostnad
-- på varje nytt försök: Del 4:s försök 15:23 skrevs som 57,68 kr fast det bara varade 0,73 minuter.
-- Fel kostnad per försök ger fel kostnad per godkänt resultat i trappan och fel belopp i takbeslutet.
-- Rättelsen: försöket börjar vid det senaste av uppdragets start, den senaste startade molnkörningen och
-- föregående loggade försök. Bara klara anrop från och med den tiden räknas. Allt annat i funktionen är
-- oförändrat från 203. Inga data ändras; redan loggade försök räknas inte om.
-- Dessutom: byggets kontext (zeus_byggorder_kontext) ger kvar_sek, det som är kvar av orderns budget.

create or replace function zeus_forsok_start(p_task uuid)
returns timestamptz language sql stable set search_path = public as $$
  select greatest(
    (select coalesce(t.started_at, t.created_at) from agent_tasks t where t.id = p_task),
    (select max(m.startad_at) from zeus_moln_korningar m where m.task_id = p_task),
    (select max(f.skapad_at) from zeus_forsok f where f.task_id = p_task))
$$;
revoke all on function zeus_forsok_start(uuid) from public, anon, authenticated, service_role;

-- 203:s funktion; bara kostnadsraden ändras (zeus_forsok_start).
-- Molnbygget loggar varje försök när det slutar (körhistoriken, F38). Databasen räknar nivå, kostnad, felsignatur
-- och prognos, kontrollerar att ett godkännande har alla kriterier uppfyllda (F39), pausar ordern med ett beslut när
-- ett körningstak stoppade försöket (F37) och utvärderar autonomitrappan.
create or replace function zeus_forsok_logga(p_task uuid, p_utfall jsonb)
returns bigint language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks;
  o zeus_byggorder;
  fb zeus_byggorder_forbedomning;
  v_id bigint;
  v_res text := p_utfall ->> 'resultat';
  v_fel text := left(p_utfall ->> 'fel', 2000);
  v_prov text := p_utfall ->> 'leverantor';
  v_mod text := p_utfall ->> 'modell';
  v_krit jsonb := p_utfall -> 'kriterier';
  v_tak jsonb;
  v_kost numeric;
  v_typ text;
  v_sig text;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnbygget loggar försök';
  end if;
  if v_res not in ('godkand', 'underkand', 'fel', 'stoppad') then
    raise exception 'zeus_spärr: okänt resultat';
  end if;
  if v_krit is not null and (jsonb_typeof(v_krit) <> 'array' or exists (
       select 1 from jsonb_array_elements(v_krit) k
        where jsonb_typeof(k -> 'uppfyllt') is distinct from 'boolean' or (k ->> 'nr') is null)) then
    raise exception 'zeus_spärr: kriteriernas utslag har fel format';
  end if;
  if v_res = 'godkand' and exists (select 1 from jsonb_array_elements(coalesce(v_krit, '[]'::jsonb)) k
                                    where not (k ->> 'uppfyllt')::boolean) then
    raise exception 'zeus_spärr: ett godkännande kräver att varje kriterium är uppfyllt';
  end if;
  select * into t from agent_tasks where id = p_task;
  if t.id is null then
    raise exception 'zeus_spärr: uppdraget finns inte';
  end if;
  select * into o from zeus_byggorder where task_id = p_task;
  select * into fb from zeus_byggorder_forbedomning where task_id = p_task order by id desc limit 1;
  v_tak := coalesce(case when fb.bygg then fb.val -> 'tak' end, p_utfall -> 'tak');
  v_kost := coalesce((select sum(l.kostnad_sek) from zeus_vaxel_log l where l.task_id = p_task and l.status = 'klar'
                        and l.created_at >= coalesce(zeus_forsok_start(p_task), t.created_at)), 0);
  v_typ := case when o.id is not null then 'bygg' else coalesce(t.projekt_typ, 'uppdrag') end;
  v_sig := case when v_res = 'godkand' then null else zeus_felsignatur(coalesce(v_fel, v_res)) end;
  insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat,
                           felsignatur, sammanfattning, prognos_sek, prognos_min, roll, verktyg, version, granskare,
                           kriterier, steg, tak_sek, tak_min, tak_steg)
  values (coalesce(o.project_id, t.projekt_id), o.id, p_task, v_typ,
          (select niva from zeus_modell_formaga where provider = v_prov and model = v_mod),
          v_prov, v_mod, round(v_kost, 4), least(greatest((p_utfall ->> 'minuter')::numeric, 0), 1440), v_res,
          v_sig, left(p_utfall ->> 'sammanfattning', 500),
          (fb.val ->> 'prognos_sek')::numeric, fb.minuter, 'bygg',
          case when jsonb_typeof(p_utfall -> 'verktyg') = 'object' then p_utfall -> 'verktyg' else '{}'::jsonb end,
          left(p_utfall ->> 'version', 200), left(p_utfall ->> 'granskare', 200), v_krit,
          least(greatest((p_utfall ->> 'steg')::int, 0), 1000),
          (v_tak ->> 'sek')::numeric, (v_tak ->> 'min')::numeric, (v_tak ->> 'steg')::int)
  returning id into v_id;
  if v_sig in ('kostnadstak', 'tidstak', 'stegtak') and o.id is not null then
    perform zeus_byggorder_paus(o, p_task, 'korningstak', 'stoppad vid ' || v_sig,
      'Försöket stoppades vid ' || case v_sig when 'kostnadstak' then 'kostnadstaket (' || coalesce(v_tak ->> 'sek', '?') || ' kr)'
                                              when 'tidstak' then 'tidstaket (' || coalesce(v_tak ->> 'min', '?') || ' min)'
                                              else 'stegtaket (' || coalesce(v_tak ->> 'steg', '?') || ' modellsteg)' end
        || ' med ' || coalesce(v_prov || '/' || v_mod, 'okänd modell') || '. Kostnad ' || round(v_kost, 2) || ' kr.',
      case v_sig when 'tidstak' then 'Dela delen så att långa körningar får ett eget steg.'
                 else 'Kör igen: förbedömningen ser försöket och väljer nästa steg i trappan.' end,
      jsonb_build_array('Kör igen', 'Dela delen', 'Avbryt delen'), (v_tak ->> 'sek')::numeric);
  end if;
  perform zeus_autonomi_utvardera(coalesce(o.project_id, t.projekt_id), v_typ);
  return v_id;
end $$;

revoke all on function zeus_forsok_logga(uuid, jsonb) from public, anon, authenticated;
grant execute on function zeus_forsok_logga(uuid, jsonb) to service_role;

-- Byggets kontext (203) får det som är kvar av orderns budget, så att molnbyggets standardtak (när
-- förbedömningen inte svarar) aldrig blir högre än det som är kvar. Allt annat är oförändrat från 203.
create or replace function zeus_byggorder_kontext(p_task uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  o zeus_byggorder;
  i zeus_initiativ;
  m zeus_milstolpar;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnbygget läser byggets kontext';
  end if;
  select * into o from zeus_byggorder where task_id = p_task;
  if o.id is null then
    raise exception 'zeus_spärr: uppdraget har ingen order';
  end if;
  select * into m from zeus_milstolpar where project_id = o.project_id and i_bygg limit 1;
  select * into i from zeus_initiativ
   where project_id = o.project_id and status = 'aktivt' and (m.id is null or id = m.initiativ_id)
   order by skapad_at desc limit 1;
  return jsonb_build_object(
    'brief', case when i.id is null then null else jsonb_build_object(
               'initiativ', i.titel, 'produkt', i.brief_produkt, 'teknik', i.brief_teknik,
               'milstolpe', case when m.id is null then null else m.titel || ': ' || m.mal end) end,
    'kriterier', coalesce((select jsonb_agg(jsonb_build_object('nr', k.id, 'text', k.text) order by k.project_id nulls first, k.id)
                             from zeus_kriterier k
                            where k.aktiv and (k.project_id is null or k.project_id = o.project_id)), '[]'::jsonb),
    'skyddsregler', coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'namn', r.namn, 'plats', to_jsonb(r.plats),
                                                                 'monster', r.monster, 'utfall', r.utfall) order by r.id)
                                from zeus_skyddsregler r
                               where r.aktiv and (r.project_id is null or r.project_id = o.project_id)), '[]'::jsonb),
    'kvar_sek', zeus_byggorder_kvar_sek(o.id),
    'webbadress', (select w.site_url from board_projects b join zeus_workspaces w on w.id = b.workspace_id
                    where b.id = o.project_id and w.site_url ~ '^https://'));
end $$;

revoke all on function zeus_forsok_tak(numeric, numeric) from public, anon, authenticated;
revoke all on function zeus_byggorder_paus(zeus_byggorder, uuid, text, text, text, text, jsonb, numeric) from public, anon, authenticated, service_role;
revoke all on function zeus_forsok_betygsatt(bigint, text, text, boolean) from public, anon;
grant execute on function zeus_forsok_betygsatt(bigint, text, text, boolean) to authenticated;
revoke execute on function zeus_forsok_betygsatt(bigint, text, text, boolean) from service_role;
revoke all on function zeus_kriterium_satt(bigint, uuid, text, boolean) from public, anon;
grant execute on function zeus_kriterium_satt(bigint, uuid, text, boolean) to authenticated;
revoke execute on function zeus_kriterium_satt(bigint, uuid, text, boolean) from service_role;
revoke all on function zeus_skyddsregel_satt(jsonb) from public, anon;
grant execute on function zeus_skyddsregel_satt(jsonb) to authenticated;
revoke execute on function zeus_skyddsregel_satt(jsonb) from service_role;
revoke all on function zeus_skyddsbrott_logga(uuid, jsonb) from public, anon, authenticated;
grant execute on function zeus_skyddsbrott_logga(uuid, jsonb) to service_role;
revoke all on function zeus_milstolpe_ur_bygg() from public, anon, authenticated, service_role;
revoke all on function zeus_initiativ_brief_satt(uuid, text, text, text) from public, anon;
grant execute on function zeus_initiativ_brief_satt(uuid, text, text, text) to authenticated, service_role;
revoke all on function zeus_milstolpe_bygg(uuid, boolean) from public, anon;
grant execute on function zeus_milstolpe_bygg(uuid, boolean) to authenticated, service_role;
revoke all on function zeus_protokoll_starta(uuid, text, text, uuid) from public, anon;
grant execute on function zeus_protokoll_starta(uuid, text, text, uuid) to authenticated, service_role;
revoke all on function zeus_protokoll_steg(uuid, text, jsonb) from public, anon;
grant execute on function zeus_protokoll_steg(uuid, text, jsonb) to authenticated, service_role;
revoke all on function zeus_protokoll_hypotes_ny(uuid, text, text) from public, anon;
grant execute on function zeus_protokoll_hypotes_ny(uuid, text, text) to authenticated, service_role;
revoke all on function zeus_protokoll_fix(bigint, text, text, bigint, text) from public, anon;
grant execute on function zeus_protokoll_fix(bigint, text, text, bigint, text) to authenticated, service_role;
revoke all on function zeus_byggorder_planering_sparr() from public, anon, authenticated, service_role;
revoke all on function zeus_bevis_logga(uuid, jsonb) from public, anon, authenticated;
grant execute on function zeus_bevis_logga(uuid, jsonb) to service_role;
revoke all on function zeus_byggorder_kontext(uuid) from public, anon, authenticated;
grant execute on function zeus_byggorder_kontext(uuid) to service_role;

-- Kör: select * from zeus_selftest_forsokskostnad();  Allt rullas tillbaka.
create or replace function zeus_selftest_forsokskostnad()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  tk uuid; t2 uuid; mk uuid;
  f1 bigint; f2 bigint; f3 bigint; f4 bigint;
  k1 numeric; k2 numeric; k3 numeric; k4 numeric;
  s1 timestamptz;
begin
  begin
    perform set_config('request.jwt.claims', '', true);
    -- Växeln sätter alltid created_at = now() (reservationstriggern), så provet flyttar i stället försökets
    -- start: anropen nedan hör till en tidigare körning när en ny molnkörning eller ett nytt försök startar efter dem.
    insert into agent_tasks (goal, workspace_id, status, started_at)
    values ('selftest 204 a', ws, 'running', now() - interval '3 hours') returning id into tk;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek, trace_id)
    values (ws, tk, 'koda-stor', 'anthropic', 'claude-sonnet-5-5', 4.20, 'selftest-204-a'),
           (ws, tk, 'koda-stor', 'anthropic', 'claude-sonnet-5-5', 2.14, 'selftest-204-b'),
           (ws, tk, 'koda-stor', 'anthropic', 'claude-sonnet-5-5', 1, 'selftest-204-c');
    update zeus_vaxel_log set status = 'klar' where task_id = tk and trace_id in ('selftest-204-a', 'selftest-204-b');
    perform set_config('zeus.moln_korning_fn', '1', true);
    insert into zeus_moln_korningar (task_id, forsok, status) values (tk, 0, 'begard') returning id into mk;
    update zeus_moln_korningar set status = 'startad', github_run_id = 204, startad_at = now() - interval '30 minutes' where id = mk;
    s1 := zeus_forsok_start(tk);
    f1 := zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'leverantor', 'anthropic', 'modell', 'claude-sonnet-5-5',
                                                   'minuter', 1, 'fel', 'selftest 204'));
    k1 := (select kostnad_sek from zeus_forsok where id = f1);
    -- En ny molnkörning startar efter anropen (Del 4: kimi-k3 15:23 efter tidigare körningar samma dag).
    update zeus_moln_korningar set startad_at = now() + interval '1 minute' where id = mk;
    f2 := zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'leverantor', 'anthropic', 'modell', 'claude-sonnet-5-5',
                                                   'minuter', 1, 'fel', 'selftest 204'));
    k2 := (select kostnad_sek from zeus_forsok where id = f2);
    perform set_config('zeus.moln_korning_fn', '', true);

    -- Utan molnkörning: uppdragets start gäller, och ett tidigare loggat försök flyttar starten framåt.
    insert into agent_tasks (goal, workspace_id, status, started_at)
    values ('selftest 204 b', ws, 'running', now() - interval '2 hours') returning id into t2;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek, trace_id)
    values (ws, t2, 'koda-stor', 'anthropic', 'claude-sonnet-5-5', 5, 'selftest-204-d');
    update zeus_vaxel_log set status = 'klar' where task_id = t2;
    f3 := zeus_forsok_logga(t2, jsonb_build_object('resultat', 'fel', 'leverantor', 'anthropic', 'modell', 'claude-sonnet-5-5',
                                                   'minuter', 1, 'fel', 'selftest 204'));
    k3 := (select kostnad_sek from zeus_forsok where id = f3);
    update zeus_forsok set skapad_at = now() + interval '1 minute' where id = f3;
    f4 := zeus_forsok_logga(t2, jsonb_build_object('resultat', 'fel', 'leverantor', 'anthropic', 'modell', 'claude-sonnet-5-5',
                                                   'minuter', 1, 'fel', 'selftest 204'));
    k4 := (select kostnad_sek from zeus_forsok where id = f4);

    -- 1. Den senaste molnkörningen avgränsar försöket: dess klara anrop räknas, inte reservationen och inte en
    --    tidigare körnings anrop.
    test := 'molnkörningen avgränsar försöket: 6.34 kr i körningen, 0 kr för nästa körning som startade efter anropen';
    ok := k1 = 6.34 and k2 = 0 and s1 = now() - interval '30 minutes';
    detalj := coalesce(k1::text, 'null') || ' / ' || coalesce(k2::text, 'null'); return next;

    -- 2. Utan molnkörning gäller uppdragets start; nästa försök börjar efter det föregående.
    test := 'utan molnkörning: 5 kr sedan uppdragets start, 0 kr för ett försök efter det föregående';
    ok := k3 = 5 and k4 = 0 and zeus_forsok_start(t2) = now() + interval '1 minute';
    detalj := coalesce(k3::text, 'null') || ' / ' || coalesce(k4::text, 'null'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kördes klart'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;

  -- 3. Byggets kontext ger det som är kvar av orderns budget.
  test := 'byggets kontext ger kvar_sek ur zeus_byggorder_kvar_sek';
  ok := pg_get_functiondef('zeus_byggorder_kontext(uuid)'::regprocedure) like '%''kvar_sek'', zeus_byggorder_kvar_sek(o.id)%';
  detalj := null; return next;

  -- 4. Rättigheter.
  test := 'rättigheter: API-rollerna når inte zeus_forsok_start; bara tjänsterollen loggar försök';
  ok := not has_function_privilege('authenticated', 'zeus_forsok_start(uuid)', 'execute')
    and not has_function_privilege('anon', 'zeus_forsok_start(uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_forsok_start(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_forsok_logga(uuid,jsonb)', 'execute')
    and has_function_privilege('service_role', 'zeus_forsok_logga(uuid,jsonb)', 'execute');
  detalj := null; return next;
end $$;

revoke all on function zeus_selftest_forsokskostnad() from public, anon, authenticated;
grant execute on function zeus_selftest_forsokskostnad() to service_role;
